import Darwin
import Foundation
import Security

public struct LocalProxySettings: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public static let permittedPorts = 1_024...65_535
    public static let defaultSystemProxyBypassDomains: [String] = [
        "localhost",
        "127.0.0.1",
        "::1",
        "*.local",
        "169.254/16",
        "10.0.0.0/8",
        "172.16.0.0/12",
        "192.168.0.0/16",
    ]

    public var version: Int
    public var isEnabled: Bool
    public var httpPort: Int
    public var socksPort: Int
    public var allowLAN: Bool
    public var setAsSystemProxy: Bool
    public var systemProxyBypassDomains: [String]
    public var lanAuthenticationEnabled: Bool
    public var lanAuthenticationUsername: String
    public var lanAllowedClientCIDRs: [String]
    public var blockLANPrivateTargets: Bool

    public init(
        version: Int = Self.currentVersion,
        isEnabled: Bool = false,
        httpPort: Int = 7_890,
        socksPort: Int = 7_891,
        allowLAN: Bool = false,
        setAsSystemProxy: Bool = false,
        systemProxyBypassDomains: [String] = Self.defaultSystemProxyBypassDomains,
        lanAuthenticationEnabled: Bool = false,
        lanAuthenticationUsername: String = "",
        lanAllowedClientCIDRs: [String] = [],
        blockLANPrivateTargets: Bool = true
    ) {
        self.version = version
        self.isEnabled = isEnabled
        self.httpPort = httpPort
        self.socksPort = socksPort
        self.allowLAN = allowLAN
        self.setAsSystemProxy = setAsSystemProxy
        self.systemProxyBypassDomains = systemProxyBypassDomains
        self.lanAuthenticationEnabled = lanAuthenticationEnabled
        self.lanAuthenticationUsername = lanAuthenticationUsername
        self.lanAllowedClientCIDRs = lanAllowedClientCIDRs
        self.blockLANPrivateTargets = blockLANPrivateTargets
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case isEnabled
        case httpPort
        case socksPort
        case allowLAN
        case setAsSystemProxy
        case systemProxyBypassDomains
        case lanAuthenticationEnabled
        case lanAuthenticationUsername
        case lanAllowedClientCIDRs
        case blockLANPrivateTargets
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
        self.isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        self.httpPort = try container.decodeIfPresent(Int.self, forKey: .httpPort) ?? 7_890
        self.socksPort = try container.decodeIfPresent(Int.self, forKey: .socksPort) ?? 7_891
        self.allowLAN = try container.decodeIfPresent(Bool.self, forKey: .allowLAN) ?? false
        self.setAsSystemProxy = try container.decodeIfPresent(Bool.self, forKey: .setAsSystemProxy) ?? false
        self.systemProxyBypassDomains = try container.decodeIfPresent(
            [String].self,
            forKey: .systemProxyBypassDomains
        ) ?? Self.defaultSystemProxyBypassDomains
        self.lanAuthenticationEnabled = try container.decodeIfPresent(Bool.self, forKey: .lanAuthenticationEnabled) ?? false
        self.lanAuthenticationUsername = try container.decodeIfPresent(String.self, forKey: .lanAuthenticationUsername) ?? ""
        self.lanAllowedClientCIDRs = try container.decodeIfPresent([String].self, forKey: .lanAllowedClientCIDRs) ?? []
        self.blockLANPrivateTargets = try container.decodeIfPresent(Bool.self, forKey: .blockLANPrivateTargets) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(httpPort, forKey: .httpPort)
        try container.encode(socksPort, forKey: .socksPort)
        try container.encode(allowLAN, forKey: .allowLAN)
        try container.encode(setAsSystemProxy, forKey: .setAsSystemProxy)
        try container.encode(systemProxyBypassDomains, forKey: .systemProxyBypassDomains)
        try container.encode(lanAuthenticationEnabled, forKey: .lanAuthenticationEnabled)
        try container.encode(lanAuthenticationUsername, forKey: .lanAuthenticationUsername)
        try container.encode(lanAllowedClientCIDRs, forKey: .lanAllowedClientCIDRs)
        try container.encode(blockLANPrivateTargets, forKey: .blockLANPrivateTargets)
    }

    public func validated() throws -> Self {
        guard version == Self.currentVersion else {
            throw LocalProxySettingsError.unsupportedVersion
        }
        guard Self.permittedPorts.contains(httpPort) else {
            throw LocalProxySettingsError.invalidHTTPPort(httpPort)
        }
        guard Self.permittedPorts.contains(socksPort) else {
            throw LocalProxySettingsError.invalidSOCKSPort(socksPort)
        }
        guard httpPort != socksPort else {
            throw LocalProxySettingsError.duplicatePorts(httpPort)
        }
        var normalizedBypass: [String] = []
        var seenBypass = Set<String>()
        for rawDomain in systemProxyBypassDomains {
            let trimmed = rawDomain.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                continue
            }
            if trimmed.hasPrefix("-")
                || trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) != nil
                || trimmed.contains("\0") {
                throw LocalProxySettingsError.invalidBypassDomain(rawDomain)
            }
            let lower = trimmed.lowercased()
            if seenBypass.insert(lower).inserted {
                normalizedBypass.append(trimmed)
            }
        }
        let trimmedUsername = lanAuthenticationUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedUsername.isEmpty {
            if trimmedUsername.contains(":")
                || trimmedUsername.utf8.count > 255
                || trimmedUsername.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
                throw LocalProxySettingsError.invalidLANAuthUsername(lanAuthenticationUsername)
            }
        }
        var normalizedCIDRs: [String] = []
        var seenCIDRs = Set<String>()
        for rawCIDR in lanAllowedClientCIDRs {
            let trimmed = rawCIDR.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            guard let parsed = LANClientCIDRMatcher.parseCIDR(trimmed) else {
                throw LocalProxySettingsError.invalidAllowedCIDR(rawCIDR)
            }
            if seenCIDRs.insert(parsed.canonicalText).inserted {
                normalizedCIDRs.append(parsed.canonicalText)
            }
        }
        var copy = self
        copy.systemProxyBypassDomains = normalizedBypass
        copy.lanAuthenticationUsername = trimmedUsername
        copy.lanAllowedClientCIDRs = normalizedCIDRs
        return copy
    }

    /// A copy-only command for the user's current shell. The fixed loopback
    /// host and validated integer ports make shell escaping unnecessary.
    public func shellEnvironmentCommand() throws -> String {
        let settings = try validated()
        guard settings.isEnabled || settings.allowLAN || settings.setAsSystemProxy else {
            throw LocalProxySettingsError.disabled
        }
        return [
            "export HTTP_PROXY=http://127.0.0.1:\(settings.httpPort)",
            "export HTTPS_PROXY=http://127.0.0.1:\(settings.httpPort)",
            "export ALL_PROXY=socks5h://127.0.0.1:\(settings.socksPort)",
            "export http_proxy=\"$HTTP_PROXY\"",
            "export https_proxy=\"$HTTPS_PROXY\"",
            "export all_proxy=\"$ALL_PROXY\"",
            "export NO_PROXY=localhost,127.0.0.1,::1",
            "export no_proxy=\"$NO_PROXY\"",
        ].joined(separator: "; ")
    }

    /// A copy-friendly configuration guide for devices in the same local network.
    public func lanConfigurationGuide(lanIP: String) -> String {
        """
        [AetherRoute LAN Shared Proxy]
        Configure proxy settings on devices on the same Wi-Fi network:
        • Proxy Type: HTTP / Web Proxy (Manual)
        • Server / Hostname: \(lanIP)
        • Port: \(httpPort)
        (SOCKS5 Port: \(socksPort))
        """
    }

    /// Export shell environment for another machine on the same LAN.
    public func lanShellEnvironmentCommand(lanIP: String) throws -> String {
        let settings = try validated()
        guard settings.allowLAN else {
            throw LocalProxySettingsError.disabled
        }
        return [
            "export HTTP_PROXY=http://\(lanIP):\(settings.httpPort)",
            "export HTTPS_PROXY=http://\(lanIP):\(settings.httpPort)",
            "export ALL_PROXY=socks5h://\(lanIP):\(settings.socksPort)",
            "export http_proxy=\"$HTTP_PROXY\"",
            "export https_proxy=\"$HTTPS_PROXY\"",
            "export all_proxy=\"$ALL_PROXY\"",
            "export NO_PROXY=localhost,127.0.0.1,::1,\(lanIP)",
            "export no_proxy=\"$NO_PROXY\"",
        ].joined(separator: "; ")
    }

    public static let clearShellEnvironmentCommand =
        "unset HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY http_proxy https_proxy all_proxy no_proxy"
}

