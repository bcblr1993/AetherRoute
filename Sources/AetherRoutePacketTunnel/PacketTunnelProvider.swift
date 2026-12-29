import AetherRouteKit
import Network
@preconcurrency import NetworkExtension
import OSLog
import SystemConfiguration

final class PacketTunnelProvider: NEPacketTunnelProvider, @unchecked Sendable {
    private static let runtimeLogger = AppLog.logger(category: AppLog.Category.tunnelRuntime)
    private static let diagnosticLog = DiagnosticLogCenter.current.log(
        category: AppLog.Category.tunnelRuntime
    )
    /// Short enough that ten attempts still fit inside the recovery window,
    /// long enough that a link which has just come up is not failed early.
    private static let healthProbeTimeoutMilliseconds: UInt32 = 3_000
    private static let rebuildAttemptIndex = 2
    private static let rebuildWaitSeconds: TimeInterval = 20

    private let coreLock = NSLock()
    private var coreStorage: (any CoreBridge)?

    private func makeCoreBridge() -> RustCoreBridge {
        RustCoreBridge(packetFlow: packetFlow) { [weak self] error in
            self?.handleCoreUnexpectedExit(error)
        }
    }

    private func currentCore() -> any CoreBridge {
        coreLock.withLock {
            if let existing = coreStorage {
                return existing
            }
            let created = makeCoreBridge()
            coreStorage = created
            return created
        }
    }

    private func swapCore(with replacement: any CoreBridge) -> any CoreBridge {
        coreLock.withLock {
            let previous = coreStorage ?? makeCoreBridge()
            coreStorage = replacement
            return previous
        }
    }

    /// Atomically checks `providerStopping` and installs `replacement` using
    /// the strict lock order `uplinkLock` -> `coreLock` shared with `stopTunnel`.
    private func swapCoreIfNotStopping(
        with replacement: any CoreBridge
    ) -> (swapped: Bool, previous: (any CoreBridge)?) {
        uplinkLock.withLock {
            guard !providerStopping else { return (false, nil) }
            return coreLock.withLock {
                let previous = coreStorage
                coreStorage = replacement
                return (true, previous)
            }
        }
    }
    private let diagnostics = ProviderDiagnosticAccumulator()
    private let providerMessageQueue = DispatchQueue(
        label: "com.aetherroute.packet-provider.messages",
        qos: .userInitiated,
        attributes: [],
        autoreleaseFrequency: .workItem
    )
    private let probeMessageQueue = DispatchQueue(
        label: "com.aetherroute.packet-provider.probes",
        qos: .userInitiated,
        attributes: .concurrent,
        autoreleaseFrequency: .workItem
    )
    private let reloadWorkerQueue = DispatchQueue(
        label: "com.aetherroute.packet-provider.reload",
        qos: .userInitiated
    )
    private let reloadGate = AsyncSerialOperationGate()
    private let resourceChunkReceiver = RoutingResourceChunkStagingReceiver {
        try RoutingResourceStore.applicationGroup()
    }
    private let pathStateLock = NSLock()
    private var pathMonitor: NWPathMonitor?
    private var uplinkStore: SCDynamicStore?
    private final class UplinkObserverContext {
        weak var provider: PacketTunnelProvider?
        init(_ provider: PacketTunnelProvider) { self.provider = provider }
    }
    private let pathMonitorQueue = DispatchQueue(
        label: "com.aetherroute.packet-provider.path",
        qos: .utility
    )
    private static let pathChangeDebounceMilliseconds: Int = 150
    private var pendingPathChangeWorkItem: DispatchWorkItem?
    private var lastPathSignature: String?
    private struct TunnelRecipe: Sendable {
        var configuration: TunnelConfiguration
        var snapshot: ProviderLaunchSnapshot
        var mitmConfigData: Data? = nil
    }

    private let uplinkLock = NSLock()
    private let recipeLock = NSLock()
    private var activeRecipe: TunnelRecipe?
    private var cachedSummary: (digest: String, summary: ProfileConfigurationSummary)?
    private var physicalInterfaces: [NWInterface] = []
    private let resetLedgerLock = NSLock()
    private var resetLedger = UplinkResetLedger()
    private var sleepState = ProviderSleepState()
    private var providerStopping: Bool { sleepState.isStopping }
    private var providerSleeping: Bool { sleepState.isSleeping }
    private var recoveryRoutingMode: RoutingMode = .rule
    /// Launch-only inputs a live profile reload must carry forward: the
    /// reload payload comes from the app without them, and the root-run
    /// extension has no other way to obtain either. Guarded by `uplinkLock`.
    private var launchFakeIPCacheKey: Data?
    private var launchDiagnosticLogLevel: DiagnosticLogLevel?
    private var dataPlaneSampler: DataPlaneSampler!
    /// Built in `init`, not lazily. `wake`, `sleep`, the path monitor and the
    /// provider message queue can all reach it first, and a `lazy var` has no
    /// synchronisation on that first access.
    private var recovery: NetworkRecoveryCoordinator!

    override init() {
        super.init()
        dataPlaneSampler = DataPlaneSampler(core: { [weak self] in
            self?.currentCore()
        })
        recovery = NetworkRecoveryCoordinator(
            perform: { [weak self] reason, attempt in
                self?.performNetworkRecovery(reason: reason, attempt: attempt)
            },
            verify: { [weak self] in self?.dataPathIsHealthy() ?? false },
            observer: { [weak self] event in
                Self.logRecovery(event)
                guard let self else { return }
                switch event {
                case let .started(reason):
                    self.resetLedgerLock.withLock {
                        self.resetLedger.runStarted(reason: reason, preserveWakeRecord: true)
                    }
                    // Enter `.reasserting` immediately if there is no physical
                    // uplink or the core has unexpectedly exited.
                    self.reasserting = self.currentPhysicalUplink() == nil
                        || !self.currentCore().isBridgeRunning
                case .attemptFailed:
                    self.reasserting = true
                case .recovered:
                    self.reasserting = false
                case let .exhausted(reason, _):
                    // If the core is still not running after recovery attempts
                    // (or one final emergency rebuild fails), tear down the
                    // tunnel so routes/DNS are released instead of black-holing.
                    if !self.currentCore().isBridgeRunning,
                       !self.uplinkLock.withLock({ self.sleepState.suppressesRecovery }) {
                        if !self.rebuildCoreForRecovery(reason: "exhausted-\(reason)") {
                            Self.runtimeLogger.error(
                                "stage=recoveryExhausted cancellingTunnel reason=deadCoreUnrecoverable"
                            )
                            Self.diagnosticLog.failure(
                                "stage=recoveryExhausted cancellingTunnel reason=deadCoreUnrecoverable"
                            )
                            self.cancelTunnelWithError(PacketTunnelError.engineStoppedUnexpectedly)
                            return
                        }
                        if let uplink = self.currentPhysicalUplink() {
                            let store = SCDynamicStoreCreate(
                                nil,
                                "AetherRoute exhausted recovery signature" as CFString,
                                nil,
                                nil
                            )
                            let signature = store.flatMap {
                                PhysicalUplinkDetector.pathSignature(store: $0, uplink: uplink)
                            }
                            self.resetLedgerLock.withLock {
                                self.resetLedger.resetCompleted(
                                    interfaceIndex: UInt32(uplink.index),
                                    signature: signature
                                )
                            }
                        }
                        if self.dataPathIsHealthy() {
                            self.reasserting = false
                            return
                        }
                    }
                    // Never clear `reasserting = false` on probe exhaustion:
                    // falsely reporting `.connected` hides an unhealthy data
                    // plane from the host watchdog.
                    self.reasserting = true
                case .cancelled:
                    self.reasserting = false
                default: break
                }
            }
        )
    }

