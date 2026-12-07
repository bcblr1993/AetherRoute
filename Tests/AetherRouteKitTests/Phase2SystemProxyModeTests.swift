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

    func testNetworkEngineModeExposesOnlyTransparentAndTUN() throws {
        XCTAssertEqual(NetworkEngineMode.allCases, [.transparent, .tun])
        XCTAssertNil(NetworkEngineMode(rawValue: "systemProxy"))
        XCTAssertNil(NetworkEngineMode(rawValue: "system-proxy"))
    }

    func testLegacySystemProxyEnginePreferenceSafelyFallsBackToTransparent() throws {
        XCTAssertEqual(NetworkEngineMode.decodeLegacyCompatible("systemProxy"), .transparent)
        XCTAssertEqual(NetworkEngineMode.decodeLegacyCompatible("system-proxy"), .transparent)
        XCTAssertEqual(NetworkEngineMode.decodeLegacyCompatible("system_proxy"), .transparent)
        XCTAssertEqual(NetworkEngineMode.decodeLegacyCompatible("transparent"), .transparent)
        XCTAssertEqual(NetworkEngineMode.decodeLegacyCompatible("tun"), .tun)
        XCTAssertNil(NetworkEngineMode.decodeLegacyCompatible("invalid-engine"))

        for legacyValue in ["systemProxy", "system-proxy", "system_proxy"] {
            let encoded = Data("\"\(legacyValue)\"".utf8)
            let decoded = try JSONDecoder().decode(NetworkEngineMode.self, from: encoded)
            XCTAssertEqual(decoded, .transparent)
        }

        let ruleJSON = Data(#"{"id":"00000000-0000-0000-0000-000000000001","isEnabled":true,"triggerKind":"wifiSSID","matchValue":"Corp-WiFi","action":{"setEngineMode":{"_0":"systemProxy"}}}"#.utf8)
        let rule = try JSONDecoder().decode(NetworkAutomationRule.self, from: ruleJSON)
        XCTAssertEqual(rule.action, .setEngineMode(.transparent))
    }

    func testURLSchemeControlRejectsRemovedSystemProxyEngine() throws {
        let url = try XCTUnwrap(URL(string: "aetherroute://engine?mode=systemProxy"))
        XCTAssertThrowsError(
            try ExternalSubscriptionLinkParser.parseAction(url, allowControlActions: true)
        )
    }

    func testSystemProxyDriverAndMainAppFlowBridgeDependencyAreRemoved() throws {
        let driverPath = repoRoot.appendingPathComponent("Sources/AetherRouteApp/SystemProxyEngineDriver.swift")
        XCTAssertFalse(FileManager.default.fileExists(atPath: driverPath.path), "SystemProxyEngineDriver.swift must be removed")

        let projectYML = try String(contentsOf: repoRoot.appendingPathComponent("project.yml"), encoding: .utf8)
        let appSectionStart = try XCTUnwrap(projectYML.range(of: "\n  AetherRoute:\n"))
        let testsSectionStart = try XCTUnwrap(projectYML.range(of: "\n  AetherRouteTests:\n", range: appSectionStart.upperBound..<projectYML.endIndex))
        let appTargetSlice = String(projectYML[appSectionStart.lowerBound..<testsSectionStart.lowerBound])
        XCTAssertFalse(appTargetSlice.contains("AetherRouteFlowCoreBridge"), "Main AetherRoute app target must not embed AetherRouteFlowCoreBridge")
        XCTAssertFalse(appTargetSlice.contains("AetherRouteTransparentProxySupport"), "Main AetherRoute app target must not embed AetherRouteTransparentProxySupport")
    }
}