public enum LocalProxySettingsError: LocalizedError, Equatable, Sendable {
    case unsupportedVersion
    case invalidHTTPPort(Int)
    case invalidSOCKSPort(Int)
    case duplicatePorts(Int)
    case invalidBypassDomain(String)
    case invalidLANAuthUsername(String)
    case invalidAllowedCIDR(String)
    case disabled

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion:
            "The local proxy settings version is not supported."
        case let .invalidHTTPPort(port):
            "HTTP proxy port \(port) is outside the supported range."
        case let .invalidSOCKSPort(port):
            "SOCKS5 proxy port \(port) is outside the supported range."
        case let .duplicatePorts(port):
            "HTTP and SOCKS5 proxy ports cannot both use \(port)."
        case let .invalidBypassDomain(domain):
            "Invalid system proxy bypass domain: \(domain)"
        case let .invalidLANAuthUsername(username):
            "Invalid LAN proxy username: \(username)"
        case let .invalidAllowedCIDR(cidr):
            "Invalid allowed LAN client IP or CIDR: \(cidr)"
        case .disabled:
            "Enable the local proxy before copying its shell environment."
        }
    }
}

/// Parses and matches client source IP addresses against IPv4/IPv6 CIDR rules.
public enum LANClientCIDRMatcher: Sendable {
    public struct CIDRRule: Equatable, Sendable {
        public let isIPv6: Bool
        public let addressBytes: [UInt8]
        public let prefixLength: Int
        public let canonicalText: String

