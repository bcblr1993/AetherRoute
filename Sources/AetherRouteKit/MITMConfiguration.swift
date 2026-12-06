import Foundation

public enum MITMURLRewriteMode: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case redirect302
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

public enum MITMConfigurationError: LocalizedError, Equatable, Sendable {
    case unsupportedVersion
    case invalidRegex(String)
    case invalidTimeout(Int)
    case invalidScriptName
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
        case .tooManyRules:
            return "Too many MITM rules configured."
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

    public var version: Int
    public var isEnabled: Bool
    public var hostPatterns: [String]
    public var bypassHosts: [String]
    public var urlRewrites: [MITMURLRewriteRule]
    public var headerBodyRewrites: [MITMHeaderBodyRewriteRule]
    public var scripts: [MITMJSScriptRule]

    public init(
        version: Int = Self.currentVersion,
        isEnabled: Bool = false,
        hostPatterns: [String] = [],
        bypassHosts: [String] = Self.defaultBypassHosts,
        urlRewrites: [MITMURLRewriteRule] = [],
        headerBodyRewrites: [MITMHeaderBodyRewriteRule] = [],
        scripts: [MITMJSScriptRule] = []
    ) {
        self.version = version
        self.isEnabled = isEnabled
        self.hostPatterns = hostPatterns
        self.bypassHosts = bypassHosts
        self.urlRewrites = urlRewrites
        self.headerBodyRewrites = headerBodyRewrites
        self.scripts = scripts
    }

    public func validated() throws -> Self {
        guard version == Self.currentVersion else {
            throw MITMConfigurationError.unsupportedVersion
        }
        guard urlRewrites.count <= Self.maximumRewriteRules,
              headerBodyRewrites.count <= Self.maximumRewriteRules,
              scripts.count <= Self.maximumScripts else {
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

        return self
    }

    /// Serializes configuration together with transient Keychain CA PEMs for in-memory
    /// core activation (`caCertPEM` & `caKeyPEM` are never written to disk by the core).
    public func corePayloadData(caCertPEM: String, caKeyPEM: String) throws -> Data {
        struct CorePayload: Encodable {
            let enabled: Bool
            let hostPatterns: [String]
            let bypassHosts: [String]
            let caCertPEM: String
            let caKeyPEM: String
            let urlRewrites: [MITMURLRewriteRule]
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
        let payload = CorePayload(
            enabled: validated.isEnabled && !cleanedHosts.isEmpty && !caCertPEM.isEmpty && !caKeyPEM.isEmpty,
            hostPatterns: cleanedHosts,
            bypassHosts: cleanedBypass,
            caCertPEM: caCertPEM,
            caKeyPEM: caKeyPEM,
            urlRewrites: validated.urlRewrites,
            headerBodyRewrites: validated.headerBodyRewrites,
            scripts: validated.scripts
        )
        return try JSONEncoder().encode(payload)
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
