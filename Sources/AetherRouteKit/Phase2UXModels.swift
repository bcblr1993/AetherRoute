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
    private var seenConnectionEpochs: [String: UInt64] = [:]
    private var currentEpoch: UInt64 = 0
    private var statsByNormalizedRule: [String: RuleHitStat] = [:]

    public init(maxTrackedConnectionIDs: Int = 8_192) {
        self.maxTrackedConnectionIDs = max(64, maxTrackedConnectionIDs)
    }

    public var trackedConnectionCount: Int {
        seenConnectionEpochs.count
    }

    @discardableResult
    public mutating func record(
        connections: [(id: String, rule: String)],
        at timestamp: Date = .now
    ) -> Bool {
        guard !connections.isEmpty else { return false }
        currentEpoch &+= 1
        let epoch = currentEpoch
        var didChange = false

        for conn in connections {
            guard !conn.id.isEmpty else { continue }
            if seenConnectionEpochs.updateValue(epoch, forKey: conn.id) != nil {
                continue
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

        let effectiveCap = max(maxTrackedConnectionIDs, connections.count)
        let pruneThreshold = effectiveCap + max(64, effectiveCap / 4)
        if seenConnectionEpochs.count > pruneThreshold {
            pruneInactiveConnections(currentEpoch: epoch, targetCount: effectiveCap)
        }
        return didChange
    }

    private mutating func pruneInactiveConnections(currentEpoch: UInt64, targetCount: Int) {
        let excess = seenConnectionEpochs.count - targetCount
        guard excess > 0 else { return }

        // Only evict closed connections (epoch < currentEpoch), oldest first,
        // so active flows present in the latest snapshot are never cascade-evicted.
        var closed: [(key: String, epoch: UInt64)] = []
        closed.reserveCapacity(seenConnectionEpochs.count)
        for (key, epoch) in seenConnectionEpochs where epoch < currentEpoch {
            closed.append((key, epoch))
        }
        guard !closed.isEmpty else { return }
        if closed.count <= excess {
            for entry in closed {
                seenConnectionEpochs.removeValue(forKey: entry.key)
            }
            return
        }
        closed.sort { $0.epoch < $1.epoch }
        for entry in closed.prefix(excess) {
            seenConnectionEpochs.removeValue(forKey: entry.key)
        }
    }

    public func stat(forRule rule: String) -> RuleHitStat? {
        statsByNormalizedRule[Self.normalizeRuleKey(rule)]
    }

    public var allStats: [String: RuleHitStat] {
        statsByNormalizedRule
    }

    public mutating func reset() {
        seenConnectionEpochs.removeAll()
        currentEpoch = 0
        statsByNormalizedRule.removeAll()
    }

    public static func normalizeRuleKey(_ raw: String) -> String {
        let trimmed = trimWhitespace(raw[...])
        guard !trimmed.isEmpty else { return "" }
        // Normalize "TYPE,PAYLOAD,TARGET" -> "TYPE,PAYLOAD" or "MATCH"
        if let firstComma = trimmed.firstIndex(of: ",") {
            let kindPart = trimWhitespace(trimmed[..<firstComma])
            let afterFirst = trimmed[trimmed.index(after: firstComma)...]
            let payloadRaw: Substring
            if let secondComma = afterFirst.firstIndex(of: ",") {
                payloadRaw = afterFirst[..<secondComma]
            } else {
                payloadRaw = afterFirst
            }
            let payloadPart = trimWhitespace(payloadRaw)
            return formatNormalizedRuleKey(kind: kindPart, payload: payloadPart)
        }
        return uppercaseFast(trimmed)
    }

    public static func normalizeRuleKey(kind: String, payload: String?) -> String {
        let kindPart = trimWhitespace(kind[...])
        guard !kindPart.isEmpty else { return "" }
        let payloadPart = payload.map { trimWhitespace($0[...]) } ?? ""[...]
        return formatNormalizedRuleKey(kind: kindPart, payload: payloadPart)
    }

    private static func formatNormalizedRuleKey(kind: Substring, payload: Substring) -> String {
        guard !kind.isEmpty else { return "" }
        let upperKind = uppercaseFast(kind)
        if payload.isEmpty {
            return upperKind
        }
        let lowerPayload = lowercaseFast(payload)
        var combined = String()
        combined.reserveCapacity(upperKind.utf8.count + 1 + lowerPayload.utf8.count)
        combined.append(upperKind)
        combined.append(",")
        combined.append(lowerPayload)
        return combined
    }

    private static func trimWhitespace(_ s: Substring) -> Substring {
        var start = s.startIndex
        var end = s.endIndex
        while start < end {
            let c = s[start]
            if c == " " || c == "\t" || c == "\n" || c == "\r" {
                start = s.index(after: start)
            } else if c.isASCII {
                break
            } else {
                return s.trimmingCharacters(in: .whitespacesAndNewlines)[...]
            }
        }
        while end > start {
            let prev = s.index(before: end)
            let c = s[prev]
            if c == " " || c == "\t" || c == "\n" || c == "\r" {
                end = prev
            } else if c.isASCII {
                break
            } else {
                return s[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)[...]
            }
        }
        return s[start..<end]
    }

    private static func uppercaseFast(_ s: Substring) -> String {
        var needsTransform = false
        for byte in s.utf8 {
            if byte >= 0x80 {
                return s.uppercased()
            }
            if byte >= 97 && byte <= 122 {
                needsTransform = true
            }
        }
        if !needsTransform {
            return String(s)
        }
        var bytes = [UInt8]()
        bytes.reserveCapacity(s.utf8.count)
        for byte in s.utf8 {
            bytes.append((byte >= 97 && byte <= 122) ? (byte &- 32) : byte)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func lowercaseFast(_ s: Substring) -> String {
        var needsTransform = false
        for byte in s.utf8 {
            if byte >= 0x80 {
                return s.lowercased()
            }
            if byte >= 65 && byte <= 90 {
                needsTransform = true
            }
        }
        if !needsTransform {
            return String(s)
        }
        var bytes = [UInt8]()
        bytes.reserveCapacity(s.utf8.count)
        for byte in s.utf8 {
            bytes.append((byte >= 65 && byte <= 90) ? (byte &+ 32) : byte)
        }
        return String(decoding: bytes, as: UTF8.self)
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
