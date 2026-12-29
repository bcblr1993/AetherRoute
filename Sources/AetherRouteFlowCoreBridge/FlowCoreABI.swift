import AetherRouteFlowABI
import AetherRouteKit
import Foundation

struct FlowCoreABIHandle: @unchecked Sendable, Hashable {
    let rawValue: UnsafeMutableRawPointer
}

struct FlowCoreABIUDPDatagram: Sendable, Equatable {
    let payload: Data
    let remoteEndpoint: Data
}

struct FlowCoreABITCPReadResponse: Sendable {
    let token: UInt64
    let status: Int32
    let data: Data?
    let endOfStream: Bool
    let malformed: Bool
}

struct FlowCoreABIUDPReadResponse: Sendable {
    let token: UInt64
    let status: Int32
    let datagrams: [FlowCoreABIUDPDatagram]
    let endOfStream: Bool
    let malformed: Bool
}

protocol FlowCoreABIBackend: AnyObject, Sendable {
    /// Requirement so the live backend's implementation is dispatched
    /// dynamically; the extension below supplies a default for test doubles.
    func closeConnections(
        engine: FlowCoreABIHandle,
        request: Data
    ) -> (status: Int32, closedCount: UInt64)

    func resetNetworkState(
        engine: FlowCoreABIHandle,
        interfaceIndex: UInt32
    ) -> Int32

    func reloadRules(
        engine: FlowCoreABIHandle,
        profile: Data,
        workingDirectory: Data,
        reloadOutbounds: Bool
    ) -> Int32

    func setMITMConfig(
        engine: FlowCoreABIHandle,
        configJSON: Data
    ) -> Int32

    func httpCapturesJSON(
        engine: FlowCoreABIHandle
    ) -> (status: Int32, json: Data?)

    func mitmNotificationsJSON(
        engine: FlowCoreABIHandle
    ) -> (status: Int32, json: Data?)

    func dnsQueriesJSON(
        engine: FlowCoreABIHandle
    ) -> (status: Int32, json: Data?)

    func engineCreate(
        profile: Data,
        workingDirectory: Data,
        configuration: FlowCoreEngineConfiguration
    ) -> (status: Int32, handle: FlowCoreABIHandle?)

    func engineBeginShutdown(_ engine: FlowCoreABIHandle) -> Int32
    func engineDestroy(_ engine: FlowCoreABIHandle) -> Int32

    func engineSetRoutingMode(
        _ engine: FlowCoreABIHandle,
        mode: RoutingMode
    ) -> Int32

    func selectorSnapshot(
        engine: FlowCoreABIHandle,
        group: Data
    ) -> (status: Int32, snapshot: Data?)

    func selectorSelect(
        engine: FlowCoreABIHandle,
        group: Data,
        member: Data
    ) -> Int32

    func selectorLatency(
        engine: FlowCoreABIHandle,
        group: Data,
        url: Data,
        timeoutMilliseconds: UInt32
    ) -> (status: Int32, latencies: Data?)

    func selectorActiveLatency(
        engine: FlowCoreABIHandle,
        group: Data,
        url: Data,
        timeoutMilliseconds: UInt32
    ) -> (status: Int32, latencies: Data?)

    func telemetrySnapshot(
        engine: FlowCoreABIHandle,
        maximumConnections: UInt32
    ) -> (status: Int32, snapshot: Data?)

    /// `sourceApp` is an `ASA1` description (`FlowSourceApp.encoded`), or
    /// nil when the platform reported no originating app.
    func tcpCreate(
        engine: FlowCoreABIHandle,
        source: Data?,
        destination: Data,
        sourceApp: Data?
    ) -> (status: Int32, handle: FlowCoreABIHandle?)

    func udpCreate(
        engine: FlowCoreABIHandle,
        source: Data,
        sourceApp: Data?
    ) -> (status: Int32, handle: FlowCoreABIHandle?)

    func activate(_ flow: FlowCoreABIHandle) -> Int32

    func tcpWrite(
        _ flow: FlowCoreABIHandle,
        data: Data,
        token: UInt64,
        completion: @escaping @Sendable (UInt64, Int32) -> Void
    ) -> Int32

    func tcpFinishWrite(
        _ flow: FlowCoreABIHandle,
        token: UInt64,
        completion: @escaping @Sendable (UInt64, Int32) -> Void
    ) -> Int32

    func tcpRead(
        _ flow: FlowCoreABIHandle,
        maximumBytes: Int,
        token: UInt64,
        completion: @escaping @Sendable (FlowCoreABITCPReadResponse) -> Void
    ) -> Int32

