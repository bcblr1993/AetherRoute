import AetherRouteKit
import Foundation

/// Decoupled AppleScript automation handler bridge so AppleScript commands never
/// bloat `TunnelManager.swift` or `AetherRouteApp.swift`.
@MainActor
protocol AppleScriptAutomationHandling: AnyObject {
    func handleAppleScriptConnect() -> String
    func handleAppleScriptDisconnect() -> String
    func handleAppleScriptSetRoutingMode(_ mode: RoutingMode) -> String
    func handleAppleScriptSwitchProfile(_ identifier: String) throws -> String
    func handleAppleScriptSelectProxy(group: String, node: String) throws -> String
    func handleAppleScriptGetStatusJSON() -> String
}

enum AppleScriptBridgeError: LocalizedError, Equatable, Sendable {
    case unavailable
    case invalidRoutingMode(String)
    case missingParameter(String)
    case profileNotFound(String)
    case proxySelectionFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "AetherRoute runtime is not ready to handle scripting commands."
        case let .invalidRoutingMode(value):
            return "Invalid routing mode '\(value)'. Expected rule, global, or direct."
        case let .missingParameter(name):
            return "Missing required AppleScript parameter: \(name)."
        case let .profileNotFound(identifier):
            return "Profile '\(identifier)' was not found."
        case let .proxySelectionFailed(detail):
            return "Failed to select proxy: \(detail)"
        }
    }
}

@MainActor
final class AppleScriptAutomationCoordinator {
    static let shared = AppleScriptAutomationCoordinator()

    weak var handler: (any AppleScriptAutomationHandling)?

    private init() {}

    func connect() throws -> String {
        guard let handler else { throw AppleScriptBridgeError.unavailable }
        return handler.handleAppleScriptConnect()
    }

    func disconnect() throws -> String {
        guard let handler else { throw AppleScriptBridgeError.unavailable }
        return handler.handleAppleScriptDisconnect()
    }

    func setRoutingMode(_ rawMode: String) throws -> String {
        guard let handler else { throw AppleScriptBridgeError.unavailable }
        let normalized = rawMode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let mode = RoutingMode(rawValue: normalized) else {
            throw AppleScriptBridgeError.invalidRoutingMode(rawMode)
        }
        return handler.handleAppleScriptSetRoutingMode(mode)
    }

    func switchProfile(_ identifier: String) throws -> String {
        guard let handler else { throw AppleScriptBridgeError.unavailable }
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw AppleScriptBridgeError.missingParameter("profile")
        }
        return try handler.handleAppleScriptSwitchProfile(trimmed)
    }

    func selectProxy(group: String, node: String) throws -> String {
        guard let handler else { throw AppleScriptBridgeError.unavailable }
        let trimmedGroup = group.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNode = node.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedGroup.isEmpty else {
            throw AppleScriptBridgeError.missingParameter("in group")
        }
        guard !trimmedNode.isEmpty else {
            throw AppleScriptBridgeError.missingParameter("node")
        }
        return try handler.handleAppleScriptSelectProxy(group: trimmedGroup, node: trimmedNode)
    }

    func getStatusJSON() throws -> String {
        guard let handler else { throw AppleScriptBridgeError.unavailable }
        return handler.handleAppleScriptGetStatusJSON()
    }
}

// MARK: - Default TunnelManager Bridge Conformance

extension TunnelManager: AppleScriptAutomationHandling {
    func registerAppleScriptBridge() {
        AppleScriptAutomationCoordinator.shared.handler = self
    }

    private var appleScriptStateName: String {
        switch state {
        case .privacyConsentRequired: return "privacyConsentRequired"
        case .loading: return "loading"
        case .disconnected: return "disconnected"
        case .connecting: return "connecting"
        case .connected: return "connected"
        case .recovering: return "recovering"
        case .disconnecting: return "disconnecting"
        case .failed: return "failed"
        }
    }

    func handleAppleScriptConnect() -> String {
        guard hasAcceptedPrivacyDisclosure, canPerformPrimaryAction else {
            return appleScriptStateName
        }
        if !isConnected {
            Task { @MainActor in
                await self.setEnabled(true)
            }
        }
        return isConnected ? "connected" : "connecting"
    }

