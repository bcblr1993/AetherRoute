import AetherRouteKit
import Foundation
import Network
import NetworkExtension
import OSLog

extension TunnelManager {
    /// How often a surface needs traffic numbers.
    enum TelemetryDemand: Equatable {
        /// Nothing showing traffic is visible; only route health is checked.
        case none
        /// Visible, but the app is not frontmost.
        case background
        /// Visible and frontmost.
        case realtime
    }

    /// Registers what one surface needs. The strongest demand across all
    /// surfaces decides the polling cadence: 3 s, 10 s, or health checks only.
    func setTelemetryDemand(_ demand: TelemetryDemand, for source: String) {
        let previousLimit = effectiveTelemetryConnectionLimit
        if demand == .realtime {
            realtimeTelemetrySources.insert(source)
        } else {
            realtimeTelemetrySources.remove(source)
        }
        if demand == .background {
            backgroundTelemetrySources.insert(source)
        } else {
            backgroundTelemetrySources.remove(source)
        }
        let limitExpanded = effectiveTelemetryConnectionLimit > previousLimit
        let cadence = TelemetryCadence.resolve(
            realtimeSources: realtimeTelemetrySources.count,
            backgroundSources: backgroundTelemetrySources.count
        )
        let shouldBeRealtime = cadence == .realtime
        let shouldBeBackground = cadence == .background
        guard isRealtimeTelemetryPreferred != shouldBeRealtime
                || isBackgroundTelemetryPreferred != shouldBeBackground
        else {
            if limitExpanded && state == .connected {
                Task { [weak self] in
                    await self?.refreshTelemetry()
                }
            }
            return
        }
        let gainedCadence = (shouldBeRealtime && !isRealtimeTelemetryPreferred)
            || (shouldBeBackground && !isRealtimeTelemetryPreferred && !isBackgroundTelemetryPreferred)
        isRealtimeTelemetryPreferred = shouldBeRealtime
        isBackgroundTelemetryPreferred = shouldBeBackground
        if (gainedCadence || limitExpanded) && state == .connected {
            // Coming back into view: refresh now rather than showing numbers
            // that may be minutes old until the next tick.
            Task { [weak self] in
                await self?.refreshTelemetry()
            }
        }
        restartTelemetryPolling()
    }

    func setRealtimeTelemetryPreferred(_ preferred: Bool, for source: String = "overview") {
        setTelemetryDemand(preferred ? .realtime : .none, for: source)
    }

    func handleMenuBarTrafficEnabledChanged(_ enabled: Bool) {
        if enabled && state == .connected {
            Task { [weak self] in
                await self?.refreshTelemetry()
            }
        }
        restartTelemetryPolling()
    }

    /// A cadence change (a page with live traffic opened or closed). Unlike
    /// a real stop it keeps the statistics baseline and does not write the
    /// ledger, so switching pages costs nothing beyond the new schedule.
    func restartTelemetryPolling() {
        cancelTelemetryPollingTask()
        startTelemetryPollingIfNeeded()
    }

    private func cancelTelemetryPollingTask() {
        telemetryPollingTask?.cancel()
        telemetryPollingTask = nil
    }

    func startTelemetryPollingIfNeeded() {
        guard
            state == .connected,
            !isUIReviewMode,
            telemetryPollingTask == nil
        else { return }
        // Statistics need a sample now and then even with no traffic view
        // open; once a minute is enough because the engine keeps exact
        // lifetime totals between samples. When menu bar real-time traffic is
        // enabled, keep 1 s polling active even if all windows are closed,
        // without marking window surfaces as realtime.
        let cadence = TelemetryCadence.resolve(
            realtimeSources: isRealtimeTelemetryPreferred ? 1 : 0,
            backgroundSources: isBackgroundTelemetryPreferred ? 1 : 0,
            isMenuBarTrafficEnabled: MenuBarTrafficController.shared.isEnabled,
            isTrafficStatisticsEnabled: isTrafficStatisticsEnabled
        )
        telemetryPollingTask = Task { [weak self] in
            var schedule = TelemetryPollingSchedule(cadence: cadence)
            while !Task.isCancelled {
                let step = schedule.next()
                do {
                    try await Task.sleep(for: .seconds(step.sleepSeconds))
                } catch {
                    break
                }
                guard let self, !Task.isCancelled else { break }
                if step.refreshesTelemetry {
                    await self.refreshTelemetry()
                }
                if step.checksRouteHealth {
                    if let healthy = await self.refreshAutomaticRouteHealth() {
                        schedule.recordRouteHealthOutcome(healthy: healthy)
                    }
                }
            }
        }
    }

    func stopTelemetryPolling() {
        cancelTelemetryPollingTask()
        telemetryRateSampler.reset()
        dataPlaneTrafficHealthTracker.reset()
        // The engine's counters are lifetime totals, so a gap between samples
        // loses nothing and an engine restart is detected from them; the
        // baseline is kept. Write what was counted so far.
        saveTrafficLedgerIfNeeded(force: true)
        MenuBarTrafficController.shared.reset()
    }