    func udpWrite(
        _ flow: FlowCoreABIHandle,
        datagrams: [FlowCoreABIUDPDatagram],
        token: UInt64,
        completion: @escaping @Sendable (UInt64, Int32) -> Void
    ) -> Int32

    func udpRead(
        _ flow: FlowCoreABIHandle,
        maximumDatagrams: Int,
        maximumBytes: Int,
        token: UInt64,
        completion: @escaping @Sendable (FlowCoreABIUDPReadResponse) -> Void
    ) -> Int32

    func cancel(_ flow: FlowCoreABIHandle) -> Int32
    func destroy(_ flow: FlowCoreABIHandle) -> Int32
}

extension FlowCoreABIBackend {
    /// Closes the active connections an `ARC1` request selects. Backends
    /// without the entry point (test doubles, older engines) report an
    /// internal error rather than pretending to have closed anything.
    func closeConnections(
        engine: FlowCoreABIHandle,
        request: Data
    ) -> (status: Int32, closedCount: UInt64) {
        (FlowCoreABIStatus.internalError, 0)
    }

    func resetNetworkState(
        engine _: FlowCoreABIHandle,
        interfaceIndex _: UInt32
    ) -> Int32 {
        FlowCoreABIStatus.internalError
    }

    func reloadRules(
        engine _: FlowCoreABIHandle,
        profile _: Data,
        workingDirectory _: Data,
        reloadOutbounds _: Bool
    ) -> Int32 {
        FlowCoreABIStatus.internalError
    }

    func setMITMConfig(
        engine _: FlowCoreABIHandle,
        configJSON _: Data
    ) -> Int32 {
        FlowCoreABIStatus.internalError
    }

    func httpCapturesJSON(
        engine _: FlowCoreABIHandle
    ) -> (status: Int32, json: Data?) {
        (FlowCoreABIStatus.internalError, nil)
    }

    func mitmNotificationsJSON(
        engine _: FlowCoreABIHandle
    ) -> (status: Int32, json: Data?) {
        (FlowCoreABIStatus.internalError, nil)
    }

    func dnsQueriesJSON(
        engine _: FlowCoreABIHandle
    ) -> (status: Int32, json: Data?) {
        (FlowCoreABIStatus.internalError, nil)
    }

    func engineBeginShutdown(_: FlowCoreABIHandle) -> Int32 {
        FlowCoreABIStatus.success
    }
}

enum FlowCoreABIStatus {
    static let success: Int32 = 0
    static let invalidArgument: Int32 = 1
    static let invalidProfile: Int32 = 2
    static let unsupportedProfile: Int32 = 3
    static let invalidState: Int32 = 4
    static let backpressure: Int32 = 5
    static let tooLarge: Int32 = 6
    static let closed: Int32 = 7
    static let cancelled: Int32 = 8
    static let startupFailed: Int32 = 9
    static let internalError: Int32 = 255

    static func isExpectedTermination(_ status: Int32) -> Bool {
        status == closed || status == cancelled
    }
}

final class LiveFlowCoreABIBackend: FlowCoreABIBackend, @unchecked Sendable {
    private let tableV12: aetherroute_flow_abi_v12_t
    private var tableV11: aetherroute_flow_abi_v11_t { tableV12.v11 }
    private var tableV10: aetherroute_flow_abi_v10_t { tableV11.v10 }
    private var table: aetherroute_flow_abi_v8_t { tableV10.v9.v8 }

    init() throws {
        var loaded = aetherroute_flow_abi_v12_t()
        loaded.struct_size = UInt32(
            MemoryLayout<aetherroute_flow_abi_v12_t>.size
        )
        guard aetherroute_flow_abi_load_v12(&loaded) == 1 else {
            throw FlowCoreEngineError.flowABIUnavailable
        }
        self.tableV12 = loaded
    }

    func engineBeginShutdown(_ engine: FlowCoreABIHandle) -> Int32 {
        guard let function = tableV12.engine_begin_shutdown_v1 else {
            return FlowCoreABIStatus.success
        }
        return function(engine.rawValue)
    }

    func reloadRules(
        engine: FlowCoreABIHandle,
        profile: Data,
        workingDirectory: Data,
        reloadOutbounds: Bool
    ) -> Int32 {
        guard let function = tableV10.v9.reload_rules_v1 else {
            return FlowCoreABIStatus.internalError
        }
        return profile.withUnsafeBytes { profileBytes in
            workingDirectory.withUnsafeBytes { directoryBytes in
                function(
                    engine.rawValue,
                    profileBytes.bindMemory(to: UInt8.self).baseAddress,
                    profileBytes.count,
                    directoryBytes.bindMemory(to: UInt8.self).baseAddress,
                    directoryBytes.count,
                    reloadOutbounds ? 1 : 0
                )
            }
        }
    }

