@testable import AetherRouteKit
import Foundation
import NetworkExtension
import XCTest
@testable import AetherRouteTransparentProxySupport

final class ExtFixerV391ExtensionTests: XCTestCase, @unchecked Sendable {
    func testQueuedWriteIsRejectedWhenResetCallbackArrivesBeforeSubmission() {
        let primitive = FakeNativeTCPFlowPrimitive()
        let executor = NetworkExtensionFlowExecutor(label: "test.queued-write")
        let access = NetworkExtensionTCPFlowAccess(primitive: primitive, executor: executor)
        let read = expectation(description: "read reset")
        access.readData { _ in read.fulfill() }
        XCTAssertTrue(primitive.waitForReadCount(1, timeout: 2))
        let resume = DispatchSemaphore(value: 0)
        executor.execute { _ = resume.wait(timeout: .now() + 3) }
        let write = expectation(description: "write short-circuited")
        access.writeData(Data(repeating: 1, count: 24)) { result in
            if case .failure(.closed) = result {} else { XCTFail("Expected closed") }
            write.fulfill()
        }
        primitive.completeNextRead(data: nil, error: NEAppProxyFlowError(.peerReset))
        resume.signal()
        wait(for: [read], timeout: 2)
        XCTAssertEqual(primitive.writeCallCount, 0)
        if primitive.writeCallCount > 0 { primitive.completeNextWrite(error: NEAppProxyFlowError(.notConnected)) }
        wait(for: [write], timeout: 2)
    }

    // MARK: - Item 6: NetworkExtensionTCPFlowAccess synchronized write-close & half-close semantics

    func testTCPFlowAccessReadPeerResetSuppressesSubsequentNativeWrites() {
        let primitive = FakeNativeTCPFlowPrimitive()
        let executor = NetworkExtensionFlowExecutor(label: "test.read-reset")
        let access = NetworkExtensionTCPFlowAccess(primitive: primitive, executor: executor)

        let readDone = expectation(description: "read failed with peerReset")
        access.readData { result in
            XCTAssertEqual(result, .failure(.closed))
            readDone.fulfill()
        }
        XCTAssertTrue(primitive.waitForReadCount(1, timeout: 2.0))
        primitive.completeNextRead(data: nil, error: NEAppProxyFlowError(.peerReset))
        wait(for: [readDone], timeout: 2.0)

        let writeDone = expectation(description: "post-reset write short-circuits without touching NEFlow")
        access.writeData(Data("trailing-24-bytes".utf8)) { result in
            if case .failure(.closed) = result {
                // expected
            } else {
                XCTFail("Expected .failure(.closed), got \(result)")
            }
            writeDone.fulfill()
        }
        wait(for: [writeDone], timeout: 2.0)

        XCTAssertEqual(
            primitive.writeCallCount,
            0,
            "Write after readData peerReset/notConnected must short-circuit without invoking NEAppProxyTCPFlow.write"
        )
    }

    func testTCPFlowAccessCleanReadEOFPreservesValidHalfCloseWritesAndClosesReadCleanly() {
        let primitive = FakeNativeTCPFlowPrimitive()
        let executor = NetworkExtensionFlowExecutor(label: "test.half-close")
        let access = NetworkExtensionTCPFlowAccess(primitive: primitive, executor: executor)

        // Client performs shutdown(SHUT_WR): readData returns clean 0-byte EOF.
        let readDone = expectation(description: "read EOF")
        access.readData { result in
            switch result {
            case let .success(data):
                XCTAssertEqual(data?.isEmpty ?? true, true)
            case let .failure(error):
                XCTFail("Expected clean EOF, got \(error)")
            }
            readDone.fulfill()
        }
        XCTAssertTrue(primitive.waitForReadCount(1, timeout: 2.0))
        primitive.completeNextRead(data: Data(), error: nil)
        wait(for: [readDone], timeout: 2.0)

        // Valid half-close MUST still allow writing server response to the client!
        let writeDone = expectation(description: "half-close write succeeds")
        access.writeData(Data("HTTP/1.0 200 OK\r\n\r\n".utf8)) { result in
            if case .success = result {
                // expected
            } else {
                XCTFail("Expected .success, got \(result)")
            }
            writeDone.fulfill()
        }
        XCTAssertTrue(primitive.waitForWriteCount(1, timeout: 2.0))
        primitive.completeNextWrite(error: nil)
        wait(for: [writeDone], timeout: 2.0)
        XCTAssertEqual(primitive.writeCallCount, 1)

        // Server finishes writing cleanly.
        access.finishWriting()

        let drained = expectation(description: "cancelAndDrain completes")
        access.cancelAndDrain { drained.fulfill() }
        wait(for: [drained], timeout: 2.0)

        // Read EOF was acknowledged with nil error and write was finished with nil error;
        // teardown must not slam an already-closed read/write half with .aborted.
        XCTAssertEqual(primitive.closeReadErrors.count, 1)
        XCTAssertNil(primitive.closeReadErrors[0], "Clean read EOF should close read with nil error, not aborted")
        XCTAssertEqual(primitive.closeWriteErrors.count, 1)
        XCTAssertNil(primitive.closeWriteErrors[0], "Finished write should not be double-closed with aborted")
    }

