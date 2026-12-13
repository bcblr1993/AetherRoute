import AppKit
import Darwin
import Foundation

enum AppLocalization {
    static func string(_ key: String) -> String { key }
}

@main
struct ExternalProfileFileWatcherTests {
    static func fail(_ message: String) -> Never {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }

    static func expect(_ condition: Bool, _ message: String) {
        if !condition { fail(message) }
    }

    @MainActor
    static func main() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("aether-ext-watcher-test-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let targetURL = tempDir.appendingPathComponent("profile.yaml")
        try! "proxies: []\n# v0\n".write(to: targetURL, atomically: true, encoding: .utf8)

        let watcher = ExternalProfileFileWatcher()
        var observedPayloads: [String] = []
        watcher.watchExistingFileForTesting(url: targetURL, initialYAML: "proxies: []\n# v0\n") { updated in
            observedPayloads.append(updated)
            return (true, "ok")
        }

        // Simulate an atomic save: write to temp file, rename over targetURL (emits .rename/.delete -> needsReattach = true),
        // followed IMMEDIATELY by a non-reattach event (e.g. .attrib) within the 300ms debounce window.
        let stage1 = tempDir.appendingPathComponent("stage1.yaml")
        try! "proxies: []\n# v1\n".write(to: stage1, atomically: true, encoding: .utf8)
        let rc1 = rename(stage1.path, targetURL.path)
        expect(rc1 == 0, "rename 1 failed")

        // Trigger an immediate follow-up event with needsReattach == false inside debounce window
        watcher.triggerEventForTesting(needsReattach: true)
        try? await Task.sleep(for: .milliseconds(20))
        watcher.triggerEventForTesting(needsReattach: false)

        // Wait for debounce window (300ms) + settle
        try? await Task.sleep(for: .milliseconds(500))
        expect(observedPayloads.last == "proxies: []\n# v1\n", "Expected v1 reload, got \(observedPayloads)")

        // Now perform a SECOND save directly to the new inode (in-place write) —
        // if pendingReattach was lost when the second event cancelled the first debounceTask,
        // the DispatchSource is still watching the unlinked old inode and this write will NEVER fire!
        try! "proxies: []\n# v2\n".write(to: targetURL, atomically: false, encoding: .utf8)
        try? await Task.sleep(for: .milliseconds(600))
        expect(
            observedPayloads.last == "proxies: []\n# v2\n",
            "Expected v2 reload on replacement inode after debounced atomic save, got \(observedPayloads)"
        )

        watcher.stop()
        print("ExternalProfileFileWatcherTests passed!")
    }
}