    func setMITMConfig(
        engine: FlowCoreABIHandle,
        configJSON: Data
    ) -> Int32 {
        guard let function = tableV10.set_mitm_config_v1 else {
            return FlowCoreABIStatus.internalError
        }
        return configJSON.withUnsafeBytes { bytes in
            function(
                engine.rawValue,
                bytes.bindMemory(to: UInt8.self).baseAddress,
                configJSON.count
            )
        }
    }

    private typealias JSONQueryFunction = @convention(c) (
        UnsafeMutableRawPointer?,
        UnsafeMutablePointer<UInt8>?,
        Int,
        UnsafeMutablePointer<Int>?
    ) -> Int32

    private func queryJSONBytes(
        engine: FlowCoreABIHandle,
        function: JSONQueryFunction?
    ) -> (status: Int32, json: Data?) {
        guard let function else {
            return (FlowCoreABIStatus.internalError, nil)
        }
        var required = 0
        let queryStatus = function(engine.rawValue, nil, 0, &required)
        guard queryStatus == FlowCoreABIStatus.success else {
            return (queryStatus, nil)
        }
        guard required <= ProxySelectionProviderMessageCodec.maximumMessageBytes - 64 else {
            return (FlowCoreABIStatus.tooLarge, nil)
        }
        var capacity = max(required, 2)
        for _ in 0..<2 {
            var output = Data(count: capacity)
            var copiedRequired = 0
            let copyStatus = output.withUnsafeMutableBytes { outputBytes in
                function(
                    engine.rawValue,
                    outputBytes.bindMemory(to: UInt8.self).baseAddress,
                    outputBytes.count,
                    &copiedRequired
                )
            }
            if copyStatus == FlowCoreABIStatus.success, copiedRequired <= output.count {
                output.count = copiedRequired
                return (copyStatus, output)
            }
            if copyStatus == FlowCoreABIStatus.tooLarge,
               copiedRequired > output.count,
               copiedRequired <= ProxySelectionProviderMessageCodec.maximumMessageBytes - 64 {
                capacity = copiedRequired
                continue
            }
            return (copyStatus, nil)
        }
        return (FlowCoreABIStatus.tooLarge, nil)
    }

    func httpCapturesJSON(
        engine: FlowCoreABIHandle
    ) -> (status: Int32, json: Data?) {
        queryJSONBytes(engine: engine, function: tableV10.http_captures_v1)
    }

    func mitmNotificationsJSON(
        engine: FlowCoreABIHandle
    ) -> (status: Int32, json: Data?) {
        queryJSONBytes(engine: engine, function: tableV11.mitm_notifications_json_v1)
    }

    func dnsQueriesJSON(
        engine: FlowCoreABIHandle
    ) -> (status: Int32, json: Data?) {
        queryJSONBytes(engine: engine, function: tableV11.dns_queries_json_v1)
    }

    func engineCreate(
        profile: Data,
        workingDirectory: Data,
        configuration: FlowCoreEngineConfiguration
    ) -> (status: Int32, handle: FlowCoreABIHandle?) {
        guard let function = table.v7.v6.v5.v4.v3.v2.engine_create else {
            return (FlowCoreABIStatus.internalError, nil)
        }
        var options = clash_flow_engine_options_v1_t(
            struct_size: UInt32(
                MemoryLayout<clash_flow_engine_options_v1_t>.size
            ),
            worker_threads: UInt32(configuration.workerThreads),
            queue_depth: UInt32(configuration.queueDepth),
            maximum_tcp_chunk_bytes: UInt32(
                configuration.maximumTCPChunkBytes
            ),
            maximum_udp_payload_bytes: UInt32(
                configuration.maximumUDPPayloadBytes
            )
        )
        var output: UnsafeMutableRawPointer?
        let status = profile.withUnsafeBytes { profileBytes in
            workingDirectory.withUnsafeBytes { directoryBytes in
                function(
                    profileBytes.bindMemory(to: UInt8.self).baseAddress,
                    profileBytes.count,
                    directoryBytes.bindMemory(to: UInt8.self).baseAddress,
                    directoryBytes.count,
                    &options,
                    &output
                )
            }
        }
        guard status == FlowCoreABIStatus.success, let output else {
            return (status, nil)
        }
        if let routingMode = configuration.routingMode {
            guard let setRoutingMode = table.v7.v6.v5.v4.v3.engine_set_routing_mode else {
                _ = table.v7.v6.v5.v4.v3.v2.engine_destroy?(output)
                return (FlowCoreABIStatus.internalError, nil)
            }
            let modeStatus = setRoutingMode(
                output,
                routingMode.packetFlowABIValue
            )
            guard modeStatus == FlowCoreABIStatus.success else {
                _ = table.v7.v6.v5.v4.v3.v2.engine_destroy?(output)
                return (modeStatus, nil)
            }
        }
        return (
            FlowCoreABIStatus.success,
            FlowCoreABIHandle(rawValue: output)
        )
    }