    func testTCPFlowAccessTerminalWriteErrorSynchronizesIsWriteClosedAndBlocksNextWrite() {
        let primitive = FakeNativeTCPFlowPrimitive()
        let executor = NetworkExtensionFlowExecutor(label: "test.write-closed")
        let access = NetworkExtensionTCPFlowAccess(primitive: primitive, executor: executor)

        let write1 = expectation(description: "first write fails with aborted")
        access.writeData(Data([1, 2, 3])) { result in
            if case .failure(.cancelled) = result {
                // expected
            } else {
                XCTFail("Expected .failure(.cancelled), got \(result)")
            }
            write1.fulfill()
        }
        XCTAssertTrue(primitive.waitForWriteCount(1, timeout: 2.0))
        // Complete on a foreign background queue (simulating Apple's NE callback queue).
        DispatchQueue.global(qos: .userInteractive).async {
            primitive.completeNextWrite(error: NEAppProxyFlowError(.aborted))
        }
        wait(for: [write1], timeout: 2.0)

        let write2 = expectation(description: "second write short-circuits")
        access.writeData(Data([4, 5, 6])) { result in
            if case .failure(.closed) = result {
                // expected
            } else {
                XCTFail("Expected .failure(.closed), got \(result)")
            }
            write2.fulfill()
        }
        wait(for: [write2], timeout: 2.0)
        XCTAssertEqual(primitive.writeCallCount, 1, "Terminal write error must suppress subsequent native flow.write calls")
    }

    func testTCPFlowAccessConcurrentPeerCloseAndCancelDrainHasNoRaceAndCompletesCleanly() {
        for _ in 0..<50 {
            let primitive = FakeNativeTCPFlowPrimitive()
            let executor = NetworkExtensionFlowExecutor(label: "test.concurrent-close")
            let access = NetworkExtensionTCPFlowAccess(primitive: primitive, executor: executor)

            let writeCompleted = expectation(description: "write completes")
            access.writeData(Data([0x15, 0x03, 0x03])) { _ in
                writeCompleted.fulfill()
            }
            XCTAssertTrue(primitive.waitForWriteCount(1, timeout: 2.0))

            let drained = expectation(description: "drained")
            DispatchQueue.global(qos: .userInteractive).async {
                primitive.completeNextWrite(error: NEAppProxyFlowError(.notConnected))
            }
            DispatchQueue.global(qos: .utility).async {
                access.finishWriting()
            }
            DispatchQueue.global(qos: .userInitiated).async {
                access.cancelAndDrain { drained.fulfill() }
            }
            wait(for: [writeCompleted, drained], timeout: 2.0)
            XCTAssertEqual(primitive.closeReadErrors.count, 1)
            XCTAssertEqual(primitive.closeWriteErrors.count, 1)
        }
    }

    // MARK: - Item 2: TransparentProxyStartSessionGate guards startProxy vs stopProxy race across async DNS

