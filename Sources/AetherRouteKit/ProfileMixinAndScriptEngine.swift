import Foundation
import JavaScriptCore

public struct ProfileTransformOutcome: Equatable, Sendable {
    public let yaml: String
    public let diagnostic: ProfileOverrideDiagnostic?

    public init(yaml: String, diagnostic: ProfileOverrideDiagnostic? = nil) {
        self.yaml = yaml
        self.diagnostic = diagnostic
    }
}

/// Deep-merges a YAML or JSON Mixin document onto a Clash profile without
/// mutating the original subscription text.
public enum ProfileYAMLMixinMerger {
    public static func apply(
        mixin: String,
        to baseYAML: String
    ) -> ProfileTransformOutcome {
        let trimmedMixin = mixin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMixin.isEmpty else {
            return ProfileTransformOutcome(yaml: baseYAML)
        }

        do {
            let baseObj = try ClashYAMLTreeCodec.parseDocument(baseYAML)
            guard case var .mapping(baseEntries) = baseObj else {
                return ProfileTransformOutcome(
                    yaml: baseYAML,
                    diagnostic: .unsupportedProfileLayout
                )
            }
            let mixinObj = try ClashYAMLTreeCodec.parseDocument(trimmedMixin)
            guard case let .mapping(mixinEntries) = mixinObj else {
                return ProfileTransformOutcome(
                    yaml: baseYAML,
                    diagnostic: .invalidYAMLMixin("Mixin must be a YAML mapping at top level.")
                )
            }

            baseEntries = deepMergeMappings(base: baseEntries, overlay: mixinEntries)
            let rendered = ClashYAMLTreeCodec.emitYAML(.mapping(baseEntries))

            do {
                try ProfileImportValidator.validate(data: Data(rendered.utf8))
            } catch {
                return ProfileTransformOutcome(
                    yaml: baseYAML,
                    diagnostic: .overrideOutputRejected(error.localizedDescription)
                )
            }

            return ProfileTransformOutcome(yaml: rendered)
        } catch {
            return ProfileTransformOutcome(
                yaml: baseYAML,
                diagnostic: .invalidYAMLMixin(error.localizedDescription)
            )
        }
    }

    private static func deepMergeMappings(
        base: [(String, ClashYAMLValue)],
        overlay: [(String, ClashYAMLValue)]
    ) -> [(String, ClashYAMLValue)] {
        var result = base
        var indexByKey: [String: Int] = [:]
        for (idx, pair) in result.enumerated() {
            indexByKey[pair.0] = idx
        }

        for (key, value) in overlay {
            if key.hasPrefix("prepend-") {
                let targetKey = String(key.dropFirst("prepend-".count))
                if case let .sequence(prefixItems) = value {
                    if let existingIndex = indexByKey[targetKey],
                       case let .sequence(existingItems) = result[existingIndex].1 {
                        result[existingIndex].1 = .sequence(prefixItems + existingItems)
                    } else {
                        indexByKey[targetKey] = result.count
                        result.append((targetKey, .sequence(prefixItems)))
                    }
                    continue
                }
            }
            if key.hasPrefix("append-") {
                let targetKey = String(key.dropFirst("append-".count))
                if case let .sequence(suffixItems) = value {
                    if let existingIndex = indexByKey[targetKey],
                       case let .sequence(existingItems) = result[existingIndex].1 {
                        result[existingIndex].1 = .sequence(existingItems + suffixItems)
                    } else {
                        indexByKey[targetKey] = result.count
                        result.append((targetKey, .sequence(suffixItems)))
                    }
                    continue
                }
            }

            if let existingIndex = indexByKey[key] {
                if case let .mapping(existingMap) = result[existingIndex].1,
                   case let .mapping(overlayMap) = value {
                    result[existingIndex].1 = .mapping(
                        deepMergeMappings(base: existingMap, overlay: overlayMap)
                    )
                } else {
                    result[existingIndex].1 = value
                }
            } else {
                indexByKey[key] = result.count
                result.append((key, value))
            }
        }

        return result
    }
}

