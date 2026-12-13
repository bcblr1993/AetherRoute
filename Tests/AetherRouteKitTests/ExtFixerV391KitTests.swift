import Foundation
import XCTest
@testable import AetherRouteKit

final class ExtFixerV391KitTests: XCTestCase {
    // MARK: - Item 5: PacketTunnelOutputRingBuffer concurrent overflow eviction

    func testOutputRingBufferOverflowDuringInFlightWriteDoesNotDiscardNewerUnsentPackets() throws {
        var buffer = PacketTunnelOutputRingBuffer(capacity: 8, maxBatchRetries: 1)
        for index in 0..<8 {
            _ = buffer.enqueue(packet: Data([0x45, UInt8(index)]), ipVersion: 4, enableIPv6: false)
        }
        let slice = try XCTUnwrap(buffer.nextWriteSlice(maxBatchSize: 4))
        XCTAssertEqual(slice.packets.map { $0[1] }, [0, 1, 2, 3])

        // Concurrent enqueues evict packets 0 and 1 while packets 0..3 are in-flight.
        _ = buffer.enqueue(packet: Data([0x45, 8]), ipVersion: 4, enableIPv6: false)
        _ = buffer.enqueue(packet: Data([0x45, 9]), ipVersion: 4, enableIPv6: false)

        // With headSequence tracking on WriteSlice, only the un-evicted suffix (2,3) is consumed.
        let disposition = buffer.completeWriteSlice(succeeded: true, slice: slice)
        XCTAssertEqual(disposition, .continueImmediately)

        let next = try XCTUnwrap(buffer.nextWriteSlice(maxBatchSize: 8))
        XCTAssertEqual(
            next.packets.map { $0[1] },
            [4, 5, 6, 7, 8, 9],
            "Overflow eviction during an in-flight write must not discard newer unsent packets 4 & 5"
        )

        // When the entire in-flight slice was already evicted by newer packets, completeWriteSlice
        // must not consume any newer packet AND must return .continueImmediately (not .drained).
        var fullEvictBuffer = PacketTunnelOutputRingBuffer(capacity: 4, maxBatchRetries: 0)
        for index in 0..<4 {
            _ = fullEvictBuffer.enqueue(packet: Data([0x45, UInt8(index)]), ipVersion: 4, enableIPv6: false)
        }
        let staleSlice = try XCTUnwrap(fullEvictBuffer.nextWriteSlice(maxBatchSize: 2))
        for index in 4..<6 {
            _ = fullEvictBuffer.enqueue(packet: Data([0x45, UInt8(index)]), ipVersion: 4, enableIPv6: false)
        }
        // Packets 0 & 1 were evicted; ring now holds [2, 3, 4, 5].
        XCTAssertEqual(
            fullEvictBuffer.completeWriteSlice(succeeded: false, slice: staleSlice),
            .continueImmediately
        )
        XCTAssertEqual(fullEvictBuffer.droppedPoisonPacketCount, 0)
        let remaining = try XCTUnwrap(fullEvictBuffer.nextWriteSlice(maxBatchSize: 4))
        XCTAssertEqual(remaining.packets.map { $0[1] }, [2, 3, 4, 5])
    }

    // MARK: - Item 8: DNS GeoSite / Country MMDB resource requirement detection