        public func matches(addressBytes candidate: [UInt8], isIPv6 candidateIsIPv6: Bool) -> Bool {
            // Normalize IPv4-mapped IPv6 (::ffff:a.b.c.d) against IPv4 CIDR rules
            if !isIPv6 && candidateIsIPv6,
               candidate.count == 16,
               candidate[0..<10].allSatisfy({ $0 == 0 }),
               candidate[10] == 0xff,
               candidate[11] == 0xff {
                return matches(addressBytes: Array(candidate[12..<16]), isIPv6: false)
            }
            guard isIPv6 == candidateIsIPv6,
                  addressBytes.count == candidate.count else {
                return false
            }
            let fullBytes = prefixLength / 8
            let remainingBits = prefixLength % 8
            for index in 0..<fullBytes {
                if addressBytes[index] != candidate[index] {
                    return false
                }
            }
            if remainingBits > 0 {
                let mask = UInt8(truncatingIfNeeded: 0xFF << (8 - remainingBits))
                if (addressBytes[fullBytes] & mask) != (candidate[fullBytes] & mask) {
                    return false
                }
            }
            return true
        }
    }

    public static let defaultAllowedPrivateCIDRs: [String] = [
        "127.0.0.0/8",
        "::1/128",
        "10.0.0.0/8",
        "172.16.0.0/12",
        "192.168.0.0/16",
        "fe80::/10",
        "fc00::/7",
    ]

    private static let loopbackRules: [CIDRRule] = [
        parseCIDR("127.0.0.0/8")!,
        parseCIDR("::1/128")!,
    ]

    private static let defaultPrivateRules: [CIDRRule] = defaultAllowedPrivateCIDRs.compactMap(parseCIDR)

