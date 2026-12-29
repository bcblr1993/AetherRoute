import AetherRouteKit
import CryptoKit
import Foundation
import Network
import NetworkExtension
import OSLog

extension TunnelManager {
    func importProfile(from url: URL, allowAutoActivate: Bool = true) {
        guard ensurePrivacyConsent() else {
            profileMessage = PrivacyConsentError.required.localizedDescription
            return
        }
        guard canImportOrAddProfile else {
            profileMessage = AppLocalization.string(
                "Wait for current profile operations to finish before importing."
            )
            profileMessageIsError = true
            return
        }
        isImportingProfile = true
        profileMessage = AppLocalization.string("Importing profile…")
        profileMessageIsError = false
        profileImportTask = Task { [weak self] in
            guard let self else { return }
            defer {
                isImportingProfile = false
                profileImportTask = nil
            }

            do {
                let store = try ProfileCatalogStore.applicationGroup()
                let shouldActivate = (allowAutoActivate && !isEnabled) || activeProfileID == nil
                let outcome = try await ProfileFileImporter.importProfileWithOutcome(
                    from: url,
                    into: store,
                    makeActive: shouldActivate
                )
                await applyProductionProfileCatalog(outcome.catalog)
                diagnosticEvents.record(.profileImported)
                let unreadable = outcome.unreadableCertificateAuthorityPaths
                if unreadable.isEmpty {
                    profileMessage = shouldActivate
                        ? AppLocalization.string("Profile imported and activated.")
                        : AppLocalization.string("Profile imported into library.")
                    profileMessageIsError = false
                } else {
                    // The profile works; only nodes pinned to these CA files
                    // will refuse to connect, so say which and how to fix it.
                    profileMessage = AppLocalization.format(
                        "Profile imported, but AetherRoute could not read the CA file %@. Nodes that use it will not connect; paste the certificate into ca-str instead.",
                        unreadable.joined(separator: ", ")
                    )
                    profileMessageIsError = true
                }
            } catch is CancellationError {
                profileMessage = AppLocalization.string("Profile import cancelled.")
                profileMessageIsError = false
            } catch {
                diagnosticEvents.record(.profileOperationFailed)
                profileMessage = localizedProfileOperationError(error)
                profileMessageIsError = true
            }
        }
    }

    func cancelProfileImport() {
        profileImportTask?.cancel()
    }

    @discardableResult
    func createNativeProfile(node: AetherNode) async -> Bool {
        guard ensurePrivacyConsent() else { return false }
        guard canImportOrAddProfile else {
            profileMessage = AppLocalization.string(
                "Wait for current profile operations to finish before adding node."
            )
            profileMessageIsError = true
            return false
        }

        isUpdatingProfiles = true
        defer { isUpdatingProfiles = false }
        do {
            let profileName = AppLocalization.format(
                "%@ · Manual",
                node.name
            )
            let shouldActivate = !isEnabled || activeProfileID == nil
            if isUIReviewMode {
                let yaml = try AetherNodeProfileCompiler.compile(node: node)
                let managed = ManagedProfile(
                    profile: ActiveProfile(
                        name: profileName,
                        yaml: yaml,
                        nativeNodes: [node]
                    )
                )
                installReviewProfileCatalog(
                    ProfileCatalog(
                        activeProfileID: shouldActivate ? managed.id : activeProfileID,
                        profiles: profiles + [managed]
                    )
                )
            } else {
                try await performProductionProfileCatalogOperation {
                    try ProfileCatalogStore.applicationGroup().addNative(
                        nodes: [node],
                        suggestedName: profileName,
                        makeActive: shouldActivate
                    )
                }
            }
            diagnosticEvents.record(.profileImported)
            profileMessage = shouldActivate
                ? AppLocalization.string("Manual node created and activated.")
                : AppLocalization.string("Manual node created in library.")
            profileMessageIsError = false
            return true
        } catch {
            diagnosticEvents.record(.profileOperationFailed)
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return false
        }
    }

    @discardableResult
    func updateNativeProfile(id: UUID, nodes: [AetherNode]) async -> Bool {
        guard ensurePrivacyConsent() else { return false }
        guard canModifyProfile(id: id) else {
            profileMessage = profileEditLockReason ?? AppLocalization.string(
                "Stop the secure connection before changing profiles."
            )
            profileMessageIsError = true
            return false
        }

        isUpdatingProfiles = true
        defer { isUpdatingProfiles = false }
        do {
            if isUIReviewMode {
                guard let index = profiles.firstIndex(where: { $0.id == id }),
                      profiles[index].profile.nativeNodes != nil,
                      profiles[index].profile.subscription == nil else {
                    throw ProfileCatalogStoreError.notNativeProfile
                }
                let yaml = try AetherNodeProfileCompiler.compile(nodes: nodes)
                var updatedProfiles = profiles
                updatedProfiles[index] = ManagedProfile(
                    id: id,
                    profile: ActiveProfile(
                        name: profiles[index].profile.name,
                        yaml: yaml,
                        nativeNodes: nodes
                    )
                )
                installReviewProfileCatalog(
                    ProfileCatalog(
                        activeProfileID: activeProfileID,
                        profiles: updatedProfiles
                    )
                )
            } else {
                let previousYAML = profiles.first(where: { $0.id == id })?.profile.yaml
                // UserDefaults is documented thread-safe; it is only
                // read and written here, off the main actor.
                nonisolated(unsafe) let defaults = userDefaults
                try await performProductionProfileCatalogOperation {
                    let catalog = try ProfileCatalogStore.applicationGroup().updateNative(
                        id: id,
                        nodes: nodes
                    )
                    // Editing nodes rewrites the profile's text; keep the
                    // node choices, modes and DNS override that still apply.
                    if let previousYAML,
                       let updated = catalog.profiles.first(where: { $0.id == id }) {
                        ProfileSettingsMigration.migrateInApplicationGroup(
                            fromYAML: previousYAML,
                            toYAML: updated.profile.yaml,
                            defaults: defaults,
                            overrides: updated.profile.overrides
                        )
                    }
                    return catalog
                }
            }
            diagnosticEvents.record(.profileImported)
            profileMessage = AppLocalization.string("Native nodes updated.")
            profileMessageIsError = false
            return true
        } catch {
            diagnosticEvents.record(.profileOperationFailed)
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return false
        }
    }

    func makePortableArchive(password: String) async -> Data? {
        guard ensurePrivacyConsent(), !isTransferringProfiles, !profiles.isEmpty else {
            profileMessage = AppLocalization.string(
                "No profiles available to export."
            )
            profileMessageIsError = true
            return nil
        }
        let catalog = ProfileCatalog(
            activeProfileID: activeProfileID,
            profiles: profiles
        )
        isTransferringProfiles = true
        defer { isTransferringProfiles = false }
        do {
            let archive = try await Task.detached(priority: .userInitiated) {
                try PortableProfileArchiveCodec().seal(
                    catalog: catalog,
                    password: password
                )
            }.value
            profileMessage = nil
            profileMessageIsError = false
            return archive
        } catch {
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return nil
        }
    }