@_silgen_name("JSContextGroupSetExecutionTimeLimit")
private func _aetherJSContextGroupSetExecutionTimeLimit(
    _ group: JSContextGroupRef,
    _ limit: Double,
    _ callback: (@convention(c) (JSContextRef?, UnsafeMutableRawPointer?) -> Bool)?,
    _ context: UnsafeMutableRawPointer?
)

@_silgen_name("JSContextGroupClearExecutionTimeLimit")
private func _aetherJSContextGroupClearExecutionTimeLimit(
    _ group: JSContextGroupRef
)

private final class JSTimeoutFlagBox: @unchecked Sendable {
    private let lock = NSLock()
    private var timedOut = false

    func markTimedOut() {
        lock.withLock { timedOut = true }
    }

    var didTimeout: Bool {
        lock.withLock { timedOut }
    }
}

/// Executes a user-authored JavaScript override script (`function main(config)`)
/// inside an isolated `JavaScriptCore` VM with zero host bindings, deterministic
/// JSC execution time limit termination, and strict post-execution security validation.
public enum ProfileJSOverrideEngine {
    public static let defaultTimeoutSeconds: TimeInterval = 1.5

    private final class OutcomeBox: @unchecked Sendable {
        private let lock = NSLock()
        var outcome: ProfileTransformOutcome?
        func set(_ value: ProfileTransformOutcome) {
            lock.withLock { outcome = value }
        }
        func get() -> ProfileTransformOutcome? {
            lock.withLock { outcome }
        }
    }

    public static func apply(
        script: String,
        to baseYAML: String,
        timeoutSeconds: TimeInterval = defaultTimeoutSeconds
    ) -> ProfileTransformOutcome {
        apply(
            script: script,
            to: baseYAML,
            timeoutSeconds: timeoutSeconds,
            onWorkerFinished: nil
        )
    }

    internal static func apply(
        script: String,
        to baseYAML: String,
        timeoutSeconds: TimeInterval = defaultTimeoutSeconds,
        onWorkerFinished: (@Sendable () -> Void)?
    ) -> ProfileTransformOutcome {
        let trimmedScript = script.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedScript.isEmpty else {
            onWorkerFinished?()
            return ProfileTransformOutcome(yaml: baseYAML)
        }

        let baseJSONString: String
        do {
            let parsed = try ClashYAMLTreeCodec.parseDocument(baseYAML)
            let jsonObject = parsed.toJSONObject()
            let jsonData = try JSONSerialization.data(withJSONObject: jsonObject, options: [])
            guard let string = String(data: jsonData, encoding: .utf8) else {
                onWorkerFinished?()
                return ProfileTransformOutcome(
                    yaml: baseYAML,
                    diagnostic: .jsScriptFailed("Unable to encode profile to JSON.")
                )
            }
            baseJSONString = string
        } catch {
            onWorkerFinished?()
            return ProfileTransformOutcome(
                yaml: baseYAML,
                diagnostic: .jsScriptFailed(error.localizedDescription)
            )
        }

        let clampedTimeout = min(max(timeoutSeconds, 0.05), 10.0)
        let semaphore = DispatchSemaphore(value: 0)
        let box = OutcomeBox()

        DispatchQueue.global(qos: .userInitiated).async {
            let result = executeSandboxed(
                script: trimmedScript,
                baseJSONString: baseJSONString,
                baseYAML: baseYAML,
                timeoutSeconds: clampedTimeout
            )
            box.set(result)
            semaphore.signal()
            onWorkerFinished?()
        }

        let waitResult = semaphore.wait(timeout: .now() + clampedTimeout + 1.0)
        if waitResult == .timedOut {
            return ProfileTransformOutcome(
                yaml: baseYAML,
                diagnostic: .jsScriptTimedOut
            )
        }
        return box.get() ?? ProfileTransformOutcome(
            yaml: baseYAML,
            diagnostic: .jsScriptFailed("JavaScript execution produced no output.")
        )
    }

