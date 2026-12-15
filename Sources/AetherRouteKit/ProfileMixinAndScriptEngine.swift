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

/// Pure-Swift JavaScript lexer-aware watchdog instrumenter.
///
/// Injects `__aetherCheck();` into loop bodies (`while`, `for`, `do` — both braced
/// and brace-less single-statement forms) and function bodies (`function ... {`,
/// `=> {`) without mutating string literals, template literals, comments, or
/// regular expression literals, eliminating any need for private WebKit/JSC SPIs.
public enum JSLexerWatchdogInstrumenter {
    private static let checkCall = "__aetherCheck();"

    private enum TokenKind {
        case whitespace
        case comment
        case string
        case templateNoSub
        case templateHead
        case templateMiddle
        case templateTail
        case regex
        case identifier
        case number
        case punctuator
    }

    private struct Token {
        let kind: TokenKind
        let text: String
        let containsLineTerminator: Bool
    }

    private static let regexPrecedingKeywords: Set<String> = [
        "return", "case", "throw", "in", "instanceof", "typeof",
        "void", "delete", "new", "do", "else", "yield", "await", "of",
    ]

    private static let controlConditionKeywords: Set<String> = [
        "if", "while", "for", "with",
    ]

    private static let asiPrevContinuationTokens: Set<String> = [
        "+", "-", "*", "/", "%", "**", "=", "+=", "-=", "*=", "/=", "%=",
        "&&", "||", "??", "&", "|", "^", "<<", ">>", ">>>",
        "==", "!=", "===", "!==", "<", "<=", ">", ">=",
        ",", "?", ":", ".", "?.", "=>", "(", "[", "{", "!", "~",
        "typeof", "void", "delete", "new", "await", "in", "instanceof",
    ]

    private static let asiNextContinuationTokens: Set<String> = [
        ".", "?.", "?", ":", "+", "-", "*", "/", "%", "**",
        "&&", "||", "??", "&", "|", "^", "<<", ">>", ">>>",
        "==", "!=", "===", "!==", "<", "<=", ">", ">=",
        ",", ";", ")", "]", "=", "+=", "-=", "*=", "/=", "%=",
        "in", "instanceof",
    ]

    private static let asiRestrictedKeywords: Set<String> = [
        "return", "throw", "break", "continue", "yield",
    ]

