@testable import AetherRouteKit
import Foundation
import XCTest
@testable import AetherRouteTransparentProxySupport

final class TransparentProxyConcurrencyAndBudgetFixesTests: XCTestCase, @unchecked Sendable {
    func testFlowResourceBudgetSupports4096ConcurrentTCPAndUDPSessionsUnder512MiBCeiling() throws {
        let tcpBudget = try FlowResourceBudget()
        XCTAssertEqual(tcpBudget.snapshot().maximumBytes, 512 * 1_024 * 1_024)

        var tcpLeases: [FlowResourceLease] = []
        tcpLeases.reserveCapacity(4_096)
        for _ in 0..<4_096 {
            tcpLeases.append(try tcpBudget.lease(for: .tcp))
        }
        XCTAssertEqual(tcpBudget.snapshot().activeLeaseCount, 4_096)
        XCTAssertThrowsError(try tcpBudget.lease(for: .tcp))

        let udpBudget = try FlowResourceBudget()
        var udpLeases: [FlowResourceLease] = []
        udpLeases.reserveCapacity(4_096)
        for _ in 0..<4_096 {
            udpLeases.append(try udpBudget.lease(for: .udp))
        }
        XCTAssertEqual(udpBudget.snapshot().activeLeaseCount, 4_096)
        XCTAssertThrowsError(try udpBudget.lease(for: .udp))
    }

    func testUDPFlowStateMachineIdleTimeoutTerminatesInactiveAssociation() async throws {
        let terminated = expectation(description: "UDP association terminated on idle timeout")
        let flow = HangingUDPFlowIO()
        let bridge = HangingUDPRustBridge()
        let outcome = LockedBox<FlowLifecycle?>(nil)

        let machine = try UDPFlowStateMachine(
            flow: flow,
            bridgeSource: bridge,
            bridgeSink: bridge,
            idleTimeout: .milliseconds(60),
            onTermination: { lifecycle in
                outcome.set(lifecycle)
                terminated.fulfill()
            }
        )
        try await machine.start()
        await fulfillment(of: [terminated], timeout: 1.5)
        XCTAssertEqual(outcome.get(), .finished)
        XCTAssertGreaterThanOrEqual(flow.cancelCount, 1)
        XCTAssertGreaterThanOrEqual(bridge.cancelCount, 1)
    }

    func testTCPFlowStateMachineHalfCloseWatchdogTriggersOnClientEOF() async throws {
        let terminated = expectation(description: "TCP half-close watchdog terminated hung server after client EOF")
        let flow = ClientEOFTCPFlowIO()
        let bridge = HangingTCPRustBridge()
        let outcome = LockedBox<FlowLifecycle?>(nil)

        let machine = try TCPFlowStateMachine(
            flow: flow,
            bridgeSource: bridge,
            bridgeSink: bridge,
            halfCloseIdleTimeout: .milliseconds(60),
            onTermination: { lifecycle in
                outcome.set(lifecycle)
                terminated.fulfill()
            }
        )
        try await machine.start()
        await fulfillment(of: [terminated], timeout: 1.5)
        XCTAssertEqual(outcome.get(), .finished)
    }