    override func startTunnel(
        options: [String: NSObject]? = nil,
        completionHandler: @escaping (Error?) -> Void
    ) {
        let initialSignature = sampleCurrentPathSignature()
        uplinkLock.withLock {
            sleepState.markStarted()
            lastPathSignature = initialSignature
        }
        resetLedgerLock.withLock {
            resetLedger.invalidate()
        }
        Self.runtimeLogger.info("stage=startTunnel requested")
        let completion = TunnelStartCompletion(completionHandler)
        do {
            Self.runtimeLogger.info("stage=decodeLaunchSnapshot begin")
            let snapshot = try ProviderLaunchSnapshotCodec.decode(
                options: options
            )
            DiagnosticLogCenter.current.applyLevelOverride(
                snapshot.diagnosticLogLevel
            )
            Self.diagnosticLog.lifecycle("stage=startTunnel requested")
            uplinkLock.withLock {
                launchFakeIPCacheKey = snapshot.fakeIPCacheKey
                launchDiagnosticLogLevel = snapshot.diagnosticLogLevel
            }
            Self.runtimeLogger.info(
                "stage=decodeLaunchSnapshot success selections=\(snapshot.proxySelections.count, privacy: .public) resources=\(snapshot.routingResources.count, privacy: .public)"
            )
            Self.runtimeLogger.info("stage=decodeProviderConfiguration begin")
            let provider = protocolConfiguration as? NETunnelProviderProtocol
            let routingMode = try TunnelProviderConfigurationCodec.routingMode(
                from: provider?.providerConfiguration
            )
            uplinkLock.withLock { recoveryRoutingMode = routingMode }
            let localProxy = try TunnelProviderConfigurationCodec
                .localProxySettings(from: provider?.providerConfiguration)
            let enableIPv6 = try TunnelProviderConfigurationCodec
                .ipv6Enabled(from: provider?.providerConfiguration)
            let configuration = try TunnelConfiguration(
                mode: routingMode,
                enableIPv6: enableIPv6,
                localProxy: localProxy,
                controlledListeners: snapshot.controlledListeners ?? []
            ).validated()
            Self.runtimeLogger.info(
                "stage=decodeProviderConfiguration success routing=\(routingMode.rawValue, privacy: .public) localProxyEnabled=\(localProxy.isEnabled, privacy: .public) ipv6Enabled=\(enableIPv6, privacy: .public)"
            )
            Self.runtimeLogger.info("stage=loadBypassPolicy begin source=launchSnapshot")
            let bypassPlan = try BypassNetworkSettingsPlan(
                policy: snapshot.bypassPolicy
            )
            Self.runtimeLogger.info("stage=loadBypassPolicy success")
            Self.runtimeLogger.info("stage=startCore begin")
            try currentCore().start(
                configuration: configuration,
                snapshot: snapshot
            ) { [weak self] coreError in
                guard let self else {
                    Self.runtimeLogger.error("stage=startCore failed reason=providerUnavailable")
                    completion.call(PacketTunnelError.coreUnavailable)
                    return
                }
                if let coreError {
                    Self.runtimeLogger.error(
                        "stage=startCore failed error=\(String(reflecting: coreError).sanitizedForPublicDiagnosticLog, privacy: .public)"
                    )
                    let nsError = coreError as NSError
                    Self.diagnosticLog.failure(
                        "stage=startCore failed domain=\(nsError.domain) code=\(nsError.code)"
                    )
                    self.diagnostics.record(.startupFailure)
                    self.currentCore().stop { completion.call(coreError) }
                    return
                }

                Self.runtimeLogger.info("stage=startCore success")
                Self.runtimeLogger.info("stage=makeNetworkSettings begin")
                let settingsPlan = PacketTunnelNetworkSettingsPlan(
                    configuration: configuration,
                    bypassPlan: bypassPlan
                )
                let settings = self.makeNetworkSettings(settingsPlan)
                Self.runtimeLogger.info("stage=makeNetworkSettings success")
                Self.runtimeLogger.info("stage=installNetworkSettings begin")
                self.setTunnelNetworkSettings(settings) { [weak self] settingsError in
                    guard let self else {
                        completion.call(settingsError)
                        return
                    }
                    if let settingsError {
                        Self.runtimeLogger.error(
                            "stage=installNetworkSettings failed error=\(String(reflecting: settingsError), privacy: .public)"
                        )
                        let nsError = settingsError as NSError
                        Self.diagnosticLog.failure(
                            "stage=installNetworkSettings failed domain=\(nsError.domain) code=\(nsError.code)"
                        )
                        self.diagnostics.record(.networkSettingsFailure)
                        self.currentCore().stop { completion.call(settingsError) }
                        return
                    }
                    Self.runtimeLogger.info("stage=installNetworkSettings success")
                    Self.diagnosticLog.lifecycle("stage=startTunnel ready")
                    self.recipeLock.withLock {
                        self.activeRecipe = TunnelRecipe(
                            configuration: configuration,
                            snapshot: snapshot
                        )
                    }
                    if let uplink = self.currentPhysicalUplink() {
                        let store = SCDynamicStoreCreate(
                            nil,
                            "AetherRoute startTunnel signature" as CFString,
                            nil,
                            nil
                        )
                        let signature = store.flatMap {
                            PhysicalUplinkDetector.pathSignature(store: $0, uplink: uplink)
                        }
                        self.resetLedgerLock.withLock {
                            self.resetLedger.resetCompleted(
                                interfaceIndex: UInt32(uplink.index),
                                signature: signature
                            )
                        }
                    }
                    self.startPathMonitoring()
                    self.dataPlaneSampler.start()
                    completion.call(nil)
                }
            }
            Self.runtimeLogger.info("stage=startCore submitted")
        } catch ProviderLaunchSnapshotError.missingPayload {
            Self.runtimeLogger.info(
                "stage=startTunnel externalBootstrapMissingPayload holdingForHostAdoption"
            )
            completeExternalBootstrapMissingPayload(completion)
        } catch {
            Self.runtimeLogger.error(
                "stage=startTunnel failed error=\(String(reflecting: error).sanitizedForPublicDiagnosticLog, privacy: .public)"
            )
            let nsError = error as NSError
            Self.diagnosticLog.failure(
                "stage=startTunnel failed domain=\(nsError.domain) code=\(nsError.code)"
            )
            diagnostics.record(.startupFailure)
            currentCore().stop { completion.call(error) }
        }
    }

    private func completeExternalBootstrapMissingPayload(
        _ completion: TunnelStartCompletion,
        elapsedMilliseconds: Int = 0
    ) {
        let isStopping = uplinkLock.withLock { providerStopping }
        if isStopping || elapsedMilliseconds >= ProviderLaunchSnapshotCodec.externalBootstrapHoldMilliseconds {
            completion.call(ProviderLaunchSnapshotError.missingPayload)
            return
        }
        let pollInterval = ProviderLaunchSnapshotCodec.externalBootstrapPollMilliseconds
        providerMessageQueue.asyncAfter(deadline: .now() + .milliseconds(pollInterval)) { [weak self] in
            guard let self else {
                completion.call(ProviderLaunchSnapshotError.missingPayload)
                return
            }
            self.completeExternalBootstrapMissingPayload(
                completion,
                elapsedMilliseconds: elapsedMilliseconds + pollInterval
            )
        }
    }

    override func stopTunnel(
        with reason: NEProviderStopReason,
        completionHandler: @escaping () -> Void
    ) {
        Self.runtimeLogger.info(
            "stage=stopTunnel requested reason=\(reason.rawValue, privacy: .public)"
        )
        Self.diagnosticLog.lifecycle("stage=stopTunnel requested")
        Self.diagnosticLog.aggregate("stage=stopTunnel reason=\(reason.rawValue)")
        // Mark stopping FIRST under `uplinkLock` -> `coreLock` so any concurrent
        // core swap either aborts before installing or is captured here and stopped.
        let activeCoreToStop = uplinkLock.withLock { () -> (any CoreBridge)? in
            sleepState.markStopping()
            lastPathSignature = nil
            recovery.cancel(reason: "stopTunnel")
            return coreLock.withLock { coreStorage }
        }
        resetLedgerLock.withLock {
            resetLedger.invalidate()
        }
        stopPathMonitoring()
        dataPlaneSampler.stop()
        recipeLock.withLock { activeRecipe = nil }
        // macOS keeps the tunnel's interface, routes and DNS installed until
        // this completion handler returns, so it must not wait on the engine
        // unwinding. `core.stop` signals the engine and returns; the join
        // happens on a background queue afterwards.
        let completion = TunnelStopCompletion(completionHandler)
        if let activeCoreToStop {
            activeCoreToStop.stop {
                Self.runtimeLogger.info("stage=stopTunnel complete")
                completion.call()
            }
        } else {
            Self.runtimeLogger.info("stage=stopTunnel complete")
            completion.call()
        }
    }

    override func sleep(completionHandler: @escaping () -> Void) {
        Self.runtimeLogger.info("stage=sleep requested")
        Self.diagnosticLog.lifecycle("stage=sleep requested")
        uplinkLock.withLock {
            sleepState.markSleeping()
            recovery.cancel(reason: "sleep")
        }
        let pendingWork = pathStateLock.withLock { () -> DispatchWorkItem? in
            let work = pendingPathChangeWorkItem
            pendingPathChangeWorkItem = nil
            return work
        }
        pendingWork?.cancel()
        completionHandler()
    }

    override func wake() {
        Self.runtimeLogger.info("stage=wake requested")
        Self.diagnosticLog.lifecycle("stage=wake requested")
        let transition = uplinkLock.withLock { () -> ProviderSleepState.WakeTransition in
            let transition = sleepState.markWoken()
            if transition.shouldTriggerRecovery {
                recovery.trigger(reason: "wake", supersedes: true)
            }
            return transition
        }
        if !transition.shouldTriggerRecovery {
            Self.runtimeLogger.info("stage=wake ignored providerStopping=true")
        }
    }

