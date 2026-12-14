import AetherRouteKit
import Foundation

/// Isolated observable store for Rule Hit Counts displayed on `RulesPageView`.
///
/// Kept completely separate from `TunnelManager` so telemetry connection updates
/// only re-render views explicitly observing `RuleHitCountStore`, protecting
/// the main UI performance & memory budget.
@MainActor
final class RuleHitCountStore: ObservableObject {
    static let shared = RuleHitCountStore()

    private struct ConnectionIdentityKey: Hashable {
        let transport: NetworkTelemetryTransport
        let destination: String
        let destinationPort: UInt16
        let startedAtUnixMilliseconds: UInt64
    }

    private struct ConnectionsFingerprint: Equatable {
        let count: Int
        let xorHash: Int
        let sumHash: Int
    }

    private static let maxTrackedIdentities = 2_048

    @Published private(set) var statsByNormalizedRule: [String: RuleHitStat] = [:]
    private var tracker = RuleHitCountTracker(maxTrackedConnectionIDs: RuleHitCountStore.maxTrackedIdentities)
    private var seenIdentityKeys: Set<ConnectionIdentityKey> = []
    private var seenIdentityOrder: [ConnectionIdentityKey] = []
    private var lastIngestedFingerprint: ConnectionsFingerprint?

    private init() {}

    func ingest(connections: [ConnectionTelemetry], at timestamp: Date = .now) {
        guard !connections.isEmpty else { return }

        var xorHash = 0
        var sumHash = 0
        for conn in connections {
            var hasher = Hasher()
            hasher.combine(conn.transport)
            hasher.combine(conn.destination)
            hasher.combine(conn.destinationPort)
            hasher.combine(conn.startedAtUnixMilliseconds)
            let h = hasher.finalize()
            xorHash ^= h
            sumHash &+= h
        }
        let fingerprint = ConnectionsFingerprint(
            count: connections.count,
            xorHash: xorHash,
            sumHash: sumHash
        )
        if lastIngestedFingerprint == fingerprint {
            return
        }
        lastIngestedFingerprint = fingerprint

        var unseenPairs: [(id: String, rule: String)] = []
        for conn in connections {
            let identity = ConnectionIdentityKey(
                transport: conn.transport,
                destination: conn.destination,
                destinationPort: conn.destinationPort,
                startedAtUnixMilliseconds: conn.startedAtUnixMilliseconds
            )
            guard !seenIdentityKeys.contains(identity) else {
                continue
            }
            seenIdentityKeys.insert(identity)
            seenIdentityOrder.append(identity)
            if seenIdentityOrder.count > Self.maxTrackedIdentities {
                let evicted = seenIdentityOrder.removeFirst()
                seenIdentityKeys.remove(evicted)
            }

            let trimmedRule = conn.rule.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedPayload = conn.rulePayload.trimmingCharacters(in: .whitespacesAndNewlines)
            let ruleKey = trimmedPayload.isEmpty ? trimmedRule : "\(trimmedRule),\(trimmedPayload)"
            let connKey = "\(conn.transport.rawValue):\(conn.destination):\(conn.destinationPort):\(conn.startedAtUnixMilliseconds)"
            unseenPairs.append((id: connKey, rule: ruleKey))
        }

        guard !unseenPairs.isEmpty else { return }
        if tracker.record(connections: unseenPairs, at: timestamp) {
            statsByNormalizedRule = tracker.allStats
        }
    }

    func stat(forRule rule: String) -> RuleHitStat? {
        statsByNormalizedRule[RuleHitCountTracker.normalizeRuleKey(rule)]
    }

    func reset() {
        tracker.reset()
        seenIdentityKeys.removeAll(keepingCapacity: false)
        seenIdentityOrder.removeAll(keepingCapacity: false)
        lastIngestedFingerprint = nil
        statsByNormalizedRule = [:]
    }
}
