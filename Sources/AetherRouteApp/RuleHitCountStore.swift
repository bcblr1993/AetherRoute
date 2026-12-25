import AetherRouteKit
import Combine
import Foundation

/// Isolated observable store for Rule Hit Counts displayed on `RulesPageView`.
///
/// Kept completely separate from `TunnelManager` so telemetry connection updates
/// only re-render views explicitly observing `RuleHitCountStore` while the Rules
/// page is active, protecting main-thread latency and memory budgets.
@MainActor
final class RuleHitCountStore: ObservableObject {
    static let shared = RuleHitCountStore()

    private struct ConnectionIdentityKey: Hashable {
        let transport: NetworkTelemetryTransport
        let destination: String
        let destinationPort: UInt16
        let startedAtUnixMilliseconds: UInt64
    }

    private static let baseMaxTrackedIdentities = 4_096
    private static let closedHistoryBudget = 1_024
    private static let pruneHysteresis = 512

    private(set) var statsByNormalizedRule: [String: RuleHitStat] = [:]
    private(set) var revision: UInt64 = 0

    private var seenIdentityEpoch: [ConnectionIdentityKey: UInt64] = [:]
    private var currentEpoch: UInt64 = 0
    private var isUIObserving = false
    private var uiPublishTask: Task<Void, Never>?

    private init() {}

    var trackedIdentityCount: Int {
        seenIdentityEpoch.count
    }

    /// Controls whether `objectWillChange` broadcasts to SwiftUI subscribers.
    /// Stats continue accumulating accurately while hidden so the Rules page
    /// displays current hit counts immediately upon activation without waking
    /// SwiftUI during ticks on other pages.
    func setUIObserving(_ active: Bool) {
        guard isUIObserving != active else { return }
        isUIObserving = active
        if !active {
            uiPublishTask?.cancel()
            uiPublishTask = nil
        }
    }

    func ingest(connections: [ConnectionTelemetry], at timestamp: Date = .now) {
        guard !connections.isEmpty else { return }

        currentEpoch &+= 1
        let epoch = currentEpoch
        var didChange = false

        for conn in connections {
            let identity = ConnectionIdentityKey(
                transport: conn.transport,
                destination: conn.destination,
                destinationPort: conn.destinationPort,
                startedAtUnixMilliseconds: conn.startedAtUnixMilliseconds
            )
            if seenIdentityEpoch.updateValue(epoch, forKey: identity) != nil {
                continue
            }

            let key = RuleHitCountTracker.normalizeRuleKey(
                kind: conn.rule,
                payload: conn.rulePayload
            )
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

        let targetCap = max(Self.baseMaxTrackedIdentities, connections.count + Self.closedHistoryBudget)
        if seenIdentityEpoch.count > targetCap + Self.pruneHysteresis {
            pruneInactiveIdentities(currentEpoch: epoch, targetCount: targetCap)
        }

        guard didChange else { return }
        revision &+= 1
        scheduleUIPublishIfObserving()
    }

    private func pruneInactiveIdentities(currentEpoch: UInt64, targetCount: Int) {
        let excess = seenIdentityEpoch.count - targetCount
        guard excess > 0 else { return }

        // Evict only closed connections (epoch < currentEpoch), oldest first,
        // so live connections never suffer O(N^2) cascade eviction.
        var closed: [(key: ConnectionIdentityKey, epoch: UInt64)] = []
        closed.reserveCapacity(seenIdentityEpoch.count)
        for (key, epoch) in seenIdentityEpoch where epoch < currentEpoch {
            closed.append((key, epoch))
        }
        guard !closed.isEmpty else { return }
        if closed.count <= excess {
            for entry in closed {
                seenIdentityEpoch.removeValue(forKey: entry.key)
            }
            return
        }
        closed.sort { $0.epoch < $1.epoch }
        for entry in closed.prefix(excess) {
            seenIdentityEpoch.removeValue(forKey: entry.key)
        }
    }

    private func scheduleUIPublishIfObserving() {
        guard isUIObserving, uiPublishTask == nil else { return }
        uiPublishTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, !Task.isCancelled else { return }
            self.uiPublishTask = nil
            guard self.isUIObserving else { return }
            self.objectWillChange.send()
        }
    }

    static func normalizedKey(kind: String, criteria: String?) -> String {
        RuleHitCountTracker.normalizeRuleKey(kind: kind, payload: criteria)
    }

    func stat(forRule rule: String) -> RuleHitStat? {
        statsByNormalizedRule[RuleHitCountTracker.normalizeRuleKey(rule)]
    }

    func stat(normalizedKey: String) -> RuleHitStat? {
        statsByNormalizedRule[normalizedKey]
    }

    func stat(kind: String, criteria: String?) -> RuleHitStat? {
        statsByNormalizedRule[Self.normalizedKey(kind: kind, criteria: criteria)]
    }

    func reset() {
        uiPublishTask?.cancel()
        uiPublishTask = nil
        seenIdentityEpoch.removeAll(keepingCapacity: false)
        currentEpoch = 0
        statsByNormalizedRule.removeAll(keepingCapacity: false)
        revision &+= 1
        if isUIObserving {
            objectWillChange.send()
        }
    }
}
