import AetherRouteKit
import Foundation

private func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct ShellTelemetryCoalescingTests {
    @MainActor
    static func main() {
        testImmediateWhenIdle()
        testCoalescesDuringTransitionAndFlushesLatestOnce()
        testReentrancyGuardRapidBackToBackTransitions()
        print("Shell telemetry coalescing unit tests passed.")
    }

    @MainActor
    private static func testImmediateWhenIdle() {
        let coalescer = SectionTransitionCoalescer()
        require(!coalescer.isTransitionInFlight, "new coalescer should start idle")

        var calls: [Int] = []
        coalescer.deferAction(key: "telemetry") { calls.append(1) }
        coalescer.deferAction(key: "telemetry") { calls.append(2) }
        require(calls == [1, 2], "idle coalescer should execute actions immediately")
    }

    @MainActor
    private static func testCoalescesDuringTransitionAndFlushesLatestOnce() {
        var scheduledFlush: (@MainActor () -> Void)?
        let coalescer = SectionTransitionCoalescer { completion in
            scheduledFlush = completion
        }

        coalescer.beginTransition()
        require(coalescer.isTransitionInFlight, "transition should be marked in flight")

        var delivered: [String] = []
        coalescer.deferAction(key: "telemetry") { delivered.append("tick-1") }
        coalescer.deferAction(key: "table.connections") { delivered.append("rows-1") }
        coalescer.deferAction(key: "telemetry") { delivered.append("tick-2") }
        coalescer.deferAction(key: "table.connections") { delivered.append("rows-2") }
        coalescer.deferAction(key: "telemetry") { delivered.append("tick-3") }

        require(delivered.isEmpty, "actions must not run synchronously during an active section transition")
        require(scheduledFlush != nil, "beginTransition must schedule a settle callback")

        scheduledFlush?()
        require(!coalescer.isTransitionInFlight, "coalescer should become idle after settle")
        require(
            delivered == ["tick-3", "rows-2"],
            "coalescer must flush only the latest action per key in first-seen order, got \(delivered)"
        )
    }

    @MainActor
    private static func testReentrancyGuardRapidBackToBackTransitions() {
        var callbacks: [@MainActor () -> Void] = []
        let coalescer = SectionTransitionCoalescer { completion in
            callbacks.append(completion)
        }

        coalescer.beginTransition()
        var ran = 0
        coalescer.deferAction(key: "telemetry") { ran += 1 }

        // A second rapid switch supersedes the first before the first settles.
        coalescer.beginTransition()
        coalescer.deferAction(key: "telemetry") { ran += 10 }

        require(callbacks.count == 2, "each beginTransition should register a settle callback")
        // Stale first settle callback must NOT flush early while second transition is still in flight.
        callbacks[0]()
        require(coalescer.isTransitionInFlight, "stale settle callback must not end newer transition")
        require(ran == 0, "stale settle callback must not flush deferred actions early")

        // Second settle callback completes the transition and flushes latest action once.
        callbacks[1]()
        require(!coalescer.isTransitionInFlight, "latest settle callback must end transition")
        require(ran == 10, "expected only the latest coalesced action to run, got \(ran)")
    }
}