    private static func executeSandboxed(
        script: String,
        baseJSONString: String,
        baseYAML: String,
        timeoutSeconds: TimeInterval
    ) -> ProfileTransformOutcome {
        guard let vm = JSVirtualMachine(),
              let context = JSContext(virtualMachine: vm) else {
            return ProfileTransformOutcome(
                yaml: baseYAML,
                diagnostic: .jsScriptFailed("Failed to initialize JavaScriptCore sandbox.")
            )
        }

        var jsExceptionMessage: String?
        context.exceptionHandler = { _, exception in
            jsExceptionMessage = exception?.toString() ?? "Unknown JavaScript error"
        }

        let escapedBaseJSON = jsonStringLiteral(baseJSONString)
        let wrapper = """
        (function() {
          "use strict";
          \(script)
          if (typeof main !== "function") {
            throw new Error("Override script must define function main(config).");
          }
          var __input = JSON.parse(\(escapedBaseJSON));
          var __output = main(__input);
          if (!__output || typeof __output !== "object" || Array.isArray(__output)) {
            throw new Error("main(config) must return a configuration object.");
          }
          return JSON.stringify(__output);
        })();
        """

        let timeoutFlag = JSTimeoutFlagBox()
        let group: JSContextGroupRef? = JSContextGetGroup(context.jsGlobalContextRef)
        let shouldTerminate: @convention(c) (JSContextRef?, UnsafeMutableRawPointer?) -> Bool = { _, rawContext in
            if let rawContext {
                Unmanaged<JSTimeoutFlagBox>.fromOpaque(rawContext).takeUnretainedValue().markTimedOut()
            }
            return true
        }

        let resultValue: JSValue? = withExtendedLifetime(timeoutFlag) {
            let rawFlagPtr = Unmanaged.passUnretained(timeoutFlag).toOpaque()
            if let group {
                _aetherJSContextGroupSetExecutionTimeLimit(group, timeoutSeconds, shouldTerminate, rawFlagPtr)
            }
            defer {
                if let group {
                    _aetherJSContextGroupClearExecutionTimeLimit(group)
                }
            }
            return context.evaluateScript(wrapper)
        }

        if timeoutFlag.didTimeout {
            return ProfileTransformOutcome(yaml: baseYAML, diagnostic: .jsScriptTimedOut)
        }
        if let err = jsExceptionMessage {
            return ProfileTransformOutcome(yaml: baseYAML, diagnostic: .jsScriptFailed(err))
        }

        guard let outputJSON = resultValue?.toString(),
              !outputJSON.isEmpty,
              outputJSON != "undefined",
              outputJSON != "null",
              let outputData = outputJSON.data(using: .utf8),
              let parsedJSON = try? JSONSerialization.jsonObject(with: outputData) as? [String: Any] else {
            return ProfileTransformOutcome(
                yaml: baseYAML,
                diagnostic: .jsScriptFailed("main(config) returned invalid JSON.")
            )
        }

        let tree = ClashYAMLValue.fromJSONObject(parsedJSON)
        let renderedYAML = ClashYAMLTreeCodec.emitYAML(tree)

        do {
            try ProfileImportValidator.validate(data: Data(renderedYAML.utf8))
        } catch {
            return ProfileTransformOutcome(
                yaml: baseYAML,
                diagnostic: .overrideOutputRejected(error.localizedDescription)
            )
        }

        return ProfileTransformOutcome(yaml: renderedYAML)
    }

    private static func jsonStringLiteral(_ raw: String) -> String {
        guard let encoded = try? JSONSerialization.data(withJSONObject: [raw], options: []),
              let arrayText = String(data: encoded, encoding: .utf8),
              arrayText.count >= 2 else {
            return "\"{}\""
        }
        return String(arrayText.dropFirst().dropLast())
    }
}

// MARK: - Structured Clash YAML/JSON Tree Codec

