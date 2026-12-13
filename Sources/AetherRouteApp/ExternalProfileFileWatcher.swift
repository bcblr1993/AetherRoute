import AppKit
import Darwin
import Foundation
import OSLog

/// Manages a temporary `0600` YAML file opened in the user's preferred external
/// editor (VS Code, Cursor, Nova, Vim, Sublime, TextEdit, etc.) and watches it
/// via `DispatchSourceFileSystemObject` for both in-place writes and atomic
/// save-by-rename updates, debouncing changes before notifying the host app to
/// validate, snapshot, persist, and hot-reload.
@MainActor
final class ExternalProfileFileWatcher: ObservableObject {
    @Published private(set) var isWatching = false
    @Published private(set) var watchedFileURL: URL?
    @Published private(set) var reloadCount = 0
    @Published private(set) var lastReloadDate: Date?
    @Published private(set) var lastStatusMessage: String?
    @Published private(set) var lastStatusIsError = false

    private static let logger = Logger(
        subsystem: "com.aetherroute.desktop",
        category: "external-editor-watcher"
    )

    private nonisolated(unsafe) var fileDescriptor: Int32 = -1
    private nonisolated(unsafe) var source: DispatchSourceFileSystemObject?
    private nonisolated(unsafe) var cleanupFileURL: URL?
    private var debounceTask: Task<Void, Never>?
    private var pendingReattach = false
    private var lastObservedYAML: String = ""
    private var onReload: (@MainActor (String) async -> (succeeded: Bool, message: String))?
    private let watchQueue = DispatchQueue(
        label: "com.aetherroute.desktop.external-editor-watcher",
        qos: .utility
    )

    deinit {
        let fd = fileDescriptor
        let src = source
        let url = cleanupFileURL
        src?.cancel()
        if fd >= 0 && src == nil {
            Darwin.close(fd)
        }
        if let url {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Writes `initialYAML` to an isolated `0600` temporary file, opens it in
    /// the system's default YAML/text editor, and starts watching for saves.
    func openAndWatch(
        profileName: String,
        initialYAML: String,
        onReload: @escaping @MainActor (String) async -> (succeeded: Bool, message: String)
    ) throws {
        stop()

        let baseDir = (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("AetherRouteExternalEdits", isDirectory: true)
        try FileManager.default.createDirectory(
            at: baseDir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let safeName = profileName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = safeName.isEmpty ? "profile" : String(safeName.prefix(40))
        let fileURL = baseDir.appendingPathComponent("\(prefix)-\(UUID().uuidString.prefix(8)).yaml")

        try Data(initialYAML.utf8).write(to: fileURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)

        watchedFileURL = fileURL
        cleanupFileURL = fileURL
        lastObservedYAML = initialYAML
        self.onReload = onReload
        reloadCount = 0
        lastReloadDate = nil
        lastStatusMessage = AppLocalization.string("Watching external editor for changes…")
        lastStatusIsError = false
        isWatching = true

        attachFileSystemSource(to: fileURL)
        NSWorkspace.shared.open(fileURL)
        Self.logger.info("stage=externalEditor opened path=\(fileURL.lastPathComponent, privacy: .public)")
    }

    func stop() {
        debounceTask?.cancel()
        debounceTask = nil
        pendingReattach = false
        source?.cancel()
        source = nil
        fileDescriptor = -1
        if let url = watchedFileURL {
            try? FileManager.default.removeItem(at: url)
        }
        watchedFileURL = nil
        cleanupFileURL = nil
        onReload = nil
        isWatching = false
    }

    private func attachFileSystemSource(to url: URL) {
        source?.cancel()
        source = nil
        fileDescriptor = -1

        let fd = Darwin.open(url.path, O_EVTONLY)
        guard fd >= 0 else {
            Self.logger.error("stage=externalEditor openDescriptorFailed")
            return
        }
        fileDescriptor = fd

        let newSource = Self.makeFileSystemSource(
            fileDescriptor: fd,
            queue: watchQueue,
            onEvent: { [weak self] needsReattach in
                Task { @MainActor [weak self] in
                    self?.handleFileSystemEvent(needsReattach: needsReattach)
                }
            }
        )
        source = newSource
        newSource.resume()
    }

    private nonisolated static func makeFileSystemSource(
        fileDescriptor fd: Int32,
        queue: DispatchQueue,
        onEvent: @escaping @Sendable (Bool) -> Void
    ) -> DispatchSourceFileSystemObject {
        let newSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .extend, .attrib],
            queue: queue
        )
        newSource.setEventHandler { [weak newSource] in
            guard let flags = newSource?.data else { return }
            let needsReattach = flags.contains(.delete) || flags.contains(.rename)
            onEvent(needsReattach)
        }
        newSource.setCancelHandler {
            Darwin.close(fd)
        }
        return newSource
    }

    private func handleFileSystemEvent(needsReattach: Bool) {
        guard isWatching, let url = watchedFileURL else { return }
        if needsReattach {
            pendingReattach = true
        }
        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self, !Task.isCancelled, self.isWatching else { return }
            if self.pendingReattach {
                self.pendingReattach = false
                // Atomic editors write a temp file and rename over the original path.
                self.attachFileSystemSource(to: url)
            }
            guard let data = try? Data(contentsOf: url),
                  let updatedYAML = String(data: data, encoding: .utf8) else {
                return
            }
            guard updatedYAML != self.lastObservedYAML else { return }
            guard let handler = self.onReload else { return }
            let result = await handler(updatedYAML)
            if result.succeeded {
                self.lastObservedYAML = updatedYAML
                self.reloadCount += 1
                self.lastReloadDate = .now
                self.lastStatusMessage = result.message
                self.lastStatusIsError = false
            } else {
                self.lastStatusMessage = result.message
                self.lastStatusIsError = true
            }
        }
    }

    func watchExistingFileForTesting(
        url: URL,
        initialYAML: String,
        onReload: @escaping @MainActor (String) async -> (succeeded: Bool, message: String)
    ) {
        stop()
        watchedFileURL = url
        cleanupFileURL = nil
        lastObservedYAML = initialYAML
        self.onReload = onReload
        isWatching = true
        attachFileSystemSource(to: url)
    }

    func triggerEventForTesting(needsReattach: Bool) {
        handleFileSystemEvent(needsReattach: needsReattach)
    }
}