    @discardableResult
    func importPortableArchive(
        from url: URL,
        password: String
    ) async -> Bool {
        guard ensurePrivacyConsent() else { return false }
        guard canModifyProfiles else {
            profileMessage = profileEditLockReason ?? AppLocalization.string(
                "Stop the secure connection before changing profiles."
            )
            profileMessageIsError = true
            return false
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        isTransferringProfiles = true
        defer { isTransferringProfiles = false }
        do {
            let payload = try await Task.detached(priority: .userInitiated) {
                let values = try url.resourceValues(forKeys: [.fileSizeKey])
                if let size = values.fileSize,
                   size > PortableProfileArchiveCodec.maximumArchiveBytes {
                    throw PortableProfileArchiveError.archiveTooLarge(size)
                }
                let data = try Data(
                    contentsOf: url,
                    options: [.mappedIfSafe]
                )
                return try PortableProfileArchiveCodec().open(
                    data,
                    password: password
                )
            }.value

            let catalog: ProfileCatalog
            if isUIReviewMode {
                catalog = mergeReviewCatalog(payload.catalog)
            } else {
                let importedCatalog = payload.catalog
                catalog = try await Task.detached(priority: .userInitiated) {
                    try ProfileCatalogStore.applicationGroup()
                        .mergeValidated(importedCatalog)
                }.value
            }
            if isUIReviewMode {
                installReviewProfileCatalog(catalog)
            } else {
                await applyProductionProfileCatalog(catalog)
            }
            profileMessage = AppLocalization.format(
                "%lld profiles are available after secure import.",
                Int64(catalog.profiles.count)
            )
            profileMessageIsError = false
            return true
        } catch {
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return false
        }
    }

    func confirmPendingExternalFileImport() {
        guard let url = pendingExternalFileImportURL else { return }
        pendingExternalFileImportURL = nil
        importProfile(from: url, allowAutoActivate: false)
    }

    func cancelPendingExternalFileImport() {
        pendingExternalFileImportURL = nil
    }

    func cancelPendingExternalArchiveImport() {
        pendingExternalArchiveURL = nil
    }

    func reportPortableArchiveSaved() {
        profileMessage = AppLocalization.string("Portable archive saved securely.")
        profileMessageIsError = false
    }

    func handleExternalURL(_ url: URL) {
        externalSubscriptionLinkError = nil
        if url.isFileURL {
            if url.pathExtension.lowercased() == "aetherroute" {
                pendingExternalFileImportURL = nil
                pendingExternalArchiveURL = url
            } else {
                pendingExternalArchiveURL = nil
                pendingExternalFileImportURL = url
            }
            AppWindowManager.shared.showMainWindow()
            return
        }

        do {
            pendingExternalSubscription = try ExternalSubscriptionLinkParser
                .parse(url)
            clearProfileMessage()
        } catch let error as ExternalSubscriptionLinkError {
            pendingExternalSubscription = nil
            externalSubscriptionLinkError = error.localizedDescription
        } catch {
            pendingExternalSubscription = nil
            externalSubscriptionLinkError = AppLocalization.string(
                "This AetherRoute link could not be opened safely."
            )
        }
    }

    func cancelExternalSubscriptionImport() {
        pendingExternalSubscription = nil
    }

    func dismissExternalSubscriptionLinkError() {
        externalSubscriptionLinkError = nil
    }

    @discardableResult
    func addBypassRule(_ input: String) async -> Bool {
        guard ensurePrivacyConsent() else { return false }
        guard canModifyBypassPolicy else {
            bypassPolicyMessage = bypassPolicyLockReason ?? AppLocalization.string(
                "Wait for the current change to finish."
            )
            bypassPolicyMessageIsError = true
            return false
        }
        isUpdatingBypassPolicy = true
        defer { isUpdatingBypassPolicy = false }
        do {
            let updated = try bypassPolicy.adding(BypassRule.parse(input))
            let wasConnected = (state == .connected && !isUIReviewMode)
            try await persistBypassPolicy(updated)
            bypassPolicyMessage = AppLocalization.string(
                wasConnected
                    ? "Bypass rule added and active immediately."
                    : "Bypass rule added."
            )
            bypassPolicyMessageIsError = false
            return true
        } catch {
            bypassPolicyMessage = localizedProfileOperationError(error)
            bypassPolicyMessageIsError = true
            return false
        }
    }

    func removeBypassRule(id: UUID) async {
        guard ensurePrivacyConsent() else { return }
        guard canModifyBypassPolicy else {
            bypassPolicyMessage = bypassPolicyLockReason ?? AppLocalization.string(
                "Wait for the current change to finish."
            )
            bypassPolicyMessageIsError = true
            return
        }
        isUpdatingBypassPolicy = true
        defer { isUpdatingBypassPolicy = false }
        do {
            let wasConnected = (state == .connected && !isUIReviewMode)
            try await persistBypassPolicy(bypassPolicy.removing(id: id))
            bypassPolicyMessage = AppLocalization.string(
                wasConnected
                    ? "Bypass rule removed and active immediately."
                    : "Bypass rule removed."
            )
            bypassPolicyMessageIsError = false
        } catch {
            bypassPolicyMessage = localizedProfileOperationError(error)
            bypassPolicyMessageIsError = true
        }
    }

    @discardableResult
    func confirmExternalSubscriptionImport(
        id: UUID
    ) async -> Bool {
        guard let request = pendingExternalSubscription,
              request.id == id else {
            return false
        }
        if !hasAcceptedPrivacyDisclosure {
            await acceptPrivacyDisclosure()
        }
        guard await addSubscription(
            urlText: request.subscriptionURL.absoluteString
        ) else {
            return false
        }
        pendingExternalSubscription = nil
        return true
    }

    @discardableResult
    func addSubscription(urlText: String) async -> Bool {
        guard ensurePrivacyConsent() else { return false }
        guard canImportOrAddProfile else {
            profileMessage = AppLocalization.string(
                "Wait for current profile operations to finish before adding subscription."
            )
            profileMessageIsError = true
            return false
        }
#if !AETHERROUTE_DEVELOPMENT_PREVIEW
        guard !isUIReviewMode else { return false }
#endif

        let trimmed = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            guard let url = URL(string: trimmed) else {
                throw ProfileSubscriptionError.invalidURL
            }
            let subscription = try ProfileSubscription(url: url)
            isRefreshingSubscription = true
            defer { isRefreshingSubscription = false }

            let shouldActivate = !isEnabled || activeProfileID == nil
            switch try await subscriptionClient.fetch(subscription) {
            case let .updated(data, metadata, report):
                let suggestedName = metadata.providerProfileName
                    ?? subscriptionDisplayName(for: url)
#if AETHERROUTE_DEVELOPMENT_PREVIEW
                if isUIReviewMode {
                    try installPreviewSubscriptionProfile(
                        data: data,
                        suggestedName: suggestedName,
                        subscription: metadata,
                        makeActive: shouldActivate
                    )
                } else {
                    try await performProductionProfileCatalogOperation {
                        try ProfileCatalogStore.applicationGroup().addValidated(
                            data: data,
                            suggestedName: suggestedName,
                            subscription: metadata,
                            makeActive: shouldActivate
                        )
                    }
                }
#else
                try await performProductionProfileCatalogOperation {
                    try ProfileCatalogStore.applicationGroup().addValidated(
                        data: data,
                        suggestedName: suggestedName,
                        subscription: metadata,
                        makeActive: shouldActivate
                    )
                }
#endif
                let baseMsg: String.LocalizationValue = shouldActivate
                    ? "Subscription downloaded and activated."
                    : "Subscription downloaded into library."
                let partialMsg: String = shouldActivate
                    ? "Subscription downloaded and activated. %lld usable nodes imported; %lld invalid nodes skipped."
                    : "Subscription downloaded into library. %lld usable nodes imported; %lld invalid nodes skipped."
                profileMessage = subscriptionSuccessMessage(
                    base: baseMsg,
                    partial: partialMsg,
                    report: report
                )
                profileMessageIsError = false
                return true
            case .notModified:
                throw ProfileSubscriptionError.notModifiedWithoutActiveProfile
            }
        } catch {
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return false
        }
    }

#if AETHERROUTE_DEVELOPMENT_PREVIEW
    /// The unsigned preview deliberately has no Network Extension or shared
    /// Keychain entitlement. Subscription validation is still useful during
    /// evaluation, so keep its result in the same in-memory review catalog as
    /// manually entered nodes instead of silently ignoring the action.
    func installPreviewSubscriptionProfile(
        data: Data,
        suggestedName: String,
        subscription: ProfileSubscription,
        makeActive: Bool = true
    ) throws {
        try ProfileImportValidator.validate(data: data)
        guard let yaml = String(data: data, encoding: .utf8) else {
            throw ProfileImportError.notUTF8
        }
        guard profiles.count < ProfileCatalogStore.maximumProfiles else {
            throw ProfileCatalogStoreError.profileLimitReached(
                ProfileCatalogStore.maximumProfiles
            )
        }

        let cleanName = suggestedName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let managed = ManagedProfile(
            profile: ActiveProfile(
                name: cleanName.isEmpty ? "Imported profile" : cleanName,
                yaml: yaml,
                subscription: subscription
            )
        )
        let shouldActivate = makeActive || profiles.isEmpty
        installReviewProfileCatalog(
            ProfileCatalog(
                activeProfileID: shouldActivate ? managed.id : activeProfileID,
                profiles: profiles + [managed]
            )
        )
    }
#endif

    func refreshSubscription() async {
        await refreshSubscription(isAutomatic: false)
    }

    func activateProfile(id: UUID) async {
        Self.runtimeLogger.info("stage=activateProfile requested id=\(id.uuidString, privacy: .public) activeProfileID=\(String(describing: self.activeProfileID), privacy: .public) canActivate=\(self.canActivateProfile)")
        guard id != activeProfileID else {
            Self.runtimeLogger.info("stage=activateProfile alreadyActive id=\(id.uuidString, privacy: .public)")
            return
        }
        guard canActivateProfile else {
            Self.runtimeLogger.error("stage=activateProfile blocked by canActivateProfile")
            profileMessage = AppLocalization.string(
                "Wait for the current network operation to finish before changing profiles."
            )
            profileMessageIsError = true
            return
        }
        let previousProfileID = activeProfileID
        let shouldReconnect = isEnabled || managerConnectionIsActive
        let intentEpoch = userIntentEpoch
        isUpdatingProfiles = true
        activatingProfileID = id
        defer {
            isUpdatingProfiles = false
            activatingProfileID = nil
        }

        // Preflight target profile existence, syntax/plugin safety, and native
        // dialer-proxy links BEFORE touching the active profile or tearing down
        // a healthy running tunnel.
        guard let candidateManaged = profiles.first(where: { $0.id == id }) else {
            profileMessage = ProfileCatalogStoreError.activeProfileNotFound.localizedDescription
            profileMessageIsError = true
            return
        }
        let candidateProfile = candidateManaged.profile
        let prebuiltReload: PreparedReloadProfile?
        do {
            if let nativeNodes = candidateProfile.nativeNodes {
                try AetherNodeProfileCompiler.validateDialerProxies(in: nativeNodes)
            }
            let compiledCandidateYAML = effectiveProfileYAML(for: candidateProfile)
            _ = try ProfileImportValidator.validate(data: Data(compiledCandidateYAML.utf8))
            if !isUIReviewMode && shouldReconnect {
                let currentRoutingMode = sessionRoutingMode ?? routingMode
                prebuiltReload = try await prepareReloadProfilePayload(
                    for: candidateProfile,
                    requestedMode: currentRoutingMode
                )
            } else {
                prebuiltReload = nil
            }
        } catch {
            profileMessage = error.localizedDescription
            profileMessageIsError = true
            return
        }

        if !isUIReviewMode, state == .connected, let preparedReload = prebuiltReload {
            do {
                profileMessage = AppLocalization.string("Switching profile…")
                profileMessageIsError = false
                let client = makeProxySelectionProviderClient()
                Self.runtimeLogger.info(
                    "stage=activateProfile sending live reload payload bytes=\(preparedReload.payloadData.count) resources=\(preparedReload.routingResources.count)"
                )
                try await reloadActiveProfileStagingResources(preparedReload, via: client)
                Self.runtimeLogger.info("stage=activateProfile live reload succeeded")
                try await applyProfileActivation(
                    id: id,
                    preserveConnectedRuntimeState: true
                )
                clearProxySelectionRuntimeState()
                cancelConnectionReadiness()
                readinessVerifiedConnectionID = nil
                await finalizeLiveProfileReload(client: client, resetReadiness: false)
                let readinessGroups = activeProfileSummary.map {
                    ProxyConnectionReadinessPolicy.groupsToVerify(summary: $0)
                } ?? []
                if let connectionID = providerConnectionID, !readinessGroups.isEmpty {
                    startConnectionReadinessCheck(
                        groups: readinessGroups,
                        connectionID: connectionID
                    )
                }
                profileMessage = AppLocalization.string(
                    "Profile switched without manual disconnection."
                )
                profileMessageIsError = false
                return
            } catch {
                Self.runtimeLogger.error(
                    "stage=activateProfile liveReloadFailed error=\(String(reflecting: error), privacy: .public), falling back to reconnect"
                )
            }
        }

        do {
            if shouldReconnect {
                profileMessage = AppLocalization.string("Switching profile…")
                profileMessageIsError = false
                await setEnabled(false, isAutomaticReconnect: false, clearsUserIntent: false)
                guard await waitForProviderToBecomeInactive() else {
                    throw LocalizedConnectionError(
                        message: AppLocalization.string(
                            "The current connection did not stop in time."
                        ),
                        reason: "profileSwitchStopTimeout"
                    )
                }
                guard !isApplicationTerminating, userIntentEpoch == intentEpoch else {
                    return
                }
            }

            try await applyProfileActivation(id: id)
            guard shouldReconnect else {
                profileMessage = AppLocalization.string("Profile activated.")
                profileMessageIsError = false
                return
            }

            guard !isApplicationTerminating, userIntentEpoch == intentEpoch else {
                return
            }
            await setEnabled(true)
            let settled = await waitForConnectionToSettle()
            guard !isApplicationTerminating, userIntentEpoch == intentEpoch else {
                return
            }
            guard settled else {
                throw LocalizedConnectionError(
                    message: AppLocalization.string(
                        "The selected profile could not establish a working connection."
                    ),
                    reason: "profileActivationConnectFailed"
                )
            }
            profileMessage = AppLocalization.string(
                "Profile switched without manual disconnection."
            )
            profileMessageIsError = false
        } catch {
            if shouldReconnect,
               let previousProfileID,
               !isApplicationTerminating,
               !isSwitchingNetworkEngine,
               userIntentEpoch == intentEpoch,
               userIntendsToConnect {
                if managerConnectionIsActive {
                    if state == .connected || state == .connecting || state == .recovering {
                        await setEnabled(false, isAutomaticReconnect: false, clearsUserIntent: false)
                    } else {
                        manager?.connection.stopVPNTunnel()
                    }
                    _ = await waitForProviderToBecomeInactive()
                }
                guard !isApplicationTerminating, userIntentEpoch == intentEpoch, userIntendsToConnect else {
                    return
                }
                do {
                    if previousProfileID != activeProfileID {
                        try await applyProfileActivation(id: previousProfileID)
                    }
                    await setEnabled(true)
                    let restored = await waitForConnectionToSettle()
                    profileMessage = restored
                        ? AppLocalization.string(
                            "The selected profile failed. The previous profile was restored."
                        )
                        : AppLocalization.string(
                            "The selected profile and automatic rollback both failed."
                        )
                } catch {
                    profileMessage = AppLocalization.string(
                        "The selected profile and automatic rollback both failed."
                    )
                }
            } else if isApplicationTerminating || userIntentEpoch != intentEpoch {
                return
            } else {
                profileMessage = localizedConnectionError(error).localizedDescription
            }
            profileMessageIsError = true
        }
    }