public indirect enum ClashYAMLValue: Equatable, Sendable {
    case mapping([(String, ClashYAMLValue)])
    case sequence([ClashYAMLValue])
    case string(String)
    case int(Int64)
    case double(Double)
    case bool(Bool)
    case null

    public static func == (lhs: ClashYAMLValue, rhs: ClashYAMLValue) -> Bool {
        switch (lhs, rhs) {
        case let (.mapping(a), .mapping(b)):
            guard a.count == b.count else { return false }
            return zip(a, b).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        case let (.sequence(a), .sequence(b)):
            return a == b
        case let (.string(a), .string(b)):
            return a == b
        case let (.int(a), .int(b)):
            return a == b
        case let (.double(a), .double(b)):
            return a == b
        case let (.bool(a), .bool(b)):
            return a == b
        case (.null, .null):
            return true
        default:
            return false
        }
    }

    func toJSONObject() -> Any {
        switch self {
        case let .mapping(entries):
            var dict: [String: Any] = [:]
            for (k, v) in entries {
                dict[k] = v.toJSONObject()
            }
            return dict
        case let .sequence(items):
            return items.map { $0.toJSONObject() }
        case let .string(s):
            return s
        case let .int(i):
            return NSNumber(value: i)
        case let .double(d):
            return NSNumber(value: d)
        case let .bool(b):
            return NSNumber(value: b)
        case .null:
            return NSNull()
        }
    }

    static func fromJSONObject(_ object: Any) -> ClashYAMLValue {
        if let dict = object as? [String: Any] {
            let preferredOrder = [
                "mixed-port", "port", "socks-port", "allow-lan", "mode", "log-level", "ipv6",
                "dns", "hosts", "sniffer", "tun", "proxies", "proxy-groups", "proxy-providers",
                "rule-providers", "rules",
            ]
            var entries: [(String, ClashYAMLValue)] = []
            var seen = Set<String>()
            for key in preferredOrder where dict[key] != nil {
                entries.append((key, fromJSONObject(dict[key]!)))
                seen.insert(key)
            }
            for key in dict.keys.sorted() where !seen.contains(key) {
                entries.append((key, fromJSONObject(dict[key]!)))
            }
            return .mapping(entries)
        }
        if let array = object as? [Any] {
            return .sequence(array.map(fromJSONObject))
        }
        if let string = object as? String {
            return .string(string)
        }
        if let number = object as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return .bool(number.boolValue)
            }
            let doubleVal = number.doubleValue
            if floor(doubleVal) == doubleVal,
               doubleVal >= Double(Int64.min),
               doubleVal <= Double(Int64.max) {
                return .int(number.int64Value)
            }
            return .double(doubleVal)
        }
        return .null
    }
}

enum ClashYAMLTreeCodecError: LocalizedError {
    case invalidSyntax(String)

    var errorDescription: String? {
        switch self {
        case let .invalidSyntax(detail):
            "Invalid YAML/JSON syntax: \(detail)"
        }
    }
}