    func testDNSNameserverPolicyAndFallbackFilterDetectRoutingDatabaseRequirements() {
        let blockYAML = """
        dns:
          enable: true
          nameserver-policy:
            'geosite:cn,geosite:apple':
              - 223.5.5.5
          fallback-filter:
            geoip: true
            geoip-code: CN
        rules:
          - MATCH,PROXY
        """
        let blockSummary = ProfileConfigurationInspector.inspect(yaml: blockYAML)
        XCTAssertTrue(blockSummary.requiresGeoSiteDatabase, "Block dns.nameserver-policy geosite: must require GeoSite.dat")
        XCTAssertTrue(blockSummary.requiresCountryMMDB, "Block dns.fallback-filter.geoip: true must require Country.mmdb")
        XCTAssertEqual(blockSummary.requiredRoutingResources, [.countryMMDB, .geoSite])

        let blockFallbackGeositeYAML = """
        dns:
          enable: true
          fallback-filter:
            geoip: false
            geosite:
              - gfw
        rules:
          - MATCH,PROXY
        """
        let blockFallbackGeositeSummary = ProfileConfigurationInspector.inspect(yaml: blockFallbackGeositeYAML)
        XCTAssertFalse(blockFallbackGeositeSummary.requiresCountryMMDB)
        XCTAssertTrue(blockFallbackGeositeSummary.requiresGeoSiteDatabase, "Block dns.fallback-filter.geosite must require GeoSite.dat")

        let flowYAML = """
        dns: {enable: true, nameserver-policy: {'geosite:cn': 223.5.5.5}, fallback-filter: {geoip: true, geosite: [gfw]}}
        rules: [MATCH, PROXY]
        """
        let flowSummary = ProfileConfigurationInspector.inspect(yaml: flowYAML)
        XCTAssertTrue(flowSummary.requiresGeoSiteDatabase, "Flow dns.nameserver-policy/fallback-filter geosite must require GeoSite.dat")
        XCTAssertTrue(flowSummary.requiresCountryMMDB, "Flow dns.fallback-filter.geoip: true must require Country.mmdb")

        let jsonProfile = """
        {
          "dns": {
            "enable": true,
            "nameserver-policy": { "geosite:cn": ["223.5.5.5"] },
            "fallback-filter": { "geoip": true, "geosite": ["gfw"] }
          },
          "rules": ["MATCH,PROXY"]
        }
        """
        let jsonSummary = ProfileConfigurationInspector.inspect(yaml: jsonProfile)
        XCTAssertTrue(jsonSummary.requiresGeoSiteDatabase, "JSON dns geosite must require GeoSite.dat")
        XCTAssertTrue(jsonSummary.requiresCountryMMDB, "JSON dns fallback-filter.geoip: true must require Country.mmdb")
    }

    // MARK: - Item 9: BypassPolicy & DomesticRoutingOptimizer YAML edge cases

    func testBypassPolicyHandlesInlineCommentsAndSiblingListsUnderDNS() throws {
        let policy = try BypassPolicy(rules: [
            try BypassRule.parse("corp.internal"),
        ]).validated()
        let yaml = """
        dns: # dns comment
          enable: true
          fake-ip-filter: # filter comment
            - '*.lan'
          nameserver:
            - '+.corp.internal'
        rules: # rules comment
          - MATCH,PROXY
        """
        let updated = policy.applyingPacketTunnelDomainBypass(to: yaml)

        // Must NOT duplicate `rules:` section at EOF!
        XCTAssertEqual(
            updated.components(separatedBy: "\n").filter { $0.hasPrefix("rules:") }.count,
            1,
            "Must match existing `rules: # rules comment` instead of appending a duplicate rules: key:\n\(updated)"
        )
        // Must NOT treat `nameserver:` entries as existing `fake-ip-filter:` entries!
        let lines = updated.components(separatedBy: "\n")
        let filterIdx = lines.firstIndex { $0.contains("fake-ip-filter:") }
        let nameserverIdx = lines.firstIndex { $0.contains("nameserver:") }
        XCTAssertNotNil(filterIdx)
        XCTAssertNotNil(nameserverIdx)
        if let filterIdx, let nameserverIdx {
            let filterSection = lines[(filterIdx + 1)..<nameserverIdx].joined(separator: "\n")
            XCTAssertTrue(
                filterSection.contains("'+.corp.internal'"),
                "Must inject '+.corp.internal' into fake-ip-filter even when another DNS list has it:\n\(updated)"
            )
        }
        XCTAssertTrue(updated.contains("DOMAIN-SUFFIX,corp.internal,DIRECT"))
    }

