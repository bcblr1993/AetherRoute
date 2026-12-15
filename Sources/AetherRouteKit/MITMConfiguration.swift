import Darwin
import Foundation

public enum MITMURLRewriteMode: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case redirect302
    case redirect307
    case reject
    case reject200
    case rejectDict
}

public struct MITMURLRewriteRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var pattern: String
    public var replacement: String
    public var mode: MITMURLRewriteMode
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        pattern: String,
        replacement: String = "",
        mode: MITMURLRewriteMode = .redirect302,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.pattern = pattern
        self.replacement = replacement
        self.mode = mode
        self.isEnabled = isEnabled
    }
}

public enum MITMRewriteScope: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case requestHeader
    case responseHeader
    case requestBody
    case responseBody
}

public struct MITMHeaderBodyRewriteRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var scope: MITMRewriteScope
    public var urlPattern: String
    public var headerName: String?
    public var pattern: String
    public var replacement: String
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        scope: MITMRewriteScope,
        urlPattern: String,
        headerName: String? = nil,
        pattern: String,
        replacement: String = "",
        isEnabled: Bool = true
    ) {
        self.id = id
        self.scope = scope
        self.urlPattern = urlPattern
        self.headerName = headerName
        self.pattern = pattern
        self.replacement = replacement
        self.isEnabled = isEnabled
    }
}

public enum MITMScriptHook: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case httpRequest
    case httpResponse
}

public struct MITMJSScriptRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var hook: MITMScriptHook
    public var urlPattern: String
    public var scriptBody: String
    public var timeoutMs: Int
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        hook: MITMScriptHook = .httpRequest,
        urlPattern: String,
        scriptBody: String,
        timeoutMs: Int = 500,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.hook = hook
        self.urlPattern = urlPattern
        self.scriptBody = scriptBody
        self.timeoutMs = timeoutMs
        self.isEnabled = isEnabled
    }
}

public struct MITMStaticMockRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var urlPattern: String
    public var method: String?
    public var statusCode: Int
    public var responseHeaders: [String: String]
    public var responseBody: String
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        urlPattern: String,
        method: String? = nil,
        statusCode: Int = 200,
        responseHeaders: [String: String] = ["Content-Type": "application/json"],
        responseBody: String = "{}",
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.urlPattern = urlPattern
        self.method = method
        self.statusCode = statusCode
        self.responseHeaders = responseHeaders
        self.responseBody = responseBody
        self.isEnabled = isEnabled
    }
}

public struct MITMMapLocalRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var urlPattern: String
    public var localFilePath: String
    public var contentType: String?
    public var statusCode: Int
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        urlPattern: String,
        localFilePath: String,
        contentType: String? = nil,
        statusCode: Int = 200,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.urlPattern = urlPattern
        self.localFilePath = localFilePath
        self.contentType = contentType
        self.statusCode = statusCode
        self.isEnabled = isEnabled
    }
}

public enum MITMBreakpointPhase: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case request
    case response
    case both
}

public struct MITMBreakpointRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var urlPattern: String
    public var method: String?
    public var phase: MITMBreakpointPhase
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        urlPattern: String,
        method: String? = nil,
        phase: MITMBreakpointPhase = .both,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.urlPattern = urlPattern
        self.method = method
        self.phase = phase
        self.isEnabled = isEnabled
    }
}

public struct MITMPendingBreakpointHit: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let captureID: UInt64
    public let ruleName: String
    public let phase: MITMBreakpointPhase
    public var method: String
    public var url: String
    public var statusCode: UInt16
    public var headers: [String: String]
    public var body: String
    public let interceptedAt: Date

    public init(
        id: UUID = UUID(),
        captureID: UInt64,
        ruleName: String,
        phase: MITMBreakpointPhase,
        method: String,
        url: String,
        statusCode: UInt16,
        headers: [String: String],
        body: String,
        interceptedAt: Date = .now
    ) {
        self.id = id
        self.captureID = captureID
        self.ruleName = ruleName
        self.phase = phase
        self.method = method
        self.url = url
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
        self.interceptedAt = interceptedAt
    }
}