    func handleAppleScriptDisconnect() -> String {
        guard hasAcceptedPrivacyDisclosure, canPerformPrimaryAction else {
            return appleScriptStateName
        }
        if isEnabled || isConnected {
            Task { @MainActor in
                await self.setEnabled(false)
            }
        }
        return "disconnected"
    }

    func handleAppleScriptSetRoutingMode(_ mode: RoutingMode) -> String {
        guard hasAcceptedPrivacyDisclosure, canChangeRoutingMode else {
            return routingMode.rawValue
        }
        Task { @MainActor in
            await self.setRoutingMode(mode)
        }
        return mode.rawValue
    }

    func handleAppleScriptSwitchProfile(_ identifier: String) throws -> String {
        guard hasAcceptedPrivacyDisclosure, canActivateProfile else {
            throw AppleScriptBridgeError.profileNotFound(identifier)
        }
        let match: ManagedProfile?
        if let uuid = UUID(uuidString: identifier) {
            match = profiles.first(where: { $0.id == uuid })
        } else {
            match = profiles.first(where: {
                $0.profile.name.caseInsensitiveCompare(identifier) == .orderedSame
            })
        }
        guard let match else {
            throw AppleScriptBridgeError.profileNotFound(identifier)
        }
        let targetID = match.id
        Task { @MainActor in
            await self.activateProfile(id: targetID)
        }
        return match.profile.name
    }

    func handleAppleScriptSelectProxy(group: String, node: String) throws -> String {
        guard hasAcceptedPrivacyDisclosure,
              let groupSummary = activeProfileSummary?.proxyGroups.first(where: { $0.name == group }),
              groupSummary.members.contains(node) else {
            throw AppleScriptBridgeError.proxySelectionFailed("\(group) -> \(node)")
        }
        Task { @MainActor in
            await self.selectProxy(group: group, member: node)
        }
        return "\(group) -> \(node)"
    }

    func handleAppleScriptGetStatusJSON() -> String {
        let payload: [String: Any] = [
            "state": appleScriptStateName,
            "connected": isConnected,
            "routingMode": routingMode.rawValue,
            "engine": networkEngineMode.rawValue,
            "activeProfileName": activeProfile?.name ?? "",
            "activeProfileID": activeProfileID?.uuidString ?? "",
            "profileCount": profiles.count,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}

// MARK: - Cocoa Scripting NSScriptCommand Subclasses

private extension NSScriptCommand {
    func performMainActorCommand(_ body: @MainActor @Sendable () throws -> String) -> Any? {
        do {
            let value: String = try MainActor.assumeIsolated {
                try body()
            }
            return value
        } catch {
            self.scriptErrorNumber = errOSAGeneralError
            self.scriptErrorString = error.localizedDescription
            return nil
        }
    }
}

@objc(AetherRouteConnectScriptCommand)
final class AetherRouteConnectScriptCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        performMainActorCommand {
            try AppleScriptAutomationCoordinator.shared.connect()
        }
    }
}

@objc(AetherRouteDisconnectScriptCommand)
final class AetherRouteDisconnectScriptCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        performMainActorCommand {
            try AppleScriptAutomationCoordinator.shared.disconnect()
        }
    }
}

@objc(AetherRouteSetRoutingModeScriptCommand)
final class AetherRouteSetRoutingModeScriptCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let modeText = (self.directParameter as? String) ?? ""
        return performMainActorCommand {
            try AppleScriptAutomationCoordinator.shared.setRoutingMode(modeText)
        }
    }
}

@objc(AetherRouteSwitchProfileScriptCommand)
final class AetherRouteSwitchProfileScriptCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let target = (self.directParameter as? String) ?? ""
        return performMainActorCommand {
            try AppleScriptAutomationCoordinator.shared.switchProfile(target)
        }
    }
}

@objc(AetherRouteSelectProxyScriptCommand)
final class AetherRouteSelectProxyScriptCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let node = (self.directParameter as? String) ?? ""
        let group = (self.evaluatedArguments?["groupName"] as? String) ?? ""
        return performMainActorCommand {
            try AppleScriptAutomationCoordinator.shared.selectProxy(group: group, node: node)
        }
    }
}

@objc(AetherRouteGetStatusScriptCommand)
final class AetherRouteGetStatusScriptCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        performMainActorCommand {
            try AppleScriptAutomationCoordinator.shared.getStatusJSON()
        }
    }
}
