import AetherRouteKit
import Foundation

/// Standalone observable controller for the MITM HTTP Capture Workbench.
/// Keeps capture ring-buffer state, clear-watermark tracking, post-capture
/// watchpoint inspection queues, local edit overlays, and memoized JSON
/// inspection caches completely decoupled from `TunnelManager` so main app
/// navigation and idle memory stay strictly within UI performance budgets.
@MainActor
final class MITMWorkbenchController: ObservableObject {
    static let maxRetainedCaptures = 500
    static let maxPendingBreakpoints = 32
    private static let maxCachedJSONEntries = 128

    private struct LocalCaptureEdit: Equatable {
        let phase: MITMBreakpointPhase
        let ruleName: String
        let statusCode: UInt16
        let headers: [String: String]
        let body: String
    }

    private struct CompiledWatchpointRule {
        let rule: MITMBreakpointRule
        let expectedMethod: String?
        let regex: NSRegularExpression
    }

    private struct RuleFingerprint: Equatable {
        let id: UUID
        let name: String
        let urlPattern: String
        let method: String?
        let phase: MITMBreakpointPhase
    }

    private struct JSONCacheKey: Hashable {
        let captureID: UInt64
        let isRequest: Bool
        let bodyHash: Int
    }

    @Published private(set) var captures: [MITMHTTPCaptureEntry] = []
    @Published private(set) var pendingBreakpoints: [MITMPendingBreakpointHit] = []
    @Published var clearedThroughID: UInt64 = 0

    private var seenBreakpointCaptureIDs: Set<UInt64> = []
    private var localEditOverlays: [UInt64: [LocalCaptureEdit]] = [:]
    private var compiledRuleFingerprints: [RuleFingerprint] = []
    private var compiledRules: [CompiledWatchpointRule] = []
    private(set) var regexCompilationCount: Int = 0

    private var prettyJSONCache: [JSONCacheKey: String?] = [:]
    private var jsonTreeCache: [JSONCacheKey: [MITMJSONTreeNode]?] = [:]

    var seenWatchpointCaptureCount: Int {
        seenBreakpointCaptureIDs.count
    }

    var cachedJSONTreeCount: Int {
        jsonTreeCache.count
    }