    func testTransparentProxyRuntimeDoesNotHoldAdmissionLockDuringMakeFlowOrResetNetworkState() throws {
        let engine = NonBlockingAdmissionMockEngine()
        let runtime = try TransparentProxyFlowRuntime(engine: engine)
        let tcpIdentity = TransparentProxyAppleFlowIdentity()
        let udpIdentity = TransparentProxyAppleFlowIdentity()

        let tcpAdmissionDone = expectation(description: "TCP admission completes after FFI unblocks")
        DispatchQueue.global().async {
            let result = runtime.claimTCP(
                components: TransparentTCPIngressComponents(
                    opening: InstantOpenAdapter(),
                    flow: HangingTCPFlowIO(),
                    openingIdentity: tcpIdentity,
                    flowIdentity: tcpIdentity
                ),
                source: nil,
                destination: FlowEndpoint(host: .name("example.com"), port: 443, transport: .tcp),
                sourceApp: nil
            )
            XCTAssertNotNil(result.sessionID)
            XCTAssertNil(result.failurePoint)
            tcpAdmissionDone.fulfill()
        }

        XCTAssertTrue(engine.waitForMakeTCPEntry(timeout: 1.0))

        // While TCP admission is stalled inside FFI `makeTCPFlow`, UDP admission and resetNetworkState must NOT block on `admissionLock`.
        let udpAcceptedWhileTCPBlocked = expectation(description: "UDP admitted without waiting on blocked TCP FFI")
        DispatchQueue.global().async {
            let result = runtime.claimUDP(
                components: TransparentUDPIngressComponents(
                    opening: InstantOpenAdapter(),
                    flow: HangingUDPFlowIO(),
                    openingIdentity: udpIdentity,
                    flowIdentity: udpIdentity
                ),
                localSource: nil,
                sourceApp: nil
            )
            XCTAssertNotNil(result.sessionID)
            XCTAssertNil(result.failurePoint)
            udpAcceptedWhileTCPBlocked.fulfill()
        }
        wait(for: [udpAcceptedWhileTCPBlocked], timeout: 1.0)
        XCTAssertEqual(runtime.resetNetworkState(interfaceIndex: 1), .reset)

        engine.releaseMakeTCP()
        wait(for: [tcpAdmissionDone], timeout: 1.0)

        let stopDone = expectation(description: "runtime stop")
        runtime.stop { stopDone.fulfill() }
        wait(for: [stopDone], timeout: 2.0)
        XCTAssertEqual(runtime.snapshot().registry.activeSessionCount, 0)
    }

    func testTransparentTCPProxySessionConcurrentStartAndCancelReleasesLeaseCleanly() throws {
        let budget = try FlowResourceBudget()
        let registry = try TransparentProxySessionRegistry()

        for _ in 0..<80 {
            let opening = DeferredOpenAdapter()
            let flow = InstantDrainTCPFlowIO()
            let rust = InstantDestroyTCPRustBridge()
            let lease = try budget.lease(for: .tcp)
            let session = try TransparentTCPProxySession(
                opening: opening,
                flow: flow,
                rust: rust,
                resourceLease: lease,
                registry: registry
            )
            try registry.insert(session)

            let group = DispatchGroup()
            session.start()
            group.enter()
            DispatchQueue.global().async {
                opening.complete(.success(()))
                group.leave()
            }
            group.enter()
            DispatchQueue.global().async {
                session.cancel()
                group.leave()
            }
            group.wait()
        }

        let stopDone = expectation(description: "registry drain")
        registry.stopAll { stopDone.fulfill() }
        wait(for: [stopDone], timeout: 5.0)
        XCTAssertEqual(registry.snapshot().activeSessionCount, 0)
        XCTAssertEqual(budget.snapshot().activeLeaseCount, 0)
    }

    func testTransparentProxyReloadPayloadPolicyRejectsEmptyPayloadAndDecodesValidPayload() throws {
        XCTAssertThrowsError(try TransparentProxyReloadPayloadPolicy.decode(Data())) { error in
            XCTAssertEqual(error as? TransparentProxyReloadPayloadError, .emptyPayload)
        }

        let payload = ReloadProfilePayload(
            profileYAML: "proxies:\n  - {name: P1, type: ss, server: 1.1.1.1, port: 443, cipher: aes-128-gcm, password: pass}\n",
            routingMode: .rule,
            bypassPolicy: .empty,
            dnsPolicy: .inherited,
            proxySelections: ["GLOBAL": "P1"],
            diagnosticLogLevel: .verbose
        )
        let encoded = try ReloadProfilePayloadCodec.encode(payload)
        let decoded = try TransparentProxyReloadPayloadPolicy.decode(encoded)
        XCTAssertEqual(decoded, payload)
    }

