import AetherRouteFlowCoreBridge
import AetherRouteKit
import AetherRouteTransparentProxySupport
import Darwin
import Foundation
import OSLog

/// In-process protocol engine driver for Pure System Proxy Mode.
///
/// Runs `FlowCoreEngine` inside the host application process without activating
/// any macOS System Extension or NetworkExtension VPN profile, allowing
/// AetherRoute to coexist seamlessly with corporate VPNs (Cisco AnyConnect,
/// GlobalProtect, Tailscale, etc.) while providing full Clash routing, proxy
/// selection, latency probing, telemetry, MITM, and live hot-reload.
final class SystemProxyEngineDriver: LANProxyOutboundTransport, @unchecked Sendable {
    private static let logger = AppLog.logger(category: AppLog.Category.flowEngine)

    private let lock = NSLock()
    private var engine: FlowCoreEngine?
    private var runtimeDirectory: URL?
    private var currentRoutingMode: RoutingMode = .rule
    private var activeProfileYAML: String?
    private var activeMITMConfigData: Data?
    private var runningFlag = false
    private var stagedResourceChunks: [RoutingResourceKind: [UInt32: Data]] = [:]
    private var installedResourceDigests: [RoutingResourceKind: String] = [:]

    private let controlQueue = DispatchQueue(
        label: "com.aetherroute.desktop.system-proxy-driver.control",
        qos: .userInitiated
    )
    private let probeQueue = DispatchQueue(
        label: "com.aetherroute.desktop.system-proxy-driver.probe",
        qos: .utility
    )

    var isRunning: Bool {
        lock.withLock { runningFlag && engine != nil }
    }

