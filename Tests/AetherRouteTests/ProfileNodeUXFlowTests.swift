import AetherRouteKit
import Foundation
import SwiftUI

// MARK: - Standalone Compilation Shims (UI-owned types excluded from standalone target)

enum AetherVisual {
    static let portalLight = Color.blue
    static let portalMid = Color.blue
    static let dynamicThemeAccent = Color.blue
    static let sMicro: CGFloat = 2
    static let s1: CGFloat = 4
    static let sCompact: CGFloat = 6
    static let s2: CGFloat = 8
    static let sRow: CGFloat = 10
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let badgeRadius: CGFloat = 4
    static let controlRadius: CGFloat = 6
    static let cardRadius: CGFloat = 10
    static let panelFill = Color(nsColor: .quaternarySystemFill)
    static let glassPanelFill = Color(nsColor: .quaternarySystemFill)
    static let panelStroke = Color(nsColor: .separatorColor)
    static let cardFill = Color(nsColor: .tertiarySystemFill)
    static let cardStroke = Color(nsColor: .separatorColor)
    static let stageCanvasBackground = Color(nsColor: .windowBackgroundColor)
    static func tintFill(_ tint: Color) -> Color { tint.opacity(0.14) }
    static func tintWash(_ tint: Color) -> Color { tint.opacity(0.10) }
}

private struct AetherEffectiveWindowTransparencyKey: EnvironmentKey {
    static let defaultValue: Double = 0.35
}

extension EnvironmentValues {
    var aetherEffectiveWindowTransparency: Double {
        get { self[AetherEffectiveWindowTransparencyKey.self] }
        set { self[AetherEffectiveWindowTransparencyKey.self] = newValue }
    }
}

enum AetherWindowTransparencyMetrics {
    static func secondaryTextContrastBoost(for transparency: Double) -> Double {
        transparency > 0.60 ? 0.04 : 0.0
    }
}

@MainActor
final class AppAppearanceController {
    static let shared = AppAppearanceController()
    func apply(to _: NSWindow) {}
}

extension View {
    func aetherWindowTransparencyRoot() -> some View { self }
    func aetherLiveValue() -> some View {
        self.monospacedDigit().contentTransition(.identity)
    }
}

struct AetherWindowFrostedBackdropView: View {
    var body: some View { Color(nsColor: .windowBackgroundColor) }
}

struct AetherReadableTint: ShapeStyle {
    let color: Color
    func resolve(in environment: EnvironmentValues) -> Color { color }
}

enum AetherControlTier {
    case regular
    case compact
    case inline
}

struct AetherCompactLiquidSwitchToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .toggleStyle(.switch)
            .controlSize(.mini)
    }
}

struct AetherGlassCapsuleButtonStyle: ButtonStyle {
    let tier: AetherControlTier

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, AetherVisual.s3)
            .frame(minHeight: tier == .inline ? 26 : 32)
    }
}

extension ButtonStyle where Self == AetherGlassCapsuleButtonStyle {
    static func aetherGlassCapsule(tier: AetherControlTier = .compact) -> AetherGlassCapsuleButtonStyle {
        AetherGlassCapsuleButtonStyle(tier: tier)
    }
}

struct AetherGlassProminentButtonStyle: ButtonStyle {
    let tier: AetherControlTier
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, AetherVisual.s3)
            .frame(minHeight: tier == .inline ? 26 : 32)
    }
}

extension ButtonStyle where Self == AetherGlassProminentButtonStyle {
    static func aetherGlassProminent(
        tier: AetherControlTier = .regular,
        tint: Color = .blue
    ) -> AetherGlassProminentButtonStyle {
        AetherGlassProminentButtonStyle(tier: tier, tint: tint)
    }
}

@MainActor
final class MenuBarTrafficController {
    static let shared = MenuBarTrafficController()
    var isEnabled = false
    var onEnabledChanged: ((Bool) -> Void)?
    func reset() {}
    func updateTelemetry(upload: UInt64, download: UInt64) {}
}

enum UIResponsivenessProbe {
    static var shouldDeferLiveTelemetryTick: Bool { false }
}