    public static func parseAddress(_ raw: String) -> (bytes: [UInt8], isIPv6: Bool)? {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("["), trimmed.hasSuffix("]"), trimmed.count >= 2 {
            trimmed = String(trimmed.dropFirst().dropLast())
        }
        if let zoneIndex = trimmed.firstIndex(of: "%") {
            trimmed = String(trimmed[..<zoneIndex])
        }
        guard !trimmed.isEmpty else { return nil }

        var addr4 = in_addr()
        if trimmed.withCString({ Darwin.inet_pton(AF_INET, $0, &addr4) }) == 1 {
            let bytes = withUnsafeBytes(of: &addr4) { Array($0) }
            return (bytes, false)
        }
        var addr6 = in6_addr()
        if trimmed.withCString({ Darwin.inet_pton(AF_INET6, $0, &addr6) }) == 1 {
            let bytes = withUnsafeBytes(of: &addr6) { Array($0) }
            return (bytes, true)
        }
        return nil
    }

    public static func parseCIDR(_ raw: String) -> CIDRRule? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: "/", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return nil }
        guard let (bytes, isIPv6) = parseAddress(String(parts[0])) else { return nil }
        let maxPrefix = isIPv6 ? 128 : 32
        let prefix: Int
        if parts.count == 2 {
            guard let parsedPrefix = Int(parts[1]), (0...maxPrefix).contains(parsedPrefix) else {
                return nil
            }
            prefix = parsedPrefix
        } else {
            prefix = maxPrefix
        }

        // Format canonical IP text
        let canonicalIP: String
        if isIPv6 {
            var addr6 = in6_addr()
            _ = withUnsafeMutableBytes(of: &addr6) { dst in
                bytes.copyBytes(to: dst)
            }
            var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            canonicalIP = Darwin.inet_ntop(AF_INET6, &addr6, &buf, socklen_t(INET6_ADDRSTRLEN))
                .map { String(cString: $0).lowercased() } ?? String(parts[0]).lowercased()
        } else {
            canonicalIP = bytes.map(String.init).joined(separator: ".")
        }
        let canonicalText = parts.count == 2 ? "\(canonicalIP)/\(prefix)" : canonicalIP
        return CIDRRule(
            isIPv6: isIPv6,
            addressBytes: bytes,
            prefixLength: prefix,
            canonicalText: canonicalText
        )
    }

    /// Evaluates whether a client peer IP is allowed to use the LAN proxy.
    /// Loopback clients are always permitted. When `configuredCIDRs` is empty,
    /// RFC1918 private LAN and IPv6 link-local/ULA ranges are allowed by default.
    /// When `configuredCIDRs` is non-empty, only loopback and listed CIDRs match.
    public static func isClientAllowed(_ rawAddress: String, configuredCIDRs: [String]) -> Bool {
        guard let (bytes, isIPv6) = parseAddress(rawAddress) else {
            return false
        }
        if loopbackRules.contains(where: { $0.matches(addressBytes: bytes, isIPv6: isIPv6) }) {
            return true
        }
        let activeRules: [CIDRRule]
        if configuredCIDRs.isEmpty {
            activeRules = defaultPrivateRules
        } else {
            activeRules = configuredCIDRs.compactMap(parseCIDR)
            if activeRules.isEmpty {
                return false
            }
        }
        return activeRules.contains { $0.matches(addressBytes: bytes, isIPv6: isIPv6) }
    }
}

/// Keychain-backed password storage for optional LAN Proxy authentication (local-only, never iCloud synced).
public final class LANProxyCredentialStore: @unchecked Sendable {
    public static let service = "com.aetherroute.desktop.lan-proxy"
    public static let account = "lan-proxy-password"

    public typealias KeychainRead = @Sendable ([String: Any]) throws -> Data?
    public typealias KeychainWrite = @Sendable ([String: Any], Data) throws -> Void
    public typealias KeychainDelete = @Sendable ([String: Any]) throws -> Void

    private let read: KeychainRead
    private let write: KeychainWrite
    private let delete: KeychainDelete

