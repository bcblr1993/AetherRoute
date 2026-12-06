@testable import AetherRouteKit
import Foundation
import XCTest

final class ProxySelectionProviderMessageTests: XCTestCase {
    func testRawSelectorLatencyCapacityUsesProtocolBoundInsteadOfEnvelope() {
        XCTAssertEqual(
            ProxySelectionProviderMessageCodec
                .maximumSelectorLatencyPayloadBytes(memberCount: 0),
            8
        )
        XCTAssertEqual(
            ProxySelectionProviderMessageCodec
                .maximumSelectorLatencyPayloadBytes(memberCount: 1),
            1_040
        )
        XCTAssertEqual(
            ProxySelectionProviderMessageCodec
                .maximumSelectorLatencyPayloadBytes(memberCount: 64),
            66_056
        )
        XCTAssertNil(
            ProxySelectionProviderMessageCodec
                .maximumSelectorLatencyPayloadBytes(memberCount: -1)
        )
        XCTAssertNil(
            ProxySelectionProviderMessageCodec
                .maximumSelectorLatencyPayloadBytes(
                    memberCount: ProxySelectionProviderMessageCodec
                        .maximumMemberCount
                )
        )
    }

    func testRequestRoundTripsSnapshotAndSelection() throws {
        let requests: [ProxySelectionProviderRequest] = [
            .snapshot(group: "Balanced"),
            .select(group: "Balanced", member: "Tokyo · Reality"),
            .latency(
                group: "Balanced",
                url: "https://example.invalid/generate_204",
                timeoutMilliseconds: 5_000
            ),
            .activeLatency(
                group: "Balanced",
                url: "https://example.invalid/generate_204",
                timeoutMilliseconds: 5_000
            ),
            .telemetry(maximumConnections: 50),
            .diagnostics,
            .setRoutingMode(.rule),
            .setRoutingMode(.global),
            .setRoutingMode(.direct),
            .resetNetwork,
            .reloadProfile(Data()),
            .reloadProfile(Data([1, 2, 3, 4])),
        ]
        for request in requests {
            XCTAssertEqual(
                try ProxySelectionProviderMessageCodec.decodeRequest(
                    ProxySelectionProviderMessageCodec.encode(request: request)
                ),
                request
            )
        }
    }

    func testReloadProfilePayloadCodecRoundTrip() throws {
        let payload = ReloadProfilePayload(
            profileYAML: "proxies:\n  - name: test\n    type: direct\n",
            routingMode: .rule,
            bypassPolicy: BypassPolicy(rules: []),
            dnsPolicy: .inherited,
            proxySelections: ["GLOBAL": "test"]
        )
        let encoded = try ReloadProfilePayloadCodec.encode(payload)
        let decoded = try ReloadProfilePayloadCodec.decode(encoded)
        XCTAssertEqual(decoded, payload)
    }

    func testReloadProfilePayloadCodecCompressesLargeSubscriptionPayloadsWithoutThrowingTooLarge() throws {
        var lines: [String] = ["proxies:"]
        for idx in 1...400 {
            lines.append("  - {name: 'Node-\(idx)', type: vless, server: node\(idx).example.com, port: 443, uuid: 00000000-0000-0000-0000-000000000000, tls: true}")
        }
        lines.append("rules:")
        for idx in 1...12_000 {
            lines.append("  - DOMAIN-SUFFIX,service-\(idx)-corporate-cdn.example.com,DIRECT")
        }
        lines.append("  - MATCH,DIRECT")
        let largeYAML = lines.joined(separator: "\n") + "\n"
        XCTAssertGreaterThan(
            largeYAML.utf8.count,
            ReloadProfilePayloadCodec.maximumPayloadBytes,
            "Fixture YAML must exceed raw 512 KiB limit to exercise live-reload compression"
        )

        let payload = ReloadProfilePayload(
            profileYAML: largeYAML,
            routingMode: .rule,
            bypassPolicy: BypassPolicy(rules: []),
            dnsPolicy: .inherited,
            proxySelections: ["GLOBAL": "Node-1"]
        )
        let encoded = try ReloadProfilePayloadCodec.encode(payload)
        XCTAssertLessThanOrEqual(encoded.count, ReloadProfilePayloadCodec.maximumPayloadBytes)

        let wireMessage = try ProxySelectionProviderMessageCodec.encode(
            request: .reloadProfile(encoded)
        )
        let decodedRequest = try ProxySelectionProviderMessageCodec.decodeRequest(wireMessage)
        guard case let .reloadProfile(decodedPayloadData) = decodedRequest else {
            XCTFail("Expected .reloadProfile request")
            return
        }
        let decoded = try ReloadProfilePayloadCodec.decode(decodedPayloadData)
        XCTAssertEqual(decoded, payload)
    }

