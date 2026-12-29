import AetherRouteKit
import Foundation
@preconcurrency import NetworkExtension
import OSLog

private enum TransparentLifecycleLog {
    static let logger = AppLog.logger(category: AppLog.Category.proxyRuntime)
}

/// The narrow engine surface owned by one transparent-proxy provider runtime.
/// The production conformance lives in AetherRouteFlowCoreBridge; tests use an
/// in-memory engine and never load or start a Network Extension.
public protocol TransparentProxyFlowEngine: AnyObject, Sendable {
    /// `sourceApp` is the flow's originating app, reported back in telemetry
    /// and matched by application rules; nil when the platform gave none.
    func makeTCPFlow(
        source: FlowEndpoint?,
        destination: FlowEndpoint,
        sourceApp: FlowSourceApp?
    ) throws -> any RustTCPFlowBridge

    func makeUDPFlow(
        source: FlowEndpoint,
        sourceApp: FlowSourceApp?
    ) throws -> any RustUDPFlowBridge

    func selectorSnapshot(group: String) throws -> ProxySelectionState

    func setRoutingMode(_ mode: RoutingMode) throws

    func selectProxy(
        group: String,
        member: String
    ) throws -> ProxySelectionState

    func testProxyLatency(
        group: String,
        url: String,
        timeoutMilliseconds: UInt32
    ) throws -> ProxyLatencyState

    func testActiveProxyLatency(
        group: String,
        url: String,
        timeoutMilliseconds: UInt32
    ) throws -> ProxyLatencyState

    func telemetrySnapshot(
        maximumConnections: UInt16
    ) throws -> NetworkTelemetrySnapshot

    /// Closes the active connections an `ARC1` request selects.
    func closeConnections(request: Data) throws -> UInt64

    /// Moves the engine's outbound sockets onto the physical interface with
    /// this index (zero lets the engine choose), and drops upstream
    /// connections and DNS clients still bound to the previous uplink.
    func resetNetworkState(interfaceIndex: UInt32) throws -> EngineNetworkResetOutcome

    /// Hot-reloads routing rules (and optionally outbounds/groups) in place
    /// without dropping active flows.
    func reloadRules(
        profileYAML: String,
        workingDirectory: URL,
        reloadOutbounds: Bool
    ) throws

    func setMITMConfig(_ configJSON: Data) throws
    func httpCapturesJSON() throws -> Data
    func mitmNotificationsJSON() throws -> Data
    func dnsQueriesJSON() throws -> Data

    func signalShutdown()
    func shutdown(completion: @escaping @Sendable () -> Void)
}

public extension TransparentProxyFlowEngine {
    func signalShutdown() {}
    func setRoutingMode(_: RoutingMode) throws {
        throw TransparentProxySelectionError.unsupported
    }

    func selectorSnapshot(group _: String) throws -> ProxySelectionState {
        throw TransparentProxySelectionError.unsupported
    }

    func selectProxy(
        group _: String,
        member _: String
    ) throws -> ProxySelectionState {
        throw TransparentProxySelectionError.unsupported
    }

    func testProxyLatency(
        group _: String,
        url _: String,
        timeoutMilliseconds _: UInt32
    ) throws -> ProxyLatencyState {
        throw TransparentProxySelectionError.unsupported
    }

    func testActiveProxyLatency(
        group _: String,
        url _: String,
        timeoutMilliseconds _: UInt32
    ) throws -> ProxyLatencyState {
        throw TransparentProxySelectionError.unsupported
    }

    func telemetrySnapshot(
        maximumConnections _: UInt16
    ) throws -> NetworkTelemetrySnapshot {
        throw TransparentProxySelectionError.unsupported
    }

    func closeConnections(request _: Data) throws -> UInt64 {
        throw TransparentProxySelectionError.unsupported
    }

    func resetNetworkState(interfaceIndex _: UInt32) throws -> EngineNetworkResetOutcome {
        throw TransparentProxySelectionError.unsupported
    }

    func reloadRules(
        profileYAML _: String,
        workingDirectory _: URL,
        reloadOutbounds _: Bool
    ) throws {
        throw TransparentProxySelectionError.unsupported
    }

    func setMITMConfig(_: Data) throws {
        throw TransparentProxySelectionError.unsupported
    }

    func httpCapturesJSON() throws -> Data {
        throw TransparentProxySelectionError.unsupported
    }

    func mitmNotificationsJSON() throws -> Data {
        throw TransparentProxySelectionError.unsupported
    }

    func dnsQueriesJSON() throws -> Data {
        throw TransparentProxySelectionError.unsupported
    }
}

/// Result of asking the engine to follow a new physical uplink. Only `reset`
/// means the engine is on the requested interface; the others leave it where
/// it was, and the recovery loop tries again on its next attempt.
public enum EngineNetworkResetOutcome: Sendable, Equatable {
    case reset
    /// Another reset was still running.
    case busy
    /// The named interface is not a usable physical uplink yet.
    case interfaceUnavailable
    /// The reset missed its deadline, typically on a wedged socket.
    case timedOut
}

public enum TransparentProxySelectionError: Error, Sendable, Equatable {
    case unsupported
    case runtimeStopping
    case providerUnavailable
}

public enum TransparentProxyProviderLifecycleError:
    LocalizedError,
    Sendable,
    Equatable
{
    case alreadyActive
    case runtimePreparationFailed
    case networkSettingsInstallationFailed
    case startCancelled

    public var errorDescription: String? {
        switch self {
        case .alreadyActive:
            "The transparent proxy is already starting, running, or stopping."
        case .runtimePreparationFailed:
            "The transparent proxy runtime could not be prepared."
        case .networkSettingsInstallationFailed:
            "The transparent proxy network settings could not be installed."
        case .startCancelled:
            "Transparent proxy startup was cancelled."
        }
    }
}

public enum TransparentProxyReloadPayloadError: Error, Sendable, Equatable {
    case emptyPayload
}

