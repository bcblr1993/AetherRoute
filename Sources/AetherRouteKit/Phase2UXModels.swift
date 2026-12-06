import Foundation

// MARK: - Proxy Node Favorites

public final class ProxyNodeFavoritesStore: @unchecked Sendable {
    public static let defaultsKey = "AetherRoute.FavoriteProxyNodes"
    private let defaults: UserDefaults
    private let lock = NSLock()
    private var favorites: Set<String>

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.stringArray(forKey: Self.defaultsKey) ?? []
        self.favorites = Set(stored)
    }

    public var allFavorites: Set<String> {
        lock.withLock { favorites }
    }

    public func isFavorite(_ nodeName: String) -> Bool {
        lock.withLock { favorites.contains(nodeName) }
    }

    @discardableResult
    public func toggle(_ nodeName: String) -> Bool {
        let isNowFavorite: Bool = lock.withLock {
            if favorites.contains(nodeName) {
                favorites.remove(nodeName)
                defaults.set(Array(favorites).sorted(), forKey: Self.defaultsKey)
                return false
            } else {
                favorites.insert(nodeName)
                defaults.set(Array(favorites).sorted(), forKey: Self.defaultsKey)
                return true
            }
        }
        return isNowFavorite
    }

    public func prioritizingFavorites(_ members: [String]) -> [String] {
        let current = lock.withLock { favorites }
        guard !current.isEmpty else { return members }
        let pinned = members.filter { current.contains($0) }
        let rest = members.filter { !current.contains($0) }
        return pinned + rest
    }
}

// MARK: - Proxy Node Detail Extractor

public struct ProxyNodeDetail: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let protocolType: String
    public let server: String
    public let port: Int?
    public let sni: String?
    public let tls: Bool?
    public let fingerprint: String?
    public let network: String?
    public let udp: Bool?
    public let skipCertVerify: Bool?
    public let dialerProxy: String?

    public init(
        name: String,
        protocolType: String,
        server: String,
        port: Int? = nil,
        sni: String? = nil,
        tls: Bool? = nil,
        fingerprint: String? = nil,
        network: String? = nil,
        udp: Bool? = nil,
        skipCertVerify: Bool? = nil,
        dialerProxy: String? = nil
    ) {
        self.name = name
        self.protocolType = protocolType
        self.server = server
        self.port = port
        self.sni = sni
        self.tls = tls
        self.fingerprint = fingerprint
        self.network = network
        self.udp = udp
        self.skipCertVerify = skipCertVerify
        self.dialerProxy = dialerProxy
    }
}

public enum ProxyNodeDetailExtractor {
    public static func extractDetails(from yaml: String) -> [String: ProxyNodeDetail] {
        guard let root = try? ClashYAMLTreeCodec.parseDocument(yaml),
              case let .mapping(entries) = root,
              let proxiesEntry = entries.first(where: { $0.0 == "proxies" }),
              case let .sequence(proxyItems) = proxiesEntry.1 else {
            return [:]
        }

        var result: [String: ProxyNodeDetail] = [:]
        for item in proxyItems {
            guard case let .mapping(fields) = item else { continue }
            var map: [String: ClashYAMLValue] = [:]
            for (k, v) in fields {
                map[k.lowercased()] = v
            }
            guard let name = stringValue(map["name"]), !name.isEmpty else { continue }
            let proto = stringValue(map["type"]) ?? "unknown"
            let server = stringValue(map["server"]) ?? ""
            let port = intValue(map["port"])
            let sni = stringValue(map["sni"]) ?? stringValue(map["servername"])
            let tls = boolValue(map["tls"])
            let fingerprint = stringValue(map["client-fingerprint"]) ?? stringValue(map["fingerprint"])
            let network = stringValue(map["network"])
            let udp = boolValue(map["udp"])
            let skipCertVerify = boolValue(map["skip-cert-verify"])
            let dialerProxy = stringValue(map["dialer-proxy"])

            result[name] = ProxyNodeDetail(
                name: name,
                protocolType: proto,
                server: server,
                port: port,
                sni: sni,
                tls: tls,
                fingerprint: fingerprint,
                network: network,
                udp: udp,
                skipCertVerify: skipCertVerify,
                dialerProxy: dialerProxy
            )
        }
        return result
    }

    private static func stringValue(_ value: ClashYAMLValue?) -> String? {
        switch value {
        case let .string(s): s
        case let .int(i): String(i)
        default: nil
        }
    }

    private static func intValue(_ value: ClashYAMLValue?) -> Int? {
        switch value {
        case let .int(i): Int(i)
        case let .string(s): Int(s)
        default: nil
        }
    }

    private static func boolValue(_ value: ClashYAMLValue?) -> Bool? {
        switch value {
        case let .bool(b): b
        case let .string(s):
            s.lowercased() == "true" ? true : (s.lowercased() == "false" ? false : nil)
        default: nil
        }
    }
}

// MARK: - Rule Hit Count Tracker

