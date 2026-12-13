@testable import AetherRouteKit
import Foundation
import os
import XCTest

final class ProviderObservabilityV371Tests: XCTestCase, @unchecked Sendable {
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

    func testTransparentProxyLogsRequestKindOnFailureAndSuppressesFlushDNSCacheNoise() throws {
        let source = try Self.source("Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift")
        let handleBody = try XCTUnwrap(
            Self.functionBody(named: "override func handleAppMessage(", in: source)
        )
        let finishBody = try XCTUnwrap(
            Self.functionBody(named: "private func finishTimedProviderResponse(", in: source)
        )

        XCTAssertTrue(
            handleBody.contains("requestKind: Self.messageKind(request)")
                || handleBody.contains("requestKind: requestKind"),
            "Timed provider response callers must pass requestKind"
        )
        XCTAssertTrue(
            handleBody.contains("\"stage=providerMessage response=failure request=\\(requestKind) code=\\(failure.rawValue)\""),
            "handleAppMessage sync failure log must include requestKind"
        )
        XCTAssertTrue(
            handleBody.contains("case .flushDNSCache:\n                    .failure(.rejected)")
                || handleBody.contains("case .flushDNSCache:\r\n                    .failure(.rejected)"),
            "Transparent proxy must continue returning .failure(.rejected) for .flushDNSCache"
        )
        XCTAssertTrue(
            handleBody.contains("Self.runtimeLog.verbose(")
                && handleBody.contains("\"stage=providerMessage response=unsupported request=flushDNSCache code=\\(failure.rawValue)\""),
            "Transparent proxy .flushDNSCache rejection must log at .verbose as unsupported"
        )
        XCTAssertTrue(
            handleBody.contains("diagnostics.record(failure)"),
            "Transparent proxy must preserve diagnostics.record(failure)"
        )

        let finishHeaderRange = try XCTUnwrap(source.range(of: "private func finishTimedProviderResponse("))
        let finishOpenBrace = try XCTUnwrap(source[finishHeaderRange.upperBound...].firstIndex(of: "{"))
        let finishSignature = String(source[finishHeaderRange.lowerBound..<finishOpenBrace])
        XCTAssertTrue(finishSignature.contains("requestKind: String"))
        XCTAssertTrue(
            finishBody.contains("\"stage=providerMessage response=failure request=\\(requestKind) code=\\(failure.rawValue)\""),
            "finishTimedProviderResponse failure log must include requestKind"
        )
        XCTAssertTrue(finishBody.contains("diagnostics.record(failure)"))
    }

    func testPacketTunnelLogsRequestKindOnProviderMessageFailure() throws {
        let source = try Self.source("Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift")
        let messageKindBody = try XCTUnwrap(
            Self.functionBody(named: "private static func messageKind(", in: source)
        )

        let expectedKinds = [
            "snapshot",
            "select",
            "latency",
            "activeLatency",
            "telemetry",
            "diagnostics",
            "setRoutingMode",
            "resetNetwork",
            "reloadProfile",
            "hotReloadRules",
            "closeConnections",
            "recentLog",
            "setDiagnosticLogLevel",
            "traceRoute",
            "stageRoutingResourceChunk",
            "installedRoutingResourceDigests",
            "setMITMConfig",
            "httpCaptures",
            "dnsQueries",
            "mitmNotifications",
            "flushDNSCache",
        ]
        for kind in expectedKinds {
            XCTAssertTrue(
                messageKindBody.contains("\"\(kind)\""),
                "PacketTunnelProvider.messageKind is missing \(kind)"
            )
        }

        let handleBody = try XCTUnwrap(
            Self.functionBody(named: "override func handleAppMessage(", in: source)
        )
        XCTAssertFalse(
            handleBody.contains("diagnostics.record(failure)"),
            "PacketTunnelProvider handleAppMessage must not double-record failures already recorded by sendControlResponse"
        )
        XCTAssertTrue(
            handleBody.contains("requestKind: Self.messageKind(request)")
                || handleBody.contains("requestKind: requestKind"),
            "PacketTunnelProvider handleAppMessage must pass requestKind to sendControlResponse"
        )

        let sendHeaderRange = try XCTUnwrap(source.range(of: "private func sendControlResponse("))
        let sendOpenBrace = try XCTUnwrap(source[sendHeaderRange.upperBound...].firstIndex(of: "{"))
        let sendSignature = String(source[sendHeaderRange.lowerBound..<sendOpenBrace])
        XCTAssertTrue(sendSignature.contains("requestKind: String"))

        let sendBody = try XCTUnwrap(
            Self.functionBody(named: "private func sendControlResponse(", in: source)
        )
        XCTAssertTrue(
            sendBody.contains("Self.diagnosticLog.failure(")
                && sendBody.contains("\"stage=providerMessage response=failure request=\\(requestKind) code=\\(failure.rawValue)\""),
            "PacketTunnelProvider sendControlResponse must log requestKind on failure"
        )
        XCTAssertTrue(sendBody.contains("diagnostics.record(failure)"))
    }