public enum MITMConfigurationError: LocalizedError, Equatable, Sendable {
    case unsupportedVersion
    case invalidRegex(String)
    case invalidTimeout(Int)
    case invalidScriptName
    case invalidStatusCode(Int)
    case invalidRuleName
    case invalidLocalFilePath
    case tooManyRules

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion:
            return "MITM configuration version is unsupported."
        case let .invalidRegex(pattern):
            return "Invalid regular expression pattern: \(pattern)"
        case let .invalidTimeout(timeout):
            return "Script timeout \(timeout) ms must be between 1 and 2000 ms."
        case .invalidScriptName:
            return "Script name must not be empty."
        case let .invalidStatusCode(code):
            return "HTTP status code \(code) must be between 100 and 599."
        case .invalidRuleName:
            return "Rule name must not be empty."
        case .invalidLocalFilePath:
            return "Local file path must not be empty."
        case .tooManyRules:
            return "Too many MITM rules configured."
        }
    }
}

public enum MITMValidationError: LocalizedError, Equatable, Sendable {
    case mapLocalFileUnreadable(ruleName: String, path: String)
    case mapLocalFileTooLarge(ruleName: String, maxBytes: Int)
    case payloadTooLarge(byteCount: Int, maxBytes: Int)

    public var errorDescription: String? {
        switch self {
        case let .mapLocalFileUnreadable(ruleName, path):
            return "Map Local rule '\(ruleName)' could not read file at '\(path)'."
        case let .mapLocalFileTooLarge(ruleName, maxBytes):
            return "Map Local rule '\(ruleName)' exceeds the \(maxBytes / 1024) KiB file size limit."
        case let .payloadTooLarge(byteCount, maxBytes):
            let actualKiB = (byteCount + 1023) / 1024
            return "MITM configuration payload (\(actualKiB) KiB) exceeds the \(maxBytes / 1024) KiB XPC limit."
        }
    }
}