    func handleRuntimeEnvironmentEvent(
        _ event: RuntimeEnvironmentEvent
    ) async {
        guard !isUIReviewMode else { return }

        diagnosticEvents.record(event.diagnosticEventCode)

        switch event {
        case .systemWillSleep:
            isSystemSleeping = true
            automaticRouteFailureCounts.removeAll()
            dataPlaneTrafficHealthTracker.reset()
            runtimeEnvironmentResetTask?.cancel()
            runtimeEnvironmentResetTask = nil
            stopTelemetryPolling()
            Self.refreshProbeSession()
            Self.runtimeLogger.info("stage=handleRuntimeEnvironmentEvent sleep entered")
            Self.diagnosticLog.lifecycle("stage=handleRuntimeEnvironmentEvent sleep entered")
        case .systemDidWake:
            isSystemSleeping = false
            lastSystemWakeAt = Date()
            lastNetworkChangeAt = lastSystemWakeAt
            automaticRouteFailureCounts.removeAll()
            dataPlaneTrafficHealthTracker.reset()
            Self.refreshProbeSession()
            Self.runtimeLogger.info(
                "stage=handleRuntimeEnvironmentEvent wake entered gracePeriod=\(self.wakeGracePeriodDuration, privacy: .public)"
            )
            Self.diagnosticLog.lifecycle("stage=handleRuntimeEnvironmentEvent wake entered")
        case .networkPathChanged:
            if isSystemSleeping {
                Self.runtimeLogger.info(
                    "stage=handleRuntimeEnvironmentEvent networkPathChanged ignored while sleeping"
                )
                return
            }
            lastNetworkChangeAt = Date()
            dataPlaneTrafficHealthTracker.reset()
            Self.refreshProbeSession()
            if isInWakeGracePeriod {
                automaticRouteFailureCounts.removeAll()
            }
        }

        let decision = RuntimeEnvironmentPolicy.decision(
            for: event,
            activity: runtimeConnectionActivity
        )
        if decision.shouldPauseTelemetry {
            stopTelemetryPolling()
        }
        guard decision.shouldRefreshProviderState else { return }

        // Force the next connected-state pass to request a fresh sample. This
        // never calls startVPNTunnel and never changes routes, DNS, or proxies.
        stopTelemetryPolling()
        updateState()

        if (event == .systemDidWake || event == .networkPathChanged),
           state == .connected,
           !isApplicationTerminating,
           localProxySettings.setAsSystemProxy {
            applySystemProxyIfNeeded()
        }

        if event == .systemDidWake {
            // One successful request is enough. The provider answers it by
            // starting a converging recovery run that retries with backoff and
            // stops on its own health check. If the IPC fails transiently (e.g.
            // provider waking up or IPC timeout), retry up to 3 attempts.
            runtimeEnvironmentResetTask?.cancel()
            runtimeEnvironmentResetTask = Task { [weak self] in
                guard let self, self.state == .connected else { return }
                var lastError: Error?
                for attempt in 1...3 {
                    try? await Task.sleep(nanoseconds: attempt == 1 ? 500_000_000 : 1_000_000_000)
                    guard !Task.isCancelled, self.state == .connected else { return }
                    do {
                        let client = self.makeProxySelectionProviderClient()
                        try await client.resetNetwork()
                        Self.runtimeLogger.info(
                            "stage=handleRuntimeEnvironmentEvent resetNetwork success event=systemDidWake attempt=\(attempt, privacy: .public)"
                        )
                        return
                    } catch {
                        lastError = error
                        Self.runtimeLogger.warning(
                            "stage=handleRuntimeEnvironmentEvent resetNetwork attempt=\(attempt, privacy: .public) failed error=\(String(reflecting: error), privacy: .public)"
                        )
                    }
                }
                if let lastError {
                    Self.runtimeLogger.error(
                        "stage=handleRuntimeEnvironmentEvent resetNetwork failed error=\(String(reflecting: lastError), privacy: .public)"
                    )
                }
            }
        }
    }

    func refreshTelemetry() async {
        guard state == .connected, !Task.isCancelled else { return }
        do {
            let client = ProxySelectionProviderClient { [weak self] data in
                guard let self else {
                    throw TunnelManagerError.providerSessionUnavailable
                }
                return try await self.sendProviderMessage(data)
            }
            let requestedLimit = effectiveTelemetryConnectionLimit
            let wireLimit = min(
                requestedLimit,
                UInt16(clamping: NetworkTelemetryCodec.maximumConnections)
            )
            let rawSnapshot = try await client.telemetry(
                maximumConnections: wireLimit
            )
            let now = Date()
            let resolvedSnapshot = telemetryRateSampler.resolve(
                snapshot: rawSnapshot,
                at: now
            )
            if let prepared = await telemetryViewModel.prepareOffMainActor(
                resolvedSnapshot,
                requestedConnectionLimit: requestedLimit,
                at: now
            ) {
                publishPreparedTelemetry(prepared)
            }
        } catch {
            // A transient provider-message failure must not disconnect a healthy
            // tunnel or replace the last truthful sample with fabricated zeros.
            await checkUnresponsiveProviderRecovery()
        }
    }

