import AetherRouteKit
import Foundation
import NetworkExtension
import XCTest
@testable import AetherRouteTransparentProxySupport

final class NetworkExtensionFlowErrorMapperTests:
    XCTestCase,
    @unchecked Sendable
{
    func testKnownTerminalErrorsUseStableFlowCategories() {
        XCTAssertEqual(
            NetworkExtensionFlowErrorMapper.map(
                NEAppProxyFlowError(.aborted)
            ),
            .cancelled
        )
        XCTAssertEqual(
            NetworkExtensionFlowErrorMapper.map(
                NEAppProxyFlowError(.peerReset)
            ),
            .closed
        )
        XCTAssertEqual(
            NetworkExtensionFlowErrorMapper.map(
                NEAppProxyFlowError(.timedOut)
            ),
            .closed
        )
    }

    func testForeignErrorDescriptionDoesNotCrossPrivacyBoundary() {
        let secret = "credential-do-not-copy"
        let error = NSError(
            domain: "example",
            code: 99,
            userInfo: [NSLocalizedDescriptionKey: secret]
        )
        let mapped = NetworkExtensionFlowErrorMapper.map(error)
        XCTAssertEqual(
            mapped,
            .transport("NetworkExtension operation failed")
        )
        XCTAssertFalse(String(describing: mapped).contains(secret))
    }

    func testWildcardUDPSourcesRequireSyntheticIdentityLease() throws {
        let wildcardV4 = FlowEndpoint(
            host: .ipv4([0, 0, 0, 0]),
            port: 49_152,
            transport: .udp
        )
        let wildcardV6 = FlowEndpoint(
            host: .ipv6(Array(repeating: 0, count: 16), scopeID: 0),
            port: 49_153,
            transport: .udp
        )
        let concrete = FlowEndpoint(
            host: .ipv4([127, 0, 0, 1]),
            port: 49_154,
            transport: .udp
        )

        XCTAssertNil(
            try NetworkExtensionFlowLifecycle.normalizeUDPLocalSource(wildcardV4)
        )
        XCTAssertNil(
            try NetworkExtensionFlowLifecycle.normalizeUDPLocalSource(wildcardV6)
        )
        XCTAssertEqual(
            try NetworkExtensionFlowLifecycle.normalizeUDPLocalSource(concrete),
            concrete
        )
    }

    func testNativeDrainCompletesWhenCloseExecutesWithoutWaitingForAppleRead() {
        let gate = NativeFlowDrainGate()
        let completed = DrainCompletionCounter()

        XCTAssertTrue(gate.beginOperation())
        XCTAssertTrue(gate.beginOperation())
        let request = gate.requestCancel { completed.increment() }
        XCTAssertTrue(request.shouldIssueClose)
        XCTAssertTrue(request.completions.isEmpty)
        XCTAssertFalse(gate.beginOperation())

        gate.closeExecuted().forEach { $0() }
        XCTAssertEqual(completed.value, 1)

        // Apple may still deliver the callbacks after close. They cannot
        // underflow the count or replay a previously delivered completion.
        XCTAssertTrue(gate.operationReturned().isEmpty)
        XCTAssertTrue(gate.operationReturned().isEmpty)
        let repeated = gate.requestCancel { completed.increment() }
        XCTAssertFalse(repeated.shouldIssueClose)
        repeated.completions.forEach { $0() }
        XCTAssertEqual(completed.value, 2)
    }

    func testNativeUDPReadGuardRejectsCountBeforeInspectingPayloads() throws {
        let guardrail = try NativeUDPReadBatchGuard(
            maximumDatagrams: 2,
            maximumBytes: 32
        )
        var inspectedPayloads = 0

        XCTAssertFalse(
            guardrail.accepts([1, 1, 1]) { bytes in
                inspectedPayloads += 1
                return bytes
            }
        )
        XCTAssertEqual(inspectedPayloads, 0)
    }

    func testNativeUDPReadGuardRejectsSingleAndAggregateOversize() throws {
        let guardrail = try NativeUDPReadBatchGuard(
            maximumDatagrams: 4,
            maximumBytes: 100_000
        )

        XCTAssertFalse(
            guardrail.accepts(
                [UDPBatchPolicy.maximumPayloadBytes + 1],
                payloadByteCount: { $0 }
            )
        )
        XCTAssertFalse(
            guardrail.accepts(
                [60_000, 40_001],
                payloadByteCount: { $0 }
            )
        )
        XCTAssertTrue(
            guardrail.accepts(
                [60_000, 40_000],
                payloadByteCount: { $0 }
            )
        )
    }

    func testCompleteOpenSplitsBenignResetFromRealFailureCounters() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ne-open-metrics-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let sink = RotatingLogSink(configuration: .init(directoryURL: dir, baseName: "ne"))
        let log = DiagnosticLog(category: "test", sink: sink, levelProvider: { .standard })
        let aggregator = DiagnosticAggregator(log: log, interval: 60)
        DiagnosticFlowOpenObserver.shared.attach(aggregator)
        defer { DiagnosticFlowOpenObserver.shared.detach() }

        let outcomes = LockedResultsBox()

        for error in [
            NEAppProxyFlowError(.peerReset),
            NEAppProxyFlowError(.aborted),
            NEAppProxyFlowError(.notConnected),
        ] {
            NetworkExtensionFlowLifecycle.completeOpen(
                error,
                transport: "tcp",
                remote: "198.51.100.1:443",
                startedAt: DispatchTime.now().uptimeNanoseconds
            ) { result in
                outcomes.append(result)
            }
            NetworkExtensionFlowLifecycle.completeOpen(
                error,
                transport: "udp",
                remote: "198.51.100.1:443",
                startedAt: DispatchTime.now().uptimeNanoseconds
            ) { result in
                outcomes.append(result)
            }
        }

        let realFailure = NSError(domain: "example.open.failure", code: 42)
        NetworkExtensionFlowLifecycle.completeOpen(
            realFailure,
            transport: "tcp",
            remote: "198.51.100.1:443",
            startedAt: DispatchTime.now().uptimeNanoseconds
        ) { result in
            outcomes.append(result)
        }
        NetworkExtensionFlowLifecycle.completeOpen(
            nil,
            transport: "udp",
            remote: "198.51.100.1:443",
            startedAt: DispatchTime.now().uptimeNanoseconds
        ) { result in
            outcomes.append(result)
        }

        XCTAssertEqual(outcomes.errors.count, 8)
        XCTAssertEqual(outcomes.errors[0], .closed)
        XCTAssertEqual(outcomes.errors[2], .cancelled)
        XCTAssertEqual(outcomes.errors[4], .closed)
        XCTAssertNil(outcomes.errors[7])

        aggregator.emit()
        let flushed = expectation(description: "ne open aggregate flushed")
        sink.flush { flushed.fulfill() }
        wait(for: [flushed], timeout: 5)

        let text = sink.tail(maximumBytes: 8192)
        XCTAssertTrue(text.contains("tcpOpen=0/1"), "Only real failure should count in tcpOpenFailed: \(text)")
        XCTAssertTrue(text.contains("udpOpen=1/1"), "Benign UDP resets should not count in udpOpenFailed: \(text)")
        XCTAssertTrue(text.contains("tcpBenignReset=3 udpBenignReset=3"), "Expected 3 TCP and 3 UDP benign resets: \(text)")
    }
}

private final class LockedResultsBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [FlowIOError?] = []

    var errors: [FlowIOError?] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func append(_ result: Result<Void, FlowIOError>) {
        lock.lock()
        switch result {
        case .success:
            storage.append(nil)
        case let .failure(error):
            storage.append(error)
        }
        lock.unlock()
    }
}

private final class DrainCompletionCounter: @unchecked Sendable {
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