    public init(
        read: @escaping KeychainRead = LANProxyCredentialStore.defaultRead,
        write: @escaping KeychainWrite = LANProxyCredentialStore.defaultWrite,
        delete: @escaping KeychainDelete = LANProxyCredentialStore.defaultDelete
    ) {
        self.read = read
        self.write = write
        self.delete = delete
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account,
            kSecUseDataProtectionKeychain as String: true,
            kSecAttrSynchronizable as String: false,
        ]
    }

    public func loadPassword() -> String? {
        guard let data = try? read(baseQuery()),
              let password = String(data: data, encoding: .utf8),
              !password.isEmpty else {
            return nil
        }
        return password
    }

    public func savePassword(_ password: String) throws {
        if password.isEmpty {
            try clearPassword()
            return
        }
        guard password.utf8.count <= 255 else {
            throw NSError(
                domain: "AetherRoute.LANProxyCredentialStore",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "LAN proxy password must be 255 bytes or fewer."]
            )
        }
        try write(baseQuery(), Data(password.utf8))
    }

    public func clearPassword() throws {
        try delete(baseQuery())
    }

    @Sendable public static func defaultRead(_ query: [String: Any]) throws -> Data? {
        var lookup = query
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        return result as? Data
    }

    @Sendable public static func defaultWrite(_ query: [String: Any], _ data: Data) throws {
        let attributes: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus != errSecItemNotFound {
            _ = SecItemDelete(query as CFDictionary)
        }
        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
        }
    }

    @Sendable public static func defaultDelete(_ query: [String: Any]) throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }
}

public struct LocalProxySettingsStore {
    public static let storageKey = "AetherRoute.LocalProxySettings"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Corrupt, future, or invalid values fail closed to the disabled default.
    public func load() -> LocalProxySettings {
        guard let data = defaults.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode(
                  LocalProxySettings.self,
                  from: data
              ),
              let validated = try? decoded.validated() else {
            return LocalProxySettings()
        }
        return validated
    }

    public func save(_ settings: LocalProxySettings) throws {
        let validated = try settings.validated()
        defaults.set(
            try JSONEncoder().encode(validated),
            forKey: Self.storageKey
        )
    }
}

public struct SystemProxyCommandOutput: Equatable, Sendable {
    public let exitCode: Int32
    public let standardOutput: String
    public let standardError: String

    public init(exitCode: Int32, standardOutput: String, standardError: String) {
        self.exitCode = exitCode
        self.standardOutput = standardOutput
        self.standardError = standardError
    }
}

public protocol SystemProxyCommandExecuting: Sendable {
    func run(executablePath: String, arguments: [String]) throws -> SystemProxyCommandOutput
}

public struct ProcessSystemProxyCommandExecutor: SystemProxyCommandExecuting {
    public init() {}

    public func run(executablePath: String, arguments: [String]) throws -> SystemProxyCommandOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try process.run()
        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return SystemProxyCommandOutput(
            exitCode: process.terminationStatus,
            standardOutput: String(data: stdoutData, encoding: .utf8) ?? "",
            standardError: String(data: stderrData, encoding: .utf8) ?? ""
        )
    }
}

public enum SystemProxyConfiguratorError: LocalizedError, Equatable, Sendable {
    case commandFailed(command: String, exitCode: Int32, stderr: String)

    public var errorDescription: String? {
        switch self {
        case let .commandFailed(command, exitCode, stderr):
            let trimmedError = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedError.isEmpty {
                return "networksetup \(command) exited with status \(exitCode)."
            }
            return "networksetup \(command) failed (\(exitCode)): \(trimmedError)"
        }
    }
}

public final class SystemProxyConfigurator: @unchecked Sendable {
    public static let defaultBackupKey = "AetherRoute.SystemProxyBackupState"
    public static let networksetupPath = "/usr/sbin/networksetup"

    private struct ProxyEndpointSnapshot: Codable, Equatable {
        let enabled: Bool
        let server: String
        let port: Int
    }

    private struct ServiceBackup: Codable, Equatable {
        let web: ProxyEndpointSnapshot
        let secure: ProxyEndpointSnapshot
        let socks: ProxyEndpointSnapshot
        let bypassDomains: [String]
    }