    func testDomesticRoutingOptimizerHandlesFlowDNSNestedUnknownBlocksAndSingleQuotes() throws {
        let flowDNSYAML = """
        dns: {enable: true, ipv6: true, nameserver: [223.5.5.5], fake-ip-filter: ['*.corp.local'], nameserver-policy: {'+.corp.local': 10.0.0.53}}
        proxies:
          - {name: S1, type: socks5, server: 127.0.0.1, port: 1080}
        rules:
          - MATCH,S1
        """
        let optimizedFlow = DomesticRoutingOptimizer.optimizedProfile(for: flowDNSYAML)
        XCTAssertTrue(optimizedFlow.contains("ipv6: true"), "Flow dns: { ... } properties must survive:\n\(optimizedFlow)")
        XCTAssertTrue(optimizedFlow.contains("'*.corp.local'"), "Flow dns fake-ip-filter must survive:\n\(optimizedFlow)")
        XCTAssertTrue(optimizedFlow.contains("'+.corp.local': 10.0.0.53"), "Flow dns nameserver-policy must survive:\n\(optimizedFlow)")

        let nestedUnknownBlockYAML = """
        dns:
          enable: true
          proxy-server-nameserver-policy:
            '+.corp.internal':
              - 10.0.0.53
              - 10.0.0.54
          fake-ip-filter:
            - "o'reilly.example"
          nameserver-policy:
            "o'reilly.example": 10.0.0.53
        proxies:
          - {name: S1, type: socks5, server: 127.0.0.1, port: 1080}
        rules:
          - MATCH,S1
        """
        let optimizedNested = DomesticRoutingOptimizer.optimizedProfile(
            for: nestedUnknownBlockYAML
        )
        // Nested list items under `'+.corp.internal':` must remain deeper than `'+.corp.internal':` (6 spaces vs 4 spaces)
        XCTAssertTrue(
            optimizedNested.contains("    '+.corp.internal':\n      - 10.0.0.53\n      - 10.0.0.54"),
            "Nested unknown DNS block must preserve relative indentation:\n\(optimizedNested)"
        )
        // Single quotes in fake-ip-filter and nameserver-policy must be YAML-escaped as ''
        XCTAssertTrue(
            optimizedNested.contains("    - 'o''reilly.example'"),
            "Single quote in fake-ip-filter must be escaped:\n\(optimizedNested)"
        )
        XCTAssertTrue(
            optimizedNested.contains("    'o''reilly.example': 10.0.0.53"),
            "Single quote in nameserver-policy key must be escaped:\n\(optimizedNested)"
        )
        try ProfileImportValidator.validate(data: Data(optimizedNested.utf8))
    }

    // MARK: - Item 11: ProfileCertificateAuthorityInliner path confinement & private key rejection

    func testCAInlinerRejectsRelativePathTraversalAndPrivateKeys() throws {
        let cert = """
        -----BEGIN CERTIFICATE-----
        MIIBszCCAVmgAwIBAgIUTEST
        -----END CERTIFICATE-----
        """
        let combinedPEM = """
        -----BEGIN CERTIFICATE-----
        MIIBszCCAVmgAwIBAgIUTEST
        -----END CERTIFICATE-----
        -----BEGIN PRIVATE KEY-----
        MIIEvgIBADANBgkqhkiG9w0BAQEFAASCBKgwggSkAgEAAoIBAQTESTSECRETKEY
        -----END PRIVATE KEY-----
        """
        let directory = URL(fileURLWithPath: "/profiles/workspace", isDirectory: true)
        let files: [String: String] = [
            "/profiles/secret.pem": cert,
            "/profiles/workspace/combined.pem": combinedPEM,
            "/profiles/workspace/certs/valid.pem": cert,
        ]
        let profile = """
        proxies:
          - name: escape
            type: hysteria2
            ca: ../secret.pem
          - name: combined
            type: tuic
            ca: combined.pem
          - name: valid
            type: hysteria2
            ca: certs/valid.pem
        """

        let outcome = ProfileCertificateAuthorityInliner.inline(
            Data(profile.utf8),
            relativeTo: directory,
            readFile: { url in
                guard let content = files[url.standardizedFileURL.path] else {
                    throw CocoaError(.fileReadNoSuchFile)
                }
                return Data(content.utf8)
            }
        )
        let yaml = try XCTUnwrap(String(data: outcome.data, encoding: .utf8))

        XCTAssertTrue(outcome.unreadablePaths.contains("../secret.pem"), "Relative ../ escape must be rejected")
        XCTAssertTrue(yaml.contains("ca: ../secret.pem"), "Escaped path must not be inlined")
        XCTAssertFalse(yaml.contains("PRIVATE KEY"), "Private key block must NEVER be embedded into profile YAML")
        XCTAssertFalse(yaml.contains("TESTSECRETKEY"), "Private key contents must NEVER be embedded into profile YAML")
        XCTAssertTrue(outcome.unreadablePaths.contains("combined.pem"), "PEM containing PRIVATE KEY must be rejected")
        XCTAssertFalse(yaml.contains("ca: certs/valid.pem"), "Valid certificate inside profile directory must still be inlined")
    }