enum ClashYAMLTreeCodec {
    static func parseDocument(_ text: String) throws -> ClashYAMLValue {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .mapping([])
        }
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            if let data = trimmed.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) {
                return ClashYAMLValue.fromJSONObject(json)
            }
        }

        let rawLines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)

        var lines: [(indent: Int, content: String)] = []
        for raw in rawLines {
            let stripped = stripInlineComment(raw)
            let trimmedLine = stripped.trimmingCharacters(in: .whitespaces)
            if trimmedLine.isEmpty || trimmedLine == "---" || trimmedLine == "..." {
                continue
            }
            let indent = raw.prefix { $0 == " " }.count
            lines.append((indent: indent, content: trimmedLine))
        }

        guard !lines.isEmpty else { return .mapping([]) }
        var index = 0
        return try parseBlock(lines: lines, index: &index, minIndent: lines[0].indent)
    }

    private static func parseBlock(
        lines: [(indent: Int, content: String)],
        index: inout Int,
        minIndent: Int
    ) throws -> ClashYAMLValue {
        guard index < lines.count else { return .null }
        let first = lines[index]
        if first.content.hasPrefix("- ") || first.content == "-" {
            return try parseBlockSequence(lines: lines, index: &index, indent: first.indent)
        }
        return try parseBlockMapping(lines: lines, index: &index, indent: first.indent)
    }

    private static func parseBlockSequence(
        lines: [(indent: Int, content: String)],
        index: inout Int,
        indent: Int
    ) throws -> ClashYAMLValue {
        var items: [ClashYAMLValue] = []
        while index < lines.count {
            let line = lines[index]
            guard line.indent == indent,
                  line.content == "-" || line.content.hasPrefix("- ") else {
                break
            }
            let remainder = line.content == "-"
                ? ""
                : String(line.content.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            index += 1

            if remainder.isEmpty {
                if index < lines.count, lines[index].indent > indent {
                    items.append(try parseBlock(lines: lines, index: &index, minIndent: lines[index].indent))
                } else {
                    items.append(.null)
                }
            } else if remainder.hasPrefix("{") || remainder.hasPrefix("[") {
                items.append(try parseFlowValue(remainder))
            } else if let (key, valPart) = splitMappingPair(remainder) {
                var mapEntries: [(String, ClashYAMLValue)] = []
                let childIndent = indent + 2
                if valPart.isEmpty {
                    if index < lines.count, lines[index].indent > childIndent {
                        let nested = try parseBlock(lines: lines, index: &index, minIndent: lines[index].indent)
                        mapEntries.append((key, nested))
                    } else if index < lines.count, lines[index].indent == childIndent,
                              lines[index].content.hasPrefix("- ") || lines[index].content == "-" {
                        let nested = try parseBlockSequence(lines: lines, index: &index, indent: childIndent)
                        mapEntries.append((key, nested))
                    } else {
                        mapEntries.append((key, .null))
                    }
                } else {
                    mapEntries.append((key, try parseInlineValue(valPart)))
                }
                while index < lines.count, lines[index].indent > indent {
                    let nextLine = lines[index]
                    if nextLine.indent < childIndent { break }
                    let expectedIndent = nextLine.indent
                    guard let (subKey, subVal) = splitMappingPair(nextLine.content) else {
                        break
                    }
                    index += 1
                    if subVal.isEmpty {
                        if index < lines.count, lines[index].indent > expectedIndent {
                            mapEntries.append((subKey, try parseBlock(lines: lines, index: &index, minIndent: lines[index].indent)))
                        } else if index < lines.count, lines[index].indent == expectedIndent,
                                  lines[index].content.hasPrefix("- ") || lines[index].content == "-" {
                            mapEntries.append((subKey, try parseBlockSequence(lines: lines, index: &index, indent: expectedIndent)))
                        } else {
                            mapEntries.append((subKey, .null))
                        }
                    } else {
                        mapEntries.append((subKey, try parseInlineValue(subVal)))
                    }
                }
                items.append(.mapping(mapEntries))
            } else {
                items.append(try parseInlineValue(remainder))
            }
        }
        return .sequence(items)
    }

    private static func parseBlockMapping(
        lines: [(indent: Int, content: String)],
        index: inout Int,
        indent: Int
    ) throws -> ClashYAMLValue {
        var entries: [(String, ClashYAMLValue)] = []
        while index < lines.count {
            let line = lines[index]
            guard line.indent == indent else { break }
            guard let (key, valPart) = splitMappingPair(line.content) else {
                throw ClashYAMLTreeCodecError.invalidSyntax(line.content)
            }
            index += 1
            if valPart.isEmpty {
                if index < lines.count, lines[index].indent > indent {
                    entries.append((key, try parseBlock(lines: lines, index: &index, minIndent: lines[index].indent)))
                } else if index < lines.count, lines[index].indent == indent,
                          lines[index].content.hasPrefix("- ") || lines[index].content == "-" {
                    entries.append((key, try parseBlockSequence(lines: lines, index: &index, indent: indent)))
                } else {
                    entries.append((key, .null))
                }
            } else {
                entries.append((key, try parseInlineValue(valPart)))
            }
        }
        return .mapping(entries)
    }

    private static func parseInlineValue(_ raw: String) throws -> ClashYAMLValue {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || trimmed == "~" || trimmed == "null" {
            return .null
        }
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            return try parseFlowValue(trimmed)
        }
        if trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"") && trimmed.count >= 2 {
            if let data = trimmed.data(using: .utf8),
               let decoded = try? JSONSerialization.jsonObject(with: data) as? String {
                return .string(decoded)
            }
            return .string(String(trimmed.dropFirst().dropLast()))
        }
        if trimmed.hasPrefix("'") && trimmed.hasSuffix("'") && trimmed.count >= 2 {
            return .string(String(trimmed.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'"))
        }
        if trimmed == "true" { return .bool(true) }
        if trimmed == "false" { return .bool(false) }
        if let intVal = Int64(trimmed), String(intVal) == trimmed {
            return .int(intVal)
        }
        if let doubleVal = Double(trimmed), trimmed.contains("."), !trimmed.contains(where: { $0.isLetter }) {
            return .double(doubleVal)
        }
        return .string(trimmed)
    }

    private static func parseFlowValue(_ raw: String) throws -> ClashYAMLValue {
        var cursor = raw.startIndex
        let value = try parseFlowElement(raw, cursor: &cursor)
        return value
    }

    private static func skipWhitespace(_ s: String, cursor: inout String.Index) {
        while cursor < s.endIndex, s[cursor].isWhitespace {
            cursor = s.index(after: cursor)
        }
    }

    private static func parseFlowElement(_ s: String, cursor: inout String.Index) throws -> ClashYAMLValue {
        skipWhitespace(s, cursor: &cursor)
        guard cursor < s.endIndex else { return .null }
        let ch = s[cursor]
        if ch == "{" {
            cursor = s.index(after: cursor)
            var entries: [(String, ClashYAMLValue)] = []
            skipWhitespace(s, cursor: &cursor)
            while cursor < s.endIndex, s[cursor] != "}" {
                let key = try parseFlowKey(s, cursor: &cursor)
                skipWhitespace(s, cursor: &cursor)
                guard cursor < s.endIndex, s[cursor] == ":" else {
                    throw ClashYAMLTreeCodecError.invalidSyntax("Expected ':' in flow mapping")
                }
                cursor = s.index(after: cursor)
                let val = try parseFlowElement(s, cursor: &cursor)
                entries.append((key, val))
                skipWhitespace(s, cursor: &cursor)
                if cursor < s.endIndex, s[cursor] == "," {
                    cursor = s.index(after: cursor)
                    skipWhitespace(s, cursor: &cursor)
                }
            }
            if cursor < s.endIndex, s[cursor] == "}" {
                cursor = s.index(after: cursor)
            }
            return .mapping(entries)
        }
        if ch == "[" {
            cursor = s.index(after: cursor)
            var items: [ClashYAMLValue] = []
            skipWhitespace(s, cursor: &cursor)
            while cursor < s.endIndex, s[cursor] != "]" {
                let item = try parseFlowElement(s, cursor: &cursor)
                items.append(item)
                skipWhitespace(s, cursor: &cursor)
                if cursor < s.endIndex, s[cursor] == "," {
                    cursor = s.index(after: cursor)
                    skipWhitespace(s, cursor: &cursor)
                }
            }
            if cursor < s.endIndex, s[cursor] == "]" {
                cursor = s.index(after: cursor)
            }
            return .sequence(items)
        }
        if ch == "\"" || ch == "'" {
            let quoted = readQuotedString(s, cursor: &cursor)
            return try parseInlineValue(quoted)
        }
        let start = cursor
        while cursor < s.endIndex {
            let c = s[cursor]
            if c == "," || c == "}" || c == "]" {
                break
            }
            cursor = s.index(after: cursor)
        }
        let token = String(s[start..<cursor]).trimmingCharacters(in: .whitespaces)
        return try parseInlineValue(token)
    }

    private static func parseFlowKey(_ s: String, cursor: inout String.Index) throws -> String {
        skipWhitespace(s, cursor: &cursor)
        guard cursor < s.endIndex else { return "" }
        if s[cursor] == "\"" || s[cursor] == "'" {
            let quoted = readQuotedString(s, cursor: &cursor)
            if case let .string(str) = try parseInlineValue(quoted) { return str }
            return quoted
        }
        let start = cursor
        while cursor < s.endIndex, s[cursor] != ":" && s[cursor] != "}" {
            cursor = s.index(after: cursor)
        }
        return String(s[start..<cursor]).trimmingCharacters(in: .whitespaces)
    }

    private static func readQuotedString(_ s: String, cursor: inout String.Index) -> String {
        let quote = s[cursor]
        let start = cursor
        cursor = s.index(after: cursor)
        var escaped = false
        while cursor < s.endIndex {
            let c = s[cursor]
            if escaped {
                escaped = false
            } else if quote == "\"" && c == "\\" {
                escaped = true
            } else if quote == "'" && c == "'" {
                let next = s.index(after: cursor)
                if next < s.endIndex, s[next] == "'" {
                    cursor = s.index(after: next)
                    continue
                }
                cursor = next
                return String(s[start..<cursor])
            } else if c == quote {
                cursor = s.index(after: cursor)
                return String(s[start..<cursor])
            }
            cursor = s.index(after: cursor)
        }
        return String(s[start..<cursor])
    }

    private static func splitMappingPair(_ content: String) -> (String, String)? {
        var inQuote: Character?
        var escaped = false
        var depth = 0
        var idx = content.startIndex
        while idx < content.endIndex {
            let c = content[idx]
            if escaped {
                escaped = false
            } else if let q = inQuote {
                if q == "\"" && c == "\\" {
                    escaped = true
                } else if c == q {
                    inQuote = nil
                }
            } else if c == "\"" || c == "'" {
                inQuote = c
            } else if c == "{" || c == "[" {
                depth += 1
            } else if c == "}" || c == "]" {
                depth = max(0, depth - 1)
            } else if c == ":" && depth == 0 {
                let next = content.index(after: idx)
                if next == content.endIndex || content[next].isWhitespace {
                    let rawKey = String(content[..<idx]).trimmingCharacters(in: .whitespaces)
                    let key = unquoteKey(rawKey)
                    let val = String(content[next...]).trimmingCharacters(in: .whitespaces)
                    return (key, val)
                }
            }
            idx = content.index(after: idx)
        }
        return nil
    }

    private static func unquoteKey(_ raw: String) -> String {
        if raw.hasPrefix("\"") && raw.hasSuffix("\"") && raw.count >= 2 {
            return String(raw.dropFirst().dropLast())
        }
        if raw.hasPrefix("'") && raw.hasSuffix("'") && raw.count >= 2 {
            return String(raw.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        return raw
    }

    private static func stripInlineComment(_ line: String) -> String {
        var inQuote: Character?
        var escaped = false
        var idx = line.startIndex
        while idx < line.endIndex {
            let c = line[idx]
            if escaped {
                escaped = false
            } else if let q = inQuote {
                if q == "\"" && c == "\\" {
                    escaped = true
                } else if c == q {
                    inQuote = nil
                }
            } else if c == "\"" || c == "'" {
                inQuote = c
            } else if c == "#" {
                if idx == line.startIndex || line[line.index(before: idx)].isWhitespace {
                    return String(line[..<idx])
                }
            }
            idx = line.index(after: idx)
        }
        return line
    }

    static func emitYAML(_ value: ClashYAMLValue, indent: Int = 0) -> String {
        let prefix = String(repeating: " ", count: indent)
        switch value {
        case let .mapping(entries):
            if entries.isEmpty { return "{}" }
            var lines: [String] = []
            for (key, val) in entries {
                let formattedKey = formatYAMLKey(key)
                switch val {
                case let .mapping(sub) where !sub.isEmpty:
                    lines.append("\(prefix)\(formattedKey):")
                    lines.append(emitYAML(val, indent: indent + 2))
                case let .sequence(items) where !items.isEmpty:
                    lines.append("\(prefix)\(formattedKey):")
                    lines.append(emitYAML(val, indent: indent + 2))
                default:
                    lines.append("\(prefix)\(formattedKey): \(formatYAMLScalar(val))")
                }
            }
            return lines.joined(separator: "\n") + (indent == 0 ? "\n" : "")
        case let .sequence(items):
            if items.isEmpty { return "[]" }
            var lines: [String] = []
            for item in items {
                switch item {
                case .mapping:
                    lines.append("\(prefix)- \(emitFlow(item))")
                case .sequence:
                    lines.append("\(prefix)- \(emitFlow(item))")
                default:
                    lines.append("\(prefix)- \(formatYAMLScalar(item))")
                }
            }
            return lines.joined(separator: "\n")
        default:
            return "\(prefix)\(formatYAMLScalar(value))"
        }
    }

    private static func emitFlow(_ value: ClashYAMLValue) -> String {
        switch value {
        case let .mapping(entries):
            let inner = entries.map { "\(formatYAMLKey($0.0)): \(emitFlow($0.1))" }.joined(separator: ", ")
            return "{ \(inner) }"
        case let .sequence(items):
            let inner = items.map { emitFlow($0) }.joined(separator: ", ")
            return "[\(inner)]"
        default:
            return formatYAMLScalar(value)
        }
    }

    private static func formatYAMLKey(_ key: String) -> String {
        let needsQuoting = key.isEmpty
            || key.contains(":")
            || key.contains("#")
            || key.contains(" ")
            || key.contains(",")
            || key.contains("{")
            || key.contains("}")
            || key.contains("[")
            || key.contains("]")
            || key.hasPrefix("\"")
            || key.hasPrefix("'")
        return needsQuoting ? quoteJSONString(key) : key
    }

    private static func formatYAMLScalar(_ value: ClashYAMLValue) -> String {
        switch value {
        case .null:
            return "null"
        case let .bool(b):
            return b ? "true" : "false"
        case let .int(i):
            return String(i)
        case let .double(d):
            return String(d)
        case .mapping:
            return "{}"
        case .sequence:
            return "[]"
        case let .string(str):
            let lower = str.lowercased()
            let ambiguous = str.isEmpty
                || lower == "true" || lower == "false" || lower == "null" || lower == "~"
                || lower == "yes" || lower == "no" || lower == "on" || lower == "off"
                || Int64(str) != nil
                || str.contains(": ") || str.hasSuffix(":")
                || str.contains("#") || str.contains("\n") || str.contains("\r")
                || str.contains("{") || str.contains("}") || str.contains("[") || str.contains("]")
                || str.contains(",")
                || str.hasPrefix(" ") || str.hasSuffix(" ")
                || str.hasPrefix("'") || str.hasPrefix("\"") || str.hasPrefix("*") || str.hasPrefix("&") || str.hasPrefix("!") || str.hasPrefix("@") || str.hasPrefix("?") || str.hasPrefix("-")
            return ambiguous ? quoteJSONString(str) : str
        }
    }

    private static func quoteJSONString(_ str: String) -> String {
        guard let encoded = try? JSONSerialization.data(withJSONObject: [str], options: []),
              let text = String(data: encoded, encoding: .utf8),
              text.count >= 2 else {
            return "\"\(str.replacingOccurrences(of: "\"", with: "\\\""))\""
        }
        return String(text.dropFirst().dropLast())
    }
}