@MainActor
final class AppWindowManager {
    static let shared = AppWindowManager()
    func showMainWindow() {}
}

extension AetherNodeProfileCompilerError {
    var localizedAppDescription: String { errorDescription ?? localizedDescription }
}

extension Error {
    var overrideMessage: String { localizedDescription }
}

extension Notification.Name {
    static let aetherRouteNavigateToSection = Notification.Name("AetherRoute.NavigateToSection")
}

// MARK: - Minimal Test Harness

private struct TestFailure: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() {
        throw TestFailure(message: message)
    }
}

private final class MockNetworkSetupExecutor: SystemProxyCommandExecuting, @unchecked Sendable {
    func run(executablePath: String, arguments: [String]) throws -> SystemProxyCommandOutput {
        if arguments == ["-listallnetworkservices"] {
            return SystemProxyCommandOutput(
                exitCode: 0,
                standardOutput: "An asterisk (*) denotes that a network service is disabled.\nWi-Fi\n",
                standardError: ""
            )
        }
        return SystemProxyCommandOutput(exitCode: 0, standardOutput: "", standardError: "")
    }
}

@MainActor
private func makeTestTunnel(
    reviewState: String? = "disconnected"
) -> (tunnel: TunnelManager, suiteName: String) {
    let suiteName = "com.aetherroute.profilenodeux.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    var env: [String: String] = [:]
    if let reviewState {
        env["AETHERROUTE_UI_REVIEW"] = reviewState
        env["AETHERROUTE_UI_REVIEW_PRIVACY"] = "accepted"
    }
    let configurator = SystemProxyConfigurator(
        executor: MockNetworkSetupExecutor(),
        defaults: defaults
    )
    let tunnel = TunnelManager(
        environment: env,
        privacyConsentStore: PrivacyConsentStore(defaults: defaults),
        routingModePreferenceStore: RoutingModePreferenceStore(defaults: defaults),
        connectionIntentStore: ConnectionIntentStore(defaults: defaults),
        systemProxyConfigurator: configurator,
        userDefaults: defaults
    )
    return (tunnel, suiteName)
}

private func cleanupDefaults(_ suiteName: String) {
    UserDefaults.standard.removePersistentDomain(forName: suiteName)
}

// MARK: - Test Suite

@main
enum ProfileNodeUXFlowTests {
    static func main() async {
        let tests: [(String, @MainActor () async throws -> Void)] = [
            ("testProjectionPopulatesInitialSelectionsForAllSelectGroupsAndGlobal", testProjectionPopulatesInitialSelectionsForAllSelectGroupsAndGlobal),
            ("testReviewProjectionPopulatesInitialSelectionsAndInstallUpdatesState", testReviewProjectionPopulatesInitialSelectionsAndInstallUpdatesState),
            ("testResolvedPrimaryNodeSelectionGroupAndActiveExitSummary", testResolvedPrimaryNodeSelectionGroupAndActiveExitSummary),
            ("testPreferredManualProxyGroupForCyclingPrefersUnwrappedNodeGroup", testPreferredManualProxyGroupForCyclingPrefersUnwrappedNodeGroup),
            ("testActivatingProfileIDTracksAndClears", testActivatingProfileIDTracksAndClears),
            ("testProfileSwitcherDisambiguatesDuplicateNamesWithSameHost", testProfileSwitcherDisambiguatesDuplicateNamesWithSameHost),
        ]

        var passed = 0
        for (name, body) in tests {
            do {
                try await body()
                passed += 1
                print("PASS \(name)")
            } catch {
                print("FAIL \(name): \(error)")
                exit(1)
            }
        }
        print("All \(passed)/\(tests.count) ProfileNodeUXFlowTests passed.")
    }

