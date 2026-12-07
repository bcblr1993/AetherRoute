import CryptoKit
import Foundation

/// Supplies a safe first-run selector override without rewriting imported
/// YAML. Some subscription services encode quota, expiry, contact, or website
/// notices as syntactically valid proxy entries. Core parsing therefore cannot
/// distinguish them from routes, but selecting one blackholes the first
/// connection. Persisted, provider-verified choices always win; this policy is
/// used only when a profile has no valid recorded choice.
public enum InitialProxySelectionPolicy {
    public static func selections(
        persisted: [String: String],
        summary: ProfileConfigurationSummary,
        includeGlobal: Bool = false,
        excludingCustomGroups: Set<String> = []
    ) -> [String: String] {
        var result = persisted
        let automaticGroups = Set(
            summary.proxyGroups.filter {
                ProxyConnectionReadinessPolicy.behavior(for: $0) == .automatic
            }.map(\.name)
        )
        for group in summary.proxyGroups where
            group.strategy.caseInsensitiveCompare("select") == .orderedSame
        {
            if let selected = result[group.name],
               group.members.contains(selected) {
                continue
            }
            result.removeValue(forKey: group.name)
            if let candidate = group.members.first(where: {
                automaticGroups.contains($0) && isRouteCandidate($0)
            }) ?? group.members.first(where: isRouteCandidate) {
                result[group.name] = candidate
            }
        }
        let globalName = ProxyConnectionReadinessPolicy.globalGroupName
        let allowedGlobal = Set(globalMembers(summary: summary))
        if let savedGlobal = result[globalName] {
            if !allowedGlobal.contains(savedGlobal) {
                if let fallback = defaultGlobalMember(
                    summary: summary,
                    excludingCustomGroups: excludingCustomGroups
                ) {
                    result[globalName] = fallback
                } else {
                    result.removeValue(forKey: globalName)
                }
            }
        } else if includeGlobal,
                  let fallback = defaultGlobalMember(
                      summary: summary,
                      excludingCustomGroups: excludingCustomGroups
                  ) {
            result[globalName] = fallback
        }
        return result
    }

    /// Selectable targets for the core's synthetic `GLOBAL` selector: strategy
    /// groups first, then real proxy nodes (without subscription notice
    /// entries), followed by `DIRECT` and `REJECT`.
    public static func globalMembers(
        summary: ProfileConfigurationSummary
    ) -> [String] {
        var members: [String] = []
        var seen = Set<String>()
        for group in summary.proxyGroups
        where group.name != ProxyConnectionReadinessPolicy.globalGroupName
            && seen.insert(group.name).inserted {
            members.append(group.name)
        }
        for proxy in summary.proxies
        where !isSubscriptionMetadata(proxy.name)
            && seen.insert(proxy.name).inserted {
            members.append(proxy.name)
        }
        for builtin in ["DIRECT", "REJECT"] where seen.insert(builtin).inserted {
            members.append(builtin)
        }
        return members
    }

    public static func defaultGlobalMember(
        summary: ProfileConfigurationSummary,
        excludingCustomGroups: Set<String> = []
    ) -> String? {
        if let primary = summary.primaryOutboundGroup(excluding: excludingCustomGroups) {
            return primary
        }
        if let proxy = summary.proxies.first(where: { isRouteCandidate($0.name) }) {
            return proxy.name
        }
        return nil
    }

    public static func isSubscriptionMetadata(_ name: String) -> Bool {
        SubscriptionNoticeClassifier.isNotice(name)
    }

    public static func isRouteCandidate(_ name: String) -> Bool {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        guard !["DIRECT", "REJECT", "REJECT-DROP", "PASS"]
            .contains(normalized) else {
            return false
        }
        return !isSubscriptionMetadata(name)
    }
}

/// Decides which bounded selector groups participate in the connection gate
/// and which live member should be retained. The Network Extension supplies
/// the measurements; this value-only policy is deterministic and unit-testable.
public enum ProxyConnectionReadinessPolicy {
    /// The selector group every profile is guaranteed to expose. The provider
    /// restores a selection for it at startup, so it is the one group a
    /// health probe can always name.
    public static let globalGroupName = "GLOBAL"
    public static let maximumVerifiedGroupCount = 4
    public static let maximumMembersPerVerifiedGroup = 64
    public static let maximumProbeCandidateCount = 8
    /// The connection gate must prove access to the product's required
    /// external destination, not merely to a connectivity-check host that may
    /// remain reachable on the unproxied network. Using the same HTTPS target
    /// for selector latency and the host data-plane probe prevents a pinned
    /// DIRECT/unavailable route from being reported as connected.
    public static let requiredExternalProbeURLString =
        "https://www.google.com/generate_204"

    public enum GroupBehavior: Equatable, Sendable {
        case manual
        case automatic
        case unsupported
    }

    public struct RouteIntent: Equatable, Sendable {
        public let behavior: GroupBehavior
        public let automaticGroup: ProxyGroupConfigurationSummary?

        public init(
            behavior: GroupBehavior,
            automaticGroup: ProxyGroupConfigurationSummary? = nil
        ) {
            self.behavior = behavior
            self.automaticGroup = automaticGroup
        }
    }

