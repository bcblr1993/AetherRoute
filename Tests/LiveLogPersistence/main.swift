import AetherRouteKit
import Foundation

enum AppLocalization {
    static func string(_ key: String) -> String { key }
}

@MainActor
final class TunnelManager {
    var loadHandler: () async -> [DiagnosticLogLine] = { [] }

    func liveLogBatch(after cursor: LiveLogCursor) async -> LiveLogBatch {
        LiveLogBatch(lines: await loadHandler(), cursor: cursor, source: .live)
    }
}

@main
struct LiveLogPersistenceTests {
    static func fail(_ message: String) -> Never {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }

    static func expect(_ condition: Bool, _ message: String) {
        if !condition { fail(message) }
    }

    @MainActor
    static func main() async {
        expect(LogSummary.text("stage=aggregate flows=10 sessionsFailed=2") == "Flows 10 · Failed 2", "aggregate summary")
        expect(LogSummary.text("stage=connectionReadiness success") == "Connection ready", "ready summary")
        expect(LogSummary.text("stage=connectionReadiness failed") != "Connection ready", "failed readiness")
        expect(LogSummary.text("unrecognized") == "unrecognized", "unknown events retain detail")
        var cursor = LiveLogCursor()
        let prefix = String(repeating: "a", count: 550) + "\n"
        expect(cursor.consume(prefix, process: "app") == prefix, "initial snapshot")
        expect(cursor.consume(prefix, process: "app").isEmpty, "unchanged")
        expect(cursor.consume(String(prefix.suffix(520)) + "new\n", process: "app") == "new\n", "incremental overlap")
        expect(cursor.consume(prefix, process: "tunnel") == prefix, "independent sources")
        expect(!cursor.canResume("rotated\n", process: "app"), "missed marker needs full read")
        expect(cursor.consume("rotated\n", process: "app") == "rotated\n", "rotation")
        // 1. LiveLogStore pauses polling when window is hidden/occluded and resumes when visible
        do {
            let tunnel = TunnelManager()
            var pollCount = 0
            tunnel.loadHandler = {
                pollCount += 1
                return [
                    DiagnosticLogLine(
                        id: pollCount,
                        process: "app",
                        timestamp: "2026-12-13T04:00:0\(pollCount % 10)Z",
                        kind: .lifecycle,
                        category: "lifecycle",
                        message: "tick-\(pollCount)"
                    )
                ]
            }

            let store = LiveLogStore(settleDelay: .milliseconds(10), pollInterval: .milliseconds(30))
            store.activate(tunnel: tunnel, isWindowVisible: false)
            try? await Task.sleep(for: .milliseconds(120))
            expect(pollCount == 0, "Expected 0 polls while window is hidden, got \(pollCount)")

            store.setWindowVisible(true)
            try? await Task.sleep(for: .milliseconds(120))
            let countWhileVisible = pollCount
            expect(countWhileVisible >= 1, "Expected polling to run after window becomes visible, got \(countWhileVisible)")

            store.setWindowVisible(false)
            try? await Task.sleep(for: .milliseconds(40))
            let countAfterHide = pollCount
            try? await Task.sleep(for: .milliseconds(120))
            expect(pollCount == countAfterHide, "Expected polling to stay paused after hiding window (was \(countAfterHide), now \(pollCount))")

            store.deactivate()
        }

        // 2. LiveLogStore O(1) dedup eviction & cached filteredEntries accuracy
        do {
            let tunnel = TunnelManager()
            let store = LiveLogStore()
            var batch: [DiagnosticLogLine] = []
            for idx in 0..<4_100 {
                batch.append(
                    DiagnosticLogLine(
                        id: idx,
                        process: "transparent-proxy",
                        timestamp: "2026-12-13T04:01:00Z",
                        kind: idx.isMultiple(of: 5) ? .error : .lifecycle,
                        category: idx.isMultiple(of: 2) ? "flow" : "dns",
                        message: "event-\(idx)"
                    )
                )
            }
            tunnel.loadHandler = { batch }
            store.activate(tunnel: tunnel, isWindowVisible: false)
            await store.refreshNow()
            expect(store.entries.count == LiveLogRingBuffer.defaultCapacity, "Expected ring buffer capacity \(LiveLogRingBuffer.defaultCapacity), got \(store.entries.count)")
            expect(store.filteredEntries.count == store.entries.count, "Unfiltered entries should match total entries")

            let originalID = store.entries.last?.id
            await store.refreshNow()
            expect(store.entries.last?.id == originalID, "Unchanged 4100-line snapshot must not churn IDs or replay")
            let snapshot = batch
            tunnel.loadHandler = { [snapshot[4099]] }
            await store.refreshNow()
            tunnel.loadHandler = { snapshot }
            await store.refreshNow()
            expect(store.entries.last?.id == originalID, "Overlapping cache after delta must not replay")
            store.selectedLevel = .error
            expect(store.isFiltering, "Copy must wait for current filter")
            await store.waitForFilter()
            expect(!store.isFiltering, "Filter complete")
            expect(store.filteredEntries.allSatisfy { $0.level == .error }, "Level filter should only include errors")
            expect(!store.filteredEntries.isEmpty, "Expected non-empty error filter results")

            store.selectedModule = "transparent-proxy/dns"
            await store.waitForFilter()
            expect(store.filteredEntries.allSatisfy { $0.module == "transparent-proxy/dns" && $0.level == .error }, "Module+level filter mismatch")

            store.searchText = "event-409"
            await store.waitForFilter()
            expect(store.filteredEntries.allSatisfy { $0.message.contains("event-409") }, "Search filter mismatch")

            store.searchText = "no-match"
            store.searchText = "event-409"
            await store.waitForFilter()
            expect(!store.filteredEntries.isEmpty, "A cancelled search cannot replace latest results")
            store.clear()
            expect(store.entries.isEmpty && store.filteredEntries.isEmpty, "Clear should empty both entries and filteredEntries")
            await store.refreshNow()
            expect(store.entries.isEmpty, "Cleared snapshot must not replay")
            store.deactivate()
        }

        // 3. ExtensionDiagnosticLogDiskCache: dedup identical (process, text), 30s throttle, force flush, URL resolved once
        do {
            final class Counter: @unchecked Sendable {
                private let lock = NSLock()
                private var value = 0
                func increment() { lock.withLock { value += 1 } }
                var count: Int { lock.withLock { value } }
            }

            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("aether-diag-log-cache-test-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let targetURL = tempDir.appendingPathComponent("extension-last-diagnostic.log")

            let urlResolveCounter = Counter()
            let diskWriteCounter = Counter()
            let cache = ExtensionDiagnosticLogDiskCache(
                minimumWriteInterval: 30,
                urlProvider: {
                    urlResolveCounter.increment()
                    return targetURL
                },
                writeHandler: { url, process, text, maxBytes in
                    diskWriteCounter.increment()
                    ExtensionDiagnosticLogDiskCache.writePayloadToDisk(
                        url: url,
                        process: process,
                        text: text,
                        maximumBytes: maxBytes
                    )
                }
            )

            let t0 = Date(timeIntervalSince1970: 1_000)
            let wrote1 = cache.record(process: "transparent-proxy", text: "line-1", maximumBytes: 4096, now: t0, force: false)
            expect(wrote1 && diskWriteCounter.count == 1, "Initial snapshot should write once (got wrote=\(wrote1), count=\(diskWriteCounter.count))")

            let wroteDup = cache.record(process: "transparent-proxy", text: "line-1", maximumBytes: 4096, now: t0.addingTimeInterval(60), force: false)
            expect(!wroteDup && diskWriteCounter.count == 1, "Identical snapshot must not rewrite disk (count=\(diskWriteCounter.count))")

            let wroteThrottled = cache.record(process: "transparent-proxy", text: "line-1\nline-2", maximumBytes: 4096, now: t0.addingTimeInterval(1), force: false)
            expect(!wroteThrottled && diskWriteCounter.count == 1, "Changed snapshot within 30s must be throttled (count=\(diskWriteCounter.count))")
            expect(cache.latestSnapshot?.text == "line-1\nline-2", "In-memory cache must hold latest snapshot even while disk write throttled")

            for step in 2...20 {
                _ = cache.record(
                    process: "transparent-proxy",
                    text: "line-1\nline-\(step)",
                    maximumBytes: 4096,
                    now: t0.addingTimeInterval(Double(step)),
                    force: false
                )
            }
            expect(diskWriteCounter.count == 1, "Rapid polls within 30s must not amplify disk writes (count=\(diskWriteCounter.count))")

            let wroteAfterInterval = cache.record(
                process: "transparent-proxy",
                text: "line-1\nline-31",
                maximumBytes: 4096,
                now: t0.addingTimeInterval(31),
                force: false
            )
            expect(wroteAfterInterval && diskWriteCounter.count == 2, "Snapshot after 30s interval should persist (count=\(diskWriteCounter.count))")

            _ = cache.record(
                process: "transparent-proxy",
                text: "line-1\nline-final",
                maximumBytes: 4096,
                now: t0.addingTimeInterval(32),
                force: false
            )
            expect(diskWriteCounter.count == 2, "Expected throttled write before force flush")
            let flushed = cache.flushIfNeeded(maximumBytes: 4096, now: t0.addingTimeInterval(33), force: true)
            expect(flushed && diskWriteCounter.count == 3, "Force flush must write pending snapshot immediately (count=\(diskWriteCounter.count))")

            let flushedAgain = cache.flushIfNeeded(maximumBytes: 4096, now: t0.addingTimeInterval(34), force: true)
            expect(!flushedAgain && diskWriteCounter.count == 3, "Force flush with clean snapshot must be a no-op")

            expect(urlResolveCounter.count == 1, "Expected container URL provider to be cached (resolved once), got \(urlResolveCounter.count)")

            let loaded = cache.loadFromDisk(maximumBytes: 4096)
            expect(loaded?.process == "transparent-proxy" && loaded?.text == "line-1\nline-final", "Disk payload mismatch: \(String(describing: loaded))")
        }

        // 4. Multi-byte UTF-8 truncation boundary (P3-10): slicing >maximumBytes Chinese log must never corrupt UTF-8
        do {
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("aether-diag-utf8-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: tempDir) }
            let cacheFile = tempDir.appendingPathComponent("utf8-cache.log")
            let cache = ExtensionDiagnosticLogDiskCache(
                minimumWriteInterval: 0,
                urlProvider: { cacheFile }
            )
            // 40 copies of 3-byte Chinese character "中" = 120 UTF-8 bytes.
            // Suffix(100) lands at byte offset 20 (20 % 3 == 2 -> continuation byte 0xAD),
            // which previously caused String(data:encoding:.utf8) to return nil.
            let chineseLog = String(repeating: "中", count: 40)
            let wrote = cache.record(
                process: "tunnel",
                text: chineseLog,
                maximumBytes: 100,
                now: Date(timeIntervalSince1970: 2_000),
                force: true
            )
            expect(wrote, "Expected UTF-8 truncation write to succeed")
            let loaded = cache.loadFromDisk(maximumBytes: 100)
            expect(loaded != nil, "loadFromDisk must return valid UTF-8 after mid-codepoint truncation")
            if let loaded {
                expect(loaded.process == "tunnel", "Unexpected process after UTF-8 truncation: \(loaded.process)")
                let allIntact = loaded.text.allSatisfy { $0 == "中" }
                expect(allIntact && loaded.text.count >= 32,
                       "Expected intact Chinese characters after UTF-8 boundary advance, got count=\(loaded.text.count)")
            }
        }

        print("LiveLogPersistenceTests passed!")
    }
}
