import Foundation
import XCTest
@testable import AetherRouteKit

final class Phase2SystemProxyModeTests: XCTestCase {
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testNetworkEngineModeIncludesSystemProxyWithoutSystemExtension() throws {
        XCTAssertTrue(NetworkEngineMode.allCases.contains(.systemProxy))
        XCTAssertEqual(NetworkEngineMode(rawValue: "systemProxy"), .systemProxy)
        XCTAssertFalse(NetworkEngineMode.systemProxy.requiresSystemExtension)
        XCTAssertTrue(NetworkEngineMode.transparent.requiresSystemExtension)
        XCTAssertTrue(NetworkEngineMode.tun.requiresSystemExtension)

        let encoded = try JSONEncoder().encode(NetworkEngineMode.systemProxy)
        let decoded = try JSONDecoder().decode(NetworkEngineMode.self, from: encoded)
        XCTAssertEqual(decoded, .systemProxy)
    }

    func testAutomationRuleSupportsSystemProxyEngineMode() throws {
        let rule = NetworkAutomationRule(
            triggerKind: .wifiSSID,
            matchValue: "Corp-WiFi",
            action: .setEngineMode(.systemProxy)
        )
        let validated = try rule.validated()
        let encoded = try JSONEncoder().encode(validated)
        let decoded = try JSONDecoder().decode(NetworkAutomationRule.self, from: encoded)
        XCTAssertEqual(decoded.action, .setEngineMode(.systemProxy))
    }

    func testURLSchemeControlParsesSystemProxyEngine() throws {
        let url = try XCTUnwrap(URL(string: "aetherroute://engine?mode=systemProxy"))
        let parsed = try ExternalSubscriptionLinkParser.parseAction(url, allowControlActions: true)
        XCTAssertEqual(parsed, .control(.setEngineMode(.systemProxy)))
    }

    func testProjectAndAppWireInProcessSystemProxyDriver() throws {
        let driverPath = repoRoot.appendingPathComponent("Sources/AetherRouteApp/SystemProxyEngineDriver.swift")
        XCTAssertTrue(FileManager.default.fileExists(atPath: driverPath.path), "SystemProxyEngineDriver.swift must exist")

        let projectYML = try String(contentsOf: repoRoot.appendingPathComponent("project.yml"), encoding: .utf8)
        XCTAssertTrue(projectYML.contains("AetherRouteFlowCoreBridge"), "project.yml must reference AetherRouteFlowCoreBridge")

        let lanProxySource = try String(
            contentsOf: repoRoot.appendingPathComponent("Sources/AetherRouteApp/LANProxyServer.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(
            lanProxySource.contains("protocol LANProxyOutboundTransport"),
            "LANProxyServer must expose pluggable LANProxyOutboundTransport for pure system proxy mode"
        )
    }
}
