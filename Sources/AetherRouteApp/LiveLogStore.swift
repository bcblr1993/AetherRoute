import AetherRouteKit
import AppKit
import Darwin
import Foundation
import UniformTypeIdentifiers

/// Completely isolated observable store for the Live Logs sidebar page.
///
/// Designed for strict UI performance isolation:
/// - Never triggers `TunnelManager.objectWillChange`.
/// - Backed by a bounded `LiveLogRingBuffer` (max 2,000 entries) to prevent
///   memory growth.
/// - Polling only runs while `LiveLogsPageView` is visible (`isActive == true`),
///   consuming 0% CPU and 0 allocations when the user is on any other tab.
/// - Coalesces batch updates into a single `objectWillChange` emission and
///   precomputes per-row timestamp and summary strings off the main thread.
@MainActor
final class LiveLogStore: ObservableObject {
    private(set) var entries: [LiveLogEntry] = []
    private(set) var filteredEntries: [LiveLogEntry] = []
    private(set) var availableModules: [String] = []
    @Published var exportErrorMessage: String?
    @Published var selectedLevel: LiveLogSeverity? = nil {
        didSet {
            if selectedLevel != oldValue {
                recomputeFilteredEntries()
            }
        }
    }
    @Published var selectedModule: String = "" {
        didSet {
            if selectedModule != oldValue {
                recomputeFilteredEntries()
            }
        }
    }
    @Published var searchText: String = "" {
        didSet {
            if searchText != oldValue {
                recomputeFilteredEntries()
            }
        }
    }
    @Published var isPaused: Bool = false
    @Published var autoScroll: Bool = true
    private(set) var lastUpdatedAt: Date?

    private var ring = LiveLogRingBuffer(capacity: LiveLogRingBuffer.defaultCapacity)
    private var cursor = LiveLogCursor()
    private var revision: UInt64 = 0
    private(set) var source: LiveLogBatch.Source = .appOnly
    @Published var timeWindow: Int = 0 { didSet { recomputeFilteredEntries() } }
    private(set) var warningCount = 0
    private(set) var errorCount = 0
    private var timestampCache: [UInt64: String] = [:]
    private var summaryCache: [UInt64: String] = [:]

    // A full tail can return again after several small deltas or a cache fallback.
    // Retain two bounded generations of compact 128-bit fingerprints instead of
    // retaining up to 2 MiB of full raw log strings on the heap.
    private struct LineFingerprint: Hashable, Sendable {
        let hash1: UInt64
        let hash2: UInt64
        let byteCount: Int

        init(process: String, rawText: String) {
            var h1: UInt64 = 0xcbf2_9ce4_8422_2325
            var h2: UInt64 = 0x1000_0000_01b3 ^ 0x9e37_79b9_7f4a_7c15
            var total = 0
            @inline(__always)
            func mix(_ string: String) {
                let hashedFast = string.utf8.withContiguousStorageIfAvailable { buf -> Bool in
                    for i in 0..<buf.count {
                        let byte = UInt64(buf[i])
                        h1 = (h1 ^ byte) &* 0x1000_0000_01b3
                        h2 = ((h2 << 5) &+ h2) ^ byte
                    }
                    total &+= buf.count
                    return true
                } ?? false
                if !hashedFast {
                    for byte in string.utf8 {
                        let b = UInt64(byte)
                        h1 = (h1 ^ b) &* 0x1000_0000_01b3
                        h2 = ((h2 << 5) &+ h2) ^ b
                        total &+= 1
                    }
                }
            }
            mix(process)
            h1 = (h1 ^ 0x7C) &* 0x1000_0000_01b3 // '|'
            h2 = ((h2 << 5) &+ h2) ^ 0x7C
            mix(rawText)
            self.hash1 = h1
            self.hash2 = h2
            self.byteCount = total
        }
    }

    private struct RecentLines: Sendable {
        private var prior = Set<LineFingerprint>()
        private var current = Set<LineFingerprint>()

        mutating func insert(process: String, rawText: String) -> Bool {
            let key = LineFingerprint(process: process, rawText: rawText)
            guard !prior.contains(key), !current.contains(key) else { return false }
            if current.count >= 16_384 {
                prior = current
                current.removeAll(keepingCapacity: true)
            }
            current.insert(key)
            return true
        }
    }

    private var recentLines = RecentLines()
    private var pollTask: Task<Void, Never>?
    private weak var tunnel: TunnelManager?
    private var isActive = false
    private var isWindowVisible = true
    private let settleDelay: Duration
    private let pollInterval: Duration

    init(
        settleDelay: Duration = .milliseconds(150),
        pollInterval: Duration = .milliseconds(750)
    ) {
        self.settleDelay = settleDelay
        self.pollInterval = pollInterval
    }

    private(set) var isFiltering = false
    private var filterTask: Task<Void, Never>?

    func waitForFilter() async {
        await filterTask?.value
    }