    private struct BackupState: Codable, Equatable {
        var services: [String: ServiceBackup]
    }

    private let executor: any SystemProxyCommandExecuting
    private let defaults: UserDefaults
    private let backupKey: String
    private let lock = NSLock()

    public init(
        executor: any SystemProxyCommandExecuting = ProcessSystemProxyCommandExecutor(),
        defaults: UserDefaults = .standard,
        backupKey: String = SystemProxyConfigurator.defaultBackupKey
    ) {
        self.executor = executor
        self.defaults = defaults
        self.backupKey = backupKey
    }

    public var hasPendingBackup: Bool {
        lock.lock()
        defer { lock.unlock() }
        return defaults.data(forKey: backupKey) != nil
    }

    public func apply(settings: LocalProxySettings) throws {
        let validated = try settings.validated()
        guard validated.setAsSystemProxy else {
            try restorePendingIfNeeded()
            return
        }

        lock.lock()
        defer { lock.unlock() }

        let services = try listNetworkServices(includeDisabled: false)
        let hadPriorBackup = defaults.data(forKey: backupKey) != nil
        var backup = loadBackupLocked() ?? BackupState(services: [:])
        var didUpdateBackup = false

        for service in services where backup.services[service] == nil {
            backup.services[service] = try snapshotService(service)
            didUpdateBackup = true
        }
        if didUpdateBackup || !hadPriorBackup {
            try saveBackupLocked(backup)
        }

        let httpPortString = String(validated.httpPort)
        let socksPortString = String(validated.socksPort)
        let bypassArgs = validated.systemProxyBypassDomains.isEmpty
            ? ["Empty"]
            : validated.systemProxyBypassDomains

        var touchedServices: [String] = []
        do {
            for service in services {
                touchedServices.append(service)
                _ = try runChecked(["-setwebproxy", service, "127.0.0.1", httpPortString])
                _ = try runChecked(["-setwebproxystate", service, "on"])
                _ = try runChecked(["-setsecurewebproxy", service, "127.0.0.1", httpPortString])
                _ = try runChecked(["-setsecurewebproxystate", service, "on"])
                _ = try runChecked(["-setsocksfirewallproxy", service, "127.0.0.1", socksPortString])
                _ = try runChecked(["-setsocksfirewallproxystate", service, "on"])
                _ = try runChecked(["-setproxybypassdomains", service] + bypassArgs)
            }
        } catch {
            var allRolledBack = true
            for service in touchedServices {
                guard let snapshot = backup.services[service] else { continue }
                do {
                    try restoreServiceSnapshot(snapshot, service: service)
                } catch {
                    allRolledBack = false
                }
            }
            if allRolledBack && !hadPriorBackup {
                defaults.removeObject(forKey: backupKey)
            }
            throw error
        }
    }

    public func restore() throws {
        try restorePendingIfNeeded()
    }

    public func restorePendingIfNeeded() throws {
        lock.lock()
        defer { lock.unlock() }

        guard var backup = loadBackupLocked() else {
            return
        }

        // Disabled network services (prefixed with `*` in `networksetup -listallnetworkservices`)
        // still exist in macOS preferences and accept proxy restore commands; only truly removed
        // interfaces absent from the service list are skipped.
        let knownServices: Set<String>? = (try? listNetworkServices(includeDisabled: true)).map(Set.init)
        var firstError: Error?
        var remainingServices: [String: ServiceBackup] = [:]

        for service in backup.services.keys.sorted() {
            guard let snapshot = backup.services[service] else { continue }
            if let knownServices, !knownServices.contains(service) {
                continue
            }
            do {
                try restoreServiceSnapshot(snapshot, service: service)
            } catch {
                if firstError == nil {
                    firstError = error
                }
                remainingServices[service] = snapshot
            }
        }

        if remainingServices.isEmpty {
            defaults.removeObject(forKey: backupKey)
        } else {
            backup.services = remainingServices
            try? saveBackupLocked(backup)
        }
        if let firstError {
            throw firstError
        }
    }