    private static let acl4ssrYAML = """
    proxies:
      - {name: "🇭🇰 香港 01", type: socks5, server: 127.0.0.1, port: 1080}
      - {name: "🇯🇵 日本 01", type: socks5, server: 127.0.0.1, port: 1081}
      - {name: "🇸🇬 新加坡 01", type: socks5, server: 127.0.0.1, port: 1082}
    proxy-groups:
      - {name: "🐟 漏网之鱼", type: select, proxies: ["🚀 节点选择", DIRECT, "♻️ 自动选择"]}
      - {name: "🚀 节点选择", type: select, proxies: ["♻️ 自动选择", "🇭🇰 香港 01", "🇯🇵 日本 01"]}
      - {name: "📺 流媒体", type: select, proxies: ["🇸🇬 新加坡 01", "🇯🇵 日本 01"]}
      - {name: "♻️ 自动选择", type: url-test, proxies: ["🇭🇰 香港 01", "🇯🇵 日本 01"]}
    rules:
      - DOMAIN,stream.example.com,📺 流媒体
      - MATCH,🐟 漏网之鱼
    """

    @MainActor
    private static func testProjectionPopulatesInitialSelectionsForAllSelectGroupsAndGlobal() async throws {
        let managed = ManagedProfile(
            profile: ActiveProfile(name: "ACL4SSR", yaml: acl4ssrYAML)
        )
        let catalog = ProfileCatalog(activeProfileID: managed.id, profiles: [managed])
        let projection = ProfileCatalogProjectionBuilder.production(
            catalog,
            globalOverride: ProfileOverride(),
            enableDomesticDirect: false,
            loadSavedDNSPolicy: { _ in nil },
            loadSavedSelections: { _ in
                [
                    "🚀 节点选择": "🇯🇵 日本 01",
                    "GLOBAL": "🇸🇬 新加坡 01",
                ]
            }
        )

        try expect(
            projection.initialProxySelections["🚀 节点选择"]?.selectedMember == "🇯🇵 日本 01",
            "Expected persisted selection for 🚀 节点选择 to be preserved"
        )
        try expect(
            projection.initialProxySelections["🐟 漏网之鱼"]?.selectedMember == "♻️ 自动选择",
            "Expected unpersisted select group 🐟 漏网之鱼 to default to automatic candidate via InitialProxySelectionPolicy, got \(String(describing: projection.initialProxySelections["🐟 漏网之鱼"]?.selectedMember))"
        )
        try expect(
            projection.initialProxySelections["📺 流媒体"]?.selectedMember == "🇸🇬 新加坡 01",
            "Expected unpersisted select group 📺 流媒体 to receive initial selection"
        )
        try expect(
            projection.initialProxySelections["♻️ 自动选择"] == nil,
            "Automatic url-test group must not be placed in initialProxySelections"
        )
        try expect(
            projection.initialProxySelections["GLOBAL"]?.selectedMember == "🇸🇬 新加坡 01",
            "Expected persisted GLOBAL selection to be preserved"
        )
        try expect(
            projection.initialProxySelections["GLOBAL"]?.members.contains("DIRECT") == true
                && projection.initialProxySelections["GLOBAL"]?.members.contains("🚀 节点选择") == true,
            "Expected GLOBAL members to use InitialProxySelectionPolicy.globalMembers"
        )
    }

    @MainActor
    private static func testReviewProjectionPopulatesInitialSelectionsAndInstallUpdatesState() async throws {
        let (tunnel, suiteName) = makeTestTunnel(reviewState: "disconnected")
        defer { cleanupDefaults(suiteName) }

        let managed = ManagedProfile(
            profile: ActiveProfile(name: "ACL4SSR", yaml: acl4ssrYAML)
        )
        let catalog = ProfileCatalog(activeProfileID: managed.id, profiles: [managed])
        let reviewProjection = ProfileCatalogProjectionBuilder.review(
            catalog,
            loadSavedSelections: { _ in ["🚀 节点选择": "🇭🇰 香港 01"] }
        )

        tunnel.installProfileProjection(reviewProjection)
        try expect(
            tunnel.proxySelections["🚀 节点选择"]?.selectedMember == "🇭🇰 香港 01",
            "installProfileProjection should seed proxySelections from initialProxySelections when disconnected"
        )
        try expect(
            tunnel.proxySelections["GLOBAL"]?.selectedMember == "🐟 漏网之鱼",
            "Expected GLOBAL default target to be primary outbound group when unpersisted"
        )

        // Connected + preserveConnectedRuntimeState must keep live proxySelections untouched
        tunnel.state = .connected
        let liveOverride = ProxySelectionState(
            selectedMember: "🇯🇵 日本 01",
            members: ["♻️ 自动选择", "🇭🇰 香港 01", "🇯🇵 日本 01"]
        )
        tunnel.proxySelections["🚀 节点选择"] = liveOverride
        tunnel.installProfileProjection(reviewProjection, preserveConnectedRuntimeState: true)
        try expect(
            tunnel.proxySelections["🚀 节点选择"] == liveOverride,
            "installProfileProjection(preserveConnectedRuntimeState: true) while connected must preserve live proxySelections"
        )
    }

