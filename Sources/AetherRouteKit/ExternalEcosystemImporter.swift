import Foundation

// MARK: - Migration Report & Ecosystem Module Models

public enum ExternalEcosystemFormat: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case surgeModule = "surge-module"
    case stashOverride = "stash-override"
    case singBoxJSON = "sing-box-json"
    case surgeConf = "surge-conf"
}

public struct ImportMigrationItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public enum Status: String, Codable, Equatable, Hashable, Sendable {
        case converted
        case partial
        case skipped
    }

    public let id: UUID
    public let section: String
    public let status: Status
    public let summary: String
    public let detail: String?

    public init(
        id: UUID = UUID(),
        section: String,
        status: Status,
        summary: String,
        detail: String? = nil
    ) {
        self.id = id
        self.section = section
        self.status = status
        self.summary = summary
        self.detail = detail
    }
}

public struct ImportMigrationReport: Codable, Equatable, Hashable, Sendable {
    public let sourceFormat: ExternalEcosystemFormat
    public let sourceName: String?
    public let sourceDescription: String?
    public let convertedNodeCount: Int
    public let convertedGroupCount: Int
    public let convertedRuleCount: Int
    public let convertedHostCount: Int
    public let convertedURLRewriteCount: Int
    public let convertedHeaderRewriteCount: Int
    public let convertedMITMHostCount: Int
    public let convertedScriptCount: Int
    public let skippedCount: Int
    public let items: [ImportMigrationItem]
    public let warnings: [String]

    public init(
        sourceFormat: ExternalEcosystemFormat,
        sourceName: String? = nil,
        sourceDescription: String? = nil,
        convertedNodeCount: Int = 0,
        convertedGroupCount: Int = 0,
        convertedRuleCount: Int = 0,
        convertedHostCount: Int = 0,
        convertedURLRewriteCount: Int = 0,
        convertedHeaderRewriteCount: Int = 0,
        convertedMITMHostCount: Int = 0,
        convertedScriptCount: Int = 0,
        skippedCount: Int = 0,
        items: [ImportMigrationItem] = [],
        warnings: [String] = []
    ) {
        self.sourceFormat = sourceFormat
        self.sourceName = sourceName
        self.sourceDescription = sourceDescription
        self.convertedNodeCount = convertedNodeCount
        self.convertedGroupCount = convertedGroupCount
        self.convertedRuleCount = convertedRuleCount
        self.convertedHostCount = convertedHostCount
        self.convertedURLRewriteCount = convertedURLRewriteCount
        self.convertedHeaderRewriteCount = convertedHeaderRewriteCount
        self.convertedMITMHostCount = convertedMITMHostCount
        self.convertedScriptCount = convertedScriptCount
        self.skippedCount = skippedCount
        self.items = items
        self.warnings = warnings
    }

    public var totalConvertedCount: Int {
        convertedNodeCount
            + convertedGroupCount
            + convertedRuleCount
            + convertedHostCount
            + convertedURLRewriteCount
            + convertedHeaderRewriteCount
            + convertedMITMHostCount
            + convertedScriptCount
    }
}

public struct ImportedEcosystemModule: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var description: String
    public var sourceFormat: ExternalEcosystemFormat
    public var isEnabled: Bool
    public var importedAt: Date
    public var rules: [String]
    public var hosts: [String: String]
    public var mitmHostnames: [String]
    public var excludedMITMHostnames: [String]
    public var urlRewrites: [MITMURLRewriteRule]
    public var headerRewrites: [MITMHeaderBodyRewriteRule]
    public var scripts: [MITMJSScriptRule]
    public var dnsNameservers: [String]
    public var report: ImportMigrationReport

    public init(
        id: UUID = UUID(),
        name: String,
        description: String = "",
        sourceFormat: ExternalEcosystemFormat,
        isEnabled: Bool = true,
        importedAt: Date = .now,
        rules: [String] = [],
        hosts: [String: String] = [:],
        mitmHostnames: [String] = [],
        excludedMITMHostnames: [String] = [],
        urlRewrites: [MITMURLRewriteRule] = [],
        headerRewrites: [MITMHeaderBodyRewriteRule] = [],
        scripts: [MITMJSScriptRule] = [],
        dnsNameservers: [String] = [],
        report: ImportMigrationReport
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.sourceFormat = sourceFormat
        self.isEnabled = isEnabled
        self.importedAt = importedAt
        self.rules = rules
        self.hosts = hosts
        self.mitmHostnames = mitmHostnames
        self.excludedMITMHostnames = excludedMITMHostnames
        self.urlRewrites = urlRewrites
        self.headerRewrites = headerRewrites
        self.scripts = scripts
        self.dnsNameservers = dnsNameservers
        self.report = report
    }
}

public struct SingBoxConversionResult: Equatable, Sendable {
    public let yaml: String
    public let nodes: [AetherNode]
    public let report: ImportMigrationReport

    public init(yaml: String, nodes: [AetherNode], report: ImportMigrationReport) {
        self.yaml = yaml
        self.nodes = nodes
        self.report = report
    }
}

public struct SurgeConfigConversionResult: Equatable, Sendable {
    public let yaml: String
    public let nodes: [AetherNode]
    public let extractedModule: ImportedEcosystemModule?
    public let report: ImportMigrationReport

    public init(
        yaml: String,
        nodes: [AetherNode],
        extractedModule: ImportedEcosystemModule? = nil,
        report: ImportMigrationReport
    ) {
        self.yaml = yaml
        self.nodes = nodes
        self.extractedModule = extractedModule
        self.report = report
    }
}

public enum ExternalEcosystemImportError: LocalizedError, Equatable, Sendable {
    case emptyInput
    case inputTooLarge(Int)
    case invalidFormat(String)
    case noSupportedContent
    case forbiddenExecutableDirective(String)

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "The imported file is empty."
        case let .inputTooLarge(bytes):
            return "The imported file exceeds the maximum allowed size (\(bytes) bytes)."
        case let .invalidFormat(detail):
            return "Could not parse the imported configuration: \(detail)"
        case .noSupportedContent:
            return "No supported nodes, rules, or rewrites were found in the imported file."
        case let .forbiddenExecutableDirective(key):
            return "The imported file contains a disallowed executable directive (\(key))."
        }
    }
}

// MARK: - Importer & Multi-Format Conversion Engine

public enum ExternalEcosystemImporter {
    public static let maximumInputBytes = 4 * 1_024 * 1_024
    private static let maximumRulesPerImport = 10_000
    private static let maximumRewritesPerImport = 256
    private static let maximumScriptsPerImport = 64

    private static let supportedClashRulePrefixes: Set<String> = [
        "DOMAIN",
        "DOMAIN-SUFFIX",
        "DOMAIN-KEYWORD",
        "DOMAIN-REGEX",
        "GEOSITE",
        "GEOIP",
        "IP-CIDR",
        "IP-CIDR6",
        "SRC-IP-CIDR",
        "DST-PORT",
        "SRC-PORT",
        "PROCESS-NAME",
        "PROCESS-PATH",
        "RULE-SET",
        "MATCH",
    ]

    // MARK: - Format Detection

    public static func detectFormat(
        text: String,
        fileExtension: String? = nil
    ) -> ExternalEcosystemFormat? {
        let ext = fileExtension?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if ext == "sgmodule" {
            return .surgeModule
        }
        if ext == "stoverride" {
            return .stashOverride
        }
        if isSingBoxJSON(text) {
            return .singBoxJSON
        }
        if looksLikeSurgeModule(text) {
            return .surgeModule
        }
        if looksLikeSurgeConfig(text) {
            return .surgeConf
        }
        if looksLikeStashOverride(text) {
            return .stashOverride
        }
        return nil
    }