    func checkUnresponsiveProviderRecovery() async {
        guard state == .connected,
              consecutiveProviderUnresponsiveCount >= AutomaticRouteHealthRecoveryPolicy.providerUnresponsiveThreshold
        else { return }
        let now = Date()
        let action = AutomaticRouteHealthRecoveryPolicy.exhaustionAction(
            connectionWasReady: providerConnectionID != nil && readinessVerifiedConnectionID == providerConnectionID,
            isInGracePeriod: isInWakeGracePeriod,
            secondsSinceNetworkChange: lastNetworkChangeAt.map { now.timeIntervalSince($0) },
            secondsSinceLastReconnect: lastNetworkRecoveryReconnectAt.map { now.timeIntervalSince($0) },
            consecutiveProviderUnresponsiveCount: consecutiveProviderUnresponsiveCount
        )
        if action == .reconnectProvider {
            lastNetworkRecoveryReconnectAt = now
            consecutiveProviderUnresponsiveCount = 0
            automaticRouteFailureCounts.removeAll()
            updateAutomaticRouteRecoveryPresentation()
            Self.runtimeLogger.error(
                "stage=providerMessage degraded action=reconnectProvider reason=unresponsiveProvider"
            )
            Self.diagnosticLog.failure(
                "stage=providerMessage degraded action=reconnectProvider reason=unresponsiveProvider"
            )
            Task { @MainActor [weak self] in
                await self?.reconnect(isAutomatic: true)
            }
        }
    }

    private var isActiveDataPlaneHealthyForRouteCheck: Bool {
        let now = Date()
        guard dataPlaneTrafficHealthTracker.isActivelyTransferring(at: now) else {
            return false
        }
        if let changedAt = lastNetworkChangeAt, now.timeIntervalSince(changedAt) <= 30 {
            return false
        }
        return true
    }