/// Validates reload profile payloads received by the root-owned Transparent
/// Proxy extension before any App Group fallback is consulted.
public enum TransparentProxyReloadPayloadPolicy: Sendable {
    public static func decode(_ payloadData: Data) throws -> ReloadProfilePayload {
        guard !payloadData.isEmpty else {
            throw TransparentProxyReloadPayloadError.emptyPayload
        }
        return try ReloadProfilePayloadCodec.decode(payloadData)
    }
}

public struct TransparentProxyRuntimeSnapshot: Sendable, Equatable {
    public let isAcceptingFlows: Bool
    public let registry: TransparentProxySessionRegistrySnapshot
}

/// One FlowOnly data plane. It owns the engine, weighted admission, synthetic
/// UDP source namespace, session registry, ingress transaction coordinator,
/// and the only identity guard permitted to authorize direct self-egress.
///
/// Admission and stop share one lock. A flow is therefore either inserted in
/// the registry before stop closes admission, or is rejected through the same
/// open-then-close transaction. The stop completion is a joint Apple/Rust
/// callback barrier: registry.stopAll -> engine.shutdown.
public final class TransparentProxyFlowRuntime: @unchecked Sendable {
    private let engine: any TransparentProxyFlowEngine
    private let identityGuard: TransparentProxySelfIdentityGuard
    private let registry: TransparentProxySessionRegistry
    private let coordinator: TransparentProxyIngressCoordinator
    private let admissionLock = NSLock()
    /// Serializes the short engine control calls among themselves, as the
    /// packet tunnel's control lock does. Latency tests stay outside it (see
    /// `withProbeCall`): one can take its full timeout (10 s for an
    /// unreachable member), and holding `admissionLock` for it once stalled
    /// every new TCP and UDP flow on the Mac for that long.
    private let controlLock = NSLock()
    private var acceptingFlows = true
    /// Control calls admitted before stop. The engine hands its native handle
    /// to a latency test outside its own lock, so it must not shut down while
    /// one runs; stop defers the drain until this reaches zero.
    private var activeControlCalls = 0
    private var activeAdmissions = 0
    private var stopAwaitingControlCalls = false
    private var stopStarted = false
    private var stopFinished = false
    private var stopCompletions: [@Sendable () -> Void] = []

    public convenience init(
        engine: any TransparentProxyFlowEngine,
        identityGuard: TransparentProxySelfIdentityGuard = .init(),
        maximumFlowBytes: Int = FlowResourceBudget.defaultMaximumBytes,
        maximumSessionCount: Int =
            TransparentProxySessionRegistry.defaultMaximumSessionCount,
        failureObserver: @escaping
            TransparentProxyIngressCoordinator.FailureObserver = { _ in }
    ) throws {
        let registry = try TransparentProxySessionRegistry(
            maximumSessionCount: maximumSessionCount
        )
        let resourceBudget = try FlowResourceBudget(
            maximumBytes: maximumFlowBytes
        )
        let sourceEndpointPool = try SyntheticSourceEndpointPool()
        self.init(
            engine: engine,
            identityGuard: identityGuard,
            registry: registry,
            coordinator: TransparentProxyIngressCoordinator(
                resourceBudget: resourceBudget,
                sourceEndpointPool: sourceEndpointPool,
                registry: registry,
                failureObserver: failureObserver
            )
        )
    }

    init(
        engine: any TransparentProxyFlowEngine,
        identityGuard: TransparentProxySelfIdentityGuard,
        registry: TransparentProxySessionRegistry,
        coordinator: TransparentProxyIngressCoordinator
    ) {
        self.engine = engine
        self.identityGuard = identityGuard
        self.registry = registry
        self.coordinator = coordinator
    }

    public func identityDisposition(
        for flow: NEAppProxyFlow
    ) -> TransparentProxySelfIdentityGuard.Disposition {
        identityGuard.evaluate(flow: flow).disposition
    }

    public func identityEvaluation(
        for flow: NEAppProxyFlow
    ) -> TransparentProxySelfIdentityGuard.Evaluation {
        identityGuard.evaluate(flow: flow)
    }

    func identityDisposition(
        auditToken: Data?
    ) -> TransparentProxySelfIdentityGuard.Disposition {
        identityGuard.evaluate(auditToken: auditToken).disposition
    }

    /// Returns a claimed result for both successful and failed admission. The
    /// caller must return true to NetworkExtension after invoking this method.
    @discardableResult
    public func claimTCP(
        components: TransparentTCPIngressComponents,
        source: FlowEndpoint?,
        destination: FlowEndpoint,
        sourceApp: FlowSourceApp? = nil
    ) -> TransparentProxyIngressClaimResult {
        let admitted = admissionLock.withLock { () -> Bool in
            guard acceptingFlows else { return false }
            activeAdmissions += 1
            return true
        }
        guard admitted else {
            return coordinator.rejectTCP(components: components)
        }
        defer { admissionFinished() }
        return coordinator.claimTCP(components: components) { [engine] in
            try engine.makeTCPFlow(
                source: source,
                destination: destination,
                sourceApp: sourceApp
            )
        }
    }

    /// UDP source identity is validated and, when absent, leased by the
    /// coordinator before the engine can create a flow handle.
    @discardableResult
    public func claimUDP(
        components: TransparentUDPIngressComponents,
        localSource: FlowEndpoint?,
        sourceApp: FlowSourceApp? = nil
    ) -> TransparentProxyIngressClaimResult {
        let admitted = admissionLock.withLock { () -> Bool in
            guard acceptingFlows else { return false }
            activeAdmissions += 1
            return true
        }
        guard admitted else {
            return coordinator.rejectUDP(components: components)
        }
        defer { admissionFinished() }
        return coordinator.claimUDP(
            components: components,
            localSource: localSource
        ) { [engine] source in
            try engine.makeUDPFlow(source: source, sourceApp: sourceApp)
        }
    }