    public struct ProbeMeasurement: Equatable, Sendable {
        public let member: String
        public let elapsedMilliseconds: UInt64
        public let statusCode: Int?

        public init(
            member: String,
            elapsedMilliseconds: UInt64,
            statusCode: Int?
        ) {
            self.member = member
            self.elapsedMilliseconds = elapsedMilliseconds
            self.statusCode = statusCode
        }
    }

    public static func groupsToVerify(
        summary: ProfileConfigurationSummary
    ) -> [ProxyGroupConfigurationSummary] {
        let selectable = summary.proxyGroups.filter {
            $0.strategy.caseInsensitiveCompare("select") == .orderedSame
                && !$0.members.isEmpty
        }
        guard !selectable.isEmpty else { return [] }

        let byName = Dictionary(
            uniqueKeysWithValues: selectable.map { ($0.name, $0) }
        )
        let ruleSource = summary.allRules.isEmpty ? summary.rules : summary.allRules
        if let catchAll = ruleSource.last(where: {
            $0.kind.caseInsensitiveCompare("MATCH") == .orderedSame
                && byName[$0.target] != nil
        }).flatMap({ byName[$0.target] }) {
            return [catchAll]
        }
        var result: [ProxyGroupConfigurationSummary] = []
        var seen = Set<String>()
        for rule in ruleSource {
            guard let group = byName[rule.target],
                  seen.insert(group.name).inserted else { continue }
            result.append(group)
            if result.count == maximumVerifiedGroupCount { return result }
        }
        if !result.isEmpty { return result }
        return Array(selectable.prefix(maximumVerifiedGroupCount))
    }

    public static func preferredMember(
        snapshot: ProxySelectionState,
        latency: ProxyLatencyState
    ) -> String? {
        let responsive = latency.results.filter {
            $0.delayMilliseconds != nil && snapshot.members.contains($0.member)
        }
        if let selected = snapshot.selectedMember,
           responsive.contains(where: { $0.member == selected }) {
            return selected
        }
        return responsive.min {
            ($0.delayMilliseconds ?? .max) < ($1.delayMilliseconds ?? .max)
        }?.member
    }

    /// Chooses the lowest-latency real proxy from an explicitly automatic
    /// `select` group. Core pseudo-routes and subscription notice entries are
    /// deliberately ineligible: automatic mode must never make an unavailable
    /// proxy appear healthy by silently falling back to DIRECT.
    public static func fastestResponsiveRoute(
        members: [String],
        latency: ProxyLatencyState,
        groupNames: Set<String> = []
    ) -> String? {
        let eligible = Set(
            members.filter {
                InitialProxySelectionPolicy.isRouteCandidate($0)
                    && !groupNames.contains($0)
            }
        )
        return latency.results.filter {
            $0.delayMilliseconds != nil && eligible.contains($0.member)
        }.min {
            ($0.delayMilliseconds ?? .max) < ($1.delayMilliseconds ?? .max)
        }?.member
    }

    /// Maps the profile's explicit group type to user intent. A `select`
    /// group is controlled by the user's current selection. Health-checking
    /// groups choose their own route and must not be rewritten as a manual
    /// selection by the host readiness gate.
    public static func behavior(for group: ProxyGroupConfigurationSummary)
        -> GroupBehavior
    {
        switch group.strategy.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() {
        case "select":
            .manual
        case "url-test", "fallback", "load-balance":
            .automatic
        default:
            .unsupported
        }
    }

    /// Resolves the effective user intent of a rule-target `select` group.
    /// Selecting a leaf is manual and must never fall back. Selecting an
    /// automatic child group delegates failover to that group without changing
    /// the user's durable selector choice.
    public static func routeIntent(
        selectedMember: String?,
        summary: ProfileConfigurationSummary
    ) -> RouteIntent {
        guard let selectedMember,
              let selectedGroup = summary.proxyGroups.first(where: {
                  $0.name == selectedMember
              }) else {
            return RouteIntent(behavior: .manual)
        }
        let selectedBehavior = behavior(for: selectedGroup)
        guard selectedBehavior == .automatic else {
            return RouteIntent(behavior: .manual)
        }
        return RouteIntent(
            behavior: .automatic,
            automaticGroup: selectedGroup
        )
    }

    /// Preserves the user-facing Automatic toggle when a connected selector
    /// snapshot is refreshed. The selected member of an explicitly automatic
    /// `select` group is necessarily a leaf, so deriving intent from that leaf
    /// alone would incorrectly downgrade the route to manual and silently stop
    /// the periodic failover monitor after opening the Proxies page.
    public static func effectiveRouteIntent(
        selectedMember: String?,
        summary: ProfileConfigurationSummary,
        explicitlyAutomatic: Bool
    ) -> RouteIntent {
        guard !explicitlyAutomatic else {
            return RouteIntent(behavior: .automatic)
        }
        return routeIntent(
            selectedMember: selectedMember,
            summary: summary
        )
    }