    /// Revalidates only automatic routes. When an active leaf fails, the host
    /// refreshes the delegated automatic child (or explicitly automatic
    /// selector) before retrying the parent route. Manual selections are
    /// intentionally excluded and therefore never fall back.
    @discardableResult
    func refreshAutomaticRouteHealth() async -> Bool? {
        guard !isSystemSleeping else { return nil }
        guard routingMode != .direct else { return nil }
        guard state == .connected,
              !Task.isCancelled,
              proxyLatencyRequests.isEmpty,
              !automaticReadinessGroupNames.isEmpty else { return nil }

        if isActiveDataPlaneHealthyForRouteCheck && automaticRouteFailureCounts.isEmpty {
            Self.runtimeLogger.debug(
                "stage=automaticRouteHealth skipped reason=activeDataPlaneTraffic"
            )
            setConnectionQuality(.verified)
            return true
        }

        let client = ProxySelectionProviderClient { [weak self] data in
            guard let self else {
                throw TunnelManagerError.providerSessionUnavailable
            }
            return try await self.sendProviderMessage(
                data,
                timeout: TunnelStartupTimingPolicy
                    .automaticRouteProviderMessageTimeout
            )
        }

        var allHealthy = true
        for group in automaticReadinessGroupNames.sorted() {
            guard state == .connected, !Task.isCancelled else { return nil }
            var responsiveLatency: ProxyLatencyState?
            var recoveryAttempted = false
            for attempt in 0..<TunnelStartupTimingPolicy
                .automaticRouteRoutineHealthAttemptCount
            {
                if attempt == 1 {
                    // Confirm a failure on the same node before moving to
                    // another one: a single lost probe must not switch a
                    // working route.
                    do {
                        try await Task.sleep(for: .milliseconds(
                            TunnelStartupTimingPolicy
                                .automaticRouteFailureConfirmationDelayMilliseconds
                        ))
                    } catch {
                        return nil
                    }
                }
                do {
                    let latency = try await client.activeLatency(
                        group: group,
                        url: Self.selectorLatencyTestURL,
                        timeoutMilliseconds: TunnelStartupTimingPolicy
                            .activeRouteProbeTimeoutMilliseconds,
                        unifiedDelay: false
                    )
                    if latency.results.count == 1,
                       latency.results[0].delayMilliseconds != nil {
                        do {
                            // The 204 request follows the rules, so it only
                            // tests the group the catch-all rule uses; other
                            // groups are judged by their node's own probe.
                            if isCatchAllRouteGroup(group) {
                                try await verifyCurrentRouteDataPlane()
                            }
                            responsiveLatency = latency
                            break
                        } catch {
                            try Task.checkCancellation()
                            Self.runtimeLogger.error(
                                "stage=automaticRouteHealth dataPlane unavailable"
                            )
                        }
                    }
                } catch is CancellationError {
                    return nil
                } catch {
                    // A missing or late reply consumes this bounded attempt.
                }

                // The first failure is only confirmed by the next attempt.
                guard attempt > 0 else { continue }
                let recovery = AutomaticRouteHealthRecoveryPolicy.action(
                    automaticChildGroup:
                        automaticReadinessChildGroups[group],
                    explicitlyAutomatic:
                        automaticProxySelectionGroups.contains(group),
                    recoveryAlreadyAttempted: recoveryAttempted
                )
                guard recovery != .none else { continue }
                recoveryAttempted = true
                do {
                    switch recovery {
                    case let .rescanAutomaticChild(childGroup):
                        let latency = try await client.latency(
                            group: childGroup,
                            url: Self.selectorLatencyTestURL,
                            timeoutMilliseconds: TunnelStartupTimingPolicy
                                .selectorReadinessPerMemberTimeoutMilliseconds
                        )
                        let responsiveCount = latency.results.lazy.filter {
                            $0.delayMilliseconds != nil
                        }.count
                        guard responsiveCount > 0 else {
                            throw TunnelManagerError.noResponsiveProxy
                        }
                        adoptProviderLatency(latency, forGroup: childGroup)
                        Self.runtimeLogger.info(
                            "stage=automaticRouteHealth childRescan responsive=\(responsiveCount, privacy: .public)"
                        )
                        Self.diagnosticLog.aggregate(
                            "stage=automaticRouteHealth childRescan responsive=\(responsiveCount)"
                        )
                    case .reselectExplicitGroup:
                        guard let summary = activeProfileSummary?.proxyGroups
                            .first(where: { $0.name == group }) else {
                            throw TunnelManagerError
                                .providerSelectorUnavailable
                        }
                        let previousMember = proxySelections[group]?.selectedMember
                        let selected = try await selectFastestAvailableProxy(
                            group: summary,
                            client: client,
                            preferredMember: proxySelectionMode(for: group) == .failover
                                ? preferredProxyMembers[group]
                                : nil
                        )
                        proxySelectionMessages[group] = nil
                        Self.runtimeLogger.info(
                            "stage=automaticRouteHealth explicitReselection success"
                        )
                        Self.diagnosticLog.aggregate("stage=automaticRouteHealth explicitReselection success")
                        if let member = selected.selectedMember {
                            await recordAutomaticProxySwitch(
                                group: group,
                                from: previousMember,
                                to: member,
                                reason: .unresponsive
                            )
                        }
                    case .none:
                        break
                    }
                } catch is CancellationError {
                    return nil
                } catch {
                    Self.runtimeLogger.error(
                        "stage=automaticRouteHealth recoveryScan unavailable"
                    )
                    Self.diagnosticLog.failure("stage=automaticRouteHealth recoveryScan unavailable")
                    break
                }
            }

            if responsiveLatency != nil {
                let recovered = (automaticRouteFailureCounts[group] ?? 0) > 0
                if automaticRouteFailureCounts[group] != nil {
                    automaticRouteFailureCounts[group] = nil
                }
                updateAutomaticRouteRecoveryPresentation()
                if recovered {
                    Self.runtimeLogger.info(
                        "stage=automaticRouteHealth recovered"
                    )
                    Self.diagnosticLog.aggregate("stage=automaticRouteHealth recovered")
                }
                setConnectionQuality(.verified)
                Self.runtimeLogger.debug(
                    "stage=automaticRouteHealth success attemptsMax=\(TunnelStartupTimingPolicy.automaticRouteRoutineHealthAttemptCount, privacy: .public)"
                )
                if proxySelectionMode(for: group) == .failover,
                   let summary = activeProfileSummary?.proxyGroups
                    .first(where: { $0.name == group }) {
                    await checkFailoverRecovery(group: summary, client: client)
                }
                continue
            }

            if isActiveDataPlaneHealthyForRouteCheck {
                Self.runtimeLogger.info(
                    "stage=automaticRouteHealth probeTimedOutUnderActiveTraffic"
                )
                continue
            }

            allHealthy = false
            let previousFailures = automaticRouteFailureCounts[group] ?? 0
            let failures = previousFailures == Int.max
                ? Int.max
                : previousFailures + 1
            automaticRouteFailureCounts[group] = failures
            updateAutomaticRouteRecoveryPresentation()
            if failures >= TunnelStartupTimingPolicy.automaticRouteFailureThreshold {
                Self.runtimeLogger.error(
                    "stage=automaticRouteHealth failed consecutive=\(failures, privacy: .public)"
                )
                Self.diagnosticLog.failure("stage=automaticRouteHealth failed consecutive=\(failures)")
            } else {
                Self.runtimeLogger.info(
                    "stage=automaticRouteHealth failed consecutive=\(failures, privacy: .public)"
                )
            }
            if isInWakeGracePeriod {
                Self.runtimeLogger.info(
                    "stage=automaticRouteHealth transientFailureInGracePeriod consecutive=\(failures, privacy: .public)"
                )
                continue
            }
            guard failures
                    >= TunnelStartupTimingPolicy.automaticRouteFailureThreshold,
                  state == .connected else { continue }
            // Probe failure is route quality, not proof of a broken provider.
            // Keep monitoring even when the first readiness probe never passed.
            let now = Date()
            switch AutomaticRouteHealthRecoveryPolicy.exhaustionAction(
                connectionWasReady: providerConnectionID != nil && readinessVerifiedConnectionID == providerConnectionID,
                isInGracePeriod: isInWakeGracePeriod,
                secondsSinceNetworkChange: lastNetworkChangeAt.map {
                    now.timeIntervalSince($0)
                },
                secondsSinceLastReconnect: lastNetworkRecoveryReconnectAt.map {
                    now.timeIntervalSince($0)
                },
                consecutiveProviderUnresponsiveCount: consecutiveProviderUnresponsiveCount,
                consecutiveFailureCount: failures,
                secondsSinceLastNetworkReset: lastAutomaticRouteNetworkResetAt.map {
                    now.timeIntervalSince($0)
                }
            ) {
            case .continueMonitoring:
                setConnectionQuality(.degraded)
                Self.runtimeLogger.error(
                    "stage=automaticRouteHealth degraded action=continueMonitoring"
                )
                Self.diagnosticLog.failure("stage=automaticRouteHealth degraded action=continueMonitoring")
            case .resetNetwork:
                lastAutomaticRouteNetworkResetAt = now
                setConnectionQuality(.degraded)
                Self.runtimeLogger.error(
                    "stage=automaticRouteHealth degraded action=resetNetwork consecutive=\(failures, privacy: .public)"
                )
                Self.diagnosticLog.failure(
                    "stage=automaticRouteHealth degraded action=resetNetwork consecutive=\(failures)"
                )
                Task {
                    try? await client.resetNetwork()
                }
            case .reconnectProvider:
                lastNetworkRecoveryReconnectAt = now
                consecutiveProviderUnresponsiveCount = 0
                automaticRouteFailureCounts.removeAll()
                updateAutomaticRouteRecoveryPresentation()
                Self.runtimeLogger.error(
                    "stage=automaticRouteHealth degraded action=reconnectProvider"
                )
                Self.diagnosticLog.failure("stage=automaticRouteHealth degraded action=reconnectProvider")
                // Not awaited here: disconnecting stops telemetry polling,
                // which cancels the task this health check runs on.
                Task { @MainActor [weak self] in
                    await self?.reconnect(isAutomatic: true)
                }
                return false
            }
        }
        return allHealthy
    }