    public func stop(completion: @escaping @Sendable () -> Void) {
        TransparentLifecycleLog.logger.info("stage=flowRuntimeStop requested")
        let action = admissionLock.withLock { () -> RuntimeStopAction in
            if stopFinished {
                return .completeNow
            }
            stopCompletions.append(completion)
            guard !stopStarted else { return .wait }
            acceptingFlows = false
            stopStarted = true
            guard activeControlCalls == 0, activeAdmissions == 0 else {
                stopAwaitingControlCalls = true
                return .awaitControlCalls
            }
            return .start
        }

        switch action {
        case .completeNow:
            TransparentLifecycleLog.logger.info("stage=flowRuntimeStop alreadyComplete")
            completion()
        case .wait:
            TransparentLifecycleLog.logger.info("stage=flowRuntimeStop coalesced")
            break
        case .awaitControlCalls:
            TransparentLifecycleLog.logger.info("stage=flowRuntimeStop awaitingControlCalls")
            engine.signalShutdown()
        case .start:
            beginDrain()
        }
    }

    private func beginDrain() {
        TransparentLifecycleLog.logger.info("stage=flowRuntimeDrain begin")
        registry.stopAll { [self] in
            coordinator.waitForPendingRollbacks { [self] in
                TransparentLifecycleLog.logger.info("stage=flowRuntimeDrain success")
                TransparentLifecycleLog.logger.info("stage=flowEngineShutdown begin")
                engine.shutdown { [self] in
                    TransparentLifecycleLog.logger.info("stage=flowEngineShutdown success")
                    finishStop()
                }
            }
        }
    }

    /// Runs one engine control call without holding `admissionLock`, so flow
    /// admission never waits behind it. Stop still waits for it to finish.
    private func withControlCall<Result>(
        _ operation: () throws -> Result
    ) throws -> Result {
        try admissionLock.withLock {
            guard acceptingFlows else {
                throw TransparentProxySelectionError.runtimeStopping
            }
            activeControlCalls += 1
        }
        defer { controlCallFinished() }
        return try controlLock.withLock {
            // A call queued behind a slow one must not start once stop began.
            guard admissionLock.withLock({ acceptingFlows }) else {
                throw TransparentProxySelectionError.runtimeStopping
            }
            return try operation()
        }
    }

    /// Runs a latency test outside `controlLock`, as the packet tunnel does.
    ///
    /// Probes of a subscription whose nodes are all down each run to their
    /// timeout. Serialized behind `controlLock`, the concurrent probe queue
    /// became one long line, and every selector snapshot and telemetry poll
    /// waited behind it past the 15 s watchdog. The host then took the
    /// extension for hung and restarted it, dropping every connection,
    /// including direct ones. The engine runs a latency test outside its own
    /// lock too; admission is still counted, so stop waits for the test to
    /// return before shutting the engine down.
    private func withProbeCall<Result>(
        _ operation: () throws -> Result
    ) throws -> Result {
        try admissionLock.withLock {
            guard acceptingFlows else {
                throw TransparentProxySelectionError.runtimeStopping
            }
            activeControlCalls += 1
        }
        defer { controlCallFinished() }
        return try operation()
    }

    private func admissionFinished() {
        let drain = admissionLock.withLock { () -> Bool in
            activeAdmissions -= 1
            guard activeAdmissions == 0, activeControlCalls == 0, stopAwaitingControlCalls else {
                return false
            }
            stopAwaitingControlCalls = false
            return true
        }
        if drain { beginDrain() }
    }

    private func controlCallFinished() {
        let drain = admissionLock.withLock { () -> Bool in
            activeControlCalls -= 1
            guard activeControlCalls == 0, activeAdmissions == 0, stopAwaitingControlCalls else {
                return false
            }
            stopAwaitingControlCalls = false
            return true
        }
        if drain { beginDrain() }
    }

    /// Moves the engine onto the uplink with `interfaceIndex` (zero lets the
    /// engine choose), then cancels the host sessions so apps reconnect over
    /// it. Returns the engine's outcome, or nil when the runtime is stopping
    /// or the engine could not be asked.
    ///
    /// Cancelling sessions alone was the whole reset until 1.7.1. It is enough
    /// while the uplink stays on the same interface, but every outbound socket
    /// is bound to the interface the engine started on, so after a move from
    /// Wi-Fi to wired Ethernet nothing reached the network until a restart.
    @discardableResult
    public func resetNetworkState(
        interfaceIndex: UInt32
    ) -> EngineNetworkResetOutcome? {
        TransparentLifecycleLog.logger.info(
            "stage=flowRuntimeResetNetwork begin interface=\(interfaceIndex, privacy: .public)"
        )
        var outcome: EngineNetworkResetOutcome?
        do {
            outcome = try withControlCall {
                try engine.resetNetworkState(interfaceIndex: interfaceIndex)
            }
        } catch {
            TransparentLifecycleLog.logger.error(
                "stage=flowRuntimeResetNetwork engineFailed error=\(String(reflecting: error), privacy: .public)"
            )
        }
        if admissionLock.withLock({ acceptingFlows }) {
            registry.cancelActiveSessions()
        }
        TransparentLifecycleLog.logger.info(
            "stage=flowRuntimeResetNetwork done outcome=\(String(describing: outcome), privacy: .public)"
        )
        return outcome
    }

    public func reloadRules(
        profileYAML: String,
        workingDirectory: URL,
        reloadOutbounds: Bool
    ) throws {
        try withControlCall {
            try engine.reloadRules(
                profileYAML: profileYAML,
                workingDirectory: workingDirectory,
                reloadOutbounds: reloadOutbounds
            )
        }
    }

    public func setMITMConfig(_ configJSON: Data) throws {
        try withControlCall {
            try engine.setMITMConfig(configJSON)
        }
    }

    public func httpCapturesJSON() throws -> Data {
        try withControlCall {
            try engine.httpCapturesJSON()
        }
    }

    public func mitmNotificationsJSON() throws -> Data {
        try withControlCall {
            try engine.mitmNotificationsJSON()
        }
    }

    public func dnsQueriesJSON() throws -> Data {
        try withControlCall {
            try engine.dnsQueriesJSON()
        }
    }

    public func snapshot() -> TransparentProxyRuntimeSnapshot {
        TransparentProxyRuntimeSnapshot(
            isAcceptingFlows: admissionLock.withLock { acceptingFlows },
            registry: registry.snapshot()
        )
    }

    public func selectorSnapshot(
        group: String
    ) throws -> ProxySelectionState {
        try withControlCall {
            return try engine.selectorSnapshot(group: group)
        }
    }

