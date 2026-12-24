import AetherRouteKit
import Foundation
import OSLog

extension TunnelManager {
    /// How much each process returns to the log viewer.
    static let logViewerKilobytesPerProcess: UInt16 = 256

    var diagnosticLogLevel: DiagnosticLogLevel {
        (try? DiagnosticLogLevelStore.applicationGroup())?.load() ?? .off
    }

    /// Saves the level. The app picks it up within a few seconds; a running
    /// network extension is told at once, and every later connection carries
    /// it in the launch snapshot.
    func setDiagnosticLogLevel(_ level: DiagnosticLogLevel) {
        try? DiagnosticLogLevelStore.applicationGroup().save(level)
        objectWillChange.send()
        guard state == .connected, !isUIReviewMode else { return }
        let connectionID = providerConnectionID
        Task { [weak self] in
            guard let self else { return }
            let client = ProxySelectionProviderClient { [weak self] data in
                guard let self else {
                    throw TunnelManagerError.providerSessionUnavailable
                }
                return try await self.sendProviderMessage(data, for: connectionID)
            }
            do {
                try await client.setDiagnosticLogLevel(level)
            } catch {
                // An older extension does not know the message; it uses the
                // level from its next connection.
                Self.runtimeLogger.warning(
                    "stage=setDiagnosticLogLevel failed error=\(String(describing: error), privacy: .public)"
                )
            }
        }
    }

    /// Captures a bounded snapshot of the active extension's diagnostic log while
    /// connected so post-disconnect or post-crash diagnostics remain viewable.
    func snapshotExtensionDiagnosticLogIfNeeded(timeout: Duration = .milliseconds(1_200)) async {
        guard state == .connected,
              !isUIReviewMode,
              diagnosticLogLevel != .off else {
            return
        }
        let connectionID = providerConnectionID
        let process: String = switch networkEngineMode {
        case .transparent: "transparent-proxy"
        case .tun: "tunnel"
        }
        let client = ProxySelectionProviderClient { [weak self] data in
            guard let self else {
                throw TunnelManagerError.providerSessionUnavailable
            }
            return try await self.sendProviderMessage(
                data,
                for: connectionID,
                timeout: timeout
            )
        }
        if let text = try? await client.recentLog(
            maximumKilobytes: Self.logViewerKilobytesPerProcess
        ), !text.isEmpty {
            storeCachedExtensionDiagnosticLog(process: process, text: text, forceDiskWrite: true)
        }
    }

    func flushCachedExtensionDiagnosticLogToDisk() {
        guard !isUIReviewMode else { return }
        let maximumBytes = Int(Self.logViewerKilobytesPerProcess) * 1_024
        Task.detached(priority: .utility) {
            _ = Self.extensionDiagnosticLogDiskCache.flushIfNeeded(
                maximumBytes: maximumBytes,
                force: true
            )
        }
    }

    private func storeCachedExtensionDiagnosticLog(
        process: String,
        text: String,
        forceDiskWrite: Bool = false
    ) {
        if let existing = cachedExtensionDiagnosticLog,
           existing.process == process,
           existing.text == text {
            if forceDiskWrite {
                flushCachedExtensionDiagnosticLogToDisk()
            }
            return
        }
        cachedExtensionDiagnosticLog = (process: process, text: text)
        let maximumBytes = Int(Self.logViewerKilobytesPerProcess) * 1_024
        Task.detached(priority: .utility) {
            _ = Self.extensionDiagnosticLogDiskCache.record(
                process: process,
                text: text,
                maximumBytes: maximumBytes,
                force: forceDiskWrite
            )
        }
    }

    private nonisolated static let resolvedExtensionDiagnosticLogURL: URL? = {
        guard NSClassFromString("XCTestCase") == nil,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
              let container = FileManager.default.containerURL(
                  forSecurityApplicationGroupIdentifier: AppConstants.appGroup
              ) else {
            return nil
        }
        return container
            .appendingPathComponent("Library/Caches/AetherRoute", isDirectory: true)
            .appendingPathComponent("extension-last-diagnostic.log", isDirectory: false)
    }()

    private nonisolated static let extensionDiagnosticLogDiskCache = ExtensionDiagnosticLogDiskCache(
        minimumWriteInterval: 30,
        urlProvider: { TunnelManager.resolvedExtensionDiagnosticLogURL }
    )

    private nonisolated static func loadCachedExtensionDiagnosticLogFromDisk(
        maximumBytes: Int
    ) -> (process: String, text: String)? {
        guard let snapshot = extensionDiagnosticLogDiskCache.loadFromDisk(maximumBytes: maximumBytes) else {
            return nil
        }
        return (process: snapshot.process, text: snapshot.text)
    }

    /// This app's log and, while connected (or from the last cached snapshot
    /// when disconnected), the network extension's, merged in time order.
    /// Nothing leaves this Mac.
    func loadDiagnosticLogLines() async -> [DiagnosticLogLine] {
        await liveLogBatch(after: LiveLogCursor()).lines
    }

    func liveLogBatch(after cursor: LiveLogCursor) async -> LiveLogBatch {
        let full = Self.logViewerKilobytesPerProcess
        let limit = Int(full) * 1024
        async let appRead = Task.detached(priority: .utility) {
            let log = DiagnosticLogCenter.current
            if cursor.marker(for: "app") != nil {
                let small = log.recentLog(maximumBytes: 8192)
                if cursor.canResume(small, process: "app") { return small }
            }
            return log.recentLog(maximumBytes: limit)
        }.value

        var source: LiveLogBatch.Source = .appOnly
        var process = networkEngineMode == .transparent ? "transparent-proxy" : "tunnel"
        var text = ""
        if state == .connected, !isUIReviewMode {
            let connectionID = providerConnectionID
            let client = ProxySelectionProviderClient { [weak self] data in
                guard let self else { throw TunnelManagerError.providerSessionUnavailable }
                return try await self.sendProviderMessage(data, for: connectionID)
            }
            if cursor.marker(for: process) != nil,
               let small = try? await client.recentLog(maximumKilobytes: 8),
               cursor.canResume(small, process: process) {
                text = small
            } else {
                text = (try? await client.recentLog(maximumKilobytes: full)) ?? ""
            }
            if providerConnectionID != connectionID { text = "" }
            if !text.isEmpty { source = .live }
        }
        if text.isEmpty, !isUIReviewMode {
            let cached = cachedExtensionDiagnosticLog
                ?? Self.loadCachedExtensionDiagnosticLogFromDisk(maximumBytes: limit)
            if let cached, !cached.text.isEmpty {
                source = .cached
                process = cached.process
                text = cached.text
            }
        }
        let app = await appRead
        let result = await Task.detached(priority: .utility) { [source, process, text] in
            var next = cursor
            let appDelta = next.consume(app, process: "app")
            let extDelta = next.consume(text, process: process)
            let appLines = DiagnosticLogLine.parse(appDelta, process: "app")
            let extLines = DiagnosticLogLine.parse(extDelta, process: process, firstID: appLines.count)
            return LiveLogBatch(lines: DiagnosticLogLine.merged([appLines, extLines]), cursor: next, source: source)
        }.value
        if source == .live, !Task.isCancelled, let snapshot = result.cursor.snapshot(for: process) {
            storeCachedExtensionDiagnosticLog(process: process, text: snapshot)
        }
        return result
    }
}