    func testLocalizedConnectionErrorAndRecordFailureObservability() throws {
        let tunnelManagerSource = try Self.source("Sources/AetherRouteApp/TunnelManager.swift")
        let errorStructBody = try XCTUnwrap(
            Self.functionBody(named: "struct LocalizedConnectionError: LocalizedError, Sendable", in: tunnelManagerSource)
        )
        XCTAssertTrue(errorStructBody.contains("let reason: String"))
        XCTAssertTrue(errorStructBody.contains("init(message: String, reason: String = \"unspecified\")"))

        let lifecycleSource = try Self.source("Sources/AetherRouteApp/TunnelManager+ConnectionLifecycle.swift")
        let recordFailureBody = try XCTUnwrap(
            Self.functionBody(named: "func recordFailure(", in: lifecycleSource)
        )
        XCTAssertTrue(
            recordFailureBody.contains("if let localized = error as? LocalizedConnectionError"),
            "recordFailure must extract LocalizedConnectionError.reason"
        )
        XCTAssertTrue(
            recordFailureBody.contains("\"stage=recordFailure context=\\(String(describing: context)) domain=\\(nsError.domain) code=\\(nsError.code) reason=\\(localized.reason)\""),
            "recordFailure must log reason token in diagnosticLog.failure"
        )

        let requiredLifecycleReasons = [
            "providerStoppedBeforeReady",
            "automaticReconnectExhausted",
            "disconnectionWatchdogTimeout",
            "connectionWatchdogTimeout",
        ]
        for token in requiredLifecycleReasons {
            XCTAssertTrue(
                lifecycleSource.contains("reason: \"\(token)\""),
                "TunnelManager+ConnectionLifecycle.swift missing reason token \(token)"
            )
        }

        let profilesSource = try Self.source("Sources/AetherRouteApp/TunnelManager+Profiles.swift")
        XCTAssertTrue(profilesSource.contains("reason: \"profileSwitchStopTimeout\""))
        XCTAssertTrue(profilesSource.contains("reason: \"profileActivationConnectFailed\""))
    }

    func testDiagnosticLogVerboseSuppressionAndFlushDNSCacheWireRejection() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("provider-obs-v371-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sink = RotatingLogSink(
            configuration: RotatingLogSink.Configuration(
                directoryURL: tempDir,
                baseName: "test-provider"
            )
        )

        let activeLevel = OSAllocatedUnfairLock(initialState: DiagnosticLogLevel.standard)
        let log = DiagnosticLog(
            category: "tunnelRuntime",
            sink: sink,
            levelProvider: { activeLevel.withLock { $0 } }
        )

        log.verbose("stage=providerMessage response=unsupported request=flushDNSCache code=3")
        log.failure("stage=providerMessage response=failure request=select code=2")
        log.failure("stage=recordFailure context=provider domain=AetherRoute.LocalizedConnectionError code=1 reason=providerStoppedBeforeReady")

        let flushExpectation1 = expectation(description: "flush standard")
        sink.flush { flushExpectation1.fulfill() }
        await fulfillment(of: [flushExpectation1], timeout: 2)

        let standardTail = sink.tail(maximumBytes: 16_384)
        XCTAssertFalse(standardTail.contains("request=flushDNSCache"))
        XCTAssertTrue(standardTail.contains("stage=providerMessage response=failure request=select code=2"))
        XCTAssertTrue(standardTail.contains("stage=recordFailure context=provider domain=AetherRoute.LocalizedConnectionError code=1 reason=providerStoppedBeforeReady"))

        activeLevel.withLock { $0 = .verbose }
        log.verbose("stage=providerMessage response=unsupported request=flushDNSCache code=3")

        let flushExpectation2 = expectation(description: "flush verbose")
        sink.flush { flushExpectation2.fulfill() }
        await fulfillment(of: [flushExpectation2], timeout: 2)

        let verboseTail = sink.tail(maximumBytes: 16_384)
        XCTAssertTrue(verboseTail.contains("stage=providerMessage response=unsupported request=flushDNSCache code=3"))

        let rejectedClient = ProxySelectionProviderClient { _ in
            try ProxySelectionProviderMessageCodec.encode(response: .failure(.rejected))
        }
        do {
            try await rejectedClient.flushDNSCache()
            XCTFail("Expected .rejected error")
        } catch ProxySelectionProviderClientError.providerFailure(.rejected) {
            // Expected wire rejection compatibility
        }
    }
}