    func formattedTimestamp(for entry: LiveLogEntry) -> String {
        if let cached = timestampCache[entry.id] {
            return cached
        }
        let formatted = Self.formatTimestamp(entry.timestamp)
        timestampCache[entry.id] = formatted
        return formatted
    }

    func summaryText(for entry: LiveLogEntry) -> String {
        if let cached = summaryCache[entry.id] {
            return cached
        }
        let summary = LogSummary.text(entry.message)
        summaryCache[entry.id] = summary
        return summary
    }

    private var hasActiveFilter: Bool {
        timeWindow > 0
            || selectedLevel != nil
            || !selectedModule.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func recomputeFilteredEntries() {
        recomputeFilteredEntries(notify: true)
    }

    private func recomputeFilteredEntries(notify: Bool) {
        filterTask?.cancel()
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let module = selectedModule.trimmingCharacters(in: .whitespacesAndNewlines)
        guard timeWindow > 0 || selectedLevel != nil || !module.isEmpty || !query.isEmpty else {
            if notify && (filteredEntries.count != entries.count || isFiltering || filteredEntries.last?.id != entries.last?.id) {
                objectWillChange.send()
            }
            filteredEntries = entries
            isFiltering = false
            filterTask = nil
            return
        }
        if notify && !isFiltering {
            objectWillChange.send()
        }
        isFiltering = true
        let since: Date? = timeWindow > 0 ? Date.now.addingTimeInterval(-Double(timeWindow)) : nil
        let work = Task.detached(priority: .userInitiated) { [entries, selectedLevel] in
            entries.filter { entry in
                guard !Task.isCancelled else { return false }
                if let since, entry.timestamp < since { return false }
                if let selectedLevel, entry.level != selectedLevel { return false }
                if !module.isEmpty, entry.module.caseInsensitiveCompare(module) != .orderedSame { return false }
                return query.isEmpty || entry.message.localizedCaseInsensitiveContains(query)
                    || entry.module.localizedCaseInsensitiveContains(query)
            }
        }
        filterTask = Task { [weak self] in
            let matches = await withTaskCancellationHandler {
                await work.value
            } onCancel: {
                work.cancel()
            }
            guard !Task.isCancelled, let self else { return }
            self.objectWillChange.send()
            self.filteredEntries = matches
            self.isFiltering = false
        }
    }

    func activate(tunnel: TunnelManager, isWindowVisible: Bool = true) {
        self.tunnel = tunnel
        self.isActive = true
        self.isWindowVisible = isWindowVisible
        updatePollingState()
    }

    func setWindowVisible(_ visible: Bool) {
        guard isWindowVisible != visible else { return }
        isWindowVisible = visible
        updatePollingState()
    }

    private func updatePollingState() {
        pollTask?.cancel()
        pollTask = nil
        guard isActive, isWindowVisible, tunnel != nil else { return }
        let settle = settleDelay
        let interval = pollInterval
        pollTask = Task { @MainActor [weak self] in
            // Short settle delay prevents rapid sidebar tab switches from spawning
            // transient 256 KiB diagnostic log parses that are immediately discarded.
            try? await Task.sleep(for: settle)
            while !Task.isCancelled {
                guard let self, self.isActive, self.isWindowVisible else { return }
                if !self.isPaused {
                    await self.refreshNow()
                }
                try? await Task.sleep(for: interval)
            }
        }
    }

    func deactivate() {
        isActive = false
        pollTask?.cancel()
        pollTask = nil
        ring.clear()
        revision &+= 1
        filterTask?.cancel()
        objectWillChange.send()
        isFiltering = false
        cursor = LiveLogCursor()
        recentLines = RecentLines()
        warningCount = 0
        errorCount = 0
        source = .appOnly
        entries.removeAll(keepingCapacity: false)
        filteredEntries.removeAll(keepingCapacity: false)
        availableModules.removeAll(keepingCapacity: false)
        timestampCache.removeAll(keepingCapacity: false)
        summaryCache.removeAll(keepingCapacity: false)
    }

    func refreshNow() async {
        guard let tunnel, !Task.isCancelled, !isPaused else { return }
        let token = revision
        let batch = await tunnel.liveLogBatch(after: cursor)
        guard token == revision, !Task.isCancelled, !isPaused else { return }
        let sourceChanged = source != batch.source
        guard !batch.lines.isEmpty else {
            cursor = batch.cursor
            if sourceChanged {
                objectWillChange.send()
                source = batch.source
            }
            if timeWindow > 0 { recomputeFilteredEntries() }
            return
        }
        let previous = recentLines
        let existingTimestamps = timestampCache
        let result = await Task.detached(priority: .utility) { [ring] in
            var next = ring
            var keys = previous
            var added = false
            for line in batch.lines {
                guard keys.insert(process: line.process, rawText: line.rawText) else { continue }
                let raw = line.timestamp.isEmpty ? line.message : line.timestamp + " " + line.message
                let module = line.category.isEmpty ? line.process : line.process + "/" + line.category
                if let parsed = LiveLogParser.parseLine(raw, defaultModule: module) {
                    next.append(
                        timestamp: parsed.timestamp,
                        level: Self.severity(for: line, fallback: parsed.level),
                        module: module,
                        message: parsed.message
                    )
                    added = true
                }
            }
            guard added else {
                return (next, keys, [LiveLogEntry](), [String](), 0, 0, existingTimestamps)
            }
            let rows = next.snapshot()
            var seenModules = Set<String>()
            var modules: [String] = []
            var warnings = 0
            var errors = 0
            var nextTimestamps: [UInt64: String] = [:]
            nextTimestamps.reserveCapacity(rows.count)
            for row in rows {
                if seenModules.insert(row.module).inserted {
                    modules.append(row.module)
                }
                switch row.level {
                case .warn: warnings += 1
                case .error: errors += 1
                default: break
                }
                if let cached = existingTimestamps[row.id] {
                    nextTimestamps[row.id] = cached
                } else {
                    nextTimestamps[row.id] = Self.formatTimestamp(row.timestamp)
                }
            }
            modules.sort()
            return (next, keys, rows, modules, warnings, errors, nextTimestamps)
        }.value
        guard token == revision, !Task.isCancelled, !isPaused else { return }
        revision &+= 1
        cursor = batch.cursor
        recentLines = result.1
        guard !result.2.isEmpty else {
            if sourceChanged {
                objectWillChange.send()
                source = batch.source
            }
            return
        }
        // Single coalesced publication for entries, modules, counts, display cache, and unfiltered rows.
        objectWillChange.send()
        source = batch.source
        ring = result.0
        entries = result.2
        availableModules = result.3
        warningCount = result.4
        errorCount = result.5
        timestampCache = result.6
        if !summaryCache.isEmpty {
            let validIDs = result.6
            summaryCache = summaryCache.filter { validIDs[$0.key] != nil }
        }
        lastUpdatedAt = .now
        if hasActiveFilter {
            recomputeFilteredEntries(notify: false)
        } else {
            filterTask?.cancel()
            filterTask = nil
            isFiltering = false
            filteredEntries = result.2
        }
    }

    func clear() {
        revision &+= 1
        filterTask?.cancel()
        objectWillChange.send()
        isFiltering = false
        ring.clear()
        entries = []
        filteredEntries = []
        availableModules = []
        timestampCache.removeAll(keepingCapacity: false)
        summaryCache.removeAll(keepingCapacity: false)
        if !selectedModule.isEmpty {
            selectedModule = ""
        }
        warningCount = 0
        errorCount = 0
        lastUpdatedAt = .now
    }

    func exportFilteredLogs() async {
        await waitForFilter()
        guard !isFiltering else { return }
        exportErrorMessage = nil
        let content = LiveLogRingBuffer.exportText(entries: filteredEntries)
        let panel = NSSavePanel()
        panel.title = AppLocalization.string("Export Logs")
        panel.nameFieldStringValue = "aetherroute-logs.log"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        let response = await panel.begin()
        guard response == .OK, let url = panel.url else { return }
        do {
            try Data(content.utf8).write(to: url, options: [.atomic])
        } catch {
            exportErrorMessage = "\(AppLocalization.string("Could not export logs.")) \(error.localizedDescription)"
        }
    }

    /// Lock-free `HH:mm:ss.SSS` formatting in the local timezone without
    /// acquiring `DateFormatter`'s global ICU mutex during SwiftUI row layout.
    nonisolated static func formatTimestamp(_ date: Date) -> String {
        let interval = date.timeIntervalSince1970
        let wholeSeconds = floor(interval)
        let millis = max(0, min(999, Int(((interval - wholeSeconds) * 1_000.0).rounded())))
        var rawTime = time_t(wholeSeconds)
        var local = tm()
        localtime_r(&rawTime, &local)
        let h = Int(local.tm_hour)
        let m = Int(local.tm_min)
        let s = Int(local.tm_sec)
        let bytes: [UInt8] = [
            UInt8(48 + (h / 10) % 10), UInt8(48 + h % 10), 0x3A,
            UInt8(48 + (m / 10) % 10), UInt8(48 + m % 10), 0x3A,
            UInt8(48 + (s / 10) % 10), UInt8(48 + s % 10), 0x2E,
            UInt8(48 + (millis / 100) % 10), UInt8(48 + (millis / 10) % 10), UInt8(48 + millis % 10),
        ]
        return String(decoding: bytes, as: UTF8.self)
    }

    private nonisolated static func severity(
        for line: DiagnosticLogLine,
        fallback: LiveLogSeverity
    ) -> LiveLogSeverity {
        switch line.kind {
        case .error: return .error
        case .verbose: return .debug
        case .lifecycle, .aggregate: return fallback == .warn ? .warn : .info
        case .other: return fallback
        }
    }
}