    public static func instrument(_ script: String) -> String {
        let tokens = tokenize(script)
        guard !tokens.isEmpty else { return script }

        var sigIndices: [Int] = []
        sigIndices.reserveCapacity(tokens.count / 2)
        for (idx, tok) in tokens.enumerated() {
            if tok.kind != .whitespace && tok.kind != .comment {
                sigIndices.append(idx)
            }
        }
        guard !sigIndices.isEmpty else { return script }

        var insertBefore: [Int: [String]] = [:]
        var insertAfter: [Int: [String]] = [:]
        var injectedBraces: Set<Int> = []
        var doWhileHeaderSigs: Set<Int> = []

        func sigToken(_ s: Int) -> Token? {
            guard s >= 0 && s < sigIndices.count else { return nil }
            return tokens[sigIndices[s]]
        }

        func isPrecededByDot(_ s: Int) -> Bool {
            guard let prev = sigToken(s - 1) else { return false }
            return prev.kind == .punctuator && (prev.text == "." || prev.text == "?.")
        }

        func hasLineTerminatorBetween(_ sA: Int, _ sB: Int) -> Bool {
            guard sA >= 0, sB < sigIndices.count, sA < sB else { return false }
            let start = sigIndices[sA] + 1
            let end = sigIndices[sB]
            for idx in start..<end {
                if tokens[idx].containsLineTerminator {
                    return true
                }
            }
            return false
        }

        func findMatchingDelimiter(openSig: Int, open: String, close: String) -> Int? {
            guard let first = sigToken(openSig), first.kind == .punctuator, first.text == open else {
                return nil
            }
            var depth = 0
            var cursor = openSig
            while cursor < sigIndices.count {
                let tok = tokens[sigIndices[cursor]]
                if open == "{" {
                    if (tok.kind == .punctuator && tok.text == "{") || tok.kind == .templateHead {
                        depth += 1
                    } else if (tok.kind == .punctuator && tok.text == "}") || tok.kind == .templateTail {
                        depth -= 1
                        if depth == 0 { return cursor }
                    }
                } else if tok.kind == .punctuator {
                    if tok.text == open {
                        depth += 1
                    } else if tok.text == close {
                        depth -= 1
                        if depth == 0 { return cursor }
                    }
                }
                cursor += 1
            }
            return nil
        }

        func findSingleStatementEnd(startingAt startSig: Int) -> Int {
            guard startSig < sigIndices.count else { return sigIndices.count - 1 }
            let first = tokens[sigIndices[startSig]]

            if first.kind == .punctuator {
                if first.text == ";" {
                    return startSig
                }
                if first.text == "{" {
                    return findMatchingDelimiter(openSig: startSig, open: "{", close: "}") ?? (sigIndices.count - 1)
                }
            }

            if first.kind == .identifier {
                switch first.text {
                case "while", "with":
                    if let closeParen = findMatchingDelimiter(openSig: startSig + 1, open: "(", close: ")") {
                        return findSingleStatementEnd(startingAt: closeParen + 1)
                    }
                case "for":
                    var headerOpen = startSig + 1
                    if let maybeAwait = sigToken(headerOpen),
                       maybeAwait.kind == .identifier,
                       maybeAwait.text == "await" {
                        headerOpen += 1
                    }
                    if let closeParen = findMatchingDelimiter(openSig: headerOpen, open: "(", close: ")") {
                        return findSingleStatementEnd(startingAt: closeParen + 1)
                    }
                case "do":
                    let bodyEnd = findSingleStatementEnd(startingAt: startSig + 1)
                    if let maybeWhile = sigToken(bodyEnd + 1),
                       maybeWhile.kind == .identifier,
                       maybeWhile.text == "while",
                       let closeParen = findMatchingDelimiter(openSig: bodyEnd + 2, open: "(", close: ")") {
                        if let semi = sigToken(closeParen + 1), semi.kind == .punctuator, semi.text == ";" {
                            return closeParen + 1
                        }
                        return closeParen
                    }
                    return bodyEnd
                case "if":
                    if let closeParen = findMatchingDelimiter(openSig: startSig + 1, open: "(", close: ")") {
                        let thenEnd = findSingleStatementEnd(startingAt: closeParen + 1)
                        if let maybeElse = sigToken(thenEnd + 1),
                           maybeElse.kind == .identifier,
                           maybeElse.text == "else" {
                            return findSingleStatementEnd(startingAt: thenEnd + 2)
                        }
                        return thenEnd
                    }
                case "switch":
                    if let closeParen = findMatchingDelimiter(openSig: startSig + 1, open: "(", close: ")"),
                       let closeBrace = findMatchingDelimiter(openSig: closeParen + 1, open: "{", close: "}") {
                        return closeBrace
                    }
                case "try":
                    if var end = findMatchingDelimiter(openSig: startSig + 1, open: "{", close: "}") {
                        if let maybeCatch = sigToken(end + 1),
                           maybeCatch.kind == .identifier,
                           maybeCatch.text == "catch" {
                            var catchBodyStart = end + 2
                            if let maybeOpen = sigToken(catchBodyStart),
                               maybeOpen.kind == .punctuator,
                               maybeOpen.text == "(",
                               let catchClose = findMatchingDelimiter(openSig: catchBodyStart, open: "(", close: ")") {
                                catchBodyStart = catchClose + 1
                            }
                            if let catchBodyEnd = findMatchingDelimiter(openSig: catchBodyStart, open: "{", close: "}") {
                                end = catchBodyEnd
                            }
                        }
                        if let maybeFinally = sigToken(end + 1),
                           maybeFinally.kind == .identifier,
                           maybeFinally.text == "finally",
                           let finallyEnd = findMatchingDelimiter(openSig: end + 2, open: "{", close: "}") {
                            end = finallyEnd
                        }
                        return end
                    }
                default:
                    if let colon = sigToken(startSig + 1), colon.kind == .punctuator, colon.text == ":" {
                        return findSingleStatementEnd(startingAt: startSig + 2)
                    }
                }
            }

            var parenDepth = 0
            var bracketDepth = 0
            var braceDepth = 0
            var cursor = startSig
            while cursor < sigIndices.count {
                let tok = tokens[sigIndices[cursor]]
                if parenDepth == 0 && bracketDepth == 0 && braceDepth == 0 {
                    if tok.kind == .punctuator && tok.text == ";" {
                        return cursor
                    }
                    if tok.kind == .punctuator && tok.text == "}" {
                        return max(startSig, cursor - 1)
                    }
                    if cursor > startSig && hasLineTerminatorBetween(cursor - 1, cursor) {
                        let prev = tokens[sigIndices[cursor - 1]]
                        if prev.kind == .identifier && asiRestrictedKeywords.contains(prev.text) {
                            return cursor - 1
                        }
                        let prevContinues = asiPrevContinuationTokens.contains(prev.text)
                        let nextContinues = asiNextContinuationTokens.contains(tok.text)
                        if !prevContinues && !nextContinues {
                            return cursor - 1
                        }
                    }
                }

                if tok.kind == .templateHead {
                    braceDepth += 1
                } else if tok.kind == .templateTail {
                    braceDepth = max(0, braceDepth - 1)
                } else if tok.kind == .punctuator {
                    switch tok.text {
                    case "(": parenDepth += 1
                    case ")": parenDepth = max(0, parenDepth - 1)
                    case "[": bracketDepth += 1
                    case "]": bracketDepth = max(0, bracketDepth - 1)
                    case "{": braceDepth += 1
                    case "}": braceDepth = max(0, braceDepth - 1)
                    default: break
                    }
                }
                cursor += 1
            }
            return sigIndices.count - 1
        }

        func injectAfterBrace(sigIndex: Int) {
            let tokIdx = sigIndices[sigIndex]
            guard injectedBraces.insert(tokIdx).inserted else { return }
            insertAfter[tokIdx, default: []].append(" \(checkCall) ")
        }

        func wrapStatement(startSig: Int, endSig: Int) {
            let startTok = sigIndices[startSig]
            let endTok = sigIndices[endSig]
            insertBefore[startTok, default: []].append("{ \(checkCall) ")
            insertAfter[endTok, default: []].insert(" }", at: 0)
        }

        for s in 0..<sigIndices.count {
            let tok = tokens[sigIndices[s]]

            // Arrow function block body: `=> {`
            if tok.kind == .punctuator && tok.text == "=>" {
                if let next = sigToken(s + 1), next.kind == .punctuator, next.text == "{" {
                    injectAfterBrace(sigIndex: s + 1)
                }
                continue
            }

            guard tok.kind == .identifier, !isPrecededByDot(s) else { continue }

            switch tok.text {
            case "while":
                guard !doWhileHeaderSigs.contains(s) else { continue }
                guard let closeParen = findMatchingDelimiter(openSig: s + 1, open: "(", close: ")") else {
                    continue
                }
                let bodySig = closeParen + 1
                guard let bodyTok = sigToken(bodySig) else { continue }
                if bodyTok.kind == .punctuator && bodyTok.text == "{" {
                    injectAfterBrace(sigIndex: bodySig)
                } else {
                    let endSig = findSingleStatementEnd(startingAt: bodySig)
                    wrapStatement(startSig: bodySig, endSig: endSig)
                }

            case "for":
                var openParenSig = s + 1
                if let maybeAwait = sigToken(openParenSig),
                   maybeAwait.kind == .identifier,
                   maybeAwait.text == "await" {
                    openParenSig += 1
                }
                guard let closeParen = findMatchingDelimiter(openSig: openParenSig, open: "(", close: ")") else {
                    continue
                }
                let bodySig = closeParen + 1
                guard let bodyTok = sigToken(bodySig) else { continue }
                if bodyTok.kind == .punctuator && bodyTok.text == "{" {
                    injectAfterBrace(sigIndex: bodySig)
                } else {
                    let endSig = findSingleStatementEnd(startingAt: bodySig)
                    wrapStatement(startSig: bodySig, endSig: endSig)
                }

            case "do":
                let bodySig = s + 1
                guard let bodyTok = sigToken(bodySig) else { continue }
                if bodyTok.kind == .punctuator && bodyTok.text == "{" {
                    injectAfterBrace(sigIndex: bodySig)
                    if let closeBrace = findMatchingDelimiter(openSig: bodySig, open: "{", close: "}"),
                       let maybeWhile = sigToken(closeBrace + 1),
                       maybeWhile.kind == .identifier,
                       maybeWhile.text == "while" {
                        doWhileHeaderSigs.insert(closeBrace + 1)
                    }
                } else {
                    // Reject object key `{ do: 1 }`
                    if bodyTok.kind == .punctuator && bodyTok.text == ":" {
                        continue
                    }
                    let endSig = findSingleStatementEnd(startingAt: bodySig)
                    wrapStatement(startSig: bodySig, endSig: endSig)
                    if let maybeWhile = sigToken(endSig + 1),
                       maybeWhile.kind == .identifier,
                       maybeWhile.text == "while" {
                        doWhileHeaderSigs.insert(endSig + 1)
                    }
                }

            case "function":
                var cursor = s + 1
                if let star = sigToken(cursor), star.kind == .punctuator, star.text == "*" {
                    cursor += 1
                }
                if let name = sigToken(cursor), name.kind == .identifier {
                    cursor += 1
                }
                guard let closeParen = findMatchingDelimiter(openSig: cursor, open: "(", close: ")"),
                      let openBrace = sigToken(closeParen + 1),
                      openBrace.kind == .punctuator,
                      openBrace.text == "{" else {
                    continue
                }
                injectAfterBrace(sigIndex: closeParen + 1)

            default:
                break
            }
        }

        var output = ""
        output.reserveCapacity(script.count + (insertBefore.count + insertAfter.count) * 24)
        for (idx, tok) in tokens.enumerated() {
            if let prefixes = insertBefore[idx] {
                for prefix in prefixes {
                    output.append(prefix)
                }
            }
            output.append(tok.text)
            if let suffixes = insertAfter[idx] {
                for suffix in suffixes {
                    output.append(suffix)
                }
            }
        }
        return output
    }

