import AetherRouteKit
import Foundation
import Network
import NetworkExtension
import OSLog

// BEGIN NetworkEngineSwitchPreflight
enum NetworkEngineSwitchPreflight {
    enum Blocker: Equatable, Sendable {
        case notInstalled
        case awaitingApproval
        case rebootRequired
        case uninstalling
    }

    enum Decision: Equatable, Sendable {
        case proceed
        case blocked(Blocker)
    }

    static func decision(for probe: NetworkExtensionProbe) -> Decision {
        switch probe {
        case .enabled, .unknown:
            return .proceed
        case .notInstalled:
            return .blocked(.notInstalled)
        case .awaitingApproval:
            return .blocked(.awaitingApproval)
        case .rebootRequired:
            return .blocked(.rebootRequired)
        case .uninstalling:
            return .blocked(.uninstalling)
        }
    }

    static func requiresNetworkSetupSheet(for blocker: Blocker) -> Bool {
        switch blocker {
        case .notInstalled, .awaitingApproval:
            return true
        case .rebootRequired, .uninstalling:
            return false
        }
    }
}
// END NetworkEngineSwitchPreflight

extension TunnelManager {
    private static func engineSwitchBlockerMessage(
        for blocker: NetworkEngineSwitchPreflight.Blocker,
        targetMode: NetworkEngineMode
    ) -> String {
        switch blocker {
        case .awaitingApproval:
            AppLocalization.format(
                "Current connection kept. Allow %@ extension in System Settings before switching.",
                targetMode.localizedTitle
            )
        case .notInstalled:
            AppLocalization.format(
                "Current connection kept. Install and allow %@ extension in Network Setup before switching.",
                targetMode.localizedTitle
            )
        case .rebootRequired, .uninstalling:
            AppLocalization.format(
                "Current connection kept. Restart your Mac to finish %@ extension update before switching.",
                targetMode.localizedTitle
            )
        }
    }

    func setNetworkEngineMode(_ mode: NetworkEngineMode) async {
        guard !isPreparing || systemExtensionApprovalRequired,
              !isSwitchingNetworkEngine,
              mode != networkEngineMode,
              canChangeNetworkEngine else { return }
        if isUIReviewMode {
            networkEngineMode = mode
            userDefaults.set(mode.rawValue, forKey: Self.networkEnginePreferenceKey)
            networkEngineMessage = AppLocalization.string("Network engine updated.")
            networkEngineMessageIsError = false
            networkEngineBlockedNeedsSetup = false
            return
        }
        let previousMode = networkEngineMode
        let shouldReconnect = isEnabled || managerConnectionIsActive
        let currentRoutingMode = sessionRoutingMode ?? routingMode
        var didBeginEngineTeardown = false
        isSwitchingNetworkEngine = true
        networkEngineMessage = shouldReconnect
            ? AppLocalization.string("Switching network engine…") : nil
        networkEngineMessageIsError = false
        networkEngineBlockedNeedsSetup = false
        defer {
            isSwitchingNetworkEngine = false
            if case .failed = state {} else {
                if shouldReconnect && didBeginEngineTeardown {
                    // Force updateState() to observe a fresh transition into .connected
                    // so a new providerConnectionID is minted and readiness/failover run.
                    lastObservedProviderStatus = nil
                }
                updateState()
            }
        }
        guard shouldReconnect else {
            await applyNetworkEngineMode(mode)
            networkEngineMessage = AppLocalization.string("Network engine updated.")
            return
        }
        if mode.requiresSystemExtension {
            let targetProbe = await SystemExtensionStatusProbe.probe(
                identifier: mode.providerBundleIdentifier
            )
            if case .blocked(let blocker) = NetworkEngineSwitchPreflight.decision(for: targetProbe) {
                networkEngineMessage = Self.engineSwitchBlockerMessage(for: blocker, targetMode: mode)
                networkEngineMessageIsError = true
                networkEngineBlockedNeedsSetup = NetworkEngineSwitchPreflight.requiresNetworkSetupSheet(for: blocker)
                return
            }
        }
        didBeginEngineTeardown = true
        state = .connecting
        connectedSince = nil
        cancelStartupRestore(reason: "switchingEngine")
        invalidateConnectionRequest()
        cancelRecoveryRestart()
        cancelConnectionReadiness()
        cancelAutomaticReconnect(reason: "switchingEngine")
        stopTelemetryPolling()
        LANProxyServerController.shared.updateConfiguration(
            settings: localProxySettings,
            isTunnelConnected: false,
            allowStandaloneLoopback: false
        )
        let previousManager = manager
        var launchPayload: Data?
        do {
            let outcome = try await engineReconnect.run(
                stop: { [self] in
                    if previousMode == .systemProxy || systemProxyDriver.isRunning {
                        await stopSystemProxySession()
                        return true
                    }
                    if let connection = manager?.connection, Self.isActiveProviderStatus(connection.status) {
                        connection.stopVPNTunnel()
                    }
                    return await waitForProviderToBecomeInactive(timeout: Self.networkEngineSwitchDrainTimeout)
                },
                prepare: { [self] restoringPrevious in
                    let targetMode = restoringPrevious ? previousMode : mode
                    if !targetMode.requiresSystemExtension {
                        try engineReconnect.checkActive()
                        detachManagerObserver()
                        networkEngineMode = targetMode
                        await deactivateOpposingNetworkEngineManagers(for: targetMode)
                        let (snapshot, payload) = try await prepareLaunchSnapshotPayload(requestedMode: currentRoutingMode)
                        try await startSystemProxySession(snapshot: snapshot)
                        providerConnectionID = UUID()
                        readinessVerifiedConnectionID = providerConnectionID
                        launchPayload = payload
                        return
                    }
                    launchPayload = try await prepareNetworkEngineReconnect(
                        mode: targetMode,
                        routingMode: currentRoutingMode
                    )
                },
                start: { [self] in
                    guard distributionConnectionAccess.permitsNewConnection else {
                        throw CancellationError()
                    }
                    if !networkEngineMode.requiresSystemExtension {
                        guard systemProxyDriver.isRunning else {
                            throw CancellationError()
                        }
                        return
                    }
                    guard let launchPayload,
                          let session = manager?.connection as? NETunnelProviderSession else {
                        throw CancellationError()
                    }
                    try session.startVPNTunnel(options: [
                        ProviderLaunchSnapshotCodec.startOptionsKey: launchPayload as NSData
                    ])
                },
                waitUntilConnected: { [self] in
                    if !networkEngineMode.requiresSystemExtension {
                        return systemProxyDriver.isRunning
                    }
                    return await waitForProviderConnectionStatus(.connected, timeout: Self.networkEngineSwitchSettleTimeout)
                }
            )
            connectedSince = networkEngineMode == .systemProxy
                ? .now
                : (manager?.connection.connectedDate ?? .now)
            sessionRoutingMode = currentRoutingMode
            let effectiveMode = outcome == .switched ? mode : previousMode
            networkEngineMode = effectiveMode
            sessionNetworkEngineMode = effectiveMode
            if outcome == .switched {
                userDefaults.set(mode.rawValue, forKey: Self.networkEnginePreferenceKey)
            }
            state = .connected
            startTelemetryPollingIfNeeded()
            networkEngineMessage = AppLocalization.string(outcome == .switched
                ? "Network engine switched without manual disconnection."
                : "The new network engine could not connect. The previous engine was restored.")
            networkEngineMessageIsError = outcome != .switched
        } catch is CancellationError {
            if manager !== previousManager {
                manager?.connection.stopVPNTunnel()
                detachManagerObserver()
            } else {
                manager?.connection.stopVPNTunnel()
            }
            networkEngineMode = previousMode
            systemExtensionApprovalRequired = false
            networkEngineMessage = nil
            networkEngineMessageIsError = false
            LANProxyServerController.shared.updateConfiguration(
                settings: localProxySettings,
                isTunnelConnected: false,
                allowStandaloneLoopback: false
            )
            if let previousManager {
                if manager !== previousManager {
                    installManager(previousManager)
                } else {
                    observeStatus()
                }
            }
        } catch {
            // A failed rollback must not leave an unobserved connecting provider.
            disconnectionWasSelfInitiated = true
            userIntendsToConnect = false
            connectedSince = nil
            sessionRoutingMode = nil
            sessionNetworkEngineMode = nil
            if manager !== previousManager {
                manager?.connection.stopVPNTunnel()
                detachManagerObserver()
            } else {
                manager?.connection.stopVPNTunnel()
            }
            networkEngineMode = previousMode
            systemExtensionApprovalRequired = false
            LANProxyServerController.shared.updateConfiguration(
                settings: localProxySettings,
                isTunnelConnected: false,
                allowStandaloneLoopback: false
            )
            if let previousManager {
                if manager !== previousManager {
                    installManager(previousManager)
                } else {
                    observeStatus()
                }
            }
            networkEngineMessage = AppLocalization.string("The new network engine and automatic rollback both failed.")
            networkEngineMessageIsError = true
            recordFailure(error, context: .provider)
        }
    }