    func testStartSessionGatePreventsLeakedRuntimeStartWhenStopRacesAsyncDNSResolution() {
        let gate = TransparentProxyStartSessionGate()
        let factoryCalls = AtomicCounter()
        let controller = TransparentProxyProviderLifecycleController {
            factoryCalls.increment()
            return try TransparentProxyFlowRuntime(engine: NoopFlowEngine())
        }

        let startGeneration = gate.beginStart()
        let dnsEntered = DispatchSemaphore(value: 0)
        let releaseDNS = DispatchSemaphore(value: 0)
        let startDone = expectation(description: "start aborted cleanly")

        DispatchQueue.global().async {
            guard gate.isCurrentStartActive(startGeneration) else {
                startDone.fulfill()
                return
            }
            dnsEntered.signal()
            _ = releaseDNS.wait(timeout: .now() + 2.0)

            // Post-DNS gate re-check prevents calling controller.start after stopProxy ran.
            guard gate.isCurrentStartActive(startGeneration) else {
                startDone.fulfill()
                return
            }
            controller.start(
                installNetworkSettings: { installed in
                    guard gate.isCurrentStartActive(startGeneration) else {
                        installed(false)
                        return
                    }
                    installed(true)
                },
                completion: { _ in startDone.fulfill() }
            )
        }

        XCTAssertEqual(dnsEntered.wait(timeout: .now() + 2.0), .success)

        // stopProxy fires while async DNS resolution is blocked.
        gate.markStopping()
        let stopDone = expectation(description: "stop completes while idle")
        controller.stop { stopDone.fulfill() }
        wait(for: [stopDone], timeout: 2.0)

        // Unblock DNS resolution; start must abort without invoking runtimeFactory.
        releaseDNS.signal()
        wait(for: [startDone], timeout: 2.0)

        XCTAssertEqual(factoryCalls.value, 0, "runtimeFactory must never run after stopProxy raced async DNS resolution")
        XCTAssertEqual(controller.snapshot().phase, .idle)

        // New start generation supersedes previous cancelled generation.
        let gen2 = gate.beginStart()
        XCTAssertFalse(gate.isCurrentStartActive(startGeneration))
        XCTAssertTrue(gate.isCurrentStartActive(gen2))
    }

    // MARK: - Item 3: Timeout rollback holds reloadGate until rollback finishes

    func testReloadGateRemainsHeldUntilTimeoutRollbackCompletes() {
        let gate = AsyncSerialOperationGate()
        let rollbackStarted = DispatchSemaphore(value: 0)
        let finishRollback = DispatchSemaphore(value: 0)
        let events = LockedEventLog()

        gate.enqueue { finishReload in
            events.append("reload-begin")
            // Simulate timeout after swap: rollback must complete BEFORE finishReload() runs.
            DispatchQueue.global().async {
                events.append("rollback-begin")
                rollbackStarted.signal()
                _ = finishRollback.wait(timeout: .now() + 2.0)
                events.append("rollback-end")
                finishReload()
            }
        }
        XCTAssertEqual(rollbackStarted.wait(timeout: .now() + 2.0), .success)

        let nextOperationDone = expectation(description: "queued rebuild waits for rollback")
        DispatchQueue.global().async {
            _ = gate.performSynchronously(timeout: 2.0) {
                events.append("recovery-rebuild")
                return true
            }
            nextOperationDone.fulfill()
        }

        Thread.sleep(forTimeInterval: 0.05)
        XCTAssertEqual(
            events.snapshot(),
            ["reload-begin", "rollback-begin"],
            "Recovery rebuild must not enter while timeout rollback is still in progress"
        )
        finishRollback.signal()
        wait(for: [nextOperationDone], timeout: 2.0)
        XCTAssertEqual(
            events.snapshot(),
            ["reload-begin", "rollback-begin", "rollback-end", "recovery-rebuild"]
        )
    }

    // MARK: - Item 7: ProxySelectionRestorationPolicy seeds manual groups and GLOBAL MATCH fallback

    func testProxySelectionRestorationPolicySeedsManualGroupsAndGlobalMatchTargetOnHotReload() {
        let profileYAML = """
        proxies:
          - {name: HK-01, type: ss, server: 198.51.100.1, port: 443, cipher: aes-128-gcm, password: pass}
          - {name: JP-01, type: ss, server: 198.51.100.2, port: 443, cipher: aes-128-gcm, password: pass}
        proxy-groups:
          - name: Proxy
            type: select
            proxies:
              - HK-01
              - JP-01
          - name: Streaming
            type: select
            proxies:
              - JP-01
              - HK-01
        rules:
          - DOMAIN-SUFFIX,example.com,Streaming
          - MATCH,Proxy
        """

        var applied: [String: String] = [:]
        let count = ProxySelectionRestorationPolicy.restoreSelections(
            [:],
            profileYAML: profileYAML,
            selectProxy: { group, member in
                applied[group] = member
            },
            selectorMembers: { group in
                group == "GLOBAL" ? ["DIRECT", "Proxy", "Streaming"] : []
            }
        )

        XCTAssertEqual(applied["Proxy"], "HK-01", "Manual select group must be seeded on hot reload")
        XCTAssertEqual(applied["Streaming"], "JP-01", "Secondary manual select group must be seeded on hot reload")
        XCTAssertEqual(applied["GLOBAL"], "Proxy", "GLOBAL must fall back to the MATCH target when proxySelections is empty")
        XCTAssertEqual(count, 3)

        // When profile has no MATCH target and no groups/proxies summary match, fall back to GLOBAL members.
        var fallbackApplied: [String: String] = [:]
        _ = ProxySelectionRestorationPolicy.restoreSelections(
            [:],
            profileYAML: "rules:\n  - MATCH,DIRECT\n",
            selectProxy: { group, member in
                fallbackApplied[group] = member
            },
            selectorMembers: { _ in ["DIRECT", "FallbackNode"] }
        )
        XCTAssertEqual(fallbackApplied["GLOBAL"], "FallbackNode")
    }
}