    private static func tokenize(_ source: String) -> [Token] {
        let scalars = Array(source.unicodeScalars)
        let count = scalars.count
        var i = 0
        var tokens: [Token] = []
        tokens.reserveCapacity(max(16, count / 4))

        var lastSig: Token?
        var prevOfLastSig: Token?
        var parenIsControlStack: [Bool] = []
        var lastCloseParenWasControl = false
        var braceDepth = 0
        var templateBraceDepthStack: [Int] = []

        func isLineTerminator(_ s: UnicodeScalar) -> Bool {
            s == "\n" || s == "\r" || s == "\u{2028}" || s == "\u{2029}"
        }

        func isWhitespace(_ s: UnicodeScalar) -> Bool {
            s == " " || s == "\t" || s == "\u{000B}" || s == "\u{000C}"
                || s == "\u{00A0}" || s == "\u{FEFF}" || isLineTerminator(s)
        }

        func isIdentifierStart(_ s: UnicodeScalar) -> Bool {
            let v = s.value
            if (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A) || v == 0x5F || v == 0x24 {
                return true
            }
            return v > 0x7F && CharacterSet.letters.contains(s)
        }

        func isIdentifierPart(_ s: UnicodeScalar) -> Bool {
            let v = s.value
            if isIdentifierStart(s) || (v >= 0x30 && v <= 0x39) {
                return true
            }
            return v > 0x7F && (CharacterSet.alphanumerics.contains(s) || s == "\u{200C}" || s == "\u{200D}")
        }

        func isDigit(_ s: UnicodeScalar) -> Bool {
            s.value >= 0x30 && s.value <= 0x39
        }

        func sliceString(_ start: Int, _ end: Int) -> String {
            String(String.UnicodeScalarView(scalars[start..<end]))
        }

        func recordSignificant(_ token: Token) {
            prevOfLastSig = lastSig
            lastSig = token
        }

        func canStartRegex() -> Bool {
            guard let prev = lastSig else { return true }
            switch prev.kind {
            case .number, .string, .templateNoSub, .templateTail, .regex:
                return false
            case .templateHead, .templateMiddle:
                return true
            case .identifier:
                if let beforePrev = prevOfLastSig,
                   beforePrev.kind == .punctuator,
                   beforePrev.text == "." || beforePrev.text == "?." {
                    return false
                }
                return regexPrecedingKeywords.contains(prev.text)
            case .punctuator:
                switch prev.text {
                case ")":
                    return lastCloseParenWasControl
                case "]", "++", "--":
                    return false
                default:
                    return true
                }
            case .whitespace, .comment:
                return true
            }
        }

        func scanTemplate(from start: Int, isHead: Bool) -> Token {
            var cursor = start + 1
            var hasNL = false
            var escaped = false
            while cursor < count {
                let s = scalars[cursor]
                if isLineTerminator(s) { hasNL = true }
                if escaped {
                    escaped = false
                    cursor += 1
                    continue
                }
                if s == "\\" {
                    escaped = true
                    cursor += 1
                    continue
                }
                if s == "`" {
                    cursor += 1
                    i = cursor
                    return Token(
                        kind: isHead ? .templateNoSub : .templateTail,
                        text: sliceString(start, cursor),
                        containsLineTerminator: hasNL
                    )
                }
                if s == "$", cursor + 1 < count, scalars[cursor + 1] == "{" {
                    cursor += 2
                    i = cursor
                    templateBraceDepthStack.append(braceDepth)
                    braceDepth += 1
                    return Token(
                        kind: isHead ? .templateHead : .templateMiddle,
                        text: sliceString(start, cursor),
                        containsLineTerminator: hasNL
                    )
                }
                cursor += 1
            }
            i = cursor
            return Token(
                kind: isHead ? .templateNoSub : .templateTail,
                text: sliceString(start, cursor),
                containsLineTerminator: hasNL
            )
        }

        while i < count {
            let ch = scalars[i]

            // 1. Whitespace
            if isWhitespace(ch) {
                let start = i
                var hasNL = false
                while i < count && isWhitespace(scalars[i]) {
                    if isLineTerminator(scalars[i]) { hasNL = true }
                    i += 1
                }
                tokens.append(Token(kind: .whitespace, text: sliceString(start, i), containsLineTerminator: hasNL))
                continue
            }

            // 2. Comments (`//` and `/* ... */`)
            if ch == "/", i + 1 < count, scalars[i + 1] == "/" {
                let start = i
                i += 2
                while i < count && !isLineTerminator(scalars[i]) {
                    i += 1
                }
                tokens.append(Token(kind: .comment, text: sliceString(start, i), containsLineTerminator: false))
                continue
            }
            if ch == "/", i + 1 < count, scalars[i + 1] == "*" {
                let start = i
                i += 2
                var hasNL = false
                while i < count {
                    if isLineTerminator(scalars[i]) { hasNL = true }
                    if scalars[i] == "*", i + 1 < count, scalars[i + 1] == "/" {
                        i += 2
                        break
                    }
                    i += 1
                }
                tokens.append(Token(kind: .comment, text: sliceString(start, i), containsLineTerminator: hasNL))
                continue
            }

            // 3. String literals (`'...'` and `"..."`)
            if ch == "\"" || ch == "'" {
                let quote = ch
                let start = i
                i += 1
                var escaped = false
                var hasNL = false
                while i < count {
                    let c = scalars[i]
                    if isLineTerminator(c) { hasNL = true }
                    if escaped {
                        escaped = false
                    } else if c == "\\" {
                        escaped = true
                    } else if c == quote {
                        i += 1
                        break
                    }
                    i += 1
                }
                let tok = Token(kind: .string, text: sliceString(start, i), containsLineTerminator: hasNL)
                tokens.append(tok)
                recordSignificant(tok)
                lastCloseParenWasControl = false
                continue
            }

            // 4. Template literals (`` `...` ``)
            if ch == "`" {
                let tok = scanTemplate(from: i, isHead: true)
                tokens.append(tok)
                recordSignificant(tok)
                lastCloseParenWasControl = false
                continue
            }

            // 5. Closing `}` of a template expression `${ ... }`
            if ch == "}", let expectedDepth = templateBraceDepthStack.last, expectedDepth == braceDepth - 1 {
                templateBraceDepthStack.removeLast()
                braceDepth -= 1
                let tok = scanTemplate(from: i, isHead: false)
                tokens.append(tok)
                recordSignificant(tok)
                lastCloseParenWasControl = false
                continue
            }

            // 6. Regular expression literals (`/pattern/flags`)
            if ch == "/" && canStartRegex() {
                let start = i
                var cursor = i + 1
                var escaped = false
                var inCharClass = false
                var closed = false
                while cursor < count {
                    let c = scalars[cursor]
                    if isLineTerminator(c) {
                        break
                    }
                    if escaped {
                        escaped = false
                    } else if c == "\\" {
                        escaped = true
                    } else if c == "[" {
                        inCharClass = true
                    } else if c == "]" {
                        inCharClass = false
                    } else if c == "/" && !inCharClass {
                        cursor += 1
                        while cursor < count && isIdentifierPart(scalars[cursor]) {
                            cursor += 1
                        }
                        closed = true
                        break
                    }
                    cursor += 1
                }
                if closed {
                    i = cursor
                    let tok = Token(kind: .regex, text: sliceString(start, i), containsLineTerminator: false)
                    tokens.append(tok)
                    recordSignificant(tok)
                    lastCloseParenWasControl = false
                    continue
                }
            }

            // 7. Identifiers & keywords
            if isIdentifierStart(ch) {
                let start = i
                i += 1
                while i < count && isIdentifierPart(scalars[i]) {
                    i += 1
                }
                let tok = Token(kind: .identifier, text: sliceString(start, i), containsLineTerminator: false)
                tokens.append(tok)
                recordSignificant(tok)
                lastCloseParenWasControl = false
                continue
            }

            // 8. Numbers
            if isDigit(ch) || (ch == "." && i + 1 < count && isDigit(scalars[i + 1])) {
                let start = i
                i += 1
                while i < count {
                    let c = scalars[i]
                    if isDigit(c) || isIdentifierPart(c) || c == "." || c == "_" {
                        i += 1
                    } else if (c == "+" || c == "-"),
                              i > start,
                              (scalars[i - 1] == "e" || scalars[i - 1] == "E") {
                        i += 1
                    } else {
                        break
                    }
                }
                let tok = Token(kind: .number, text: sliceString(start, i), containsLineTerminator: false)
                tokens.append(tok)
                recordSignificant(tok)
                lastCloseParenWasControl = false
                continue
            }

            // 9. Punctuators (longest-match for multi-char JS operators)
            let start = i
            let remaining = count - i
            let text: String
            if remaining >= 4, sliceString(i, i + 4) == ">>>=" {
                i += 4
                text = ">>>="
            } else if remaining >= 3, [
                "===", "!==", ">>>", "...", "<<=", ">>=", "**=", "&&=", "||=", "??=",
            ].contains(sliceString(i, i + 3)) {
                text = sliceString(i, i + 3)
                i += 3
            } else if remaining >= 2, [
                "=>", "++", "--", "==", "!=", "<=", ">=", "&&", "||", "??",
                "**", "<<", ">>", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "?.",
            ].contains(sliceString(i, i + 2)) {
                text = sliceString(i, i + 2)
                i += 2
            } else {
                i += 1
                text = sliceString(start, i)
            }

            let isControlOpenParen: Bool
            if text == "(" {
                if let prev = lastSig,
                   prev.kind == .identifier,
                   controlConditionKeywords.contains(prev.text),
                   !(prevOfLastSig?.kind == .punctuator && (prevOfLastSig?.text == "." || prevOfLastSig?.text == "?.")) {
                    isControlOpenParen = true
                } else {
                    isControlOpenParen = false
                }
                parenIsControlStack.append(isControlOpenParen)
                lastCloseParenWasControl = false
            } else if text == ")" {
                lastCloseParenWasControl = parenIsControlStack.popLast() ?? false
            } else {
                if text == "{" {
                    braceDepth += 1
                } else if text == "}" {
                    braceDepth = max(0, braceDepth - 1)
                }
                lastCloseParenWasControl = false
            }

            let tok = Token(kind: .punctuator, text: text, containsLineTerminator: false)
            tokens.append(tok)
            recordSignificant(tok)
        }

        return tokens
    }
}

