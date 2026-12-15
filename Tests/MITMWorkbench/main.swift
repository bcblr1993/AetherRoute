import AetherRouteKit
import Foundation

@MainActor
private func expect(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

private func makeCapture(
    id: UInt64,
    method: String = "GET",
    url: String = "https://api.example.com/v1/items",
    statusCode: UInt16 = 200,
    requestBody: String = "{\"hello\":\"world\"}",
    responseBody: String = "{\"ok\":true,\"items\":[1,2,3]}"
) -> MITMHTTPCaptureEntry {
    MITMHTTPCaptureEntry(
        id: id,
        timestampUnixMs: 1_700_000_000_000 + id,
        method: method,
        url: url,
        host: "api.example.com",
        statusCode: statusCode,
        durationMs: 12,
        requestHeaders: ["Accept": "application/json"],
        responseHeaders: ["Content-Type": "application/json"],
        requestBodyPreview: requestBody,
        responseBodyPreview: responseBody,
        appliedRules: []
    )
}

@main
struct MITMWorkbenchTestRunner {
    @MainActor
    static func main() {
        let controller = MITMWorkbenchController()
        let rule = MITMBreakpointRule(
            name: "Watch API",
            urlPattern: "https://api\\.example\\.com/v1/.*",
            method: "GET",
            phase: .response,
            isEnabled: true
        )

        // 1. Local edits persist across subsequent polls
        let initial = [makeCapture(id: 1), makeCapture(id: 2)]
        controller.ingestPolledCaptures(initial, breakpoints: [rule])
        expect(controller.pendingBreakpoints.count == 2, "Expected 2 watchpoint hits")

        guard let hit = controller.pendingBreakpoints.first(where: { $0.captureID == 2 }) else {
            expect(false, "Expected watchpoint hit for capture 2")
            return
        }
        controller.resumeBreakpoint(
            id: hit.id,
            statusCode: 201,
            headers: ["X-Local-Edit": "1"],
            body: "{\"edited\":true}"
        )

        // Next poll returns raw server captures + a new capture #3
        let nextPoll = [makeCapture(id: 1), makeCapture(id: 2), makeCapture(id: 3)]
        controller.ingestPolledCaptures(nextPoll, breakpoints: [rule])

        guard let editedCapture = controller.captures.first(where: { $0.id == 2 }) else {
            expect(false, "Capture 2 missing after poll")
            return
        }
        expect(editedCapture.statusCode == 201, "Expected edited statusCode 201 to survive poll, got \(editedCapture.statusCode)")
        expect(editedCapture.responseHeaders["X-Local-Edit"] == "1", "Expected edited headers to survive poll")
        expect(editedCapture.responseBodyPreview == "{\"edited\":true}", "Expected edited body to survive poll")

        // 2. seenBreakpointCaptureIDs stays bounded after 2,000 captures
        for batchStart in stride(from: UInt64(10), to: UInt64(2_010), by: 100) {
            let batch = (batchStart..<(batchStart + 100)).map { makeCapture(id: $0) }
            controller.ingestPolledCaptures(batch, breakpoints: [rule])
        }
        expect(
            controller.seenWatchpointCaptureCount <= MITMWorkbenchController.maxRetainedCaptures + MITMWorkbenchController.maxPendingBreakpoints,
            "seenBreakpointCaptureIDs must stay bounded, got \(controller.seenWatchpointCaptureCount)"
        )

        // 3. Pre-compiled regex cache reuses compiled rules across polls with identical rules
        let compilationsBefore = controller.regexCompilationCount
        controller.ingestPolledCaptures([makeCapture(id: 2_011)], breakpoints: [rule])
        controller.ingestPolledCaptures([makeCapture(id: 2_012)], breakpoints: [rule])
        expect(
            controller.regexCompilationCount == compilationsBefore,
            "Expected zero regex recompilations when rules are unchanged"
        )

        // 4. Memoized JSON pretty-print & lazy tree
        let pretty1 = controller.cachedPrettyJSON(captureID: 2, isRequest: false, bodyText: editedCapture.responseBodyPreview)
        let pretty2 = controller.cachedPrettyJSON(captureID: 2, isRequest: false, bodyText: editedCapture.responseBodyPreview)
        expect(pretty1 != nil && pretty1 == pretty2, "Expected cached pretty JSON to match")
        expect(controller.cachedJSONTreeCount == 0, "Tree should not be parsed until explicitly requested")
        let tree = controller.cachedJSONTree(captureID: 2, isRequest: false, bodyText: editedCapture.responseBodyPreview)
        expect(tree != nil && !(tree?.isEmpty ?? true), "Expected non-empty JSON tree on demand")
        expect(controller.cachedJSONTreeCount == 1, "Expected 1 cached JSON tree entry")

        // 5. Renaming a watchpoint rule invalidates compiled rule cache so subsequent hits carry the updated name
        let renameController = MITMWorkbenchController()
        renameController.ingestPolledCaptures([makeCapture(id: 3_001)], breakpoints: [rule])
        guard let initialHit = renameController.pendingBreakpoints.first(where: { $0.captureID == 3_001 }) else {
            expect(false, "Expected initial watchpoint hit for capture 3001")
            return
        }
        expect(initialHit.ruleName == "Watch API", "Expected initial watchpoint rule name 'Watch API'")
        var renamedRule = rule
        renamedRule.name = "Renamed Watch API"
        renameController.ingestPolledCaptures([makeCapture(id: 3_001), makeCapture(id: 3_002)], breakpoints: [renamedRule])
        guard let renamedHit = renameController.pendingBreakpoints.first(where: { $0.captureID == 3_002 }) else {
            expect(false, "Expected watchpoint hit for capture 3002 after rename")
            return
        }
        expect(
            renamedHit.ruleName == "Renamed Watch API",
            "Expected renamed watchpoint rule name 'Renamed Watch API', got '\(renamedHit.ruleName)'"
        )

        print("MITMWorkbench tests passed.")
    }
}