    /// Produces a bounded, stable candidate list without leaking subscription
    /// notices or core pseudo-routes into live traffic probes. Every provider-
    /// responsive member is ordered by the same latency batch before the cap
    /// is applied, so a fast member late in a large subscription cannot be
    /// excluded by profile order. When no member responds, the current
    /// selection remains first for the caller's manual fail-closed path. Names
    /// are returned for in-memory routing only and must not be logged.
    public static func orderedRouteCandidates(
        selectedMember: String?,
        summaryMembers: [String],
        snapshotMembers: [String],
        latency: ProxyLatencyState,
        groupNames: Set<String> = []
    ) -> [String] {
        let eligible = Set(
            (summaryMembers + snapshotMembers).filter {
                InitialProxySelectionPolicy.isRouteCandidate($0)
                    && !groupNames.contains($0)
            }
        )
        let responsive = latency.results.filter {
            $0.delayMilliseconds != nil && eligible.contains($0.member)
        }
        var ordered = responsive.sorted {
            let left = $0.delayMilliseconds ?? .max
            let right = $1.delayMilliseconds ?? .max
            if left == right {
                return $0.member < $1.member
            }
            return left < right
        }.map(\.member)
        if let selectedMember { ordered.append(selectedMember) }
        ordered.append(contentsOf: summaryMembers)
        ordered.append(contentsOf: snapshotMembers)

        var seen = Set<String>()
        return ordered.filter {
            eligible.contains($0) && seen.insert($0).inserted
        }.prefix(maximumProbeCandidateCount).map { $0 }
    }

    public static func fastestSuccessfulProbe(
        _ measurements: [ProbeMeasurement]
    ) -> ProbeMeasurement? {
        measurements.filter { $0.statusCode == 204 }.min {
            if $0.elapsedMilliseconds == $1.elapsedMilliseconds {
                return false
            }
            return $0.elapsedMilliseconds < $1.elapsedMilliseconds
        }
    }

    public static func acceptsProbeStatus(_ statusCode: Int?) -> Bool {
        statusCode == 204
    }
}

/// Chooses the first bounded recovery action after an automatic route's
/// active leaf stops responding. Automatic child groups must refresh their
/// own member health before the host considers stopping the connection;
/// explicitly automatic `select` groups instead reselect their fastest leaf.
public enum AutomaticRouteHealthRecoveryPolicy {
    public enum Action: Equatable, Sendable {
        case rescanAutomaticChild(String)
        case reselectExplicitGroup
        case none
    }

    public enum ExhaustionAction: Equatable, Sendable {
        case continueMonitoring
        /// Reset the provider's network state without tearing down the tunnel.
        case resetNetwork
        /// Disconnect and reconnect once, as the user would by hand.
        case reconnectProvider
    }

    /// How long after a network change or wake a lost route is blamed on
    /// that change. The provider recovers on its own within seconds; this
    /// window covers its whole recovery run plus two failed health checks.
    public static let networkChangeReconnectWindow: TimeInterval = 180
    /// At most one automatic reconnect in this period. Reconnecting changes
    /// the network path itself, and a node that is simply down must not turn
    /// into a reconnect loop.
    public static let networkChangeReconnectCooldown: TimeInterval = 600

    /// Number of consecutive provider message failures (reply missing or timed out)
    /// required to declare the provider extension's control plane unresponsive.
    public static let providerUnresponsiveThreshold: Int = 3
    /// Minimum interval between automatic reconnects caused by an unresponsive provider.
    public static let providerUnresponsiveCooldown: TimeInterval = 300

    /// Number of consecutive automatic route health failures before issuing a
    /// bounded, non-disconnecting `resetNetwork` recovery attempt.
    public static let persistentExhaustionResetThreshold: Int = 5
    /// Minimum interval between automatic `resetNetwork` attempts triggered by
    /// persistent route exhaustion.
    public static let persistentExhaustionResetCooldown: TimeInterval = 300

    public static func action(
        automaticChildGroup: String?,
        explicitlyAutomatic: Bool,
        recoveryAlreadyAttempted: Bool
    ) -> Action {
        guard !recoveryAlreadyAttempted else { return .none }
        if let automaticChildGroup {
            return .rescanAutomaticChild(automaticChildGroup)
        }
        return explicitlyAutomatic ? .reselectExplicitGroup : .none
    }

