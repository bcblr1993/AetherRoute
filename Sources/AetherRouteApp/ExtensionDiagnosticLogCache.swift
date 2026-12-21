import Foundation

/// Caches the extension diagnostic log snapshot in memory and throttles disk
/// persistence so high-frequency log polling cannot amplify SSD writes or
/// repeatedly invoke `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)`.
final class ExtensionDiagnosticLogDiskCache: @unchecked Sendable {
    struct Snapshot: Equatable, Sendable {
        let process: String
        let text: String
    }

    typealias WriteHandler = @Sendable (URL, String, String, Int) -> Void

    private let lock = NSLock()
    private let minimumWriteInterval: TimeInterval
    private let urlProvider: @Sendable () -> URL?
    private let writeHandler: WriteHandler

    private var hasResolvedURL = false
    private var cachedURL: URL?
    private var lastStored: Snapshot?
    private var lastPersisted: Snapshot?
    private var lastDiskWriteAt: Date?

    init(
        minimumWriteInterval: TimeInterval = 30,
        urlProvider: @escaping @Sendable () -> URL?,
        writeHandler: @escaping WriteHandler = ExtensionDiagnosticLogDiskCache.writePayloadToDisk
    ) {
        self.minimumWriteInterval = max(0, minimumWriteInterval)
        self.urlProvider = urlProvider
        self.writeHandler = writeHandler
    }

    var latestSnapshot: Snapshot? {
        lock.withLock { lastStored }
    }

    private func resolvedURLUnlocked() -> URL? {
        if !hasResolvedURL {
            cachedURL = urlProvider()
            hasResolvedURL = true
        }
        return cachedURL
    }

    /// Updates the in-memory snapshot and persists to disk only when the
    /// snapshot actually changed AND either `force == true` or at least
    /// `minimumWriteInterval` has elapsed since the previous disk write.
    /// Returns `true` if a disk write was executed.
    @discardableResult
    func record(
        process: String,
        text: String,
        maximumBytes: Int,
        now: Date = .now,
        force: Bool = false
    ) -> Bool {
        let candidate = Snapshot(process: process, text: text)
        let writeTarget: (URL, Snapshot)? = lock.withLock {
            if lastStored == candidate {
                // Already in memory; only flush if forced and not yet persisted.
                guard force, lastPersisted != candidate, let url = resolvedURLUnlocked() else {
                    return nil
                }
                lastPersisted = candidate
                lastDiskWriteAt = now
                return (url, candidate)
            }
            lastStored = candidate

            let intervalElapsed: Bool
            if let lastDiskWriteAt {
                intervalElapsed = now.timeIntervalSince(lastDiskWriteAt) >= minimumWriteInterval
            } else {
                intervalElapsed = true
            }
            guard force || intervalElapsed, let url = resolvedURLUnlocked() else {
                return nil
            }
            lastPersisted = candidate
            lastDiskWriteAt = now
            return (url, candidate)
        }

        guard let (url, snapshot) = writeTarget else { return false }
        writeHandler(url, snapshot.process, snapshot.text, maximumBytes)
        return true
    }

    /// Flushes any unpersisted in-memory snapshot to disk (for example on
    /// disconnect or application termination). Returns `true` if a disk write
    /// was executed.
    @discardableResult
    func flushIfNeeded(
        maximumBytes: Int,
        now: Date = .now,
        force: Bool = true
    ) -> Bool {
        let writeTarget: (URL, Snapshot)? = lock.withLock {
            guard let stored = lastStored, lastPersisted != stored else {
                return nil
            }
            if !force, let lastDiskWriteAt,
               now.timeIntervalSince(lastDiskWriteAt) < minimumWriteInterval {
                return nil
            }
            guard let url = resolvedURLUnlocked() else { return nil }
            lastPersisted = stored
            lastDiskWriteAt = now
            return (url, stored)
        }
        guard let (url, snapshot) = writeTarget else { return false }
        writeHandler(url, snapshot.process, snapshot.text, maximumBytes)
        return true
    }

    func loadFromDisk(maximumBytes: Int) -> Snapshot? {
        let url: URL? = lock.withLock { resolvedURLUnlocked() }
        guard let url,
              let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
              let content = String(data: Self.validUTF8Suffix(of: data, maximumBytes: maximumBytes + 128), encoding: .utf8),
              let firstNewline = content.firstIndex(of: "\n") else {
            return nil
        }
        let header = content[..<firstNewline]
        let prefix = "# process="
        guard header.hasPrefix(prefix) else { return nil }
        let process = String(header.dropFirst(prefix.count))
        guard process == "tunnel" || process == "transparent-proxy" else { return nil }
        let body = String(content[content.index(after: firstNewline)...])
        guard !body.isEmpty else { return nil }
        return Snapshot(process: process, text: body)
    }

    @Sendable static func writePayloadToDisk(
        url: URL,
        process: String,
        text: String,
        maximumBytes: Int
    ) {
        let directory = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let utf8 = Self.validUTF8Suffix(of: Data(text.utf8), maximumBytes: maximumBytes)
        var payload = Data("# process=\(process)\n".utf8)
        payload.append(utf8)
        try? payload.write(to: url, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        var resourceURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? resourceURL.setResourceValues(values)
    }

    /// Returns the trailing `maximumBytes` of `data`, advancing past up to 3
    /// leading UTF-8 continuation bytes (`10xxxxxx`, `0x80...0xBF`) so slicing a
    /// multi-byte UTF-8 sequence never yields invalid UTF-8.
    static func validUTF8Suffix(of data: Data, maximumBytes: Int) -> Data {
        guard maximumBytes > 0 else { return Data() }
        guard data.count > maximumBytes else { return data }
        var slice = data.suffix(maximumBytes)
        var skipped = 0
        while skipped < 3, let first = slice.first, (first & 0xC0) == 0x80 {
            slice = slice.dropFirst()
            skipped += 1
        }
        return Data(slice)
    }
}
