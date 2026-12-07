import Darwin
import Foundation

public enum GlobalShortcutAction: String, CaseIterable, Codable, Sendable {
    case toggleConnection
    case routingRule
    case routingGlobal
    case routingDirect
}

public enum GlobalShortcutKey: String, CaseIterable, Codable, Sendable {
    case controlOptionC
    case controlOptionP
    case controlOptionSpace
    case controlOptionR
    case controlOptionG
    case controlOptionD
    case controlOption1
    case controlOption2
    case controlOption3
    case controlShiftC
    case controlShiftP
    case controlShiftSpace

    public var displayTitle: String {
        switch self {
        case .controlOptionC: "⌃⌥C"
        case .controlOptionP: "⌃⌥P"
        case .controlOptionSpace: "⌃⌥Space"
        case .controlOptionR: "⌃⌥R"
        case .controlOptionG: "⌃⌥G"
        case .controlOptionD: "⌃⌥D"
        case .controlOption1: "⌃⌥1"
        case .controlOption2: "⌃⌥2"
        case .controlOption3: "⌃⌥3"
        case .controlShiftC: "⌃⇧C"
        case .controlShiftP: "⌃⇧P"
        case .controlShiftSpace: "⌃⇧Space"
        }
    }
}

public struct GlobalShortcutCustomBinding: Codable, Equatable, Hashable, Sendable {
    public let keyCode: UInt32
    public let carbonModifiers: UInt32
    public let displayTitle: String

    public init(keyCode: UInt32, carbonModifiers: UInt32, displayTitle: String) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
        self.displayTitle = displayTitle
    }
}

public struct GlobalShortcutPreferences: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var isEnabled: Bool
    public var toggleConnection: GlobalShortcutKey
    public var routingRule: GlobalShortcutKey
    public var routingGlobal: GlobalShortcutKey
    public var routingDirect: GlobalShortcutKey
    public var customBindings: [GlobalShortcutAction: GlobalShortcutCustomBinding]

    enum CodingKeys: String, CodingKey {
        case version
        case isEnabled
        case toggleConnection
        case routingRule
        case routingGlobal
        case routingDirect
        case customBindings
    }

    public init(
        version: Int = Self.currentVersion,
        isEnabled: Bool = false,
        toggleConnection: GlobalShortcutKey = .controlOptionC,
        routingRule: GlobalShortcutKey = .controlOption1,
        routingGlobal: GlobalShortcutKey = .controlOption2,
        routingDirect: GlobalShortcutKey = .controlOption3,
        customBindings: [GlobalShortcutAction: GlobalShortcutCustomBinding] = [:]
    ) {
        self.version = version
        self.isEnabled = isEnabled
        self.toggleConnection = toggleConnection
        self.routingRule = routingRule
        self.routingGlobal = routingGlobal
        self.routingDirect = routingDirect
        self.customBindings = customBindings
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        toggleConnection = try container.decode(GlobalShortcutKey.self, forKey: .toggleConnection)
        routingRule = try container.decode(GlobalShortcutKey.self, forKey: .routingRule)
        routingGlobal = try container.decode(GlobalShortcutKey.self, forKey: .routingGlobal)
        routingDirect = try container.decode(GlobalShortcutKey.self, forKey: .routingDirect)
        let rawMap = try container.decodeIfPresent([String: GlobalShortcutCustomBinding].self, forKey: .customBindings) ?? [:]
        var decodedBindings: [GlobalShortcutAction: GlobalShortcutCustomBinding] = [:]
        for (rawKey, binding) in rawMap {
            if let action = GlobalShortcutAction(rawValue: rawKey) {
                decodedBindings[action] = binding
            }
        }
        customBindings = decodedBindings
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(toggleConnection, forKey: .toggleConnection)
        try container.encode(routingRule, forKey: .routingRule)
        try container.encode(routingGlobal, forKey: .routingGlobal)
        try container.encode(routingDirect, forKey: .routingDirect)
        let encodedMap = Dictionary(
            uniqueKeysWithValues: customBindings.map { ($0.key.rawValue, $0.value) }
        )
        try container.encode(encodedMap, forKey: .customBindings)
    }

    public subscript(action: GlobalShortcutAction) -> GlobalShortcutKey {
        get {
            switch action {
            case .toggleConnection: toggleConnection
            case .routingRule: routingRule
            case .routingGlobal: routingGlobal
            case .routingDirect: routingDirect
            }
        }
        set {
            switch action {
            case .toggleConnection: toggleConnection = newValue
            case .routingRule: routingRule = newValue
            case .routingGlobal: routingGlobal = newValue
            case .routingDirect: routingDirect = newValue
            }
        }
    }

    public func effectiveDisplayTitle(for action: GlobalShortcutAction) -> String {
        customBindings[action]?.displayTitle ?? self[action].displayTitle
    }

    public mutating func setCustomBinding(
        _ binding: GlobalShortcutCustomBinding,
        for action: GlobalShortcutAction
    ) {
        // Clear same custom combo from any other action to avoid internal collision.
        for other in GlobalShortcutAction.allCases where other != action {
            if let existing = customBindings[other],
               existing.keyCode == binding.keyCode,
               existing.carbonModifiers == binding.carbonModifiers {
                customBindings.removeValue(forKey: other)
            }
        }
        customBindings[action] = binding
    }

    public mutating func clearCustomBinding(for action: GlobalShortcutAction) {
        customBindings.removeValue(forKey: action)
    }

    public var hasUniqueAssignments: Bool {
        Set(GlobalShortcutAction.allCases.map { self[$0] }).count
            == GlobalShortcutAction.allCases.count
    }

    /// Assigns a key without ever leaving two global actions in conflict.
    /// If the key is already in use, the two assignments are swapped.
    public mutating func assign(
        _ key: GlobalShortcutKey,
        to action: GlobalShortcutAction
    ) {
        customBindings.removeValue(forKey: action)
        let previous = self[action]
        guard previous != key else { return }
        if let conflictingAction = GlobalShortcutAction.allCases.first(
            where: { $0 != action && self[$0] == key }
        ) {
            self[conflictingAction] = previous
        }
        self[action] = key
    }

    public func validated() throws -> Self {
        guard version == Self.currentVersion else {
            throw AppAutomationPreferencesError.unsupportedVersion
        }
        guard hasUniqueAssignments else {
            throw AppAutomationPreferencesError.duplicateShortcut
        }
        return self
    }
}