    func updateAutomaticRouteRecoveryPresentation() {
        let recovering = AutomaticRouteHealthRecoveryPolicy.shouldPresentRouteRecovery(
            failureCounts: automaticRouteFailureCounts
        )
        if isAutomaticRouteRecovering != recovering {
            isAutomaticRouteRecovering = recovering
        }
    }

    func installReviewTelemetry() {
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        defer { startLiveReviewTelemetryIfRequested() }
#endif
        let reviewNow = Date.now.timeIntervalSince1970
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS || AETHERROUTE_DEVELOPMENT_PREVIEW
        let useInvalidTimestamps = ProcessInfo.processInfo.environment[
            "AETHERROUTE_UI_REVIEW_CONNECTION_TIMESTAMPS"
        ] == "invalid"
#else
        let useInvalidTimestamps = false
#endif
#if DEBUG
        telemetryViewModel.seedReviewHistory(endingAt: Date(timeIntervalSince1970: reviewNow))
#endif
#if DEBUG
        if ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_PROFILE"] == "large" {
            // 2,000 flows for measuring the Connections table.
            publishTelemetry(NetworkTelemetrySnapshot(
                uploadBytesPerSecond: 384_000,
                downloadBytesPerSecond: 2_480_000,
                uploadTotal: 18_430_000,
                downloadTotal: 142_700_000,
                memoryBytes: 12_240_000,
                connections: Self.largeReviewConnections(now: reviewNow)
            ))
            return
        }
        if ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_PROFILE"] == "showcase" {
            publishTelemetry(NetworkTelemetrySnapshot(
                // The same rates the seeded history ends on, so the graph
                // reads as one continuous curve.
                uploadBytesPerSecond: 384_000,
                downloadBytesPerSecond: 2_480_000,
                uploadTotal: 86_430_000,
                downloadTotal: 1_942_700_000,
                memoryBytes: 12_240_000,
                connections: Self.showcaseReviewConnections(now: reviewNow)
            ))
            return
        }