    public func setRoutingMode(_ mode: RoutingMode) throws {
        try withControlCall {
            try engine.setRoutingMode(mode)
        }
    }

    public func selectProxy(
        group: String,
        member: String
    ) throws -> ProxySelectionState {
        try withControlCall {
            return try engine.selectProxy(group: group, member: member)
        }
    }

    public func testProxyLatency(
        group: String,
        url: String,
        timeoutMilliseconds: UInt32
    ) throws -> ProxyLatencyState {
        try withProbeCall {
            try engine.testProxyLatency(
                group: group,
                url: url,
                timeoutMilliseconds: timeoutMilliseconds
            )
        }
    }

    public func testActiveProxyLatency(
        group: String,
        url: String,
        timeoutMilliseconds: UInt32
    ) throws -> ProxyLatencyState {
        try withProbeCall {
            try engine.testActiveProxyLatency(
                group: group,
                url: url,
                timeoutMilliseconds: timeoutMilliseconds
            )
        }
    }

    public func telemetrySnapshot(
        maximumConnections: UInt16
    ) throws -> NetworkTelemetrySnapshot {
        try withControlCall {
            return try engine.telemetrySnapshot(
                maximumConnections: maximumConnections
            )
        }
    }

    public func closeConnections(request: Data) throws -> UInt64 {
        try withControlCall {
            return try engine.closeConnections(request: request)
        }
    }

    private func finishStop() {
        let completions = admissionLock.withLock {
            guard !stopFinished else { return [@Sendable () -> Void]() }
            stopFinished = true
            defer { stopCompletions.removeAll(keepingCapacity: false) }
            return stopCompletions
        }
        TransparentLifecycleLog.logger.info(
            "stage=flowRuntimeStop complete callbacks=\(completions.count, privacy: .public)"
        )
        completions.forEach { $0() }
    }

    private enum RuntimeStopAction {
        case completeNow
        case wait
        case awaitControlCalls
        case start
    }
}

public struct TransparentProxyProviderLifecycleSnapshot:
    Sendable,
    Equatable
{
    public enum Phase: Sendable, Equatable {
        case idle
        case preparingRuntime
        case installingNetworkSettings
        case running
        case stopping
    }

    public let phase: Phase
    public let pendingFailClosedClaimCount: Int
}