public struct MITMConfiguration: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public static let defaultBypassHosts: [String] = [
        "*.apple.com",
        "*.icloud.com",
        "*.mzstatic.com",
        "localhost",
        "127.0.0.1",
    ]
    public static let maximumRewriteRules = 256
    public static let maximumScripts = 64
    public static let maximumMapLocalFileBytes = 256 * 1024
    public static let maximumCorePayloadBytes = 900 * 1024

    public var version: Int
    public var isEnabled: Bool
    public var hostPatterns: [String]
    public var bypassHosts: [String]
    public var urlRewrites: [MITMURLRewriteRule]
    public var headerBodyRewrites: [MITMHeaderBodyRewriteRule]
    public var scripts: [MITMJSScriptRule]
    public var staticMocks: [MITMStaticMockRule]
    public var mapLocalRules: [MITMMapLocalRule]
    public var breakpoints: [MITMBreakpointRule]

    public init(
        version: Int = Self.currentVersion,
        isEnabled: Bool = false,
        hostPatterns: [String] = [],
        bypassHosts: [String] = Self.defaultBypassHosts,
        urlRewrites: [MITMURLRewriteRule] = [],
        headerBodyRewrites: [MITMHeaderBodyRewriteRule] = [],
        scripts: [MITMJSScriptRule] = [],
        staticMocks: [MITMStaticMockRule] = [],
        mapLocalRules: [MITMMapLocalRule] = [],
        breakpoints: [MITMBreakpointRule] = []
    ) {
        self.version = version
        self.isEnabled = isEnabled
        self.hostPatterns = hostPatterns
        self.bypassHosts = bypassHosts
        self.urlRewrites = urlRewrites
        self.headerBodyRewrites = headerBodyRewrites
        self.scripts = scripts
        self.staticMocks = staticMocks
        self.mapLocalRules = mapLocalRules
        self.breakpoints = breakpoints
    }

    enum CodingKeys: String, CodingKey {
        case version
        case isEnabled
        case hostPatterns
        case bypassHosts
        case urlRewrites
        case headerBodyRewrites
        case scripts
        case staticMocks
        case mapLocalRules
        case breakpoints
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
        self.isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        self.hostPatterns = try container.decodeIfPresent([String].self, forKey: .hostPatterns) ?? []
        self.bypassHosts = try container.decodeIfPresent([String].self, forKey: .bypassHosts) ?? Self.defaultBypassHosts
        self.urlRewrites = try container.decodeIfPresent([MITMURLRewriteRule].self, forKey: .urlRewrites) ?? []
        self.headerBodyRewrites = try container.decodeIfPresent([MITMHeaderBodyRewriteRule].self, forKey: .headerBodyRewrites) ?? []
        self.scripts = try container.decodeIfPresent([MITMJSScriptRule].self, forKey: .scripts) ?? []
        self.staticMocks = try container.decodeIfPresent([MITMStaticMockRule].self, forKey: .staticMocks) ?? []
        self.mapLocalRules = try container.decodeIfPresent([MITMMapLocalRule].self, forKey: .mapLocalRules) ?? []
        self.breakpoints = try container.decodeIfPresent([MITMBreakpointRule].self, forKey: .breakpoints) ?? []
    }

    public func validated() throws -> Self {
        guard version == Self.currentVersion else {
            throw MITMConfigurationError.unsupportedVersion
        }
        let combinedEnabledRewriteCount = urlRewrites.lazy.filter(\.isEnabled).count
            + staticMocks.lazy.filter(\.isEnabled).count
            + mapLocalRules.lazy.filter(\.isEnabled).count
        guard urlRewrites.count <= Self.maximumRewriteRules,
              headerBodyRewrites.count <= Self.maximumRewriteRules,
              scripts.count <= Self.maximumScripts,
              staticMocks.count <= Self.maximumRewriteRules,
              mapLocalRules.count <= Self.maximumRewriteRules,
              breakpoints.count <= Self.maximumScripts,
              combinedEnabledRewriteCount <= Self.maximumRewriteRules else {
            throw MITMConfigurationError.tooManyRules
        }

        for rule in urlRewrites {
            try validateRegex(rule.pattern)
        }
        for rule in headerBodyRewrites {
            try validateRegex(rule.urlPattern)
            try validateRegex(rule.pattern)
        }
        for script in scripts {
            guard !script.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MITMConfigurationError.invalidScriptName
            }
            guard (1...2_000).contains(script.timeoutMs) else {
                throw MITMConfigurationError.invalidTimeout(script.timeoutMs)
            }
            try validateRegex(script.urlPattern)
        }
        for mock in staticMocks {
            guard !mock.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MITMConfigurationError.invalidRuleName
            }
            guard (100...599).contains(mock.statusCode) else {
                throw MITMConfigurationError.invalidStatusCode(mock.statusCode)
            }
            try validateRegex(mock.urlPattern)
        }
        for mapLocal in mapLocalRules {
            guard !mapLocal.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MITMConfigurationError.invalidRuleName
            }
            guard !mapLocal.localFilePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MITMConfigurationError.invalidLocalFilePath
            }
            guard (100...599).contains(mapLocal.statusCode) else {
                throw MITMConfigurationError.invalidStatusCode(mapLocal.statusCode)
            }
            try validateRegex(mapLocal.urlPattern)
        }
        for bp in breakpoints {
            guard !bp.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MITMConfigurationError.invalidRuleName
            }
            try validateRegex(bp.urlPattern)
        }

        return self
    }

    /// Serializes configuration together with transient Keychain CA PEMs for in-memory
    /// core activation (`caCertPEM` & `caKeyPEM` are never written to disk by the core).
    public func corePayloadData(caCertPEM: String, caKeyPEM: String) throws -> Data {
        struct CoreURLRewriteRule: Encodable {
            let pattern: String
            let replacement: String
            let mode: String
            let method: String?
            let mockStatus: Int?
            let mockHeaders: [String: String]?
            let mockBody: String?
            let mockBodyBase64: String?
            let isEnabled: Bool
        }
        struct CorePayload: Encodable {
            let enabled: Bool
            let hostPatterns: [String]
            let bypassHosts: [String]
            let caCertPEM: String
            let caKeyPEM: String
            let urlRewrites: [CoreURLRewriteRule]
            let headerBodyRewrites: [MITMHeaderBodyRewriteRule]
            let scripts: [MITMJSScriptRule]
        }
        let validated = try self.validated()
        let cleanedHosts = validated.hostPatterns
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let cleanedBypass = validated.bypassHosts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard validated.isEnabled else {
            let disabledPayload = CorePayload(
                enabled: false,
                hostPatterns: cleanedHosts,
                bypassHosts: cleanedBypass,
                caCertPEM: "",
                caKeyPEM: "",
                urlRewrites: [],
                headerBodyRewrites: [],
                scripts: []
            )
            return try JSONEncoder().encode(disabledPayload)
        }

        var translatedURLRewrites: [CoreURLRewriteRule] = []
        translatedURLRewrites.reserveCapacity(
            min(
                Self.maximumRewriteRules,
                validated.urlRewrites.count + validated.staticMocks.count + validated.mapLocalRules.count
            )
        )

        for rule in validated.urlRewrites where rule.isEnabled {
            translatedURLRewrites.append(
                CoreURLRewriteRule(
                    pattern: rule.pattern,
                    replacement: rule.replacement,
                    mode: rule.mode.rawValue,
                    method: nil,
                    mockStatus: nil,
                    mockHeaders: nil,
                    mockBody: nil,
                    mockBodyBase64: nil,
                    isEnabled: true
                )
            )
        }

        for mock in validated.staticMocks where mock.isEnabled {
            translatedURLRewrites.append(
                CoreURLRewriteRule(
                    pattern: mock.urlPattern,
                    replacement: "",
                    mode: "mock",
                    method: Self.normalizedMockMethod(mock.method),
                    mockStatus: mock.statusCode,
                    mockHeaders: mock.responseHeaders,
                    mockBody: mock.responseBody,
                    mockBodyBase64: nil,
                    isEnabled: true
                )
            )
        }

        for mapLocal in validated.mapLocalRules where mapLocal.isEnabled {
            let fileData = try Self.readSafeMapLocalFileData(
                at: mapLocal.localFilePath,
                ruleName: mapLocal.name
            )
            let contentType = Self.resolvedMapLocalContentType(
                explicit: mapLocal.contentType,
                filePath: mapLocal.localFilePath
            )
            let utf8Body = String(data: fileData, encoding: .utf8)
            let base64Body = utf8Body == nil ? fileData.base64EncodedString() : nil
            translatedURLRewrites.append(
                CoreURLRewriteRule(
                    pattern: mapLocal.urlPattern,
                    replacement: "",
                    mode: "mock",
                    method: nil,
                    mockStatus: mapLocal.statusCode,
                    mockHeaders: ["Content-Type": contentType],
                    mockBody: utf8Body,
                    mockBodyBase64: base64Body,
                    isEnabled: true
                )
            )
        }

        guard translatedURLRewrites.count <= Self.maximumRewriteRules else {
            throw MITMConfigurationError.tooManyRules
        }

        let payload = CorePayload(
            enabled: validated.isEnabled && !cleanedHosts.isEmpty && !caCertPEM.isEmpty && !caKeyPEM.isEmpty,
            hostPatterns: cleanedHosts,
            bypassHosts: cleanedBypass,
            caCertPEM: caCertPEM,
            caKeyPEM: caKeyPEM,
            urlRewrites: translatedURLRewrites,
            headerBodyRewrites: validated.headerBodyRewrites,
            scripts: validated.scripts
        )
        let encoded = try JSONEncoder().encode(payload)
        guard encoded.count <= Self.maximumCorePayloadBytes else {
            throw MITMValidationError.payloadTooLarge(
                byteCount: encoded.count,
                maxBytes: Self.maximumCorePayloadBytes
            )
        }
        return encoded
    }

    private static func normalizedMockMethod(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if trimmed.isEmpty || trimmed == "*" || trimmed == "ALL" {
            return nil
        }
        return trimmed
    }

    private static func readSafeMapLocalFileData(at rawPath: String, ruleName: String) throws -> Data {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !(trimmed as NSString).pathComponents.contains("..") else {
            throw MITMValidationError.mapLocalFileUnreadable(ruleName: ruleName, path: rawPath)
        }
        let expanded = (trimmed as NSString).expandingTildeInPath
        guard !(expanded as NSString).pathComponents.contains("..") else {
            throw MITMValidationError.mapLocalFileUnreadable(ruleName: ruleName, path: rawPath)
        }

        let fd = Darwin.open(expanded, O_RDONLY | O_NONBLOCK)
        guard fd >= 0 else {
            throw MITMValidationError.mapLocalFileUnreadable(ruleName: ruleName, path: rawPath)
        }
        defer { _ = Darwin.close(fd) }

        var st = stat()
        guard Darwin.fstat(fd, &st) == 0,
              (st.st_mode & S_IFMT) == S_IFREG,
              st.st_size >= 0 else {
            throw MITMValidationError.mapLocalFileUnreadable(ruleName: ruleName, path: rawPath)
        }
        guard st.st_size <= Int64(Self.maximumMapLocalFileBytes) else {
            throw MITMValidationError.mapLocalFileTooLarge(
                ruleName: ruleName,
                maxBytes: Self.maximumMapLocalFileBytes
            )
        }

        var data = Data()
        data.reserveCapacity(Int(st.st_size))
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            let remaining = Self.maximumMapLocalFileBytes + 1 - data.count
            guard remaining > 0 else {
                throw MITMValidationError.mapLocalFileTooLarge(
                    ruleName: ruleName,
                    maxBytes: Self.maximumMapLocalFileBytes
                )
            }
            let toRead = min(buffer.count, remaining)
            let bytesRead = buffer.withUnsafeMutableBytes { ptr -> Int in
                guard let base = ptr.baseAddress else { return -1 }
                return Darwin.read(fd, base, toRead)
            }
            if bytesRead < 0 {
                if errno == EINTR { continue }
                throw MITMValidationError.mapLocalFileUnreadable(ruleName: ruleName, path: rawPath)
            }
            if bytesRead == 0 {
                break
            }
            data.append(buffer, count: bytesRead)
            if data.count > Self.maximumMapLocalFileBytes {
                throw MITMValidationError.mapLocalFileTooLarge(
                    ruleName: ruleName,
                    maxBytes: Self.maximumMapLocalFileBytes
                )
            }
        }
        return data
    }

    private static func resolvedMapLocalContentType(explicit: String?, filePath: String) -> String {
        if let explicit {
            let trimmed = explicit.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        switch (filePath as NSString).pathExtension.lowercased() {
        case "json":
            return "application/json; charset=utf-8"
        case "js", "mjs", "cjs":
            return "application/javascript; charset=utf-8"
        case "html", "htm":
            return "text/html; charset=utf-8"
        case "css":
            return "text/css; charset=utf-8"
        case "xml":
            return "application/xml; charset=utf-8"
        case "svg":
            return "image/svg+xml"
        case "png":
            return "image/png"
        case "jpg", "jpeg":
            return "image/jpeg"
        case "gif":
            return "image/gif"
        case "webp":
            return "image/webp"
        case "ico":
            return "image/x-icon"
        case "pdf":
            return "application/pdf"
        case "wasm":
            return "application/wasm"
        case "yaml", "yml":
            return "application/yaml; charset=utf-8"
        case "csv":
            return "text/csv; charset=utf-8"
        case "txt", "text", "log", "md", "conf", "ini":
            return "text/plain; charset=utf-8"
        default:
            return "application/octet-stream"
        }
    }

    private func validateRegex(_ pattern: String) throws {
        guard !pattern.isEmpty else {
            throw MITMConfigurationError.invalidRegex(pattern)
        }
        do {
            _ = try NSRegularExpression(pattern: pattern)
        } catch {
            throw MITMConfigurationError.invalidRegex(pattern)
        }
    }
}