    func prepareNetworkEngineReconnect(
        mode: NetworkEngineMode,
        routingMode: RoutingMode
    ) async throws -> Data {
        try engineReconnect.checkActive()
        detachManagerObserver()
        networkEngineMode = mode
        try await systemExtensionActivator.activate(identifier: mode.providerBundleIdentifier) { [weak self] in
            guard let self else { return }
            self.failureContext = .configuration
            self.systemExtensionApprovalRequired = true
        }
        try engineReconnect.checkActive()
        await deactivateOpposingNetworkEngineManagers(for: mode)
        try engineReconnect.checkActive()
        let newManager = try await loadOrCreateManager()
        try engineReconnect.checkActive()
        installManager(newManager)
        let (_, payload) = try await prepareLaunchSnapshotPayload(requestedMode: routingMode)
        try engineReconnect.checkActive()
        try await persistProviderConfiguration(routingMode, localProxy: providerLocalProxySettings, in: newManager)
        try engineReconnect.checkActive()
        return payload
    }

    func detachManagerObserver() {
        if let statusObserver {
            NotificationCenter.default.removeObserver(statusObserver)
            self.statusObserver = nil
        }
        resetManagerScopedLifecycleState()
        self.manager = nil
    }

    func waitForProviderConnectionStatus(
        _ targetStatus: NEVPNStatus,
        timeout: Duration
    ) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while clock.now < deadline {
            if (try? engineReconnect.checkActive()) == nil
                || disconnectionAttemptID != nil
                || !userIntendsToConnect {
                return false
            }
            if manager?.connection.status == targetStatus { return true }
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                return false
            }
        }
        return false
    }

    func applyNetworkEngineMode(_ mode: NetworkEngineMode) async {
        guard !isPreparing || systemExtensionApprovalRequired else { return }
        systemExtensionActivator.cancelPendingActivation()
        systemExtensionApprovalRequired = false
        prepareTask?.cancel()
        prepareTask = nil
        isPreparing = false
        prepareGeneration &+= 1
        networkEngineMessage = nil
        networkEngineMessageIsError = false
        networkEngineBlockedNeedsSetup = false
        invalidateCachedManager()
        networkEngineMode = mode

        if isUIReviewMode {
            state = .disconnected
            return
        }

        userDefaults.set(mode.rawValue, forKey: Self.networkEnginePreferenceKey)
        state = .loading
        await prepare()
    }

    func loadOrCreateManager() async throws -> NEVPNManager {
        Self.runtimeLogger.info(
            "stage=loadOrCreateManager begin engine=\(self.networkEngineMode.rawValue, privacy: .public)"
        )
        try privacyConsentStore.requireCurrentConsent()
        Self.runtimeLogger.info("stage=loadExistingManager begin")
        if let existing = try await loadExistingManager() {
            Self.runtimeLogger.info("stage=loadExistingManager success result=existing")
            return existing
        }
        Self.runtimeLogger.info("stage=loadExistingManager success result=none")

        let manager = makeProviderManager(for: networkEngineMode, isEnabled: true)
        Self.runtimeLogger.info("stage=createManager save begin")
        try await manager.saveToPreferences()
        Self.runtimeLogger.info("stage=createManager save success")
        Self.runtimeLogger.info("stage=createManager reload begin")
        try await manager.loadFromPreferences()
        Self.runtimeLogger.info("stage=createManager reload success")
        return manager
    }

    /// A new, unsaved configuration for `mode`. Keeping both engines enabled in
    /// preferences (without On-Demand rules) allows System Settings › VPN to
    /// remain interactive while only the active engine carries traffic.
    func makeProviderManager(
        for mode: NetworkEngineMode,
        isEnabled: Bool
    ) -> NEVPNManager {
        let manager: NEVPNManager = switch mode {
        case .transparent: NETransparentProxyManager()
#if AETHERROUTE_INDEPENDENT
        case .tun: NETunnelProviderManager()
#endif
        case .systemProxy: NETunnelProviderManager()
        }
        let provider = NETunnelProviderProtocol()
        provider.providerBundleIdentifier = mode.providerBundleIdentifier
        provider.serverAddress = mode.serverAddress
        provider.providerConfiguration = TunnelProviderConfigurationCodec.setting(
            routingMode: routingMode,
            localProxy: providerLocalProxySettings,
            enableIPv6: providerAllowsIPv6
        )
        manager.protocolConfiguration = provider
        manager.localizedDescription = mode.systemConfigurationDescription
        manager.isEnabled = isEnabled
        return manager
    }

    func persistProviderConfiguration(
        _ requestedMode: RoutingMode,
        localProxy: LocalProxySettings,
        in manager: NEVPNManager
    ) async throws {
        isPersistingConfiguration = true
        defer { isPersistingConfiguration = false }

        Self.runtimeLogger.info("stage=persistConfiguration reloadBeforeSave begin")
        try await manager.loadFromPreferences()
        Self.runtimeLogger.info("stage=persistConfiguration reloadBeforeSave success")
        guard let provider = manager.protocolConfiguration
            as? NETunnelProviderProtocol else {
            Self.runtimeLogger.error("stage=persistConfiguration failed reason=invalidProtocol")
            throw TunnelManagerError.invalidProtocolConfiguration
        }
        let expectedDescription = networkEngineMode.systemConfigurationDescription
        let enableIPv6 = providerAllowsIPv6
        guard TunnelProviderConfigurationCodec.requiresPersistence(
            routingMode: requestedMode,
            localProxy: localProxy,
            enableIPv6: enableIPv6,
            configuration: provider.providerConfiguration,
            isEnabled: manager.isEnabled
        ) || manager.localizedDescription != expectedDescription else {
            Self.runtimeLogger.info("stage=persistConfiguration skipped reason=unchanged")
            return
        }

        guard let updatedProvider = provider.copy()
            as? NETunnelProviderProtocol else {
            throw TunnelManagerError.invalidProtocolConfiguration
        }

        updatedProvider.providerConfiguration = TunnelProviderConfigurationCodec.setting(
            routingMode: requestedMode,
            localProxy: localProxy,
            enableIPv6: enableIPv6,
            in: provider.providerConfiguration
        )
        manager.protocolConfiguration = updatedProvider
        manager.localizedDescription = expectedDescription
        manager.isEnabled = true
        Self.runtimeLogger.info("stage=persistConfiguration save begin")
        try await manager.saveToPreferences()
        Self.runtimeLogger.info("stage=persistConfiguration save success")
        Self.runtimeLogger.info("stage=persistConfiguration reloadAfterSave begin")
        try await manager.loadFromPreferences()
        Self.runtimeLogger.info("stage=persistConfiguration reloadAfterSave success")

        guard manager.isEnabled,
              let persistedProvider = manager.protocolConfiguration
                as? NETunnelProviderProtocol,
              TunnelProviderConfigurationCodec.isPrimaryConfiguration(
                  persistedProvider.providerConfiguration
              ),
              try TunnelProviderConfigurationCodec.routingMode(
                  from: persistedProvider.providerConfiguration
              ) == requestedMode,
              try TunnelProviderConfigurationCodec.localProxySettings(
                  from: persistedProvider.providerConfiguration
              ) == localProxy else {
            Self.runtimeLogger.error("stage=persistConfiguration failed reason=verification")
            throw TunnelManagerError.configurationDidNotPersist
        }
        if manager.connection.status == .invalid {
            let deadline = ContinuousClock.now.advanced(by: .seconds(2))
            while manager.connection.status == .invalid, ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(25))
            }
        }
        lastObservedProviderStatus = manager.connection.status
        Self.runtimeLogger.info("stage=persistConfiguration verification success")
    }

    var providerLocalProxySettings: LocalProxySettings {
#if AETHERROUTE_INDEPENDENT
        guard networkEngineMode == .tun else { return LocalProxySettings() }
        var settings = localProxySettings
        if settings.allowLAN {
            // LANProxyServerController in the host app binds 0.0.0.0 on the
            // configured HTTP and SOCKS5 ports, which already serves both
            // 127.0.0.1 and LAN peers. Disabling the provider's duplicate
            // 127.0.0.1 listener avoids a port collision on the same ports.
            settings.isEnabled = false
        } else if settings.setAsSystemProxy {
            settings.isEnabled = true
        }
        return settings
#else
        LocalProxySettings()
#endif
    }

    /// Only a profile that opts into IPv6 may have the tunnel claim `::/0`.
    /// A profile without the switch is IPv4-only, and hijacking IPv6 for it
    /// strands every flow the system prefers over IPv6 rather than letting it
    /// fall back to the IPv4 path that actually works.
    var providerAllowsIPv6: Bool {
        activeProfileSummary?.allowsIPv6 ?? false
    }

    func updateLocalProxySettings(
        allowWhileConnected: Bool = true,
        _ update: (inout LocalProxySettings) -> Void
    ) {
        guard hasAcceptedPrivacyDisclosure, !isTransitioning, !isSwitchingNetworkEngine else {
            localProxySettingsMessage = AppLocalization.string(
                "Wait for the current connection transition to finish before changing local proxy settings."
            )
            return
        }
        let previous = localProxySettings
        var updated = localProxySettings
        update(&updated)
        let needsTUNReconnect = state == .connected
            && networkEngineMode == .tun
            && (updated.httpPort != previous.httpPort
                || updated.socksPort != previous.socksPort
                || updated.isEnabled != previous.isEnabled
                || updated.allowLAN != previous.allowLAN
                || (updated.setAsSystemProxy && !updated.allowLAN && !previous.isEnabled && !previous.setAsSystemProxy))
        do {
            let validated = try updated.validated()
            if !isUIReviewMode {
                try localProxySettingsStore.save(validated)
                installLANProxyCallbacks()
                let isConnected = state == .connected
                let allowStandalone = isConnected && (networkEngineMode == .transparent || networkEngineMode == .systemProxy)
                LANProxyServerController.shared.updateConfiguration(
                    settings: validated,
                    lanPassword: lanProxyPassword,
                    isTunnelConnected: isConnected,
                    allowStandaloneLoopback: allowStandalone
                )
                if validated.setAsSystemProxy && isConnected && !needsTUNReconnect {
                    applySystemProxyIfNeeded(settings: validated)
                } else if !validated.setAsSystemProxy {
                    isSystemProxyActive = false
                    restoreSystemProxyIfNeeded()
                }
            }
            localProxySettings = validated
            if needsTUNReconnect && !isUIReviewMode {
                localProxySettingsMessage = AppLocalization.string("Reconnecting TUN to apply updated local proxy settings…")
                Task { @MainActor [weak self] in
                    await self?.reconnect()
                }
                return
            }
            if validated.setAsSystemProxy {
                if state == .connected {
                    localProxySettingsMessage = AppLocalization.format(
                        "macOS System Proxy is pointing to 127.0.0.1:%@ / :%@.",
                        String(validated.httpPort),
                        String(validated.socksPort)
                    )
                } else {
                    localProxySettingsMessage = AppLocalization.string("System Proxy will activate automatically when connected.")
                }
            } else if validated.allowLAN {
                if state == .connected {
                    localProxySettingsMessage = AppLocalization.string("LAN shared proxy is active.")
                } else {
                    localProxySettingsMessage = AppLocalization.string("LAN shared proxy will start automatically when connected.")
                }
            } else if validated.isEnabled {
                localProxySettingsMessage = AppLocalization.string("The loopback proxy will start with the next TUN connection.")
            } else {
                localProxySettingsMessage = AppLocalization.string("The loopback proxy is off.")
            }
        } catch {
            localProxySettingsMessage = localizedLocalProxyError(error)
        }
    }

    func setAllowLAN(_ enabled: Bool, reconnectTUNIfNeeded: Bool) async {
        guard canChangeNetworkEngine else {
            localProxySettingsMessage = AppLocalization.string(
                "Disconnect before changing the local proxy."
            )
            return
        }
        guard localProxySettings.allowLAN != enabled else { return }
        if state == .connected, networkEngineMode == .tun {
            guard reconnectTUNIfNeeded else {
                localProxySettingsMessage = AppLocalization.string(
                    "Reconnect TUN mode to apply Allow LAN changes."
                )
                return
            }
            var updated = localProxySettings
            updated.allowLAN = enabled
            do {
                let validated = try updated.validated()
                if !isUIReviewMode {
                    try localProxySettingsStore.save(validated)
                }
                localProxySettings = validated
                localProxySettingsMessage = enabled
                    ? AppLocalization.string("Reconnecting TUN to enable LAN shared proxy…")
                    : AppLocalization.string("Reconnecting TUN to disable LAN shared proxy…")
                if !isUIReviewMode {
                    await reconnect(isAutomatic: false)
                }
                if state == .connected {
                    localProxySettingsMessage = validated.allowLAN
                        ? AppLocalization.string("LAN shared proxy is active.")
                        : AppLocalization.string("LAN shared proxy is off.")
                }
            } catch {
                localProxySettingsMessage = localizedLocalProxyError(error)
            }
            return
        }
        setLocalProxyAllowLAN(enabled)
    }

    func requireManager() async throws -> NEVPNManager {
        try privacyConsentStore.requireCurrentConsent()
        if let manager {
            Self.runtimeLogger.info("stage=requireManager source=cache")
            return manager
        }
        Self.runtimeLogger.info("stage=requireManager source=preferences")
        let loaded = try await loadOrCreateManager()
        installManager(loaded)
        observeConfigurationChanges()
        return loaded
    }

    func loadExistingManager(
        for requestedMode: NetworkEngineMode? = nil
    ) async throws -> NEVPNManager? {
        let mode = requestedMode ?? networkEngineMode
        guard mode.requiresSystemExtension else { return nil }
        Self.runtimeLogger.info(
            "stage=queryManagers begin engine=\(mode.rawValue, privacy: .public)"
        )
        let loaded: [NEVPNManager] = switch mode {
        case .transparent:
            try await NETransparentProxyManager.loadAllFromPreferences().map { $0 }
#if AETHERROUTE_INDEPENDENT
        case .tun:
            try await NETunnelProviderManager.loadAllFromPreferences().map { $0 }
#endif
        case .systemProxy:
            []
        }
        let matching = loaded
            .filter { manager in
                (manager.protocolConfiguration as? NETunnelProviderProtocol)?
                    .providerBundleIdentifier ==
                    mode.providerBundleIdentifier
            }
        Self.runtimeLogger.info(
            "stage=queryManagers success total=\(loaded.count, privacy: .public) matching=\(matching.count, privacy: .public)"
        )
        guard matching.count <= 1 else {
            Self.runtimeLogger.error("stage=queryManagers failed reason=duplicates")
            throw TunnelManagerError.duplicateConfigurations
        }
        return matching.first
    }

    func deactivateOpposingNetworkEngineManagers(
        for activeMode: NetworkEngineMode
    ) async {
        do {
#if AETHERROUTE_INDEPENDENT
            if activeMode == .systemProxy {
                let allManagers: [NEVPNManager] =
                    ((try? await NETransparentProxyManager.loadAllFromPreferences().map { $0 }) ?? [])
                    + ((try? await NETunnelProviderManager.loadAllFromPreferences().map { $0 }) ?? [])
                for opposing in allManagers {
                    if opposing.connection.status != .disconnected && opposing.connection.status != .invalid {
                        opposing.connection.stopVPNTunnel()
                    }
                }
                observeOpposingManager(nil, mode: .transparent)
                return
            }
            let opposingMode: NetworkEngineMode = activeMode == .transparent ? .tun : .transparent
            let opposingManagers: [NEVPNManager] = switch activeMode {
            case .transparent:
                try await NETunnelProviderManager.loadAllFromPreferences().map { $0 }
            case .tun:
                try await NETransparentProxyManager.loadAllFromPreferences().map { $0 }
            case .systemProxy:
                []
            }
            for opposing in opposingManagers {
                if opposing.connection.status != .disconnected && opposing.connection.status != .invalid {
                    Self.runtimeLogger.info(
                        "stage=deactivateOpposing stopVPNTunnel opposing=\(opposing.description, privacy: .public)"
                    )
                    opposing.connection.stopVPNTunnel()
                }
                if (opposing.protocolConfiguration as? NETunnelProviderProtocol)?
                    .providerBundleIdentifier == opposingMode.providerBundleIdentifier,
                   !opposing.isEnabled || opposing.localizedDescription != opposingMode.systemConfigurationDescription {
                    let wasPersisting = isPersistingConfiguration
                    isPersistingConfiguration = true
                    defer { isPersistingConfiguration = wasPersisting }
                    try await opposing.loadFromPreferences()
                    opposing.isEnabled = true
                    opposing.localizedDescription = opposingMode.systemConfigurationDescription
                    try await opposing.saveToPreferences()
                    try await opposing.loadFromPreferences()
                    var settleAttempts = 0
                    while opposing.connection.status == .invalid && settleAttempts < 40 {
                        settleAttempts += 1
                        try? await Task.sleep(for: .milliseconds(25))
                    }
                }
            }
            let matching = opposingManagers.filter {
                ($0.protocolConfiguration as? NETunnelProviderProtocol)?
                    .providerBundleIdentifier == opposingMode.providerBundleIdentifier
            }
            observeOpposingManager(matching.count == 1 ? matching.first : nil, mode: opposingMode)
#else
            observeOpposingManager(nil, mode: activeMode)
#endif
        } catch {
            Self.runtimeLogger.error(
                "stage=deactivateOpposing failed reason=\(error.localizedDescription, privacy: .public)"
            )
        }
    }

    func observeOpposingManager(_ manager: NEVPNManager?, mode opposingMode: NetworkEngineMode) {
        if let opposingStatusObserver {
            NotificationCenter.default.removeObserver(opposingStatusObserver)
            self.opposingStatusObserver = nil
        }
        opposingManager = manager
        guard let manager else { return }
        opposingStatusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: manager.connection,
            queue: .main
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.handleOpposingStatusChange(mode: opposingMode)
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.handleOpposingStatusChange(mode: opposingMode)
                }
            }
        }
    }

    func canAdoptExternalSystemStart(providerStatus: NEVPNStatus) -> Bool {
        TunnelLifecycleTransitionPolicy.shouldAdoptExternalSystemStart(
            providerIsConnecting: providerStatus == .connecting || providerStatus == .reasserting,
            isUIReviewMode: isUIReviewMode,
            isPreparing: isPreparing,
            isPersistingConfiguration: isPersistingConfiguration,
            isReloadingConfiguration: isReloadingConfiguration,
            isSwitchingNetworkEngine: isSwitchingNetworkEngine,
            hostIsTransitioning: isTransitioning,
            connectionRequestPending: connectionRequestID != nil,
            connectionAttemptPending: connectionAttemptID != nil,
            disconnectionAttemptPending: disconnectionAttemptID != nil,
            isApplicationTerminating: isApplicationTerminating,
            hasAcceptedPrivacyDisclosure: hasAcceptedPrivacyDisclosure,
            isNetworkSetupRequired: isNetworkSetupRequired,
            permitsNewConnection: distributionConnectionAccess.permitsNewConnection,
            hasActiveProfile: activeProfile != nil
        )
    }

    func handleOpposingStatusChange(mode opposingMode: NetworkEngineMode) {
        guard let opposing = opposingManager,
              opposingMode != networkEngineMode,
              externalSystemSwitchTask == nil,
              canAdoptExternalSystemStart(providerStatus: opposing.connection.status) else {
            return
        }
        Self.runtimeLogger.info(
            "stage=externalSystemStart opposingDetected targetEngine=\(opposingMode.rawValue, privacy: .public)"
        )
        opposing.connection.stopVPNTunnel()
        externalSystemSwitchTask = Task { @MainActor [weak self] in
            for _ in 0..<40 {
                guard !Task.isCancelled, let self, self.opposingManager === opposing else {
                    self?.externalSystemSwitchTask = nil
                    return
                }
                let currentStatus = opposing.connection.status
                if Self.isTerminalProviderStatus(currentStatus) {
                    break
                }
                if currentStatus == .connected {
                    opposing.connection.stopVPNTunnel()
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard let self else { return }
            self.externalSystemSwitchTask = nil
            guard !Task.isCancelled,
                  !self.isApplicationTerminating,
                  !self.isSwitchingNetworkEngine,
                  self.opposingManager === opposing,
                  self.networkEngineMode != opposingMode else {
                return
            }
            if self.isEnabled || self.state == .connected {
                await self.setNetworkEngineMode(opposingMode)
            } else if !self.isTransitioning,
                      self.connectionRequestID == nil,
                      self.connectionAttemptID == nil,
                      self.disconnectionAttemptID == nil {
                await self.setNetworkEngineMode(opposingMode)
                if self.networkEngineMode == opposingMode {
                    await self.setEnabled(true)
                }
            }
        }
    }

    func installManager(_ manager: NEVPNManager) {
        if let statusObserver {
            NotificationCenter.default.removeObserver(statusObserver)
            self.statusObserver = nil
        }
        resetManagerScopedLifecycleState()
        self.manager = manager
        lastObservedProviderStatus = manager.connection.status
        observeStatus()
    }

    func invalidateCachedManager() {
        invalidateConnectionRequest()
        cancelConnectionWatchdog()
        cancelDisconnectionWatchdog()
        cancelRecoveryWatchdog()
        if let statusObserver {
            NotificationCenter.default.removeObserver(statusObserver)
            self.statusObserver = nil
        }
        if let opposingStatusObserver {
            NotificationCenter.default.removeObserver(opposingStatusObserver)
            self.opposingStatusObserver = nil
        }
        opposingManager = nil
        pendingExternalSystemStart = false
        externalSystemSwitchTask?.cancel()
        externalSystemSwitchTask = nil
        resetManagerScopedLifecycleState()
        manager = nil
        connectedSince = nil
        sessionRoutingMode = nil
        sessionNetworkEngineMode = nil
        clearProxySelectionRuntimeState()
    }

    func observeStatus() {
        guard statusObserver == nil, let manager else { return }
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: manager.connection,
            queue: .main
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.updateState()
                }
            } else {
                Task { @MainActor in self?.updateState() }
            }
        }
    }

    var canReloadAfterConfigurationChange: Bool {
        TunnelLifecycleTransitionPolicy.shouldReloadAfterConfigurationChange(
            isUIReviewMode: isUIReviewMode,
            isPreparing: isPreparing,
            isPersistingConfiguration: isPersistingConfiguration,
            isReloadingConfiguration: isReloadingConfiguration,
            isSwitchingNetworkEngine: isSwitchingNetworkEngine,
            hostIsTransitioning: isTransitioning,
            connectionRequestPending: connectionRequestID != nil,
            connectionAttemptPending: connectionAttemptID != nil,
            disconnectionAttemptPending: disconnectionAttemptID != nil,
            providerIsActive: managerConnectionIsActive
        )
    }

    func observeConfigurationChanges() {
        guard configurationObserver == nil else { return }
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNConfigurationChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            if Thread.isMainThread {
                let shouldReload = MainActor.assumeIsolated {
                    self?.canReloadAfterConfigurationChange ?? false
                }
                guard shouldReload else { return }
            }
            Task { @MainActor in
                await self?.reloadAfterConfigurationChange()
            }
        }
    }

    func reloadAfterConfigurationChange() async {
        guard canReloadAfterConfigurationChange else {
            Self.runtimeLogger.info("stage=configurationChange ignored reason=busyOrReview")
            return
        }
        Self.runtimeLogger.info("stage=configurationChange reload begin")
        isReloadingConfiguration = true
        defer { isReloadingConfiguration = false }

        do {
            guard let reloaded = try await loadExistingManager() else {
                guard !isTransitioning,
                      connectionRequestID == nil,
                      connectionAttemptID == nil,
                      !isPersistingConfiguration else {
                    Self.runtimeLogger.info("stage=configurationChange reload skippedAfterAwait reason=transitionStarted")
                    return
                }
                Self.runtimeLogger.info("stage=configurationChange reload result=missing")
                invalidateCachedManager()
                state = .disconnected
                return
            }
            guard !isTransitioning,
                  connectionRequestID == nil,
                  connectionAttemptID == nil,
                  !isPersistingConfiguration,
                  !managerConnectionIsActive else {
                Self.runtimeLogger.info("stage=configurationChange reload skippedAfterAwait reason=transitionOrActive")
                return
            }
            installManager(reloaded)
            updateState()
            await deactivateOpposingNetworkEngineManagers(for: networkEngineMode)
            Self.runtimeLogger.info("stage=configurationChange reload success")
        } catch {
            Self.runtimeLogger.error(
                "stage=configurationChange reload failed error=\(String(reflecting: error), privacy: .public)"
            )
            invalidateCachedManager()
            recordFailure(error, context: .configuration)
        }
    }

    func updateState() {
        if sessionNetworkEngineMode == .systemProxy || (networkEngineMode == .systemProxy && systemProxyDriver.isRunning) {
            if isSwitchingNetworkEngine {
                return
            }
            if systemProxyDriver.isRunning {
                state = .connected
            } else {
                state = .disconnected
                connectedSince = nil
                sessionRoutingMode = nil
                sessionNetworkEngineMode = nil
                clearProxySelectionRuntimeState()
            }
            return
        }
        guard let connection = manager?.connection else {
            Self.runtimeLogger.info("stage=updateState status=missing")
            if isSwitchingNetworkEngine {
                return
            }
            state = .disconnected
            connectedSince = nil
            sessionRoutingMode = nil
            sessionNetworkEngineMode = nil
            clearProxySelectionRuntimeState()
            return
        }
        let status = connection.status
        let previousProviderStatus = lastObservedProviderStatus
        if isSwitchingNetworkEngine {
            // A reconnect is a new session, not uninterrupted connectivity.
            // Do NOT mutate `lastObservedProviderStatus` while switching, and
            // preserve `.disconnecting` if the user cancelled mid-switch.
            if disconnectionAttemptID != nil || !userIntendsToConnect {
                state = status == .disconnected || status == .invalid ? .disconnected : .disconnecting
            } else {
                state = .connecting
            }
            connectedSince = nil
            Self.runtimeLogger.info(
                "stage=updateState switchingNetworkEngine transientStatus=\(status.rawValue, privacy: .public)"
            )
            return
        }
        if pendingExternalSystemStart {
            if disconnectionAttemptID != nil || status == .connected {
                pendingExternalSystemStart = false
            } else if Self.isTerminalProviderStatus(status) {
                pendingExternalSystemStart = false
                lastObservedProviderStatus = status
                Self.runtimeLogger.info("stage=updateState externalSystemStart terminalTriggerConnect")
                Task { @MainActor [weak self] in
                    guard let self, !self.isApplicationTerminating else { return }
                    if self.state == .connecting {
                        self.state = .disconnected
                    }
                    await self.setEnabled(true)
                }
                return
            } else {
                state = .connecting
                return
            }
        }
        if status == .connecting || status == .reasserting,
           (state == .disconnected || isFailed),
           canAdoptExternalSystemStart(providerStatus: status) {
            pendingExternalSystemStart = true
            state = .connecting
            Self.runtimeLogger.info("stage=updateState externalSystemStartDetected")
            connection.stopVPNTunnel()
            return
        }
        if status == .connected, previousProviderStatus != .connected {
            providerConnectionID = UUID()
            readinessVerifiedConnectionID = nil
        } else if status != .connected {
            if providerConnectionID != nil {
                // Requests belong to one connected generation. Reasserting
                // invalidates them too, even without a full disconnect.
                proxySelectionRequests = []
            }
            providerConnectionID = nil
            readinessVerifiedConnectionID = nil
        }
        lastObservedProviderStatus = status

        if readinessFailureStopPending {
            if Self.isTerminalProviderStatus(status) {
                readinessFailureStopPending = false
                cancelConnectionReadiness()
                cancelDisconnectionWatchdog()
                connectedSince = nil
                sessionRoutingMode = nil
                sessionNetworkEngineMode = nil
                clearProxySelectionRuntimeState()
                Self.runtimeLogger.info(
                    "stage=updateState readinessFailureStop completed"
                )
                return
            }
            if status == .disconnecting {
                if disconnectionAttemptID == nil {
                    // The readiness failure is our own stop request working its
                    // way through, so this terminal status is expected.
                    beginDisconnectionWatchdog(selfInitiated: true)
                }
                Self.runtimeLogger.info(
                    "stage=updateState readinessFailureStop pending"
                )
                return
            }
        }

        if TunnelLifecycleTransitionPolicy.shouldArmDisconnectionWatchdog(
            providerIsDisconnecting: status == .disconnecting,
            disconnectionAttemptPending: disconnectionAttemptID != nil
        ) {
            Self.runtimeLogger.info(
                "stage=updateState adoptingDisconnectingStatus"
            )
            // Nobody here asked for this. The provider is going down on its
            // own — killed by macOS for an unanswered IPC, or failed outright —
            // so the watchdog guards the transition but the terminal status it
            // arrives at must still count as unexpected.
            beginDisconnectionWatchdog(selfInitiated: false)
        }

        if disconnectionAttemptID != nil,
           status != .invalid,
           status != .disconnected {
            Self.runtimeLogger.info(
                "stage=updateState preservingDisconnectRequest status=\(status.rawValue, privacy: .public)"
            )
            cancelConnectionReadiness()
            state = .disconnecting
            return
        }

        let readinessGroups = activeProfileSummary.map {
            ProxyConnectionReadinessPolicy.groupsToVerify(summary: $0)
        } ?? []
        let requiresReadiness = status == .connected
            && !readinessGroups.isEmpty
            && providerConnectionID != readinessVerifiedConnectionID

        Self.runtimeLogger.info(
            "stage=updateState status=\(status.rawValue, privacy: .public)"
        )
        let currentIsTerminal = Self.isTerminalProviderStatus(status)
        let previousWasActive = previousProviderStatus.map {
            Self.isActiveProviderStatus($0)
        } ?? false
        let effectiveDisconnectionPending = disconnectionAttemptID != nil
            && disconnectionWasSelfInitiated
        if ProviderTerminationPolicy.isUnexpectedTerminalState(
            currentIsTerminal: currentIsTerminal,
            previousWasActive: previousWasActive,
            connectionAttemptPending: connectionAttemptID != nil,
            // Only a stop this host requested makes a terminal status expected.
            // Adopting the provider's own `.disconnecting` also arms the
            // watchdog, and counting that as a pending request is what used to
            // classify a macOS-killed extension as a normal disconnect.
            disconnectionAttemptPending: effectiveDisconnectionPending
        ) {
            Self.runtimeLogger.error(
                "stage=updateState unexpectedTerminal status=\(status.rawValue, privacy: .public) previous=\(previousProviderStatus?.rawValue ?? -1, privacy: .public)"
            )
            handleUnexpectedProviderTermination(
                connection,
                previousProviderStatus: previousProviderStatus
            )
            return
        }
        if TunnelLifecycleTransitionPolicy.shouldAwaitProviderActivation(
            currentIsTerminal: currentIsTerminal,
            previousWasActive: previousWasActive,
            connectionRequestPending: connectionRequestID != nil,
            connectionAttemptPending: connectionAttemptID != nil,
            disconnectionAttemptPending: effectiveDisconnectionPending
        ) {
            Self.runtimeLogger.info(
                "stage=updateState awaitingProviderActivation status=\(status.rawValue, privacy: .public) previous=\(previousProviderStatus?.rawValue ?? -1, privacy: .public)"
            )
            state = .connecting
            return
        }
        // Once the provider reports connected its network settings are
        // installed and the tunnel already carries traffic. Holding the UI in
        // `.connecting` until the readiness probe returns made a working
        // tunnel look broken for as long as the slowest node took to answer.
        // Readiness is now a background quality signal, so surface the usable
        // connection immediately and let `connectionQuality` report the rest.
        state = switch status {
        case .invalid, .disconnected: .disconnected
        case .connecting: .connecting
        case .reasserting: .recovering
        case .connected: .connected
        case .disconnecting: .disconnecting
        @unknown default: .failed(AppLocalization.string("Unknown network extension status"))
        }
        if status == .reasserting {
            connectedSince = connection.connectedDate ?? connectedSince
        }
        if status == .connected {
            refreshOlderRoutingResourcesAfterConnection()
            cancelConnectionWatchdog()
            // The tunnel carries traffic again, so the next unexpected drop
            // starts from a full budget rather than inheriting this one's.
            if automaticReconnectAttempt != 0 {
                Self.runtimeLogger.info(
                    "stage=automaticReconnect recovered afterAttempts=\(self.automaticReconnectAttempt, privacy: .public)"
                )
                automaticReconnectAttempt = 0
            }
            cancelAutomaticReconnect(reason: "connected")
            cancelStartupRestore(reason: "connected")
        }
        switch state {
        case .connected, .recovering, .disconnected, .failed:
            cancelConnectionWatchdog()
            cancelDisconnectionWatchdog()
        case .privacyConsentRequired, .loading, .connecting, .disconnecting:
            break
        }
        if state == .recovering {
            beginRecoveryWatchdogIfNeeded()
        } else {
            cancelRecoveryWatchdog()
        }
        if !distributionConnectionAccess.permitsNewConnection,
           state == .connecting || state == .connected || state == .recovering {
            invalidateConnectionRequest()
            cancelConnectionWatchdog()
            cancelConnectionReadiness()
            // A licensing stop is ours, and must not be undone by a reconnect.
            beginDisconnectionWatchdog(selfInitiated: true)
            manager?.connection.stopVPNTunnel()
            state = .disconnecting
            connectedSince = nil
            sessionRoutingMode = nil
            sessionNetworkEngineMode = nil
            clearProxySelectionRuntimeState()
            return
        }
        if case .failed = state, failureContext == nil {
            failureContext = .provider
        }
        if status == .connected {
            connectedSince = manager?.connection.connectedDate ?? connectedSince ?? .now
            let provider = manager?.protocolConfiguration as? NETunnelProviderProtocol
            do {
                sessionRoutingMode = try TunnelProviderConfigurationCodec.routingMode(
                    from: provider?.providerConfiguration
                )
                sessionNetworkEngineMode = NetworkEngineMode(
                    providerBundleIdentifier: provider?.providerBundleIdentifier
                )
            } catch {
                manager?.connection.stopVPNTunnel()
                userIntendsToConnect = false
                disconnectionWasSelfInitiated = true
                cancelConnectionReadiness()
                connectedSince = nil
                sessionRoutingMode = nil
                sessionNetworkEngineMode = nil
                recordFailure(error, context: .configuration)
                return
            }
            // Telemetry starts with the usable tunnel rather than waiting on
            // the quality probe, so the dashboard is live immediately.
            startTelemetryPollingIfNeeded()
            if requiresReadiness, let connectionID = providerConnectionID {
                startConnectionReadinessCheck(
                    groups: readinessGroups,
                    connectionID: connectionID
                )
            } else {
                isVerifyingProxyReadiness = false
            }
            return
        }

        cancelConnectionReadiness()
        switch state {
        case .disconnected, .failed:
            connectedSince = nil
            sessionRoutingMode = nil
            sessionNetworkEngineMode = nil
            clearProxySelectionRuntimeState()
        case .privacyConsentRequired, .loading, .connecting, .recovering, .connected,
             .disconnecting:
            break
        }
    }

    func localizedLocalProxyError(_ error: Error) -> String {
        if let localError = error as? LocalProxySettingsError {
            switch localError {
            case .unsupportedVersion:
                return AppLocalization.string("The local proxy settings version is not supported.")
            case let .invalidHTTPPort(port):
                return AppLocalization.format("HTTP proxy port %@ is outside the supported range.", String(port))
            case let .invalidSOCKSPort(port):
                return AppLocalization.format("SOCKS5 proxy port %@ is outside the supported range.", String(port))
            case let .duplicatePorts(port):
                return AppLocalization.format("HTTP and SOCKS5 proxy ports cannot both use %@.", String(port))
            case let .invalidBypassDomain(domain):
                return AppLocalization.format("Bypass domain entry ‘%@’ is not valid.", domain)
            case let .invalidLANAuthUsername(username):
                return AppLocalization.format("LAN proxy username ‘%@’ is not valid.", username)
            case let .invalidAllowedCIDR(cidr):
                return AppLocalization.format("Allowed LAN client CIDR ‘%@’ is not valid.", cidr)
            case .disabled:
                return AppLocalization.string("Enable local proxy before copying a shell command or PAC script.")
            }
        }
        if let lanError = error as? LANProxyError {
            switch lanError {
            case let .invalidPort(port):
                return AppLocalization.format("Port %@ is not valid.", String(port))
            case .invalidHandshake:
                return AppLocalization.string("Invalid proxy handshake.")
            case let .remoteConnectionFailed(reason):
                return AppLocalization.format("Remote connection failed: %@", reason)
            }
        }
        if let dnsError = error as? DNSRuntimePolicyError {
            switch dnsError {
            case .appGroupUnavailable:
                return AppLocalization.string("AetherRoute could not access its shared storage. Quit and reopen the app, then try again.")
            case .decodingFailed, .invalidProfileDigest:
                return AppLocalization.string("The saved DNS runtime policy is malformed.")
            case .encodingFailed, .writeFailed:
                return AppLocalization.string("The DNS runtime policy could not be saved.")
            case let .fileTooLarge(size):
                return AppLocalization.format("The DNS runtime policy file is too large (%lld bytes).", Int64(size))
            case let .unsupportedFormat(version):
                return AppLocalization.format("The DNS runtime policy format version %lld is unsupported.", Int64(version))
            }
        }
        if case let SystemProxyConfiguratorError.commandFailed(command, exitCode, _) = error {
            return AppLocalization.format("System proxy command ‘%@’ failed (exit %lld).", command, Int64(exitCode))
        }
        return error.localizedDescription
    }
}

extension LocalProxySettings {
    func localizedLANConfigurationGuide(lanIP: String) -> String {
        AppLocalization.format(
            "[AetherRoute LAN Shared Proxy]\nConfigure proxy settings on devices on the same Wi-Fi network:\n• Proxy Type: HTTP / Web Proxy (Manual)\n• Server / Hostname: %@\n• Port: %@\n(SOCKS5 Port: %@)",
            lanIP,
            String(httpPort),
            String(socksPort)
        )
    }
}