    override func handleAppMessage(
        _ messageData: Data,
        completionHandler: ((Data?) -> Void)? = nil
    ) {
        guard let completionHandler else { return }
        let completion = PacketProviderMessageCompletion(completionHandler)

        let request: ProxySelectionProviderRequest
        let messageClass: ProviderMessageClass
        switch ProviderMessageRouting.classify(messageData) {
        case let .routed(decoded, kind):
            request = decoded
            messageClass = kind
        case let .undecodable(failure):
            completion.call(ProviderMessageRouting.encodedFailure(failure))
            return
        }

        let requestKind = Self.messageKind(request)
        let targetQueue = messageClass == .probe
            ? probeMessageQueue
            : providerMessageQueue
        targetQueue.async { [self] in
            if case let .reloadProfile(payloadData) = request {
                self.handleReloadProfile(payloadData: payloadData) { response in
                    self.sendControlResponse(
                        response,
                        requestKind: requestKind,
                        to: completion
                    )
                }
                return
            }
            if case let .hotReloadRules(payloadData, reloadOutbounds) = request {
                self.handleHotReloadRules(
                    payloadData: payloadData,
                    reloadOutbounds: reloadOutbounds
                ) { response in
                    self.sendControlResponse(
                        response,
                        requestKind: requestKind,
                        to: completion
                    )
                }
                return
            }

            let response: ProxySelectionProviderResponse
            let activeCore = currentCore()
            do {
                response = switch request {
                case let .snapshot(group):
                    .snapshot(try activeCore.selectorSnapshot(group: group))
                case let .select(group, member):
                    .snapshot(try applySelection(group: group, member: member))
                case let .latency(group, url, timeoutMilliseconds, unifiedDelay):
                    .latency(
                        try activeCore.testProxyLatency(
                            group: group,
                            url: url,
                            timeoutMilliseconds: timeoutMilliseconds,
                            unifiedDelay: unifiedDelay
                        )
                    )
                case let .activeLatency(group, url, timeoutMilliseconds, unifiedDelay):
                    .latency(
                        try activeCore.testActiveProxyLatency(
                            group: group,
                            url: url,
                            timeoutMilliseconds: timeoutMilliseconds,
                            unifiedDelay: unifiedDelay
                        )
                    )
                case let .telemetry(maximumConnections):
                    .telemetry(
                        try activeCore.telemetrySnapshot(
                            maximumConnections: maximumConnections
                        )
                    )
                case .diagnostics:
                    .diagnostics(diagnostics.snapshot().attachingDataPlane(
                        try? activeCore.dataPlaneDiagnosticsSnapshot()
                    ))
                case let .setRoutingMode(mode):
                    try applyRoutingMode(mode)
                case .resetNetwork:
                    try handleResetNetwork()
                case let .closeConnections(request):
                    .connectionsClosed(
                        UInt32(clamping: try activeCore.closeConnections(request: request))
                    )
                case let .recentLog(maximumKilobytes):
                    .recentLog(
                        DiagnosticLogCenter.current.recentLogData(
                            maximumBytes: Int(maximumKilobytes) * 1_024
                        )
                    )
                case let .setDiagnosticLogLevel(level):
                    applyDiagnosticLogLevel(level)
                case let .traceRoute(traceRequest):
                    try handleTraceRoute(traceRequest, core: activeCore)
                case let .stageRoutingResourceChunk(chunk):
                    try handleStageRoutingResourceChunk(chunk)
                case .installedRoutingResourceDigests:
                    .routingResourceDigests(resourceChunkReceiver.installedDigests())
                case let .setMITMConfig(configData):
                    try {
                        try currentCore().setMITMConfig(configData)
                        recipeLock.withLock {
                            activeRecipe?.mitmConfigData = configData
                        }
                        return .mitmConfigApplied
                    }()
                case .httpCaptures:
                    .httpCaptures(try currentCore().httpCapturesJSON())
                case .dnsQueries:
                    .dnsQueries(try currentCore().dnsQueriesJSON())
                case .mitmNotifications:
                    .mitmNotifications(try currentCore().mitmNotificationsJSON())
                case .flushDNSCache:
                    try {
                        try currentCore().flushDNSCache()
                        return .dnsCacheFlushed
                    }()
                case .reloadProfile, .hotReloadRules:
                    // Answered by the early branches above; never crash the
                    // extension (and the user's network) if that changes.
                    .failure(.invalidRequest)
                }
            } catch is ProxySelectionProviderMessageError {
                response = .failure(.invalidRequest)
            } catch let error as PacketTunnelSelectorError {
                response = .failure(Self.failure(for: error))
            } catch {
                response = .failure(.internalFailure)
            }

            sendControlResponse(response, requestKind: requestKind, to: completion)
        }
    }

    private func sendControlResponse(
        _ response: ProxySelectionProviderResponse,
        requestKind: String,
        to completion: PacketProviderMessageCompletion
    ) {
        if case let .failure(failure) = response {
            Self.diagnosticLog.failure(
                "stage=providerMessage response=failure request=\(requestKind) code=\(failure.rawValue)"
            )
            diagnostics.record(failure)
        }
        do {
            completion.call(
                try ProxySelectionProviderMessageCodec.encode(
                    response: response
                )
            )
        } catch {
            diagnostics.record(.oversizedControlResponse)
            completion.call(
                try? ProxySelectionProviderMessageCodec.encode(
                    response: .failure(.responseTooLarge)
                )
            )
        }
    }

