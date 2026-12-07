import CryptoKit
import Foundation

/// Host-side client for the bounded provider-message protocol. The transport
/// is injected so protocol behavior can be tested without installing or
/// starting a Network Extension.
public struct ProxySelectionProviderClient: Sendable {
    public typealias Transport = @Sendable (Data) async throws -> Data

    private let transport: Transport

    public init(transport: @escaping Transport) {
        self.transport = transport
    }

    public func snapshot(group: String) async throws -> ProxySelectionState {
        switch try await send(.snapshot(group: group)) {
        case let .snapshot(snapshot): snapshot
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func select(
        group: String,
        member: String
    ) async throws -> ProxySelectionState {
        let response = try await send(.select(group: group, member: member))
        guard case let .snapshot(snapshot) = response else {
            if case let .failure(failure) = response {
                throw ProxySelectionProviderClientError.providerFailure(failure)
            }
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
        guard snapshot.selectedMember == member else {
            throw ProxySelectionProviderClientError.selectionNotApplied
        }
        return snapshot
    }

    public func latency(
        group: String,
        url: String,
        timeoutMilliseconds: UInt32,
        unifiedDelay: Bool = true
    ) async throws -> ProxyLatencyState {
        switch try await send(
            .latency(
                group: group,
                url: url,
                timeoutMilliseconds: timeoutMilliseconds,
                unifiedDelay: unifiedDelay
            )
        ) {
        case let .latency(state): state
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func activeLatency(
        group: String,
        url: String,
        timeoutMilliseconds: UInt32,
        unifiedDelay: Bool = true
    ) async throws -> ProxyLatencyState {
        switch try await send(
            .activeLatency(
                group: group,
                url: url,
                timeoutMilliseconds: timeoutMilliseconds,
                unifiedDelay: unifiedDelay
            )
        ) {
        case let .latency(state): state
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    /// Measures every outbound, including DIRECT and nested groups, through
    /// the real core. This never selects a node or closes a connection.
    public func displayLatency(
        member: String,
        url: String,
        timeoutMilliseconds: UInt32,
        unifiedDelay: Bool = true
    ) async throws -> ProxyLatencyMeasurement {
        if member.uppercased() == "REJECT" { return .timedOut }
        let state = try await activeLatency(
            group: member,
            url: url,
            timeoutMilliseconds: timeoutMilliseconds,
            unifiedDelay: unifiedDelay
        )
        let delay = state.results.first(where: { $0.member == member })?.delayMilliseconds
            ?? state.results.first?.delayMilliseconds
        return delay.map { .verified($0) } ?? .timedOut
    }

    public func telemetry(
        maximumConnections: UInt16 = 50
    ) async throws -> NetworkTelemetrySnapshot {
        switch try await send(
            .telemetry(maximumConnections: maximumConnections)
        ) {
        case let .telemetry(snapshot): snapshot
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func diagnostics() async throws -> ProviderDiagnosticSnapshot {
        switch try await send(.diagnostics) {
        case let .diagnostics(snapshot): snapshot
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func setRoutingMode(_ mode: RoutingMode) async throws -> RoutingMode {
        switch try await send(.setRoutingMode(mode)) {
        case let .routingMode(applied):
            guard applied == mode else {
                throw ProxySelectionProviderClientError.routingModeNotApplied
            }
            return applied
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func resetNetwork() async throws {
        switch try await send(.resetNetwork) {
        case .networkReset:
            return
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func reloadActiveProfile(payload: Data = Data()) async throws {
        switch try await send(.reloadProfile(payload)) {
        case .profileReloaded:
            return
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func hotReloadRules(
        payload: Data = Data(),
        reloadOutbounds: Bool = false
    ) async throws {
        switch try await send(.hotReloadRules(payload, reloadOutbounds: reloadOutbounds)) {
        case .profileReloaded:
            return
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func setMITMConfig(_ configPayload: Data) async throws {
        switch try await send(.setMITMConfig(configPayload)) {
        case .mitmConfigApplied:
            return
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func httpCaptures() async throws -> [MITMHTTPCaptureEntry] {
        switch try await send(.httpCaptures) {
        case let .httpCaptures(data):
            guard !data.isEmpty else { return [] }
            return try JSONDecoder().decode([MITMHTTPCaptureEntry].self, from: data)
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func dnsQueries() async throws -> [KernelDNSQueryEvent] {
        switch try await send(.dnsQueries) {
        case let .dnsQueries(data):
            guard !data.isEmpty else { return [] }
            return try JSONDecoder().decode([KernelDNSQueryEvent].self, from: data)
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func mitmNotifications() async throws -> [MITMScriptNotification] {
        switch try await send(.mitmNotifications) {
        case let .mitmNotifications(data):
            guard !data.isEmpty else { return [] }
            return try JSONDecoder().decode([MITMScriptNotification].self, from: data)
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func flushDNSCache() async throws {
        switch try await send(.flushDNSCache) {
        case .dnsCacheFlushed:
            return
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    /// Queries SHA-256 digests of usable routing databases currently installed in the running extension.
    public func installedRoutingResourceDigests() async throws -> [RoutingResourceKind: String] {
        switch try await send(.installedRoutingResourceDigests) {
        case let .routingResourceDigests(digests):
            return digests
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    /// Stages missing or updated routing databases into the running root-context extension
    /// over bounded IPC chunks prior to `.reloadProfile`, skipping any database whose
    /// SHA-256 already matches in the extension's container.
    public func stageRoutingResources(
        _ resources: [RoutingResourceKind: Data],
        chunkSize: Int = 256 * 1_024
    ) async throws {
        guard !resources.isEmpty else { return }
        let clampedChunkSize = min(
            max(16 * 1_024, chunkSize),
            RoutingResourceTransferChunk.maximumChunkDataBytes
        )
        let installed = (try? await installedRoutingResourceDigests()) ?? [:]

        for kind in RoutingResourceKind.allCases {
            guard let data = resources[kind], !data.isEmpty else { continue }
            let sha256 = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            if installed[kind]?.lowercased() == sha256 {
                continue
            }
            let totalBytes = data.count
            let totalChunks = UInt32((totalBytes + clampedChunkSize - 1) / clampedChunkSize)
            let transferID = UUID()

            for index in 0..<Int(totalChunks) {
                try Task.checkCancellation()
                let start = index * clampedChunkSize
                let end = min(start + clampedChunkSize, totalBytes)
                let slice = Data(data[start..<end])
                let chunk = RoutingResourceTransferChunk(
                    transferID: transferID,
                    kind: kind,
                    expectedSHA256: sha256,
                    totalBytes: totalBytes,
                    chunkIndex: UInt32(index),
                    totalChunks: totalChunks,
                    data: slice
                )
                switch try await send(.stageRoutingResourceChunk(chunk)) {
                case .routingResourceChunkStaged:
                    break
                case let .failure(failure):
                    throw ProxySelectionProviderClientError.providerFailure(failure)
                default:
                    throw ProxySelectionProviderClientError.unexpectedResponse
                }
            }
        }
    }

    /// Closes the active connections the request selects and returns how
    /// many the engine was told to close.
    @discardableResult
    public func closeConnections(_ request: ConnectionCloseRequest) async throws -> UInt32 {
        let payload = try ConnectionCloseRequestCodec.encode(request)
        switch try await send(.closeConnections(payload)) {
        case let .connectionsClosed(count):
            return count
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    /// The end of the provider's diagnostic log as UTF-8 text.
    public func recentLog(maximumKilobytes: UInt16 = 256) async throws -> String {
        switch try await send(.recentLog(maximumKilobytes: maximumKilobytes)) {
        case let .recentLog(data):
            return String(decoding: data, as: UTF8.self)
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    /// Applies a diagnostic log level in the running provider at once.
    public func setDiagnosticLogLevel(_ level: DiagnosticLogLevel) async throws {
        switch try await send(.setDiagnosticLogLevel(level)) {
        case .diagnosticLogLevelApplied:
            return
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    public func traceRoute(_ request: RouteTraceRequest) async throws -> RouteTraceResult {
        switch try await send(.traceRoute(request)) {
        case let .traceRoute(result):
            return result
        case let .failure(failure):
            throw ProxySelectionProviderClientError.providerFailure(failure)
        default:
            throw ProxySelectionProviderClientError.unexpectedResponse
        }
    }

    private func send(
        _ request: ProxySelectionProviderRequest
    ) async throws -> ProxySelectionProviderResponse {
        let requestData = try ProxySelectionProviderMessageCodec.encode(
            request: request
        )
        let responseData = try await transport(requestData)
        return try ProxySelectionProviderMessageCodec.decodeResponse(responseData)
    }
}

public enum ProxySelectionProviderClientError: LocalizedError, Sendable,
    Equatable
{
    case providerFailure(ProxySelectionProviderFailure)
    case selectionNotApplied
    case routingModeNotApplied
    case unexpectedResponse

    public var errorDescription: String? {
        switch self {
        case let .providerFailure(failure):
            switch failure {
            case .invalidRequest:
                "The network extension rejected an invalid proxy selection request."
            case .unavailable:
                "The live proxy selector is not available."
            case .rejected:
                "This proxy group does not support manual selection."
            case .responseTooLarge:
                "The proxy group is too large to display safely."
            case .internalFailure:
                "The network extension could not read the proxy selector."
            }
        case .selectionNotApplied:
            "The network extension did not confirm the selected proxy."
        case .routingModeNotApplied:
            "The network extension did not confirm the routing mode."
        case .unexpectedResponse:
            "The network extension returned an unexpected proxy response."
        }
    }
}