/// Pure-testable provider lifecycle state machine. Runtime construction is
/// performed off the NetworkExtension callback queue. Network settings are
/// not offered for installation until a complete engine-backed runtime exists.
/// Stop closes provider admission before waiting for registry and engine
/// barriers, and every external completion is delivered at most once.
public final class TransparentProxyProviderLifecycleController:
    @unchecked Sendable
{
    public typealias RuntimeFactory =
        @Sendable () throws -> TransparentProxyFlowRuntime
    public typealias SettingsInstaller = @Sendable (
        @escaping @Sendable (Bool) -> Void
    ) -> Void
    public typealias StartCompletion = @Sendable (
        TransparentProxyProviderLifecycleError?
    ) -> Void
    public typealias StopCompletion = @Sendable () -> Void

    private let runtimeFactory: RuntimeFactory
    private let identityGuard: TransparentProxySelfIdentityGuard
    private let flowHandlerGate = ProviderFlowHandlerGate()
    private let failClosedRegistry = NetworkExtensionFailClosedFlowRegistry()
    private let lifecycleQueue = DispatchQueue(
        label: "com.example.aetherroute.transparent-provider.lifecycle"
    )
    private let preparationQueue = DispatchQueue(
        label: "com.example.aetherroute.transparent-provider.prepare",
        qos: .userInitiated
    )
    private let callbackQueue = DispatchQueue(
        label: "com.example.aetherroute.transparent-provider.callbacks"
    )

    // Access is confined to lifecycleQueue.
    private var phase: TransparentProxyProviderLifecycleSnapshot.Phase = .idle
    private var operationID: UUID?
    private var runtime: TransparentProxyFlowRuntime?
    private var pendingStart: ProviderStartCompletion?
    private var pendingStartError: TransparentProxyProviderLifecycleError?
    private var stopRequested = false
    private var stopCompletions: [ProviderStopCompletion] = []
    private var rebuildInFlight = false
    private var lifecycleEpoch: UInt64 = 0
    private var drainingRuntimes: [ObjectIdentifier: TransparentProxyFlowRuntime] = [:]
    private var awaitingRuntimeDrainCompletion = false
    private var activeRuntimeStopped = false
    private var drainingStopHadActiveRuntime = false

    public init(
        identityGuard: TransparentProxySelfIdentityGuard = .init(),
        runtimeFactory: @escaping RuntimeFactory
    ) {
        self.identityGuard = identityGuard
        self.runtimeFactory = runtimeFactory
    }

    public func start(
        runtimeFactory startRuntimeFactory: RuntimeFactory? = nil,
        installNetworkSettings: @escaping SettingsInstaller,
        completion: @escaping StartCompletion
    ) {
        TransparentLifecycleLog.logger.info("stage=lifecycleStart requested")
        let completion = ProviderStartCompletion(
            queue: callbackQueue,
            handler: completion
        )
        lifecycleQueue.async { [self] in
            guard phase == .idle else {
                TransparentLifecycleLog.logger.error(
                    "stage=lifecycleStart rejected reason=alreadyActive"
                )
                completion.call(.alreadyActive)
                return
            }
            guard
                failClosedRegistry.resetForStart(),
                flowHandlerGate.resetForStart()
            else {
                TransparentLifecycleLog.logger.error(
                    "stage=lifecycleStart rejected reason=gateReset"
                )
                completion.call(.alreadyActive)
                return
            }

            let id = UUID()
            phase = .preparingRuntime
            TransparentLifecycleLog.logger.info(
                "stage=lifecyclePhase value=preparingRuntime"
            )
            operationID = id
            pendingStart = completion
            pendingStartError = nil
            stopRequested = false

            let selectedRuntimeFactory = startRuntimeFactory ?? runtimeFactory
            preparationQueue.async { [self, selectedRuntimeFactory] in
                TransparentLifecycleLog.logger.info("stage=runtimeFactory begin")
                let result: Result<TransparentProxyFlowRuntime, Error>
                do {
                    result = .success(try selectedRuntimeFactory())
                    TransparentLifecycleLog.logger.info("stage=runtimeFactory success")
                } catch {
                    TransparentLifecycleLog.logger.error(
                        "stage=runtimeFactory failed error=\(String(reflecting: error), privacy: .public)"
                    )
                    result = .failure(error)
                }
                lifecycleQueue.async { [self] in
                    completePreparation(
                        id: id,
                        result: result,
                        installer: installNetworkSettings
                    )
                }
            }
        }
    }

    public func stop(completion: @escaping StopCompletion) {
        TransparentLifecycleLog.logger.info("stage=lifecycleStop requested")
        let completion = ProviderStopCompletion(
            queue: callbackQueue,
            handler: completion
        )
        lifecycleQueue.async { [self] in
            switch phase {
            case .idle:
                TransparentLifecycleLog.logger.info("stage=lifecycleStop phase=idle")
                stopRequested = true
                stopCompletions.append(completion)
                phase = .stopping
                TransparentLifecycleLog.logger.info("stage=lifecyclePhase value=stopping")
                beginProviderDrain()
            case .preparingRuntime, .installingNetworkSettings:
                TransparentLifecycleLog.logger.info(
                    "stage=lifecycleStop phase=startInFlight"
                )
                stopRequested = true
                stopCompletions.append(completion)
            case .running:
                TransparentLifecycleLog.logger.info("stage=lifecycleStop phase=running")
                stopRequested = true
                stopCompletions.append(completion)
                phase = .stopping
                TransparentLifecycleLog.logger.info("stage=lifecyclePhase value=stopping")
                beginProviderDrain()
            case .stopping:
                TransparentLifecycleLog.logger.info("stage=lifecycleStop phase=stopping")
                stopCompletions.append(completion)
            }
        }
    }

    /// Swaps the running runtime for a fresh one built by `runtimeFactory`,
    /// the in-process equivalent of a disconnect and reconnect. Network
    /// settings and the provider's flow gates stay as they are, so the system
    /// keeps routing flows here; new flows reach the fresh engine and the old
    /// runtime drains and closes its own. Calls `completion` with false when
    /// nothing was swapped: not running, a rebuild already in flight, the
    /// factory failed, or a stop or restart began meanwhile.
    public func rebuildRuntime(
        runtimeFactory rebuildFactory: @escaping RuntimeFactory,
        completion: @escaping @Sendable (Bool) -> Void
    ) {
        lifecycleQueue.async { [self] in
            guard phase == .running, let current = runtime, !rebuildInFlight else {
                TransparentLifecycleLog.logger.info(
                    "stage=runtimeRebuild rejected phase=\(String(describing: self.phase), privacy: .public) inFlight=\(self.rebuildInFlight, privacy: .public)"
                )
                callbackQueue.async { completion(false) }
                return
            }
            let startedEpoch = lifecycleEpoch
            rebuildInFlight = true
            TransparentLifecycleLog.logger.info("stage=runtimeRebuild begin")
            preparationQueue.async { [self] in
                let result = Result { try rebuildFactory() }
                lifecycleQueue.async { [self] in
                    if lifecycleEpoch == startedEpoch {
                        rebuildInFlight = false
                    }
                    switch result {
                    case let .failure(error):
                        TransparentLifecycleLog.logger.error(
                            "stage=runtimeRebuild failed error=\(String(reflecting: error), privacy: .public)"
                        )
                        callbackQueue.async { completion(false) }
                    case let .success(fresh):
                        // A stop, or a stop and a new start, may have run while
                        // the engine was being built. Only the runtime this
                        // rebuild set out to replace may be replaced.
                        guard lifecycleEpoch == startedEpoch,
                              phase == .running,
                              runtime === current else {
                            TransparentLifecycleLog.logger.info(
                                "stage=runtimeRebuild discarded reason=stale"
                            )
                            let discardedID = ObjectIdentifier(fresh)
                            drainingRuntimes[discardedID] = fresh
                            fresh.stop { [self] in
                                lifecycleQueue.async { [self] in
                                    drainingRuntimes.removeValue(forKey: discardedID)
                                    completeStopIfAllRuntimesDrained()
                                }
                                self.callbackQueue.async { completion(false) }
                            }
                            return
                        }
                        runtime = fresh
                        let previousID = ObjectIdentifier(current)
                        drainingRuntimes[previousID] = current
                        TransparentLifecycleLog.logger.info("stage=runtimeRebuild swapped")
                        current.stop { [self] in
                            lifecycleQueue.async { [self] in
                                drainingRuntimes.removeValue(forKey: previousID)
                                TransparentLifecycleLog.logger.info(
                                    "stage=runtimeRebuild previousRuntimeStopped"
                                )
                                completeStopIfAllRuntimesDrained()
                            }
                        }
                        callbackQueue.async { completion(true) }
                    }
                }
            }
        }
    }

    /// Brackets the complete synchronous provider handler, including identity
    /// evaluation, component construction, runtime admission, or raw rejection.
    /// Stop seals this gate and waits for every handler that entered before it
    /// can seal/drain the raw-claim registry.
    public func withFlowAdmission<Result>(
        _ operation: () -> Result
    ) -> Result? {
        guard flowHandlerGate.enter() else { return nil }
        defer { flowHandlerGate.leave() }
        return operation()
    }

    /// Must be called from a withFlowAdmission scope. A false result means the
    /// provider admission invariant was violated; production then uses only a
    /// synchronous terminal close because an asynchronous callback can no
    /// longer be admitted after stop.
    @discardableResult
    public func claimAndCloseRawFlow(_ flow: NEAppProxyFlow) -> Bool {
        failClosedRegistry.claimAndClose(flow)
    }

    @discardableResult
    func claimAndCloseRawFlow(
        access: any FailClosedAppleFlowAccess
    ) -> Bool {
        failClosedRegistry.claim(access: access)
    }

    public func identityDisposition(
        for flow: NEAppProxyFlow
    ) -> TransparentProxySelfIdentityGuard.Disposition {
        identityGuard.evaluate(flow: flow).disposition
    }

    public func identityEvaluation(
        for flow: NEAppProxyFlow
    ) -> TransparentProxySelfIdentityGuard.Evaluation {
        identityGuard.evaluate(flow: flow)
    }

    func identityDisposition(
        auditToken: Data?
    ) -> TransparentProxySelfIdentityGuard.Disposition {
        identityGuard.evaluate(auditToken: auditToken).disposition
    }

    /// Returns false only when no running runtime was available. Once a
    /// runtime reference is obtained, its admission gate owns the stop race
    /// and always converts rejection into a claimed open-then-close result.
    @discardableResult
    public func claimTCP(
        components: TransparentTCPIngressComponents,
        source: FlowEndpoint?,
        destination: FlowEndpoint,
        sourceApp: FlowSourceApp? = nil
    ) -> Bool {
        guard let runtime = runningRuntime() else { return false }
        runtime.claimTCP(
            components: components,
            source: source,
            destination: destination,
            sourceApp: sourceApp
        )
        return true
    }

    @discardableResult
    public func claimUDP(
        components: TransparentUDPIngressComponents,
        localSource: FlowEndpoint?,
        sourceApp: FlowSourceApp? = nil
    ) -> Bool {
        guard let runtime = runningRuntime() else { return false }
        runtime.claimUDP(
            components: components,
            localSource: localSource,
            sourceApp: sourceApp
        )
        return true
    }

    public func snapshot() -> TransparentProxyProviderLifecycleSnapshot {
        lifecycleQueue.sync {
            TransparentProxyProviderLifecycleSnapshot(
                phase: phase,
                pendingFailClosedClaimCount:
                    failClosedRegistry.activeClaimCount
            )
        }
    }

    public func selectorSnapshot(
        group: String
    ) throws -> ProxySelectionState {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        return try runtime.selectorSnapshot(group: group)
    }

    public func setRoutingMode(_ mode: RoutingMode) throws {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        try runtime.setRoutingMode(mode)
    }

    public func selectProxy(
        group: String,
        member: String
    ) throws -> ProxySelectionState {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        return try runtime.selectProxy(group: group, member: member)
    }

    public func testProxyLatency(
        group: String,
        url: String,
        timeoutMilliseconds: UInt32
    ) throws -> ProxyLatencyState {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        return try runtime.testProxyLatency(
            group: group,
            url: url,
            timeoutMilliseconds: timeoutMilliseconds
        )
    }

    public func testActiveProxyLatency(
        group: String,
        url: String,
        timeoutMilliseconds: UInt32
    ) throws -> ProxyLatencyState {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        return try runtime.testActiveProxyLatency(
            group: group,
            url: url,
            timeoutMilliseconds: timeoutMilliseconds
        )
    }

    public func telemetrySnapshot(
        maximumConnections: UInt16
    ) throws -> NetworkTelemetrySnapshot {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        return try runtime.telemetrySnapshot(
            maximumConnections: maximumConnections
        )
    }

    public func closeConnections(request: Data) throws -> UInt64 {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        return try runtime.closeConnections(request: request)
    }

    @discardableResult
    public func resetNetworkState(
        interfaceIndex: UInt32
    ) -> EngineNetworkResetOutcome? {
        guard let runtime = runningRuntime() else { return nil }
        return runtime.resetNetworkState(interfaceIndex: interfaceIndex)
    }

    public func reloadRules(
        profileYAML: String,
        workingDirectory: URL,
        reloadOutbounds: Bool
    ) throws {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        try runtime.reloadRules(
            profileYAML: profileYAML,
            workingDirectory: workingDirectory,
            reloadOutbounds: reloadOutbounds
        )
    }

    public func setMITMConfig(_ configJSON: Data) throws {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        try runtime.setMITMConfig(configJSON)
    }

    public func httpCapturesJSON() throws -> Data {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        return try runtime.httpCapturesJSON()
    }

    public func mitmNotificationsJSON() throws -> Data {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        return try runtime.mitmNotificationsJSON()
    }

    public func dnsQueriesJSON() throws -> Data {
        guard let runtime = runningRuntime() else {
            throw TransparentProxySelectionError.providerUnavailable
        }
        return try runtime.dnsQueriesJSON()
    }

    private func completePreparation(
        id: UUID,
        result: Result<TransparentProxyFlowRuntime, Error>,
        installer: @escaping SettingsInstaller
    ) {
        guard phase == .preparingRuntime, operationID == id else {
            TransparentLifecycleLog.logger.info(
                "stage=completePreparation ignored reason=stale"
            )
            return
        }
        switch result {
        case let .failure(error):
            TransparentLifecycleLog.logger.error(
                "stage=completePreparation failed error=\(String(reflecting: error), privacy: .public)"
            )
            pendingStartError = stopRequested
                ? .startCancelled
                : .runtimePreparationFailed
            phase = .stopping
            TransparentLifecycleLog.logger.info("stage=lifecyclePhase value=stopping")
            beginProviderDrain()
        case let .success(preparedRuntime):
            TransparentLifecycleLog.logger.info("stage=completePreparation success")
            runtime = preparedRuntime
            if stopRequested {
                TransparentLifecycleLog.logger.info(
                    "stage=completePreparation cancelledByStop"
                )
                pendingStartError = .startCancelled
                phase = .stopping
                TransparentLifecycleLog.logger.info("stage=lifecyclePhase value=stopping")
                beginProviderDrain()
                return
            }

            phase = .installingNetworkSettings
            TransparentLifecycleLog.logger.info(
                "stage=lifecyclePhase value=installingNetworkSettings"
            )
            callbackQueue.async { [self] in
                TransparentLifecycleLog.logger.info("stage=settingsInstaller submitted")
                let once = SettingsInstallationCompletion { [self] installed in
                    lifecycleQueue.async { [self] in
                        completeSettingsInstallation(
                            id: id,
                            installed: installed
                        )
                    }
                }
                installer { installed in
                    once.call(installed)
                }
            }
        }
    }

    private func completeSettingsInstallation(id: UUID, installed: Bool) {
        guard
            phase == .installingNetworkSettings,
            operationID == id
        else {
            TransparentLifecycleLog.logger.info(
                "stage=settingsInstallation ignored reason=stale"
            )
            return
        }

        TransparentLifecycleLog.logger.info(
            "stage=settingsInstallation result=\(installed, privacy: .public)"
        )

        if installed, !stopRequested {
            phase = .running
            TransparentLifecycleLog.logger.info("stage=lifecyclePhase value=running")
            operationID = nil
            let completion = pendingStart
            pendingStart = nil
            completion?.call(nil)
            return
        }

        pendingStartError = installed
            ? .startCancelled
            : .networkSettingsInstallationFailed
        phase = .stopping
        TransparentLifecycleLog.logger.info("stage=lifecyclePhase value=stopping")
        beginProviderDrain()
    }

    private func beginProviderDrain() {
        TransparentLifecycleLog.logger.info("stage=providerDrain begin")
        flowHandlerGate.stop { [self] in
            failClosedRegistry.stopAll { [self] in
                TransparentLifecycleLog.logger.info("stage=providerDrain gatesClosed")
                lifecycleQueue.async { [self] in
                    providerDrainFinished()
                }
            }
        }
    }

    private func providerDrainFinished() {
        TransparentLifecycleLog.logger.info("stage=providerDrain finished")
        guard runtime != nil || !drainingRuntimes.isEmpty else {
            finishWithoutRuntime()
            return
        }
        awaitingRuntimeDrainCompletion = true
        drainingStopHadActiveRuntime = (runtime != nil)
        if let activeRuntime = runtime {
            activeRuntimeStopped = false
            activeRuntime.stop { [self] in
                lifecycleQueue.async { [self] in
                    activeRuntimeStopped = true
                    completeStopIfAllRuntimesDrained()
                }
            }
        } else {
            activeRuntimeStopped = true
            completeStopIfAllRuntimesDrained()
        }
    }

    private func completeStopIfAllRuntimesDrained() {
        guard awaitingRuntimeDrainCompletion,
              activeRuntimeStopped,
              drainingRuntimes.isEmpty else {
            return
        }
        let hadActiveRuntime = drainingStopHadActiveRuntime
        awaitingRuntimeDrainCompletion = false
        drainingStopHadActiveRuntime = false
        if hadActiveRuntime {
            finishRuntimeStop()
        } else {
            finishWithoutRuntime()
        }
    }

    private func finishRuntimeStop() {
        TransparentLifecycleLog.logger.info("stage=finishRuntimeStop")
        let startCompletion = pendingStart
        let startError = pendingStartError
        let stopCallbacks = stopCompletions
        resetToIdle()
        startCompletion?.call(startError)
        stopCallbacks.forEach { $0.call() }
    }

    private func finishWithoutRuntime() {
        TransparentLifecycleLog.logger.info("stage=finishWithoutRuntime")
        let startCompletion = pendingStart
        let startError = pendingStartError ?? .runtimePreparationFailed
        let stopCallbacks = stopCompletions
        resetToIdle()
        startCompletion?.call(startError)
        stopCallbacks.forEach { $0.call() }
    }

    private func resetToIdle() {
        lifecycleEpoch &+= 1
        rebuildInFlight = false
        awaitingRuntimeDrainCompletion = false
        activeRuntimeStopped = false
        drainingStopHadActiveRuntime = false
        phase = .idle
        TransparentLifecycleLog.logger.info("stage=lifecyclePhase value=idle")
        operationID = nil
        runtime = nil
        pendingStart = nil
        pendingStartError = nil
        stopRequested = false
        stopCompletions.removeAll(keepingCapacity: false)
    }

    private func runningRuntime() -> TransparentProxyFlowRuntime? {
        lifecycleQueue.sync {
            phase == .running ? runtime : nil
        }
    }
}