    @MainActor
    private static func testResolvedPrimaryNodeSelectionGroupAndActiveExitSummary() async throws {
        let (tunnel, suiteName) = makeTestTunnel(reviewState: "disconnected")
        defer { cleanupDefaults(suiteName) }

        let managed = ManagedProfile(
            profile: ActiveProfile(name: "ACL4SSR", yaml: acl4ssrYAML)
        )
        let catalog = ProfileCatalog(activeProfileID: managed.id, profiles: [managed])
        let projection = ProfileCatalogProjectionBuilder.review(
            catalog,
            loadSavedSelections: { _ in
                [
                    "🐟 漏网之鱼": "🚀 节点选择",
                    "🚀 节点选择": "🇯🇵 日本 01",
                    "GLOBAL": "🇸🇬 新加坡 01",
                ]
            }
        )
        tunnel.installProfileProjection(projection)

        let staticResolved = tunnel.activeProfileSummary.flatMap {
            TunnelManager.resolvedPrimaryNodeSelectionGroup(in: $0)
        }
        try expect(
            staticResolved?.name == "🚀 节点选择",
            "Static resolvedPrimaryNodeSelectionGroup should unwrap ACL4SSR wrapper"
        )
        try expect(
            tunnel.resolvedPrimaryNodeSelectionGroup()?.name == "🚀 节点选择",
            "Instance resolvedPrimaryNodeSelectionGroup should return 🚀 节点选择"
        )

        tunnel.routingMode = .rule
        try expect(
            tunnel.resolvedActiveExitSummary() == "🇯🇵 日本 01",
            "Rule mode active exit summary should resolve through 🐟 漏网之鱼 -> 🚀 节点选择 -> 🇯🇵 日本 01, got \(String(describing: tunnel.resolvedActiveExitSummary()))"
        )

        tunnel.routingMode = .global
        try expect(
            tunnel.resolvedActiveExitSummary() == "🇸🇬 新加坡 01",
            "Global mode active exit summary should resolve GLOBAL selection, got \(String(describing: tunnel.resolvedActiveExitSummary()))"
        )

        tunnel.routingMode = .direct
        try expect(
            tunnel.resolvedActiveExitSummary() == AppLocalization.string("Direct outbound (no proxy)"),
            "Direct mode active exit summary should return localized direct title"
        )
    }

    @MainActor
    private static func testPreferredManualProxyGroupForCyclingPrefersUnwrappedNodeGroup() async throws {
        let (tunnel, suiteName) = makeTestTunnel(reviewState: "disconnected")
        defer { cleanupDefaults(suiteName) }

        let managed = ManagedProfile(
            profile: ActiveProfile(name: "ACL4SSR", yaml: acl4ssrYAML)
        )
        let catalog = ProfileCatalog(activeProfileID: managed.id, profiles: [managed])
        tunnel.installReviewProfileCatalog(catalog)
        tunnel.routingMode = .rule

        try expect(
            tunnel.preferredManualProxyGroupForCycling?.name == "🚀 节点选择",
            "preferredManualProxyGroupForCycling should prefer unwrapped 🚀 节点选择, got \(String(describing: tunnel.preferredManualProxyGroupForCycling?.name))"
        )
    }