    public static func isSingBoxJSON(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"),
              trimmed.utf8.count <= maximumInputBytes,
              let data = trimmed.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              root["proxies"] == nil,
              root["proxy-providers"] == nil,
              root["servers"] == nil,
              let outbounds = root["outbounds"] as? [[String: Any]],
              !outbounds.isEmpty else {
            return false
        }
        return true
    }

    public static func looksLikeSurgeConfig(_ text: String) -> Bool {
        var sawProxy = false
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("["), line.hasSuffix("]") {
                let header = String(line.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespaces)
                    .lowercased()
                if header == "proxy" {
                    sawProxy = true
                    break
                }
            }
        }
        return sawProxy
    }

    public static func looksLikeSurgeModule(_ text: String) -> Bool {
        var sawModuleMetadata = false
        var sawModuleSection = false
        var sawProxySection = false
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("#!name=") || line.hasPrefix("#!desc=") {
                sawModuleMetadata = true
            }
            if line.hasPrefix("["), line.hasSuffix("]") {
                let header = String(line.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespaces)
                    .lowercased()
                if header == "proxy" {
                    sawProxySection = true
                } else if ["rule", "url rewrite", "header rewrite", "mitm", "script", "host"].contains(header) {
                    sawModuleSection = true
                }
            }
        }
        return !sawProxySection && (sawModuleMetadata || sawModuleSection)
    }

    public static func looksLikeStashOverride(_ text: String) -> Bool {
        let lower = text.lowercased()
        let hasTopLevelStashSection = lower.contains("\nhttp:") || lower.hasPrefix("http:")
            || lower.contains("\nrules:") || lower.hasPrefix("rules:")
        let hasClashProxies = lower.contains("\nproxies:") || lower.hasPrefix("proxies:")
        return hasTopLevelStashSection && !hasClashProxies
    }

    // MARK: - 1. Surge .sgmodule Parser

    public static func parseSurgeModule(
        _ text: String,
        fallbackName: String = "Imported Surge Module"
    ) throws -> ImportedEcosystemModule {
        try validateInputSize(text)

        var name = fallbackName
        var desc = ""
        var currentSection = ""

        var rules: [String] = []
        var hosts: [String: String] = [:]
        var mitmHostnames: [String] = []
        var excludedMITMHostnames: [String] = []
        var urlRewrites: [MITMURLRewriteRule] = []
        var headerRewrites: [MITMHeaderBodyRewriteRule] = []
        var scripts: [MITMJSScriptRule] = []
        var items: [ImportMigrationItem] = []
        var warnings: [String] = []
        var skippedCount = 0

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }

            if line.hasPrefix("#!name=") {
                let candidate = String(line.dropFirst("#!name=".count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty { name = candidate }
                continue
            }
            if line.hasPrefix("#!desc=") {
                desc = String(line.dropFirst("#!desc=".count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                continue
            }
            if line.hasPrefix("#") || line.hasPrefix("//") || line.hasPrefix(";") {
                continue
            }
            if line.hasPrefix("["), line.hasSuffix("]") {
                currentSection = String(line.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespaces)
                    .lowercased()
                continue
            }

            switch currentSection {
            case "rule":
                if rules.count >= maximumRulesPerImport {
                    skippedCount += 1
                    continue
                }
                if let converted = convertSurgeRuleLine(line) {
                    rules.append(converted)
                } else {
                    skippedCount += 1
                    warnings.append("Skipped unsupported Surge rule: \(line)")
                    items.append(ImportMigrationItem(
                        section: "Rule",
                        status: .skipped,
                        summary: line,
                        detail: "Rule type is not supported by the Clash/AetherRoute rule engine."
                    ))
                }

            case "url rewrite":
                if urlRewrites.count >= maximumRewritesPerImport {
                    skippedCount += 1
                    continue
                }
                if let rewrite = parseSurgeURLRewriteLine(line) {
                    urlRewrites.append(rewrite)
                } else {
                    skippedCount += 1
                    warnings.append("Skipped unsupported URL Rewrite: \(line)")
                    items.append(ImportMigrationItem(
                        section: "URL Rewrite",
                        status: .skipped,
                        summary: line,
                        detail: "Unrecognized rewrite action or invalid regular expression."
                    ))
                }

            case "header rewrite":
                if headerRewrites.count >= maximumRewritesPerImport {
                    skippedCount += 1
                    continue
                }
                if let headerRule = parseSurgeHeaderRewriteLine(line) {
                    headerRewrites.append(headerRule)
                } else {
                    skippedCount += 1
                    warnings.append("Skipped unsupported Header Rewrite: \(line)")
                    items.append(ImportMigrationItem(
                        section: "Header Rewrite",
                        status: .skipped,
                        summary: line,
                        detail: "Could not map header rewrite directive."
                    ))
                }

            case "mitm":
                let parsed = parseSurgeMITMLine(line)
                for host in parsed.included where !mitmHostnames.contains(host) {
                    mitmHostnames.append(host)
                }
                for excluded in parsed.excluded where !excludedMITMHostnames.contains(excluded) {
                    excludedMITMHostnames.append(excluded)
                }

            case "script":
                if scripts.count >= maximumScriptsPerImport {
                    skippedCount += 1
                    continue
                }
                if let parsedScript = parseSurgeScriptLine(line) {
                    scripts.append(parsedScript.rule)
                    if let warning = parsedScript.warning {
                        warnings.append(warning)
                        items.append(ImportMigrationItem(
                            section: "Script",
                            status: .partial,
                            summary: parsedScript.rule.name,
                            detail: warning
                        ))
                    }
                } else {
                    skippedCount += 1
                    warnings.append("Skipped unsupported Script entry: \(line)")
                    items.append(ImportMigrationItem(
                        section: "Script",
                        status: .skipped,
                        summary: line,
                        detail: "Only http-request and http-response scripts are supported."
                    ))
                }

            case "host":
                if let (domain, value) = parseSurgeHostLine(line) {
                    hosts[domain] = value
                } else {
                    skippedCount += 1
                    warnings.append("Skipped unsupported Host entry: \(line)")
                }

            default:
                break
            }
        }

        let report = ImportMigrationReport(
            sourceFormat: .surgeModule,
            sourceName: name,
            sourceDescription: desc.isEmpty ? nil : desc,
            convertedRuleCount: rules.count,
            convertedHostCount: hosts.count,
            convertedURLRewriteCount: urlRewrites.count,
            convertedHeaderRewriteCount: headerRewrites.count,
            convertedMITMHostCount: mitmHostnames.count,
            convertedScriptCount: scripts.count,
            skippedCount: skippedCount,
            items: items,
            warnings: warnings
        )

        guard report.totalConvertedCount > 0 else {
            throw ExternalEcosystemImportError.noSupportedContent
        }

        return ImportedEcosystemModule(
            name: name,
            description: desc,
            sourceFormat: .surgeModule,
            rules: rules,
            hosts: hosts,
            mitmHostnames: mitmHostnames,
            excludedMITMHostnames: excludedMITMHostnames,
            urlRewrites: urlRewrites,
            headerRewrites: headerRewrites,
            scripts: scripts,
            report: report
        )
    }

    // MARK: - 2. Stash .stoverride Parser

    public static func parseStashOverride(
        _ text: String,
        fallbackName: String = "Imported Stash Override"
    ) throws -> ImportedEcosystemModule {
        try validateInputSize(text)

        var name = fallbackName
        var desc = ""
        var rules: [String] = []
        var hosts: [String: String] = [:]
        var dnsNameservers: [String] = []
        var mitmHostnames: [String] = []
        var excludedMITMHostnames: [String] = []
        var urlRewrites: [MITMURLRewriteRule] = []
        var scripts: [MITMJSScriptRule] = []
        var items: [ImportMigrationItem] = []
        var warnings: [String] = []
        var skippedCount = 0

        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var topSection = ""
        var subSection = ""
        var pendingScriptDict: [String: String]?

        func flushPendingScript() {
            guard let dict = pendingScriptDict else { return }
            pendingScriptDict = nil
            guard scripts.count < maximumScriptsPerImport else {
                skippedCount += 1
                return
            }
            let pattern = (dict["match"] ?? dict["pattern"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let scriptName = (dict["name"] ?? "Stash Script \(scripts.count + 1)")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let rawType = (dict["type"] ?? "response").lowercased()
            let hook: MITMScriptHook = rawType.contains("req") ? .httpRequest : .httpResponse
            let timeout = max(1, min(2_000, Int(dict["timeout"] ?? "") ?? 500))
            guard !pattern.isEmpty, isValidRegex(pattern) else {
                skippedCount += 1
                warnings.append("Skipped Stash script '\(scriptName)' with invalid pattern.")
                return
            }
            let sourceRef = dict["script-path"] ?? dict["argument"] ?? ""
            let body = sourceRef.isEmpty
                ? "// Imported from Stash override (\(scriptName))\n$done({});"
                : "// Imported from Stash override (\(scriptName))\n// External source: \(sourceRef)\n$done({});"
            scripts.append(MITMJSScriptRule(
                name: scriptName,
                hook: hook,
                urlPattern: pattern,
                scriptBody: body,
                timeoutMs: timeout
            ))
            if !sourceRef.isEmpty {
                let warn = "External script '\(scriptName)' imported as sandbox stub; paste inline script body to activate."
                warnings.append(warn)
                items.append(ImportMigrationItem(section: "http.script", status: .partial, summary: scriptName, detail: warn))
            }
        }

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let indent = rawLine.prefix { $0 == " " }.count

            if indent == 0 {
                flushPendingScript()
                subSection = ""
                guard let colon = trimmed.firstIndex(of: ":") else { continue }
                let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                let value = unquoteYAML(String(trimmed[trimmed.index(after: colon)...]))
                if ["command", "exec", "external-ui-url"].contains(key) {
                    throw ExternalEcosystemImportError.forbiddenExecutableDirective(key)
                }
                switch key {
                case "name":
                    if !value.isEmpty { name = value }
                    topSection = ""
                case "desc", "description":
                    desc = value
                    topSection = ""
                case "rules", "hosts", "dns", "http":
                    topSection = key
                default:
                    topSection = key
                }
                continue
            }

            switch topSection {
            case "rules":
                guard trimmed.hasPrefix("- ") else { continue }
                let rawRule = unquoteYAML(String(trimmed.dropFirst(2)))
                if rules.count < maximumRulesPerImport, let converted = convertSurgeRuleLine(rawRule) {
                    rules.append(converted)
                } else {
                    skippedCount += 1
                    warnings.append("Skipped unsupported Stash rule: \(rawRule)")
                }

            case "hosts":
                guard let colon = trimmed.firstIndex(of: ":") else { continue }
                let host = unquoteYAML(String(trimmed[..<colon]))
                let val = unquoteYAML(String(trimmed[trimmed.index(after: colon)...]))
                if !host.isEmpty && !val.isEmpty {
                    hosts[host] = val
                }

            case "dns":
                if !trimmed.hasPrefix("- "), let colon = trimmed.firstIndex(of: ":") {
                    subSection = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                } else if trimmed.hasPrefix("- "), ["nameserver", "fallback", "default-nameserver"].contains(subSection) {
                    let ns = unquoteYAML(String(trimmed.dropFirst(2)))
                    if !ns.isEmpty && !dnsNameservers.contains(ns) {
                        dnsNameservers.append(ns)
                    }
                }

            case "http":
                if indent <= 2, !trimmed.hasPrefix("- "), let colon = trimmed.firstIndex(of: ":") {
                    flushPendingScript()
                    subSection = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                    continue
                }
                switch subSection {
                case "mitm":
                    guard trimmed.hasPrefix("- ") else { continue }
                    let rawHost = unquoteYAML(String(trimmed.dropFirst(2)))
                    if rawHost.hasPrefix("-") {
                        let excluded = String(rawHost.dropFirst()).trimmingCharacters(in: .whitespaces)
                        if !excluded.isEmpty && !excludedMITMHostnames.contains(excluded) {
                            excludedMITMHostnames.append(excluded)
                        }
                    } else if !rawHost.isEmpty && !mitmHostnames.contains(rawHost) {
                        mitmHostnames.append(rawHost)
                    }

                case "rewrite":
                    guard trimmed.hasPrefix("- ") else { continue }
                    let rewriteLine = unquoteYAML(String(trimmed.dropFirst(2)))
                    if urlRewrites.count < maximumRewritesPerImport,
                       let rule = parseSurgeURLRewriteLine(rewriteLine) {
                        urlRewrites.append(rule)
                    } else {
                        skippedCount += 1
                        warnings.append("Skipped unsupported Stash rewrite: \(rewriteLine)")
                    }

                case "script":
                    if trimmed.hasPrefix("- ") {
                        flushPendingScript()
                        pendingScriptDict = [:]
                        let rest = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                        if let colon = rest.firstIndex(of: ":") {
                            let k = String(rest[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                            let v = unquoteYAML(String(rest[rest.index(after: colon)...]))
                            pendingScriptDict?[k] = v
                        }
                    } else if let colon = trimmed.firstIndex(of: ":") {
                        let k = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                        let v = unquoteYAML(String(trimmed[trimmed.index(after: colon)...]))
                        pendingScriptDict?[k] = v
                    }

                default:
                    break
                }

            default:
                break
            }
        }
        flushPendingScript()

        let report = ImportMigrationReport(
            sourceFormat: .stashOverride,
            sourceName: name,
            sourceDescription: desc.isEmpty ? nil : desc,
            convertedRuleCount: rules.count,
            convertedHostCount: hosts.count,
            convertedURLRewriteCount: urlRewrites.count,
            convertedMITMHostCount: mitmHostnames.count,
            convertedScriptCount: scripts.count,
            skippedCount: skippedCount,
            items: items,
            warnings: warnings
        )

        guard report.totalConvertedCount > 0 || !dnsNameservers.isEmpty else {
            throw ExternalEcosystemImportError.noSupportedContent
        }

        return ImportedEcosystemModule(
            name: name,
            description: desc,
            sourceFormat: .stashOverride,
            rules: rules,
            hosts: hosts,
            mitmHostnames: mitmHostnames,
            excludedMITMHostnames: excludedMITMHostnames,
            urlRewrites: urlRewrites,
            scripts: scripts,
            dnsNameservers: dnsNameservers,
            report: report
        )
    }

    // MARK: - 3. sing-box JSON Converter

    private struct ConvertedGroup {
        let name: String
        let type: String
        let members: [String]
        let url: String?
        let interval: Int?
    }

    public static func convertSingBoxJSON(_ text: String) throws -> SingBoxConversionResult {
        try validateInputSize(text)
        guard let data = text.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let outbounds = root["outbounds"] as? [[String: Any]] else {
            throw ExternalEcosystemImportError.invalidFormat("Expected sing-box JSON object with 'outbounds' array.")
        }

        let forbiddenKeys: Set<String> = ["command", "exec", "external-ui", "external-ui-url"]
        for key in root.keys where forbiddenKeys.contains(key.lowercased()) {
            throw ExternalEcosystemImportError.forbiddenExecutableDirective(key.lowercased())
        }

        var nodes: [AetherNode] = []
        var usedNodeNames = Set<String>()
        var groups: [ConvertedGroup] = []
        var tagToClashTarget: [String: String] = [:]
        var items: [ImportMigrationItem] = []
        var warnings: [String] = []
        var skippedCount = 0

        // First pass: map builtin tags (direct / block / dns)
        for outbound in outbounds {
            let type = (outbound["type"] as? String)?.lowercased() ?? ""
            let tag = (outbound["tag"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !tag.isEmpty else { continue }
            switch type {
            case "direct":
                tagToClashTarget[tag] = "DIRECT"
            case "block":
                tagToClashTarget[tag] = "REJECT"
            case "dns":
                tagToClashTarget[tag] = "DIRECT"
            default:
                break
            }
        }

        // Second pass: convert proxy outbounds
        for (idx, outbound) in outbounds.enumerated() {
            let type = (outbound["type"] as? String)?.lowercased() ?? ""
            let rawTag = (outbound["tag"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Node \(idx + 1)"
            if ["direct", "block", "dns", "selector", "urltest"].contains(type) {
                continue
            }
            if let node = parseSingBoxOutbound(outbound, type: type, tag: rawTag, usedNames: &usedNodeNames) {
                nodes.append(node)
                tagToClashTarget[rawTag] = node.name
            } else {
                skippedCount += 1
                let warn = "Skipped unsupported sing-box outbound '\(rawTag)' (type: \(type))."
                warnings.append(warn)
                items.append(ImportMigrationItem(section: "outbounds", status: .skipped, summary: rawTag, detail: warn))
            }
        }

        guard !nodes.isEmpty else {
            throw ExternalEcosystemImportError.noSupportedContent
        }

        // Third pass: convert selector / urltest groups
        for outbound in outbounds {
            let type = (outbound["type"] as? String)?.lowercased() ?? ""
            guard type == "selector" || type == "urltest" else { continue }
            let tag = (outbound["tag"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !tag.isEmpty else { continue }
            let rawMembers = (outbound["outbounds"] as? [String]) ?? []
            let mappedMembers = rawMembers.compactMap { member -> String? in
                if let mapped = tagToClashTarget[member] { return mapped }
                if outbounds.contains(where: { ($0["tag"] as? String) == member && ["selector", "urltest"].contains(($0["type"] as? String)?.lowercased() ?? "") }) {
                    return member
                }
                return nil
            }
            let effectiveMembers = mappedMembers.isEmpty ? nodes.map(\.name) : mappedMembers
            let clashType = (type == "urltest") ? "url-test" : "select"
            let url = (outbound["url"] as? String) ?? (clashType == "url-test" ? "https://www.gstatic.com/generate_204" : nil)
            let interval = parseDurationSeconds(outbound["interval"]) ?? (clashType == "url-test" ? 300 : nil)
            groups.append(ConvertedGroup(name: tag, type: clashType, members: effectiveMembers, url: url, interval: interval))
            tagToClashTarget[tag] = tag
        }

        if groups.isEmpty {
            groups.append(ConvertedGroup(
                name: "Proxy",
                type: "select",
                members: nodes.map(\.name) + ["DIRECT"],
                url: nil,
                interval: nil
            ))
            tagToClashTarget["Proxy"] = "Proxy"
        }

        // Fourth pass: convert route.rules & route.final
        var clashRules: [String] = []
        let defaultGroupName = groups.first?.name ?? "Proxy"
        if let route = root["route"] as? [String: Any] {
            if let rawRules = route["rules"] as? [[String: Any]] {
                for ruleObj in rawRules where clashRules.count < maximumRulesPerImport {
                    let rawOutbound = (ruleObj["outbound"] as? String) ?? ""
                    let target = tagToClashTarget[rawOutbound] ?? (rawOutbound.uppercased() == "DIRECT" ? "DIRECT" : (rawOutbound.uppercased() == "REJECT" ? "REJECT" : defaultGroupName))
                    let converted = convertSingBoxRouteRule(ruleObj, target: target)
                    if converted.isEmpty {
                        if let proto = ruleObj["protocol"] as? String, proto.lowercased() == "dns" {
                            // Handled natively by AetherRoute DNS runtime
                            continue
                        }
                        skippedCount += 1
                        warnings.append("Skipped unsupported sing-box route rule targeting '\(target)'.")
                    } else {
                        clashRules.append(contentsOf: converted)
                    }
                }
            }
            let rawFinal = (route["final"] as? String) ?? defaultGroupName
            let finalTarget = tagToClashTarget[rawFinal] ?? defaultGroupName
            clashRules.append("MATCH,\(finalTarget)")
        } else {
            clashRules.append("MATCH,\(defaultGroupName)")
        }

        // Fifth pass: convert dns
        var dnsNameservers: [String] = []
        var fakeIPEnabled = false
        if let dns = root["dns"] as? [String: Any] {
            if let servers = dns["servers"] as? [[String: Any]] {
                for server in servers {
                    if let address = (server["address"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !address.isEmpty,
                       !address.hasPrefix("rcode://"),
                       address != "local",
                       address != "fakeip" {
                        dnsNameservers.append(address)
                    }
                }
            }
            if let fakeip = dns["fakeip"] as? [String: Any], (fakeip["enabled"] as? Bool) == true {
                fakeIPEnabled = true
            }
        }

        if let inbounds = root["inbounds"] as? [[String: Any]], !inbounds.isEmpty {
            let inboundTypes = inbounds.compactMap { $0["type"] as? String }.joined(separator: ", ")
            items.append(ImportMigrationItem(
                section: "inbounds",
                status: .partial,
                summary: "\(inbounds.count) sing-box inbound(s) mapped to AetherRoute managed runtime",
                detail: inboundTypes.isEmpty ? nil : "Source inbounds: \(inboundTypes)"
            ))
        }

        let yaml = try renderClashYAML(
            nodes: nodes,
            groups: groups,
            rules: clashRules,
            hosts: [:],
            dnsNameservers: dnsNameservers,
            fakeIPEnabled: fakeIPEnabled
        )

        let report = ImportMigrationReport(
            sourceFormat: .singBoxJSON,
            convertedNodeCount: nodes.count,
            convertedGroupCount: groups.count,
            convertedRuleCount: clashRules.count,
            skippedCount: skippedCount,
            items: items,
            warnings: warnings
        )

        return SingBoxConversionResult(yaml: yaml, nodes: nodes, report: report)
    }

    // MARK: - 4. Full Surge .conf Converter

    public static func convertSurgeConfig(_ text: String) throws -> SurgeConfigConversionResult {
        try validateInputSize(text)

        var currentSection = ""
        var proxyLines: [String] = []
        var groupLines: [String] = []
        var ruleLines: [String] = []
        var hostLines: [String] = []
        var urlRewriteLines: [String] = []
        var headerRewriteLines: [String] = []
        var mitmLines: [String] = []
        var scriptLines: [String] = []

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("//") || line.hasPrefix(";") {
                continue
            }
            if line.hasPrefix("["), line.hasSuffix("]") {
                currentSection = String(line.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespaces)
                    .lowercased()
                continue
            }
            switch currentSection {
            case "proxy":
                proxyLines.append(line)
            case "proxy group":
                groupLines.append(line)
            case "rule":
                ruleLines.append(line)
            case "host":
                hostLines.append(line)
            case "url rewrite":
                urlRewriteLines.append(line)
            case "header rewrite":
                headerRewriteLines.append(line)
            case "mitm":
                mitmLines.append(line)
            case "script":
                scriptLines.append(line)
            default:
                break
            }
        }

        var nodes: [AetherNode] = []
        var usedNames = Set<String>()
        var items: [ImportMigrationItem] = []
        var warnings: [String] = []
        var skippedCount = 0

        for line in proxyLines {
            if isBuiltInSurgeProxyLine(line) { continue }
            do {
                if var node = try AetherNodeURIParser.parseSurgeProxyLine(line) {
                    node.name = uniqueName(requested: node.name, fallback: node.protocolID.displayName, used: &usedNames)
                    nodes.append(try node.validated())
                } else {
                    skippedCount += 1
                    warnings.append("Skipped unsupported Surge proxy line: \(line.prefix(64))")
                }
            } catch {
                skippedCount += 1
                warnings.append("Skipped invalid Surge proxy line: \(line.prefix(64))")
            }
        }

        guard !nodes.isEmpty else {
            throw ExternalEcosystemImportError.noSupportedContent
        }

        let nodeNameSet = Set(nodes.map(\.name))
        var groups: [ConvertedGroup] = []
        var declaredGroupNames = Set<String>()
        for line in groupLines {
            if let eq = line.firstIndex(of: "=") {
                let gName = String(line[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !gName.isEmpty { declaredGroupNames.insert(gName) }
            }
        }

        for line in groupLines {
            if let parsed = parseSurgeProxyGroupLine(
                line,
                validNodeNames: nodeNameSet,
                validGroupNames: declaredGroupNames,
                allNodeNames: nodes.map(\.name)
            ) {
                groups.append(parsed.group)
                if let warn = parsed.warning {
                    warnings.append(warn)
                    items.append(ImportMigrationItem(section: "Proxy Group", status: .partial, summary: parsed.group.name, detail: warn))
                }
            } else {
                skippedCount += 1
                warnings.append("Skipped unsupported Surge proxy group: \(line.prefix(64))")
            }
        }

        if groups.isEmpty {
            groups.append(ConvertedGroup(
                name: "AetherRoute Subscription",
                type: "select",
                members: nodes.map(\.name) + ["DIRECT"],
                url: nil,
                interval: nil
            ))
        }

        let defaultGroup = groups.first?.name ?? "DIRECT"
        var clashRules: [String] = []
        var hasMatch = false
        for line in ruleLines where clashRules.count < maximumRulesPerImport {
            if let converted = convertSurgeRuleLine(line, fallbackTarget: defaultGroup) {
                if converted.hasPrefix("MATCH,") { hasMatch = true }
                clashRules.append(converted)
            } else {
                skippedCount += 1
                warnings.append("Skipped unsupported Surge rule: \(line)")
                items.append(ImportMigrationItem(section: "Rule", status: .skipped, summary: line, detail: "Rule syntax not supported by Clash core."))
            }
        }
        if !hasMatch {
            clashRules.append("MATCH,\(defaultGroup)")
        }

        var hosts: [String: String] = [:]
        for line in hostLines {
            if let (domain, value) = parseSurgeHostLine(line) {
                hosts[domain] = value
            }
        }

        var urlRewrites: [MITMURLRewriteRule] = []
        for line in urlRewriteLines where urlRewrites.count < maximumRewritesPerImport {
            if let rule = parseSurgeURLRewriteLine(line) {
                urlRewrites.append(rule)
            } else {
                skippedCount += 1
                warnings.append("Skipped unsupported Surge URL Rewrite: \(line)")
            }
        }

        var headerRewrites: [MITMHeaderBodyRewriteRule] = []
        for line in headerRewriteLines where headerRewrites.count < maximumRewritesPerImport {
            if let rule = parseSurgeHeaderRewriteLine(line) {
                headerRewrites.append(rule)
            } else {
                skippedCount += 1
                warnings.append("Skipped unsupported Surge Header Rewrite: \(line)")
            }
        }

        var mitmHostnames: [String] = []
        var excludedMITMHostnames: [String] = []
        for line in mitmLines {
            let parsed = parseSurgeMITMLine(line)
            for host in parsed.included where !mitmHostnames.contains(host) {
                mitmHostnames.append(host)
            }
            for excluded in parsed.excluded where !excludedMITMHostnames.contains(excluded) {
                excludedMITMHostnames.append(excluded)
            }
        }

        var scripts: [MITMJSScriptRule] = []
        for line in scriptLines where scripts.count < maximumScriptsPerImport {
            if let parsed = parseSurgeScriptLine(line) {
                scripts.append(parsed.rule)
                if let warn = parsed.warning { warnings.append(warn) }
            } else {
                skippedCount += 1
                warnings.append("Skipped unsupported Surge Script: \(line)")
            }
        }

        let yaml = try renderClashYAML(
            nodes: nodes,
            groups: groups,
            rules: clashRules,
            hosts: hosts,
            dnsNameservers: [],
            fakeIPEnabled: false
        )

        let report = ImportMigrationReport(
            sourceFormat: .surgeConf,
            convertedNodeCount: nodes.count,
            convertedGroupCount: groups.count,
            convertedRuleCount: clashRules.count,
            convertedHostCount: hosts.count,
            convertedURLRewriteCount: urlRewrites.count,
            convertedHeaderRewriteCount: headerRewrites.count,
            convertedMITMHostCount: mitmHostnames.count,
            convertedScriptCount: scripts.count,
            skippedCount: skippedCount,
            items: items,
            warnings: warnings
        )

        let extractedModule: ImportedEcosystemModule?
        if !urlRewrites.isEmpty || !headerRewrites.isEmpty || !mitmHostnames.isEmpty || !scripts.isEmpty {
            extractedModule = ImportedEcosystemModule(
                name: "Surge Profile MITM & Rewrites",
                description: "Extracted from imported Surge configuration.",
                sourceFormat: .surgeConf,
                rules: [],
                hosts: hosts,
                mitmHostnames: mitmHostnames,
                excludedMITMHostnames: excludedMITMHostnames,
                urlRewrites: urlRewrites,
                headerRewrites: headerRewrites,
                scripts: scripts,
                report: report
            )
        } else {
            extractedModule = nil
        }

        return SurgeConfigConversionResult(
            yaml: yaml,
            nodes: nodes,
            extractedModule: extractedModule,
            report: report
        )
    }

    // MARK: - Internal Parsers & Helpers

    private static func validateInputSize(_ text: String) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ExternalEcosystemImportError.emptyInput
        }
        guard text.utf8.count <= maximumInputBytes else {
            throw ExternalEcosystemImportError.inputTooLarge(text.utf8.count)
        }
    }

    private static func isBuiltInSurgeProxyLine(_ line: String) -> Bool {
        guard let eq = line.firstIndex(of: "=") else { return false }
        let rhs = line[line.index(after: eq)...]
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let firstToken = rhs.split(separator: ",", maxSplits: 1).first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        return ["direct", "reject", "reject-tinygif", "reject-drop"].contains(firstToken)
    }

    private static func convertSurgeRuleLine(
        _ rawLine: String,
        fallbackTarget: String? = nil
    ) -> String? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return nil }
        let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard let rawKind = parts.first?.uppercased(), !rawKind.isEmpty else { return nil }

        if rawKind == "FINAL" || rawKind == "MATCH" {
            let target = parts.count >= 2 && !parts[1].isEmpty ? parts[1] : (fallbackTarget ?? "DIRECT")
            return "MATCH,\(normalizeRuleTarget(target))"
        }

        guard supportedClashRulePrefixes.contains(rawKind), parts.count >= 2 else {
            return nil
        }
        let value = parts[1]
        guard !value.isEmpty else { return nil }

        var outputParts = [rawKind, value]
        if parts.count >= 3 {
            outputParts.append(normalizeRuleTarget(parts[2]))
        } else if let fallbackTarget {
            outputParts.append(normalizeRuleTarget(fallbackTarget))
        }
        if parts.count >= 4 {
            for extra in parts.dropFirst(3) where extra.lowercased() == "no-resolve" {
                outputParts.append("no-resolve")
            }
        }
        return outputParts.joined(separator: ",")
    }

    private static func normalizeRuleTarget(_ raw: String) -> String {
        switch raw.uppercased() {
        case "REJECT-TINYGIF", "REJECT-NO-DROP", "REJECT-DROP":
            return "REJECT"
        default:
            return raw
        }
    }

    private static func parseSurgeURLRewriteLine(_ line: String) -> MITMURLRewriteRule? {
        let tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
        guard tokens.count >= 2 else { return nil }
        let pattern = tokens[0]
        guard isValidRegex(pattern) else { return nil }

        if tokens.count >= 3 {
            let replacement = tokens[1]
            let action = tokens[2].lowercased()
            switch action {
            case "302":
                return MITMURLRewriteRule(pattern: pattern, replacement: replacement, mode: .redirect302)
            case "307":
                return MITMURLRewriteRule(pattern: pattern, replacement: replacement, mode: .redirect307)
            case "reject", "reject-no-drop", "reject-drop":
                return MITMURLRewriteRule(pattern: pattern, replacement: "", mode: .reject)
            case "reject-200", "reject-tinygif", "reject-img":
                return MITMURLRewriteRule(pattern: pattern, replacement: "", mode: .reject200)
            case "reject-dict", "reject-array":
                return MITMURLRewriteRule(pattern: pattern, replacement: "", mode: .rejectDict)
            case "header":
                return MITMURLRewriteRule(pattern: pattern, replacement: replacement, mode: .redirect307)
            default:
                return nil
            }
        } else {
            // 2-token form: `<pattern> <reject|reject-200|reject-dict>`
            let action = tokens[1].lowercased()
            switch action {
            case "reject", "reject-no-drop":
                return MITMURLRewriteRule(pattern: pattern, replacement: "", mode: .reject)
            case "reject-200", "reject-tinygif", "reject-img":
                return MITMURLRewriteRule(pattern: pattern, replacement: "", mode: .reject200)
            case "reject-dict", "reject-array":
                return MITMURLRewriteRule(pattern: pattern, replacement: "", mode: .rejectDict)
            default:
                return nil
            }
        }
    }

    private static func parseSurgeHeaderRewriteLine(_ line: String) -> MITMHeaderBodyRewriteRule? {
        let tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
        guard tokens.count >= 4 else { return nil }
        let rawScope = tokens[0].lowercased()
        let scope: MITMRewriteScope
        switch rawScope {
        case "http-request":
            scope = .requestHeader
        case "http-response":
            scope = .responseHeader
        default:
            return nil
        }

        let urlPattern = tokens[1]
        guard isValidRegex(urlPattern) else { return nil }
        let action = tokens[2].lowercased()
        let headerName = tokens[3]
        guard !headerName.isEmpty else { return nil }

        switch action {
        case "header-add", "header-replace":
            let value = tokens.dropFirst(4).joined(separator: " ")
            return MITMHeaderBodyRewriteRule(
                scope: scope,
                urlPattern: urlPattern,
                headerName: headerName,
                pattern: ".*",
                replacement: value
            )
        case "header-replace-regex":
            guard tokens.count >= 6 else { return nil }
            let regexPattern = tokens[4]
            guard isValidRegex(regexPattern) else { return nil }
            let replacement = tokens.dropFirst(5).joined(separator: " ")
            return MITMHeaderBodyRewriteRule(
                scope: scope,
                urlPattern: urlPattern,
                headerName: headerName,
                pattern: regexPattern,
                replacement: replacement
            )
        case "header-del":
            return MITMHeaderBodyRewriteRule(
                scope: scope,
                urlPattern: urlPattern,
                headerName: headerName,
                pattern: ".*",
                replacement: ""
            )
        default:
            return nil
        }
    }

    private static func parseSurgeMITMLine(_ line: String) -> (included: [String], excluded: [String]) {
        guard let eq = line.firstIndex(of: "=") else { return ([], []) }
        let key = String(line[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard key == "hostname" else { return ([], []) }
        var rhs = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        for directive in ["%APPEND%", "%INSERT%"] {
            rhs = rhs.replacingOccurrences(of: directive, with: "", options: .caseInsensitive)
        }
        var included: [String] = []
        var excluded: [String] = []
        for rawToken in rhs.split(separator: ",") {
            let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { continue }
            if token.hasPrefix("-") {
                let host = String(token.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
                if !host.isEmpty { excluded.append(host) }
            } else {
                included.append(token)
            }
        }
        return (included, excluded)
    }

    private static func parseSurgeScriptLine(_ line: String) -> (rule: MITMJSScriptRule, warning: String?)? {
        guard let eq = line.firstIndex(of: "=") else { return nil }
        let scriptName = String(line[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !scriptName.isEmpty else { return nil }
        let rhs = String(line[line.index(after: eq)...])
        var params: [String: String] = [:]
        for segment in rhs.split(separator: ",") {
            let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
            if let paramEq = trimmed.firstIndex(of: "=") {
                let k = String(trimmed[..<paramEq]).trimmingCharacters(in: .whitespaces).lowercased()
                let v = String(trimmed[trimmed.index(after: paramEq)...]).trimmingCharacters(in: .whitespaces)
                params[k] = v
            }
        }
        let rawType = (params["type"] ?? "").lowercased()
        let hook: MITMScriptHook
        switch rawType {
        case "http-request":
            hook = .httpRequest
        case "http-response":
            hook = .httpResponse
        default:
            return nil
        }
        let pattern = (params["pattern"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !pattern.isEmpty, isValidRegex(pattern) else { return nil }
        let timeoutMs = max(1, min(2_000, Int(params["timeout"] ?? "") ?? 500))
        let scriptPath = params["script-path"] ?? ""
        let body: String
        let warning: String?
        if !scriptPath.isEmpty {
            body = "// Imported from Surge module (\(scriptName))\n// External script-path: \(scriptPath)\n$done({});"
            warning = "Script '\(scriptName)' references external URL (\(scriptPath)); imported as safe stub without automatic download."
        } else {
            body = "// Imported from Surge module (\(scriptName))\n$done({});"
            warning = nil
        }
        return (
            MITMJSScriptRule(
                name: scriptName,
                hook: hook,
                urlPattern: pattern,
                scriptBody: body,
                timeoutMs: timeoutMs
            ),
            warning
        )
    }

    private static func parseSurgeHostLine(_ line: String) -> (String, String)? {
        guard let eq = line.firstIndex(of: "=") else { return nil }
        let domain = String(line[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
        let value = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !domain.isEmpty, !value.isEmpty, !value.lowercased().hasPrefix("server:") else {
            return nil
        }
        return (domain, value)
    }

    private static func parseSurgeProxyGroupLine(
        _ line: String,
        validNodeNames: Set<String>,
        validGroupNames: Set<String>,
        allNodeNames: [String]
    ) -> (group: ConvertedGroup, warning: String?)? {
        guard let eq = line.firstIndex(of: "=") else { return nil }
        let name = String(line[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let parts = line[line.index(after: eq)...]
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let rawType = parts.first?.lowercased() else { return nil }
        let clashType: String
        switch rawType {
        case "select": clashType = "select"
        case "url-test", "smart": clashType = "url-test"
        case "fallback": clashType = "fallback"
        case "load-balance": clashType = "load-balance"
        default: return nil
        }

        var members: [String] = []
        var testURL: String?
        var interval: Int?
        var warning: String?
        let builtins = Set(["DIRECT", "REJECT"])

        for token in parts.dropFirst() {
            if let paramEq = token.firstIndex(of: "=") {
                let key = String(token[..<paramEq]).trimmingCharacters(in: .whitespaces).lowercased()
                let value = String(token[token.index(after: paramEq)...]).trimmingCharacters(in: .whitespaces)
                if key == "url" {
                    testURL = value
                } else if key == "interval", let secs = Int(value), secs > 0 {
                    interval = secs
                } else if key == "policy-path" || key == "include-other-group" {
                    warning = "Surge directive '\(key)' in group '\(name)' requires manual review."
                }
            } else {
                let normalized = builtins.contains(token.uppercased()) ? token.uppercased() : token
                if builtins.contains(normalized) || validNodeNames.contains(token) || validGroupNames.contains(token) {
                    if !members.contains(normalized) {
                        members.append(normalized)
                    }
                }
            }
        }

        if members.isEmpty {
            members = allNodeNames
        }
        if clashType != "select" {
            testURL = testURL ?? "https://www.gstatic.com/generate_204"
            interval = interval ?? 300
        }
        return (
            ConvertedGroup(name: name, type: clashType, members: members, url: testURL, interval: interval),
            warning
        )
    }

    private static func parseSingBoxOutbound(
        _ obj: [String: Any],
        type: String,
        tag: String,
        usedNames: inout Set<String>
    ) -> AetherNode? {
        guard let server = (obj["server"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !server.isEmpty,
              let portInt = intValue(obj["server_port"]),
              let port = UInt16(exactly: portInt),
              port > 0 else {
            return nil
        }

        let name = uniqueName(requested: tag, fallback: type.uppercased(), used: &usedNames)
        let tls = parseSingBoxTLS(obj["tls"] as? [String: Any])
        let transport = parseSingBoxTransport(obj["transport"] as? [String: Any])
        let detour = (obj["detour"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        let node: AetherNode?
        switch type {
        case "shadowsocks":
            guard let method = obj["method"] as? String,
                  let password = obj["password"] as? String else { return nil }
            node = AetherNode(
                name: name,
                protocolID: .shadowsocks,
                server: server,
                port: port,
                password: password,
                cipher: method,
                dialerProxy: detour
            )

        case "vmess":
            guard let uuid = obj["uuid"] as? String else { return nil }
            let alterID = UInt16(exactly: intValue(obj["alter_id"]) ?? 0) ?? 0
            node = AetherNode(
                name: name,
                protocolID: .vmess,
                server: server,
                port: port,
                uuid: uuid,
                cipher: (obj["security"] as? String) ?? "auto",
                alterID: alterID,
                tls: tls,
                transport: transport,
                dialerProxy: detour
            )

        case "vless":
            guard let uuid = obj["uuid"] as? String else { return nil }
            node = AetherNode(
                name: name,
                protocolID: .vless,
                server: server,
                port: port,
                uuid: uuid,
                tls: tls,
                transport: transport,
                flow: (obj["flow"] as? String) ?? "",
                dialerProxy: detour
            )

        case "trojan":
            guard let password = obj["password"] as? String else { return nil }
            var effectiveTLS = tls
            effectiveTLS.enabled = true
            node = AetherNode(
                name: name,
                protocolID: .trojan,
                server: server,
                port: port,
                password: password,
                tls: effectiveTLS,
                transport: transport,
                dialerProxy: detour
            )

        case "hysteria2":
            guard let password = obj["password"] as? String else { return nil }
            var effectiveTLS = tls
            effectiveTLS.enabled = true
            let obfsObj = obj["obfs"] as? [String: Any]
            node = AetherNode(
                name: name,
                protocolID: .hysteria2,
                server: server,
                port: port,
                password: password,
                tls: effectiveTLS,
                obfuscation: (obfsObj?["type"] as? String) ?? "",
                obfuscationPassword: (obfsObj?["password"] as? String) ?? "",
                uploadMbps: uint64Value(obj["up_mbps"]),
                downloadMbps: uint64Value(obj["down_mbps"]),
                dialerProxy: detour
            )

        case "tuic":
            guard let uuid = obj["uuid"] as? String else { return nil }
            var effectiveTLS = tls
            effectiveTLS.enabled = true
            node = AetherNode(
                name: name,
                protocolID: .tuic,
                server: server,
                port: port,
                password: (obj["password"] as? String) ?? "",
                uuid: uuid,
                tls: effectiveTLS,
                congestionController: (obj["congestion_control"] as? String) ?? "bbr",
                udpRelayMode: (obj["udp_relay_mode"] as? String) ?? "native",
                dialerProxy: detour
            )

        case "anytls":
            guard let password = obj["password"] as? String else { return nil }
            var effectiveTLS = tls
            effectiveTLS.enabled = true
            node = AetherNode(
                name: name,
                protocolID: .anyTLS,
                server: server,
                port: port,
                password: password,
                tls: effectiveTLS,
                dialerProxy: detour
            )

        case "socks":
            node = AetherNode(
                name: name,
                protocolID: .socks5,
                server: server,
                port: port,
                username: (obj["username"] as? String) ?? "",
                password: (obj["password"] as? String) ?? "",
                dialerProxy: detour
            )

        case "http":
            node = AetherNode(
                name: name,
                protocolID: .http,
                server: server,
                port: port,
                username: (obj["username"] as? String) ?? "",
                password: (obj["password"] as? String) ?? "",
                tls: tls,
                dialerProxy: detour
            )

        case "ssh":
            node = AetherNode(
                name: name,
                protocolID: .ssh,
                server: server,
                port: port,
                username: (obj["user"] as? String) ?? "",
                password: (obj["password"] as? String) ?? "",
                privateKey: (obj["private_key"] as? String) ?? "",
                dialerProxy: detour
            )

        case "wireguard":
            guard let privateKey = obj["private_key"] as? String,
                  let peerPublicKey = obj["peer_public_key"] as? String else { return nil }
            let localAddresses = (obj["local_address"] as? [String]) ?? []
            let ipv4 = localAddresses.first(where: { !$0.contains(":") }) ?? ""
            let ipv6 = localAddresses.first(where: { $0.contains(":") }) ?? ""
            node = AetherNode(
                name: name,
                protocolID: .wireGuard,
                server: server,
                port: port,
                privateKey: privateKey,
                publicKey: peerPublicKey,
                preSharedKey: (obj["pre_shared_key"] as? String) ?? "",
                localAddress: ipv4,
                localIPv6Address: ipv6,
                mtu: intValue(obj["mtu"]).flatMap(UInt16.init(exactly:)),
                dialerProxy: detour
            )

        default:
            node = nil
        }

        return try? node?.validated()
    }

    private static func parseSingBoxTLS(_ tlsObj: [String: Any]?) -> AetherNodeTLS {
        guard let tlsObj else { return AetherNodeTLS() }
        let enabled = (tlsObj["enabled"] as? Bool) ?? false
        let serverName = (tlsObj["server_name"] as? String) ?? ""
        let insecure = (tlsObj["insecure"] as? Bool) ?? false
        let utlsObj = tlsObj["utls"] as? [String: Any]
        let fingerprint = (utlsObj?["fingerprint"] as? String) ?? "chrome"
        let realityObj = tlsObj["reality"] as? [String: Any]
        let realityEnabled = (realityObj?["enabled"] as? Bool) ?? false
        let realityPublicKey = realityEnabled ? ((realityObj?["public_key"] as? String) ?? "") : ""
        let realityShortID = realityEnabled ? ((realityObj?["short_id"] as? String) ?? "") : ""
        return AetherNodeTLS(
            enabled: enabled,
            serverName: serverName,
            skipCertificateVerification: insecure,
            realityPublicKey: realityPublicKey,
            realityShortID: realityShortID,
            clientFingerprint: fingerprint
        )
    }

    private static func parseSingBoxTransport(_ transportObj: [String: Any]?) -> AetherNodeTransportOptions {
        guard let transportObj,
              let type = (transportObj["type"] as? String)?.lowercased() else {
            return AetherNodeTransportOptions()
        }
        let headers = transportObj["headers"] as? [String: Any]
        let hostHeader: String
        if let h = headers?["Host"] as? String {
            hostHeader = h
        } else if let h = (transportObj["host"] as? String) {
            hostHeader = h
        } else if let hosts = (transportObj["host"] as? [String]), let first = hosts.first {
            hostHeader = first
        } else {
            hostHeader = ""
        }
        let path = (transportObj["path"] as? String) ?? ""
        switch type {
        case "ws":
            return AetherNodeTransportOptions(kind: .webSocket, path: path, host: hostHeader)
        case "httpupgrade":
            return AetherNodeTransportOptions(kind: .webSocket, path: path, host: hostHeader, httpUpgrade: true)
        case "http", "h2":
            return AetherNodeTransportOptions(kind: .http2, path: path, host: hostHeader)
        case "grpc":
            return AetherNodeTransportOptions(
                kind: .grpc,
                grpcServiceName: (transportObj["service_name"] as? String) ?? ""
            )
        default:
            return AetherNodeTransportOptions()
        }
    }

    private static func convertSingBoxRouteRule(
        _ ruleObj: [String: Any],
        target: String
    ) -> [String] {
        var out: [String] = []
        for value in stringList(ruleObj["domain"]) {
            out.append("DOMAIN,\(value),\(target)")
        }
        for value in stringList(ruleObj["domain_suffix"]) {
            let normalized = value.hasPrefix(".") ? String(value.dropFirst()) : value
            if !normalized.isEmpty {
                out.append("DOMAIN-SUFFIX,\(normalized),\(target)")
            }
        }
        for value in stringList(ruleObj["domain_keyword"]) {
            out.append("DOMAIN-KEYWORD,\(value),\(target)")
        }
        for value in stringList(ruleObj["ip_cidr"]) {
            let kind = value.contains(":") ? "IP-CIDR6" : "IP-CIDR"
            out.append("\(kind),\(value),\(target),no-resolve")
        }
        for value in stringList(ruleObj["geosite"]) {
            out.append("GEOSITE,\(value),\(target)")
        }
        for value in stringList(ruleObj["geoip"]) {
            out.append("GEOIP,\(value.uppercased()),\(target)")
        }
        for value in stringList(ruleObj["process_name"]) {
            out.append("PROCESS-NAME,\(value),\(target)")
        }
        if let port = intValue(ruleObj["port"]), port > 0 {
            out.append("DST-PORT,\(port),\(target)")
        } else if let ports = ruleObj["port"] as? [Any] {
            for p in ports.compactMap(intValue) where p > 0 {
                out.append("DST-PORT,\(p),\(target)")
            }
        }
        return out
    }

    private static func renderClashYAML(
        nodes: [AetherNode],
        groups: [ConvertedGroup],
        rules: [String],
        hosts: [String: String],
        dnsNameservers: [String],
        fakeIPEnabled: Bool
    ) throws -> String {
        var lines: [String] = [
            "mode: rule",
            "log-level: silent",
        ]

        if !dnsNameservers.isEmpty || fakeIPEnabled {
            lines.append("dns:")
            lines.append("  enable: true")
            if fakeIPEnabled {
                lines.append("  enhanced-mode: fake-ip")
            }
            if !dnsNameservers.isEmpty {
                lines.append("  nameserver:")
                for ns in dnsNameservers {
                    lines.append("    - \(yamlScalar(ns))")
                }
            }
        }

        if !hosts.isEmpty {
            lines.append("hosts:")
            for key in hosts.keys.sorted() {
                if let value = hosts[key] {
                    lines.append("  \(yamlScalar(key)): \(yamlScalar(value))")
                }
            }
        }

        lines.append("proxies:")
        for node in nodes {
            lines.append(contentsOf: try AetherNodeProfileCompiler.compileProxyLines(node: node))
        }

        lines.append("proxy-groups:")
        for group in groups {
            lines.append("  - name: \(yamlScalar(group.name))")
            lines.append("    type: \(group.type)")
            if let url = group.url, !url.isEmpty {
                lines.append("    url: \(yamlScalar(url))")
            }
            if let interval = group.interval, interval > 0 {
                lines.append("    interval: \(interval)")
            }
            lines.append("    proxies:")
            for member in group.members {
                lines.append("      - \(yamlScalar(member))")
            }
        }

        lines.append("rules:")
        for rule in rules {
            lines.append("  - \(yamlScalar(rule))")
        }
        lines.append("")

        let yaml = lines.joined(separator: "\n")
        try ProfileImportValidator.validate(data: Data(yaml.utf8))
        return yaml
    }

    private static func yamlScalar(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
        return "\"\(escaped)\""
    }

    private static func unquoteYAML(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count >= 2,
           (value.hasPrefix("\"") && value.hasSuffix("\""))
            || (value.hasPrefix("'") && value.hasSuffix("'")) {
            value = String(value.dropFirst().dropLast())
        }
        return value
    }

    private static func isValidRegex(_ pattern: String) -> Bool {
        guard !pattern.isEmpty else { return false }
        return (try? NSRegularExpression(pattern: pattern)) != nil
    }

    private static func uniqueName(
        requested: String,
        fallback: String,
        used: inout Set<String>
    ) -> String {
        var base = requested.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty { base = fallback }
        if ["DIRECT", "REJECT", "GLOBAL"].contains(base.uppercased()) {
            base += " Node"
        }
        var candidate = base
        var suffix = 2
        while used.contains(candidate) {
            candidate = "\(base) \(suffix)"
            suffix += 1
        }
        used.insert(candidate)
        return candidate
    }

    private static func stringList(_ value: Any?) -> [String] {
        if let single = value as? String, !single.isEmpty { return [single] }
        if let list = value as? [String] { return list.filter { !$0.isEmpty } }
        return []
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let i = value as? Int { return i }
        if let n = value as? NSNumber { return n.intValue }
        if let s = value as? String { return Int(s) }
        return nil
    }

    private static func uint64Value(_ value: Any?) -> UInt64? {
        guard let i = intValue(value), i >= 0 else { return nil }
        return UInt64(i)
    }

    private static func parseDurationSeconds(_ value: Any?) -> Int? {
        if let i = intValue(value), i > 0 { return i }
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !s.isEmpty else { return nil }
        if s.hasSuffix("m"), let mins = Int(s.dropLast()), mins > 0 { return mins * 60 }
        if s.hasSuffix("s"), let secs = Int(s.dropLast()), secs > 0 { return secs }
        if s.hasSuffix("h"), let hrs = Int(s.dropLast()), hrs > 0 { return hrs * 3_600 }
        return Int(s)
    }
}

// MARK: - Module Persistence Store

public struct ExternalEcosystemModuleStore: Sendable {
    public static let maximumModules = 64
    public static let maximumFileBytes = 4 * 1_024 * 1_024

    public let directoryURL: URL

    private var fileURL: URL {
        directoryURL.appendingPathComponent("external-ecosystem-modules.v1.json", isDirectory: false)
    }

    public init(directoryURL: URL) {
        self.directoryURL = directoryURL
    }

    public static func applicationGroup(fileManager: FileManager = .default) throws -> Self {
        guard let container = fileManager.containerURL(
            forSecurityApplicationGroupIdentifier: AppConstants.appGroup
        ) else {
            throw ExternalEcosystemImportError.invalidFormat("App Group container unavailable")
        }
        return Self(
            directoryURL: container.appendingPathComponent(
                "Library/Application Support/AetherRoute",
                isDirectory: true
            )
        )
    }

    public func load(fileManager: FileManager = .default) -> [ImportedEcosystemModule] {
        guard fileManager.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              data.count <= Self.maximumFileBytes else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([ImportedEcosystemModule].self, from: data)) ?? []
    }

    public func save(
        _ modules: [ImportedEcosystemModule],
        fileManager: FileManager = .default
    ) throws {
        let bounded = Array(modules.prefix(Self.maximumModules))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(bounded)
        guard data.count <= Self.maximumFileBytes else {
            throw ExternalEcosystemImportError.inputTooLarge(data.count)
        }
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try data.write(to: fileURL, options: [.atomic])
    }
}
