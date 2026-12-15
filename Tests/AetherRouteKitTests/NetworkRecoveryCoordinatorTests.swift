import Foundation
import Testing
@testable import AetherRouteKit

/// Collects coordinator events and lets a test wait for a specific one without
/// sleeping for a fixed duration.
private final class EventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [NetworkRecoveryCoordinator.Event] = []
    private var pending:
        [(
            predicate: (NetworkRecoveryCoordinator.Event) -> Bool,
            signal: DispatchSemaphore
        )] = []

    var recorded: [NetworkRecoveryCoordinator.Event] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }

    func record(_ event: NetworkRecoveryCoordinator.Event) {
        lock.lock()
        events.append(event)
        let satisfied = pending.filter { $0.predicate(event) }
        pending.removeAll { $0.predicate(event) }
        lock.unlock()
        satisfied.forEach { $0.signal.signal() }
    }

    /// Waits for an event matching `predicate`, including ones already seen.
    @discardableResult
    func wait(
        for predicate: @escaping (NetworkRecoveryCoordinator.Event) -> Bool,
        timeout: TimeInterval = 5
    ) -> Bool {
        lock.lock()
        if events.contains(where: predicate) {
            lock.unlock()
            return true
        }
        let signal = DispatchSemaphore(value: 0)
        pending.append((predicate, signal))
        lock.unlock()
        return signal.wait(timeout: .now() + timeout) == .success
    }
}