    func engineDestroy(_ engine: FlowCoreABIHandle) -> Int32 {
        guard let function = table.v7.v6.v5.v4.v3.v2.engine_destroy else {
            return FlowCoreABIStatus.internalError
        }
        return function(engine.rawValue)
    }

    func engineSetRoutingMode(
        _ engine: FlowCoreABIHandle,
        mode: RoutingMode
    ) -> Int32 {
        guard let function = table.v7.v6.v5.v4.v3.engine_set_routing_mode else {
            return FlowCoreABIStatus.internalError
        }
        return function(engine.rawValue, mode.packetFlowABIValue)
    }

    func selectorSnapshot(
        engine: FlowCoreABIHandle,
        group: Data
    ) -> (status: Int32, snapshot: Data?) {
        guard let function = table.v7.v6.v5.v4.v3.v2.selector_snapshot else {
            return (FlowCoreABIStatus.internalError, nil)
        }
        var required = 0
        let queryStatus = group.withUnsafeBytes { groupBytes in
            function(
                engine.rawValue,
                groupBytes.bindMemory(to: UInt8.self).baseAddress,
                groupBytes.count,
                nil,
                0,
                &required
            )
        }
        guard queryStatus == FlowCoreABIStatus.success else {
            return (queryStatus, nil)
        }
        guard (12...(1_024 * 1_024)).contains(required) else {
            return (FlowCoreABIStatus.tooLarge, nil)
        }
        var snapshot = Data(count: required)
        let copyStatus = group.withUnsafeBytes { groupBytes in
            snapshot.withUnsafeMutableBytes { snapshotBytes in
                function(
                    engine.rawValue,
                    groupBytes.bindMemory(to: UInt8.self).baseAddress,
                    groupBytes.count,
                    snapshotBytes.bindMemory(to: UInt8.self).baseAddress,
                    snapshotBytes.count,
                    &required
                )
            }
        }
        guard
            copyStatus == FlowCoreABIStatus.success,
            required == snapshot.count
        else {
            return (copyStatus, nil)
        }
        return (copyStatus, snapshot)
    }

    func selectorSelect(
        engine: FlowCoreABIHandle,
        group: Data,
        member: Data
    ) -> Int32 {
        guard let function = table.v7.v6.v5.v4.v3.v2.selector_select else {
            return FlowCoreABIStatus.internalError
        }
        return group.withUnsafeBytes { groupBytes in
            member.withUnsafeBytes { memberBytes in
                function(
                    engine.rawValue,
                    groupBytes.bindMemory(to: UInt8.self).baseAddress,
                    groupBytes.count,
                    memberBytes.bindMemory(to: UInt8.self).baseAddress,
                    memberBytes.count
                )
            }
        }
    }

    func selectorLatency(
        engine: FlowCoreABIHandle,
        group: Data,
        url: Data,
        timeoutMilliseconds: UInt32
    ) -> (status: Int32, latencies: Data?) {
        guard let function = table.v7.v6.v5.v4.v3.v2.selector_latency else {
            return (FlowCoreABIStatus.internalError, nil)
        }
        guard let outputCapacity = ProxySelectionProviderMessageCodec
            .maximumSelectorLatencyPayloadBytes(
                memberCount: TunnelStartupTimingPolicy
                    .selectorReadinessMaximumMemberCount
            )
        else { return (FlowCoreABIStatus.internalError, nil) }
        var required = 0
        var latencies = Data(count: outputCapacity)
        let copyStatus = group.withUnsafeBytes { groupBytes in
            url.withUnsafeBytes { urlBytes in
                latencies.withUnsafeMutableBytes { outputBytes in
                    function(
                        engine.rawValue,
                        groupBytes.bindMemory(to: UInt8.self).baseAddress,
                        groupBytes.count,
                        urlBytes.bindMemory(to: UInt8.self).baseAddress,
                        urlBytes.count,
                        timeoutMilliseconds,
                        outputBytes.bindMemory(to: UInt8.self).baseAddress,
                        outputBytes.count,
                        &required
                    )
                }
            }
        }
        guard
            copyStatus == FlowCoreABIStatus.success,
            (8...latencies.count).contains(required)
        else {
            return (copyStatus, nil)
        }
        latencies.count = required
        return (copyStatus, latencies)
    }