public struct RuleHitStat: Codable, Equatable, Sendable {
    public var hitCount: UInt64
    public var lastHitAt: Date

    public init(hitCount: UInt64, lastHitAt: Date) {
        self.hitCount = hitCount
        self.lastHitAt = lastHitAt
    }
}

/// Bounded-memory tracker that counts unique connection hits per routing rule
/// from live telemetry snapshots without double-counting long-lived connections.
public struct RuleHitCountTracker: Sendable {
    public let maxTrackedConnectionIDs: Int
    private var seenConnectionIDs: Set<String> = []
    private var seenOrder: [String] = []
    private var statsByNormalizedRule: [String: RuleHitStat] = [:]

    public init(maxTrackedConnectionIDs: Int = 8_192) {
        self.maxTrackedConnectionIDs = max(64, maxTrackedConnectionIDs)
    }

    @discardableResult
    public mutating func record(
        connections: [(id: String, rule: String)],
        at timestamp: Date = .now
    ) -> Bool {
        var didChange = false
        for conn in connections {
            guard !conn.id.isEmpty, !seenConnectionIDs.contains(conn.id) else {
                continue
            }
            seenConnectionIDs.insert(conn.id)
            seenOrder.append(conn.id)
            if seenOrder.count > maxTrackedConnectionIDs {
                let evicted = seenOrder.removeFirst()
                seenConnectionIDs.remove(evicted)
            }
            let key = Self.normalizeRuleKey(conn.rule)
            guard !key.isEmpty else { continue }
            if var existing = statsByNormalizedRule[key] {
                existing.hitCount &+= 1
                existing.lastHitAt = timestamp
                statsByNormalizedRule[key] = existing
            } else {
                statsByNormalizedRule[key] = RuleHitStat(hitCount: 1, lastHitAt: timestamp)
            }
            didChange = true
        }
        return didChange
    }

    public func stat(forRule rule: String) -> RuleHitStat? {
        statsByNormalizedRule[Self.normalizeRuleKey(rule)]
    }

    public var allStats: [String: RuleHitStat] {
        statsByNormalizedRule
    }

    public mutating func reset() {
        seenConnectionIDs.removeAll()
        seenOrder.removeAll()
        statsByNormalizedRule.removeAll()
    }

    public static func normalizeRuleKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        // Normalize "TYPE,PAYLOAD,TARGET" -> "TYPE,PAYLOAD" or "MATCH"
        let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count >= 2 {
            let kind = parts[0].uppercased()
            let payload = parts[1].lowercased()
            return payload.isEmpty ? kind : "\(kind),\(payload)"
        }
        return parts[0].uppercased()
    }
}

// MARK: - Connections CSV & JSON Exporter

public struct ConnectionExportRow: Codable, Equatable, Sendable {
    public let id: String
    public let host: String
    public let destinationIP: String
    public let destinationPort: Int
    public let network: String
    public let rule: String
    public let proxyChain: String
    public let processName: String
    public let uploadBytes: UInt64
    public let downloadBytes: UInt64

    public init(
        id: String,
        host: String,
        destinationIP: String,
        destinationPort: Int,
        network: String,
        rule: String,
        proxyChain: String,
        processName: String,
        uploadBytes: UInt64,
        downloadBytes: UInt64
    ) {
        self.id = id
        self.host = host
        self.destinationIP = destinationIP
        self.destinationPort = destinationPort
        self.network = network
        self.rule = rule
        self.proxyChain = proxyChain
        self.processName = processName
        self.uploadBytes = uploadBytes
        self.downloadBytes = downloadBytes
    }
}

public enum ConnectionsExporter {
    public static func exportCSV(_ rows: [ConnectionExportRow]) -> String {
        var lines = [
            "id,host,destination_ip,destination_port,network,rule,proxy_chain,process,upload_bytes,download_bytes"
        ]
        for row in rows {
            let fields = [
                csvEscape(row.id),
                csvEscape(row.host),
                csvEscape(row.destinationIP),
                String(row.destinationPort),
                csvEscape(row.network),
                csvEscape(row.rule),
                csvEscape(row.proxyChain),
                csvEscape(row.processName),
                String(row.uploadBytes),
                String(row.downloadBytes),
            ]
            lines.append(fields.joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    public static func exportJSON(_ rows: [ConnectionExportRow]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(rows)
    }

    private static func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }
}

// MARK: - Startup Behavior Preferences

public enum StartupBehaviorPreferences {
    public static let launchSilentlyKey = "AetherRoute.LaunchSilentlyInMenuBar"
    public static let autoConnectOnLaunchKey = "AetherRoute.AutoConnectOnLaunch"

    public static func launchSilentlyInMenuBar(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: launchSilentlyKey)
    }

    public static func setLaunchSilentlyInMenuBar(_ enabled: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: launchSilentlyKey)
    }

    public static func autoConnectOnLaunch(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: autoConnectOnLaunchKey)
    }

    public static func setAutoConnectOnLaunch(_ enabled: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: autoConnectOnLaunchKey)
    }
}