    func testProfileReloadedResponseRoundTrips() throws {
        let encoded = try ProxySelectionProviderMessageCodec.encode(
            response: .profileReloaded
        )
        XCTAssertEqual(encoded.count, 16)
        XCTAssertEqual(
            try ProxySelectionProviderMessageCodec.decodeResponse(encoded),
            .profileReloaded
        )
    }

    func testNetworkResetResponseRoundTrips() throws {
        let encoded = try ProxySelectionProviderMessageCodec.encode(
            response: .networkReset
        )
        XCTAssertEqual(encoded.count, 16)
        XCTAssertEqual(
            try ProxySelectionProviderMessageCodec.decodeResponse(encoded),
            .networkReset
        )
    }

    func testRoutingModeResponseRoundTripsAndRejectsUnknownCode() throws {
        for mode in RoutingMode.allCases {
            var encoded = try ProxySelectionProviderMessageCodec.encode(
                response: .routingMode(mode)
            )
            XCTAssertEqual(encoded.count, 16)
            XCTAssertEqual(
                try ProxySelectionProviderMessageCodec.decodeResponse(encoded),
                .routingMode(mode)
            )
            encoded[5] = 3
            XCTAssertThrowsError(
                try ProxySelectionProviderMessageCodec.decodeResponse(encoded)
            )
        }
    }

    func testRequestRejectsUnknownOperationNULAndTrailingBytes() throws {
        var unknown = try ProxySelectionProviderMessageCodec.encode(
            request: .snapshot(group: "Route")
        )
        unknown[4] = 99
        XCTAssertThrowsError(
            try ProxySelectionProviderMessageCodec.decodeRequest(unknown)
        )

        var trailing = try ProxySelectionProviderMessageCodec.encode(
            request: .snapshot(group: "Route")
        )
        trailing.append(0)
        XCTAssertThrowsError(
            try ProxySelectionProviderMessageCodec.decodeRequest(trailing)
        )

        XCTAssertThrowsError(
            try ProxySelectionProviderMessageCodec.encode(
                request: .snapshot(group: "Route\0Hidden")
            )
        )
    }

    func testSnapshotResponseRoundTripsVerifiedSelection() throws {
        let state = ProxySelectionState(
            selectedMember: "Singapore",
            members: ["DIRECT", "Singapore", "Tokyo"]
        )
        let encoded = try ProxySelectionProviderMessageCodec.encode(
            response: .snapshot(state)
        )
        XCTAssertEqual(
            try ProxySelectionProviderMessageCodec.decodeResponse(encoded),
            .snapshot(state)
        )
    }

    func testFailureResponseRoundTripsWithoutDetailLeakage() throws {
        for failure in [
            ProxySelectionProviderFailure.invalidRequest,
            .unavailable,
            .rejected,
            .responseTooLarge,
            .internalFailure,
        ] {
            let encoded = try ProxySelectionProviderMessageCodec.encode(
                response: .failure(failure)
            )
            XCTAssertEqual(encoded.count, 16)
            XCTAssertEqual(
                try ProxySelectionProviderMessageCodec.decodeResponse(encoded),
                .failure(failure)
            )
        }
    }

    func testLatencyResponseRoundTripsFailuresAndMeasurements() throws {
        let state = ProxyLatencyState(
            results: [
                ProxyLatencyResult(member: "Edge A", delayMilliseconds: 19),
                ProxyLatencyResult(member: "Edge B", delayMilliseconds: nil),
            ]
        )
        let encoded = try ProxySelectionProviderMessageCodec.encode(
            response: .latency(state)
        )
        XCTAssertEqual(
            try ProxySelectionProviderMessageCodec.decodeResponse(encoded),
            .latency(state)
        )

        XCTAssertThrowsError(
            try ProxySelectionProviderMessageCodec.encode(
                request: .latency(
                    group: "Route",
                    url: "file:///private/etc/hosts",
                    timeoutMilliseconds: 5_000
                )
            )
        )
    }