public final class MITMConfigurationStore: @unchecked Sendable {
    public static let defaultKey = "AetherRoute.MITMConfiguration"

    private let defaults: UserDefaults
    private let key: String

    public init(
        defaults: UserDefaults = .standard,
        key: String = MITMConfigurationStore.defaultKey
    ) {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> MITMConfiguration {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(MITMConfiguration.self, from: data),
              let validated = try? decoded.validated() else {
            return MITMConfiguration()
        }
        return validated
    }

    public func save(_ config: MITMConfiguration) throws {
        let validated = try config.validated()
        let data = try JSONEncoder().encode(validated)
        defaults.set(data, forKey: key)
    }
}

public struct MITMHTTPCaptureEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UInt64
    public let timestampUnixMs: UInt64
    public let method: String
    public let url: String
    public let host: String
    public let statusCode: UInt16
    public let durationMs: UInt32
    public let requestHeaders: [String: String]
    public let responseHeaders: [String: String]
    public let requestBodyPreview: String
    public let responseBodyPreview: String
    public let appliedRules: [String]

    public init(
        id: UInt64,
        timestampUnixMs: UInt64,
        method: String,
        url: String,
        host: String,
        statusCode: UInt16,
        durationMs: UInt32,
        requestHeaders: [String: String],
        responseHeaders: [String: String],
        requestBodyPreview: String,
        responseBodyPreview: String,
        appliedRules: [String] = []
    ) {
        self.id = id
        self.timestampUnixMs = timestampUnixMs
        self.method = method
        self.url = url
        self.host = host
        self.statusCode = statusCode
        self.durationMs = durationMs
        self.requestHeaders = requestHeaders
        self.responseHeaders = responseHeaders
        self.requestBodyPreview = requestBodyPreview
        self.responseBodyPreview = responseBodyPreview
        self.appliedRules = appliedRules
    }