    /// Probe exhaustion alone never establishes provider failure, including
    /// when a selected endpoint has been unavailable since startup. Keep the
    /// tunnel available for other rules and for an explicit user disconnect.
    ///
    /// The exception is a route that worked and stopped right after the
    /// network changed under it, or a provider whose control plane is completely
    /// unresponsive (consecutive missing/timeout replies). The provider's own
    /// recovery should have brought it back; when it has not, a reconnect is what
    /// the user would do, and is done for them once. When neither applies and
    /// consecutive route failures persist, issue a bounded `resetNetwork`
    /// fallback without disconnecting the tunnel.
    public static func exhaustionAction(
        connectionWasReady: Bool,
        isInGracePeriod: Bool = false,
        secondsSinceNetworkChange: TimeInterval? = nil,
        secondsSinceLastReconnect: TimeInterval? = nil,
        consecutiveProviderUnresponsiveCount: Int = 0,
        consecutiveFailureCount: Int = 0,
        secondsSinceLastNetworkReset: TimeInterval? = nil
    ) -> ExhaustionAction {
        guard connectionWasReady, !isInGracePeriod else { return .continueMonitoring }

        // 1. Control-plane hang self-healing: provider fails to answer control messages.
        if consecutiveProviderUnresponsiveCount >= providerUnresponsiveThreshold {
            if let sinceReconnect = secondsSinceLastReconnect,
               sinceReconnect < providerUnresponsiveCooldown {
                return .continueMonitoring
            }
            return .reconnectProvider
        }

        // 2. Data-plane / interface switch recovery.
        if let sinceChange = secondsSinceNetworkChange,
           (0...networkChangeReconnectWindow).contains(sinceChange) {
            if let sinceReconnect = secondsSinceLastReconnect,
               sinceReconnect < networkChangeReconnectCooldown {
                return .continueMonitoring
            }
            return .reconnectProvider
        }

        // 3. Persistent route exhaustion: bounded non-disconnecting resetNetwork fallback.
        if consecutiveFailureCount >= persistentExhaustionResetThreshold {
            if let sinceReset = secondsSinceLastNetworkReset,
               sinceReset < persistentExhaustionResetCooldown {
                return .continueMonitoring
            }
            return .resetNetwork
        }

        return .continueMonitoring
    }

    /// Only present route recovery once a group reaches the confirmed consecutive failure threshold.
    public static func shouldPresentRouteRecovery(
        failureCounts: [String: Int],
        threshold: Int = TunnelStartupTimingPolicy.automaticRouteFailureThreshold
    ) -> Bool {
        failureCounts.values.contains { $0 >= threshold }
    }
}

/// Tracks whether the connected data plane is actively forwarding bidirectional
/// traffic so congestion-delayed background health probes do not trigger false
/// recovery or unnecessary node rescans during heavy uploads/downloads.
public struct DataPlaneTrafficHealthTracker: Equatable, Sendable {
    public static let defaultActivityWindow: TimeInterval = 15

    private var lastUploadTotal: UInt64?
    private var lastDownloadTotal: UInt64?
    private var lastBidirectionalProgressAt: Date?

    public init() {}

    public mutating func reset() {
        lastUploadTotal = nil
        lastDownloadTotal = nil
        lastBidirectionalProgressAt = nil
    }

    public mutating func recordSample(
        uploadTotal: UInt64,
        downloadTotal: UInt64,
        activeConnections: Int,
        at now: Date = .now
    ) {
        guard let prevUp = lastUploadTotal, let prevDown = lastDownloadTotal else {
            lastUploadTotal = uploadTotal
            lastDownloadTotal = downloadTotal
            return
        }
        if uploadTotal < prevUp || downloadTotal < prevDown {
            // Extension restarted or counters reset: re-baseline without false positive.
            lastUploadTotal = uploadTotal
            lastDownloadTotal = downloadTotal
            lastBidirectionalProgressAt = nil
            return
        }
        let hasUploadGrowth = uploadTotal > prevUp
        let hasDownloadGrowth = downloadTotal > prevDown
        lastUploadTotal = uploadTotal
        lastDownloadTotal = downloadTotal
        if activeConnections > 0 && hasUploadGrowth && hasDownloadGrowth {
            lastBidirectionalProgressAt = now
        }
    }

    public func isActivelyTransferring(
        at now: Date = .now,
        window: TimeInterval = DataPlaneTrafficHealthTracker.defaultActivityWindow
    ) -> Bool {
        guard let lastBidirectionalProgressAt else { return false }
        let elapsed = now.timeIntervalSince(lastBidirectionalProgressAt)
        return elapsed >= 0 && elapsed <= window
    }
}

/// Validates a connected selector change before the host persists it. A
/// manually pinned leaf must be the route that answered the probe; delegated
/// automatic groups may answer through whichever live leaf they select.
public enum ProxySelectionHotSwitchPolicy {
    public static func accepts(
        requestedMember: String,
        summary: ProfileConfigurationSummary,
        latency: ProxyLatencyState
    ) -> Bool {
        guard latency.results.count == 1,
              let result = latency.results.first,
              result.delayMilliseconds != nil else {
            return false
        }
        let intent = ProxyConnectionReadinessPolicy.routeIntent(
            selectedMember: requestedMember,
            summary: summary
        )
        return intent.behavior == .automatic
            || result.member == requestedMember
    }

    /// Which active connections to close when a group's selected member changes
    /// (manual node switch or switching a group to fastest/failover mode).
    ///
    /// Targeting `previousMember` instead of the whole `group` drops only
    /// connections that still run through the old node/subgroup, without
    /// killing new connections that already opened on `newMember` while the
    /// hot-switch readiness check was running. Built-in pseudo-routes like
    /// `DIRECT` are never closed by member name because unrelated rules share
    /// them; if `previousMember` is nil or not a route candidate, we fall back
    /// to closing by `group`.
    public static func closeRequest(
        group: String,
        previousMember: String?,
        newMember: String,
        closesConnectionsOnSwitch: Bool
    ) -> ConnectionCloseRequest? {
        guard closesConnectionsOnSwitch,
              previousMember != newMember
        else { return nil }
        if let previousMember,
           InitialProxySelectionPolicy.isRouteCandidate(previousMember) {
            return .proxyChainMember(previousMember)
        }
        let trimmedGroup = group.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedGroup.isEmpty else { return nil }
        return .proxyChainMember(trimmedGroup)
    }

