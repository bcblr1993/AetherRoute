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

    @Published private(set) var statsByNormalizedRule: [String: RuleHitStat] = [:]
    private var tracker = RuleHitCountTracker(maxTrackedConnectionIDs: 2_048)
    private var lastIngestedFingerprint: (count: Int, firstStart: UInt64, lastStart: UInt64)?

    private init() {}

    func ingest(connections: [ConnectionTelemetry], at timestamp: Date = .now) {
        guard !connections.isEmpty else { return }
        let fingerprint = (
            count: connections.count,
            firstStart: connections.first?.startedAtUnixMilliseconds ?? 0,
            lastStart: connections.last?.startedAtUnixMilliseconds ?? 0
        )
        if let prev = lastIngestedFingerprint, prev == fingerprint {
            return
        }
        lastIngestedFingerprint = fingerprint
        let pairs = connections.map { conn -> (id: String, rule: String) in
            let trimmedRule = conn.rule.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedPayload = conn.rulePayload.trimmingCharacters(in: .whitespacesAndNewlines)
            let ruleKey = trimmedPayload.isEmpty ? trimmedRule : "\(trimmedRule),\(trimmedPayload)"
            let connKey = "\(conn.transport.rawValue):\(conn.destination):\(conn.destinationPort):\(conn.startedAtUnixMilliseconds)"
            return (id: connKey, rule: ruleKey)
        }
        if tracker.record(connections: pairs, at: timestamp) {
            statsByNormalizedRule = tracker.allStats
        }
    }

    func stat(forRule rule: String) -> RuleHitStat? {
        statsByNormalizedRule[RuleHitCountTracker.normalizeRuleKey(rule)]
    }

    func reset() {
        tracker.reset()
        lastIngestedFingerprint = nil
        statsByNormalizedRule = [:]
    }
}
