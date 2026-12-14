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
    private var seenKeys: Set<String> = []
    private let maxSeenKeys = 4_000
    private var seenRing: [String?]
    private var seenHead: Int = 0
    private var seenCount: Int = 0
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
        self.seenRing = Array(repeating: nil, count: maxSeenKeys)
    }

    private func recomputeFilteredEntries() {
        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModule = selectedModule.trimmingCharacters(in: .whitespacesAndNewlines)
        guard selectedLevel != nil || !trimmedModule.isEmpty || !trimmedQuery.isEmpty else {
            filteredEntries = entries
            return
        }
        filteredEntries = entries.filter { entry in
            if let selectedLevel, entry.level != selectedLevel {
                return false
            }
            if !trimmedModule.isEmpty,
               entry.module.caseInsensitiveCompare(trimmedModule) != .orderedSame {
                return false
            }
            if !trimmedQuery.isEmpty {
                let matchesMessage = entry.message.localizedCaseInsensitiveContains(trimmedQuery)
                let matchesModule = entry.module.localizedCaseInsensitiveContains(trimmedQuery)
                if !matchesMessage && !matchesModule {
                    return false
                }
            }
            return true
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
        seenKeys.removeAll(keepingCapacity: false)
        seenRing = Array(repeating: nil, count: maxSeenKeys)
        seenHead = 0
        seenCount = 0
        entries.removeAll(keepingCapacity: false)
        filteredEntries.removeAll(keepingCapacity: false)
        availableModules.removeAll(keepingCapacity: false)
    }

    private func recordSeenKey(_ key: String) -> Bool {
        guard seenKeys.insert(key).inserted else {
            return false
        }
        if seenCount == maxSeenKeys {
            if let evicted = seenRing[seenHead] {
                seenKeys.remove(evicted)
            }
            seenRing[seenHead] = key
            seenHead = (seenHead + 1) % maxSeenKeys
        } else {
            let tailIndex = (seenHead + seenCount) % maxSeenKeys
            seenRing[tailIndex] = key
            seenCount += 1
        }
        return true
    }

    func refreshNow() async {
        guard let tunnel, !Task.isCancelled else { return }
        let diagnosticLines = await tunnel.loadDiagnosticLogLines()
        guard !Task.isCancelled else { return }
        var addedAny = false
        for line in diagnosticLines {
            let dedupKey = "\(line.timestamp)|\(line.process)|\(line.category)|\(line.message)"
            if !recordSeenKey(dedupKey) {
                continue
            }

            let rawText = line.timestamp.isEmpty
                ? line.message
                : "\(line.timestamp) \(line.message)"
            let module = line.category.isEmpty ? line.process : "\(line.process)/\(line.category)"
            if let parsed = LiveLogParser.parseLine(rawText, defaultModule: module) {
                ring.append(
                    timestamp: parsed.timestamp,
                    level: Self.severity(for: line, fallback: parsed.level),
                    module: module,
                    message: parsed.message
                )
                addedAny = true
            }
        }
        if addedAny {
            entries = ring.snapshot()
            recomputeFilteredEntries()
            availableModules = ring.distinctModules()
            lastUpdatedAt = .now
        }
    }

    func clear() {
        ring.clear()
        entries = []
        filteredEntries = []
        availableModules = []
        lastUpdatedAt = .now
    }

    func exportFilteredLogs() async {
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

    private static func severity(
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