    func testResolveTCPDestinationEncodesIPLiteralsAsIPEndpointsAndSupportsUnderscoreAndFallback() throws {
        let decodedFallback = FlowEndpoint(host: .ipv4([198, 18, 0, 15]), port: 443, transport: .tcp)

        // 1. IPv4 literal in `remoteHostname` MUST be encoded as `.ipv4` (not `.name`),
        //    so Rust `dispatcher_impl` triggers Fake-IP reverse lookup & ClientHello SNI recovery!
        let ipv4Resolved = try NetworkExtensionFlowLifecycle.resolveTCPDestination(
            decodedEndpoint: decodedFallback,
            remoteHostname: "198.18.0.15"
        )
        XCTAssertEqual(ipv4Resolved.host, .ipv4([198, 18, 0, 15]))

        // 2. IPv6 literal in `remoteHostname` MUST be encoded as `.ipv6` instead of failing validation
        let ipv6Resolved = try NetworkExtensionFlowLifecycle.resolveTCPDestination(
            decodedEndpoint: decodedFallback,
            remoteHostname: "2001:4860:4860::8888"
        )
        if case .ipv6 = ipv6Resolved.host {
            // expected
        } else {
            XCTFail("Expected .ipv6 endpoint, got \(ipv6Resolved.host)")
        }

        // 3. Valid hostname with underscore must succeed as `.name`
        let underscoreResolved = try NetworkExtensionFlowLifecycle.resolveTCPDestination(
            decodedEndpoint: decodedFallback,
            remoteHostname: "api_v2.corp.internal"
        )
        XCTAssertEqual(underscoreResolved.host, .name("api_v2.corp.internal"))

        // 4. Malformed hostname must safely fall back to `decodedEndpoint` instead of throwing ECONNREFUSED
        let fallbackResolved = try NetworkExtensionFlowLifecycle.resolveTCPDestination(
            decodedEndpoint: decodedFallback,
            remoteHostname: "bad host name!"
        )
        XCTAssertEqual(fallbackResolved, decodedFallback)
    }

    func testIdleUDPSessionsEvictLRUWhenFullSoNewTCPFlowsAreNeverStarved() throws {
        let engine = InstantUDPEvictionMockEngine()
        let runtime = try TransparentProxyFlowRuntime(
            engine: engine,
            maximumFlowBytes: 8 * TransparentFlowResourceKind.udp.reservationBytes,
            maximumSessionCount: 8
        )

        // Fill all 8 slots with idle UDP sessions
        for _ in 0..<8 {
            let id = TransparentProxyAppleFlowIdentity()
            let comps = TransparentUDPIngressComponents(
                opening: InstantOpenAdapter(),
                flow: HangingUDPFlowIO(),
                openingIdentity: id,
                flowIdentity: id
            )
            let res = runtime.claimUDP(components: comps, localSource: nil)
            XCTAssertNotNil(res.sessionID)
        }

        // Now admit a new TCP flow while all 8 UDP sessions are sitting idle — must evict oldest idle UDP and succeed!
        let tcpID = TransparentProxyAppleFlowIdentity()
        let tcpComps = TransparentTCPIngressComponents(
            opening: InstantOpenAdapter(),
            flow: HangingTCPFlowIO(),
            openingIdentity: tcpID,
            flowIdentity: tcpID
        )
        let tcpClaim = runtime.claimTCP(
            components: tcpComps,
            source: nil,
            destination: FlowEndpoint(host: .ipv4([1, 1, 1, 1]), port: 443, transport: .tcp)
        )
        XCTAssertNotNil(tcpClaim.sessionID, "New TCP flow must evict an idle UDP session instead of starving with ECONNREFUSED")

        let stopped = expectation(description: "runtime stopped cleanly after UDP eviction")
        runtime.stop { stopped.fulfill() }
        wait(for: [stopped], timeout: 3.0)
    }

