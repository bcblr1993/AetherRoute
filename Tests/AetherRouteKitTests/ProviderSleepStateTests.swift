import Foundation
import Testing
@testable import AetherRouteKit

/// Collects coordinator events so async recovery tests wait deterministically.
private final class SleepWakeEventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [NetworkRecoveryCoordinator.Event] = []
    private var pending:
        [(
            predicate: (NetworkRecoveryCoordinator.Event) -> Bool,
            signal: DispatchSemaphore
        )] = []

    func record(_ event: NetworkRecoveryCoordinator.Event) {
        lock.lock()
        events.append(event)
        let satisfied = pending.filter { $0.predicate(event) }
        pending.removeAll { $0.predicate(event) }
        lock.unlock()
        satisfied.forEach { $0.signal.signal() }
    }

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

/// Minimal harness exercising the exact `ProviderSleepState` +
/// `NetworkRecoveryCoordinator` + `UplinkResetLedger` interactions used by
/// both `PacketTunnelProvider` and `TransparentProxyProvider`.
private final class SimulatedProviderSleepRecovery: @unchecked Sendable {
    let lock = NSLock()
    var sleepState = ProviderSleepState()
    var resetLedger = UplinkResetLedger(wakeDeduplicationCooldown: 5.0)
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    var currentUplink: (UInt32, String) = (14, "en0:14|192.168.1.10")
    var preResetProbeHealthy = false
    var coreResetCount = 0
    var performedRecoveryCount = 0
    var acceptedPathChangeCount = 0
    let recorder = SleepWakeEventRecorder()
    var coordinator: NetworkRecoveryCoordinator!

    init(delays: [TimeInterval] = [0.005, 0.005, 0.005]) {
        coordinator = NetworkRecoveryCoordinator(
            delays: delays,
            debounce: 0.01,
            perform: { [weak self] reason, _ in
                self?.performRecovery(reason: reason)
            },
            verify: { [weak self] in
                self?.verifyHealth() ?? false
            },
            observer: { [weak self] event in
                if case let .started(reason) = event {
                    self?.lock.withLock {
                        self?.resetLedger.runStarted(reason: reason, preserveWakeRecord: true)
                    }
                }
                self?.recorder.record(event)
            }
        )
    }

    func start() {
        lock.withLock {
            sleepState.markStarted()
            resetLedger.resetCompleted(
                interfaceIndex: currentUplink.0,
                signature: currentUplink.1,
                at: now
            )
        }
    }

    func stop() {
        lock.withLock {
            sleepState.markStopping()
            coordinator.cancel(reason: "stop")
        }
    }

    func sleep() {
        lock.withLock {
            sleepState.markSleeping()
            coordinator.cancel(reason: "sleep")
        }
    }

    @discardableResult
    func wake() -> ProviderSleepState.WakeTransition {
        lock.withLock {
            let transition = sleepState.markWoken()
            if transition.shouldTriggerRecovery {
                coordinator.trigger(reason: "wake", supersedes: true)
            }
            return transition
        }
    }

    @discardableResult
    func handleResetNetwork() -> ProviderSleepState.WakeTransition {
        lock.withLock {
            let transition = sleepState.wakeForResetNetwork()
            if transition.shouldTriggerRecovery {
                coordinator.trigger(reason: "appMessage", supersedes: true)
            }
            return transition
        }
    }

    @discardableResult
    func receivePhysicalPathChange(newUplink: (UInt32, String)) -> Bool {
        lock.withLock {
            guard !sleepState.suppressesRecovery else { return false }
            currentUplink = newUplink
            acceptedPathChangeCount += 1
            coordinator.trigger(reason: "physicalLinkChanged", supersedes: true)
            return true
        }
    }

    private func performRecovery(reason: String) {
        let shouldRun = lock.withLock { !sleepState.suppressesRecovery }
        guard shouldRun else { return }

        lock.withLock {
            performedRecoveryCount += 1
            let action = resetLedger.resetAction(
                reason: reason,
                interfaceIndex: currentUplink.0,
                signature: currentUplink.1,
                at: now
            )
            switch action {
            case .skip:
                break
            case .probeFirst:
                if preResetProbeHealthy {
                    resetLedger.recordHealthyProbe(at: now)
                } else {
                    resetLedger.invalidate()
                    coreResetCount += 1
                    resetLedger.resetCompleted(
                        interfaceIndex: currentUplink.0,
                        signature: currentUplink.1,
                        at: now
                    )
                }
            case .reset:
                resetLedger.invalidate()
                coreResetCount += 1
                resetLedger.resetCompleted(
                    interfaceIndex: currentUplink.0,
                    signature: currentUplink.1,
                    at: now
                )
            }
        }
    }

