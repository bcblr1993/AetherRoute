import AetherRouteKit
import AppIntents
import AppKit
import Foundation

enum ShortcutRoutingMode: String, AppEnum, Sendable {
    case rule
    case global
    case direct

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Routing Mode")
    }

    static var caseDisplayRepresentations: [ShortcutRoutingMode: DisplayRepresentation] {
        [
            .rule: DisplayRepresentation(title: "Rule"),
            .global: DisplayRepresentation(title: "Global"),
            .direct: DisplayRepresentation(title: "Direct"),
        ]
    }

    var routingMode: RoutingMode {
        switch self {
        case .rule: .rule
        case .global: .global
        case .direct: .direct
        }
    }
}

enum ShortcutNetworkEngine: String, AppEnum, Sendable {
    case transparent
    case tun
    case systemProxy

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Network Engine")
    }

    static var caseDisplayRepresentations: [ShortcutNetworkEngine: DisplayRepresentation] {
        [
            .transparent: DisplayRepresentation(title: "Transparent Proxy"),
            .tun: DisplayRepresentation(title: "TUN"),
            .systemProxy: DisplayRepresentation(title: "System Proxy"),
        ]
    }

    var networkEngineMode: NetworkEngineMode {
        switch self {
        case .transparent: .transparent
        case .tun: .tun
        case .systemProxy: .systemProxy
        }
    }
}

enum AetherRouteShortcutError: LocalizedError, Sendable {
    case applicationUnavailable
    case uiReviewModeActive
    case privacyConsentRequired
    case networkSetupRequired
    case noActiveProfile
    case licenseRequired
    case busy
    case cannotConnect
    case cannotDisconnect
    case cannotChangeRoutingMode
    case cannotChangeNetworkEngine
    case emptyProxyParameters
    case proxyGroupNotFound(String)
    case proxyNodeNotFound(node: String, group: String)
    case fastestGroupCannotSelectManually(String)
    case operationFailed(String)

    var errorDescription: String? {
        switch self {
        case .applicationUnavailable:
            AppLocalization.string("AetherRoute is not ready yet. Open AetherRoute and try again.")
        case .uiReviewModeActive:
            AppLocalization.string("Shortcut actions are disabled during UI review mode.")
        case .privacyConsentRequired:
            AppLocalization.string("Accept the privacy disclosure in AetherRoute before running this action.")
        case .networkSetupRequired:
            AppLocalization.string("Complete Network Setup in AetherRoute before running this action.")
        case .noActiveProfile:
            AppLocalization.string("Select or import a profile in AetherRoute before running this action.")
        case .licenseRequired:
            AppLocalization.string("An active license is required before connecting.")
        case .busy:
            AppLocalization.string("AetherRoute is currently busy. Try again in a moment.")
        case .cannotConnect:
            AppLocalization.string("AetherRoute cannot connect in its current state.")
        case .cannotDisconnect:
            AppLocalization.string("AetherRoute cannot disconnect in its current state.")
        case .cannotChangeRoutingMode:
            AppLocalization.string("Cannot change routing mode right now.")
        case .cannotChangeNetworkEngine:
            AppLocalization.string("Cannot change network engine right now.")
        case .emptyProxyParameters:
            AppLocalization.string("Both proxy group and proxy node names are required.")
        case let .proxyGroupNotFound(group):
            AppLocalization.format("Proxy group %@ was not found.", group)
        case let .proxyNodeNotFound(node, group):
            AppLocalization.format("Node %1$@ was not found in %2$@.", node, group)
        case let .fastestGroupCannotSelectManually(group):
            AppLocalization.format("Proxy group %@ is in Fastest mode and cannot be selected manually.", group)
        case let .operationFailed(message):
            message
        }
    }
}

@MainActor
private enum AetherRouteShortcutRunner {
    static func requireTunnel() throws -> TunnelManager {
        guard let delegate = NSApplication.shared.delegate as? AetherRouteApplicationDelegate,
              let tunnel = delegate.tunnel else {
            throw AetherRouteShortcutError.applicationUnavailable
        }
        guard !tunnel.isUIReviewMode else {
            throw AetherRouteShortcutError.uiReviewModeActive
        }
        return tunnel
    }