    func testTelemetryResponseRoundTripsWithoutSourceIdentityFields() throws {
        let state = NetworkTelemetrySnapshot(
            uploadBytesPerSecond: 100,
            downloadBytesPerSecond: 200,
            uploadTotal: 300,
            downloadTotal: 400,
            memoryBytes: 500,
            connections: [
                ConnectionTelemetry(
                    transport: .udp,
                    destination: "dns.example",
                    destinationPort: 53,
                    uploadTotal: 10,
                    downloadTotal: 20,
                    startedAtUnixMilliseconds: 30,
                    rule: "Match",
                    rulePayload: "",
                    proxyChain: "DIRECT"
                ),
            ]
        )
        let encoded = try ProxySelectionProviderMessageCodec.encode(
            response: .telemetry(state)
        )
        XCTAssertEqual(
            try ProxySelectionProviderMessageCodec.decodeResponse(encoded),
            .telemetry(state)
        )
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("sourceIP"))
    }

    func testDiagnosticsResponseIsFixedSizeAndRejectsTrailingData() throws {
        let snapshot = ProviderDiagnosticSnapshot(
            startupFailureCount: 1,
            networkSettingsFailureCount: 2,
            invalidControlRequestCount: 3,
            unavailableControlRequestCount: 4,
            rejectedControlRequestCount: 5,
            oversizedControlResponseCount: 6,
            internalControlFailureCount: 7,
            flowAdmissionFailureCount: 8
        )
        var encoded = try ProxySelectionProviderMessageCodec.encode(
            response: .diagnostics(snapshot)
        )
        XCTAssertEqual(encoded.count, 80)
        XCTAssertEqual(
            try ProxySelectionProviderMessageCodec.decodeResponse(encoded),
            .diagnostics(snapshot)
        )

        encoded.append(0)
        XCTAssertThrowsError(
            try ProxySelectionProviderMessageCodec.decodeResponse(encoded)
        )
    }

    func testDiagnosticsResponseCarriesDataPlaneCounters() throws {
        let core = try DataPlaneDiagnosticSnapshot(values: Array(0..<12).map(UInt64.init))
        let snapshot = ProviderDiagnosticSnapshot(dataPlane: core)
        let encoded = try ProxySelectionProviderMessageCodec.encode(
            response: .diagnostics(snapshot)
        )
        XCTAssertEqual(encoded.count, 128)
        XCTAssertEqual(
            try ProxySelectionProviderMessageCodec.decodeResponse(encoded),
            .diagnostics(snapshot)
        )
        XCTAssertEqual(core.fakeIpMappingMissingCount, 10)
        XCTAssertEqual(core.tcpConnectErrorCount, 7)
    }

    func testResponseRejectsInvalidSelectionAndOversizedNames() throws {
        XCTAssertThrowsError(
            try ProxySelectionProviderMessageCodec.encode(
                response: .snapshot(
                    ProxySelectionState(
                        selectedMember: "Missing",
                        members: ["DIRECT"]
                    )
                )
            )
        )
        XCTAssertThrowsError(
            try ProxySelectionProviderMessageCodec.encode(
                request: .snapshot(group: String(repeating: "x", count: 1_025))
            )
        )

        var invalidIndex = try ProxySelectionProviderMessageCodec.encode(
            response: .snapshot(
                ProxySelectionState(selectedMember: nil, members: ["DIRECT"])
            )
        )
        invalidIndex.replaceSubrange(8..<12, with: [0, 0, 0, 2])
        XCTAssertThrowsError(
            try ProxySelectionProviderMessageCodec.decodeResponse(invalidIndex)
        )
    }

    /// Probes of dead nodes miss their reply deadline by design; only a
    /// control message going unanswered may count toward restarting the
    /// provider (1.9.1: an all-dead subscription restarted the extension and
    /// dropped direct connections too).
    func testOnlyControlMessagesCountTowardUnresponsiveProvider() throws {
        let probes: [ProxySelectionProviderRequest] = [
            .latency(group: "Route", url: "https://www.gstatic.com/generate_204", timeoutMilliseconds: 5_000),
            .activeLatency(group: "Route", url: "https://www.gstatic.com/generate_204", timeoutMilliseconds: 5_000),
        ]
        for request in probes {
            let data = try ProxySelectionProviderMessageCodec.encode(request: request)
            XCTAssertEqual(ProviderMessageClass.of(messageData: data), .probe)
            XCTAssertFalse(
                ProviderMessageClass.of(messageData: data).countsTowardUnresponsiveProvider
            )
        }
        let controls: [ProxySelectionProviderRequest] = [
            .snapshot(group: "Route"),
            .telemetry(maximumConnections: 50),
            .select(group: "Route", member: "Tokyo"),
        ]
        for request in controls {
            let data = try ProxySelectionProviderMessageCodec.encode(request: request)
            XCTAssertTrue(
                ProviderMessageClass.of(messageData: data).countsTowardUnresponsiveProvider
            )
        }
        // An undecodable message is treated as control, the conservative side.
        XCTAssertTrue(
            ProviderMessageClass.of(messageData: Data([0xFF])).countsTowardUnresponsiveProvider
        )
    }

    func testHotReloadRulesRequestRoundTripsAndRejectsInvalidFlags() throws {
        let payload = Data([1, 2, 3, 4])
        for reloadOutbounds in [false, true] {
            let encoded = try ProxySelectionProviderMessageCodec.encode(
                request: .hotReloadRules(payload, reloadOutbounds: reloadOutbounds)
            )
            XCTAssertEqual(ProviderMessageClass.of(messageData: encoded), .control)
            XCTAssertEqual(
                try ProxySelectionProviderMessageCodec.decodeRequest(encoded),
                .hotReloadRules(payload, reloadOutbounds: reloadOutbounds)
            )
        }

        var invalidFlag = try ProxySelectionProviderMessageCodec.encode(
            request: .hotReloadRules(payload, reloadOutbounds: true)
        )
        invalidFlag[5] = 2
        XCTAssertThrowsError(
            try ProxySelectionProviderMessageCodec.decodeRequest(invalidFlag)
        )
    }

    func testMITMConfigAndHTTPCapturesMessagesRoundTrip() throws {
        let mitmPayload = Data("{\"enabled\":true}".utf8)
        let setReq = try ProxySelectionProviderMessageCodec.encode(request: .setMITMConfig(mitmPayload))
        XCTAssertEqual(ProviderMessageClass.of(messageData: setReq), .control)
        XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeRequest(setReq), .setMITMConfig(mitmPayload))

        let capReq = try ProxySelectionProviderMessageCodec.encode(request: .httpCaptures)
        XCTAssertEqual(ProviderMessageClass.of(messageData: capReq), .control)
        XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeRequest(capReq), .httpCaptures)

        let appliedResp = try ProxySelectionProviderMessageCodec.encode(response: .mitmConfigApplied)
        XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeResponse(appliedResp), .mitmConfigApplied)

        let capData = Data("[{\"id\":1}]".utf8)
        let capResp = try ProxySelectionProviderMessageCodec.encode(response: .httpCaptures(capData))
        XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeResponse(capResp), .httpCaptures(capData))
    }

    func testFlushDNSCacheMessageRoundTripAndClient() async throws {
        let reqData = try ProxySelectionProviderMessageCodec.encode(request: .flushDNSCache)
        XCTAssertEqual(ProviderMessageClass.of(messageData: reqData), .control)
        XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeRequest(reqData), .flushDNSCache)

        var badReserved = reqData
        badReserved[5] = 1
        XCTAssertThrowsError(try ProxySelectionProviderMessageCodec.decodeRequest(badReserved))

        let respData = try ProxySelectionProviderMessageCodec.encode(response: .dnsCacheFlushed)
        XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeResponse(respData), .dnsCacheFlushed)

        let okClient = ProxySelectionProviderClient { rawRequest in
            XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeRequest(rawRequest), .flushDNSCache)
            return try ProxySelectionProviderMessageCodec.encode(response: .dnsCacheFlushed)
        }
        try await okClient.flushDNSCache()

        let rejectedClient = ProxySelectionProviderClient { _ in
            try ProxySelectionProviderMessageCodec.encode(response: .failure(.rejected))
        }
        do {
            try await rejectedClient.flushDNSCache()
            XCTFail("Expected providerFailure(.rejected)")
        } catch ProxySelectionProviderClientError.providerFailure(.rejected) {
            // expected
        }
    }
}