/// Counts complete synchronous handleNewFlow scopes. Stop seals admission,
/// waits for scopes that already entered, and only then permits the raw-flow
/// registry to close its own admission. NetworkExtension must not deliver a
/// new flow after stop has sealed this provider callback boundary.
private final class ProviderFlowHandlerGate: @unchecked Sendable {
    private let lock = NSLock()
    private var lifecycle: Lifecycle = .accepting
    private var activeHandlerCount = 0
    private var stopCompletions: [@Sendable () -> Void] = []

    func enter() -> Bool {
        lock.withLock {
            guard lifecycle == .accepting else { return false }
            activeHandlerCount += 1
            return true
        }
    }

    func leave() {
        let completions = lock.withLock { () -> [@Sendable () -> Void] in
            guard activeHandlerCount > 0 else { return [] }
            activeHandlerCount -= 1
            guard lifecycle == .stopping, activeHandlerCount == 0 else {
                return []
            }
            lifecycle = .stopped
            defer { stopCompletions.removeAll(keepingCapacity: false) }
            return stopCompletions
        }
        completions.forEach { $0() }
    }

    func stop(completion: @escaping @Sendable () -> Void) {
        let completions = lock.withLock { () -> [@Sendable () -> Void] in
            switch lifecycle {
            case .stopped:
                return [completion]
            case .stopping:
                stopCompletions.append(completion)
                return []
            case .accepting:
                lifecycle = .stopping
                stopCompletions.append(completion)
                guard activeHandlerCount == 0 else { return [] }
                lifecycle = .stopped
                defer { stopCompletions.removeAll(keepingCapacity: false) }
                return stopCompletions
            }
        }
        completions.forEach { $0() }
    }