    static func connect() async throws -> String {
        let tunnel = try requireTunnel()
        switch tunnel.state {
        case .connected:
            return AppLocalization.string("AetherRoute is already connected.")
        case .connecting, .recovering:
            return AppLocalization.string("AetherRoute is already connecting.")
        case .loading, .disconnecting:
            throw AetherRouteShortcutError.busy
        case .privacyConsentRequired:
            throw AetherRouteShortcutError.privacyConsentRequired
        case .disconnected, .failed:
            break
        }
        guard tunnel.hasAcceptedPrivacyDisclosure else {
            throw AetherRouteShortcutError.privacyConsentRequired
        }
        guard !tunnel.isNetworkSetupRequired else {
            throw AetherRouteShortcutError.networkSetupRequired
        }
        guard tunnel.activeProfile != nil else {
            throw AetherRouteShortcutError.noActiveProfile
        }
        guard tunnel.distributionConnectionAccess.permitsNewConnection else {
            throw AetherRouteShortcutError.licenseRequired
        }
        guard tunnel.canConnect else {
            throw AetherRouteShortcutError.cannotConnect
        }

        await tunnel.setEnabled(true)
        if case let .failed(reason) = tunnel.state {
            throw AetherRouteShortcutError.operationFailed(reason)
        }
        return tunnel.isConnected
            ? AppLocalization.string("AetherRoute connected.")
            : AppLocalization.string("Connecting AetherRoute.")
    }

    static func disconnect() async throws -> String {
        let tunnel = try requireTunnel()
        if tunnel.state == .disconnected && !tunnel.managerConnectionIsActive {
            return AppLocalization.string("AetherRoute is already disconnected.")
        }
        if tunnel.state == .disconnecting {
            return AppLocalization.string("Disconnecting AetherRoute.")
        }
        guard tunnel.canPerformPrimaryAction || tunnel.isEnabled else {
            throw AetherRouteShortcutError.cannotDisconnect
        }
        await tunnel.setEnabled(false)
        return AppLocalization.string("AetherRoute disconnected.")
    }

    static func setRoutingMode(_ mode: ShortcutRoutingMode) async throws -> String {
        let tunnel = try requireTunnel()
        guard tunnel.hasAcceptedPrivacyDisclosure else {
            throw AetherRouteShortcutError.privacyConsentRequired
        }
        guard !tunnel.isNetworkSetupRequired else {
            throw AetherRouteShortcutError.networkSetupRequired
        }
        guard tunnel.canChangeRoutingMode else {
            throw AetherRouteShortcutError.cannotChangeRoutingMode
        }

        let target = mode.routingMode
        await tunnel.setRoutingMode(target)
        if tunnel.routingModeMessageIsError, let message = tunnel.routingModeMessage {
            throw AetherRouteShortcutError.operationFailed(message)
        }
        return AppLocalization.format("Routing mode set to %@.", target.localizedTitle)
    }

    static func setNetworkEngine(_ engine: ShortcutNetworkEngine) async throws -> String {
        let tunnel = try requireTunnel()
        let target = engine.networkEngineMode
        if tunnel.networkEngineMode == target {
            return AppLocalization.format("Network engine is already %@.", target.localizedTitle)
        }
        guard tunnel.hasAcceptedPrivacyDisclosure else {
            throw AetherRouteShortcutError.privacyConsentRequired
        }
        guard !tunnel.isNetworkSetupRequired else {
            throw AetherRouteShortcutError.networkSetupRequired
        }
        guard tunnel.canChangeNetworkEngine else {
            throw AetherRouteShortcutError.cannotChangeNetworkEngine
        }

        await tunnel.setNetworkEngineMode(target)
        if tunnel.networkEngineMessageIsError, let message = tunnel.networkEngineMessage {
            throw AetherRouteShortcutError.operationFailed(message)
        }
        return AppLocalization.format("Network engine set to %@.", target.localizedTitle)
    }

    static func selectProxyNode(groupName: String, nodeName: String) async throws -> String {
        let tunnel = try requireTunnel()
        let trimmedGroup = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNode = nodeName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedGroup.isEmpty, !trimmedNode.isEmpty else {
            throw AetherRouteShortcutError.emptyProxyParameters
        }
        guard let summary = tunnel.activeProfileSummary else {
            throw AetherRouteShortcutError.noActiveProfile
        }

        var candidateGroups = summary.proxyGroups
        if let globalGroup = tunnel.globalProxyGroup,
           !candidateGroups.contains(where: { $0.name == globalGroup.name }) {
            candidateGroups.append(globalGroup)
        }

        let matchedGroup = candidateGroups.first(where: { $0.name == trimmedGroup })
            ?? candidateGroups.first(where: {
                $0.name.caseInsensitiveCompare(trimmedGroup) == .orderedSame
            })
        guard let matchedGroup else {
            throw AetherRouteShortcutError.proxyGroupNotFound(trimmedGroup)
        }

        let members = tunnel.proxySelections[matchedGroup.name]?.members ?? matchedGroup.members
        let matchedMember = members.first(where: { $0 == trimmedNode })
            ?? members.first(where: {
                $0.caseInsensitiveCompare(trimmedNode) == .orderedSame
            })
        guard let matchedMember else {
            throw AetherRouteShortcutError.proxyNodeNotFound(node: trimmedNode, group: matchedGroup.name)
        }

        guard tunnel.proxySelectionMode(for: matchedGroup.name) != .fastest else {
            throw AetherRouteShortcutError.fastestGroupCannotSelectManually(matchedGroup.name)
        }

        await tunnel.selectProxy(group: matchedGroup.name, member: matchedMember)
        return AppLocalization.format("Selected %1$@ in %2$@.", matchedMember, matchedGroup.name)
    }