    private func startPathMonitoring() {
        pathMonitorQueue.async { [weak self] in
            guard let self, !self.uplinkLock.withLock({ self.providerStopping }) else { return }
            let alreadyStarted = self.pathStateLock.withLock { self.pathMonitor != nil }
            guard !alreadyStarted else { return }

            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                guard let self, !self.uplinkLock.withLock({ self.providerStopping }) else { return }
                Self.runtimeLogger.debug(
                    "stage=pathUpdate status=\(String(describing: path.status), privacy: .public) isExpensive=\(path.isExpensive, privacy: .public)"
                )
                self.uplinkLock.withLock { self.physicalInterfaces = path.availableInterfaces }
                self.physicalPathDidChange(reason: "pathChanged")
            }
            let observerContext = UplinkObserverContext(self)
            var context = SCDynamicStoreContext(version: 0,
                info: Unmanaged.passUnretained(observerContext).toOpaque(),
                retain: { pointer in
                    _ = Unmanaged<UplinkObserverContext>.fromOpaque(pointer).retain()
                    return pointer
                },
                release: { pointer in
                    Unmanaged<UplinkObserverContext>.fromOpaque(pointer).release()
                }, copyDescription: nil)
            let createdStore = SCDynamicStoreCreate(nil, "AetherRoute link changes" as CFString,
                { _, _, context in
                    guard let context else { return }
                    guard let provider = Unmanaged<UplinkObserverContext>.fromOpaque(context)
                        .takeUnretainedValue().provider else { return }
                    guard !provider.uplinkLock.withLock({ provider.providerStopping }) else { return }
                    provider.physicalPathDidChange(reason: "physicalLinkChanged")
                }, &context)
            if let createdStore {
                SCDynamicStoreSetNotificationKeys(
                    createdStore,
                    nil,
                    [
                        "State:/Network/Interface/en[0-9]+/(Link|IPv4|IPv6)",
                        "State:/Network/Interface/pdp_ip[0-9]+/(Link|IPv4|IPv6)",
                        "State:/Network/Global/IPv4",
                    ] as CFArray
                )
                SCDynamicStoreSetDispatchQueue(createdStore, self.pathMonitorQueue)
            }
            self.pathStateLock.withLock {
                self.pathMonitor = monitor
                self.uplinkStore = createdStore
            }
            monitor.start(queue: self.pathMonitorQueue)
        }
    }

    private func stopPathMonitoring() {
        let (workItem, store, monitor) = pathStateLock.withLock {
            () -> (DispatchWorkItem?, SCDynamicStore?, NWPathMonitor?) in
            let w = pendingPathChangeWorkItem
            let s = uplinkStore
            let m = pathMonitor
            pendingPathChangeWorkItem = nil
            uplinkStore = nil
            pathMonitor = nil
            return (w, s, m)
        }
        workItem?.cancel()
        if let store { SCDynamicStoreSetDispatchQueue(store, nil) }
        monitor?.cancel()
    }

    private func sampleCurrentPathSignature() -> String? {
        guard let store = SCDynamicStoreCreate(
            nil,
            "AetherRoute initial uplink signature" as CFString,
            nil,
            nil
        ) else { return nil }
        let cached = uplinkLock.withLock { physicalInterfaces }
        let uplink = PhysicalUplinkDetector.currentPhysicalUplink(
            store: store,
            cachedPathInterfaces: cached
        )
        return PhysicalUplinkDetector.pathSignature(store: store, uplink: uplink)
    }

    /// Both notification sources run on pathMonitorQueue. A secondary link or
    /// duplicate DHCP notification must not destroy a healthy active transport.
    ///
    /// Coalesces rapid successive notifications within a 150ms window to prevent
    /// notification storms during network reconfiguration and avoid redundant
    /// dynamic store queries.
    private func physicalPathDidChange(reason: String) {
        guard !uplinkLock.withLock({ providerStopping || providerSleeping }) else { return }
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, !self.uplinkLock.withLock({ self.providerStopping || self.providerSleeping }) else { return }
            self.evaluatePhysicalPathChange(reason: reason)
        }
        pathStateLock.withLock {
            pendingPathChangeWorkItem?.cancel()
            pendingPathChangeWorkItem = workItem
        }
        pathMonitorQueue.asyncAfter(
            deadline: .now() + .milliseconds(Self.pathChangeDebounceMilliseconds),
            execute: workItem
        )
    }

    private func evaluatePhysicalPathChange(reason: String) {
        guard !uplinkLock.withLock({ providerStopping || providerSleeping }) else { return }
        let existingStore = pathStateLock.withLock { uplinkStore }
        let store = existingStore ?? SCDynamicStoreCreate(nil, "AetherRoute uplink identity" as CFString, nil, nil)
        guard let store else { return }
        let cached = uplinkLock.withLock { physicalInterfaces }
        let uplink = PhysicalUplinkDetector.currentPhysicalUplink(
            store: store,
            cachedPathInterfaces: cached
        )
        let signature = PhysicalUplinkDetector.pathSignature(store: store, uplink: uplink)
        let transition = uplinkLock.withLock { () -> (previous: String, signature: String)? in
            guard !sleepState.suppressesRecovery else { return nil }
            let prev = lastPathSignature
            lastPathSignature = signature
            guard let prev, prev != signature else { return nil }
            recovery.trigger(reason: reason, supersedes: true)
            return (prev, signature)
        }
        guard let transition else { return }
        Self.runtimeLogger.info(
            "stage=physicalUplinkChanged scheduling recovery reason=\(reason, privacy: .public) signature=\(transition.signature, privacy: .public) previous=\(transition.previous, privacy: .public)"
        )
    }

    /// Primary physical hardware uplink interface, resolved via SystemConfiguration
    /// and Darwin network interface enumeration to ensure hot-plugged devices (such as
    /// USB Ethernet adapters) and link changes are immediately detected even if
    /// the sandboxed NWPathMonitor is quiet.
    private func currentPhysicalUplink() -> PhysicalUplink? {
        guard let store = SCDynamicStoreCreate(nil, "AetherRoute uplink" as CFString, nil, nil)
        else { return nil }
        let cached = uplinkLock.withLock { physicalInterfaces }
        return PhysicalUplinkDetector.currentPhysicalUplink(
            store: store,
            cachedPathInterfaces: cached
        )
    }

    private func handleCoreUnexpectedExit(_ error: Error) {
        guard !uplinkLock.withLock({ providerStopping }) else { return }
        Self.runtimeLogger.error(
            "stage=coreUnexpectedExit scheduling recovery error=\(String(reflecting: error).sanitizedForPublicDiagnosticLog, privacy: .public)"
        )
        let nsError = error as NSError
        Self.diagnosticLog.failure(
            "stage=coreUnexpectedExit schedulingRecovery domain=\(nsError.domain) code=\(nsError.code)"
        )
        reasserting = true
        resetLedgerLock.withLock {
            resetLedger.invalidate()
        }
        uplinkLock.withLock {
            guard !sleepState.suppressesRecovery else { return }
            recovery.trigger(reason: "engineUnexpectedExit", supersedes: true)
        }
    }

    @discardableResult
    private func rebuildCoreForRecovery(reason: String) -> Bool {
        reloadGate.performSynchronously(timeout: Self.rebuildWaitSeconds) { [self] in
            rebuildCoreForRecoverySerialized(reason: reason)
        } ?? false
    }

    private func rebuildCoreForRecoverySerialized(reason: String) -> Bool {
        guard !uplinkLock.withLock({ providerStopping }),
              let recipe = recipeLock.withLock({ activeRecipe }) else {
            return false
        }
        Self.runtimeLogger.info(
            "stage=networkRecovery rebuildCore begin reason=\(reason, privacy: .public)"
        )
        let stopGate = DispatchSemaphore(value: 0)
        currentCore().stop { stopGate.signal() }
        _ = stopGate.wait(timeout: .now() + 5)

        let replacement = makeCoreBridge()
        let swapResult = swapCoreIfNotStopping(with: replacement)
        guard swapResult.swapped else {
            replacement.stop {}
            return false
        }

        let startOutcome = PacketCoreRebuildResult()
        do {
            try replacement.start(
                configuration: recipe.configuration,
                snapshot: recipe.snapshot
            ) { startError in
                startOutcome.finish(startError == nil)
            }
        } catch {
            Self.runtimeLogger.error(
                "stage=networkRecovery rebuildCore startThrew error=\(String(reflecting: error).sanitizedForPublicDiagnosticLog, privacy: .public)"
            )
            replacement.stop {}
            return false
        }

        let started = startOutcome.wait(seconds: Self.rebuildWaitSeconds)
        if !started || uplinkLock.withLock({ providerStopping }) {
            Self.runtimeLogger.error(
                "stage=networkRecovery rebuildCore failed reason=\(reason, privacy: .public)"
            )
            replacement.stop {}
            return false
        }
        if let mitmConfigData = recipe.mitmConfigData {
            do {
                try replacement.setMITMConfig(mitmConfigData)
            } catch {
                Self.runtimeLogger.error(
                    "stage=networkRecovery restoreMITM failed error=\(String(reflecting: error).sanitizedForPublicDiagnosticLog, privacy: .public)"
                )
            }
        }
        Self.runtimeLogger.info(
            "stage=networkRecovery rebuildCore succeeded reason=\(reason, privacy: .public)"
        )
        return true
    }

    private func performNetworkRecovery(reason: String, attempt: Int) {
        guard !uplinkLock.withLock({ providerStopping || providerSleeping }) else { return }
        let coreAlive = currentCore().isBridgeRunning
        guard let interface = currentPhysicalUplink() else {
            resetLedgerLock.withLock {
                resetLedger.invalidate()
            }
            Self.runtimeLogger.info("stage=networkRecovery waitingForPhysicalUplink attempt=\(attempt, privacy: .public)")
            return
        }
        let index = UInt32(interface.index)
        let store = SCDynamicStoreCreate(nil, "AetherRoute recovery signature" as CFString, nil, nil)
        let signature = store.flatMap { PhysicalUplinkDetector.pathSignature(store: $0, uplink: interface) }

        let shouldRebuild = !coreAlive || resetLedgerLock.withLock {
            resetLedger.claimRebuildIfEligible(minimumFailedUplinkAttempts: Self.rebuildAttemptIndex)
        }
        if shouldRebuild {
            if rebuildCoreForRecovery(reason: reason) {
                let pendingWork = pathStateLock.withLock { () -> DispatchWorkItem? in
                    let work = pendingPathChangeWorkItem
                    pendingPathChangeWorkItem = nil
                    return work
                }
                pendingWork?.cancel()
                uplinkLock.withLock {
                    if let signature {
                        lastPathSignature = signature
                    }
                }
                resetLedgerLock.withLock {
                    resetLedger.resetCompleted(interfaceIndex: index, signature: signature)
                }
                return
            }
            if !currentCore().isBridgeRunning {
                return
            }
        }
        _ = resetLedgerLock.withLock {
            resetLedger.recordUplinkAttempt()
        }

        // Once an interface and IP signature was reset, retry the probe without destroying the
        // connections/DNS transports that are only just becoming usable, unless the physical uplink
        // signature changed or reset has not yet succeeded. For wake/appMessage on an unchanged
        // uplink, deduplicate within the cooldown window and otherwise probe health before forcing
        // a destructive reset.
        let resetAction = resetLedgerLock.withLock {
            resetLedger.resetAction(
                reason: reason,
                interfaceIndex: index,
                signature: signature
            )
        }
        switch resetAction {
        case let .skip(cause):
            if attempt == 0 {
                Self.runtimeLogger.info(
                    "stage=networkRecovery coreReset skipped reason=\(reason, privacy: .public) interface=\(interface.name, privacy: .public) index=\(index, privacy: .public) cause=\(cause.rawValue, privacy: .public)"
                )
            }
            return
        case .probeFirst:
            if wakePreResetPathIsHealthy() {
                resetLedgerLock.withLock {
                    resetLedger.recordHealthyProbe()
                }
                if attempt == 0 {
                    Self.runtimeLogger.info(
                        "stage=networkRecovery coreReset skipped reason=\(reason, privacy: .public) interface=\(interface.name, privacy: .public) index=\(index, privacy: .public) cause=unchangedUplink"
                    )
                }
                return
            }
        case .reset:
            break
        }
        resetLedgerLock.withLock {
            resetLedger.invalidate()
        }
        Self.runtimeLogger.info(
            "stage=networkRecovery begin reason=\(reason, privacy: .public) attempt=\(attempt, privacy: .public) interface=\(interface.name, privacy: .public) index=\(index, privacy: .public) signature=\(signature ?? "unknown", privacy: .public)"
        )
        do {
            try currentCore().resetNetworkState(interfaceIndex: index)
            resetLedgerLock.withLock {
                resetLedger.resetCompleted(interfaceIndex: index, signature: signature)
            }
            Self.runtimeLogger.info("stage=networkRecovery coreReset success")
        } catch {
            Self.runtimeLogger.error(
                "stage=networkRecovery coreReset failed reason=\(reason, privacy: .public) error=\(String(reflecting: error), privacy: .public)"
            )
        }
        // Physical egress changes do not change our utun addresses, routes or
        // DNS server. Keep installed settings intact throughout recovery.
    }

    /// Fast, non-fallback pre-reset wake probe.
    ///
    /// Probes only the single primary URL for the active routing mode's target
    /// group (`GLOBAL` without `DIRECT` fallback in `.rule`/`.global`, `DIRECT`
    /// in `.direct`) with a 1.5s timeout so stale proxy/QUIC pools are never
    /// masked by `DIRECT` and a blackholed link fails fast into a core reset.
    private func wakePreResetPathIsHealthy() -> Bool {
        let activeCore = currentCore()
        guard !uplinkLock.withLock({ sleepState.suppressesRecovery }),
              activeCore.isBridgeRunning,
              let uplink = currentPhysicalUplink() else { return false }
        let store = SCDynamicStoreCreate(nil, "AetherRoute wake health signature" as CFString, nil, nil)
        let signature = store.flatMap { PhysicalUplinkDetector.pathSignature(store: $0, uplink: uplink) }
        let needsReset = resetLedgerLock.withLock {
            resetLedger.needsReset(interfaceIndex: UInt32(uplink.index), signature: signature)
        }
        guard !needsReset else {
            return false
        }
        let routingMode = uplinkLock.withLock { recoveryRoutingMode }
        let healthy = NetworkRecoveryHealthPolicy.isWakePreResetReachable(
            routingMode: routingMode
        ) { group, url in
            let state = try activeCore.testActiveProxyLatency(
                group: group,
                url: url,
                timeoutMilliseconds: NetworkRecoveryHealthPolicy.wakePreResetProbeTimeoutMilliseconds
            )
            return state.results.contains { $0.delayMilliseconds != nil }
        }
        Self.runtimeLogger.info("stage=wakePreResetHealthProbe healthy=\(healthy, privacy: .public)")
        return healthy
    }

    /// Probes the currently selected route end to end.
    ///
    /// The provider's own sockets bypass the tunnel, so it cannot test the
    /// tunnel by making a request itself. Asking the core to URL-test the live
    /// route exercises the real outbound path — interface binding, DNS and the
    /// proxy connection — which is exactly the state a sleep invalidates.
    private func dataPathIsHealthy() -> Bool {
        let activeCore = currentCore()
        guard !uplinkLock.withLock({ sleepState.suppressesRecovery }),
              activeCore.isBridgeRunning,
              let uplink = currentPhysicalUplink() else { return false }
        let store = SCDynamicStoreCreate(nil, "AetherRoute health signature" as CFString, nil, nil)
        let signature = store.flatMap { PhysicalUplinkDetector.pathSignature(store: $0, uplink: uplink) }
        let needsReset = resetLedgerLock.withLock {
            resetLedger.needsReset(interfaceIndex: UInt32(uplink.index), signature: signature)
        }
        guard !needsReset else {
            return false
        }
        // Received bytes are no evidence: flows that bypass the engine's
        // outbound path count too. Only a probe through the engine is.
        let healthy = NetworkRecoveryHealthPolicy.isReachable(
            groups: NetworkRecoveryHealthPolicy.probeGroups(
                routingMode: uplinkLock.withLock { recoveryRoutingMode }
            )
        ) { group, url in
            let state = try activeCore.testActiveProxyLatency(
                group: group,
                url: url,
                timeoutMilliseconds: Self.healthProbeTimeoutMilliseconds
            )
            return state.results.contains { $0.delayMilliseconds != nil }
        }
        Self.runtimeLogger.info("stage=recoveryHealthProbe healthy=\(healthy, privacy: .public)")
        return healthy
    }

    private static func logRecovery(_ event: NetworkRecoveryCoordinator.Event) {
        switch event {
        case let .started(reason):
            runtimeLogger.info(
                "stage=recoveryRun started reason=\(reason, privacy: .public)"
            )
            diagnosticLog.aggregate("stage=recoveryRun started reason=\(reason)")
        case let .coalesced(reason):
            runtimeLogger.info(
                "stage=recoveryRun coalesced reason=\(reason, privacy: .public)"
            )
        case let .attemptFailed(reason, attempt):
            runtimeLogger.info(
                "stage=recoveryRun attemptFailed reason=\(reason, privacy: .public) attempt=\(attempt, privacy: .public)"
            )
            diagnosticLog.aggregate("stage=recoveryRun attemptFailed reason=\(reason) attempt=\(attempt)")
        case let .recovered(reason, attempt):
            runtimeLogger.info(
                "stage=recoveryRun recovered reason=\(reason, privacy: .public) attempt=\(attempt, privacy: .public)"
            )
            diagnosticLog.aggregate("stage=recoveryRun recovered reason=\(reason) attempt=\(attempt)")
        case let .exhausted(reason, attempts):
            runtimeLogger.error(
                "stage=recoveryRun exhausted reason=\(reason, privacy: .public) attempts=\(attempts, privacy: .public)"
            )
            diagnosticLog.failure("stage=recoveryRun exhausted reason=\(reason) attempts=\(attempts)")
        case let .cancelled(reason):
            runtimeLogger.info(
                "stage=recoveryRun cancelled reason=\(reason, privacy: .public)"
            )
        }
    }

    private func applyRoutingMode(
        _ mode: RoutingMode
    ) throws -> ProxySelectionProviderResponse {
        try currentCore().setRoutingMode(mode)
        uplinkLock.withLock { recoveryRoutingMode = mode }
        recipeLock.withLock { activeRecipe?.configuration.mode = mode }
        return .routingMode(mode)
    }

    private func applySelection(
        group: String,
        member: String
    ) throws -> ProxySelectionState {
        let state = try currentCore().selectProxy(group: group, member: member)
        recipeLock.withLock {
            guard let recipe = activeRecipe else { return }
            var selections = recipe.snapshot.proxySelections
            selections[group] = member
            if let updatedSnapshot = try? ProviderLaunchSnapshot(
                profileYAML: recipe.snapshot.profileYAML,
                routingMode: recipe.configuration.mode,
                bypassPolicy: recipe.snapshot.bypassPolicy,
                dnsPolicy: recipe.snapshot.dnsPolicy,
                proxySelections: selections,
                routingResources: recipe.snapshot.routingResources,
                fakeIPCacheKey: recipe.snapshot.fakeIPCacheKey,
                diagnosticLogLevel: recipe.snapshot.diagnosticLogLevel,
                controlledListeners: recipe.snapshot.controlledListeners
            ) {
                activeRecipe = TunnelRecipe(
                    configuration: recipe.configuration,
                    snapshot: updatedSnapshot,
                    mitmConfigData: recipe.mitmConfigData
                )
            }
        }
        return state
    }

    private func handleStageRoutingResourceChunk(
        _ chunk: RoutingResourceTransferChunk
    ) throws -> ProxySelectionProviderResponse {
        try resourceChunkReceiver.receive(chunk)
        return .routingResourceChunkStaged
    }

    /// Applies the level now and keeps it for later profile reloads, which
    /// rebuild the launch snapshot.
    private func applyDiagnosticLogLevel(
        _ level: DiagnosticLogLevel
    ) -> ProxySelectionProviderResponse {
        DiagnosticLogCenter.current.applyLevelOverride(level)
        uplinkLock.withLock { launchDiagnosticLogLevel = level }
        Self.runtimeLogger.info(
            "stage=appMessage setDiagnosticLogLevel level=\(level.rawValue, privacy: .public)"
        )
        return .diagnosticLogLevelApplied
    }

    private func cachedProfileSummary(for yaml: String) -> ProfileConfigurationSummary {
        let digest = ProxySelectionStore.profileDigest(yaml: yaml)
        if let existing = recipeLock.withLock({ cachedSummary }), existing.digest == digest {
            return existing.summary
        }
        let inspected = ProfileConfigurationInspector.inspect(yaml: yaml)
        recipeLock.withLock {
            cachedSummary = (digest: digest, summary: inspected)
        }
        return inspected
    }

    private func handleTraceRoute(
        _ request: RouteTraceRequest,
        core: any CoreBridge
    ) throws -> ProxySelectionProviderResponse {
        let snapshot = recipeLock.withLock { activeRecipe?.snapshot }
        let mode = uplinkLock.withLock { recoveryRoutingMode }
        let profileYAML = snapshot?.profileYAML
        let summary = profileYAML.map { cachedProfileSummary(for: $0) }
        var liveSelections = snapshot?.proxySelections ?? [:]
        if let summary {
            for group in summary.proxyGroups {
                if let groupSnapshot = try? core.selectorSnapshot(group: group.name),
                   let selected = groupSnapshot.selectedMember,
                   !selected.isEmpty {
                    liveSelections[group.name] = selected
                }
            }
        }
        let customRules = (try? CustomRuleStore.applicationGroup().load()) ?? []
        let result = RouteSimulationInspector.evaluate(
            request: request,
            routingMode: mode,
            profileYAML: profileYAML,
            summary: summary,
            proxySelections: liveSelections,
            customRules: customRules,
            customHosts: request.customHosts,
            geoSiteData: snapshot?.routingResources[.geoSite],
            countryMMDBData: snapshot?.routingResources[.countryMMDB],
            asnMMDBData: snapshot?.routingResources[.asnMMDB],
            resolvedAddresses: request.resolvedAddresses,
            source: .liveProvider
        )
        return .traceRoute(result)
    }

    private func handleResetNetwork() throws -> ProxySelectionProviderResponse {
        let transition = uplinkLock.withLock { () -> ProviderSleepState.WakeTransition in
            let transition = sleepState.wakeForResetNetwork()
            if transition.shouldTriggerRecovery {
                // The host asks for this on wake or path change, and `NEProvider.wake()` is not
                // guaranteed to arrive — on a live host it never did across an entire
                // session. Clear any stale sleep state atomically and route through the
                // coordinator so the app's single request still gets the full converging
                // retry loop instead of one attempt.
                recovery.trigger(reason: "appMessage", supersedes: true)
            }
            return transition
        }
        guard transition.shouldTriggerRecovery else {
            Self.runtimeLogger.info("stage=appMessage resetNetwork rejected providerStopping=true")
            return .failure(.unavailable)
        }
        Self.runtimeLogger.info(
            "stage=appMessage resetNetwork requested clearedSleepState=\(transition.clearedSleepState, privacy: .public)"
        )
        return .networkReset
    }

    private static func isUnrecoverableLifecycleError(_ error: Error) -> Bool {
        guard let tunnelError = error as? PacketTunnelError else { return false }
        switch tunnelError {
        case .lifecycleBusy, .engineHandoffTimedOut:
            return true
        default:
            return false
        }
    }

    private struct PreparedReloadState {
        let snapshot: ProviderLaunchSnapshot
        let configuration: TunnelConfiguration
        let settingsPlan: PacketTunnelNetworkSettingsPlan
        let previousRecipe: TunnelRecipe?
        let mitmConfigData: Data?
    }

    private func prepareReloadState(
        payloadData: Data
    ) throws -> PreparedReloadState {
        let store = try ActiveProfileStore.applicationGroup()
        let (fakeIPCacheKey, diagnosticLogLevel) = self.uplinkLock.withLock {
            (self.launchFakeIPCacheKey, self.launchDiagnosticLogLevel)
        }
        let previousRecipe = self.recipeLock.withLock { self.activeRecipe }
        let preservedListeners = previousRecipe?.snapshot.controlledListeners
            ?? previousRecipe?.configuration.controlledListeners
        let snapshot: ProviderLaunchSnapshot
        if !payloadData.isEmpty {
            let reloadPayload = try ReloadProfilePayloadCodec.decode(payloadData)
            let effectiveDiagnosticLevel = reloadPayload.diagnosticLogLevel ?? diagnosticLogLevel
            if reloadPayload.diagnosticLogLevel != nil {
                DiagnosticLogCenter.current.applyLevelOverride(effectiveDiagnosticLevel)
                self.uplinkLock.withLock { self.launchDiagnosticLogLevel = effectiveDiagnosticLevel }
            }
            let resourceStore = RoutingResourceStore(
                applicationSupportDirectory: store.directoryURL
            )
            let resources = try resourceStore.resolveReloadResourceSnapshot(
                for: reloadPayload.profileYAML,
                inlineResources: reloadPayload.routingResources
            )
            snapshot = try ProviderLaunchSnapshot(
                profileYAML: reloadPayload.profileYAML,
                routingMode: reloadPayload.routingMode,
                bypassPolicy: reloadPayload.bypassPolicy,
                dnsPolicy: reloadPayload.dnsPolicy,
                proxySelections: reloadPayload.proxySelections,
                routingResources: resources,
                fakeIPCacheKey: fakeIPCacheKey,
                diagnosticLogLevel: effectiveDiagnosticLevel,
                controlledListeners: preservedListeners
            )
        } else {
            let activeProfile = try store.loadValidated()
            let provider = self.protocolConfiguration as? NETunnelProviderProtocol
            let routingMode = (try? TunnelProviderConfigurationCodec.routingMode(
                from: provider?.providerConfiguration
            )) ?? self.uplinkLock.withLock({ self.recoveryRoutingMode })
            let resourceStore = RoutingResourceStore(applicationSupportDirectory: store.directoryURL)
            let resources = try resourceStore.resolveReloadResourceSnapshot(
                for: activeProfile.runtimeYAML
            )
            let persistedSelections = (try? ProxySelectionStore.applicationGroup()
                .selections(forProfileYAML: activeProfile.runtimeYAML))
                ?? previousRecipe?.snapshot.proxySelections
                ?? [:]
            snapshot = try ProviderLaunchSnapshot(
                profileYAML: activeProfile.runtimeYAML,
                routingMode: routingMode,
                bypassPolicy: (try? BypassPolicyStore.applicationGroup().load())
                    ?? previousRecipe?.snapshot.bypassPolicy
                    ?? .empty,
                dnsPolicy: previousRecipe?.snapshot.dnsPolicy ?? .inherited,
                proxySelections: persistedSelections,
                routingResources: resources,
                fakeIPCacheKey: fakeIPCacheKey,
                diagnosticLogLevel: diagnosticLogLevel,
                controlledListeners: preservedListeners
            )
        }

        let provider = self.protocolConfiguration as? NETunnelProviderProtocol
        let routingMode = snapshot.routingMode
        let localProxy = (try? TunnelProviderConfigurationCodec.localProxySettings(
            from: provider?.providerConfiguration
        )) ?? previousRecipe?.configuration.localProxy ?? LocalProxySettings()
        let enableIPv6 = ProfileConfigurationInspector
            .inspect(yaml: snapshot.profileYAML)
            .allowsIPv6
        let configuration = try TunnelConfiguration(
            mode: routingMode,
            enableIPv6: enableIPv6,
            localProxy: localProxy,
            controlledListeners: snapshot.controlledListeners ?? previousRecipe?.configuration.controlledListeners ?? []
        ).validated()
        let bypassPlan = try BypassNetworkSettingsPlan(
            policy: snapshot.bypassPolicy
        )
        let settingsPlan = PacketTunnelNetworkSettingsPlan(
            configuration: configuration,
            bypassPlan: bypassPlan
        )
        return PreparedReloadState(
            snapshot: snapshot,
            configuration: configuration,
            settingsPlan: settingsPlan,
            previousRecipe: previousRecipe,
            mitmConfigData: previousRecipe?.mitmConfigData
        )
    }

    private func handleHotReloadRules(
        payloadData: Data,
        reloadOutbounds: Bool,
        outerCompletion: @escaping @Sendable (ProxySelectionProviderResponse) -> Void
    ) {
        reloadGate.enqueue { [weak self] finishReload in
            let completion: @Sendable (ProxySelectionProviderResponse) -> Void = { response in
                finishReload()
                outerCompletion(response)
            }
            guard let self else {
                completion(.failure(.unavailable))
                return
            }
            self.reloadWorkerQueue.async { [weak self] in
                guard let self else {
                    completion(.failure(.unavailable))
                    return
                }
                Self.runtimeLogger.info(
                    "stage=handleHotReloadRules requested bytes=\(payloadData.count, privacy: .public) reloadOutbounds=\(reloadOutbounds, privacy: .public)"
                )
                guard !self.uplinkLock.withLock({ self.providerStopping }) else {
                    completion(.failure(.unavailable))
                    return
                }
                do {
                    let prepared = try self.prepareReloadState(payloadData: payloadData)
                    if let previousConfig = prepared.previousRecipe?.configuration,
                       previousConfig.localProxy != prepared.configuration.localProxy {
                        Self.runtimeLogger.info("stage=handleHotReloadRules localProxyChanged fallingBackToFullReload")
                        self.performFullCoreReload(state: prepared, completion: completion)
                        return
                    }
                    try self.currentCore().reloadRules(
                        configuration: prepared.configuration,
                        snapshot: prepared.snapshot,
                        reloadOutbounds: reloadOutbounds
                    )
                    let previousSettingsPlan: PacketTunnelNetworkSettingsPlan? = prepared.previousRecipe.flatMap { recipe in
                        guard let previousBypass = try? BypassNetworkSettingsPlan(policy: recipe.snapshot.bypassPolicy) else {
                            return nil
                        }
                        return PacketTunnelNetworkSettingsPlan(
                            configuration: recipe.configuration,
                            bypassPlan: previousBypass
                        )
                    }
                    let commitRecipe: @Sendable () -> Void = {
                        self.recipeLock.withLock {
                            let latestMITM = self.activeRecipe?.mitmConfigData ?? prepared.mitmConfigData
                            self.activeRecipe = TunnelRecipe(
                                configuration: prepared.configuration,
                                snapshot: prepared.snapshot,
                                mitmConfigData: latestMITM
                            )
                        }
                        self.uplinkLock.withLock {
                            self.recoveryRoutingMode = prepared.configuration.mode
                        }
                    }
                    if previousSettingsPlan == prepared.settingsPlan {
                        commitRecipe()
                        Self.runtimeLogger.info("stage=handleHotReloadRules success skippedNetworkSettings=true")
                        completion(.profileReloaded)
                        return
                    }
                    Self.runtimeLogger.info("stage=handleHotReloadRules updatingNetworkSettings")
                    let settings = self.makeNetworkSettings(prepared.settingsPlan)
                    self.setTunnelNetworkSettings(settings) { [weak self] settingsError in
                        guard let self else {
                            completion(.failure(.unavailable))
                            return
                        }
                        if self.uplinkLock.withLock({ self.providerStopping }) {
                            completion(.failure(.unavailable))
                            return
                        }
                        if let settingsError {
                            Self.runtimeLogger.error(
                                "stage=handleHotReloadRules setSettingsFailed error=\(String(reflecting: settingsError), privacy: .public)"
                            )
                            if let previousRecipe = prepared.previousRecipe {
                                try? self.currentCore().reloadRules(
                                    configuration: previousRecipe.configuration,
                                    snapshot: previousRecipe.snapshot,
                                    reloadOutbounds: reloadOutbounds
                                )
                            }
                            self.diagnostics.record(.networkSettingsFailure)
                            completion(.failure(.internalFailure))
                            return
                        }
                        commitRecipe()
                        Self.runtimeLogger.info("stage=handleHotReloadRules success skippedNetworkSettings=false")
                        completion(.profileReloaded)
                    }
                } catch is ProxySelectionProviderMessageError {
                    self.diagnostics.record(.invalidControlRequest)
                    completion(.failure(.invalidRequest))
                } catch PacketTunnelSelectorError.unavailable {
                    completion(.failure(.unavailable))
                } catch PacketTunnelSelectorError.rejected {
                    completion(.failure(.rejected))
                } catch {
                    Self.runtimeLogger.error(
                        "stage=handleHotReloadRules failed error=\(String(reflecting: error), privacy: .public)"
                    )
                    self.diagnostics.record(.internalControlFailure)
                    completion(.failure(.internalFailure))
                }
            }
        }
    }

    private func handleReloadProfile(
        payloadData: Data,
        outerCompletion: @escaping @Sendable (ProxySelectionProviderResponse) -> Void
    ) {
        reloadGate.enqueue { [weak self] finishReload in
            let completion: @Sendable (ProxySelectionProviderResponse) -> Void = { response in
                finishReload()
                outerCompletion(response)
            }
            guard let self else {
                completion(.failure(.unavailable))
                return
            }
            self.reloadWorkerQueue.async { [weak self] in
                guard let self else {
                    completion(.failure(.unavailable))
                    return
                }
                Self.runtimeLogger.info("stage=handleReloadProfile requested bytes=\(payloadData.count, privacy: .public)")
                guard !self.uplinkLock.withLock({ self.providerStopping }) else {
                    Self.runtimeLogger.error("stage=handleReloadProfile rejected providerStopping")
                    completion(.failure(.unavailable))
                    return
                }

                do {
                    let prepared = try self.prepareReloadState(payloadData: payloadData)
                    self.performFullCoreReload(state: prepared, completion: completion)
                } catch is ProxySelectionProviderMessageError {
                    self.diagnostics.record(.invalidControlRequest)
                    completion(.failure(.invalidRequest))
                } catch {
                    Self.runtimeLogger.error(
                        "stage=handleReloadProfile failed error=\(String(reflecting: error), privacy: .public)"
                    )
                    self.diagnostics.record(.internalControlFailure)
                    completion(.failure(.internalFailure))
                }
            }
        }
    }

    private func performFullCoreReload(
        state prepared: PreparedReloadState,
        completion: @escaping @Sendable (ProxySelectionProviderResponse) -> Void
    ) {
        let snapshot = prepared.snapshot
        let configuration = prepared.configuration
        let settingsPlan = prepared.settingsPlan
        let previousRecipe = prepared.previousRecipe
        let routingMode = configuration.mode

        guard !self.uplinkLock.withLock({ self.providerStopping }) else {
            completion(.failure(.unavailable))
            return
        }
        Self.runtimeLogger.info("stage=handleReloadProfile stopping current core")
        let oldCore = self.currentCore()
        oldCore.stop { [weak self] in
            guard let self else {
                completion(.failure(.unavailable))
                return
            }
            self.reloadWorkerQueue.async { [weak self] in
                guard let self else {
                    completion(.failure(.unavailable))
                    return
                }
                guard !self.uplinkLock.withLock({ self.providerStopping }) else {
                    completion(.failure(.unavailable))
                    return
                }
                Self.runtimeLogger.info("stage=handleReloadProfile starting replacement core")
                let newCore = self.makeCoreBridge()
                let swapResult = self.swapCoreIfNotStopping(with: newCore)
                guard swapResult.swapped else {
                    newCore.stop { completion(.failure(.unavailable)) }
                    return
                }
                do {
                    try newCore.start(
                        configuration: configuration,
                        snapshot: snapshot
                    ) { [weak self] coreError in
                        guard let self else {
                            newCore.stop { completion(.failure(.unavailable)) }
                            return
                        }
                        if self.uplinkLock.withLock({ self.providerStopping }) {
                            newCore.stop { completion(.failure(.unavailable)) }
                            return
                        }
                        if let coreError {
                            Self.runtimeLogger.error(
                                "stage=handleReloadProfile coreStartFailed error=\(String(reflecting: coreError).sanitizedForPublicDiagnosticLog, privacy: .public)"
                            )
                            let nsError = coreError as NSError
                            Self.diagnosticLog.failure(
                                "stage=handleReloadProfile failed domain=\(nsError.domain) code=\(nsError.code)"
                            )
                            self.diagnostics.record(.startupFailure)
                            if Self.isUnrecoverableLifecycleError(coreError) {
                                completion(.failure(.unavailable))
                                self.cancelTunnelWithError(coreError)
                                return
                            }
                            newCore.stop { [weak self] in
                                guard let self else {
                                    completion(.failure(.unavailable))
                                    return
                                }
                                self.reloadWorkerQueue.async { [weak self] in
                                    self?.rollbackReloadedCore(
                                        to: previousRecipe,
                                        triggerError: coreError,
                                        completion: completion
                                    ) ?? completion(.failure(.unavailable))
                                }
                            }
                            return
                        }

                        Self.runtimeLogger.info("stage=handleReloadProfile updating network settings")
                        let settings = self.makeNetworkSettings(settingsPlan)
                        self.setTunnelNetworkSettings(settings) { [weak self] settingsError in
                            guard let self else {
                                newCore.stop { completion(.failure(.unavailable)) }
                                return
                            }
                            if self.uplinkLock.withLock({ self.providerStopping }) {
                                newCore.stop { completion(.failure(.unavailable)) }
                                return
                            }
                            if let settingsError {
                                Self.runtimeLogger.error(
                                    "stage=handleReloadProfile setSettingsFailed error=\(String(reflecting: settingsError), privacy: .public)"
                                )
                                self.diagnostics.record(.networkSettingsFailure)
                                newCore.stop { [weak self] in
                                    guard let self else {
                                        completion(.failure(.unavailable))
                                        return
                                    }
                                    self.reloadWorkerQueue.async { [weak self] in
                                        self?.rollbackReloadedCore(
                                            to: previousRecipe,
                                            triggerError: settingsError,
                                            completion: completion
                                        ) ?? completion(.failure(.unavailable))
                                    }
                                }
                                return
                            }
                            let mitmToRestore = self.recipeLock.withLock {
                                self.activeRecipe?.mitmConfigData ?? prepared.mitmConfigData
                            }
                            if let mitmToRestore {
                                do {
                                    try newCore.setMITMConfig(mitmToRestore)
                                } catch {
                                    Self.runtimeLogger.error(
                                        "stage=handleReloadProfile restoreMITM failed error=\(String(reflecting: error).sanitizedForPublicDiagnosticLog, privacy: .public)"
                                    )
                                }
                            }
                            self.recipeLock.withLock {
                                self.activeRecipe = TunnelRecipe(
                                    configuration: configuration,
                                    snapshot: snapshot,
                                    mitmConfigData: mitmToRestore
                                )
                            }
                            self.uplinkLock.withLock {
                                self.recoveryRoutingMode = routingMode
                            }
                            Self.runtimeLogger.info("stage=handleReloadProfile success")
                            Self.diagnosticLog.aggregate("stage=handleReloadProfile success")
                            completion(.profileReloaded)
                        }
                    }
                } catch {
                    Self.runtimeLogger.error(
                        "stage=handleReloadProfile newCoreStartException error=\(String(reflecting: error).sanitizedForPublicDiagnosticLog, privacy: .public)"
                    )
                    self.diagnostics.record(.startupFailure)
                    if Self.isUnrecoverableLifecycleError(error) {
                        newCore.stop { [weak self] in
                            completion(.failure(.unavailable))
                            self?.cancelTunnelWithError(error)
                        }
                        return
                    }
                    newCore.stop { [weak self] in
                        guard let self else {
                            completion(.failure(.unavailable))
                            return
                        }
                        self.reloadWorkerQueue.async { [weak self] in
                            self?.rollbackReloadedCore(
                                to: previousRecipe,
                                triggerError: error,
                                completion: completion
                            ) ?? completion(.failure(.unavailable))
                        }
                    }
                }
            }
        }
    }

    private func rollbackReloadedCore(
        to previousRecipe: TunnelRecipe?,
        triggerError: Error,
        completion: @escaping @Sendable (ProxySelectionProviderResponse) -> Void
    ) {
        guard !uplinkLock.withLock({ providerStopping }) else {
            completion(.failure(.unavailable))
            return
        }
        guard let previousRecipe else {
            Self.runtimeLogger.error("stage=handleReloadProfile rollbackFailed reason=missingPreviousRecipe")
            completion(.failure(.internalFailure))
            cancelTunnelWithError(triggerError)
            return
        }
        Self.runtimeLogger.info("stage=handleReloadProfile rollingBackToPreviousRecipe")
        let rollbackCore = makeCoreBridge()
        let swapResult = swapCoreIfNotStopping(with: rollbackCore)
        guard swapResult.swapped else {
            rollbackCore.stop { completion(.failure(.unavailable)) }
            return
        }
        do {
            try rollbackCore.start(
                configuration: previousRecipe.configuration,
                snapshot: previousRecipe.snapshot
            ) { [weak self] rollbackError in
                guard let self, !self.uplinkLock.withLock({ self.providerStopping }) else {
                    rollbackCore.stop { completion(.failure(.unavailable)) }
                    return
                }
                if let rollbackError {
                    Self.runtimeLogger.error(
                        "stage=handleReloadProfile rollbackCoreStartFailed error=\(String(reflecting: rollbackError).sanitizedForPublicDiagnosticLog, privacy: .public)"
                    )
                    completion(.failure(.internalFailure))
                    self.cancelTunnelWithError(rollbackError)
                    return
                }
                let rollbackSettingsPlan: PacketTunnelNetworkSettingsPlan
                do {
                    let bypassPlan = try BypassNetworkSettingsPlan(
                        policy: previousRecipe.snapshot.bypassPolicy
                    )
                    rollbackSettingsPlan = PacketTunnelNetworkSettingsPlan(
                        configuration: previousRecipe.configuration,
                        bypassPlan: bypassPlan
                    )
                } catch {
                    Self.runtimeLogger.error(
                        "stage=handleReloadProfile rollbackSettingsPlanFailed error=\(String(reflecting: error), privacy: .public)"
                    )
                    rollbackCore.stop { [weak self] in
                        completion(.failure(.internalFailure))
                        self?.cancelTunnelWithError(error)
                    }
                    return
                }
                let rollbackSettings = self.makeNetworkSettings(rollbackSettingsPlan)
                self.setTunnelNetworkSettings(rollbackSettings) { [weak self] rollbackSettingsError in
                    guard let self else {
                        completion(.failure(.unavailable))
                        return
                    }
                    if let rollbackSettingsError {
                        Self.runtimeLogger.error(
                            "stage=handleReloadProfile rollbackSettingsFailed error=\(String(reflecting: rollbackSettingsError), privacy: .public)"
                        )
                        rollbackCore.stop { [weak self] in
                            completion(.failure(.internalFailure))
                            self?.cancelTunnelWithError(rollbackSettingsError)
                        }
                        return
                    }
                    if let previousMITM = previousRecipe.mitmConfigData {
                        _ = try? rollbackCore.setMITMConfig(previousMITM)
                    }
                    self.recipeLock.withLock {
                        self.activeRecipe = previousRecipe
                    }
                    self.uplinkLock.withLock {
                        self.recoveryRoutingMode = previousRecipe.configuration.mode
                    }
                    Self.runtimeLogger.info("stage=handleReloadProfile rollbackSucceeded")
                    completion(.failure(.internalFailure))
                }
            }
        } catch {
            Self.runtimeLogger.error(
                "stage=handleReloadProfile rollbackStartException error=\(String(reflecting: error), privacy: .public)"
            )
            rollbackCore.stop { [weak self] in
                completion(.failure(.internalFailure))
                self?.cancelTunnelWithError(error)
            }
        }
    }

    private func makeNetworkSettings(
        _ plan: PacketTunnelNetworkSettingsPlan
    ) -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(
            tunnelRemoteAddress: plan.tunnelRemoteAddress
        )
        settings.mtu = NSNumber(value: plan.mtu)

        let ipv4 = NEIPv4Settings(
            addresses: plan.ipv4.addresses,
            subnetMasks: plan.ipv4.subnetMasks
        )
        ipv4.includedRoutes = plan.ipv4.includedRoutes.map {
            NEIPv4Route(
                destinationAddress: $0.destinationAddress,
                subnetMask: $0.subnetMask
            )
        }
        ipv4.excludedRoutes = plan.ipv4.excludedRoutes
            .filter { !PacketTunnelNetworkSettingsPlan.isVirtualOverlayRoute(destinationAddress: $0.destinationAddress) }
            .map {
                NEIPv4Route(
                    destinationAddress: $0.destinationAddress,
                    subnetMask: $0.subnetMask
                )
            }
        settings.ipv4Settings = ipv4

        // Leaving `ipv6Settings` nil keeps the system's own IPv6 routing in
        // place. An IPv4-only profile that still claimed `::/0` would strand
        // every IPv6 flow the system prefers.
        if let plannedIPv6 = plan.ipv6 {
            let ipv6 = NEIPv6Settings(
                addresses: plannedIPv6.addresses,
                networkPrefixLengths: plannedIPv6.prefixLengths.map(NSNumber.init)
            )
            ipv6.includedRoutes = plannedIPv6.includedRoutes.map {
                NEIPv6Route(
                    destinationAddress: $0.destinationAddress,
                    networkPrefixLength: NSNumber(value: $0.prefixLength)
                )
            }
            ipv6.excludedRoutes = plannedIPv6.excludedRoutes
                .filter { !PacketTunnelNetworkSettingsPlan.isVirtualOverlayRoute(destinationAddress: $0.destinationAddress) }
                .map {
                    NEIPv6Route(
                        destinationAddress: $0.destinationAddress,
                        networkPrefixLength: NSNumber(value: $0.prefixLength)
                    )
                }
            settings.ipv6Settings = ipv6
        }

        let dns = NEDNSSettings(servers: plan.dns.servers)
        dns.matchDomains = plan.dns.matchDomains
        settings.dnsSettings = dns

        return settings
    }

    private static func messageKind(
        _ request: ProxySelectionProviderRequest
    ) -> String {
        switch request {
        case .snapshot: "snapshot"
        case .select: "select"
        case .latency: "latency"
        case .activeLatency: "activeLatency"
        case .telemetry: "telemetry"
        case .diagnostics: "diagnostics"
        case .setRoutingMode: "setRoutingMode"
        case .resetNetwork: "resetNetwork"
        case .reloadProfile: "reloadProfile"
        case .hotReloadRules: "hotReloadRules"
        case .closeConnections: "closeConnections"
        case .recentLog: "recentLog"
        case .setDiagnosticLogLevel: "setDiagnosticLogLevel"
        case .traceRoute: "traceRoute"
        case .stageRoutingResourceChunk: "stageRoutingResourceChunk"
        case .installedRoutingResourceDigests: "installedRoutingResourceDigests"
        case .setMITMConfig: "setMITMConfig"
        case .httpCaptures: "httpCaptures"
        case .dnsQueries: "dnsQueries"
        case .mitmNotifications: "mitmNotifications"
        case .flushDNSCache: "flushDNSCache"
        }
    }

    private static func failure(
        for error: PacketTunnelSelectorError
    ) -> ProxySelectionProviderFailure {
        switch error {
        case .invalidName:
            .invalidRequest
        // A timeout means the engine is still busy with the previous call, so
        // the answer the host wanted does not exist yet — the same thing, from
        // the host's side, as the engine not being ready.
        case .unavailable, .timedOut:
            .unavailable
        case .rejected, .selectionNotApplied:
            .rejected
        case .busy, .responseTooLarge, .invalidSnapshot, .invalidLatency:
            .responseTooLarge
        case .internalFailure:
            .internalFailure
        }
    }

    deinit {
        stopPathMonitoring()
        let shouldStopCore = uplinkLock.withLock { () -> Bool in
            guard !sleepState.isStopping else { return false }
            sleepState.markStopping()
            recovery.cancel(reason: "deinit")
            return true
        }
        if shouldStopCore {
            currentCore().stop {}
        }
    }
}