    /// Which active connections to close when the session routing mode changes
    /// (`Rule` ↔ `Global` ↔ `Direct`) while connected.
    public static func routingModeCloseRequest(
        previousMode: RoutingMode,
        newMode: RoutingMode,
        closesConnectionsOnSwitch: Bool
    ) -> ConnectionCloseRequest? {
        guard closesConnectionsOnSwitch,
              previousMode != newMode
        else { return nil }
        return .all
    }
}

/// Resolves the adjacent member for keyboard-driven node switching. The
/// selection wraps so repeated shortcuts can traverse the whole group without
/// requiring pointer access to the native table.
public enum ProxySelectionCyclePolicy {
    public enum Direction: Sendable {
        case previous
        case next
    }

    public static func adjacentMember(
        members: [String],
        selectedMember: String?,
        direction: Direction
    ) -> String? {
        guard !members.isEmpty else { return nil }
        guard let selectedMember,
              let selectedIndex = members.firstIndex(of: selectedMember) else {
            return direction == .next ? members.first : members.last
        }

        let offset = direction == .next ? 1 : -1
        let nextIndex = (selectedIndex + offset + members.count) % members.count
        return members[nextIndex]
    }
}

/// Encrypted, profile-bound persistence for selector overrides. A selection is
/// recorded only after a live core snapshot confirms it. Selections for each
/// profile are retained independently so switching profiles cannot erase the
/// pinned node that must be restored when the user switches back.
public struct ProxySelectionStore: Sendable {
    public static let maximumProfileCount = 256
    public static let maximumSelectionCount = 4_096
    public static let maximumEncryptedBytes = 2_097_152

    /// What the store holds. Each kind has its own file and its own
    /// authenticated purpose, so one file can never be read as the other.
    public enum Kind: Sendable {
        /// The node each group uses, restored by the extension at launch.
        case selections
        /// The preferred node of each group in failover mode (1.6.0). Only
        /// the app reads it; the extension's file format is unchanged.
        case preferences

        var fileName: String {
            switch self {
            case .selections: "proxy-selections.v1.json"
            case .preferences: "proxy-preferences.v1.json"
            }
        }

        var purpose: String {
            switch self {
            case .selections: "AetherRoute.ProxySelections"
            case .preferences: "AetherRoute.ProxyPreferences"
            }
        }
    }

    public let directoryURL: URL
    private let keyStore: any ProfileKeyStoring
    public let kind: Kind
    private let codec: ProxySelectionEnvelopeCodec

    private var selectionURL: URL {
        directoryURL.appendingPathComponent(
            kind.fileName,
            isDirectory: false
        )
    }

    public init(
        directoryURL: URL,
        keyStore: any ProfileKeyStoring = DataProtectionProfileKeyStore(),
        kind: Kind = .selections
    ) {
        self.directoryURL = directoryURL
        self.keyStore = keyStore
        self.kind = kind
        codec = ProxySelectionEnvelopeCodec(purpose: kind.purpose)
    }

    public static func applicationGroup(
        kind: Kind = .selections,
        fileManager: FileManager = .default
    ) throws -> Self {
        guard let container = fileManager.containerURL(
            forSecurityApplicationGroupIdentifier: AppConstants.appGroup
        ) else {
            throw ProxySelectionStoreError.appGroupUnavailable
        }
        return Self(
            directoryURL: container.appendingPathComponent(
                "Library/Application Support/AetherRoute",
                isDirectory: true
            ),
            kind: kind
        )
    }

    public func selections(
        forProfileYAML yaml: String,
        fileManager: FileManager = .default
    ) throws -> [String: String] {
        guard let payload = try load(fileManager: fileManager) else {
            return [:]
        }
        let digest = Self.profileDigest(yaml: yaml)
        return payload.profiles[digest] ?? [:]
    }

    /// Persists only a provider-verified selection. The snapshot must contain
    /// the selected member and is validated again at this trust boundary.
    public func recordVerified(
        snapshot: ProxySelectionState,
        group: String,
        profileYAML: String,
        fileManager: FileManager = .default
    ) throws {
        guard let selected = snapshot.selectedMember,
              snapshot.members.contains(selected) else {
            throw ProxySelectionStoreError.unverifiedSelection
        }
        try recordSelection(
            group: group,
            member: selected,
            profileYAML: profileYAML,
            fileManager: fileManager
        )
    }

    /// Persists an explicit user choice made while the provider is stopped.
    /// The caller supplies the members from the already validated active
    /// profile, so an arbitrary or stale name cannot be injected into the next
    /// provider launch snapshot.
    public func recordUserSelection(
        group: String,
        member: String,
        allowedMembers: [String],
        profileYAML: String,
        fileManager: FileManager = .default
    ) throws {
        guard allowedMembers.contains(member) else {
            throw ProxySelectionStoreError.unverifiedSelection
        }
        try recordSelection(
            group: group,
            member: member,
            profileYAML: profileYAML,
            fileManager: fileManager
        )
    }