    static func connectionStatusSummary() throws -> String {
        let tunnel = try requireTunnel()
        let status = tunnel.statusTitle
        let engine = tunnel.networkEngineMode.localizedTitle
        let mode = tunnel.effectiveRoutingMode.localizedTitle
        let profile = tunnel.activeProfile?.name ?? AppLocalization.string("None")
        let exitNode = tunnel.currentEgressProbeNodeName ?? (
            tunnel.effectiveRoutingMode == .direct
                ? AppLocalization.string("Direct")
                : AppLocalization.string("None")
        )
        return AppLocalization.format(
            "Status: %1$@ · Engine: %2$@ · Mode: %3$@ · Profile: %4$@ · Exit: %5$@",
            status,
            engine,
            mode,
            profile,
            exitNode
        )
    }
}

struct ConnectAetherRouteIntent: AppIntent {
    static let title: LocalizedStringResource = "Connect AetherRoute"
    static let description = IntentDescription("Connect AetherRoute using the active profile.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = try await AetherRouteShortcutRunner.connect()
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

struct DisconnectAetherRouteIntent: AppIntent {
    static let title: LocalizedStringResource = "Disconnect AetherRoute"
    static let description = IntentDescription("Disconnect the active AetherRoute connection.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = try await AetherRouteShortcutRunner.disconnect()
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

struct SetRoutingModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Routing Mode"
    static let description = IntentDescription("Switch AetherRoute between Rule, Global, and Direct routing modes.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Routing Mode")
    var mode: ShortcutRoutingMode

    static var parameterSummary: some ParameterSummary {
        Summary("Set routing mode to \(\.$mode)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = try await AetherRouteShortcutRunner.setRoutingMode(mode)
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

struct SetNetworkEngineIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Network Engine"
    static let description = IntentDescription("Switch AetherRoute between Transparent Proxy and TUN network engines.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Network Engine")
    var engine: ShortcutNetworkEngine

    static var parameterSummary: some ParameterSummary {
        Summary("Set network engine to \(\.$engine)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = try await AetherRouteShortcutRunner.setNetworkEngine(engine)
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

struct SelectProxyNodeIntent: AppIntent {
    static let title: LocalizedStringResource = "Select Proxy Node"
    static let description = IntentDescription("Select a proxy node within a proxy group.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Proxy Group")
    var groupName: String

    @Parameter(title: "Proxy Node")
    var nodeName: String

    static var parameterSummary: some ParameterSummary {
        Summary("Select \(\.$nodeName) in \(\.$groupName)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = try await AetherRouteShortcutRunner.selectProxyNode(
            groupName: groupName,
            nodeName: nodeName
        )
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

struct GetConnectionStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Connection Status"
    static let description = IntentDescription("Get AetherRoute's current connection state, network engine, routing mode, active profile, and exit node.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let summary = try await AetherRouteShortcutRunner.connectionStatusSummary()
        return .result(value: summary, dialog: IntentDialog(stringLiteral: summary))
    }
}

struct AetherRouteShortcutsProvider: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .navy }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ConnectAetherRouteIntent(),
            phrases: [
                "Connect \(.applicationName)",
                "Start \(.applicationName)",
            ],
            shortTitle: "Connect AetherRoute",
            systemImageName: "bolt.shield.fill"
        )
        AppShortcut(
            intent: DisconnectAetherRouteIntent(),
            phrases: [
                "Disconnect \(.applicationName)",
                "Stop \(.applicationName)",
            ],
            shortTitle: "Disconnect AetherRoute",
            systemImageName: "bolt.slash.fill"
        )
        AppShortcut(
            intent: SetRoutingModeIntent(),
            phrases: [
                "Switch \(.applicationName) Mode",
                "Set \(.applicationName) Routing Mode",
            ],
            shortTitle: "Switch AetherRoute Mode",
            systemImageName: "arrow.triangle.branch"
        )
        AppShortcut(
            intent: GetConnectionStatusIntent(),
            phrases: [
                "\(.applicationName) Status",
                "Get \(.applicationName) Status",
            ],
            shortTitle: "AetherRoute Status",
            systemImageName: "info.circle"
        )
    }
}