    func resetForStart() -> Bool {
        lock.withLock {
            switch lifecycle {
            case .accepting:
                return activeHandlerCount == 0
            case .stopping:
                return false
            case .stopped:
                guard activeHandlerCount == 0 else { return false }
                lifecycle = .accepting
                return true
            }
        }
    }

    private enum Lifecycle {
        case accepting
        case stopping
        case stopped
    }
}

private final class ProviderStartCompletion: @unchecked Sendable {
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var handler: TransparentProxyProviderLifecycleController
        .StartCompletion?

    init(
        queue: DispatchQueue,
        handler: @escaping TransparentProxyProviderLifecycleController
            .StartCompletion
    ) {
        self.queue = queue
        self.handler = handler
    }

    func call(_ error: TransparentProxyProviderLifecycleError?) {
        let handler = lock.withLock { () -> TransparentProxyProviderLifecycleController.StartCompletion? in
            defer { self.handler = nil }
            return self.handler
        }
        guard let handler else { return }
        queue.async { handler(error) }
    }
}

private final class ProviderStopCompletion: @unchecked Sendable {
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var handler: TransparentProxyProviderLifecycleController
        .StopCompletion?

    init(
        queue: DispatchQueue,
        handler: @escaping TransparentProxyProviderLifecycleController
            .StopCompletion
    ) {
        self.queue = queue
        self.handler = handler
    }