    func finalizeLiveProfileReload(
        client: ProxySelectionProviderClient,
        resetReadiness: Bool = true
    ) async {
        if resetReadiness {
            clearProxySelectionRuntimeState()
            cancelConnectionReadiness()
            readinessVerifiedConnectionID = nil
        }
        await syncGlobalSelector(client: client)
        proxySelectionRefreshedAt.removeAll()
        for group in activeProfileSummary?.proxyGroups ?? [] where group.strategy.caseInsensitiveCompare("select") == .orderedSame {
            if let snapshot = try? await client.snapshot(group: group.name) {
                proxySelections[group.name] = snapshot
            }
        }
        startTelemetryPollingIfNeeded()
        if resetReadiness {
            let readinessGroups = activeProfileSummary.map {
                ProxyConnectionReadinessPolicy.groupsToVerify(summary: $0)
            } ?? []
            if let connectionID = providerConnectionID, !readinessGroups.isEmpty {
                startConnectionReadinessCheck(
                    groups: readinessGroups,
                    connectionID: connectionID
                )
            }
        }
    }

    func applyProfileActivation(
        id: UUID,
        preserveConnectedRuntimeState: Bool = false
    ) async throws {
        if isUIReviewMode {
            guard profiles.contains(where: { $0.id == id }) else {
                throw ProfileCatalogStoreError.activeProfileNotFound
            }
            installReviewProfileCatalog(
                ProfileCatalog(activeProfileID: id, profiles: profiles),
                preserveConnectedRuntimeState: preserveConnectedRuntimeState
            )
            return
        }
        try await performProductionProfileCatalogOperation(
            preserveConnectedRuntimeState: preserveConnectedRuntimeState
        ) {
            try ProfileCatalogStore.applicationGroup().activate(id: id)
        }
    }

    enum LiveReloadStrategy: Sendable {
        case hotReloadRulesOnly
        case hotReloadFull
        case fullRestart
    }

    struct PreparedReloadProfile: Sendable {
        let payloadData: Data
        let routingResources: [RoutingResourceKind: Data]
    }

    func reloadActiveProfileStagingResources(
        _ prepared: PreparedReloadProfile,
        via client: ProxySelectionProviderClient,
        strategy: LiveReloadStrategy = .hotReloadFull
    ) async throws {
        try await client.stageRoutingResources(prepared.routingResources)
        switch strategy {
        case .hotReloadRulesOnly:
            try await client.hotReloadRules(payload: prepared.payloadData, reloadOutbounds: false)
        case .hotReloadFull:
            try await client.hotReloadRules(payload: prepared.payloadData, reloadOutbounds: true)
        case .fullRestart:
            try await client.reloadActiveProfile(payload: prepared.payloadData)
        }
    }