    /// Starts the in-process `FlowCoreEngine` with the compiled launch YAML.
    func start(
        profileYAML: String,
        runtimeDirectory: URL,
        routingMode: RoutingMode,
        mitmConfigData: Data? = nil
    ) async throws {
        await stop()

        guard let profileData = profileYAML.data(using: .utf8), !profileData.isEmpty else {
            throw FlowCoreEngineError.invalidProfile
        }
        try FileManager.default.createDirectory(
            at: runtimeDirectory,
            withIntermediateDirectories: true
        )

        let createdEngine: FlowCoreEngine = try await withCheckedThrowingContinuation { continuation in
            controlQueue.async {
                do {
                    let config = FlowCoreEngineConfiguration(
                        workerThreads: 2,
                        queueDepth: 32,
                        routingMode: routingMode
                    )
                    let newEngine = try FlowCoreEngine(
                        profile: profileData,
                        runtimeDirectory: runtimeDirectory,
                        configuration: config
                    )
                    if let mitmConfigData, !mitmConfigData.isEmpty {
                        try? newEngine.setMITMConfig(mitmConfigData)
                    }
                    continuation.resume(returning: newEngine)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }

        lock.withLock {
            engine = createdEngine
            self.runtimeDirectory = runtimeDirectory
            currentRoutingMode = routingMode
            activeProfileYAML = profileYAML
            activeMITMConfigData = mitmConfigData
            runningFlag = true
        }
        Self.logger.info(
            "stage=systemProxyDriver started mode=\(routingMode.rawValue, privacy: .public)"
        )
    }

    /// Stops and shuts down the in-process `FlowCoreEngine` cleanly.
    func stop() async {
        let engineToStop: FlowCoreEngine? = lock.withLock {
            let current = engine
            engine = nil
            runningFlag = false
            activeProfileYAML = nil
            return current
        }
        guard let engineToStop else { return }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engineToStop.shutdown {
                continuation.resume()
            }
        }
        Self.logger.info("stage=systemProxyDriver stopped")
    }

    // MARK: - LANProxyOutboundTransport

    func openTCPFlow(
        host: String,
        port: UInt16,
        sourceHost: String?,
        sourcePort: UInt16?,
        completion: @escaping @Sendable (Result<any LANProxyOutboundFlow, Error>) -> Void
    ) {
        let currentEngine = lock.withLock { engine }
        guard let currentEngine else {
            completion(.failure(FlowCoreEngineError.engineClosed))
            return
        }

        let destination = FlowEndpoint(
            host: Self.parseEndpointHost(host),
            port: port,
            transport: .tcp
        )
        let source: FlowEndpoint? = sourceHost.map { rawSource in
            FlowEndpoint(
                host: Self.parseEndpointHost(rawSource),
                port: sourcePort ?? 0,
                transport: .tcp
            )
        }

        do {
            let bridge = try currentEngine.makeTCPFlow(
                source: source,
                destination: destination,
                sourceApp: nil
            )
            let wrapped = FlowCoreOutboundFlow(bridge: bridge)
            bridge.activate { result in
                switch result {
                case .success:
                    completion(.success(wrapped))
                case let .failure(error):
                    wrapped.cancel()
                    completion(.failure(error))
                }
            }
        } catch {
            completion(.failure(error))
        }
    }

    private static func parseEndpointHost(_ rawHost: String) -> FlowEndpointHost {
        var ipv4 = in_addr()
        if rawHost.withCString({ inet_pton(AF_INET, $0, &ipv4) }) == 1 {
            let bytes = withUnsafeBytes(of: ipv4.s_addr) { Array($0) }
            return .ipv4(bytes)
        }
        var ipv6 = in6_addr()
        if rawHost.withCString({ inet_pton(AF_INET6, $0, &ipv6) }) == 1 {
            let bytes = withUnsafeBytes(of: ipv6) { Array($0) }
            return .ipv6(bytes, scopeID: 0)
        }
        return .name(rawHost)
    }

    // MARK: - In-Process Provider IPC Compatibility

    func handleProviderMessage(_ messageData: Data) async -> Data {
        let request: ProxySelectionProviderRequest
        let messageClass: ProviderMessageClass
        switch ProviderMessageRouting.classify(messageData) {
        case let .routed(decoded, kind):
            request = decoded
            messageClass = kind
        case let .undecodable(failure):
            return ProviderMessageRouting.encodedFailure(failure) ?? Data()
        }

        if case let .reloadProfile(payloadData) = request {
            return await handleReloadProfile(payloadData)
        }
        if case let .hotReloadRules(payloadData, reloadOutbounds) = request {
            return await handleHotReloadRules(payloadData, reloadOutbounds: reloadOutbounds)
        }

        let targetQueue = messageClass == .probe ? probeQueue : controlQueue
        return await withCheckedContinuation { continuation in
            targetQueue.async { [self] in
                let response = self.executeRequestSynchronously(request)
                do {
                    let encoded = try ProxySelectionProviderMessageCodec.encode(response: response)
                    continuation.resume(returning: encoded)
                } catch ProxySelectionProviderMessageError.tooLarge {
                    if case .telemetry = request,
                       let currentEngine = self.lock.withLock({ self.engine }),
                       let compactSnapshot = try? currentEngine.telemetrySnapshot(maximumConnections: 64),
                       let compactData = try? ProxySelectionProviderMessageCodec.encode(
                           response: .telemetry(compactSnapshot)
                       ) {
                        continuation.resume(returning: compactData)
                        return
                    }
                    continuation.resume(
                        returning: ProviderMessageRouting.encodedFailure(.responseTooLarge) ?? Data()
                    )
                } catch {
                    continuation.resume(
                        returning: ProviderMessageRouting.encodedFailure(.internalFailure) ?? Data()
                    )
                }
            }
        }
    }

    private func executeRequestSynchronously(
        _ request: ProxySelectionProviderRequest
    ) -> ProxySelectionProviderResponse {
        let currentEngine = lock.withLock { engine }
        guard let currentEngine else {
            return .failure(.unavailable)
        }

        do {
            switch request {
            case let .snapshot(group):
                return .snapshot(try currentEngine.selectorSnapshot(group: group))
            case let .select(group, member):
                return .snapshot(try currentEngine.selectProxy(group: group, member: member))
            case let .latency(group, url, timeoutMilliseconds, unifiedDelay):
                let packed = ProxySelectionProviderMessageCodec.packLatencyTimeoutMilliseconds(
                    timeoutMilliseconds,
                    unifiedDelay: unifiedDelay
                )
                return .latency(
                    try currentEngine.testProxyLatency(
                        group: group,
                        url: url,
                        timeoutMilliseconds: packed
                    )
                )
            case let .activeLatency(group, url, timeoutMilliseconds, unifiedDelay):
                let packed = ProxySelectionProviderMessageCodec.packLatencyTimeoutMilliseconds(
                    timeoutMilliseconds,
                    unifiedDelay: unifiedDelay
                )
                return .latency(
                    try currentEngine.testActiveProxyLatency(
                        group: group,
                        url: url,
                        timeoutMilliseconds: packed
                    )
                )
            case let .telemetry(maximumConnections):
                return .telemetry(
                    try currentEngine.telemetrySnapshot(maximumConnections: maximumConnections)
                )
            case .diagnostics:
                return .diagnostics(ProviderDiagnosticSnapshot.empty)
            case let .setRoutingMode(mode):
                try currentEngine.setRoutingMode(mode)
                lock.withLock { currentRoutingMode = mode }
                return .routingMode(mode)
            case .resetNetwork:
                _ = try currentEngine.resetNetworkState(interfaceIndex: 0)
                return .networkReset
            case let .closeConnections(closeRequest):
                let closed = try currentEngine.closeConnections(request: closeRequest)
                return .connectionsClosed(UInt32(clamping: closed))
            case let .recentLog(maximumKilobytes):
                return .recentLog(
                    DiagnosticLogCenter.current.recentLogData(
                        maximumBytes: Int(maximumKilobytes) * 1_024
                    )
                )
            case let .setDiagnosticLogLevel(level):
                DiagnosticLogCenter.current.applyLevelOverride(level)
                return .diagnosticLogLevelApplied
            case let .traceRoute(traceRequest):
                let yaml = lock.withLock { activeProfileYAML }
                let routingMode = lock.withLock { currentRoutingMode }
                let summary = yaml.map { ProfileConfigurationInspector.inspect(yaml: $0) }
                var liveSelections: [String: String] = [:]
                if let summary {
                    for group in summary.proxyGroups {
                        if let snap = try? currentEngine.selectorSnapshot(group: group.name),
                           let selected = snap.selectedMember, !selected.isEmpty {
                            liveSelections[group.name] = selected
                        }
                    }
                }
                let customRules = (try? CustomRuleStore.applicationGroup().load()) ?? []
                let outcome = RouteSimulationInspector.evaluate(
                    request: traceRequest,
                    routingMode: routingMode,
                    profileYAML: yaml,
                    summary: summary,
                    proxySelections: liveSelections,
                    customRules: customRules,
                    customHosts: traceRequest.customHosts,
                    resolvedAddresses: traceRequest.resolvedAddresses,
                    source: .liveProvider
                )
                return .traceRoute(outcome)
            case let .stageRoutingResourceChunk(chunk):
                let directory = lock.withLock { runtimeDirectory }
                guard let directory else { return .failure(.unavailable) }
                let completeData: Data? = lock.withLock {
                    var chunks = stagedResourceChunks[chunk.kind, default: [:]]
                    chunks[chunk.chunkIndex] = chunk.data
                    stagedResourceChunks[chunk.kind] = chunks
                    guard chunks.count == Int(chunk.totalChunks) else { return nil }
                    var assembled = Data()
                    for index in 0..<chunk.totalChunks {
                        guard let part = chunks[index] else { return nil }
                        assembled.append(part)
                    }
                    stagedResourceChunks[chunk.kind] = nil
                    installedResourceDigests[chunk.kind] = chunk.expectedSHA256
                    return assembled
                }
                if let completeData {
                    try completeData.write(
                        to: directory.appendingPathComponent(chunk.kind.fileName),
                        options: .atomic
                    )
                }
                return .routingResourceChunkStaged
            case .installedRoutingResourceDigests:
                return .routingResourceDigests(lock.withLock { installedResourceDigests })
            case let .setMITMConfig(configData):
                try currentEngine.setMITMConfig(configData)
                lock.withLock { activeMITMConfigData = configData }
                return .mitmConfigApplied
            case .httpCaptures:
                return .httpCaptures(try currentEngine.httpCapturesJSON())
            case .flushDNSCache:
                _ = try currentEngine.resetNetworkState(interfaceIndex: 0)
                return .dnsCacheFlushed
            case .reloadProfile, .hotReloadRules:
                return .failure(.invalidRequest)
            }
        } catch let error as FlowCoreEngineError {
            return .failure(Self.mapEngineError(error))
        } catch {
            return .failure(.internalFailure)
        }
    }

    private func handleReloadProfile(_ payloadData: Data) async -> Data {
        do {
            let snapshot = try ProviderLaunchSnapshotCodec.decode(data: payloadData)
            let directory = lock.withLock { runtimeDirectory }
                ?? FileManager.default.temporaryDirectory.appendingPathComponent("aetherroute-sysproxy", isDirectory: true)
            let mitmData = lock.withLock { activeMITMConfigData }
            try await start(
                profileYAML: snapshot.profileYAML,
                runtimeDirectory: directory,
                routingMode: snapshot.routingMode,
                mitmConfigData: mitmData
            )
            return try ProxySelectionProviderMessageCodec.encode(response: .profileReloaded)
        } catch {
            return ProviderMessageRouting.encodedFailure(.internalFailure) ?? Data()
        }
    }

    private func handleHotReloadRules(
        _ payloadData: Data,
        reloadOutbounds: Bool
    ) async -> Data {
        do {
            let snapshot = try ProviderLaunchSnapshotCodec.decode(data: payloadData)
            let (currentEngine, directory) = lock.withLock { (engine, runtimeDirectory) }
            guard let currentEngine, let directory else {
                return ProviderMessageRouting.encodedFailure(.unavailable) ?? Data()
            }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                controlQueue.async {
                    do {
                        try currentEngine.reloadRules(
                            profileYAML: snapshot.profileYAML,
                            workingDirectory: directory,
                            reloadOutbounds: reloadOutbounds
                        )
                        continuation.resume()
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
            lock.withLock {
                activeProfileYAML = snapshot.profileYAML
                currentRoutingMode = snapshot.routingMode
            }
            return try ProxySelectionProviderMessageCodec.encode(response: .profileReloaded)
        } catch {
            return ProviderMessageRouting.encodedFailure(.internalFailure) ?? Data()
        }
    }

    private static func mapEngineError(_ error: FlowCoreEngineError) -> ProxySelectionProviderFailure {
        switch error {
        case .invalidConfiguration, .invalidProfile, .unsupportedProfile, .invalidEndpoint:
            .invalidRequest
        case .selectionRejected:
            .rejected
        case .engineClosed, .flowABIUnavailable, .selectorUnavailable, .startupFailed:
            .unavailable
        case .resourceExhausted, .invalidSelectorSnapshot, .invalidLatencyResult, .internalFailure:
            .internalFailure
        }
    }
}

/// Bridges a single `RustTCPFlowBridge` to `LANProxyOutboundFlow` with atomic
/// sequence numbering and a safe destroy barrier on cancellation.
private final class FlowCoreOutboundFlow: LANProxyOutboundFlow, @unchecked Sendable {
    private let bridge: any RustTCPFlowBridge
    private let sessionID = UUID()
    private let lock = NSLock()
    private var nextSequence: UInt64 = 1
    private var isCancelled = false

    init(bridge: any RustTCPFlowBridge) {
        self.bridge = bridge
    }

    private func makeToken(_ kind: FlowOperationKind) -> FlowOperationToken {
        let seq: UInt64 = lock.withLock {
            let current = nextSequence
            nextSequence &+= 1
            return current
        }
        return FlowOperationToken(sessionID: sessionID, sequence: seq, kind: kind)
    }

    func read(completion: @escaping @Sendable (Result<(Data, Bool), Error>) -> Void) {
        if lock.withLock({ isCancelled }) {
            completion(.failure(FlowIOError.cancelled))
            return
        }
        let token = makeToken(.bridgeRead)
        bridge.read(maximumBytes: 32_768, token: token) { _, result in
            switch result {
            case let .success(.bytes(data)):
                completion(.success((data, false)))
            case .success(.endOfStream):
                completion(.success((Data(), true)))
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }

    func write(_ data: Data, completion: @escaping @Sendable (Error?) -> Void) {
        if lock.withLock({ isCancelled }) {
            completion(FlowIOError.cancelled)
            return
        }
        let token = makeToken(.bridgeWrite)
        bridge.write(data, token: token) { _, result in
            switch result {
            case .success:
                completion(nil)
            case let .failure(error):
                completion(error)
            }
        }
    }

    func finishWrite(completion: @escaping @Sendable (Error?) -> Void) {
        if lock.withLock({ isCancelled }) {
            completion(FlowIOError.cancelled)
            return
        }
        let token = makeToken(.bridgeFinishWriting)
        bridge.finishWriting(token: token) { _, result in
            switch result {
            case .success:
                completion(nil)
            case let .failure(error):
                completion(error)
            }
        }
    }

    func cancel() {
        let shouldDestroy = lock.withLock { () -> Bool in
            guard !isCancelled else { return false }
            isCancelled = true
            return true
        }
        guard shouldDestroy else { return }
        bridge.cancel()
        bridge.destroy {}
    }

    deinit {
        cancel()
    }
}