    func call() {
        let handler = lock.withLock { () -> TransparentProxyProviderLifecycleController.StopCompletion? in
            defer { self.handler = nil }
            return self.handler
        }
        guard let handler else { return }
        queue.async(execute: handler)
    }
}

private final class SettingsInstallationCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@Sendable (Bool) -> Void)?

    init(handler: @escaping @Sendable (Bool) -> Void) {
        self.handler = handler
    }

    func call(_ installed: Bool) {
        let handler = lock.withLock { () -> (@Sendable (Bool) -> Void)? in
            defer { self.handler = nil }
            return self.handler
        }
        handler?(installed)
    }
}

/// Monotonic start-generation and stop barrier guarding asynchronous pre-start
/// work (such as upstream DNS resolution) against racing `stopProxy`.
public final class TransparentProxyStartSessionGate: @unchecked Sendable {
    private let lock = NSLock()
    private var stopping = false
    private var generation: UInt64 = 0

    public init() {}

    public func beginStart() -> UInt64 {
        lock.withLock {
            stopping = false
            generation &+= 1
            return generation
        }
    }

    public func markStopping() {
        lock.withLock {
            stopping = true
            generation &+= 1
        }
    }

    public func isCurrentStartActive(_ startGeneration: UInt64) -> Bool {
        lock.withLock {
            !stopping && generation == startGeneration
        }
    }

    public var isStopping: Bool {
        lock.withLock { stopping }
    }
}

/// Shared selection restoration policy used by both fresh engine startup and
/// `hotReloadRules(reloadOutbounds: true)` so manual `select` groups and the
/// `GLOBAL` selector always follow the same seeding and fallback rules.
public enum ProxySelectionRestorationPolicy {
    @discardableResult
    public static func restoreSelections(
        _ rawSelections: [String: String],
        profileYAML: String,
        selectProxy: (_ group: String, _ member: String) throws -> Void,
        selectorMembers: (_ group: String) throws -> [String]
    ) -> Int {
        let profileSummary = ProfileConfigurationInspector.inspect(yaml: profileYAML)
        let seededSelections = InitialProxySelectionPolicy.selections(
            persisted: rawSelections,
            summary: profileSummary
        )
        let manualGroups = Set(
            profileSummary.proxyGroups
                .filter { $0.strategy.caseInsensitiveCompare("select") == .orderedSame }
                .map(\.name)
        )
        let restorable = seededSelections.filter {
            manualGroups.contains($0.key) || $0.key == "GLOBAL"
        }
        var appliedCount = 0
        for (group, member) in restorable.sorted(by: { $0.key < $1.key }) where group != "GLOBAL" {
            if (try? selectProxy(group, member)) != nil {
                appliedCount += 1
            }
        }
        var globalApplied = false
        if let explicitGlobal = restorable["GLOBAL"] {
            globalApplied = (try? selectProxy("GLOBAL", explicitGlobal)) != nil
        }
        if !globalApplied,
           let defaultGlobal = resolveDefaultGlobalOutbound(summary: profileSummary)
        {
            globalApplied = (try? selectProxy("GLOBAL", defaultGlobal)) != nil
        }
        if !globalApplied,
           let members = try? selectorMembers("GLOBAL"),
           let candidate = members.first(where: InitialProxySelectionPolicy.isRouteCandidate)
        {
            globalApplied = (try? selectProxy("GLOBAL", candidate)) != nil
        }
        if !globalApplied {
            globalApplied = (try? selectProxy("GLOBAL", "DIRECT")) != nil
        }
        if globalApplied {
            appliedCount += 1
        }
        return appliedCount
    }

    public static func resolveDefaultGlobalOutbound(
        summary: ProfileConfigurationSummary
    ) -> String? {
        let nonGlobalGroups = summary.proxyGroups.filter {
            $0.name.caseInsensitiveCompare("GLOBAL") != .orderedSame
        }
        let groupNames = Set(nonGlobalGroups.map(\.name))
        let usableProxies = summary.proxies.filter(\.recognition.isUsable)
        let usableProxyNames = Set(usableProxies.map(\.name))

        if let matchTarget = summary.allRules.last(where: {
            let kind = $0.kind.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return kind == "MATCH" || kind == "FINAL"
        })?.target,
           InitialProxySelectionPolicy.isRouteCandidate(matchTarget),
           groupNames.contains(matchTarget) || usableProxyNames.contains(matchTarget)
        {
            return matchTarget
        }

        if let primarySelectGroup = nonGlobalGroups.first(where: {
            $0.strategy.caseInsensitiveCompare("select") == .orderedSame
                && InitialProxySelectionPolicy.isRouteCandidate($0.name)
        }) {
            return primarySelectGroup.name
        }

        if let primaryGroup = nonGlobalGroups.first(where: {
            InitialProxySelectionPolicy.isRouteCandidate($0.name)
        }) ?? nonGlobalGroups.first {
            return primaryGroup.name
        }

        if let primaryProxy = usableProxies.first(where: {
            InitialProxySelectionPolicy.isRouteCandidate($0.name)
        }) ?? usableProxies.first {
            return primaryProxy.name
        }

        return nil
    }
}

private extension NSLock {
    func withLock<Value>(_ operation: () -> Value) -> Value {
        lock()
        defer { unlock() }
        return operation()
    }
}