#endif
        publishTelemetry(NetworkTelemetrySnapshot(
            uploadBytesPerSecond: 384_000,
            downloadBytesPerSecond: 2_480_000,
            uploadTotal: 18_430_000,
            downloadTotal: 142_700_000,
            memoryBytes: 12_240_000,
            connections: [
                ConnectionTelemetry(
                    transport: .tcp,
                    destination: "developer.apple.com",
                    destinationPort: 443,
                    uploadTotal: 148_000,
                    downloadTotal: 2_840_000,
                    startedAtUnixMilliseconds: useInvalidTimestamps
                        ? 0
                        : UInt64(max(0, reviewNow - 140) * 1_000),
                    rule: "DomainSuffix",
                    rulePayload: "apple.com",
                    proxyChain: "Balanced → Singapore Edge",
                    sourceAppIdentifier: "com.apple.WebKit.Networking",
                    sourceAppPath: "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.Networking.xpc/Contents/MacOS/com.apple.WebKit.Networking"
                ),
                ConnectionTelemetry(
                    transport: .tcp,
                    destination: "api.github.com",
                    destinationPort: 443,
                    uploadTotal: 24_000,
                    downloadTotal: 310_000,
                    // In the future when timestamps are invalid, like
                    // dns.google, so every row of this fixture is invalid.
                    startedAtUnixMilliseconds: UInt64(
                        max(0, reviewNow + (useInvalidTimestamps ? 172_800 : -32)) * 1_000
                    ),
                    rule: "GeoSite",
                    rulePayload: "github",
                    proxyChain: "Balanced → Singapore Edge",
                    sourceAppIdentifier: "com.apple.curl",
                    sourceAppPath: "/usr/bin/curl"
                ),
                ConnectionTelemetry(
                    transport: .udp,
                    destination: "dns.google",
                    destinationPort: 53,
                    uploadTotal: 1_240,
                    downloadTotal: 2_880,
                    startedAtUnixMilliseconds: UInt64(
                        max(0, reviewNow + (useInvalidTimestamps ? 86_400 : -10)) * 1_000
                    ),
                    rule: "Match",
                    rulePayload: "",
                    proxyChain: "DIRECT"
                ),
            ]
        ))
    }

}

#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
extension TunnelManager {
    /// `AETHERROUTE_UI_REVIEW_LIVE=1` makes the review fixture tick once a
    /// second like a real tunnel: rates move and every flow's totals grow.
    /// A static fixture never changes a number, so it cannot show what live
    /// counters cost (glyph caching, re-measuring rows) - the memory and
    /// responsiveness gates need it (1.5.1).
    func startLiveReviewTelemetryIfRequested() {
        guard ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_LIVE"] == "1"
        else { return }
        realtimeTelemetrySources.insert("live-review")
        isRealtimeTelemetryPreferred = true
        for connection in telemetryViewModel.snapshot.connections.prefix(32) {
            let presentation = SourceAppDirectory.shared.presentation(for: connection)
            _ = SourceAppDirectory.shared.icon(for: presentation)
        }
        Task { @MainActor [weak self] in
            var tick: UInt64 = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                while UIResponsivenessProbe.shouldDeferLiveTelemetryTick && !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(20))
                }
                guard let self, !Task.isCancelled else { return }
                tick &+= 1
                let baseSnapshot = self.telemetryViewModel.snapshot
                let nextTick = tick
                let nextSnapshot = await Task.detached(priority: .utility) {
                    Self.advancedReviewSnapshot(baseSnapshot, tick: nextTick)
                }.value
                guard !Task.isCancelled else { return }
                let now = Date()
                if let prepared = await self.telemetryViewModel.prepareOffMainActor(
                    nextSnapshot,
                    requestedConnectionLimit: TunnelManager.connectionsPageTelemetryLimit,
                    at: now
                ) {
                    self.publishPreparedTelemetry(prepared)
                }
            }
        }
    }

    nonisolated private static func advancedReviewSnapshot(
        _ snapshot: NetworkTelemetrySnapshot,
        tick: UInt64
    ) -> NetworkTelemetrySnapshot {
        // Smooth organic multi-frequency wave with deterministic digit variation every second.
        let t = Double(tick)
        let organic = 0.56
            + 0.26 * sin(t * 0.14)
            + 0.14 * sin(t * 0.33 + 0.9)
            + 0.08 * cos(t * 0.055)
        let microJitter = Double((tick &* 37) % 19) * 0.004
        let normalized = max(0.12, min(1.0, organic + microJitter))
        let wave = UInt64((normalized * 1_000.0).rounded())
        let down = 320_000 + UInt64(normalized * 3_800_000.0) + (tick % 97) * 113
        let up = 72_000 + UInt64(normalized * 480_000.0) + (tick % 53) * 71
        var connections = snapshot.connections.enumerated().map { index, flow in
            let step = UInt64(index % 7 + 1)
            return ConnectionTelemetry(
                transport: flow.transport,
                destination: flow.destination,
                destinationPort: flow.destinationPort,
                uploadTotal: flow.uploadTotal &+ step &* 911 &+ wave,
                downloadTotal: flow.downloadTotal &+ step &* 7_877 &+ wave &* 3,
                startedAtUnixMilliseconds: flow.startedAtUnixMilliseconds,
                rule: flow.rule,
                rulePayload: flow.rulePayload,
                proxyChain: flow.proxyChain,
                sourceAppIdentifier: flow.sourceAppIdentifier,
                sourceAppPath: flow.sourceAppPath
            )
        }
        if tick.isMultiple(of: 2) {
            connections.removeAll { $0.destination == "review-transient-flow.example" }
        } else if !connections.contains(where: { $0.destination == "review-transient-flow.example" }) {
            connections.append(
                ConnectionTelemetry(
                    transport: .tcp,
                    destination: "review-transient-flow.example",
                    destinationPort: 443,
                    uploadTotal: up,
                    downloadTotal: down,
                    startedAtUnixMilliseconds: 1_700_000_000_000 &+ tick &* 1_000,
                    rule: "MATCH",
                    rulePayload: "",
                    proxyChain: "Proxy"
                )
            )
        }
        return NetworkTelemetrySnapshot(
            uploadBytesPerSecond: up,
            downloadBytesPerSecond: down,
            uploadTotal: snapshot.uploadTotal &+ up,
            downloadTotal: snapshot.downloadTotal &+ down,
            memoryBytes: 12_240_000 &+ (wave % 400) &* 1_024,
            connections: connections,
            trafficTotals: snapshot.trafficTotals,
            reportsTrafficTotals: snapshot.reportsTrafficTotals
        )
    }
}
#endif