    func testStopDuringInFlightRebuildClearsRebuildInFlightForSubsequentSession() throws {
        let firstEngine = InstantUDPEvictionMockEngine()
        let controller = TransparentProxyProviderLifecycleController {
            try TransparentProxyFlowRuntime(engine: firstEngine)
        }

        let started1 = expectation(description: "initial start")
        controller.start(
            installNetworkSettings: { $0(true) },
            completion: { err in
                XCTAssertNil(err)
                started1.fulfill()
            }
        )
        wait(for: [started1], timeout: 2.0)

        let rebuildEntered = DispatchSemaphore(value: 0)
        let rebuildRelease = DispatchSemaphore(value: 0)
        let rebuildCompleted = expectation(description: "first rebuild callback")
        controller.rebuildRuntime(
            runtimeFactory: {
                rebuildEntered.signal()
                rebuildRelease.wait()
                return try TransparentProxyFlowRuntime(engine: InstantUDPEvictionMockEngine())
            },
            completion: { swapped in
                XCTAssertFalse(swapped)
                rebuildCompleted.fulfill()
            }
        )
        XCTAssertEqual(rebuildEntered.wait(timeout: .now() + 1.5), .success)

        // Trigger stop while rebuildFactory is blocked on preparationQueue, then release rebuildFactory
        let stopped = expectation(description: "controller stopped")
        controller.stop { stopped.fulfill() }
        rebuildRelease.signal()
        wait(for: [stopped, rebuildCompleted], timeout: 2.0)

        // Start a brand-new session and verify `rebuildRuntime` is NOT stuck with `rebuildInFlight == true`
        let started2 = expectation(description: "second start")
        controller.start(
            installNetworkSettings: { $0(true) },
            completion: { err in
                XCTAssertNil(err)
                started2.fulfill()
            }
        )
        wait(for: [started2], timeout: 2.0)

        let secondRebuildDone = expectation(description: "second rebuild succeeded")
        controller.rebuildRuntime(
            runtimeFactory: {
                try TransparentProxyFlowRuntime(engine: InstantUDPEvictionMockEngine())
            },
            completion: { swapped in
                XCTAssertTrue(swapped)
                secondRebuildDone.fulfill()
            }
        )
        wait(for: [secondRebuildDone], timeout: 2.0)

        let finalStop = expectation(description: "final stop")
        controller.stop { finalStop.fulfill() }
        wait(for: [finalStop], timeout: 2.0)
    }

    func testStopWaitsForDrainingPredecessorRuntimeAfterRebuildSwap() throws {
        let predecessorEngine = HeldShutdownMockEngine()
        let freshEngine = InstantUDPEvictionMockEngine()
        let controller = TransparentProxyProviderLifecycleController {
            try TransparentProxyFlowRuntime(engine: predecessorEngine)
        }

        let started = expectation(description: "controller started")
        controller.start(
            installNetworkSettings: { $0(true) },
            completion: { error in
                XCTAssertNil(error)
                started.fulfill()
            }
        )
        wait(for: [started], timeout: 2.0)

        let rebuilt = expectation(description: "runtime rebuilt")
        controller.rebuildRuntime(
            runtimeFactory: {
                try TransparentProxyFlowRuntime(engine: freshEngine)
            },
            completion: { swapped in
                XCTAssertTrue(swapped)
                rebuilt.fulfill()
            }
        )
        wait(for: [rebuilt], timeout: 2.0)
        XCTAssertTrue(predecessorEngine.waitForShutdownStart(timeout: 2.0))

        // Immediately stop while predecessor shutdown is still held.
        let stopCompleted = DispatchSemaphore(value: 0)
        controller.stop {
            stopCompleted.signal()
        }

        // Stop completion MUST NOT fire before predecessor finishes draining.
        XCTAssertEqual(
            stopCompleted.wait(timeout: .now() + 0.25),
            .timedOut,
            "stop() completed before predecessor runtime finished shutting down"
        )

        predecessorEngine.releaseShutdown()
        XCTAssertEqual(
            stopCompleted.wait(timeout: .now() + 2.0),
            .success,
            "stop() must complete once both predecessor and fresh runtimes finish shutting down"
        )
    }
}

private final class HeldShutdownMockEngine: TransparentProxyFlowEngine, @unchecked Sendable {
    private let shutdownStarted = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var pendingShutdownCompletion: (@Sendable () -> Void)?
    private var released = false