    func prepareReloadProfilePayload(
        for explicitProfile: ActiveProfile? = nil,
        requestedMode: RoutingMode
    ) async throws -> PreparedReloadProfile {
        guard let targetProfile = explicitProfile ?? activeProfile else {
            throw ActiveProfileStoreError.noActiveProfile
        }
        if let nativeNodes = targetProfile.nativeNodes {
            try AetherNodeProfileCompiler.validateDialerProxies(in: nativeNodes)
        }
        Self.runtimeLogger.info("stage=prepareReloadProfilePayload begin")
        isUpdatingRoutingResources = true
        defer { isUpdatingRoutingResources = false }
        let rawProfileYAML = targetProfile.yaml
        let requestedBypassPolicy = Self.sanitizeBypassPolicy(bypassPolicy)
        let currentCustomRules = Self.bypassDomainCustomRules(for: requestedBypassPolicy) + customRules
        let remoteRules = await ruleProviderEngine.compileActiveRules()
        let enableDomesticDirect = isDomesticOptimizationEnabled
        let baseProfileYAML = await effectiveProfileYAMLOffMainActor(for: targetProfile)
        let profileYAML = await Task.detached(priority: .userInitiated) {
            DomesticRoutingOptimizer.optimizedProfile(
                for: baseProfileYAML,
                customRules: currentCustomRules,
                remoteRules: remoteRules,
                enableDomesticDirect: enableDomesticDirect
            )
        }.value
#if AETHERROUTE_QA_AUTOMATION
        if let appGroupDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppConstants.appGroup)?
            .appendingPathComponent("Library/Application Support/AetherRoute", isDirectory: true) {
            try? FileManager.default.createDirectory(at: appGroupDir, withIntermediateDirectories: true)
            try? rawProfileYAML.write(to: appGroupDir.appendingPathComponent("debug_profile_raw.yaml"), atomically: true, encoding: .utf8)
            try? profileYAML.write(to: appGroupDir.appendingPathComponent("debug_profile_optimized.yaml"), atomically: true, encoding: .utf8)
        }
#endif
        let storeFactory = routingResourceStoreFactory
        let downloadClient = routingResourceDownloadClient
        let bundleDirectory = bundledResourceDirectoryURL
        let requestedDNSPolicy = dnsRuntimePolicy
        let inMemoryGlobalSelection = proxySelections["GLOBAL"]?.selectedMember
        let reloadInput = try await Task.detached(
            priority: .userInitiated
        ) {
            let store = try storeFactory()
            let bundled = try BundledRoutingResources(
                directoryURL: bundleDirectory
            ).installMissingResources(for: profileYAML, in: store)
            let downloaded = try await downloadClient
                .ensureRequiredResources(
                    for: profileYAML,
                    in: store
                )
            try store.prepareRuntimeResources(for: profileYAML)
            let routingResources = try store.launchResourceSnapshot(for: profileYAML)
            if let geoSiteData = routingResources[.geoSite],
               let unknown = try GeoSiteCategoryIndex(data: geoSiteData)
                .unknownCategories(in: currentCustomRules).first {
                throw CustomRuleGeoSiteError.unknownCategory(unknown)
            }
            let persistedSelections = (try? ProxySelectionStore
                .applicationGroup()
                .selections(forProfileYAML: rawProfileYAML)) ?? [:]
            let profileSummary = ProfileConfigurationInspector.inspect(
                yaml: profileYAML,
                customRules: currentCustomRules,
                remoteRules: remoteRules
            )
            var initialSelections = InitialProxySelectionPolicy
                .selections(
                    persisted: persistedSelections,
                    summary: profileSummary
                )
            if initialSelections["GLOBAL"] == nil,
               let globalTarget = Self.resolvedGlobalTargetMember(
                   in: profileSummary,
                   persistedSelections: persistedSelections,
                   inMemorySelection: inMemoryGlobalSelection
               ) {
                initialSelections["GLOBAL"] = globalTarget
            }
            let payload = ReloadProfilePayload(
                profileYAML: profileYAML,
                routingMode: requestedMode,
                bypassPolicy: requestedBypassPolicy,
                dnsPolicy: requestedDNSPolicy,
                proxySelections: initialSelections,
                diagnosticLogLevel: (try? DiagnosticLogLevelStore
                    .applicationGroup())?.load() ?? .off
            )
            return (
                PreparedReloadProfile(
                    payloadData: try ReloadProfilePayloadCodec.encode(payload),
                    routingResources: routingResources
                ),
                bundled.union(downloaded)
            )
        }.value
        if !reloadInput.1.isEmpty {
            routingResourceMessage = AppLocalization.string(
                "Routing rules are ready."
            )
            routingResourceMessageIsError = false
            refreshRoutingResourceStatuses()
        }
        Self.runtimeLogger.info("stage=prepareReloadProfilePayload success")
        return reloadInput.0
    }

    @discardableResult
    func renameProfile(id: UUID, name: String) async -> Bool {
        guard ensurePrivacyConsent() else { return false }
        guard !isTransitioning, !isSwitchingNetworkEngine, !isUpdatingProfiles, !isImportingProfile else {
            profileMessage = AppLocalization.string("Wait for the current operation to finish before renaming profiles.")
            profileMessageIsError = true
            return false
        }
        isUpdatingProfiles = true
        defer { isUpdatingProfiles = false }
        if isUIReviewMode {
            let cleanName = name.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            guard !cleanName.isEmpty,
                  let index = profiles.firstIndex(where: { $0.id == id }) else {
                return false
            }
            var updatedProfiles = profiles
            let existing = profiles[index].profile
            updatedProfiles[index] = ManagedProfile(
                id: id,
                profile: ActiveProfile(
                    name: cleanName,
                    yaml: existing.yaml,
                    importedAt: existing.importedAt,
                    subscription: existing.subscription,
                    nativeNodes: existing.nativeNodes,
                    overrides: existing.overrides
                )
            )
            installReviewProfileCatalog(
                ProfileCatalog(
                    activeProfileID: activeProfileID,
                    profiles: updatedProfiles
                )
            )
            profileMessage = AppLocalization.string("Profile renamed.")
            profileMessageIsError = false
            return true
        }
        do {
            let keepRuntime = state == .connected
            try await performProductionProfileCatalogOperation(
                preserveConnectedRuntimeState: keepRuntime
            ) {
                try ProfileCatalogStore.applicationGroup().rename(
                    id: id,
                    to: name
                )
            }
            profileMessage = AppLocalization.string("Profile renamed.")
            profileMessageIsError = false
            return true
        } catch {
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return false
        }
    }

    @discardableResult
    func updateSubscriptionURL(
        id: UUID,
        urlString: String,
        refreshImmediately: Bool = true
    ) async -> Bool {
        guard ensurePrivacyConsent() else { return false }
        guard !isTransitioning, !isSwitchingNetworkEngine, !isUpdatingProfiles, !isImportingProfile else {
            profileMessage = AppLocalization.string("Wait for the current operation to finish before updating the subscription URL.")
            profileMessageIsError = true
            return false
        }
        guard let index = profiles.firstIndex(where: { $0.id == id }),
              let existingSub = profiles[index].profile.subscription else {
            return false
        }
        let cleaned = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsedURL = URL(string: cleaned),
              let scheme = parsedURL.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = parsedURL.host,
              !host.isEmpty else {
            profileMessage = AppLocalization.string("Enter a valid subscription URL.")
            profileMessageIsError = true
            return false
        }
        let updatedSub: ProfileSubscription
        do {
            updatedSub = try ProfileSubscription(
                url: parsedURL,
                autoUpdateInterval: existingSub.autoUpdateInterval,
                isAutoUpdateIntervalCustomized: existingSub.isAutoUpdateIntervalCustomized
            )
        } catch {
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return false
        }
        let existing = profiles[index].profile
        let updatedProfile = ActiveProfile(
            name: existing.name,
            yaml: existing.yaml,
            importedAt: existing.importedAt,
            subscription: updatedSub,
            nativeNodes: existing.nativeNodes,
            overrides: existing.overrides
        )
        isUpdatingProfiles = true
        do {
            if isUIReviewMode {
                var updatedProfiles = profiles
                updatedProfiles[index] = ManagedProfile(id: id, profile: updatedProfile)
                installReviewProfileCatalog(
                    ProfileCatalog(activeProfileID: activeProfileID, profiles: updatedProfiles)
                )
            } else {
                let keepRuntime = state == .connected
                try await performProductionProfileCatalogOperation(
                    preserveConnectedRuntimeState: keepRuntime
                ) {
                    try ProfileCatalogStore.applicationGroup().replace(id: id, with: updatedProfile)
                }
            }
            isUpdatingProfiles = false
            profileMessage = AppLocalization.string("Subscription URL updated.")
            profileMessageIsError = false
            if refreshImmediately && !isUIReviewMode {
                await refreshSubscription(id: id, isAutomatic: false)
            }
            return true
        } catch {
            isUpdatingProfiles = false
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return false
        }
    }

    /// Saves manually or externally edited raw YAML for a profile, automatically
    /// recording an encrypted snapshot of the previous YAML and hot-reloading
    /// the active engine when connected.
    @discardableResult
    func saveEditedProfileYAML(
        id: UUID,
        yaml: String,
        reason: ProfileSnapshotReason = .manualEdit
    ) async -> (succeeded: Bool, warnings: [ProfileImportWarning], errorMessage: String?) {
        guard ensurePrivacyConsent() else {
            return (false, [], AppLocalization.string("Privacy disclosure must be accepted first."))
        }
        guard let index = profiles.firstIndex(where: { $0.id == id }) else {
            return (false, [], AppLocalization.string("Profile not found."))
        }
        let existing = profiles[index].profile

        let sanitized: ProfileImportSanitizeResult
        do {
            sanitized = try ProfileImportValidator.validateAndSanitize(data: Data(yaml.utf8))
        } catch {
            let msg = localizedProfileOperationError(error)
            profileMessage = msg
            profileMessageIsError = true
            return (false, [], msg)
        }
        guard let finalYAML = String(data: sanitized.data, encoding: .utf8) else {
            return (false, [], AppLocalization.string("YAML must be valid UTF-8."))
        }

        let updatedProfile = ActiveProfile(
            name: existing.name,
            yaml: finalYAML,
            importedAt: existing.importedAt,
            subscription: existing.subscription,
            nativeNodes: existing.nativeNodes,
            overrides: existing.overrides
        )

        isUpdatingProfiles = true
        defer { isUpdatingProfiles = false }

        do {
            if isUIReviewMode {
                var updatedProfiles = profiles
                updatedProfiles[index] = ManagedProfile(id: id, profile: updatedProfile)
                installReviewProfileCatalog(
                    ProfileCatalog(activeProfileID: activeProfileID, profiles: updatedProfiles)
                )
            } else {
                let previousYAML = existing.yaml
                if previousYAML != finalYAML {
                    try? await Task.detached(priority: .utility) {
                        _ = try ProfileSnapshotStore.applicationGroup().recordSnapshot(
                            for: id,
                            yaml: previousYAML,
                            reason: reason
                        )
                    }.value
                }
                let keepRuntime = state == .connected
                try await performProductionProfileCatalogOperation(
                    preserveConnectedRuntimeState: keepRuntime
                ) {
                    try ProfileCatalogStore.applicationGroup().replace(id: id, with: updatedProfile)
                }
                if id == activeProfileID, state == .connected {
                    let currentRoutingMode = sessionRoutingMode ?? routingMode
                    let preparedReload = try await prepareReloadProfilePayload(
                        requestedMode: currentRoutingMode
                    )
                    let client = makeProxySelectionProviderClient()
                    try await reloadActiveProfileStagingResources(preparedReload, via: client)
                    await finalizeLiveProfileReload(client: client)
                }
            }
            profileMessage = sanitized.warnings.isEmpty
                ? AppLocalization.string("Profile YAML saved and applied.")
                : AppLocalization.format(
                    "Profile YAML saved (%lld unsupported plugin nodes skipped).",
                    Int64(sanitized.skippedProxyNames.count)
                )
            profileMessageIsError = false
            return (true, sanitized.warnings, nil)
        } catch {
            let msg = localizedProfileOperationError(error)
            profileMessage = msg
            profileMessageIsError = true
            return (false, sanitized.warnings, msg)
        }
    }

    func profileSnapshots(for profileID: UUID) async -> [ProfileSnapshot] {
        guard !isUIReviewMode else { return [] }
        return await Task.detached(priority: .userInitiated) {
            (try? ProfileSnapshotStore.applicationGroup().snapshots(for: profileID)) ?? []
        }.value
    }

    @discardableResult
    func rollbackProfile(id: UUID, toSnapshotID snapshotID: UUID) async -> Bool {
        guard !isUIReviewMode else { return false }
        let snapshot = await Task.detached(priority: .userInitiated) {
            try? ProfileSnapshotStore.applicationGroup().snapshot(id: snapshotID, for: id)
        }.value
        guard let snapshot else {
            profileMessage = AppLocalization.string("Selected snapshot is no longer available.")
            profileMessageIsError = true
            return false
        }
        let outcome = await saveEditedProfileYAML(
            id: id,
            yaml: snapshot.yaml,
            reason: .rollbackBackup
        )
        if outcome.succeeded {
            profileMessage = AppLocalization.string("Profile restored to selected snapshot.")
            profileMessageIsError = false
        }
        return outcome.succeeded
    }

    func updateSubscriptionInterval(
        id: UUID,
        interval: TimeInterval?,
        followProvider: Bool = false
    ) async {
        guard ensurePrivacyConsent() else { return }
        guard canModifyProfile(id: id) || canRefreshAnySubscription,
              let index = profiles.firstIndex(where: { $0.id == id }),
              let sub = profiles[index].profile.subscription else { return }
        let keepRuntime = state == .connected
        isUpdatingProfiles = true
        defer { isUpdatingProfiles = false }
        do {
            let updatedSub = try sub.withAutoUpdate(
                interval: interval,
                followProvider: followProvider
            )
            let existing = profiles[index].profile
            let updatedProfile = ActiveProfile(
                name: existing.name,
                yaml: existing.yaml,
                importedAt: existing.importedAt,
                subscription: updatedSub,
                nativeNodes: existing.nativeNodes
            )
            if isUIReviewMode {
                var updatedProfiles = profiles
                updatedProfiles[index] = ManagedProfile(id: id, profile: updatedProfile)
                installReviewProfileCatalog(
                    ProfileCatalog(
                        activeProfileID: activeProfileID,
                        profiles: updatedProfiles
                    ),
                    preserveConnectedRuntimeState: keepRuntime
                )
            } else {
                try await performProductionProfileCatalogOperation(
                    preserveConnectedRuntimeState: keepRuntime
                ) {
                    try ProfileCatalogStore.applicationGroup().replace(
                        id: id,
                        with: updatedProfile
                    )
                }
            }
            profileMessage = AppLocalization.string("Auto-update interval updated.")
            profileMessageIsError = false
        } catch {
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
        }
    }

    func removeProfile(id: UUID) async {
        guard ensurePrivacyConsent() else { return }
        guard canModifyProfile(id: id) else {
            profileMessage = profileEditLockReason ?? AppLocalization.string(
                "Stop the secure connection before changing profiles."
            )
            profileMessageIsError = true
            return
        }
        let removedProfile = profiles.first(where: { $0.id == id })?.profile
        isUpdatingProfiles = true
        defer { isUpdatingProfiles = false }
        if isUIReviewMode {
            guard id != activeProfileID else { return }
            installReviewProfileCatalog(
                ProfileCatalog(
                    activeProfileID: activeProfileID,
                    profiles: profiles.filter { $0.id != id }
                ),
                preserveConnectedRuntimeState: state == .connected
            )
            recordSubscriptionUpdateError(nil, for: id)
            profileMessage = AppLocalization.string("Profile removed.")
            profileMessageIsError = false
            return
        }
        do {
            try await performProductionProfileCatalogOperation(
                preserveConnectedRuntimeState: state == .connected
            ) {
                try ProfileCatalogStore.applicationGroup().remove(id: id)
            }
            if let removedProfile,
               !profiles.contains(where: { $0.profile.yaml == removedProfile.yaml }) {
                ProfileSettingsMigration.removeSettingsInApplicationGroup(
                    forYAML: removedProfile.yaml,
                    defaults: userDefaults,
                    overrides: removedProfile.overrides
                )
            }
            recordSubscriptionUpdateError(nil, for: id)
            profileMessage = AppLocalization.string("Profile removed.")
            profileMessageIsError = false
        } catch {
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
        }
    }

    var shouldRunAutomaticSubscriptionCheck: Bool {
        guard hasAcceptedPrivacyDisclosure else { return false }
        switch state {
        case .disconnected, .connected, .failed:
            return !isTransitioning && !isSwitchingNetworkEngine
        case .privacyConsentRequired, .loading, .connecting, .recovering, .disconnecting:
            return false
        }
    }

    func runSubscriptionUpdateLoop() async {
        guard !isUIReviewMode else { return }
        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: 15 * 60 * 1_000_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            if shouldRunAutomaticSubscriptionCheck {
                await refreshSubscriptionIfDue()
            }
        }
    }

    func clearProfileMessage() {
        profileMessage = nil
        profileMessageIsError = false
    }

    func reportProfileImportError(_ error: Error) {
        diagnosticEvents.record(.profileOperationFailed)
        profileMessage = localizedProfileOperationError(error)
        profileMessageIsError = true
    }

    func mergeReviewCatalog(
        _ imported: ProfileCatalog
    ) -> ProfileCatalog {
        var merged = profiles
        var identifiers = Set(merged.map(\.id))
        var importedIdentifiers: [UUID: UUID] = [:]
        for managed in imported.profiles {
            if let existing = merged.first(where: {
                $0.profile.name == managed.profile.name
                    && $0.profile.yaml == managed.profile.yaml
                    && $0.profile.subscription?.url ==
                        managed.profile.subscription?.url
            }) {
                importedIdentifiers[managed.id] = existing.id
                continue
            }
            guard merged.count < ProfileCatalogStore.maximumProfiles else {
                break
            }
            var identifier = managed.id
            while identifiers.contains(identifier) {
                identifier = UUID()
            }
            identifiers.insert(identifier)
            importedIdentifiers[managed.id] = identifier
            merged.append(
                ManagedProfile(id: identifier, profile: managed.profile)
            )
        }
        let selected = activeProfileID
            ?? imported.activeProfileID.flatMap { importedIdentifiers[$0] }
        return ProfileCatalog(activeProfileID: selected, profiles: merged)
    }

    func refreshSubscriptionIfDue() async {
        let now = Date()
        let dueIDs = profiles
            .filter { managed in
                guard managed.profile.subscription?.isDue(at: now) == true else {
                    return false
                }
                if let failure = subscriptionUpdateErrors[managed.id],
                   SubscriptionAutoRefreshBackoffPolicy.isBackedOff(
                       failedAt: failure.occurredAt,
                       consecutiveFailures: failure.consecutiveFailures,
                       httpStatusCode: failure.httpStatusCode,
                       now: now
                   ) {
                    return false
                }
                return true
            }
            .map(\.id)
        for id in dueIDs {
            guard !Task.isCancelled, shouldRunAutomaticSubscriptionCheck else { break }
            await refreshSubscription(id: id, isAutomatic: true)
        }
    }

    func refreshAllSubscriptions() async {
        guard ensurePrivacyConsent(), canRefreshAnySubscription else { return }
        let subscriptionIDs = profiles
            .filter { $0.profile.subscription != nil }
            .map(\.id)
        guard !subscriptionIDs.isEmpty else { return }
        var succeededCount = 0
        var failedCount = 0
        for id in subscriptionIDs {
            guard !Task.isCancelled, canRefreshAnySubscription else { break }
            await refreshSubscription(id: id, isAutomatic: false)
            if subscriptionUpdateErrors[id] == nil {
                succeededCount += 1
            } else {
                failedCount += 1
            }
        }
        if subscriptionIDs.count > 1 {
            if failedCount == 0 {
                profileMessage = AppLocalization.format(
                    "Updated %lld subscriptions.",
                    Int64(succeededCount)
                )
                profileMessageIsError = false
            } else {
                profileMessage = AppLocalization.format(
                    "Updated %lld subscriptions; %lld failed.",
                    Int64(succeededCount),
                    Int64(failedCount)
                )
                profileMessageIsError = true
            }
        }
    }

    /// Replaces a profile's contents as a subscription update does: the
    /// overrides stay with the profile, and settings bound to the old text
    /// move to the new text before the new profile is installed and read.
    nonisolated static func replaceProfileContents(
        id: UUID,
        previous: ActiveProfile,
        with updated: ActiveProfile,
        defaults: UserDefaults
    ) throws -> ProfileCatalog {
        let catalog = try ProfileCatalogStore.applicationGroup().replace(
            id: id,
            with: updated
        )
        let shouldPrunePrevious = !catalog.profiles.contains {
            $0.profile.yaml == previous.yaml
        }
        ProfileSettingsMigration.migrateInApplicationGroup(
            fromYAML: previous.yaml,
            toYAML: updated.yaml,
            defaults: defaults,
            overrides: previous.overrides,
            pruneOldSettings: shouldPrunePrevious
        )
        return catalog
    }

    func refreshSubscription(isAutomatic: Bool) async {
        guard let activeProfileID else {
            if !isAutomatic {
                profileMessage = AppLocalization.string("The active profile is not a subscription.")
                profileMessageIsError = true
            }
            return
        }
        await refreshSubscription(id: activeProfileID, isAutomatic: isAutomatic)
    }

    func refreshSubscription(id: UUID,
                             isAutomatic: Bool = false,
                             prefetchedUpdate: ProfileSubscriptionUpdate? = nil,
                             rebuildDependents: Bool = true,
                             allowLiveReload: Bool = true) async {
        guard ensurePrivacyConsent() else { return }
        guard let managed = profiles.first(where: { $0.id == id }),
              let subscription = managed.profile.subscription else {
            if !isAutomatic {
                profileMessage = AppLocalization.string("The active profile is not a subscription.")
                profileMessageIsError = true
            }
            return
        }
        if prefetchedUpdate == nil {
            guard canRefreshSubscription(id: id) else { return }
        }
        if isUIReviewMode {
            recordSubscriptionUpdateError(nil, for: id)
            if !isAutomatic {
                profileMessage = AppLocalization.string("Subscription is already up to date.")
                profileMessageIsError = false
            }
            return
        }

        let manageRefreshTracking = prefetchedUpdate == nil
        if manageRefreshTracking {
            refreshingSubscriptionProfileIDs.insert(id)
            isRefreshingSubscription = !refreshingSubscriptionProfileIDs.isEmpty
        }
        defer {
            if manageRefreshTracking {
                refreshingSubscriptionProfileIDs.remove(id)
                isRefreshingSubscription = !refreshingSubscriptionProfileIDs.isEmpty
            }
        }

        do {
            let update: ProfileSubscriptionUpdate
            if let prefetchedUpdate {
                update = prefetchedUpdate
            } else {
                update = try await subscriptionClient.fetch(subscription)
            }
            guard !isApplicationTerminating else { return }
            guard let currentManaged = profiles.first(where: { $0.id == id }) else {
                return
            }
            let profile = currentManaged.profile
            let keepRuntime = state == .connected
            // UserDefaults is documented thread-safe; it is only read and
            // written here, off the main actor.
            nonisolated(unsafe) let defaults = userDefaults
            try await performProductionProfileCatalogOperation(
                preserveConnectedRuntimeState: keepRuntime
            ) {
                let updated: ActiveProfile
                switch update {
                case let .updated(data, metadata, _):
                    let sanitized = try ProfileImportValidator.validateAndSanitize(data: data)
                    guard let yaml = String(data: sanitized.data, encoding: .utf8) else {
                        throw ProfileImportError.notUTF8
                    }
                    if profile.yaml != yaml {
                        _ = try? ProfileSnapshotStore.applicationGroup().recordSnapshot(
                            for: id,
                            yaml: profile.yaml,
                            reason: .subscriptionRefresh
                        )
                    }
                    updated = ActiveProfile(
                        name: profile.name,
                        yaml: yaml,
                        importedAt: profile.importedAt,
                        subscription: metadata
                    )
                case let .notModified(metadata):
                    guard let data = profile.yaml.data(using: .utf8) else {
                        throw ProfileImportError.notUTF8
                    }
                    updated = ActiveProfile(
                        name: profile.name,
                        yaml: String(decoding: data, as: UTF8.self),
                        importedAt: profile.importedAt,
                        subscription: metadata
                    )
                }
                let updatedCatalog = try Self.replaceProfileContents(
                    id: id,
                    previous: profile,
                    with: updated,
                    defaults: defaults
                )
                if rebuildDependents, case .updated = update {
                    return (try? ProfileCatalogStore.applicationGroup().rebuildDependentMergedProfiles(referencing: id))
                        ?? updatedCatalog
                }
                return updatedCatalog
            }
            recordSubscriptionUpdateError(nil, for: id)

            let activeIsDependentMerge = activeProfileID.flatMap { activeID in
                profiles.first(where: { $0.id == activeID })?.mergedSpec?.sourceProfileIDs.contains(id)
            } ?? false
            let isActiveTarget = id == activeProfileID || activeIsDependentMerge
            if allowLiveReload, isActiveTarget, state == .connected, case .updated = update {
                let currentRoutingMode = sessionRoutingMode ?? routingMode
                let preparedReload = try await prepareReloadProfilePayload(
                    requestedMode: currentRoutingMode
                )
                let client = makeProxySelectionProviderClient()
                Self.runtimeLogger.info(
                    "stage=subscriptionRefresh liveReload sending payload bytes=\(preparedReload.payloadData.count) resources=\(preparedReload.routingResources.count)"
                )
                try await reloadActiveProfileStagingResources(preparedReload, via: client)
                await finalizeLiveProfileReload(client: client)
                Self.runtimeLogger.info("stage=subscriptionRefresh liveReload succeeded")
            }

            switch update {
            case let .updated(_, _, report):
                if isActiveTarget {
                    profileMessage = subscriptionSuccessMessage(
                        base: "Subscription updated and activated.",
                        partial: "Subscription updated and activated. %lld usable nodes imported; %lld invalid nodes skipped.",
                        report: report
                    )
                } else {
                    profileMessage = AppLocalization.format(
                        "Updated subscription “%@”.",
                        profile.name
                    )
                }
            case .notModified:
                if !isAutomatic || isActiveTarget {
                    profileMessage = AppLocalization.string(
                        "Subscription is already up to date."
                    )
                }
            }
            diagnosticEvents.record(.subscriptionRefreshed)
            profileMessageIsError = false
        } catch {
            diagnosticEvents.record(.profileOperationFailed)
            let errorText = localizedProfileOperationError(error)
            let statusCode: Int? = if case let ProfileSubscriptionError.httpStatus(code) = error {
                code
            } else {
                nil
            }
            recordSubscriptionUpdateError(errorText, for: id, httpStatusCode: statusCode)
            profileMessage = errorText
            profileMessageIsError = true
        }
    }

    func localizedProfileOperationError(_ error: Error) -> String {
        if let compilerError = error as? AetherNodeProfileCompilerError {
            return compilerError.localizedAppDescription
        }
        if let catalogError = error as? ProfileCatalogStoreError {
            switch catalogError {
            case .activeMirrorWriteFailed:
                return AppLocalization.string("The active profile could not be synchronized with the network extension. No profile switch was completed.")
            case .activeProfileNotFound:
                return AppLocalization.string("The encrypted profile catalog does not contain its active profile.")
            case .cannotRemoveActiveProfile:
                return AppLocalization.string("Activate another profile before removing this one.")
            case .duplicateIdentifier:
                return AppLocalization.string("The encrypted profile catalog contains duplicate identifiers.")
            case .emptyName:
                return AppLocalization.string("Enter a profile name.")
            case let .encryptedCatalogTooLarge(bytes):
                return AppLocalization.format("The encrypted profile catalog is too large (%lld bytes).", Int64(clamping: bytes))
            case .invalidMergeSpec:
                return AppLocalization.string("Select at least two source profiles with valid nodes to create a merged profile.")
            case .nativeProfileMismatch:
                return AppLocalization.string("The native node document does not match its compiled core profile.")
            case .notMergedProfile:
                return AppLocalization.string("Only merged profiles can be rebuilt from source subscriptions.")
            case .notNativeProfile:
                return AppLocalization.string("Only AetherRoute-native profiles can be edited as nodes.")
            case let .profileLimitReached(limit):
                return AppLocalization.format("The profile limit (%lld) has been reached.", Int64(clamping: limit))
            case .profileNotFound:
                return AppLocalization.string("The selected profile no longer exists.")
            case .transactionRecoveryFailed:
                return AppLocalization.string("The profile switch could not be rolled back. Restart AetherRoute to repair the active profile mirror before connecting.")
            case let .unsupportedFormat(version):
                return AppLocalization.format("The profile catalog format version %lld is not supported.", Int64(clamping: version))
            }
        }
        if let archiveError = error as? PortableProfileArchiveError {
            switch archiveError {
            case let .archiveTooLarge(bytes):
                return AppLocalization.format("The portable profile archive is too large (%lld bytes).", Int64(clamping: bytes))
            case .authenticationFailed:
                return AppLocalization.string("The password is incorrect or the portable archive was modified.")
            case .emptyCatalog:
                return AppLocalization.string("Add at least one profile before creating a portable archive.")
            case .encryptionFailed:
                return AppLocalization.string("The portable profile archive could not be encrypted.")
            case .envelopeEncodingFailed:
                return AppLocalization.string("The portable profile archive could not be encoded.")
            case .invalidCatalog:
                return AppLocalization.string("The portable archive contains an invalid profile library.")
            case let .invalidIterationCount(iterations):
                return AppLocalization.format("The portable archive uses an unsafe or unsupported key-derivation count (%lld).", Int64(clamping: iterations))
            case let .keyDerivationFailed(status):
                return AppLocalization.format("The portable archive key could not be derived (%lld).", Int64(clamping: status))
            case .malformedEnvelope:
                return AppLocalization.string("The selected file is not a valid AetherRoute portable archive.")
            case .passwordTooLong:
                return AppLocalization.string("The archive password is too long.")
            case .payloadDecodingFailed:
                return AppLocalization.string("The portable archive contents could not be decoded.")
            case .payloadEncodingFailed:
                return AppLocalization.string("The profile library could not be prepared for export.")
            case .randomGenerationFailed:
                return AppLocalization.string("Secure random data could not be generated.")
            case let .unsupportedCipher(cipher):
                return AppLocalization.format("The portable archive cipher %@ is not supported.", cipher)
            case let .unsupportedEnvelopeFormat(version):
                return AppLocalization.format("The portable archive format version %lld is not supported.", Int64(clamping: version))
            case let .unsupportedKDF(kdf):
                return AppLocalization.format("The portable archive key-derivation method %@ is not supported.", kdf)
            case let .unsupportedPayloadFormat(version):
                return AppLocalization.format("The portable profile payload version %lld is not supported.", Int64(clamping: version))
            case let .weakPassword(minimum):
                return AppLocalization.format("Use a password with at least %lld characters.", Int64(clamping: minimum))
            }
        }
        if let bypassError = error as? BypassPolicyError {
            switch bypassError {
            case .appGroupUnavailable:
                return AppLocalization.string("The shared App Group container is unavailable.")
            case .authenticationFailed:
                return AppLocalization.string("The saved bypass policy could not be authenticated.")
            case .decodingFailed, .malformedEnvelope:
                return AppLocalization.string("The saved bypass policy is malformed.")
            case .duplicateRule:
                return AppLocalization.string("This bypass rule already exists.")
            case .encodingFailed, .encryptionFailed:
                return AppLocalization.string("The bypass policy could not be saved securely.")
            case let .encryptedFileTooLarge(size):
                return AppLocalization.format("The encrypted bypass policy is too large (%lld bytes).", Int64(clamping: size))
            case .invalidCIDR:
                return AppLocalization.string("Enter a valid IPv4 or IPv6 CIDR. Default-route bypasses are not allowed.")
            case .invalidDomain:
                return AppLocalization.string("Enter a valid ASCII domain suffix, such as example.com.")
            case let .invalidKeyLength(length):
                return AppLocalization.format("The bypass policy key has an invalid length (%lld bytes).", Int64(clamping: length))
            case let .tooManyRules(count):
                return AppLocalization.format("The bypass policy contains too many rules (%lld).", Int64(clamping: count))
            case .unsupportedAlgorithm:
                return AppLocalization.string("The bypass policy encryption algorithm is not supported.")
            case let .unsupportedFormat(version):
                return AppLocalization.format("The bypass policy format version %lld is not supported.", Int64(clamping: version))
            case .unsupportedKeyID:
                return AppLocalization.string("The bypass policy key identifier is not supported.")
            }
        }
        if error is ActiveProfileStoreError
            || error is ProfileKeyStoreError
            || error is KeychainAccessGroupResolutionError
            || error is RoutingResourceError
            || error is ProxySelectionProviderClientError
            || error is CustomRuleGeoSiteError
            || error is BundledRoutingResourceError {
            return localizedConnectionError(error).localizedDescription
        }
        guard let issue = ProfileOperationIssue(error) else {
            return AppLocalization.string(
                "The profile operation could not be completed."
            )
        }
        switch issue {
        case .invalidSubscriptionURL:
            return AppLocalization.string(
                "Enter a valid HTTPS subscription address without embedded credentials or a fragment."
            )
        case .invalidAutoUpdateInterval:
            return AppLocalization.string(
                "Choose a subscription update interval between 15 minutes and 7 days."
            )
        case .invalidSubscriptionResponse:
            return AppLocalization.string(
                "The subscription provider returned an invalid response."
            )
        case .unsafeRedirect:
            return AppLocalization.string(
                "The subscription provider attempted an unsafe redirect."
            )
        case .tooManyRedirects:
            return AppLocalization.string(
                "The subscription provider redirected too many times."
            )
        case let .subscriptionResponseTooLarge(bytes):
            return AppLocalization.format(
                "The subscription response is too large (%lld bytes).",
                Int64(clamping: bytes)
            )
        case let .subscriptionHTTPStatus(status):
            return AppLocalization.format(
                "The subscription provider returned HTTP %lld. Check that the link is active and permitted for this Mac.",
                Int64(clamping: status)
            )
        case .notModifiedWithoutActiveProfile:
            return AppLocalization.string(
                "The subscription reported no changes before an active profile existed."
            )
        case .emptyProfile:
            return AppLocalization.string("The profile is empty.")
        case let .profileTooLarge(bytes):
            return AppLocalization.format(
                "The profile is too large (%lld bytes).",
                Int64(clamping: bytes)
            )
        case .profileNotUTF8:
            return AppLocalization.string("The profile is not UTF-8 text.")
        case let .forbiddenExecutableKey(key):
            return AppLocalization.format(
                "The executable profile key ‘%@’ is not allowed.",
                key
            )
        case .missingProxyDefinition:
            return AppLocalization.string(
                "No proxies or proxy providers were found in the profile."
            )
        case let .reservedRule(kind):
            return AppLocalization.format(
                "The profile uses the rule type ‘%@’, which is reserved for AetherRoute’s application rules.",
                kind
            )
        case .unsupportedSubscriptionFormat:
            return AppLocalization.string(
                "The subscription is neither supported YAML nor a share-link list."
            )
        case .invalidSubscriptionBase64:
            return AppLocalization.string(
                "The subscription contains invalid Base64 text."
            )
        case let .tooManySubscriptionNodes(maximum):
            return AppLocalization.format(
                "The subscription contains more than %lld nodes.",
                Int64(clamping: maximum)
            )
        case let .invalidSubscriptionNode(index):
            return AppLocalization.format(
                "Subscription node %lld is invalid.",
                Int64(clamping: index)
            )
        case let .unsupportedShareScheme(scheme):
            return AppLocalization.format(
                "The subscription uses the unsupported ‘%@’ share-link scheme.",
                scheme
            )
        }
    }

    func subscriptionDisplayName(for url: URL) -> String {
        let filename = url.deletingPathExtension().lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !filename.isEmpty, filename != "/" { return filename }
        return url.host ?? AppLocalization.string("Subscribed profile")
    }

    func subscriptionSuccessMessage(
        base: String.LocalizationValue,
        partial: String,
        report: SubscriptionPayloadReport
    ) -> String {
        guard report.skippedNodeCount > 0,
              let usableNodeCount = report.usableNodeCount else {
            return AppLocalization.string(base)
        }
        return AppLocalization.format(
            partial,
            Int64(usableNodeCount),
            Int64(report.skippedNodeCount)
        )
    }

    func installReviewProfileCatalog(
        _ catalog: ProfileCatalog,
        preserveConnectedRuntimeState: Bool = false
    ) {
        let currentGlobalOverride = loadGlobalProfileOverride()
        var projection = ProfileCatalogProjectionBuilder.review(
            catalog,
            globalOverride: currentGlobalOverride,
            bypassPolicy: bypassPolicy
        )
        let effectiveRules = effectiveRuntimeCustomRules
        if let active = catalog.activeProfile?.profile,
           !effectiveRules.isEmpty || !compiledRemoteRulesCache.isEmpty {
            let optimized = DomesticRoutingOptimizer.optimizedProfile(
                for: effectiveProfileYAML(for: active),
                customRules: effectiveRules,
                remoteRules: compiledRemoteRulesCache,
                enableDomesticDirect: isDomesticOptimizationEnabled
            )
            let summary = ProfileConfigurationInspector.inspect(
                yaml: optimized,
                customRules: effectiveRules,
                remoteRules: compiledRemoteRulesCache
            )
            var customGroupNames = Set(
                (active.overrides?.groups ?? []).map(\.name)
                    + currentGlobalOverride.groups.map(\.name)
            )
            if let chainedGroup = effectiveOverrideResult(for: active).standaloneChainedProxyGroupName {
                customGroupNames.insert(chainedGroup)
            }
            let initialProxySelections = ProfileCatalogProjectionBuilder.buildInitialProxySelections(
                summary: summary,
                persisted: [:],
                excludingCustomGroups: customGroupNames
            )
            projection = ProfileCatalogProjection(
                catalog: projection.catalog,
                summary: summary,
                dnsPolicy: projection.dnsPolicy,
                dnsErrorDescription: projection.dnsErrorDescription,
                initialProxySelections: initialProxySelections
            )
        }
        installProfileProjection(
            projection,
            preserveConnectedRuntimeState: preserveConnectedRuntimeState
        )
    }

    func installProfileProjection(
        _ projection: ProfileCatalogProjection,
        preserveConnectedRuntimeState: Bool = false
    ) {
        if !(preserveConnectedRuntimeState && state == .connected) {
            clearProxySelectionRuntimeState()
            proxySelections = projection.initialProxySelections
        }
        profiles = projection.catalog.profiles
        activeProfileID = projection.catalog.activeProfileID
        activeProfile = projection.catalog.activeProfile?.profile
        activeProfileSummary = projection.summary
        loadProxySelectionModes(
            groups: activeProfileSummary?.proxyGroups ?? [],
            profileYAML: projection.catalog.activeProfile?.profile.yaml
        )
        dnsRuntimePolicy = projection.dnsPolicy
        dnsRuntimePolicyMessage = projection.dnsErrorDescription
        dnsRuntimePolicyMessageIsError =
            projection.dnsErrorDescription != nil
        refreshRoutingResourceStatuses()
    }

    func automaticProxySelectionPreferenceKey(
        profileYAML: String,
        group: String
    ) -> String {
        ProxySelectionPreferenceKeys.legacyAutomatic(profileYAML: profileYAML, group: group)
    }

    func applyProductionProfileCatalog(
        _ catalog: ProfileCatalog,
        preserveConnectedRuntimeState: Bool = false
    ) async {
        cachedGlobalProfileOverride = nil
        await reloadCustomRuleProvidersFromEngine(
            additionalProfileYAMLs: catalog.profiles.map(\.profile.yaml)
        )
        let currentCustomRules = customRules
        let currentRemoteRules = compiledRemoteRulesCache
        let currentGlobalOverride = loadGlobalProfileOverride()
        let activeRuleProviders = customRuleProviders.filter(\.isEnabled)
        let currentBypassPolicy = bypassPolicy
        let currentDomesticEnabled = isDomesticOptimizationEnabled
        let projection = await Task.detached(priority: .userInitiated) {
            ProfileCatalogProjectionBuilder.production(
                catalog,
                customRules: currentCustomRules,
                remoteRules: currentRemoteRules,
                globalOverride: currentGlobalOverride,
                externalRuleProviders: activeRuleProviders,
                bypassPolicy: currentBypassPolicy,
                enableDomesticDirect: currentDomesticEnabled
            )
        }.value
        installProfileProjection(
            projection,
            preserveConnectedRuntimeState: preserveConnectedRuntimeState
        )
    }

    func performProductionProfileCatalogOperation(
        preserveConnectedRuntimeState: Bool = false,
        _ operation: @escaping @Sendable () throws -> ProfileCatalog
    ) async throws {
        let catalog = try await Task.detached(priority: .userInitiated) {
            try operation()
        }.value
        await reloadCustomRuleProvidersFromEngine(
            additionalProfileYAMLs: catalog.profiles.map(\.profile.yaml)
        )
        let currentCustomRules = customRules
        let currentRemoteRules = compiledRemoteRulesCache
        let currentGlobalOverride = loadGlobalProfileOverride()
        let activeRuleProviders = customRuleProviders.filter(\.isEnabled)
        let currentBypassPolicy = bypassPolicy
        let currentDomesticEnabled = isDomesticOptimizationEnabled
        let projection = await Task.detached(priority: .userInitiated) {
            ProfileCatalogProjectionBuilder.production(
                catalog,
                customRules: currentCustomRules,
                remoteRules: currentRemoteRules,
                globalOverride: currentGlobalOverride,
                externalRuleProviders: activeRuleProviders,
                bypassPolicy: currentBypassPolicy,
                enableDomesticDirect: currentDomesticEnabled
            )
        }.value
        installProfileProjection(
            projection,
            preserveConnectedRuntimeState: preserveConnectedRuntimeState
        )
    }

    func canModifyProfile(id: UUID) -> Bool {
        if id == activeProfileID {
            return canModifyProfiles
        } else {
            return canModifyInactiveProfiles
        }
    }

    func persistBypassPolicy(_ policy: BypassPolicy) async throws {
        let policy = try policy.validated()
        let previous = bypassPolicy
        if !isUIReviewMode {
            try await Task.detached(priority: .userInitiated) {
                try BypassPolicyStore.applicationGroup().save(policy)
            }.value
        }
        bypassPolicy = policy
        hasLoadedBypassPolicy = true
        await refreshActiveProfileSummaryOffMainActor()
        if !isUIReviewMode, state == .connected {
            do {
                let currentRoutingMode = sessionRoutingMode ?? routingMode
                let preparedReload = try await prepareReloadProfilePayload(
                    requestedMode: currentRoutingMode
                )
                let client = makeProxySelectionProviderClient()
                try await reloadActiveProfileStagingResources(
                    preparedReload,
                    via: client,
                    strategy: .hotReloadRulesOnly
                )
                await syncGlobalSelector(client: client)
            } catch {
                // Roll back stored bypass policy if live reload failed.
                if !isUIReviewMode {
                    try? await Task.detached(priority: .userInitiated) {
                        try BypassPolicyStore.applicationGroup().save(previous)
                    }.value
                }
                bypassPolicy = previous
                await refreshActiveProfileSummaryOffMainActor()
                throw error
            }
        }
    }