    /// Adds several choices for one profile in a single write, keeping any
    /// choice the profile already has. Used to carry choices over when a
    /// subscription update changes the profile's text (1.7.0); the caller
    /// has already checked each pair against the new profile.
    public func mergeSelections(
        _ selections: [String: String],
        profileYAML: String,
        fileManager: FileManager = .default
    ) throws {
        guard !selections.isEmpty else { return }
        for (group, member) in selections {
            try Self.validateName(group)
            try Self.validateName(member)
        }
        let digest = Self.profileDigest(yaml: profileYAML)
        let existing = try load(fileManager: fileManager)
        var profiles = existing?.profiles ?? [:]
        var profileOrder = existing?.profileOrder ?? []
        if profiles[digest] == nil,
           profiles.count >= Self.maximumProfileCount,
           let oldestDigest = profileOrder.first {
            profiles.removeValue(forKey: oldestDigest)
            profileOrder.removeFirst()
        }
        let current = profiles[digest] ?? [:]
        let merged = current.merging(selections) { kept, _ in kept }
        guard merged != current else { return }
        profiles[digest] = merged
        profileOrder.removeAll { $0 == digest }
        profileOrder.append(digest)
        try save(
            ProxySelectionPayload(
                profiles: profiles,
                profileOrder: profileOrder
            ),
            fileManager: fileManager
        )
    }

    public func loadAllSelections(
        fileManager: FileManager = .default
    ) -> [String: [String: String]] {
        (try? load(fileManager: fileManager))?.profiles ?? [:]
    }

    public func replaceSelections(
        _ selections: [String: String],
        forProfileDigest digest: String,
        fileManager: FileManager = .default
    ) throws {
        guard !digest.isEmpty else { throw ProxySelectionStoreError.invalidProfileDigest }
        for (group, member) in selections {
            try Self.validateName(group)
            try Self.validateName(member)
        }
        let existing = try load(fileManager: fileManager)
        var profiles = existing?.profiles ?? [:]
        var profileOrder = existing?.profileOrder ?? []
        if profiles[digest] == nil,
           profiles.count >= Self.maximumProfileCount,
           let oldestDigest = profileOrder.first {
            profiles.removeValue(forKey: oldestDigest)
            profileOrder.removeFirst()
        }
        guard profiles[digest] != selections else { return }
        profiles[digest] = selections
        profileOrder.removeAll { $0 == digest }
        profileOrder.append(digest)
        try save(
            ProxySelectionPayload(
                profiles: profiles,
                profileOrder: profileOrder
            ),
            fileManager: fileManager
        )
    }

    public func removeSelections(
        forProfileYAML yaml: String,
        fileManager: FileManager = .default
    ) throws {
        let digest = Self.profileDigest(yaml: yaml)
        guard let existing = try load(fileManager: fileManager),
              existing.profiles[digest] != nil else {
            return
        }
        var profiles = existing.profiles
        var profileOrder = existing.profileOrder
        profiles.removeValue(forKey: digest)
        profileOrder.removeAll { $0 == digest }
        try save(
            ProxySelectionPayload(
                profiles: profiles,
                profileOrder: profileOrder
            ),
            fileManager: fileManager
        )
    }

    private func recordSelection(
        group: String,
        member: String,
        profileYAML: String,
        fileManager: FileManager
    ) throws {
        try Self.validateName(group)
        try Self.validateName(member)

        let digest = Self.profileDigest(yaml: profileYAML)
        let existing = try load(fileManager: fileManager)
        var profiles = existing?.profiles ?? [:]
        var profileOrder = existing?.profileOrder ?? []
        if profiles[digest] == nil,
           profiles.count >= Self.maximumProfileCount,
           let oldestDigest = profileOrder.first {
            profiles.removeValue(forKey: oldestDigest)
            profileOrder.removeFirst()
        }
        var selections = profiles[digest] ?? [:]
        selections[group] = member
        profiles[digest] = selections
        profileOrder.removeAll { $0 == digest }
        profileOrder.append(digest)
        try save(
            ProxySelectionPayload(
                profiles: profiles,
                profileOrder: profileOrder
            ),
            fileManager: fileManager
        )
    }