    private func restoreServiceSnapshot(_ snapshot: ServiceBackup, service: String) throws {
        try restoreEndpoint(
            snapshot.web,
            service: service,
            setCommand: "-setwebproxy",
            stateCommand: "-setwebproxystate"
        )
        try restoreEndpoint(
            snapshot.secure,
            service: service,
            setCommand: "-setsecurewebproxy",
            stateCommand: "-setsecurewebproxystate"
        )
        try restoreEndpoint(
            snapshot.socks,
            service: service,
            setCommand: "-setsocksfirewallproxy",
            stateCommand: "-setsocksfirewallproxystate"
        )
        let bypassArgs = snapshot.bypassDomains.isEmpty ? ["Empty"] : snapshot.bypassDomains
        _ = try runChecked(["-setproxybypassdomains", service] + bypassArgs)
    }

    private func restoreEndpoint(
        _ snapshot: ProxyEndpointSnapshot,
        service: String,
        setCommand: String,
        stateCommand: String
    ) throws {
        if !snapshot.server.isEmpty, snapshot.port > 0 {
            _ = try runChecked([setCommand, service, snapshot.server, String(snapshot.port)])
        }
        _ = try runChecked([stateCommand, service, snapshot.enabled ? "on" : "off"])
    }

    private func listNetworkServices(includeDisabled: Bool) throws -> [String] {
        let output = try runChecked(["-listallnetworkservices"])
        return output.standardOutput
            .components(separatedBy: .newlines)
            .compactMap { rawLine in
                let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, !trimmed.hasPrefix("An asterisk") else {
                    return nil
                }
                if trimmed.hasPrefix("*") {
                    guard includeDisabled else { return nil }
                    let name = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
                    return name.isEmpty ? nil : name
                }
                return trimmed
            }
    }

    private func snapshotService(_ service: String) throws -> ServiceBackup {
        let webOut = try runChecked(["-getwebproxy", service])
        let secureOut = try runChecked(["-getsecurewebproxy", service])
        let socksOut = try runChecked(["-getsocksfirewallproxy", service])
        let bypassOut = try runChecked(["-getproxybypassdomains", service])
        return ServiceBackup(
            web: parseProxyOutput(webOut.standardOutput),
            secure: parseProxyOutput(secureOut.standardOutput),
            socks: parseProxyOutput(socksOut.standardOutput),
            bypassDomains: parseBypassOutput(bypassOut.standardOutput)
        )
    }

    private func parseProxyOutput(_ output: String) -> ProxyEndpointSnapshot {
        var enabled = false
        var server = ""
        var port = 0
        for line in output.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if let value = trimmed.splitOnceAfter(prefix: "Enabled:") {
                enabled = value.lowercased() == "yes"
            } else if let value = trimmed.splitOnceAfter(prefix: "Server:") {
                server = value
            } else if let value = trimmed.splitOnceAfter(prefix: "Port:"), let parsedPort = Int(value) {
                port = parsedPort
            }
        }
        return ProxyEndpointSnapshot(enabled: enabled, server: server, port: port)
    }

    private func parseBypassOutput(_ output: String) -> [String] {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.localizedCaseInsensitiveContains("aren't any bypass domains") {
            return []
        }
        return output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func runChecked(_ arguments: [String]) throws -> SystemProxyCommandOutput {
        let output = try executor.run(executablePath: Self.networksetupPath, arguments: arguments)
        guard output.exitCode == 0 else {
            throw SystemProxyConfiguratorError.commandFailed(
                command: arguments.first ?? "networksetup",
                exitCode: output.exitCode,
                stderr: output.standardError
            )
        }
        return output
    }

    private func loadBackupLocked() -> BackupState? {
        guard let data = defaults.data(forKey: backupKey) else {
            return nil
        }
        return try? JSONDecoder().decode(BackupState.self, from: data)
    }

    private func saveBackupLocked(_ state: BackupState) throws {
        let data = try JSONEncoder().encode(state)
        defaults.set(data, forKey: backupKey)
    }
}

private extension String {
    func splitOnceAfter(prefix: String) -> String? {
        guard hasPrefix(prefix) else { return nil }
        return String(dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