#if DEBUG || AETHERROUTE_PERFORMANCE_MEASUREMENT || AETHERROUTE_UI_RESPONSIVENESS || AETHERROUTE_DEVELOPMENT_PREVIEW
    func installReviewBypassPolicy() {
        let fixtureValues = [
            "*.apple.com",
            "192.0.2.0/24",
            "2001:db8::/48",
        ]
        let rules = fixtureValues.compactMap { try? BypassRule.parse($0) }
        assert(
            rules.count == fixtureValues.count,
            "UI review bypass fixtures must remain valid"
        )
        bypassPolicy = BypassPolicy(
            rules: rules
        )
        hasLoadedBypassPolicy = true
    }
#endif

    // MARK: - Providers, Global Override & Merged Profiles (V3)

    func effectiveOverrideResult(
        for profile: ActiveProfile,
        overrides overrideCandidate: ProfileOverride? = nil
    ) -> ProfileOverrideResult {
        let globalOverride = loadGlobalProfileOverride()
        let activeRuleProviders = isUIReviewMode ? [] : customRuleProviders.filter(\.isEnabled)
        let effectivePerProfile = overrideCandidate ?? profile.overrides
        let digest = SHA256.hash(data: Data(profile.yaml.utf8))
        let cacheKey = EffectiveProfileCompilationKey(
            yamlDigest: digest,
            profileOverrides: effectivePerProfile,
            globalOverride: globalOverride,
            enabledProviders: activeRuleProviders
        )
        if let cached = cachedEffectiveProfileCompilation, cached.key == cacheKey {
            return cached.result
        }
        let canonicalYAML = ProfileRuntimeYAML.canonicalize(profile.yaml)
        let compiled = ProfileOverrideCompiler.apply(
            effectivePerProfile,
            globalOverride: globalOverride,
            externalRuleProviders: activeRuleProviders,
            to: canonicalYAML
        )
        cachedEffectiveProfileCompilation = (cacheKey, compiled)
        return compiled
    }

    func effectiveProfileYAML(for profile: ActiveProfile) -> String {
        effectiveOverrideResult(for: profile).yaml
    }

    func effectiveOverrideResultOffMainActor(
        for profile: ActiveProfile,
        overrides overrideCandidate: ProfileOverride? = nil
    ) async -> ProfileOverrideResult {
        let globalOverride = loadGlobalProfileOverride()
        let activeRuleProviders = isUIReviewMode ? [] : customRuleProviders.filter(\.isEnabled)
        let effectivePerProfile = overrideCandidate ?? profile.overrides
        let profileYAML = profile.yaml
        let digest = SHA256.hash(data: Data(profileYAML.utf8))
        let cacheKey = EffectiveProfileCompilationKey(
            yamlDigest: digest,
            profileOverrides: effectivePerProfile,
            globalOverride: globalOverride,
            enabledProviders: activeRuleProviders
        )
        if let cached = cachedEffectiveProfileCompilation, cached.key == cacheKey {
            return cached.result
        }
        let compiled = await Task.detached(priority: .userInitiated) {
            let canonicalYAML = ProfileRuntimeYAML.canonicalize(profileYAML)
            return ProfileOverrideCompiler.apply(
                effectivePerProfile,
                globalOverride: globalOverride,
                externalRuleProviders: activeRuleProviders,
                to: canonicalYAML
            )
        }.value
        cachedEffectiveProfileCompilation = (cacheKey, compiled)
        return compiled
    }

    func effectiveProfileYAMLOffMainActor(for profile: ActiveProfile) async -> String {
        await effectiveOverrideResultOffMainActor(for: profile).yaml
    }

    func loadGlobalProfileOverride() -> ProfileOverride {
        if let cachedGlobalProfileOverride {
            return cachedGlobalProfileOverride
        }
        guard !isUIReviewMode else { return ProfileOverride() }
        let loaded = ProfileOverrideStore.applicationGroup().loadGlobalOverride()
        cachedGlobalProfileOverride = loaded
        return loaded
    }

    #if DEBUG
    func setGlobalProfileOverrideForTesting(_ override: ProfileOverride?) {
        cachedGlobalProfileOverride = override
        cachedEffectiveProfileCompilation = nil
    }
    #endif

    @discardableResult
    func saveGlobalProfileOverride(_ override: ProfileOverride) async -> Bool {
        guard ensurePrivacyConsent() else { return false }
        do {
            let validated = try override.validated()
            if !isUIReviewMode {
                try await Task.detached(priority: .userInitiated) {
                    try ProfileOverrideStore.applicationGroup().saveGlobalOverride(validated)
                }.value
            }
            cachedGlobalProfileOverride = validated
            cachedEffectiveProfileCompilation = nil
            await refreshActiveProfileSummaryOffMainActor()
            if state == .connected {
                let reloaded = await reloadCustomRulesLive(reloadOutbounds: true)
                if !reloaded {
                    profileMessage = customRuleMessage
                        ?? AppLocalization.string("Global override template saved, but live reload failed.")
                    profileMessageIsError = true
                    return false
                }
            }
            profileMessage = AppLocalization.string("Global override template saved.")
            profileMessageIsError = false
            return true
        } catch {
            profileMessage = error.overrideMessage
            profileMessageIsError = true
            return false
        }
    }

    @discardableResult
    func createMergedProfile(
        name: String,
        spec: MergedProfileSpec
    ) async -> Bool {
        guard ensurePrivacyConsent(), !isUpdatingProfiles, canActivateProfile else {
            return false
        }
        isUpdatingProfiles = true
        defer { isUpdatingProfiles = false }

        let previousActiveProfileID = activeProfileID
        let keepRuntime = state == .connected
        var catalogUpdated = false
        do {
            if isUIReviewMode {
                profileMessage = AppLocalization.string("Merged profile preview is unavailable in review mode.")
                profileMessageIsError = true
                return false
            } else {
                try await performProductionProfileCatalogOperation(
                    preserveConnectedRuntimeState: keepRuntime
                ) {
                    try ProfileCatalogStore.applicationGroup().createMergedProfile(
                        name: name,
                        spec: spec,
                        makeActive: true
                    )
                }
                catalogUpdated = true
            }
            if state == .connected, !isUIReviewMode {
                let currentRoutingMode = sessionRoutingMode ?? routingMode
                let preparedReload = try await prepareReloadProfilePayload(
                    requestedMode: currentRoutingMode
                )
                let client = makeProxySelectionProviderClient()
                try await reloadActiveProfileStagingResources(preparedReload, via: client)
                await finalizeLiveProfileReload(client: client)
            }
            profileMessage = AppLocalization.string("Created and activated merged profile.")
            profileMessageIsError = false
            return true
        } catch {
            if catalogUpdated, state == .connected, !isUIReviewMode,
               let previousActiveProfileID, previousActiveProfileID != activeProfileID {
                try? await applyProfileActivation(id: previousActiveProfileID)
            }
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return false
        }
    }

    @discardableResult
    func rebuildMergedProfile(id: UUID) async -> Bool {
        guard ensurePrivacyConsent(), !isUpdatingProfiles, canActivateProfile else {
            return false
        }
        isUpdatingProfiles = true
        defer { isUpdatingProfiles = false }

        let previousManagedProfile = profiles.first(where: { $0.id == id })?.profile
        let remoteSources: [(id: UUID, subscription: ProfileSubscription)]
        if let targetManaged = profiles.first(where: { $0.id == id }),
           let spec = targetManaged.mergedSpec,
           !isUIReviewMode {
            let profilesByID = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0) })
            remoteSources = spec.sourceProfileIDs.compactMap { sourceID in
                guard let source = profilesByID[sourceID],
                      let subscription = source.profile.subscription,
                      canRefreshSubscription(id: sourceID) else {
                    return nil
                }
                return (sourceID, subscription)
            }
        } else {
            remoteSources = []
        }

        if !remoteSources.isEmpty {
            let sourceIDs = remoteSources.map(\.id)
            refreshingSubscriptionProfileIDs.formUnion(sourceIDs)
            isRefreshingSubscription = !refreshingSubscriptionProfileIDs.isEmpty
            defer {
                refreshingSubscriptionProfileIDs.subtract(sourceIDs)
                isRefreshingSubscription = !refreshingSubscriptionProfileIDs.isEmpty
            }

            let client = subscriptionClient
            let fetchedUpdates: [(UUID, Result<ProfileSubscriptionUpdate, Error>)] = await withTaskGroup(
                of: (UUID, Result<ProfileSubscriptionUpdate, Error>).self
            ) { group in
                for source in remoteSources {
                    group.addTask {
                        do {
                            let update = try await client.fetch(source.subscription)
                            return (source.id, .success(update))
                        } catch {
                            return (source.id, .failure(error))
                        }
                    }
                }
                var collected: [(UUID, Result<ProfileSubscriptionUpdate, Error>)] = []
                for await item in group {
                    collected.append(item)
                }
                return collected
            }

            for (sourceID, result) in fetchedUpdates {
                do {
                    let update = try result.get()
                    await refreshSubscription(
                        id: sourceID,
                        isAutomatic: true,
                        prefetchedUpdate: update,
                        rebuildDependents: false,
                        allowLiveReload: false
                    )
                } catch {
                    diagnosticEvents.record(.profileOperationFailed)
                    recordSubscriptionUpdateError(localizedProfileOperationError(error), for: sourceID)
                }
            }
        }

        let keepRuntime = state == .connected
        var rebuiltCatalog = false
        do {
            try await performProductionProfileCatalogOperation(
                preserveConnectedRuntimeState: keepRuntime
            ) {
                try ProfileCatalogStore.applicationGroup().rebuildMergedProfile(id: id)
            }
            rebuiltCatalog = true
            if id == activeProfileID, state == .connected, !isUIReviewMode {
                let currentRoutingMode = sessionRoutingMode ?? routingMode
                let preparedReload = try await prepareReloadProfilePayload(
                    requestedMode: currentRoutingMode
                )
                let client = makeProxySelectionProviderClient()
                try await reloadActiveProfileStagingResources(preparedReload, via: client)
                await finalizeLiveProfileReload(client: client)
            }
            profileMessage = AppLocalization.string("Rebuilt merged profile from source subscriptions.")
            profileMessageIsError = false
            return true
        } catch {
            if rebuiltCatalog, id == activeProfileID, state == .connected, !isUIReviewMode {
                await setEnabled(false, isAutomaticReconnect: false, clearsUserIntent: false)
                _ = await waitForProviderToBecomeInactive()
                await setEnabled(true)
                if await waitForConnectionToSettle() {
                    profileMessage = AppLocalization.string("Rebuilt merged profile from source subscriptions.")
                    profileMessageIsError = false
                    return true
                }
                if let previousManagedProfile,
                   let currentProfile = profiles.first(where: { $0.id == id })?.profile {
                    nonisolated(unsafe) let defaults = userDefaults
                    try? await performProductionProfileCatalogOperation(preserveConnectedRuntimeState: false) {
                        try Self.replaceProfileContents(
                            id: id,
                            previous: currentProfile,
                            with: previousManagedProfile,
                            defaults: defaults
                        )
                    }
                }
            }
            profileMessage = localizedProfileOperationError(error)
            profileMessageIsError = true
            return false
        }
    }

    func loadAllExternalProviders() async -> (rules: [RuleProviderMetadata], proxies: [ProxyProviderMetadata]) {
        let yaml = activeProfile?.yaml ?? ""
        guard !yaml.isEmpty else { return ([], []) }
        let rules = await ruleProviderEngine.stagedProviders(inProfileYAML: yaml)
        let proxies = await proxyProviderEngine.stagedProviders(inProfileYAML: yaml)
        return (rules, proxies)
    }

    @discardableResult
    func refreshAllExternalProviders() async -> (rules: [RuleProviderMetadata], proxies: [ProxyProviderMetadata]) {
        guard ensurePrivacyConsent() else { return ([], []) }
        let yaml = activeProfile?.yaml ?? ""
        let stagedRules: [RuleProviderMetadata]
        let stagedProxies: [ProxyProviderMetadata]
        if !yaml.isEmpty {
            stagedRules = await ruleProviderEngine.stageProviders(inProfileYAML: yaml, force: true)
            stagedProxies = await proxyProviderEngine.stageProviders(inProfileYAML: yaml, force: true)
        } else {
            stagedRules = []
            stagedProxies = []
        }
        _ = await ruleProviderEngine.updateAllExpired()

        await reloadCustomRuleProvidersFromEngine()
        await refreshActiveProfileSummaryOffMainActor()
        var reloadSucceeded = true
        if state == .connected, !isUIReviewMode {
            reloadSucceeded = await reloadCustomRulesLive(reloadOutbounds: true)
        }
        let firstProviderError = stagedRules.compactMap(\.lastError).first
            ?? stagedProxies.compactMap(\.lastError).first
        if let firstProviderError {
            profileMessage = AppLocalization.format(
                "External provider update finished with warnings: %@",
                firstProviderError.sanitizedMessageWithRedactedURLs()
            )
            profileMessageIsError = true
        } else if !reloadSucceeded {
            profileMessage = customRuleMessage
                ?? AppLocalization.string("External providers staged, but live reload failed.")
            profileMessageIsError = true
        } else {
            profileMessage = AppLocalization.string("External rule and proxy providers staged.")
            profileMessageIsError = false
        }
        return (stagedRules, stagedProxies)
    }

}