    func selectorActiveLatency(
        engine: FlowCoreABIHandle,
        group: Data,
        url: Data,
        timeoutMilliseconds: UInt32
    ) -> (status: Int32, latencies: Data?) {
        guard let function = table.v7.v6.v5.v4.selector_active_latency else {
            return (FlowCoreABIStatus.internalError, nil)
        }
        guard let outputCapacity = ProxySelectionProviderMessageCodec
            .maximumSelectorLatencyPayloadBytes(memberCount: 1)
        else { return (FlowCoreABIStatus.internalError, nil) }
        var required = 0
        var latencies = Data(count: outputCapacity)
        let copyStatus = group.withUnsafeBytes { groupBytes in
            url.withUnsafeBytes { urlBytes in
                latencies.withUnsafeMutableBytes { outputBytes in
                    function(
                        engine.rawValue,
                        groupBytes.bindMemory(to: UInt8.self).baseAddress,
                        groupBytes.count,
                        urlBytes.bindMemory(to: UInt8.self).baseAddress,
                        urlBytes.count,
                        timeoutMilliseconds,
                        outputBytes.bindMemory(to: UInt8.self).baseAddress,
                        outputBytes.count,
                        &required
                    )
                }
            }
        }
        guard
            copyStatus == FlowCoreABIStatus.success,
            (8...latencies.count).contains(required)
        else { return (copyStatus, nil) }
        latencies.count = required
        return (copyStatus, latencies)
    }

    func closeConnections(
        engine: FlowCoreABIHandle,
        request: Data
    ) -> (status: Int32, closedCount: UInt64) {
        guard let function = table.v7.v6.close_connections_v1 else {
            return (FlowCoreABIStatus.internalError, 0)
        }
        var closed: UInt64 = 0
        let status = request.withUnsafeBytes { bytes in
            function(
                engine.rawValue,
                bytes.bindMemory(to: UInt8.self).baseAddress,
                bytes.count,
                &closed
            )
        }
        return (status, closed)
    }

    func resetNetworkState(
        engine: FlowCoreABIHandle,
        interfaceIndex: UInt32
    ) -> Int32 {
        guard let function = table.reset_network_state_v1 else {
            return FlowCoreABIStatus.internalError
        }
        return function(engine.rawValue, interfaceIndex)
    }

    func telemetrySnapshot(
        engine: FlowCoreABIHandle,
        maximumConnections: UInt32
    ) -> (status: Int32, snapshot: Data?) {
        // ART6 extends ART4 with true active connection count and automatic
        // strategy-group active leaf mappings when bit 31 is set on the limit.
        guard let function = table.v7.telemetry_snapshot_v4 else {
            return (FlowCoreABIStatus.internalError, nil)
        }
        let extendedMaximumConnections = maximumConnections | (1 << 31)
        var required = 0
        let queryStatus = function(
            engine.rawValue,
            extendedMaximumConnections,
            nil,
            0,
            &required
        )
        guard queryStatus == FlowCoreABIStatus.success else {
            return (queryStatus, nil)
        }
        guard (48...NetworkTelemetryCodec.maximumMessageBytes).contains(required)
        else { return (FlowCoreABIStatus.tooLarge, nil) }

        // Telemetry is non-destructive, so query its exact encoded size rather
        // than allocating the 1 MiB trust-boundary maximum every five seconds.
        // One bounded retry handles a connection appearing between the query
        // and copy without returning a fabricated empty sample.
        var capacity = required
        for _ in 0..<2 {
            var snapshot = Data(count: capacity)
            var copiedRequired = 0
            let copyStatus = snapshot.withUnsafeMutableBytes { outputBytes in
                function(
                    engine.rawValue,
                    extendedMaximumConnections,
                    outputBytes.bindMemory(to: UInt8.self).baseAddress,
                    outputBytes.count,
                    &copiedRequired
                )
            }
            if copyStatus == FlowCoreABIStatus.success,
               (48...snapshot.count).contains(copiedRequired) {
                snapshot.count = copiedRequired
                return (copyStatus, snapshot)
            }
            if copyStatus == FlowCoreABIStatus.tooLarge,
               copiedRequired > snapshot.count,
               copiedRequired <= NetworkTelemetryCodec.maximumMessageBytes {
                capacity = copiedRequired
                continue
            }
            return (copyStatus, nil)
        }
        return (FlowCoreABIStatus.tooLarge, nil)
    }