    public static func profileDigest(yaml: String) -> String {
        SHA256.hash(data: Data(yaml.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    private func load(
        fileManager: FileManager
    ) throws -> ProxySelectionPayload? {
        let data: Data
        do {
            data = try Data(contentsOf: selectionURL, options: [.mappedIfSafe])
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
        guard data.count <= Self.maximumEncryptedBytes else {
            throw ProxySelectionStoreError.encryptedFileTooLarge(data.count)
        }
        let metadata = try codec.decodeEnvelope(data)
        let key = try keyStore.loadKey(keyID: metadata.keyID)
        let payload = try codec.open(data, keyData: key)
        try Self.validate(payload)
        return payload
    }

    private func save(
        _ payload: ProxySelectionPayload,
        fileManager: FileManager
    ) throws {
        try Self.validate(payload)
        let key: Data
        if fileManager.fileExists(atPath: selectionURL.path) {
            let current = try Data(
                contentsOf: selectionURL,
                options: [.mappedIfSafe]
            )
            guard current.count <= Self.maximumEncryptedBytes else {
                throw ProxySelectionStoreError.encryptedFileTooLarge(
                    current.count
                )
            }
            let metadata = try codec.decodeEnvelope(current)
            key = try keyStore.loadKey(keyID: metadata.keyID)
        } else {
            key = try keyStore.loadOrCreateKey(keyID: codec.keyID)
        }

        let encrypted = try codec.seal(payload, keyData: key)
        guard encrypted.count <= Self.maximumEncryptedBytes else {
            throw ProxySelectionStoreError.encryptedFileTooLarge(
                encrypted.count
            )
        }
        try writeAtomically(encrypted, fileManager: fileManager)
    }

    private static func validate(_ payload: ProxySelectionPayload) throws {
        guard payload.profiles.count <= maximumProfileCount,
              payload.profileOrder.count == payload.profiles.count,
              Set(payload.profileOrder).count == payload.profileOrder.count,
              Set(payload.profileOrder) == Set(payload.profiles.keys) else {
            throw ProxySelectionStoreError.tooManyProfiles(
                payload.profiles.count
            )
        }
        let selectionCount = payload.profiles.values.reduce(0) {
            $0 + $1.count
        }
        guard selectionCount <= maximumSelectionCount else {
            throw ProxySelectionStoreError.tooManySelections(selectionCount)
        }
        for (profileDigest, selections) in payload.profiles {
            guard profileDigest.count == 64,
                  profileDigest.unicodeScalars.allSatisfy({
                      ("0"..."9").contains(Character($0))
                          || ("a"..."f").contains(Character($0))
                  }) else {
                throw ProxySelectionStoreError.invalidProfileDigest
            }
            for (group, member) in selections {
                try validateName(group)
                try validateName(member)
            }
        }
    }

    private static func validateName(_ value: String) throws {
        guard let data = value.data(using: .utf8),
              (1...ProxySelectionProviderMessageCodec.maximumNameBytes)
                .contains(data.count),
              !data.contains(0) else {
            throw ProxySelectionStoreError.invalidName
        }
    }

    private func writeAtomically(
        _ data: Data,
        fileManager: FileManager
    ) throws {
        let directoryAttributes: [FileAttributeKey: Any] = [
            .posixPermissions: 0o700,
            .protectionKey:
                FileProtectionType.completeUntilFirstUserAuthentication,
        ]
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: directoryAttributes
        )
        try fileManager.setAttributes(
            directoryAttributes,
            ofItemAtPath: directoryURL.path
        )
        try excludeFromBackup(directoryURL)

        try data.write(to: selectionURL, options: [.atomic])
        try fileManager.setAttributes(
            [
                .posixPermissions: 0o600,
                .protectionKey:
                    FileProtectionType.completeUntilFirstUserAuthentication,
            ],
            ofItemAtPath: selectionURL.path
        )
        try excludeFromBackup(selectionURL)
    }

    private func excludeFromBackup(_ url: URL) throws {
        var resourceURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try resourceURL.setResourceValues(values)
    }
}

private struct ProxySelectionPayload: Codable, Equatable, Sendable {
    static let currentFormatVersion = 2

    let formatVersion: Int
    let profiles: [String: [String: String]]
    let profileOrder: [String]

    init(
        profiles: [String: [String: String]],
        profileOrder: [String]
    ) {
        self.formatVersion = Self.currentFormatVersion
        self.profiles = profiles
        self.profileOrder = profileOrder
    }

    private enum CodingKeys: String, CodingKey {
        case formatVersion
        case profileDigest
        case selections
        case profiles
        case profileOrder
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let formatVersion = try container.decode(
            Int.self,
            forKey: .formatVersion
        )
        switch formatVersion {
        case 1:
            let digest = try container.decode(
                String.self,
                forKey: .profileDigest
            )
            let selections = try container.decode(
                [String: String].self,
                forKey: .selections
            )
            self.init(
                profiles: [digest: selections],
                profileOrder: [digest]
            )
        case Self.currentFormatVersion:
            self.init(
                profiles: try container.decode(
                    [String: [String: String]].self,
                    forKey: .profiles
                ),
                profileOrder: try container.decode(
                    [String].self,
                    forKey: .profileOrder
                )
            )
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .formatVersion,
                in: container,
                debugDescription: "Unsupported proxy selection payload format"
            )
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.currentFormatVersion, forKey: .formatVersion)
        try container.encode(profiles, forKey: .profiles)
        try container.encode(profileOrder, forKey: .profileOrder)
    }
}

private struct ProxySelectionEnvelope: Codable, Sendable {
    let formatVersion: Int
    let algorithm: String
    let keyID: String
    var sealedBox: Data
}

private struct ProxySelectionEnvelopeCodec: Sendable {
    static let currentFormatVersion = 1
    static let algorithm = "AES-256-GCM"

    let purpose: String
    let keyID = EncryptedProfileCodec.defaultKeyID

    func seal(
        _ payload: ProxySelectionPayload,
        keyData: Data
    ) throws -> Data {
        let key = try symmetricKey(from: keyData)
        let plaintext: Data
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            plaintext = try encoder.encode(payload)
        } catch {
            throw ProxySelectionStoreError.encodingFailed
        }

        let box: AES.GCM.SealedBox
        do {
            box = try AES.GCM.seal(
                plaintext,
                using: key,
                authenticating: authenticatedData(keyID: keyID)
            )
        } catch {
            throw ProxySelectionStoreError.encryptionFailed
        }
        guard let combined = box.combined else {
            throw ProxySelectionStoreError.encryptionFailed
        }
        let envelope = ProxySelectionEnvelope(
            formatVersion: Self.currentFormatVersion,
            algorithm: Self.algorithm,
            keyID: keyID,
            sealedBox: combined
        )
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return try encoder.encode(envelope)
        } catch {
            throw ProxySelectionStoreError.encodingFailed
        }
    }

