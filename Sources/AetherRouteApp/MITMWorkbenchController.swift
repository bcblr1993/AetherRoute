import AetherRouteKit
import Foundation

/// Standalone observable controller for the MITM HTTP Capture Workbench.
/// Keeps capture ring-buffer state, clear-watermark tracking, and live breakpoint
/// pause/edit/resume queues completely decoupled from `TunnelManager` so main app
/// navigation and idle memory stay strictly within UI performance budgets.
@MainActor
final class MITMWorkbenchController: ObservableObject {
    static let maxRetainedCaptures = 500
    static let maxPendingBreakpoints = 32

    @Published private(set) var captures: [MITMHTTPCaptureEntry] = []
    @Published private(set) var pendingBreakpoints: [MITMPendingBreakpointHit] = []
    @Published var clearedThroughID: UInt64 = 0

    private var seenBreakpointCaptureIDs: Set<UInt64> = []

    func ingestPolledCaptures(
        _ polled: [MITMHTTPCaptureEntry],
        breakpoints: [MITMBreakpointRule]
    ) {
        let fresh = polled
            .filter { $0.id > clearedThroughID }
            .sorted { $0.id > $1.id }
        let bounded = Array(fresh.prefix(Self.maxRetainedCaptures))
        if captures != bounded {
            captures = bounded
        }

        let enabledRules = breakpoints.filter(\.isEnabled)
        guard !enabledRules.isEmpty else { return }

        for entry in bounded.reversed() {
            guard !seenBreakpointCaptureIDs.contains(entry.id) else { continue }
            guard pendingBreakpoints.count < Self.maxPendingBreakpoints else { break }
            if let matchedRule = Self.matchingBreakpointRule(for: entry, in: enabledRules) {
                seenBreakpointCaptureIDs.insert(entry.id)
                let phase: MITMBreakpointPhase = matchedRule.phase == .request ? .request : .response
                let hit = MITMPendingBreakpointHit(
                    captureID: entry.id,
                    ruleName: matchedRule.name,
                    phase: phase,
                    method: entry.method,
                    url: entry.url,
                    statusCode: entry.statusCode,
                    headers: phase == .request ? entry.requestHeaders : entry.responseHeaders,
                    body: phase == .request ? entry.requestBodyPreview : entry.responseBodyPreview
                )
                pendingBreakpoints.insert(hit, at: 0)
            }
        }
    }

    func clearCaptures() {
        if let maxID = captures.map(\.id).max() {
            clearedThroughID = max(clearedThroughID, maxID)
        }
        captures = []
    }

    @discardableResult
    func resumeBreakpoint(
        id: UUID,
        statusCode: UInt16,
        headers: [String: String],
        body: String
    ) -> MITMPendingBreakpointHit? {
        guard let idx = pendingBreakpoints.firstIndex(where: { $0.id == id }) else {
            return nil
        }
        var hit = pendingBreakpoints.remove(at: idx)
        hit.statusCode = statusCode
        hit.headers = headers
        hit.body = body
        if let capIdx = captures.firstIndex(where: { $0.id == hit.captureID }) {
            let old = captures[capIdx]
            let updated = MITMHTTPCaptureEntry(
                id: old.id,
                timestampUnixMs: old.timestampUnixMs,
                method: old.method,
                url: old.url,
                host: old.host,
                statusCode: hit.phase == .response ? statusCode : old.statusCode,
                durationMs: old.durationMs,
                requestHeaders: hit.phase == .request ? headers : old.requestHeaders,
                responseHeaders: hit.phase == .response ? headers : old.responseHeaders,
                requestBodyPreview: hit.phase == .request ? body : old.requestBodyPreview,
                responseBodyPreview: hit.phase == .response ? body : old.responseBodyPreview,
                appliedRules: old.appliedRules + ["Breakpoint:\(hit.ruleName)"]
            )
            captures[capIdx] = updated
        }
        return hit
    }

    func dropBreakpoint(id: UUID) {
        pendingBreakpoints.removeAll { $0.id == id }
    }

    nonisolated static func matchingBreakpointRule(
        for entry: MITMHTTPCaptureEntry,
        in rules: [MITMBreakpointRule]
    ) -> MITMBreakpointRule? {
        for rule in rules where rule.isEnabled {
            if let expectedMethod = rule.method?.trimmingCharacters(in: .whitespacesAndNewlines),
               !expectedMethod.isEmpty,
               expectedMethod != "*",
               expectedMethod.caseInsensitiveCompare(entry.method) != .orderedSame {
                continue
            }
            if let regex = try? NSRegularExpression(pattern: rule.urlPattern) {
                let range = NSRange(entry.url.startIndex..<entry.url.endIndex, in: entry.url)
                if regex.firstMatch(in: entry.url, range: range) != nil {
                    return rule
                }
            }
        }
        return nil
    }
}