    func tcpCreate(
        engine: FlowCoreABIHandle,
        source: Data?,
        destination: Data,
        sourceApp: Data?
    ) -> (status: Int32, handle: FlowCoreABIHandle?) {
        guard let function = table.v7.v6.v5.tcp_create_v2 else {
            return (FlowCoreABIStatus.internalError, nil)
        }
        let source = source ?? Data()
        let sourceApp = sourceApp ?? Data()
        var output: UnsafeMutableRawPointer?
        let status = source.withUnsafeBytes { sourceBytes in
            destination.withUnsafeBytes { destinationBytes in
                sourceApp.withUnsafeBytes { appBytes in
                    function(
                        engine.rawValue,
                        sourceBytes.bindMemory(to: UInt8.self).baseAddress,
                        sourceBytes.count,
                        destinationBytes.bindMemory(to: UInt8.self).baseAddress,
                        destinationBytes.count,
                        appBytes.bindMemory(to: UInt8.self).baseAddress,
                        appBytes.count,
                        &output
                    )
                }
            }
        }
        return (status, output.map(FlowCoreABIHandle.init(rawValue:)))
    }

    func udpCreate(
        engine: FlowCoreABIHandle,
        source: Data,
        sourceApp: Data?
    ) -> (status: Int32, handle: FlowCoreABIHandle?) {
        guard let function = table.v7.v6.v5.udp_create_v2 else {
            return (FlowCoreABIStatus.internalError, nil)
        }
        let sourceApp = sourceApp ?? Data()
        var output: UnsafeMutableRawPointer?
        let status = source.withUnsafeBytes { sourceBytes in
            sourceApp.withUnsafeBytes { appBytes in
                function(
                    engine.rawValue,
                    sourceBytes.bindMemory(to: UInt8.self).baseAddress,
                    sourceBytes.count,
                    appBytes.bindMemory(to: UInt8.self).baseAddress,
                    appBytes.count,
                    &output
                )
            }
        }
        return (status, output.map(FlowCoreABIHandle.init(rawValue:)))
    }

    func activate(_ flow: FlowCoreABIHandle) -> Int32 {
        table.v7.v6.v5.v4.v3.v2.activate?(flow.rawValue) ?? FlowCoreABIStatus.internalError
    }

    func tcpWrite(
        _ flow: FlowCoreABIHandle,
        data: Data,
        token: UInt64,
        completion: @escaping @Sendable (UInt64, Int32) -> Void
    ) -> Int32 {
        guard let function = table.v7.v6.v5.v4.v3.v2.tcp_write else {
            return FlowCoreABIStatus.internalError
        }
        let context = FlowCoreCompletionContext(
            expectedToken: token,
            completion: completion
        )
        let opaque = Unmanaged.passRetained(context).toOpaque()
        let status = data.withUnsafeBytes { bytes in
            function(
                flow.rawValue,
                bytes.bindMemory(to: UInt8.self).baseAddress,
                bytes.count,
                token,
                flowCoreCompletionCallback,
                opaque
            )
        }
        if status != FlowCoreABIStatus.success {
            _ = Unmanaged<FlowCoreCompletionContext>
                .fromOpaque(opaque)
                .takeRetainedValue()
        }
        return status
    }

    func tcpFinishWrite(
        _ flow: FlowCoreABIHandle,
        token: UInt64,
        completion: @escaping @Sendable (UInt64, Int32) -> Void
    ) -> Int32 {
        guard let function = table.v7.v6.v5.v4.v3.v2.tcp_finish_write else {
            return FlowCoreABIStatus.internalError
        }
        let context = FlowCoreCompletionContext(
            expectedToken: token,
            completion: completion
        )
        let opaque = Unmanaged.passRetained(context).toOpaque()
        let status = function(
            flow.rawValue,
            token,
            flowCoreCompletionCallback,
            opaque
        )
        if status != FlowCoreABIStatus.success {
            _ = Unmanaged<FlowCoreCompletionContext>
                .fromOpaque(opaque)
                .takeRetainedValue()
        }
        return status
    }