    public static let maxBodyPreviewBytes = 4_096

    public var hasTruncatedRequestBody: Bool {
        if requestBodyPreview.utf8.count >= Self.maxBodyPreviewBytes {
            return true
        }
        if let contentLength = Self.headerIntValue("content-length", in: requestHeaders),
           contentLength > requestBodyPreview.utf8.count {
            return true
        }
        return false
    }

    public var hasTruncatedResponseBody: Bool {
        if responseBodyPreview.utf8.count >= Self.maxBodyPreviewBytes {
            return true
        }
        let contentEncoding = Self.headerValue("content-encoding", in: responseHeaders)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let isIdentityEncoding = contentEncoding == nil
            || contentEncoding?.isEmpty == true
            || contentEncoding == "identity"
        if isIdentityEncoding,
           let contentLength = Self.headerIntValue("content-length", in: responseHeaders),
           contentLength > responseBodyPreview.utf8.count {
            return true
        }
        return false
    }

    public var hasTruncatedBody: Bool {
        hasTruncatedRequestBody || hasTruncatedResponseBody
    }

    public static let sensitiveHeaderNames: Set<String> = [
        "authorization",
        "proxy-authorization",
        "cookie",
        "set-cookie",
        "x-api-key",
        "api-key",
        "x-auth-token",
    ]