    // MARK: - Item 10: PhysicalUplinkDetector router preference

    func testPhysicalUplinkDetectorPrefersActiveInterfaceWithConfiguredRouter() {
        let localEthernet = PhysicalUplink(name: "en5", index: 12)
        let wifiWithGateway = PhysicalUplink(name: "en0", index: 14)

        let selected = PhysicalUplinkDetector.selectPreferredUplink(from: [
            PhysicalUplinkDetector.UplinkCandidate(
                uplink: localEthernet,
                explicitLinkActive: true,
                hasRoutablePhysicalAddresses: true,
                hasConfiguredRouter: false
            ),
            PhysicalUplinkDetector.UplinkCandidate(
                uplink: wifiWithGateway,
                explicitLinkActive: true,
                hasRoutablePhysicalAddresses: true,
                hasConfiguredRouter: true
            ),
        ])
        XCTAssertEqual(selected, wifiWithGateway, "Active NIC with Router must beat higher-ServiceOrder gateway-less NIC")

        // Fallback: if no active NIC reports a Router, preserve ServiceOrder priority.
        let fallback = PhysicalUplinkDetector.selectPreferredUplink(from: [
            PhysicalUplinkDetector.UplinkCandidate(
                uplink: localEthernet,
                explicitLinkActive: true,
                hasRoutablePhysicalAddresses: true,
                hasConfiguredRouter: false
            ),
            PhysicalUplinkDetector.UplinkCandidate(
                uplink: wifiWithGateway,
                explicitLinkActive: true,
                hasRoutablePhysicalAddresses: true,
                hasConfiguredRouter: false
            ),
        ])
        XCTAssertEqual(fallback, localEthernet)

        // Fallback pass without explicit Link dictionary prefers one with a Router.
        let hotspotNoRouter = PhysicalUplink(name: "pdp_ip0", index: 20)
        let hotspotWithRouter = PhysicalUplink(name: "pdp_ip1", index: 21)
        let eligiblePreferred = PhysicalUplinkDetector.selectPreferredUplink(from: [
            PhysicalUplinkDetector.UplinkCandidate(
                uplink: hotspotNoRouter,
                explicitLinkActive: nil,
                hasRoutablePhysicalAddresses: true,
                hasConfiguredRouter: false
            ),
            PhysicalUplinkDetector.UplinkCandidate(
                uplink: hotspotWithRouter,
                explicitLinkActive: nil,
                hasRoutablePhysicalAddresses: true,
                hasConfiguredRouter: true
            ),
        ])
        XCTAssertEqual(eligiblePreferred, hotspotWithRouter)
    }

    // MARK: - Item 1: UplinkResetLedger after emergency rebuild in .exhausted

    func testUplinkResetLedgerUnblocksHealthProbeOnceExhaustedRebuildRecordsResetCompleted() {
        var ledger = UplinkResetLedger()
        ledger.runStarted(reason: "engineUnexpectedExit")
        ledger.invalidate()

        // Before recording resetCompleted for the active uplink, needsReset is true
        // so PacketTunnelProvider.dataPathIsHealthy() short-circuits to false without probing.
        XCTAssertTrue(ledger.needsReset(interfaceIndex: 14, signature: "en0:192.168.1.10"))

        ledger.resetCompleted(interfaceIndex: 14, signature: "en0:192.168.1.10")
        XCTAssertFalse(
            ledger.needsReset(interfaceIndex: 14, signature: "en0:192.168.1.10"),
            "Recording resetCompleted after emergency rebuild must unblock dataPathIsHealthy()"
        )
        XCTAssertTrue(
            ledger.needsReset(interfaceIndex: 15, signature: "en5:192.168.50.2"),
            "A different uplink must still require reset"
        )
    }