    func tcpRead(
        _ flow: FlowCoreABIHandle,
        maximumBytes: Int,
        token: UInt64,
        completion: @escaping @Sendable (FlowCoreABITCPReadResponse) -> Void
    ) -> Int32 {
        guard let function = table.v7.v6.v5.v4.v3.v2.tcp_read else {
            return FlowCoreABIStatus.internalError
        }
        let context = FlowCoreTCPReadContext(
            expectedToken: token,
            maximumBytes: maximumBytes,
            completion: completion
        )
        let opaque = Unmanaged.passRetained(context).toOpaque()
        let status = function(
            flow.rawValue,
            maximumBytes,
            token,
            flowCoreTCPReadCallback,
            opaque
        )
        if status != FlowCoreABIStatus.success {
            _ = Unmanaged<FlowCoreTCPReadContext>
                .fromOpaque(opaque)
                .takeRetainedValue()
        }
        return status
    }

    func udpWrite(
        _ flow: FlowCoreABIHandle,
        datagrams: [FlowCoreABIUDPDatagram],
        token: UInt64,
        completion: @escaping @Sendable (UInt64, Int32) -> Void
    ) -> Int32 {
        guard let function = table.v7.v6.v5.v4.v3.v2.udp_write else {
            return FlowCoreABIStatus.internalError
        }

        let payloads = datagrams.map { $0.payload as NSData }
        let endpoints = datagrams.map { $0.remoteEndpoint as NSData }
        let descriptors = zip(payloads, endpoints).map { payload, endpoint in
            clash_flow_datagram_v1_t(
                payload: payload.length == 0
                    ? nil
                    : payload.bytes.assumingMemoryBound(to: UInt8.self),
                payload_length: payload.length,
                remote_endpoint: endpoint.length == 0
                    ? nil
                    : endpoint.bytes.assumingMemoryBound(
                        to: UInt8.self
                    ),
                remote_endpoint_length: endpoint.length
            )
        }
        let context = FlowCoreCompletionContext(
            expectedToken: token,
            completion: completion
        )
        let opaque = Unmanaged.passRetained(context).toOpaque()
        let status = descriptors.withUnsafeBufferPointer { buffer in
            function(
                flow.rawValue,
                buffer.baseAddress,
                buffer.count,
                token,
                flowCoreCompletionCallback,
                opaque
            )
        }
        withExtendedLifetime(payloads) {}
        withExtendedLifetime(endpoints) {}
        if status != FlowCoreABIStatus.success {
            _ = Unmanaged<FlowCoreCompletionContext>
                .fromOpaque(opaque)
                .takeRetainedValue()
        }
        return status
    }

    func udpRead(
        _ flow: FlowCoreABIHandle,
        maximumDatagrams: Int,
        maximumBytes: Int,
        token: UInt64,
        completion: @escaping @Sendable (FlowCoreABIUDPReadResponse) -> Void
    ) -> Int32 {
        guard let function = table.v7.v6.v5.v4.v3.v2.udp_read else {
            return FlowCoreABIStatus.internalError
        }
        let context = FlowCoreUDPReadContext(
            expectedToken: token,
            maximumDatagrams: maximumDatagrams,
            maximumBytes: maximumBytes,
            completion: completion
        )
        let opaque = Unmanaged.passRetained(context).toOpaque()
        let status = function(
            flow.rawValue,
            maximumDatagrams,
            maximumBytes,
            token,
            flowCoreUDPReadCallback,
            opaque
        )
        if status != FlowCoreABIStatus.success {
            _ = Unmanaged<FlowCoreUDPReadContext>
                .fromOpaque(opaque)
                .takeRetainedValue()
        }
        return status
    }

    func cancel(_ flow: FlowCoreABIHandle) -> Int32 {
        table.v7.v6.v5.v4.v3.v2.cancel?(flow.rawValue) ?? FlowCoreABIStatus.internalError
    }

    func destroy(_ flow: FlowCoreABIHandle) -> Int32 {
        table.v7.v6.v5.v4.v3.v2.destroy?(flow.rawValue) ?? FlowCoreABIStatus.internalError
    }
}

final class FlowCoreCompletionContext: @unchecked Sendable {
    let expectedToken: UInt64
    let completion: @Sendable (UInt64, Int32) -> Void

    init(
        expectedToken: UInt64,
        completion: @escaping @Sendable (UInt64, Int32) -> Void
    ) {
        self.expectedToken = expectedToken
        self.completion = completion
    }
}

final class FlowCoreTCPReadContext: @unchecked Sendable {
    let expectedToken: UInt64
    let maximumBytes: Int
    let completion: @Sendable (FlowCoreABITCPReadResponse) -> Void

