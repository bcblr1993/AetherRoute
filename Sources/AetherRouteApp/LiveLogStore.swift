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
    @Published private(set) var availableModules: [String] = []
    @Published var selectedLevel: LiveLogSeverity? = nil
    @Published var selectedModule: String = ""
    @Published var searchText: String = ""
    @Published var isPaused: Bool = false
    @Published var autoScroll: Bool = true
    @Published private(set) var lastUpdatedAt: Date?

    private var ring = LiveLogRingBuffer(capacity: LiveLogRingBuffer.defaultCapacity)
    private var seenKeys: Set<String> = []
    private var seenOrder: [String] = []
    private let maxSeenKeys = 4_000
    private var pollTask: Task<Void, Never>?
    private weak var tunnel: TunnelManager?

    var filteredEntries: [LiveLogEntry] {
        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModule = selectedModule.trimmingCharacters(in: .whitespacesAndNewlines)
        guard selectedLevel != nil || !trimmedModule.isEmpty || !trimmedQuery.isEmpty else {
            return entries
        }
        return entries.filter { entry in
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

    func activate(tunnel: TunnelManager) {
        self.tunnel = tunnel
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            // Short settle delay prevents rapid sidebar tab switches from spawning
            // transient 256 KiB diagnostic log parses that are immediately discarded.
            try? await Task.sleep(for: .milliseconds(120))
            while !Task.isCancelled {
                guard let self else { return }
                if !self.isPaused {
                    await self.refreshNow()
                }
                try? await Task.sleep(for: .milliseconds(750))
            }
        }
    }

    func deactivate() {
        pollTask?.cancel()
        pollTask = nil
        ring.clear()
        seenKeys.removeAll(keepingCapacity: false)
        seenOrder.removeAll(keepingCapacity: false)
        entries.removeAll(keepingCapacity: false)
        availableModules.removeAll(keepingCapacity: false)
    }

    func refreshNow() async {
        guard let tunnel, !Task.isCancelled else { return }
        let diagnosticLines = await tunnel.loadDiagnosticLogLines()
        guard !Task.isCancelled else { return }
        var addedAny = false
        for line in diagnosticLines {
            let dedupKey = "\(line.timestamp)|\(line.process)|\(line.category)|\(line.message)"
            if seenKeys.contains(dedupKey) {
                continue
            }
            seenKeys.insert(dedupKey)
            seenOrder.append(dedupKey)
            if seenOrder.count > maxSeenKeys {
                let evicted = seenOrder.removeFirst()
                seenKeys.remove(evicted)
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
            availableModules = ring.distinctModules()
            lastUpdatedAt = .now
        }
    }

    func clear() {
        ring.clear()
        entries = []
        availableModules = []
        lastUpdatedAt = .now
    }

    func exportFilteredLogs() {
        let content = LiveLogRingBuffer.exportText(entries: filteredEntries)
        let panel = NSSavePanel()
        panel.title = AppLocalization.string("Export Logs")
        panel.nameFieldStringValue = "aetherroute-logs.log"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            try? Data(content.utf8).write(to: url, options: [.atomic])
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