    private func verifyHealth() -> Bool {
        lock.withLock {
            !sleepState.suppressesRecovery && resetLedger.resetSucceeded
        }
    }
}

@Suite("Provider Sleep/Wake Recovery State")
struct ProviderSleepStateTests {
    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func source(_ relativePath: String) throws -> String {
        let url = repoRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private static func functionBody(named signaturePrefix: String, in source: String) -> String? {
        guard let startRange = source.range(of: signaturePrefix) else {
            return nil
        }
        guard let openBrace = source[startRange.upperBound...].firstIndex(of: "{") else {
            return nil
        }
        var depth = 1
        var index = source.index(after: openBrace)
        while index < source.endIndex, depth > 0 {
            let ch = source[index]
            if ch == "{" {
                depth += 1
            } else if ch == "}" {
                depth -= 1
            }
            if depth > 0 {
                index = source.index(after: index)
            }
        }
        guard depth == 0 else { return nil }
        return String(source[source.index(after: openBrace)..<index])
    }

    @Test("sleep -> dropped NEProvider.wake() -> handleResetNetwork clears sleep, recovers, and unblocks path monitors")
    func droppedWakeRecoveredByResetNetwork() {
        let sim = SimulatedProviderSleepRecovery()
        sim.start()

        // Host enters sleep; uplink events during sleep must be suppressed.
        sim.sleep()
        #expect(sim.lock.withLock { sim.sleepState.isSleeping })
        #expect(sim.lock.withLock { sim.sleepState.suppressesRecovery })
        #expect(!sim.receivePhysicalPathChange(newUplink: (14, "en0:14|192.168.1.99")))
        #expect(sim.lock.withLock { sim.acceptedPathChangeCount == 0 })

        // Host resumes 5 minutes later; NEProvider.wake() is dropped by macOS.
        // NSWorkspace.didWakeNotification sends appMessage(.resetNetwork).
        sim.lock.withLock { sim.now = sim.now.addingTimeInterval(300) }
        let transition = sim.handleResetNetwork()
        #expect(transition == ProviderSleepState.WakeTransition(
            shouldTriggerRecovery: true,
            clearedSleepState: true
        ))
        #expect(sim.lock.withLock { !sim.sleepState.isSleeping })
        #expect(sim.lock.withLock { !sim.sleepState.suppressesRecovery })