private final class TunnelStartCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: ((Error?) -> Void)?

    init(_ handler: @escaping (Error?) -> Void) {
        self.handler = handler
    }

    func call(_ error: Error?) {
        let handler = lock.withLock { () -> ((Error?) -> Void)? in
            defer { self.handler = nil }
            return self.handler
        }
        handler?(error)
    }
}

private final class PacketCoreRebuildResult: @unchecked Sendable {
    private let lock = NSLock()
    private let signal = DispatchSemaphore(value: 0)
    private var completed = false
    private var succeeded = false

    func finish(_ succeeded: Bool) {
        let shouldSignal = lock.withLock { () -> Bool in
            guard !completed else { return false }
            completed = true
            self.succeeded = succeeded
            return true
        }
        if shouldSignal {
            signal.signal()
        }
    }

    func wait(seconds: TimeInterval) -> Bool {
        guard signal.wait(timeout: .now() + seconds) == .success else {
            return false
        }
        return lock.withLock { succeeded }
    }
}

/// `stopTunnel`'s handler must fire exactly once: calling it twice traps inside
/// the framework, and never calling it leaves the tunnel's routes installed.
private final class TunnelStopCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (() -> Void)?

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    func call() {
        let handler = lock.withLock { () -> (() -> Void)? in
            defer { self.handler = nil }
            return self.handler
        }
        handler?()
    }
}

private final class PacketProviderMessageCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: ((Data?) -> Void)?

    init(_ handler: @escaping (Data?) -> Void) {
        self.handler = handler
    }

    func call(_ data: Data?) {
        let handler = lock.withLock { () -> ((Data?) -> Void)? in
            defer { self.handler = nil }
            return self.handler
        }
        handler?(data)
    }
}

private extension NSLock {
    func withLock<Value>(_ operation: () -> Value) -> Value {
        lock()
        defer { unlock() }
        return operation()
    }
}