extension TunnelManager {
    func beginSectionTransition() {
        sectionTransitionCoalescer.beginTransition()
    }

    func resolvedAutomaticGroupNames() -> Set<String> {
        if let cached = cachedAutomaticGroupNames {
            return cached
        }
        let computed = Set(
            (activeProfileSummary?.proxyGroups ?? [])
                .lazy
                .filter { $0.strategy.lowercased() != "select" }
                .map(\.name)
        )
        cachedAutomaticGroupNames = computed
        return computed
    }

    /// Hands a precomputed off-main-actor sample to the telemetry view model,
    /// coalescing delivery until after any active sidebar section transition
    /// settles on the main run loop.
    func publishPreparedTelemetry(_ prepared: PreparedTelemetryUpdate) {
        sectionTransitionCoalescer.deferAction(key: "telemetry.publish") { [weak self] in
            self?.deliverPreparedTelemetry(prepared)
        }
    }

    /// Hands a sample to the telemetry view model and refreshes the
    /// automatic-group leaves derived from it.
    func publishTelemetry(
        _ snapshot: NetworkTelemetrySnapshot,
        requestedConnectionLimit: UInt16 = TunnelManager.connectionsPageTelemetryLimit,
        at now: Date = .now
    ) {
        sectionTransitionCoalescer.deferAction(key: "telemetry.publish") { [weak self] in
            guard let self else { return }
            self.telemetryViewModel.update(
                snapshot,
                requestedConnectionLimit: requestedConnectionLimit,
                at: now
            )
            self.finishTelemetryPublish(snapshot, at: now)
        }
    }

    private func deliverPreparedTelemetry(_ prepared: PreparedTelemetryUpdate) {
        telemetryViewModel.applyPrepared(prepared)
        finishTelemetryPublish(prepared.snapshot, at: prepared.timestamp)
    }

    private func finishTelemetryPublish(
        _ snapshot: NetworkTelemetrySnapshot,
        at now: Date
    ) {
        RuleHitCountStore.shared.ingest(connections: snapshot.connections, at: now)
        if !isUIReviewMode {
            dataPlaneTrafficHealthTracker.recordSample(
                uploadTotal: snapshot.uploadTotal,
                downloadTotal: snapshot.downloadTotal,
                activeConnections: snapshot.connections.count,
                at: now
            )
        }
        recordTrafficStatistics(snapshot)
        MenuBarTrafficController.shared.updateTelemetry(
            upload: snapshot.uploadBytesPerSecond,
            download: snapshot.downloadBytesPerSecond
        )
        let automaticGroups = resolvedAutomaticGroupNames()
        var leaves = automaticGroups.isEmpty
            ? [:]
            : GroupLeafResolver.leaves(
                forGroups: automaticGroups,
                chains: snapshot.connections.map(\.proxyChain)
            )
        for (group, leaf) in snapshot.activeGroupLeaves
        where automaticGroups.contains(group) && !leaf.isEmpty {
            leaves[group] = leaf
        }
        if leaves != automaticGroupLeaves {
            automaticGroupLeaves = leaves
        }
    }
}

#if DEBUG
extension TunnelManager {
    /// 2,000 flows for the "large" review profile.
    static func largeReviewConnections(now: TimeInterval) -> [ConnectionTelemetry] {
        var connections: [ConnectionTelemetry] = []
        connections.reserveCapacity(2_000)
        for index in 0..<2_000 {
            let isUDP = index % 5 == 0
            let isRule = index % 2 == 0
            let age = Double(index % 3_600)
            let chain: String = index % 3 == 0 ? "DIRECT" : "Balanced → Singapore \(index % 500 + 1)"
            let started = UInt64(max(0, now - age) * 1_000)
            connections.append(ConnectionTelemetry(
                transport: isUDP ? .udp : .tcp,
                destination: "host\(index).example",
                destinationPort: isUDP ? 53 : 443,
                uploadTotal: UInt64(1_000 + index * 37),
                downloadTotal: UInt64(10_000 + index * 911),
                startedAtUnixMilliseconds: started,
                rule: isRule ? "DomainSuffix" : "Match",
                rulePayload: isRule ? "site\(index).example" : "",
                proxyChain: chain
            ))
        }
        return connections
    }