    @MainActor
    private static func testActivatingProfileIDTracksAndClears() async throws {
        let (tunnel, suiteName) = makeTestTunnel(reviewState: "disconnected")
        defer { cleanupDefaults(suiteName) }

        let first = ManagedProfile(
            profile: ActiveProfile(name: "First", yaml: acl4ssrYAML)
        )
        let second = ManagedProfile(
            profile: ActiveProfile(name: "Second", yaml: acl4ssrYAML)
        )
        let catalog = ProfileCatalog(activeProfileID: first.id, profiles: [first, second])
        tunnel.installReviewProfileCatalog(catalog)

        try expect(tunnel.activatingProfileID == nil, "activatingProfileID should start nil")
        await tunnel.activateProfile(id: second.id)
        try expect(tunnel.activeProfileID == second.id, "activateProfile should switch activeProfileID in review mode")
        try expect(tunnel.activatingProfileID == nil, "activatingProfileID should clear after activateProfile finishes")
    }

    @MainActor
    private static func testProfileSwitcherDisambiguatesDuplicateNamesWithSameHost() async throws {
        let now = Date(timeIntervalSince1970: 1_764_500_000)
        let earlier = now.addingTimeInterval(-86_400)
        let unique = ManagedProfile(
            profile: ActiveProfile(
                name: "verge-seoul-optimized",
                yaml: acl4ssrYAML,
                importedAt: earlier
            )
        )
        let gnfvOne = ManagedProfile(
            profile: ActiveProfile(
                name: "gnfv",
                yaml: acl4ssrYAML,
                importedAt: earlier,
                subscription: try ProfileSubscription(
                    url: URL(string: "https://mdha.x2clouds.cc/api/v1/client/subscribe?token=aaa111")!,
                    lastUpdatedAt: earlier
                )
            ),
            updatedAt: earlier
        )
        let gnfvTwo = ManagedProfile(
            profile: ActiveProfile(
                name: "gnfv",
                yaml: acl4ssrYAML,
                importedAt: now,
                subscription: try ProfileSubscription(
                    url: URL(string: "https://mdha.x2clouds.cc/api/v1/client/subscribe?token=bbb222")!,
                    lastUpdatedAt: now
                )
            ),
            updatedAt: now
        )
        let dupOne = ManagedProfile(
            profile: ActiveProfile(
                name: "dup",
                yaml: acl4ssrYAML,
                importedAt: now,
                subscription: try ProfileSubscription(
                    url: URL(string: "https://sub.example.com/link")!,
                    lastUpdatedAt: now
                )
            ),
            updatedAt: now
        )
        let dupTwo = ManagedProfile(
            profile: ActiveProfile(
                name: "dup",
                yaml: acl4ssrYAML,
                importedAt: now,
                subscription: try ProfileSubscription(
                    url: URL(string: "https://sub.example.com/link")!,
                    lastUpdatedAt: now
                )
            ),
            updatedAt: now
        )

        let items = ProfileSwitcherFormatting.displayItems(
            for: [unique, gnfvOne, gnfvTwo, dupOne, dupTwo],
            activeProfileID: unique.id,
            activeProxyCount: 5,
            labels: ProfileSwitcherFormattingLabels(
                httpsSubscription: "HTTPS subscription",
                manualNodes: "Manual nodes",
                localProfile: "Local profile",
                nodeCount: { "\($0) nodes" },
                shortDate: { $0.formatted(.iso8601) }
            )
        )

        try expect(items.count == 5, "Expected 5 display items")
        try expect(items[0].menuTitle == "verge-seoul-optimized", "Unique profile keeps bare title")
        try expect(items[0].isSelected, "Active profile should be marked selected")

        let menuTitles = items.map(\.menuTitle)
        try expect(
            Set(menuTitles).count == items.count,
            "All menu titles must be distinct across same-host duplicates, got: \(menuTitles)"
        )
        try expect(items[1].subtitle != nil && items[2].subtitle != nil, "Duplicate profiles should expose subtitles")
        try expect(items[3].menuTitle != items[4].menuTitle, "Identical fallback duplicates must use ordinal suffixes")
    }
}