    func open(
        _ data: Data,
        keyData: Data
    ) throws -> ProxySelectionPayload {
        let envelope = try decodeEnvelope(data)
        let key = try symmetricKey(from: keyData)
        let box: AES.GCM.SealedBox
        do {
            box = try AES.GCM.SealedBox(combined: envelope.sealedBox)
        } catch {
            throw ProxySelectionStoreError.authenticationFailed
        }
        let plaintext: Data
        do {
            plaintext = try AES.GCM.open(
                box,
                using: key,
                authenticating: authenticatedData(keyID: envelope.keyID)
            )
        } catch {
            throw ProxySelectionStoreError.authenticationFailed
        }
        do {
            return try JSONDecoder().decode(
                ProxySelectionPayload.self,
                from: plaintext
            )
        } catch {
            throw ProxySelectionStoreError.decodingFailed
        }
    }

    func decodeEnvelope(_ data: Data) throws -> ProxySelectionEnvelope {
        let envelope: ProxySelectionEnvelope
        do {
            envelope = try JSONDecoder().decode(
                ProxySelectionEnvelope.self,
                from: data
            )
        } catch {
            throw ProxySelectionStoreError.malformedEnvelope
        }
        guard envelope.formatVersion == Self.currentFormatVersion else {
            throw ProxySelectionStoreError.unsupportedFormat(
                envelope.formatVersion
            )
        }
        guard envelope.algorithm == Self.algorithm else {
            throw ProxySelectionStoreError.unsupportedAlgorithm
        }
        guard envelope.keyID == keyID else {
            throw ProxySelectionStoreError.unsupportedKeyID
        }
        return envelope
    }

    private func symmetricKey(from data: Data) throws -> SymmetricKey {
        guard data.count == DataProtectionProfileKeyStore.keySizeBytes else {
            throw ProxySelectionStoreError.invalidKeyLength(data.count)
        }
        return SymmetricKey(data: data)
    }

    private func authenticatedData(keyID: String) -> Data {
        Data(
            "\(purpose)|\(Self.currentFormatVersion)|\(keyID)".utf8
        )
    }
}

public enum ProxySelectionStoreError: LocalizedError, Equatable, Sendable {
    case appGroupUnavailable
    case authenticationFailed
    case decodingFailed
    case encodingFailed
    case encryptedFileTooLarge(Int)
    case encryptionFailed
    case invalidKeyLength(Int)
    case invalidName
    case invalidProfileDigest
    case malformedEnvelope
    case tooManyProfiles(Int)
    case tooManySelections(Int)
    case unverifiedSelection
    case unsupportedAlgorithm
    case unsupportedFormat(Int)
    case unsupportedKeyID

    public var errorDescription: String? {
        switch self {
        case .appGroupUnavailable:
            "The shared App Group container is unavailable."
        case .authenticationFailed:
            "The saved proxy selections could not be authenticated."
        case .decodingFailed, .malformedEnvelope:
            "The saved proxy selections are malformed."
        case .encodingFailed, .encryptionFailed:
            "The proxy selection could not be saved securely."
        case let .encryptedFileTooLarge(size):
            "The encrypted proxy selection file is too large (\(size) bytes)."
        case let .invalidKeyLength(length):
            "The proxy selection key has an invalid length (\(length) bytes)."
        case .invalidName:
            "The proxy group or member name is invalid."
        case .invalidProfileDigest:
            "The proxy selection profile binding is invalid."
        case let .tooManyProfiles(count):
            "Too many proxy selection profiles were saved (\(count))."
        case let .tooManySelections(count):
            "Too many proxy selections were saved (\(count))."
        case .unverifiedSelection:
            "Only a proxy selection verified by the running core can be saved."
        case .unsupportedAlgorithm:
            "The proxy selection encryption algorithm is not supported."
        case let .unsupportedFormat(version):
            "The proxy selection format version \(version) is not supported."
        case .unsupportedKeyID:
            "The proxy selection key identifier is not supported."
        }
    }
}