        #expect(sim.recorder.wait(for: {
            if case .recovered(reason: "appMessage", attempt: 0) = $0 { return true }
            return false
        }))
        #expect(sim.lock.withLock { sim.coreResetCount == 1 })
        #expect(sim.lock.withLock { sim.performedRecoveryCount == 1 })

        // Subsequent SCDynamicStore / NWPathMonitor uplink switch must NOT stay dead.
        #expect(sim.receivePhysicalPathChange(newUplink: (36, "en11:36|10.8.5.253")))
        #expect(sim.recorder.wait(for: {
            if case .recovered(reason: "physicalLinkChanged", attempt: 0) = $0 { return true }
            return false
        }))
        #expect(sim.lock.withLock { sim.coreResetCount == 2 })
        #expect(sim.lock.withLock { sim.acceptedPathChangeCount == 1 })
    }

    @Test("delayed NEProvider.wake() arriving after handleResetNetwork is idempotent and deduplicated")
    func delayedWakeAfterResetNetworkDeduplicates() {
        let sim = SimulatedProviderSleepRecovery()
        sim.start()
        sim.sleep()

        sim.lock.withLock { sim.now = sim.now.addingTimeInterval(300) }
        let resetTransition = sim.handleResetNetwork()
        #expect(resetTransition.shouldTriggerRecovery)
        #expect(resetTransition.clearedSleepState)
        #expect(sim.recorder.wait(for: {
            if case .recovered(reason: "appMessage", attempt: 0) = $0 { return true }
            return false
        }))
        #expect(sim.lock.withLock { sim.coreResetCount == 1 })

        // Delayed NEProvider.wake() arrives 0.5s later on the same uplink.
        sim.lock.withLock { sim.now = sim.now.addingTimeInterval(0.5) }
        let wakeTransition = sim.wake()
        #expect(wakeTransition == ProviderSleepState.WakeTransition(
            shouldTriggerRecovery: true,
            clearedSleepState: false
        ))
        #expect(sim.recorder.wait(for: {
            if case .recovered(reason: "wake", attempt: 0) = $0 { return true }
            return false
        }))
        // UplinkResetLedger deduplicates within the 5s cooldown -> still only 1 reset.
        #expect(sim.lock.withLock { sim.coreResetCount == 1 })
    }

    @Test("stopTunnel / stopProxy blocks late handleResetNetwork, wake, and sleep from reviving recovery")
    func stoppingGuardBlocksResetNetworkAndWake() {
        let sim = SimulatedProviderSleepRecovery()
        sim.start()
        sim.sleep()
        sim.stop()

        #expect(sim.lock.withLock { sim.sleepState.isStopping })
        #expect(sim.lock.withLock { !sim.sleepState.isSleeping })
        #expect(sim.lock.withLock { sim.sleepState.suppressesRecovery })

        let resetTransition = sim.handleResetNetwork()
        #expect(resetTransition == ProviderSleepState.WakeTransition(
            shouldTriggerRecovery: false,
            clearedSleepState: false
        ))

        let wakeTransition = sim.wake()
        #expect(wakeTransition == ProviderSleepState.WakeTransition(
            shouldTriggerRecovery: false,
            clearedSleepState: false
        ))

        sim.sleep()
        #expect(sim.lock.withLock { sim.sleepState.isStopping })
        #expect(sim.lock.withLock { !sim.sleepState.isSleeping })

        sim.coordinator.waitForQuiescence()
        #expect(sim.lock.withLock { sim.performedRecoveryCount == 0 })
        #expect(sim.lock.withLock { sim.coreResetCount == 0 })
    }

    @Test("startTunnel / startProxy clears stale sleeping and stopping state")
    func startClearsStaleSleepAndStopState() {
        var state = ProviderSleepState()
        state.markSleeping()
        #expect(state.isSleeping)
        #expect(state.suppressesRecovery)

        state.markStarted()
        #expect(!state.isSleeping)
        #expect(!state.isStopping)
        #expect(!state.suppressesRecovery)

        state.markStopping()
        #expect(state.isStopping)
        #expect(!state.isSleeping)
        #expect(state.suppressesRecovery)

        state.markStarted()
        #expect(!state.isStopping)
        #expect(!state.isSleeping)
        #expect(!state.suppressesRecovery)
    }

    @Test("PacketTunnelProvider clears sleep state and guards stopping across startTunnel, wake, and handleResetNetwork")
    func packetTunnelProviderSleepLifecycleContract() throws {
        let source = try Self.source("Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift")

        #expect(source.contains("private var sleepState = ProviderSleepState()"))
        #expect(source.contains("private var providerSleeping: Bool"))

        let startBody = try #require(
            Self.functionBody(named: "override func startTunnel(", in: source)
        )
        #expect(startBody.contains("sleepState.markStarted()"))

        let stopBody = try #require(
            Self.functionBody(named: "override func stopTunnel(", in: source)
        )
        #expect(stopBody.contains("sleepState.markStopping()"))

        let sleepBody = try #require(
            Self.functionBody(named: "override func sleep(", in: source)
        )
        #expect(sleepBody.contains("sleepState.markSleeping()"))

        let wakeBody = try #require(
            Self.functionBody(named: "override func wake()", in: source)
        )
        #expect(wakeBody.contains("sleepState.markWoken()"))
        #expect(wakeBody.contains("shouldTriggerRecovery"))

        let resetBody = try #require(
            Self.functionBody(named: "private func handleResetNetwork(", in: source)
        )
        #expect(resetBody.contains("sleepState.wakeForResetNetwork()"))
        #expect(resetBody.contains("shouldTriggerRecovery"))
        #expect(resetBody.contains(".failure(.unavailable)"))
    }

    @Test("TransparentProxyProvider clears sleep state and guards stopping across startProxy, wake, and handleResetNetwork")
    func transparentProxyProviderSleepLifecycleContract() throws {
        let source = try Self.source("Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift")

        #expect(source.contains("private var sleepState = ProviderSleepState()"))
        #expect(source.contains("private var providerSleeping: Bool"))

        let startBody = try #require(
            Self.functionBody(named: "override func startProxy(", in: source)
        )
        #expect(startBody.contains("sleepState.markStarted()"))

        let stopBody = try #require(
            Self.functionBody(named: "override func stopProxy(", in: source)
        )
        #expect(stopBody.contains("sleepState.markStopping()"))

        let sleepBody = try #require(
            Self.functionBody(named: "override func sleep(", in: source)
        )
        #expect(sleepBody.contains("sleepState.markSleeping()"))

        let wakeBody = try #require(
            Self.functionBody(named: "override func wake()", in: source)
        )
        #expect(wakeBody.contains("sleepState.markWoken()"))
        #expect(wakeBody.contains("shouldTriggerRecovery"))

        let resetBody = try #require(
            Self.functionBody(named: "private func handleResetNetwork(", in: source)
        )
        #expect(resetBody.contains("sleepState.wakeForResetNetwork()"))
        #expect(resetBody.contains("shouldTriggerRecovery"))
        #expect(resetBody.contains(".failure(.unavailable)"))
    }
}
