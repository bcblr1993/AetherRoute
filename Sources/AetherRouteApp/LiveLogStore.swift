import AetherRouteKit
import AppKit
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
@MainActor
final class LiveLogStore: ObservableObject {
    @Published private(set) var entries: [LiveLogEntry] = []
    @Published private(set) var filteredEntries: [LiveLogEntry] = []
    @Published private(set) var availableModules: [String] = []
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
    @Published private(set) var lastUpdatedAt: Date?

    private var ring = LiveLogRingBuffer(capacity: LiveLogRingBuffer.defaultCapacity)
    private var cursor = LiveLogCursor()
    private var revision: UInt64 = 0
    @Published private(set) var source: LiveLogBatch.Source = .appOnly
    @Published var timeWindow: Int = 0 { didSet { recomputeFilteredEntries() } }
    @Published private(set) var warningCount = 0
    @Published private(set) var errorCount = 0
    // A full tail can return again after several small deltas or a cache fallback.
    // Retain two bounded generations, independent of the visible 2,000 rows.
    private struct RecentLines: Sendable {
        private var prior = Set<String>()
        private var current = Set<String>()
        private var bytes = 0

        mutating func insert(_ key: String) -> Bool {
            guard !prior.contains(key), !current.contains(key) else { return false }
            if bytes >= 1_048_576 || current.count >= 16_384 {
                prior = current
                current = []
                bytes = 0
            }
            bytes += key.utf8.count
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
        settleDelay: Duration = .milliseconds(120),
        pollInterval: Duration = .milliseconds(750)
    ) {
        self.settleDelay = settleDelay
        self.pollInterval = pollInterval
    }

    @Published private(set) var isFiltering = false
    private var filterTask: Task<Void, Never>?

    func waitForFilter() async {
        await filterTask?.value
    }

    private func recomputeFilteredEntries() {
        filterTask?.cancel()
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let module = selectedModule.trimmingCharacters(in: .whitespacesAndNewlines)
        guard timeWindow > 0 || selectedLevel != nil || !module.isEmpty || !query.isEmpty else {
            filteredEntries = entries
            isFiltering = false
            filterTask = nil
            return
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
            guard !Task.isCancelled else { return }
            self?.filteredEntries = matches
            self?.isFiltering = false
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
        isFiltering = false
        cursor = LiveLogCursor()
        recentLines = RecentLines()
        warningCount = 0
        errorCount = 0
        source = .appOnly
        entries.removeAll(keepingCapacity: false)
        filteredEntries.removeAll(keepingCapacity: false)
        availableModules.removeAll(keepingCapacity: false)
    }

    func refreshNow() async {
        guard let tunnel, !Task.isCancelled, !isPaused else { return }
        let token = revision
        let batch = await tunnel.liveLogBatch(after: cursor)
        guard token == revision, !Task.isCancelled, !isPaused else { return }
        if source != batch.source { source = batch.source }
        guard !batch.lines.isEmpty else {
            cursor = batch.cursor
            if timeWindow > 0 { recomputeFilteredEntries() }
            return
        }
        let previous = recentLines
        let result = await Task.detached(priority: .utility) { [ring] in
            var next = ring
            var keys = previous
            var added = false
            for line in batch.lines {
                let key = line.process + "|" + line.rawText
                guard keys.insert(key) else { continue }
                let raw = line.timestamp.isEmpty ? line.message : line.timestamp + " " + line.message
                let module = line.category.isEmpty ? line.process : line.process + "/" + line.category
                if let parsed = LiveLogParser.parseLine(raw, defaultModule: module) {
                    next.append(timestamp: parsed.timestamp, level: Self.severity(for: line, fallback: parsed.level),
                                module: module, message: parsed.message)
                    added = true
                }
            }
            let rows = added ? next.snapshot() : []
            return (next, keys, rows, added ? next.distinctModules() : [],
                    rows.lazy.filter { $0.level == .warn }.count, rows.lazy.filter { $0.level == .error }.count)
        }.value
        guard token == revision, !Task.isCancelled, !isPaused else { return }
        revision &+= 1
        cursor = batch.cursor
        recentLines = result.1
        guard !result.2.isEmpty else { return }
        ring = result.0
        entries = result.2
        availableModules = result.3
        warningCount = result.4
        errorCount = result.5
        recomputeFilteredEntries()
        lastUpdatedAt = .now
    }

    func clear() {
        revision &+= 1
        filterTask?.cancel()
        isFiltering = false
        ring.clear()
        entries = []
        filteredEntries = []
        availableModules = []
        selectedModule = ""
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