    func makeTCPFlow(source _: FlowEndpoint?, destination _: FlowEndpoint, sourceApp _: FlowSourceApp?) throws -> any RustTCPFlowBridge {
        InstantDestroyTCPRustBridge()
    }
    func makeUDPFlow(source _: FlowEndpoint, sourceApp _: FlowSourceApp?) throws -> any RustUDPFlowBridge {
        HangingUDPRustBridge()
    }
    func resetNetworkState(interfaceIndex _: UInt32) throws -> EngineNetworkResetOutcome { .reset }
    func shutdown(completion: @escaping @Sendable () -> Void) {
        let callNow: Bool = lock.withLock {
            if released {
                return true
            }
            pendingShutdownCompletion = completion
            return false
        }
        shutdownStarted.signal()
        if callNow {
            completion()
        }
    }
    func waitForShutdownStart(timeout: TimeInterval) -> Bool {
        shutdownStarted.wait(timeout: .now() + timeout) == .success
    }
    func releaseShutdown() {
        let completion: (@Sendable () -> Void)? = lock.withLock {
            released = true
            let cb = pendingShutdownCompletion
            pendingShutdownCompletion = nil
            return cb
        }
        completion?()
    }
}

private final class LockedBox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func set(_ newValue: Value) { lock.withLock { value = newValue } }
    func get() -> Value { lock.withLock { value } }
}

private final class InstantOpenAdapter: AppleProxyFlowOpening, @unchecked Sendable {
    func open(completion: @escaping @Sendable (Result<Void, FlowIOError>) -> Void) {
        completion(.success(()))
    }
}

private final class DeferredOpenAdapter: AppleProxyFlowOpening, @unchecked Sendable {
    private let lock = NSLock()
    private var completion: (@Sendable (Result<Void, FlowIOError>) -> Void)?
    private var pendingResult: Result<Void, FlowIOError>?

    func open(completion: @escaping @Sendable (Result<Void, FlowIOError>) -> Void) {
        let resultToDeliver = lock.withLock { () -> Result<Void, FlowIOError>? in
            if let pending = pendingResult {
                pendingResult = nil
                return pending
            }
            self.completion = completion
            return nil
        }
        if let resultToDeliver {
            completion(resultToDeliver)
        }
    }

    func complete(_ result: Result<Void, FlowIOError>) {
        let callback = lock.withLock { () -> (@Sendable (Result<Void, FlowIOError>) -> Void)? in
            if let completion {
                self.completion = nil
                return completion
            }
            pendingResult = result
            return nil
        }
        callback?(result)
    }
}