private final class AtomicCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0
    var value: Int { lock.withLock { storage } }
    func increment() { lock.withLock { storage += 1 } }
}

private final class LockedEventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String] = []
    func append(_ item: String) { lock.withLock { items.append(item) } }
    func snapshot() -> [String] { lock.withLock { items } }
}

private final class NoopFlowEngine: TransparentProxyFlowEngine, @unchecked Sendable {
    func makeTCPFlow(
        source _: FlowEndpoint?,
        destination _: FlowEndpoint,
        sourceApp _: FlowSourceApp?
    ) throws -> any RustTCPFlowBridge {
        throw FlowIOError.closed
    }

    func makeUDPFlow(
        source _: FlowEndpoint,
        sourceApp _: FlowSourceApp?
    ) throws -> any RustUDPFlowBridge {
        throw FlowIOError.closed
    }

    func resetNetworkState(interfaceIndex _: UInt32) throws -> EngineNetworkResetOutcome {
        .reset
    }

    func shutdown(completion: @escaping @Sendable () -> Void) {
        completion()
    }
}

private final class FakeNativeTCPFlowPrimitive: NativeTCPFlowPrimitive, @unchecked Sendable {
    private let lock = NSLock()
    private let readSignal = DispatchSemaphore(value: 0)
    private let writeSignal = DispatchSemaphore(value: 0)
    private var readHandlers: [@Sendable (Data?, (any Error)?) -> Void] = []
    private var writeHandlers: [@Sendable ((any Error)?) -> Void] = []
    private var _readCallCount = 0
    private var _writeCallCount = 0
    private var _closeReadErrors: [(any Error)?] = []
    private var _closeWriteErrors: [(any Error)?] = []

    var readCallCount: Int { lock.withLock { _readCallCount } }
    var writeCallCount: Int { lock.withLock { _writeCallCount } }
    var closeReadErrors: [(any Error)?] { lock.withLock { _closeReadErrors } }
    var closeWriteErrors: [(any Error)?] { lock.withLock { _closeWriteErrors } }

    func readData(completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        lock.withLock {
            _readCallCount += 1
            readHandlers.append(completionHandler)
        }
        readSignal.signal()
    }

    func write(_ data: Data, withCompletionHandler completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        lock.withLock {
            _writeCallCount += 1
            writeHandlers.append(completionHandler)
        }
        writeSignal.signal()
    }

    func closeReadWithError(_ error: (any Error)?) {
        lock.withLock { _closeReadErrors.append(error) }
    }

    func closeWriteWithError(_ error: (any Error)?) {
        lock.withLock { _closeWriteErrors.append(error) }
    }

    func waitForReadCount(_ expected: Int, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while readCallCount < expected {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { return false }
            _ = readSignal.wait(timeout: .now() + min(remaining, 0.05))
        }
        return true
    }

    func waitForWriteCount(_ expected: Int, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while writeCallCount < expected {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { return false }
            _ = writeSignal.wait(timeout: .now() + min(remaining, 0.05))
        }
        return true
    }

    func completeNextRead(data: Data?, error: (any Error)?) {
        let handler = lock.withLock { () -> (@Sendable (Data?, (any Error)?) -> Void)? in
            guard !readHandlers.isEmpty else { return nil }
            return readHandlers.removeFirst()
        }
        handler?(data, error)
    }

    func completeNextWrite(error: (any Error)?) {
        let handler = lock.withLock { () -> (@Sendable ((any Error)?) -> Void)? in
            guard !writeHandlers.isEmpty else { return nil }
            return writeHandlers.removeFirst()
        }
        handler?(error)
    }
}

private extension NSLock {
    func withLock<Value>(_ body: () -> Value) -> Value {
        lock()
        defer { unlock() }
        return body()
    }
}