    /// Rules for the showcase screenshots, never the user's own.
    static var showcaseReviewCustomRules: [CustomRule] {
        [
            CustomRule.application(
                bundleIdentifier: "com.anthropic.claudefordesktop",
                bundlePath: "/Applications/Claude.app",
                displayName: "Claude",
                target: .proxy("Balanced")
            ),
            CustomRule.application(
                bundleIdentifier: nil,
                bundlePath: "/usr/bin/git",
                displayName: "git",
                target: .proxy("Auto")
            ),
            CustomRule.application(
                bundleIdentifier: "com.apple.WebKit.Networking",
                bundlePath: nil,
                displayName: "Safari (web)",
                target: .direct
            ),
            CustomRule(kind: .domainSuffix, value: "corp.example", target: .direct),
        ].compactMap { $0 }
    }

    /// A believable set of flows for the website's screenshots.
    static func showcaseReviewConnections(now: TimeInterval) -> [ConnectionTelemetry] {
        let flows: [(NetworkTelemetryTransport, String, UInt16, UInt64, UInt64, Double, String, String, String)] = [
            (.tcp, "rr4---sn-i3b7knld.googlevideo.com", 443, 1_820_000, 486_300_000, 412, "DomainSuffix", "youtube.com", "Streaming → Hong Kong 02"),
            (.tcp, "claude.ai", 443, 3_140_000, 18_900_000, 1_284, "DomainSuffix", "claude.ai", "Balanced → Hong Kong 01"),
            (.tcp, "api.anthropic.com", 443, 6_220_000, 41_700_000, 2_706, "DomainSuffix", "anthropic.com", "Balanced → Hong Kong 01"),
            (.tcp, "github.com", 443, 412_000, 9_860_000, 845, "GeoSite", "github", "Auto → Hong Kong 01"),
            (.tcp, "objects.githubusercontent.com", 443, 96_000, 128_400_000, 96, "GeoSite", "github", "Auto → Hong Kong 01"),
            (.tcp, "www.google.com", 443, 84_000, 1_240_000, 37, "GeoSite", "google", "Auto → Hong Kong 01"),
            (.udp, "www.youtube.com", 443, 2_410_000, 64_200_000, 380, "DomainSuffix", "youtube.com", "Streaming → Hong Kong 02"),
            (.tcp, "chatgpt.com", 443, 1_120_000, 7_480_000, 563, "DomainKeyword", "openai", "Balanced → Hong Kong 01"),
            (.tcp, "gateway.icloud.com", 443, 238_000, 1_960_000, 3_904, "DomainSuffix", "icloud.com", "DIRECT"),
            (.tcp, "swcdn.apple.com", 443, 62_000, 384_500_000, 210, "DomainSuffix", "apple.com", "DIRECT"),
            (.tcp, "www.bilibili.com", 443, 128_000, 22_600_000, 156, "DomainSuffix", "bilibili.com", "DIRECT"),
            (.udp, "dns.google", 53, 2_480, 6_120, 4, "Match", "", "Balanced → Hong Kong 01"),
            (.tcp, "192.168.1.10", 8080, 18_000, 92_000, 67, "IPCIDR", "192.168.0.0/16", "DIRECT"),
            (.tcp, "fonts.gstatic.com", 443, 21_000, 864_000, 12, "GeoSite", "google", "Auto → Hong Kong 01"),
        ]
        // The app behind each flow above, as the transparent proxy reports it.
        let apps: [(String, String)] = [
            ("com.google.Chrome.helper", "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"),
            ("com.anthropic.claudefordesktop", "/Applications/Claude.app/Contents/MacOS/Claude"),
            ("com.anthropic.claudefordesktop", "/Applications/Claude.app/Contents/MacOS/Claude"),
            ("com.apple.WebKit.Networking", ""),
            ("com.apple.git", "/usr/bin/git"),
            ("com.google.Chrome.helper", "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"),
            ("com.google.Chrome.helper", "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"),
            ("com.apple.WebKit.Networking", ""),
            ("com.apple.cloudd", "/System/Library/PrivateFrameworks/CloudKitDaemon.framework/Support/cloudd"),
            ("com.apple.nsurlsessiond", "/usr/libexec/nsurlsessiond"),
            ("com.apple.WebKit.Networking", ""),
            ("", ""),
            ("com.apple.Terminal", "/System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal"),
            ("com.google.Chrome.helper", "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"),
        ]
        return zip(flows, apps).map { flow, app in
            ConnectionTelemetry(
                transport: flow.0,
                destination: flow.1,
                destinationPort: flow.2,
                uploadTotal: flow.3,
                downloadTotal: flow.4,
                startedAtUnixMilliseconds: UInt64(max(0, now - flow.5) * 1_000),
                rule: flow.6,
                rulePayload: flow.7,
                proxyChain: flow.8,
                sourceAppIdentifier: app.0,
                sourceAppPath: app.1
            )
        }
    }
}
#endif