private final class HangingTCPFlowIO: TransparentTCPFlowIO, @unchecked Sendable {
    func read(maximumBytes _: Int, token _: FlowOperationToken, completion _: @escaping TCPReadCompletion) {}
    func write(_: Data, token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func finishWriting(token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func cancel() {}
    func cancelAndDrain(completion: @escaping @Sendable () -> Void) { completion() }
}

private final class InstantDrainTCPFlowIO: TransparentTCPFlowIO, @unchecked Sendable {
    func read(maximumBytes _: Int, token _: FlowOperationToken, completion _: @escaping TCPReadCompletion) {}
    func write(_: Data, token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func finishWriting(token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func cancel() {}
    func cancelAndDrain(completion: @escaping @Sendable () -> Void) { completion() }
}

private final class ClientEOFTCPFlowIO: TransparentTCPFlowIO, @unchecked Sendable {
    func read(maximumBytes _: Int, token: FlowOperationToken, completion: @escaping TCPReadCompletion) {
        completion(token, .success(.endOfStream))
    }
    func write(_: Data, token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func finishWriting(token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func cancel() {}
    func cancelAndDrain(completion: @escaping @Sendable () -> Void) { completion() }
}

private final class HangingTCPRustBridge: RustTCPFlowBridge, @unchecked Sendable {
    func activate(completion: @escaping @Sendable (Result<Void, FlowIOError>) -> Void) { completion(.success(())) }
    func read(maximumBytes _: Int, token _: FlowOperationToken, completion _: @escaping TCPReadCompletion) {}
    func write(_: Data, token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func finishWriting(token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func cancel() {}
    func destroy(completion: @escaping @Sendable () -> Void) { completion() }
}

private final class InstantDestroyTCPRustBridge: RustTCPFlowBridge, @unchecked Sendable {
    func activate(completion: @escaping @Sendable (Result<Void, FlowIOError>) -> Void) {
        DispatchQueue.global().async { completion(.success(())) }
    }
    func read(maximumBytes _: Int, token _: FlowOperationToken, completion _: @escaping TCPReadCompletion) {}
    func write(_: Data, token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func finishWriting(token: FlowOperationToken, completion: @escaping TCPWriteCompletion) { completion(token, .success(())) }
    func cancel() {}
    func destroy(completion: @escaping @Sendable () -> Void) { completion() }
}

private final class HangingUDPFlowIO: TransparentUDPFlowIO, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var cancelCount = 0
    func readDatagrams(maximumDatagrams _: Int, maximumBytes _: Int, token _: FlowOperationToken, completion _: @escaping UDPReadCompletion) {}
    func writeDatagrams(_: [UDPDatagram], token: FlowOperationToken, completion: @escaping UDPWriteCompletion) { completion(token, .success(())) }
    func cancel() { lock.withLock { cancelCount += 1 } }
    func cancelAndDrain(completion: @escaping @Sendable () -> Void) { cancel(); completion() }
}

private final class HangingUDPRustBridge: RustUDPFlowBridge, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var cancelCount = 0
    func activate(completion: @escaping @Sendable (Result<Void, FlowIOError>) -> Void) { completion(.success(())) }
    func readDatagrams(maximumDatagrams _: Int, maximumBytes _: Int, token _: FlowOperationToken, completion _: @escaping UDPReadCompletion) {}
    func writeDatagrams(_: [UDPDatagram], token: FlowOperationToken, completion: @escaping UDPWriteCompletion) { completion(token, .success(())) }
    func cancel() { lock.withLock { cancelCount += 1 } }
    func destroy(completion: @escaping @Sendable () -> Void) { completion() }
}

private final class NonBlockingAdmissionMockEngine: TransparentProxyFlowEngine, @unchecked Sendable {
    private let makeTCPEntered = DispatchSemaphore(value: 0)
    private let makeTCPRelease = DispatchSemaphore(value: 0)

    func makeTCPFlow(source _: FlowEndpoint?, destination _: FlowEndpoint, sourceApp _: FlowSourceApp?) throws -> any RustTCPFlowBridge {
        makeTCPEntered.signal()
        makeTCPRelease.wait()
        return InstantDestroyTCPRustBridge()
    }

    func makeUDPFlow(source _: FlowEndpoint, sourceApp _: FlowSourceApp?) throws -> any RustUDPFlowBridge {
        HangingUDPRustBridge()
    }

    func resetNetworkState(interfaceIndex _: UInt32) throws -> EngineNetworkResetOutcome { .reset }
    func shutdown(completion: @escaping @Sendable () -> Void) { completion() }
    func waitForMakeTCPEntry(timeout: TimeInterval) -> Bool {
        makeTCPEntered.wait(timeout: .now() + timeout) == .success
    }
    func releaseMakeTCP() { makeTCPRelease.signal() }
}

private final class InstantUDPEvictionMockEngine: TransparentProxyFlowEngine, @unchecked Sendable {
    func makeTCPFlow(source _: FlowEndpoint?, destination _: FlowEndpoint, sourceApp _: FlowSourceApp?) throws -> any RustTCPFlowBridge {
        InstantDestroyTCPRustBridge()
    }
    func makeUDPFlow(source _: FlowEndpoint, sourceApp _: FlowSourceApp?) throws -> any RustUDPFlowBridge {
        HangingUDPRustBridge()
    }
    func resetNetworkState(interfaceIndex _: UInt32) throws -> EngineNetworkResetOutcome { .reset }
    func shutdown(completion: @escaping @Sendable () -> Void) { completion() }
}