    public static func isSensitiveHeader(_ name: String) -> Bool {
        sensitiveHeaderNames.contains(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    public func cURLCommand(redactSensitiveHeaders: Bool = true) -> String {
        let safeMethod = Self.sanitizeMethodToken(method)
        var parts: [String] = ["curl -X \(Self.shellSingleQuote(safeMethod))", Self.shellSingleQuote(url)]
        for key in requestHeaders.keys.sorted() {
            guard let rawValue = requestHeaders[key] else { continue }
            let lower = key.lowercased()
            if lower == "content-length" || lower == "host" { continue }
            let value = (redactSensitiveHeaders && Self.isSensitiveHeader(key)) ? "[REDACTED]" : rawValue
            parts.append("-H \(Self.shellSingleQuote("\(key): \(value)"))")
        }
        if !requestBodyPreview.isEmpty {
            parts.append("--data-raw \(Self.shellSingleQuote(requestBodyPreview))")
        }
        var command = parts.joined(separator: " ")
        if hasTruncatedRequestBody {
            command += " # Note: request body preview truncated at \(Self.maxBodyPreviewBytes) bytes"
        }
        return command
    }

    static func headerValue(_ name: String, in headers: [String: String]) -> String? {
        for (key, value) in headers where key.caseInsensitiveCompare(name) == .orderedSame {
            return value
        }
        return nil
    }

    static func headerIntValue(_ name: String, in headers: [String: String]) -> Int? {
        guard let raw = headerValue(name, in: headers)?
            .trimmingCharacters(in: .whitespacesAndNewlines) else {
            return nil
        }
        return Int(raw)
    }

    /// Validates an HTTP method as a strict RFC 9110 `tchar` token; falls back to `"GET"`.
    private static func sanitizeMethodToken(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 32 else { return "GET" }
        let isValidHTTPToken = trimmed.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            if (v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A) {
                return true
            }
            switch v {
            case 0x21, 0x23, 0x24, 0x25, 0x26, 0x27, 0x2A, 0x2B, 0x2D, 0x2E,
                 0x5E, 0x5F, 0x60, 0x7C, 0x7E:
                return true
            default:
                return false
            }
        }
        return isValidHTTPToken ? trimmed : "GET"
    }

    private static func shellSingleQuote(_ value: String) -> String {
        let stripped = value.unicodeScalars.filter { $0 != "\0" }
        let s = String(String.UnicodeScalarView(stripped))
        let escaped = s.replacingOccurrences(of: "'", with: "'\"'\"'")
        return "'\(escaped)'"
    }
}

/// Encodes `MITMHTTPCaptureEntry` snapshots into HAR 1.2 JSON (`log.version = "1.2"`).
public enum MITMHAREncoder {
    private struct Document: Encodable {
        let log: Log
    }

    private struct Log: Encodable {
        let version: String
        let creator: Creator
        let entries: [Entry]
    }

    private struct Creator: Encodable {
        let name: String
        let version: String
    }

    private struct NameValue: Encodable {
        let name: String
        let value: String
    }

    private struct PostData: Encodable {
        let mimeType: String
        let text: String
        let comment: String?
    }

    private struct Request: Encodable {
        let method: String
        let url: String
        let httpVersion: String
        let cookies: [NameValue]
        let headers: [NameValue]
        let queryString: [NameValue]
        let headersSize: Int
        let bodySize: Int
        let postData: PostData?
    }