/// Executes a user-authored JavaScript override script (`function main(config)`)
/// inside an isolated `JavaScriptCore` VM with zero host bindings, pure-Swift
/// lexer-aware loop/recursion watchdog termination, and strict post-execution security validation.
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
        let timeoutMilliseconds = Int((timeoutSeconds * 1_000.0).rounded())
        let timeoutToken = "__AETHER_JS_TIMEOUT_\(UUID().uuidString)__"
        let instrumentedScript = JSLexerWatchdogInstrumenter.instrument(script)

        let wrapper = """
        (function() {
          "use strict";
          const __aetherNow = Date.now;
          const __aetherErr = Error;
          const __aetherJSONParse = JSON.parse;
          const __aetherJSONStringify = JSON.stringify;
          const __aetherDeadline = __aetherNow() + \(timeoutMilliseconds);
          const __aetherTimeoutToken = "\(timeoutToken)";
          let __aetherTimedOut = false;
          const __aetherCheck = function() {
            if (__aetherTimedOut || __aetherNow() > __aetherDeadline) {
              __aetherTimedOut = true;
              throw new __aetherErr(__aetherTimeoutToken);
            }
          };
          return (function() {
            \(instrumentedScript)
            if (typeof main !== "function") {
              throw new __aetherErr("Override script must define function main(config).");
            }
            const __input = __aetherJSONParse(\(escapedBaseJSON));
            const __output = main(__input);
            if (__aetherTimedOut) {
              throw new __aetherErr(__aetherTimeoutToken);
            }
            if (!__output || typeof __output !== "object" || Array.isArray(__output)) {
              throw new __aetherErr("main(config) must return a configuration object.");
            }
            return __aetherJSONStringify(__output);
          })();
        })();
        """

        let resultValue: JSValue? = context.evaluateScript(wrapper)

        if let err = jsExceptionMessage {
            if err.contains(timeoutToken) {
                return ProfileTransformOutcome(yaml: baseYAML, diagnostic: .jsScriptTimedOut)
            }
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