public enum AppAutomationPreferencesError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedVersion
    case duplicateShortcut
    case invalidNetworkRule
    case tooManyNetworkRules

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion:
            "This automation preferences version is not supported."
        case .duplicateShortcut:
            "Each global shortcut must use a unique key combination."
        case .invalidNetworkRule:
            "The network automation rule is invalid."
        case .tooManyNetworkRules:
            "Too many network automation rules are configured."
        }
    }
}

public enum NetworkTriggerKind: String, CaseIterable, Codable, Equatable, Sendable {
    case wifiSSID
    case gatewayAddress
    case gatewaySubnetCIDR
    case ethernet
}

public enum NetworkRuleMoveDirection: Sendable {
    case up
    case down
}

public enum NetworkEngineMode: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case transparent
    case tun

    public var id: Self { self }

    public static func decodeLegacyCompatible(_ rawValue: String) -> NetworkEngineMode? {
        let normalized = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = NetworkEngineMode(rawValue: normalized) {
            return exact
        }
        switch normalized.lowercased() {
        case "transparent", "transparent-proxy", "transparent_proxy":
            return .transparent
        case "tun", "packet-tunnel", "packet_tunnel":
            return .tun
        case "systemproxy", "system-proxy", "system_proxy":
            return .transparent
        default:
            return nil
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let decoded = Self.decodeLegacyCompatible(raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported NetworkEngineMode '\(raw)'"
            )
        }
        self = decoded
    }
}

public enum NetworkAutomationAction: Codable, Equatable, Hashable, Sendable {
    case setRoutingMode(RoutingMode)
    case connect
    case disconnect
    case switchProfile(UUID)
    case setEngineMode(NetworkEngineMode)
}

public struct NetworkAutomationRule: Codable, Equatable, Sendable, Identifiable {
    public static let maximumValueLength = 128

    public var id: UUID
    public var isEnabled: Bool
    public var triggerKind: NetworkTriggerKind
    public var matchValue: String
    public var action: NetworkAutomationAction

    public init(
        id: UUID = UUID(),
        isEnabled: Bool = true,
        triggerKind: NetworkTriggerKind,
        matchValue: String = "",
        action: NetworkAutomationAction
    ) {
        self.id = id
        self.isEnabled = isEnabled
        self.triggerKind = triggerKind
        self.matchValue = matchValue
        self.action = action
    }