struct NetworkRecoveryCoordinatorTests {
    @Test("a dead GLOBAL node does not fail recovery while DIRECT gets out")
    func directProbeBacksUpGlobal() {
        #expect(NetworkRecoveryHealthPolicy.probeGroups(routingMode: .direct) == ["DIRECT"])
        #expect(NetworkRecoveryHealthPolicy.probeGroups(routingMode: .rule) == ["GLOBAL", "DIRECT"])
        #expect(NetworkRecoveryHealthPolicy.probeGroups(routingMode: .global) == ["GLOBAL", "DIRECT"])

        var visited: [String] = []
        // A working node answers first; DIRECT is never asked.
        #expect(NetworkRecoveryHealthPolicy.isReachable(groups: ["GLOBAL", "DIRECT"]) { group, _ in
            visited.append(group)
            return group == "GLOBAL"
        })
        #expect(visited == ["GLOBAL"])

        // GLOBAL's node is down, DIRECT answers on its second URL: healthy.
        #expect(NetworkRecoveryHealthPolicy.isReachable(groups: ["GLOBAL", "DIRECT"]) { group, url in
            group == "DIRECT" && url == NetworkRecoveryHealthPolicy.probeURLs[1]
        })
        // Nothing answers, as after a move to an interface the engine is not bound to.
        #expect(!NetworkRecoveryHealthPolicy.isReachable(groups: ["GLOBAL", "DIRECT"]) { _, _ in
            throw CancellationError()
        })
    }

    @Test("wake pre-reset probe checks only GLOBAL primary URL in rule/global modes without DIRECT fallback, and only DIRECT primary URL in direct mode")
    func wakePreResetProbeUsesSinglePrimaryURLWithoutDirectFallback() {
        #expect(NetworkRecoveryHealthPolicy.wakePreResetProbeTimeoutMilliseconds == 1_500)
        #expect(NetworkRecoveryHealthPolicy.wakePreResetProbeGroups(routingMode: .direct) == ["DIRECT"])
        #expect(NetworkRecoveryHealthPolicy.wakePreResetProbeGroups(routingMode: .rule) == ["GLOBAL"])
        #expect(NetworkRecoveryHealthPolicy.wakePreResetProbeGroups(routingMode: .global) == ["GLOBAL"])

        // Rule mode: GLOBAL fails, DIRECT would succeed -> must return false and NEVER query DIRECT or secondary URLs.
        var ruleVisited: [(String, String)] = []
        let ruleHealthy = NetworkRecoveryHealthPolicy.isWakePreResetReachable(routingMode: .rule) { group, url in
            ruleVisited.append((group, url))
            return group == "DIRECT"
        }
        #expect(!ruleHealthy)
        #expect(ruleVisited.count == 1)
        #expect(ruleVisited.first?.0 == "GLOBAL")
        #expect(ruleVisited.first?.1 == NetworkRecoveryHealthPolicy.probeURLStrings(forTargetGroup: "GLOBAL").first)

        // Global mode: GLOBAL fails -> only 1 probe, returns false even if DIRECT would succeed.
        var globalVisited: [(String, String)] = []
        let globalHealthy = NetworkRecoveryHealthPolicy.isWakePreResetReachable(routingMode: .global) { group, url in
            globalVisited.append((group, url))
            return group == "DIRECT"
        }
        #expect(!globalHealthy)
        #expect(globalVisited.count == 1)
        #expect(globalVisited.first?.0 == "GLOBAL")
        #expect(globalVisited.first?.1 == NetworkRecoveryHealthPolicy.probeURLStrings(forTargetGroup: "GLOBAL").first)

        // Global mode: GLOBAL primary URL succeeds -> returns true in 1 probe.
        var globalOkVisited: [(String, String)] = []
        let globalOk = NetworkRecoveryHealthPolicy.isWakePreResetReachable(routingMode: .global) { group, url in
            globalOkVisited.append((group, url))
            return group == "GLOBAL"
        }
        #expect(globalOk)
        #expect(globalOkVisited.count == 1)

        // Direct mode: queries DIRECT with ONLY 1 primary URL; stops immediately on failure.
        var directVisited: [(String, String)] = []
        let directHealthy = NetworkRecoveryHealthPolicy.isWakePreResetReachable(routingMode: .direct) { group, url in
            directVisited.append((group, url))
            return false
        }
        #expect(!directHealthy)
        #expect(directVisited.count == 1)
        #expect(directVisited.first?.0 == "DIRECT")
        #expect(directVisited.first?.1 == NetworkRecoveryHealthPolicy.probeURLStrings(forTargetGroup: "DIRECT").first)

        // Direct mode: succeeds when DIRECT primary URL answers.
        var directOkVisited: [(String, String)] = []
        let directOk = NetworkRecoveryHealthPolicy.isWakePreResetReachable(routingMode: .direct) { group, url in
            directOkVisited.append((group, url))
            return group == "DIRECT" && url == NetworkRecoveryHealthPolicy.directProbeURLs.first
        }
        #expect(directOk)
        #expect(directOkVisited.count == 1)
    }

    @Test("a blocked primary endpoint falls back without resetting the provider")
    func blockedPrimaryProbeFallsBack() {
        var visited: [String] = []
        let healthy = NetworkRecoveryHealthPolicy.isReachable { url in
            visited.append(url)
            return visited.count == 2
        }
        #expect(healthy)
        #expect(visited == Array(NetworkRecoveryHealthPolicy.probeURLs.prefix(2)))
    }

    @Test("probe errors do not prevent checking other endpoints")
    func failedProbeFallsBack() {
        enum Unavailable: Error { case endpoint }
        var attempts = 0
        let healthy = NetworkRecoveryHealthPolicy.isReachable { _ in
            attempts += 1
            if attempts < 3 { throw Unavailable.endpoint }
            return true
        }
        #expect(healthy)
        #expect(attempts == 3)
    }

    @Test("probe exhaustion remains inconclusive and stops at its bounded budget")
    func allProbesUnavailable() {
        var attempts = 0
        #expect(!NetworkRecoveryHealthPolicy.isReachable { _ in
            attempts += 1
            return false
        })
        #expect(attempts == NetworkRecoveryHealthPolicy.probeURLs.count)
    }

    private static let fastDelays: [TimeInterval] = [0.01, 0.01, 0.01, 0.01]

    @Test
    func newPhysicalUplinkIsNotLostInsideCompletionDebounce() {
        let attempts = Counter()
        let recorder = EventRecorder()
        let coordinator = NetworkRecoveryCoordinator(
            delays: [0.01], debounce: 60,
            perform: { _, _ in attempts.increment() }, verify: { true },
            observer: { recorder.record($0) })
        coordinator.trigger(reason: "ethernet")
        #expect(recorder.wait(for: {
            if case .recovered(reason: "ethernet", attempt: 0) = $0 { return true }
            return false
        }))
        coordinator.trigger(reason: "wifi", supersedes: true)
        #expect(recorder.wait(for: {
            if case .recovered(reason: "wifi", attempt: 0) = $0 { return true }
            return false
        }))
        #expect(attempts.value == 2)
    }

    @Test
    func newPhysicalUplinkSupersedesLongBackoff() {
        let recorder = EventRecorder()
        let coordinator = NetworkRecoveryCoordinator(
            delays: [0.01, 60],
            perform: { _, _ in }, verify: { false },
            observer: { recorder.record($0) })
        coordinator.trigger(reason: "offline")
        #expect(recorder.wait(for: {
            if case .attemptFailed(reason: "offline", attempt: 0) = $0 { return true }
            return false
        }))
        coordinator.trigger(reason: "wifi", supersedes: true)
        #expect(recorder.wait(for: {
            if case .attemptFailed(reason: "wifi", attempt: 0) = $0 { return true }
            return false
        }))
        coordinator.cancel()
    }

    /// The whole point of the health check: a network that is already back must
    /// cost exactly one attempt, not the full schedule.
    @Test
    func recoveryStopsAtTheFirstHealthyAttempt() {
        let attempts = Counter()
        let recorder = EventRecorder()
        let coordinator = NetworkRecoveryCoordinator(
            delays: Self.fastDelays,
            perform: { _, _ in attempts.increment() },
            verify: { true },
            observer: { recorder.record($0) }
        )

        coordinator.trigger(reason: "wake")

        #expect(recorder.wait(for: { if case .recovered = $0 { return true }; return false }))
        #expect(attempts.value == 1)
    }

    /// A link that needs several seconds to come up is the reported failure:
    /// the old code gave up after two fixed attempts. Recovery must keep going
    /// until the health check passes.
    @Test
    func recoveryRetriesUntilTheDataPathComesBack() {
        let attempts = Counter()
        let recorder = EventRecorder()
        let healthyAfter = 3
        let coordinator = NetworkRecoveryCoordinator(
            delays: Self.fastDelays,
            perform: { _, _ in attempts.increment() },
            verify: { attempts.value >= healthyAfter },
            observer: { recorder.record($0) }
        )

        coordinator.trigger(reason: "wake")

        #expect(recorder.wait(for: {
            if case let .recovered(_, attempt) = $0 { return attempt == healthyAfter - 1 }
            return false
        }))
        #expect(attempts.value == healthyAfter)
    }

    /// A host that never comes back must stop rather than retry forever, and it
    /// must say so, because that is the case worth a log line.
    @Test
    func recoveryReportsExhaustionWhenTheDataPathNeverReturns() {
        let attempts = Counter()
        let recorder = EventRecorder()
        let coordinator = NetworkRecoveryCoordinator(
            delays: Self.fastDelays,
            perform: { _, _ in attempts.increment() },
            verify: { false },
            observer: { recorder.record($0) }
        )

        coordinator.trigger(reason: "wake")

        #expect(recorder.wait(for: { if case .exhausted = $0 { return true }; return false }))
        #expect(attempts.value == Self.fastDelays.count)
    }

    /// The host emits sleep and wake through several independent notifications.
    /// On a live machine that produced four resets and four route reinstalls
    /// inside six seconds; overlapping triggers must collapse into one run.
    @Test
    func overlappingTriggersCollapseIntoOneRun() {
        let starts = Counter()
        let recorder = EventRecorder()
        let coordinator = NetworkRecoveryCoordinator(
            delays: [0.05],
            debounce: 5,
            perform: { _, _ in },
            verify: { true },
            observer: { event in
                if case .started = event { starts.increment() }
                recorder.record(event)
            }
        )

        for reason in ["wake", "screensDidWake", "screenIsUnlocked", "pathChanged"] {
            coordinator.trigger(reason: reason)
        }

        #expect(recorder.wait(for: { if case .recovered = $0 { return true }; return false }))
        #expect(starts.value == 1)
        #expect(recorder.recorded.filter {
            if case .coalesced = $0 { return true }
            return false
        }.count == 3)
    }

    /// Reinstalling the tunnel's settings makes its interface disappear and
    /// reappear, so a finished run is immediately followed by the triggers it
    /// caused itself. Measured on a VM, one genuine recovery set off three more
    /// rounds of resets off that echo.
    @Test
    func triggersArrivingJustAfterARunAreSwallowed() {
        let starts = Counter()
        let recorder = EventRecorder()
        let coordinator = NetworkRecoveryCoordinator(
            delays: [0.01],
            debounce: 5,
            perform: { _, _ in },
            verify: { true },
            observer: { event in
                if case .started = event { starts.increment() }
                recorder.record(event)
            }
        )

        coordinator.trigger(reason: "wake")
        #expect(recorder.wait(for: { if case .recovered = $0 { return true }; return false }))
        // The echo: a path change reported because recovery reinstalled routes.
        coordinator.trigger(reason: "pathChanged")
        coordinator.waitForQuiescence()

        #expect(starts.value == 1)
    }

    /// A cancel is a suspend or a stop. The wake that follows must be able to
    /// start immediately instead of being swallowed as a duplicate trigger.
    @Test
    func cancelClearsTheDebounceSoTheNextWakeIsHonoured() {
        let starts = Counter()
        let recorder = EventRecorder()
        let coordinator = NetworkRecoveryCoordinator(
            delays: [10],
            debounce: 60,
            perform: { _, _ in },
            verify: { true },
            observer: { event in
                if case .started = event { starts.increment() }
                recorder.record(event)
            }
        )

        coordinator.trigger(reason: "wake")
        #expect(recorder.wait(for: { if case .started = $0 { return true }; return false }))
        coordinator.cancel(reason: "sleep")
        #expect(recorder.wait(for: { if case .cancelled = $0 { return true }; return false }))
        coordinator.trigger(reason: "wake")

        coordinator.waitForQuiescence()
        #expect(starts.value == 2)
    }

    /// A queued attempt must not outlive the provider that scheduled it.
    @Test
    func cancelStopsAScheduledAttemptFromRunning() {
        let attempts = Counter()
        let coordinator = NetworkRecoveryCoordinator(
            delays: [0.2],
            perform: { _, _ in attempts.increment() },
            verify: { false }
        )

        coordinator.trigger(reason: "wake")
        coordinator.cancel(reason: "stopTunnel")
        Thread.sleep(forTimeInterval: 0.4)

        #expect(attempts.value == 0)
    }

    @Test("cancel during an in-flight verify immediately invalidates the run and prevents stale completion")
    func cancelDuringInFlightVerifyInvalidatesStaleCompletion() {
        let verifyStarted = DispatchSemaphore(value: 0)
        let releaseVerify = DispatchSemaphore(value: 0)
        let recorder = EventRecorder()
        let coordinator = NetworkRecoveryCoordinator(
            delays: [0.01, 0.01],
            perform: { _, _ in },
            verify: {
                verifyStarted.signal()
                _ = releaseVerify.wait(timeout: .now() + 5)
                return true
            },
            observer: { recorder.record($0) }
        )

        coordinator.trigger(reason: "wake")
        #expect(verifyStarted.wait(timeout: .now() + 2) == .success)

        // Cancel while verify() is blocked on the coordinator queue.
        coordinator.cancel(reason: "sleep")
        releaseVerify.signal()
        coordinator.waitForQuiescence()

        let hasCancelled = recorder.recorded.contains {
            if case .cancelled(reason: "sleep") = $0 { return true }
            return false
        }
        let hasStaleRecovered = recorder.recorded.contains {
            if case .recovered(reason: "wake", _) = $0 { return true }
            return false
        }
        #expect(hasCancelled, "Cancel during in-flight verify must emit .cancelled(reason: \"sleep\")")
        #expect(!hasStaleRecovered, "Cancelled in-flight verify must not emit stale .recovered")
    }

    @Test("appMessage coalesces into active or recent wake instead of superseding it, but still supersedes stale non-wake backoff")
    func appMessageCoalescesIntoActiveOrRecentWakeButSupersedesStaleNonWakeBackoff() {
        let recorder = EventRecorder()
        let starts = Counter()
        let coordinator = NetworkRecoveryCoordinator(
            delays: [0.05, 60],
            debounce: 5,
            perform: { _, _ in },
            verify: { true },
            observer: { event in
                if case .started = event { starts.increment() }
                recorder.record(event)
            }
        )

        coordinator.trigger(reason: "wake")
        // App also sends resetNetwork (appMessage) right after wake: must coalesce, not restart wake.
        coordinator.trigger(reason: "appMessage", supersedes: true)
        #expect(recorder.wait(for: {
            if case .recovered(reason: "wake", attempt: 0) = $0 { return true }
            return false
        }))
        // Another appMessage arriving inside the debounce window right after wake recovered must also coalesce.
        coordinator.trigger(reason: "appMessage", supersedes: true)
        coordinator.waitForQuiescence()
        #expect(starts.value == 1)

        // Likewise, if physicalLinkChanged starts attempt 0 on wake (when NEProvider.wake() never fires),
        // appMessage arriving during attempt 0 or right after it recovers must coalesce.
        let linkRecorder = EventRecorder()
        let linkStarts = Counter()
        let linkCoordinator = NetworkRecoveryCoordinator(
            delays: [0.05, 60],
            debounce: 5,
            perform: { _, _ in },
            verify: { true },
            observer: { event in
                if case .started = event { linkStarts.increment() }
                linkRecorder.record(event)
            }
        )
        linkCoordinator.trigger(reason: "physicalLinkChanged", supersedes: true)
        linkCoordinator.trigger(reason: "appMessage", supersedes: true)
        #expect(linkRecorder.wait(for: {
            if case .recovered(reason: "physicalLinkChanged", attempt: 0) = $0 { return true }
            return false
        }))
        linkCoordinator.trigger(reason: "appMessage", supersedes: true)
        linkCoordinator.waitForQuiescence()
        #expect(linkStarts.value == 1)

        // However, if a non-wake backoff ("offline") is stuck on a 60s delay and NEProvider.wake() never fired,
        // appMessage with supersedes: true must still supersede it immediately.
        let offlineRecorder = EventRecorder()
        let offlineCoordinator = NetworkRecoveryCoordinator(
            delays: [0.01, 60],
            debounce: 5,
            perform: { _, _ in },
            verify: { false },
            observer: { offlineRecorder.record($0) }
        )
        offlineCoordinator.trigger(reason: "offline")
        #expect(offlineRecorder.wait(for: {
            if case .attemptFailed(reason: "offline", attempt: 0) = $0 { return true }
            return false
        }))
        offlineCoordinator.trigger(reason: "appMessage", supersedes: true)
        #expect(offlineRecorder.wait(for: {
            if case .attemptFailed(reason: "appMessage", attempt: 0) = $0 { return true }
            return false
        }))
        offlineCoordinator.cancel()
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }
}