    func ingestPolledCaptures(
        _ polled: [MITMHTTPCaptureEntry],
        breakpoints: [MITMBreakpointRule]
    ) {
        let fresh = polled
            .filter { $0.id > clearedThroughID }
            .sorted { $0.id > $1.id }
        let boundedRaw = Array(fresh.prefix(Self.maxRetainedCaptures))

        let activeIDs = Set(boundedRaw.map(\.id))
        let pendingIDs = Set(pendingBreakpoints.map(\.captureID))
        let retainedIDs = activeIDs.union(pendingIDs)

        if !localEditOverlays.isEmpty {
            localEditOverlays = localEditOverlays.filter { retainedIDs.contains($0.key) }
        }
        if !seenBreakpointCaptureIDs.isEmpty {
            seenBreakpointCaptureIDs.formIntersection(retainedIDs)
        }

        let boundedWithOverlays = boundedRaw.map { applyLocalEdits(to: $0) }
        if captures != boundedWithOverlays {
            captures = boundedWithOverlays
        }

        let activeCompiledRules = compiledWatchpointRules(for: breakpoints)
        guard !activeCompiledRules.isEmpty else { return }

        for entry in boundedWithOverlays.reversed() {
            guard !seenBreakpointCaptureIDs.contains(entry.id) else { continue }
            guard pendingBreakpoints.count < Self.maxPendingBreakpoints else { break }
            if let matchedRule = Self.matchingCompiledRule(for: entry, in: activeCompiledRules) {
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
        localEditOverlays.removeAll()
        seenBreakpointCaptureIDs.formIntersection(Set(pendingBreakpoints.map(\.captureID)))
        prettyJSONCache.removeAll()
        jsonTreeCache.removeAll()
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

        let edit = LocalCaptureEdit(
            phase: hit.phase,
            ruleName: hit.ruleName,
            statusCode: statusCode,
            headers: headers,
            body: body
        )
        localEditOverlays[hit.captureID, default: []].append(edit)

        if let capIdx = captures.firstIndex(where: { $0.id == hit.captureID }) {
            captures[capIdx] = applyEdit(edit, to: captures[capIdx])
        }
        return hit
    }

    func dropBreakpoint(id: UUID) {
        pendingBreakpoints.removeAll { $0.id == id }
    }

    func cachedPrettyJSON(
        captureID: UInt64,
        isRequest: Bool,
        bodyText: String
    ) -> String? {
        guard !bodyText.isEmpty else { return nil }
        let key = JSONCacheKey(captureID: captureID, isRequest: isRequest, bodyHash: bodyText.hashValue)
        if let cached = prettyJSONCache[key] {
            return cached
        }
        if prettyJSONCache.count >= Self.maxCachedJSONEntries {
            prettyJSONCache.removeAll(keepingCapacity: true)
        }
        let computed = MITMJSONInspector.prettyPrinted(bodyText)
        prettyJSONCache[key] = computed
        return computed
    }

    func cachedJSONTree(
        captureID: UInt64,
        isRequest: Bool,
        bodyText: String
    ) -> [MITMJSONTreeNode]? {
        guard !bodyText.isEmpty else { return nil }
        let key = JSONCacheKey(captureID: captureID, isRequest: isRequest, bodyHash: bodyText.hashValue)
        if let cached = jsonTreeCache[key] {
            return cached
        }
        if jsonTreeCache.count >= Self.maxCachedJSONEntries {
            jsonTreeCache.removeAll(keepingCapacity: true)
        }
        let computed = MITMJSONInspector.parseTree(bodyText)
        jsonTreeCache[key] = computed
        return computed
    }

    private func applyLocalEdits(to entry: MITMHTTPCaptureEntry) -> MITMHTTPCaptureEntry {
        guard let edits = localEditOverlays[entry.id], !edits.isEmpty else {
            return entry
        }
        var current = entry
        for edit in edits {
            current = applyEdit(edit, to: current)
        }
        return current
    }

    private func applyEdit(
        _ edit: LocalCaptureEdit,
        to entry: MITMHTTPCaptureEntry
    ) -> MITMHTTPCaptureEntry {
        let tag = "Watchpoint:\(edit.ruleName)"
        let rules = entry.appliedRules.contains(tag) ? entry.appliedRules : (entry.appliedRules + [tag])
        return MITMHTTPCaptureEntry(
            id: entry.id,
            timestampUnixMs: entry.timestampUnixMs,
            method: entry.method,
            url: entry.url,
            host: entry.host,
            statusCode: edit.phase == .response ? edit.statusCode : entry.statusCode,
            durationMs: entry.durationMs,
            requestHeaders: edit.phase == .request ? edit.headers : entry.requestHeaders,
            responseHeaders: edit.phase == .response ? edit.headers : entry.responseHeaders,
            requestBodyPreview: edit.phase == .request ? edit.body : entry.requestBodyPreview,
            responseBodyPreview: edit.phase == .response ? edit.body : entry.responseBodyPreview,
            appliedRules: rules
        )
    }

    private func compiledWatchpointRules(
        for rules: [MITMBreakpointRule]
    ) -> [CompiledWatchpointRule] {
        let enabled = rules.filter(\.isEnabled)
        let fingerprints = enabled.map {
            RuleFingerprint(
                id: $0.id,
                name: $0.name,
                urlPattern: $0.urlPattern,
                method: $0.method,
                phase: $0.phase
            )
        }
        if fingerprints == compiledRuleFingerprints {
            return compiledRules
        }
        compiledRuleFingerprints = fingerprints
        compiledRules = enabled.compactMap { rule in
            guard let regex = try? NSRegularExpression(pattern: rule.urlPattern) else {
                return nil
            }
            regexCompilationCount += 1
            let trimmedMethod = rule.method?.trimmingCharacters(in: .whitespacesAndNewlines)
            let expectedMethod = (trimmedMethod?.isEmpty == false && trimmedMethod != "*") ? trimmedMethod : nil
            return CompiledWatchpointRule(
                rule: rule,
                expectedMethod: expectedMethod,
                regex: regex
            )
        }
        return compiledRules
    }

    private nonisolated static func matchingCompiledRule(
        for entry: MITMHTTPCaptureEntry,
        in rules: [CompiledWatchpointRule]
    ) -> MITMBreakpointRule? {
        let range = NSRange(entry.url.startIndex..<entry.url.endIndex, in: entry.url)
        for compiled in rules {
            if let expectedMethod = compiled.expectedMethod,
               expectedMethod.caseInsensitiveCompare(entry.method) != .orderedSame {
                continue
            }
            if compiled.regex.firstMatch(in: entry.url, range: range) != nil {
                return compiled.rule
            }
        }
        return nil
    }

    nonisolated static func matchingBreakpointRule(
        for entry: MITMHTTPCaptureEntry,
        in rules: [MITMBreakpointRule]
    ) -> MITMBreakpointRule? {
        let range = NSRange(entry.url.startIndex..<entry.url.endIndex, in: entry.url)
        for rule in rules where rule.isEnabled {
            if let expectedMethod = rule.method?.trimmingCharacters(in: .whitespacesAndNewlines),
               !expectedMethod.isEmpty,
               expectedMethod != "*",
               expectedMethod.caseInsensitiveCompare(entry.method) != .orderedSame {
                continue
            }
            if let regex = try? NSRegularExpression(pattern: rule.urlPattern) {
                if regex.firstMatch(in: entry.url, range: range) != nil {
                    return rule
                }
            }
        }
        return nil
    }
}