    public func validated() throws -> NetworkAutomationRule {
        var copy = self
        let trimmed = matchValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= Self.maximumValueLength,
              !trimmed.unicodeScalars.contains(where: { $0.properties.generalCategory == .control })
        else {
            throw AppAutomationPreferencesError.invalidNetworkRule
        }
        switch triggerKind {
        case .wifiSSID:
            guard !trimmed.isEmpty else {
                throw AppAutomationPreferencesError.invalidNetworkRule
            }
            copy.matchValue = trimmed
        case .gatewayAddress:
            guard Self.isValidIPAddress(trimmed) else {
                throw AppAutomationPreferencesError.invalidNetworkRule
            }
            copy.matchValue = trimmed
        case .gatewaySubnetCIDR:
            guard Self.isValidCIDR(trimmed) else {
                throw AppAutomationPreferencesError.invalidNetworkRule
            }
            copy.matchValue = trimmed
        case .ethernet:
            copy.matchValue = ""
        }
        return copy
    }

    public func matches(_ environment: NetworkEnvironmentSnapshot) -> Bool {
        guard isEnabled else { return false }
        switch triggerKind {
        case .wifiSSID:
            guard let ssid = environment.wifiSSID?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !ssid.isEmpty else { return false }
            return ssid.caseInsensitiveCompare(matchValue.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
        case .gatewayAddress:
            guard let gw = environment.gatewayAddress?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !gw.isEmpty else { return false }
            return gw.caseInsensitiveCompare(matchValue.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
        case .gatewaySubnetCIDR:
            let cidr = matchValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let gw = environment.gatewayAddress?.trimmingCharacters(in: .whitespacesAndNewlines),
               !gw.isEmpty,
               Self.matchesCIDR(ip: gw, cidr: cidr) {
                return true
            }
            return environment.interfaceAddresses.contains { address in
                Self.matchesCIDR(ip: address, cidr: cidr)
            }
        case .ethernet:
            return environment.isEthernet
        }
    }

    private struct ParsedCIDR {
        let family: Int32
        let bytes: [UInt8]
        let prefixLength: Int
    }

    public static func isValidCIDR(_ value: String) -> Bool {
        parsedCIDR(value) != nil
    }

    public static func matchesCIDR(ip: String, cidr: String) -> Bool {
        guard let parsed = parsedCIDR(cidr) else { return false }
        let trimmedIP = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let ipBytes = parseIPBytes(trimmedIP, family: parsed.family) else {
            return false
        }
        return bytesMatch(ipBytes, parsed.bytes, prefixLength: parsed.prefixLength)
    }

    private static func parsedCIDR(_ value: String) -> ParsedCIDR? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maximumValueLength else { return nil }
        let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        let addressPart = String(parts[0])
        let prefixPart = String(parts[1])
        guard !addressPart.isEmpty,
              !addressPart.contains("%"),
              !prefixPart.isEmpty,
              prefixPart.allSatisfy({ $0 >= "0" && $0 <= "9" }),
              let prefixLength = Int(prefixPart) else {
            return nil
        }

        if let ipv4Bytes = parseIPBytes(addressPart, family: AF_INET) {
            guard (0...32).contains(prefixLength) else { return nil }
            return ParsedCIDR(family: AF_INET, bytes: ipv4Bytes, prefixLength: prefixLength)
        }
        if let ipv6Bytes = parseIPBytes(addressPart, family: AF_INET6) {
            guard (0...128).contains(prefixLength) else { return nil }
            return ParsedCIDR(family: AF_INET6, bytes: ipv6Bytes, prefixLength: prefixLength)
        }
        return nil
    }

    private static func parseIPBytes(_ value: String, family: Int32) -> [UInt8]? {
        guard !value.isEmpty else { return nil }
        switch family {
        case AF_INET:
            var addr = in_addr()
            guard value.withCString({ inet_pton(AF_INET, $0, &addr) }) == 1 else {
                return nil
            }
            return withUnsafeBytes(of: &addr) { Array($0) }
        case AF_INET6:
            var addr = in6_addr()
            guard value.withCString({ inet_pton(AF_INET6, $0, &addr) }) == 1 else {
                return nil
            }
            return withUnsafeBytes(of: &addr) { Array($0) }
        default:
            return nil
        }
    }

    private static func bytesMatch(_ lhs: [UInt8], _ rhs: [UInt8], prefixLength: Int) -> Bool {
        guard lhs.count == rhs.count, prefixLength >= 0, prefixLength <= lhs.count * 8 else {
            return false
        }
        let fullBytes = prefixLength / 8
        for index in 0..<fullBytes where lhs[index] != rhs[index] {
            return false
        }
        let remainingBits = prefixLength % 8
        if remainingBits > 0 {
            let mask = UInt8(0xFF) &<< (8 - remainingBits)
            if (lhs[fullBytes] & mask) != (rhs[fullBytes] & mask) {
                return false
            }
        }
        return true
    }

    static func isValidIPAddress(_ value: String) -> Bool {
        parseIPBytes(value, family: AF_INET) != nil
            || parseIPBytes(value, family: AF_INET6) != nil
    }
}

public struct NetworkAutomationPreferences: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public static let maximumRuleCount = 32