    private struct Content: Encodable {
        let size: Int
        let mimeType: String
        let text: String
        let comment: String?
    }

    private struct Response: Encodable {
        let status: Int
        let statusText: String
        let httpVersion: String
        let cookies: [NameValue]
        let headers: [NameValue]
        let content: Content
        let redirectURL: String
        let headersSize: Int
        let bodySize: Int
    }

    private struct Cache: Encodable {}

    private struct Timings: Encodable {
        let send: Double
        let wait: Double
        let receive: Double
    }

    private struct Entry: Encodable {
        let startedDateTime: String
        let time: Double
        let request: Request
        let response: Response
        let cache: Cache
        let timings: Timings
        let comment: String?
    }

    public static func encode(
        entries: [MITMHTTPCaptureEntry],
        creatorName: String = "AetherRoute",
        creatorVersion: String = "3.5.3",
        prettyPrinted: Bool = true,
        redactSensitiveHeaders: Bool = true
    ) throws -> Data {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let harEntries = entries.map { entry -> Entry in
            let startedDate = Date(timeIntervalSince1970: Double(entry.timestampUnixMs) / 1_000.0)
            let startedDateTime = formatter.string(from: startedDate)
            let queryItems = URLComponents(string: entry.url)?.queryItems ?? []
            let queryString = queryItems.map { NameValue(name: $0.name, value: $0.value ?? "") }

            let reqHeaders = sortedHeaderPairs(entry.requestHeaders, redactSensitiveHeaders: redactSensitiveHeaders)
            let respHeaders = sortedHeaderPairs(entry.responseHeaders, redactSensitiveHeaders: redactSensitiveHeaders)

            let reqBodyBytes = MITMHTTPCaptureEntry.headerIntValue("content-length", in: entry.requestHeaders)
                ?? entry.requestBodyPreview.utf8.count
            let reqMime = MITMHTTPCaptureEntry.headerValue("content-type", in: entry.requestHeaders)
                ?? "application/octet-stream"
            let postData: PostData? = entry.requestBodyPreview.isEmpty
                ? nil
                : PostData(
                    mimeType: reqMime,
                    text: entry.requestBodyPreview,
                    comment: entry.hasTruncatedRequestBody
                        ? "Preview truncated at \(MITMHTTPCaptureEntry.maxBodyPreviewBytes) bytes"
                        : nil
                )

            let respBodyBytes = MITMHTTPCaptureEntry.headerIntValue("content-length", in: entry.responseHeaders)
                ?? entry.responseBodyPreview.utf8.count
            let respMime = MITMHTTPCaptureEntry.headerValue("content-type", in: entry.responseHeaders)
                ?? "application/octet-stream"
            let redirectURL = MITMHTTPCaptureEntry.headerValue("location", in: entry.responseHeaders) ?? ""
            let statusText = HTTPURLResponse.localizedString(forStatusCode: Int(entry.statusCode))

            return Entry(
                startedDateTime: startedDateTime,
                time: Double(entry.durationMs),
                request: Request(
                    method: entry.method,
                    url: entry.url,
                    httpVersion: "HTTP/1.1",
                    cookies: [],
                    headers: reqHeaders,
                    queryString: queryString,
                    headersSize: -1,
                    bodySize: reqBodyBytes,
                    postData: postData
                ),
                response: Response(
                    status: Int(entry.statusCode),
                    statusText: statusText,
                    httpVersion: "HTTP/1.1",
                    cookies: [],
                    headers: respHeaders,
                    content: Content(
                        size: respBodyBytes,
                        mimeType: respMime,
                        text: entry.responseBodyPreview,
                        comment: entry.hasTruncatedResponseBody
                            ? "Preview truncated at \(MITMHTTPCaptureEntry.maxBodyPreviewBytes) bytes"
                            : nil
                    ),
                    redirectURL: redirectURL,
                    headersSize: -1,
                    bodySize: respBodyBytes
                ),
                cache: Cache(),
                timings: Timings(
                    send: 0,
                    wait: Double(entry.durationMs),
                    receive: 0
                ),
                comment: entry.appliedRules.isEmpty
                    ? nil
                    : "Applied rules: \(entry.appliedRules.joined(separator: ", "))"
            )
        }

        let document = Document(
            log: Log(
                version: "1.2",
                creator: Creator(name: creatorName, version: creatorVersion),
                entries: harEntries
            )
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = prettyPrinted
            ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            : [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(document)
    }

    private static func sortedHeaderPairs(_ headers: [String: String], redactSensitiveHeaders: Bool) -> [NameValue] {
        headers.keys.sorted().compactMap { key in
            guard let rawValue = headers[key] else { return nil }
            let value = (redactSensitiveHeaders && MITMHTTPCaptureEntry.isSensitiveHeader(key)) ? "[REDACTED]" : rawValue
            return NameValue(name: key, value: value)
        }
    }
}

public struct MITMScriptNotification: Identifiable, Codable, Equatable, Sendable {
    public let id: UInt64
    public let timestampUnixMs: UInt64
    public let scriptName: String
    public let title: String
    public let subtitle: String
    public let body: String

    public init(
        id: UInt64,
        timestampUnixMs: UInt64,
        scriptName: String,
        title: String,
        subtitle: String,
        body: String
    ) {
        self.id = id
        self.timestampUnixMs = timestampUnixMs
        self.scriptName = scriptName
        self.title = title
        self.subtitle = subtitle
        self.body = body
    }
}

// MARK: - JSON Syntax Tree & Pretty Formatter for MITM Capture Inspector

public struct MITMJSONTreeNode: Identifiable, Equatable, Sendable {
    public enum ValueKind: Equatable, Sendable {
        case object(count: Int)
        case array(count: Int)
        case string
        case number
        case bool
        case null
    }

    public let id: String
    public let key: String
    public let valuePreview: String
    public let kind: ValueKind
    public let children: [MITMJSONTreeNode]?

    public init(
        id: String,
        key: String,
        valuePreview: String,
        kind: ValueKind,
        children: [MITMJSONTreeNode]? = nil
    ) {
        self.id = id
        self.key = key
        self.valuePreview = valuePreview
        self.kind = kind
        self.children = children
    }
}

public enum MITMJSONInspector {
    public static func prettyPrinted(_ rawText: String) -> String? {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              JSONSerialization.isValidJSONObject(object),
              let formatted = try? JSONSerialization.data(
                  withJSONObject: object,
                  options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
              ) else {
            return nil
        }
        return String(data: formatted, encoding: .utf8)
    }

    public static func parseTree(_ rawText: String) -> [MITMJSONTreeNode]? {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        if let dict = object as? [String: Any] {
            return dict.keys.sorted().map { key in
                buildNode(id: "$.\(key)", key: key, value: dict[key] as Any, depth: 0)
            }
        }
        if let array = object as? [Any] {
            return array.enumerated().map { index, element in
                buildNode(id: "$[\(index)]", key: "[\(index)]", value: element, depth: 0)
            }
        }
        return nil
    }

    private static func buildNode(
        id: String,
        key: String,
        value: Any,
        depth: Int
    ) -> MITMJSONTreeNode {
        guard depth < 16 else {
            return MITMJSONTreeNode(id: id, key: key, valuePreview: "…", kind: .string)
        }
        if let dict = value as? [String: Any] {
            let children = dict.keys.sorted().map { childKey in
                buildNode(id: "\(id).\(childKey)", key: childKey, value: dict[childKey] as Any, depth: depth + 1)
            }
            return MITMJSONTreeNode(
                id: id,
                key: key,
                valuePreview: "{\(dict.count)}",
                kind: .object(count: dict.count),
                children: children.isEmpty ? nil : children
            )
        }
        if let array = value as? [Any] {
            let children = array.enumerated().map { index, element in
                buildNode(id: "\(id)[\(index)]", key: "[\(index)]", value: element, depth: depth + 1)
            }
            return MITMJSONTreeNode(
                id: id,
                key: key,
                valuePreview: "[\(array.count)]",
                kind: .array(count: array.count),
                children: children.isEmpty ? nil : children
            )
        }
        if value is NSNull {
            return MITMJSONTreeNode(id: id, key: key, valuePreview: "null", kind: .null)
        }
        if let str = value as? String {
            return MITMJSONTreeNode(id: id, key: key, valuePreview: "\"\(str)\"", kind: .string)
        }
        if let num = value as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() {
                return MITMJSONTreeNode(id: id, key: key, valuePreview: num.boolValue ? "true" : "false", kind: .bool)
            }
            return MITMJSONTreeNode(id: id, key: key, valuePreview: num.stringValue, kind: .number)
        }
        return MITMJSONTreeNode(id: id, key: key, valuePreview: String(describing: value), kind: .string)
    }
}