    // MARK: - Item 3: AsyncSerialOperationGate.performSynchronously serialization & timeout

    func testAsyncSerialOperationGatePerformSynchronouslySerializesWithReloadAndHandlesTimeout() {
        final class LockedState: @unchecked Sendable {
            private let lock = NSLock()
            var events: [String] = []
            var activeRecipeVersion = 1

            func append(_ event: String) {
                lock.lock()
                events.append(event)
                lock.unlock()
            }

            func setVersion(_ version: Int) {
                lock.lock()
                activeRecipeVersion = version
                lock.unlock()
            }

            func version() -> Int {
                lock.lock()
                defer { lock.unlock() }
                return activeRecipeVersion
            }

            func snapshotEvents() -> [String] {
                lock.lock()
                defer { lock.unlock() }
                return events
            }
        }

        let gate = AsyncSerialOperationGate()
        let state = LockedState()
        let reloadEntered = DispatchSemaphore(value: 0)
        let allowReloadFinish = DispatchSemaphore(value: 0)

        // 1. In-flight reload holds reloadGate until network settings + recipe commit finish.
        gate.enqueue { finish in
            state.append("reload-begin")
            reloadEntered.signal()
            DispatchQueue.global().async {
                _ = allowReloadFinish.wait(timeout: .now() + 2.0)
                state.setVersion(2)
                state.append("reload-commit-v2")
                finish()
            }
        }
        XCTAssertEqual(reloadEntered.wait(timeout: .now() + 2.0), .success)

        // 2. Concurrent recovery rebuild waits on reloadGate and must observe v2, never stale v1.
        let rebuildDone = expectation(description: "serialized recovery rebuild finishes after reload")
        DispatchQueue.global().async {
            let observedVersion = gate.performSynchronously(timeout: 2.0) {
                let version = state.version()
                state.append("rebuild-saw-v\(version)")
                return version
            }
            XCTAssertEqual(observedVersion, 2)
            rebuildDone.fulfill()
        }

        Thread.sleep(forTimeInterval: 0.05)
        XCTAssertEqual(state.snapshotEvents(), ["reload-begin"], "Recovery rebuild must wait until reload releases gate")
        allowReloadFinish.signal()
        wait(for: [rebuildDone], timeout: 2.0)
        XCTAssertEqual(state.snapshotEvents(), ["reload-begin", "reload-commit-v2", "rebuild-saw-v2"])

        // 3. Timed-out performSynchronously must neither execute late nor stall subsequent operations.
        let blockerEntered = DispatchSemaphore(value: 0)
        let releaseBlocker = DispatchSemaphore(value: 0)
        gate.enqueue { finish in
            blockerEntered.signal()
            DispatchQueue.global().async {
                _ = releaseBlocker.wait(timeout: .now() + 2.0)
                finish()
            }
        }
        XCTAssertEqual(blockerEntered.wait(timeout: .now() + 2.0), .success)

        let timedOutResult: Bool? = gate.performSynchronously(timeout: 0.05) {
            state.append("timed-out-should-never-run")
            return true
        }
        XCTAssertNil(timedOutResult)

        let subsequentDone = expectation(description: "subsequent operation runs after timed-out waiter drains")
        gate.enqueue { finish in
            state.append("subsequent-ran")
            finish()
            subsequentDone.fulfill()
        }
        releaseBlocker.signal()
        wait(for: [subsequentDone], timeout: 2.0)
        XCTAssertFalse(state.snapshotEvents().contains("timed-out-should-never-run"))
        XCTAssertTrue(state.snapshotEvents().contains("subsequent-ran"))
    }
}