    public var version: Int
    public var isEnabled: Bool
    public var rules: [NetworkAutomationRule]

    public init(
        version: Int = Self.currentVersion,
        isEnabled: Bool = false,
        rules: [NetworkAutomationRule] = []
    ) {
        self.version = version
        self.isEnabled = isEnabled
        self.rules = rules
    }

    public func validated() throws -> NetworkAutomationPreferences {
        guard version == Self.currentVersion else {
            throw AppAutomationPreferencesError.unsupportedVersion
        }
        guard rules.count <= Self.maximumRuleCount else {
            throw AppAutomationPreferencesError.tooManyNetworkRules
        }
        var copy = self
        copy.rules = try rules.map { try $0.validated() }
        return copy
    }

    public func matchedAction(for environment: NetworkEnvironmentSnapshot) -> NetworkAutomationAction? {
        guard isEnabled else { return nil }
        return rules.first(where: { $0.matches(environment) })?.action
    }

    public mutating func moveRule(from sourceIndex: Int, to destinationIndex: Int) {
        guard rules.indices.contains(sourceIndex),
              rules.indices.contains(destinationIndex),
              sourceIndex != destinationIndex else {
            return
        }
        let rule = rules.remove(at: sourceIndex)
        rules.insert(rule, at: destinationIndex)
    }

    public mutating func moveRule(id: UUID, direction: NetworkRuleMoveDirection) {
        let offset = switch direction {
        case .up: -1
        case .down: 1
        }
        moveRule(id: id, offset: offset)
    }

    public mutating func moveRule(id: UUID, offset: Int) {
        guard offset != 0,
              let sourceIndex = rules.firstIndex(where: { $0.id == id }) else {
            return
        }
        let destinationIndex = min(max(sourceIndex + offset, 0), rules.count - 1)
        moveRule(from: sourceIndex, to: destinationIndex)
    }

    public mutating func moveRules(fromOffsets source: IndexSet, toOffset destination: Int) {
        let validOffsets = source.filter { rules.indices.contains($0) }.sorted()
        guard !validOffsets.isEmpty else { return }
        let clampedDestination = min(max(destination, 0), rules.count)
        let movedItems = validOffsets.map { rules[$0] }
        let removedBeforeDestination = validOffsets.filter { $0 < clampedDestination }.count
        for index in validOffsets.reversed() {
            rules.remove(at: index)
        }
        let insertIndex = clampedDestination - removedBeforeDestination
        rules.insert(contentsOf: movedItems, at: insertIndex)
    }
}

public struct NetworkAutomationPreferenceStore {
    public static let storageKey = "AetherRoute.NetworkAutomationPreferences"

    private let defaults: UserDefaults
    private let key: String

    public init(
        defaults: UserDefaults = .standard,
        key: String = Self.storageKey
    ) {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> NetworkAutomationPreferences {
        guard let data = defaults.data(forKey: key),
              let decoded = try? PropertyListDecoder().decode(
                  NetworkAutomationPreferences.self,
                  from: data
              ),
              let validated = try? decoded.validated() else {
            return NetworkAutomationPreferences()
        }
        return validated
    }

    public func save(_ preferences: NetworkAutomationPreferences) throws {
        let preferences = try preferences.validated()
        defaults.set(
            try PropertyListEncoder().encode(preferences),
            forKey: key
        )
    }
}

public struct AppAutomationPreferenceStore {
    public static let storageKey = "AetherRoute.GlobalShortcutPreferences"

    private let defaults: UserDefaults
    private let key: String

    public init(
        defaults: UserDefaults = .standard,
        key: String = Self.storageKey
    ) {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> GlobalShortcutPreferences {
        guard let data = defaults.data(forKey: key),
              let decoded = try? PropertyListDecoder().decode(
                  GlobalShortcutPreferences.self,
                  from: data
              ),
              let validated = try? decoded.validated() else {
            return GlobalShortcutPreferences()
        }
        return validated
    }

    public func save(_ preferences: GlobalShortcutPreferences) throws {
        let preferences = try preferences.validated()
        defaults.set(
            try PropertyListEncoder().encode(preferences),
            forKey: key
        )
    }
}