    init(
        expectedToken: UInt64,
        maximumBytes: Int,
        completion: @escaping @Sendable (FlowCoreABITCPReadResponse) -> Void
    ) {
        self.expectedToken = expectedToken
        self.maximumBytes = maximumBytes
        self.completion = completion
    }
}

final class FlowCoreUDPReadContext: @unchecked Sendable {
    let expectedToken: UInt64
    let maximumDatagrams: Int
    let maximumBytes: Int
    let completion: @Sendable (FlowCoreABIUDPReadResponse) -> Void

    init(
        expectedToken: UInt64,
        maximumDatagrams: Int,
        maximumBytes: Int,
        completion: @escaping @Sendable (FlowCoreABIUDPReadResponse) -> Void
    ) {
        self.expectedToken = expectedToken
        self.maximumDatagrams = maximumDatagrams
        self.maximumBytes = maximumBytes
        self.completion = completion
    }
}

func flowCoreCompletionCallback(
    token: UInt64,
    status: Int32,
    context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    let retained = Unmanaged<FlowCoreCompletionContext>
        .fromOpaque(context)
        .takeRetainedValue()
    retained.completion(token, status)
}

func flowCoreTCPReadCallback(
    token: UInt64,
    status: Int32,
    data: UnsafePointer<UInt8>?,
    dataLength: Int,
    endOfStream: Int32,
    context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    let retained = Unmanaged<FlowCoreTCPReadContext>
        .fromOpaque(context)
        .takeRetainedValue()

    var malformed = token != retained.expectedToken
        || (endOfStream != 0 && endOfStream != 1)
    var copied: Data?
    if status == FlowCoreABIStatus.success {
        if endOfStream == 1 {
            malformed = malformed || dataLength != 0
        } else if dataLength <= 0 || dataLength > retained.maximumBytes {
            malformed = true
        } else if let data {
            // The C buffer is borrowed only for this callback. Copy before
            // invoking any Swift closure or dispatching to another queue.
            copied = Data(bytes: data, count: dataLength)
        } else {
            malformed = true
        }
    }
    retained.completion(
        FlowCoreABITCPReadResponse(
            token: token,
            status: status,
            data: copied,
            endOfStream: endOfStream == 1,
            malformed: malformed
        )
    )
}

func flowCoreUDPReadCallback(
    token: UInt64,
    status: Int32,
    datagrams: UnsafePointer<clash_flow_datagram_v1_t>?,
    datagramCount: Int,
    endOfStream: Int32,
    context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    let retained = Unmanaged<FlowCoreUDPReadContext>
        .fromOpaque(context)
        .takeRetainedValue()

    var malformed = token != retained.expectedToken
        || (endOfStream != 0 && endOfStream != 1)
    var copied: [FlowCoreABIUDPDatagram] = []
    if status == FlowCoreABIStatus.success {
        if endOfStream == 1 {
            malformed = malformed || datagramCount != 0
        } else if datagramCount <= 0
            || datagramCount > retained.maximumDatagrams
            || datagrams == nil
        {
            malformed = true
        } else if let datagrams {
            copied.reserveCapacity(datagramCount)
            var aggregateBytes = 0
            for index in 0..<datagramCount {
                let descriptor = datagrams[index]
                let payloadLength = descriptor.payload_length
                let endpointLength = descriptor.remote_endpoint_length
                guard
                    payloadLength <= UDPBatchPolicy.maximumPayloadBytes,
                    payloadLength
                        <= retained.maximumBytes - aggregateBytes,
                    (1...FlowEndpointCodec.maximumEncodedBytes)
                        .contains(endpointLength),
                    let endpointPointer = descriptor.remote_endpoint
                else {
                    malformed = true
                    copied.removeAll(keepingCapacity: false)
                    break
                }
                let payload: Data
                if payloadLength == 0 {
                    payload = Data()
                } else if let payloadPointer = descriptor.payload {
                    payload = Data(bytes: payloadPointer, count: payloadLength)
                } else {
                    malformed = true
                    copied.removeAll(keepingCapacity: false)
                    break
                }
                let endpoint = Data(
                    bytes: endpointPointer,
                    count: endpointLength
                )
                copied.append(
                    FlowCoreABIUDPDatagram(
                        payload: payload,
                        remoteEndpoint: endpoint
                    )
                )
                aggregateBytes += payloadLength
            }
        }
    }
    retained.completion(
        FlowCoreABIUDPReadResponse(
            token: token,
            status: status,
            datagrams: copied,
            endOfStream: endOfStream == 1,
            malformed: malformed
        )
    )
}
