import Foundation

/// A verified selector projection shared by the host app and both Network
/// Extension providers. Names are profile data, never localized UI strings.
public struct ProxySelectionState: Sendable, Equatable {
    public let selectedMember: String?
    public let members: [String]

    public init(selectedMember: String?, members: [String]) {
        self.selectedMember = selectedMember
        self.members = members
    }
}

/// One bounded binary chunk used to stage a verified routing database
/// (`Country.mmdb`, `GeoSite.dat`, `ASN.mmdb`) from the user-context host app
/// into the root-context Network System Extension container prior to hot reload.
public struct RoutingResourceTransferChunk: Codable, Equatable, Sendable {
    public static let maximumChunkDataBytes = 512 * 1_024

    public let transferID: UUID
    public let kind: RoutingResourceKind
    public let expectedSHA256: String
    public let totalBytes: Int
    public let chunkIndex: UInt32
    public let totalChunks: UInt32
    public let data: Data

    public init(
        transferID: UUID,
        kind: RoutingResourceKind,
        expectedSHA256: String,
        totalBytes: Int,
        chunkIndex: UInt32,
        totalChunks: UInt32,
        data: Data
    ) {
        self.transferID = transferID
        self.kind = kind
        self.expectedSHA256 = expectedSHA256
        self.totalBytes = totalBytes
        self.chunkIndex = chunkIndex
        self.totalChunks = totalChunks
        self.data = data
    }
}

public enum ProxySelectionProviderRequest: Sendable, Equatable {
    case snapshot(group: String)
    case select(group: String, member: String)
    case latency(group: String, url: String, timeoutMilliseconds: UInt32, unifiedDelay: Bool = true)
    case activeLatency(group: String, url: String, timeoutMilliseconds: UInt32, unifiedDelay: Bool = true)
    case telemetry(maximumConnections: UInt16)
    case diagnostics
    case setRoutingMode(RoutingMode)
    case resetNetwork
    case reloadProfile(Data)
    /// Closes the active connections an `ARC1` request selects; see
    /// `ConnectionCloseRequestCodec`.
    case closeConnections(Data)
    /// The end of the provider's own diagnostic log, at most this many KiB.
    /// The host cannot read the file itself: a Developer ID system
    /// extension writes it into root's App Group container.
    case recentLog(maximumKilobytes: UInt16)
    /// Applies a diagnostic log level at once. The level otherwise reaches a
    /// running extension only with its next launch snapshot.
    case setDiagnosticLogLevel(DiagnosticLogLevel)
    /// Evaluates a simulated connection against the active routing table and
    /// live group selections inside the running provider.
    case traceRoute(RouteTraceRequest)
    /// Streams one bounded chunk of a routing database into the running extension.
    case stageRoutingResourceChunk(RoutingResourceTransferChunk)
    /// Queries SHA-256 digests of usable routing databases currently installed in the extension.
    case installedRoutingResourceDigests
    /// Hot-reloads routing rules (and optionally outbounds/groups) in place
    /// inside a running provider without tearing down active flows.
    case hotReloadRules(Data, reloadOutbounds: Bool)
    /// Applies serialized MITM configuration and ephemeral Keychain CA PEMs in memory.
    case setMITMConfig(Data)
    /// Queries recent decrypted MITM HTTP captures as UTF-8 JSON.
    case httpCaptures
    /// Flushes the running provider's DNS LRU cache, reverse-lookup cache, and Fake-IP mappings.
    case flushDNSCache
    /// Queries recent real kernel DNS query events as UTF-8 JSON.
    case dnsQueries
    /// Queries recent QuickJS `$notification.post` events as UTF-8 JSON.
    case mitmNotifications
}

public enum ProxySelectionProviderFailure: UInt8, Sendable, Equatable {
    case invalidRequest = 1
    case unavailable = 2
    case rejected = 3
    case responseTooLarge = 4
    case internalFailure = 5
}

public enum ProxySelectionProviderResponse: Sendable, Equatable {
    case snapshot(ProxySelectionState)
    case latency(ProxyLatencyState)
    case telemetry(NetworkTelemetrySnapshot)
    case diagnostics(ProviderDiagnosticSnapshot)
    case routingMode(RoutingMode)
    case networkReset
    case profileReloaded
    /// How many connections the engine was told to close.
    case connectionsClosed(UInt32)
    /// UTF-8 log text, possibly empty when debug logging is off.
    case recentLog(Data)
    case diagnosticLogLevelApplied
    case traceRoute(RouteTraceResult)
    case routingResourceChunkStaged
    case routingResourceDigests([RoutingResourceKind: String])
    case mitmConfigApplied
    case httpCaptures(Data)
    case dnsCacheFlushed
    case dnsQueries(Data)
    case mitmNotifications(Data)
    case failure(ProxySelectionProviderFailure)
}

public enum ProxySelectionProviderMessageError: Error, Sendable, Equatable {
    case malformed
    case invalidName
    case tooLarge
    case invalidSnapshot
    case invalidLatency
}

/// Versioned binary provider-message protocol. Every allocation is preceded by
/// a fixed upper-bound check, unknown operations are rejected, and decoders
/// require exact consumption so trailing or ambiguous input cannot be smuggled
/// across the app/extension trust boundary.
public enum ProxySelectionProviderMessageCodec {
    public static let maximumNameBytes = 1_024
    public static let maximumURLBytes = 2_048
    public static let maximumMemberCount = 4_096
    public static let maximumMessageBytes = 1_048_576
    public static let minimumLatencyTimeoutMilliseconds: UInt32 = 100
    public static let maximumLatencyTimeoutMilliseconds: UInt32 = 30_000
    public static let fullHandshakeLatencyTimeoutFlag: UInt32 = 1 << 31
    public static let maximumRecentLogKilobytes: UInt16 = 512

    public static func packLatencyTimeoutMilliseconds(
        _ timeoutMilliseconds: UInt32,
        unifiedDelay: Bool
    ) -> UInt32 {
        let raw = timeoutMilliseconds & ~fullHandshakeLatencyTimeoutFlag
        return unifiedDelay ? raw : (raw | fullHandshakeLatencyTimeoutFlag)
    }

    public static func unpackLatencyTimeoutMilliseconds(
        _ rawTimeoutMilliseconds: UInt32
    ) -> (timeoutMilliseconds: UInt32, unifiedDelay: Bool) {
        let unifiedDelay = (rawTimeoutMilliseconds & fullHandshakeLatencyTimeoutFlag) == 0
        let timeoutMilliseconds = rawTimeoutMilliseconds & ~fullHandshakeLatencyTimeoutFlag
        return (timeoutMilliseconds, unifiedDelay)
    }

    private static let requestMagic: [UInt8] = [0x41, 0x52, 0x51, 0x31]
    private static let responseMagic: [UInt8] = [0x41, 0x52, 0x50, 0x31]
    private static let requestHeaderBytes = 16
    private static let responseHeaderBytes = 16
    private static let noSelection = UInt32.max
    private static let diagnosticCounterCount: UInt32 = 8

    /// Maximum bytes needed by the core's raw `ARL1` selector-latency payload.
    ///
    /// The provider-message envelope permits up to 1 MiB, but the embedded
    /// cores intentionally test at most 64 members. Using that envelope limit
    /// as a scratch-buffer size on every 15-second health check creates nearly
    /// 240 MiB/hour of avoidable allocation churn in each Network Extension.
    public static func maximumSelectorLatencyPayloadBytes(
        memberCount: Int
    ) -> Int? {
        guard memberCount >= 0 else { return nil }
        let (recordBytes, recordOverflow) = maximumNameBytes
            .addingReportingOverflow(8)
        guard !recordOverflow else { return nil }
        let (payloadBytes, payloadOverflow) = memberCount
            .multipliedReportingOverflow(by: recordBytes)
        guard !payloadOverflow else { return nil }
        let (totalBytes, totalOverflow) = 8
            .addingReportingOverflow(payloadBytes)
        guard !totalOverflow, totalBytes <= maximumMessageBytes else {
            return nil
        }
        return totalBytes
    }

    private static func isValidRouteTraceRequest(_ request: RouteTraceRequest) -> Bool {
        let trimmedHost = request.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty,
              request.host.utf8.count <= maximumURLBytes,
              !request.host.contains("\0"),
              (1...65_535).contains(request.port) else {
            return false
        }
        if let ip = request.ip,
           ip.utf8.count > 128 || ip.contains("\0") {
            return false
        }
        if let processPath = request.processPath,
           processPath.utf8.count > 4_096 || processPath.contains("\0") {
            return false
        }
        guard request.resolvedAddresses.count <= 64 else { return false }
        for address in request.resolvedAddresses {
            guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  address.utf8.count <= 128,
                  !address.contains("\0") else {
                return false
            }
        }
        guard request.customHosts.count <= 256 else { return false }
        for hostMapping in request.customHosts {
            guard hostMapping.domain.utf8.count <= 256,
                  hostMapping.ip.utf8.count <= 128,
                  !hostMapping.domain.contains("\0"),
                  !hostMapping.ip.contains("\0") else {
                return false
            }
            if hostMapping.isEnabled, (try? hostMapping.validated()) == nil {
                return false
            }
        }
        return true
    }

    public static func encode(
        request: ProxySelectionProviderRequest
    ) throws -> Data {
        let operation: UInt8
        let group: Data
        let member: Data
        let reserved: [UInt8]
        switch request {
        case let .snapshot(value):
            operation = 1
            group = try nameData(value)
            member = Data()
            reserved = [0, 0, 0]
        case let .select(value, selected):
            operation = 2
            group = try nameData(value)
            member = try nameData(selected)
            reserved = [0, 0, 0]
        case let .latency(value, url, timeoutMilliseconds, unifiedDelay):
            guard
                timeoutMilliseconds >= minimumLatencyTimeoutMilliseconds,
                timeoutMilliseconds <= maximumLatencyTimeoutMilliseconds
            else { throw ProxySelectionProviderMessageError.invalidLatency }
            operation = 3
            group = try nameData(value)
            member = try urlData(url)
            reserved = [
                UInt8((timeoutMilliseconds >> 16) & 0x7f) | (unifiedDelay ? 0 : 0x80),
                UInt8((timeoutMilliseconds >> 8) & 0xff),
                UInt8(timeoutMilliseconds & 0xff),
            ]
        case let .activeLatency(value, url, timeoutMilliseconds, unifiedDelay):
            guard
                timeoutMilliseconds >= minimumLatencyTimeoutMilliseconds,
                timeoutMilliseconds <= maximumLatencyTimeoutMilliseconds
            else { throw ProxySelectionProviderMessageError.invalidLatency }
            operation = 6
            group = try nameData(value)
            member = try urlData(url)
            reserved = [
                UInt8((timeoutMilliseconds >> 16) & 0x7f) | (unifiedDelay ? 0 : 0x80),
                UInt8((timeoutMilliseconds >> 8) & 0xff),
                UInt8(timeoutMilliseconds & 0xff),
            ]
        case let .telemetry(maximumConnections):
            guard
                maximumConnections > 0,
                Int(maximumConnections) <= NetworkTelemetryCodec.maximumConnections
            else { throw ProxySelectionProviderMessageError.malformed }
            operation = 4
            group = Data()
            member = Data()
            reserved = [
                0,
                UInt8((maximumConnections >> 8) & 0xff),
                UInt8(maximumConnections & 0xff),
            ]
        case .diagnostics:
            operation = 5
            group = Data()
            member = Data()
            reserved = [0, 0, 0]
        case let .setRoutingMode(mode):
            operation = 7
            group = Data()
            member = Data()
            reserved = [routingModeCode(mode), 0, 0]
        case .resetNetwork:
            operation = 8
            group = Data()
            member = Data()
            reserved = [0, 0, 0]
        case let .reloadProfile(payload):
            operation = 9
            group = payload
            member = Data()
            reserved = [0, 0, 0]
        case let .closeConnections(payload):
            guard ConnectionCloseRequestCodec.isValid(payload) else {
                throw ProxySelectionProviderMessageError.malformed
            }
            operation = 10
            group = payload
            member = Data()
            reserved = [0, 0, 0]
        case let .recentLog(maximumKilobytes):
            guard (1...maximumRecentLogKilobytes).contains(maximumKilobytes) else {
                throw ProxySelectionProviderMessageError.malformed
            }
            operation = 11
            group = Data()
            member = Data()
            reserved = [
                0,
                UInt8(maximumKilobytes >> 8),
                UInt8(maximumKilobytes & 0xff),
            ]
        case let .setDiagnosticLogLevel(level):
            operation = 12
            group = Data()
            member = Data()
            reserved = [UInt8(level.rawValue), 0, 0]
        case let .traceRoute(traceRequest):
            operation = 13
            group = try JSONEncoder().encode(traceRequest)
            member = Data()
            reserved = [0, 0, 0]
        case let .stageRoutingResourceChunk(chunk):
            guard !chunk.data.isEmpty,
                  chunk.data.count <= RoutingResourceTransferChunk.maximumChunkDataBytes,
                  chunk.totalChunks > 0,
                  chunk.chunkIndex < chunk.totalChunks,
                  chunk.totalBytes > 0,
                  chunk.totalBytes <= chunk.kind.maximumBytes else {
                throw ProxySelectionProviderMessageError.malformed
            }
            operation = 14
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            group = try encoder.encode(chunk)
            member = Data()
            reserved = [0, 0, 0]
        case .installedRoutingResourceDigests:
            operation = 15
            group = Data()
            member = Data()
            reserved = [0, 0, 0]
        case let .hotReloadRules(payload, reloadOutbounds):
            guard payload.count <= maximumMessageBytes - requestHeaderBytes else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            operation = 16
            group = payload
            member = Data()
            reserved = [reloadOutbounds ? 1 : 0, 0, 0]
        case let .setMITMConfig(payload):
            guard payload.count <= maximumMessageBytes - requestHeaderBytes else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            operation = 17
            group = payload
            member = Data()
            reserved = [0, 0, 0]
        case .httpCaptures:
            operation = 18
            group = Data()
            member = Data()
            reserved = [0, 0, 0]
        case .flushDNSCache:
            operation = 19
            group = Data()
            member = Data()
            reserved = [0, 0, 0]
        case .dnsQueries:
            operation = 20
            group = Data()
            member = Data()
            reserved = [0, 0, 0]
        case .mitmNotifications:
            operation = 21
            group = Data()
            member = Data()
            reserved = [0, 0, 0]
        }

        var output = Data(requestMagic)
        output.append(operation)
        output.append(contentsOf: reserved)
        appendUInt32(UInt32(group.count), to: &output)
        appendUInt32(UInt32(member.count), to: &output)
        output.append(group)
        output.append(member)
        guard output.count <= maximumMessageBytes else {
            throw ProxySelectionProviderMessageError.tooLarge
        }
        return output
    }

    public static func decodeRequest(
        _ data: Data
    ) throws -> ProxySelectionProviderRequest {
        guard
            data.count >= requestHeaderBytes,
            data.count <= maximumMessageBytes
        else { throw ProxySelectionProviderMessageError.tooLarge }
        let bytes = [UInt8](data)
        guard
            Array(bytes[0..<4]) == requestMagic,
            let groupLength = readUInt32(bytes, at: 8),
            let memberLength = readUInt32(bytes, at: 12)
        else { throw ProxySelectionProviderMessageError.malformed }

        let groupStart = requestHeaderBytes
        let memberStart = try checkedEnd(
            start: groupStart,
            length: groupLength,
            limit: bytes.count
        )
        let end = try checkedEnd(
            start: memberStart,
            length: memberLength,
            limit: bytes.count
        )
        guard end == bytes.count else {
            throw ProxySelectionProviderMessageError.malformed
        }
        switch bytes[4] {
        case 1:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                memberLength == 0
            else {
                throw ProxySelectionProviderMessageError.malformed
            }
            return .snapshot(group: try name(bytes[groupStart..<memberStart]))
        case 2:
            guard bytes[5] == 0, bytes[6] == 0, bytes[7] == 0 else {
                throw ProxySelectionProviderMessageError.malformed
            }
            return .select(
                group: try name(bytes[groupStart..<memberStart]),
                member: try name(bytes[memberStart..<end])
            )
        case 3, 6:
            let unifiedDelay = (bytes[5] & 0x80) == 0
            let timeoutMilliseconds = UInt32(bytes[5] & 0x7f) << 16
                | UInt32(bytes[6]) << 8
                | UInt32(bytes[7])
            guard
                timeoutMilliseconds >= minimumLatencyTimeoutMilliseconds,
                timeoutMilliseconds <= maximumLatencyTimeoutMilliseconds
            else { throw ProxySelectionProviderMessageError.invalidLatency }
            let group = try name(bytes[groupStart..<memberStart])
            let url = try url(bytes[memberStart..<end])
            return bytes[4] == 3
                ? .latency(
                    group: group,
                    url: url,
                    timeoutMilliseconds: timeoutMilliseconds,
                    unifiedDelay: unifiedDelay
                )
                : .activeLatency(
                    group: group,
                    url: url,
                    timeoutMilliseconds: timeoutMilliseconds,
                    unifiedDelay: unifiedDelay
                )
        case 4:
            let maximumConnections = UInt16(bytes[6]) << 8 | UInt16(bytes[7])
            guard
                bytes[5] == 0,
                groupLength == 0,
                memberLength == 0,
                maximumConnections > 0,
                Int(maximumConnections) <= NetworkTelemetryCodec.maximumConnections
            else { throw ProxySelectionProviderMessageError.malformed }
            return .telemetry(maximumConnections: maximumConnections)
        case 5:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                groupLength == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            return .diagnostics
        case 7:
            guard
                bytes[6] == 0,
                bytes[7] == 0,
                groupLength == 0,
                memberLength == 0,
                let mode = routingMode(code: bytes[5])
            else { throw ProxySelectionProviderMessageError.malformed }
            return .setRoutingMode(mode)
        case 8:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                groupLength == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            return .resetNetwork
        case 9:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            let payload = Data(bytes[groupStart..<memberStart])
            return .reloadProfile(payload)
        case 10:
            let payload = Data(bytes[groupStart..<memberStart])
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                memberLength == 0,
                ConnectionCloseRequestCodec.isValid(payload)
            else { throw ProxySelectionProviderMessageError.malformed }
            return .closeConnections(payload)
        case 11:
            let maximumKilobytes = UInt16(bytes[6]) << 8 | UInt16(bytes[7])
            guard
                bytes[5] == 0,
                groupLength == 0,
                memberLength == 0,
                (1...maximumRecentLogKilobytes).contains(maximumKilobytes)
            else { throw ProxySelectionProviderMessageError.malformed }
            return .recentLog(maximumKilobytes: maximumKilobytes)
        case 12:
            guard
                bytes[6] == 0,
                bytes[7] == 0,
                groupLength == 0,
                memberLength == 0,
                let level = DiagnosticLogLevel(rawValue: Int(bytes[5]))
            else { throw ProxySelectionProviderMessageError.malformed }
            return .setDiagnosticLogLevel(level)
        case 13:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                memberLength == 0,
                groupLength <= 256 * 1_024
            else { throw ProxySelectionProviderMessageError.malformed }
            let payload = Data(bytes[groupStart..<memberStart])
            guard let traceRequest = try? JSONDecoder().decode(RouteTraceRequest.self, from: payload),
                  Self.isValidRouteTraceRequest(traceRequest) else {
                throw ProxySelectionProviderMessageError.malformed
            }
            return .traceRoute(traceRequest)
        case 14:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                memberLength == 0,
                groupLength > 0,
                Int(groupLength) <= maximumMessageBytes - requestHeaderBytes
            else { throw ProxySelectionProviderMessageError.malformed }
            let payload = Data(bytes[groupStart..<memberStart])
            guard let chunk = try? PropertyListDecoder().decode(
                RoutingResourceTransferChunk.self,
                from: payload
            ),
            !chunk.data.isEmpty,
            chunk.data.count <= RoutingResourceTransferChunk.maximumChunkDataBytes,
            chunk.totalChunks > 0,
            chunk.chunkIndex < chunk.totalChunks,
            chunk.totalBytes > 0,
            chunk.totalBytes <= chunk.kind.maximumBytes else {
                throw ProxySelectionProviderMessageError.malformed
            }
            return .stageRoutingResourceChunk(chunk)
        case 15:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                groupLength == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            return .installedRoutingResourceDigests
        case 16:
            guard
                bytes[5] <= 1,
                bytes[6] == 0,
                bytes[7] == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            let payload = Data(bytes[groupStart..<memberStart])
            return .hotReloadRules(payload, reloadOutbounds: bytes[5] == 1)
        case 17:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            let payload = Data(bytes[groupStart..<memberStart])
            return .setMITMConfig(payload)
        case 18:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                groupLength == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            return .httpCaptures
        case 19:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                groupLength == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            return .flushDNSCache
        case 20:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                groupLength == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            return .dnsQueries
        case 21:
            guard
                bytes[5] == 0,
                bytes[6] == 0,
                bytes[7] == 0,
                groupLength == 0,
                memberLength == 0
            else { throw ProxySelectionProviderMessageError.malformed }
            return .mitmNotifications
        default:
            throw ProxySelectionProviderMessageError.malformed
        }
    }

    public static func encode(
        response: ProxySelectionProviderResponse
    ) throws -> Data {
        switch response {
        case let .failure(failure):
            var output = Data(responseMagic)
            output.append(2)
            output.append(failure.rawValue)
            output.append(contentsOf: [0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(0, to: &output)
            return output
        case let .snapshot(snapshot):
            guard snapshot.members.count <= maximumMemberCount else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            let memberData = try snapshot.members.map(nameData)
            let selectedIndex: UInt32
            if let selected = snapshot.selectedMember {
                guard let index = snapshot.members.firstIndex(of: selected) else {
                    throw ProxySelectionProviderMessageError.invalidSnapshot
                }
                selectedIndex = UInt32(index)
            } else {
                selectedIndex = noSelection
            }

            var output = Data(responseMagic)
            output.append(1)
            output.append(0)
            output.append(contentsOf: [0, 0])
            appendUInt32(selectedIndex, to: &output)
            appendUInt32(UInt32(memberData.count), to: &output)
            for value in memberData {
                appendUInt32(UInt32(value.count), to: &output)
                output.append(value)
                guard output.count <= maximumMessageBytes else {
                    throw ProxySelectionProviderMessageError.tooLarge
                }
            }
            return output
        case let .latency(state):
            guard state.results.count <= maximumMemberCount else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            let resultData = try state.results.map { result in
                (try nameData(result.member), result.delayMilliseconds)
            }
            var output = Data(responseMagic)
            output.append(3)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(UInt32(resultData.count), to: &output)
            for (member, delay) in resultData {
                appendUInt32(UInt32(member.count), to: &output)
                output.append(member)
                appendUInt32(delay ?? UInt32.max, to: &output)
                guard output.count <= maximumMessageBytes else {
                    throw ProxySelectionProviderMessageError.tooLarge
                }
            }
            return output
        case let .telemetry(snapshot):
            let payload = try NetworkTelemetryCodec.encode(snapshot)
            var output = Data(responseMagic)
            output.append(4)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(UInt32(snapshot.connections.count), to: &output)
            output.append(payload)
            guard output.count <= maximumMessageBytes else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            return output
        case let .diagnostics(snapshot):
            var output = Data(responseMagic)
            output.append(5)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(diagnosticCounterCount + (snapshot.dataPlane == nil ? 0 : 6), to: &output)
            for value in [
                snapshot.startupFailureCount,
                snapshot.networkSettingsFailureCount,
                snapshot.invalidControlRequestCount,
                snapshot.unavailableControlRequestCount,
                snapshot.rejectedControlRequestCount,
                snapshot.oversizedControlResponseCount,
                snapshot.internalControlFailureCount,
                snapshot.flowAdmissionFailureCount,
            ] {
                appendUInt64(value, to: &output)
            }
            if let dataPlane = snapshot.dataPlane {
                for value in dataPlane.values { appendUInt64(value, to: &output) }
            }
            return output
        case let .routingMode(mode):
            var output = Data(responseMagic)
            output.append(6)
            output.append(routingModeCode(mode))
            output.append(contentsOf: [0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(0, to: &output)
            return output
        case .networkReset:
            var output = Data(responseMagic)
            output.append(7)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(0, to: &output)
            return output
        case .profileReloaded:
            var output = Data(responseMagic)
            output.append(8)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(0, to: &output)
            return output
        case let .connectionsClosed(count):
            var output = Data(responseMagic)
            output.append(9)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(count, to: &output)
            return output
        case let .recentLog(text):
            guard text.count <= Int(maximumRecentLogKilobytes) * 1_024 else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            var output = Data(responseMagic)
            output.append(10)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(UInt32(text.count), to: &output)
            output.append(text)
            return output
        case .diagnosticLogLevelApplied:
            var output = Data(responseMagic)
            output.append(11)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(0, to: &output)
            return output
        case let .traceRoute(result):
            let payload = try JSONEncoder().encode(result)
            guard responseHeaderBytes + payload.count <= maximumMessageBytes else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            var output = Data(responseMagic)
            output.append(12)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(UInt32(payload.count), to: &output)
            output.append(payload)
            return output
        case .routingResourceChunkStaged:
            var output = Data(responseMagic)
            output.append(13)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(0, to: &output)
            return output
        case let .routingResourceDigests(digests):
            let rawMap = Dictionary(uniqueKeysWithValues: digests.map { ($0.key.rawValue, $0.value) })
            let payload = try JSONEncoder().encode(rawMap)
            guard responseHeaderBytes + payload.count <= maximumMessageBytes else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            var output = Data(responseMagic)
            output.append(14)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(UInt32(payload.count), to: &output)
            output.append(payload)
            return output
        case .mitmConfigApplied:
            var output = Data(responseMagic)
            output.append(15)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(0, to: &output)
            return output
        case let .httpCaptures(payload):
            guard responseHeaderBytes + payload.count <= maximumMessageBytes else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            var output = Data(responseMagic)
            output.append(16)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(UInt32(payload.count), to: &output)
            output.append(payload)
            return output
        case let .dnsQueries(payload):
            guard responseHeaderBytes + payload.count <= maximumMessageBytes else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            var output = Data(responseMagic)
            output.append(18)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(UInt32(payload.count), to: &output)
            output.append(payload)
            return output
        case let .mitmNotifications(payload):
            guard responseHeaderBytes + payload.count <= maximumMessageBytes else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            var output = Data(responseMagic)
            output.append(19)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(UInt32(payload.count), to: &output)
            output.append(payload)
            return output
        case .dnsCacheFlushed:
            var output = Data(responseMagic)
            output.append(17)
            output.append(contentsOf: [0, 0, 0])
            appendUInt32(noSelection, to: &output)
            appendUInt32(0, to: &output)
            return output
        }
    }

    public static func decodeResponse(
        _ data: Data,
        for _: ProxySelectionProviderRequest
    ) throws -> ProxySelectionProviderResponse {
        try decodeResponse(data)
    }

    public static func decodeResponse(
        _ data: Data
    ) throws -> ProxySelectionProviderResponse {
        guard
            data.count >= responseHeaderBytes,
            data.count <= maximumMessageBytes
        else { throw ProxySelectionProviderMessageError.tooLarge }
        let bytes = [UInt8](data)
        guard
            Array(bytes[0..<4]) == responseMagic,
            bytes[6] == 0,
            bytes[7] == 0,
            let selectedIndex = readUInt32(bytes, at: 8),
            let memberCount = readUInt32(bytes, at: 12)
        else { throw ProxySelectionProviderMessageError.malformed }

        switch bytes[4] {
        case 2:
            guard
                data.count == responseHeaderBytes,
                selectedIndex == noSelection,
                memberCount == 0,
                let failure = ProxySelectionProviderFailure(rawValue: bytes[5])
            else { throw ProxySelectionProviderMessageError.malformed }
            return .failure(failure)
        case 1:
            guard
                bytes[5] == 0,
                memberCount <= maximumMemberCount
            else { throw ProxySelectionProviderMessageError.invalidSnapshot }
        case 3:
            guard
                bytes[5] == 0,
                selectedIndex == noSelection,
                memberCount <= maximumMemberCount
            else { throw ProxySelectionProviderMessageError.invalidLatency }
        case 4:
            guard
                bytes[5] == 0,
                selectedIndex == noSelection,
                Int(memberCount) <= NetworkTelemetryCodec.maximumConnections
            else { throw ProxySelectionProviderMessageError.malformed }
        case 5:
            guard
                bytes[5] == 0,
                selectedIndex == noSelection,
                memberCount == diagnosticCounterCount || memberCount == diagnosticCounterCount + 6,
                data.count == responseHeaderBytes
                    + Int(memberCount) * MemoryLayout<UInt64>.size
            else { throw ProxySelectionProviderMessageError.malformed }
        case 6:
            guard
                selectedIndex == noSelection,
                memberCount == 0,
                data.count == responseHeaderBytes,
                routingMode(code: bytes[5]) != nil
            else { throw ProxySelectionProviderMessageError.malformed }
        case 7, 8, 11, 13, 15, 17:
            guard
                bytes[5] == 0,
                selectedIndex == noSelection,
                memberCount == 0,
                data.count == responseHeaderBytes
            else { throw ProxySelectionProviderMessageError.malformed }
        case 9:
            guard
                bytes[5] == 0,
                selectedIndex == noSelection,
                data.count == responseHeaderBytes
            else { throw ProxySelectionProviderMessageError.malformed }
        case 10:
            guard
                bytes[5] == 0,
                selectedIndex == noSelection,
                memberCount <= UInt32(maximumRecentLogKilobytes) * 1_024,
                data.count == responseHeaderBytes + Int(memberCount)
            else { throw ProxySelectionProviderMessageError.malformed }
        case 12, 14, 16, 18, 19:
            guard
                bytes[5] == 0,
                selectedIndex == noSelection,
                Int(memberCount) <= maximumMessageBytes - responseHeaderBytes,
                data.count == responseHeaderBytes + Int(memberCount)
            else { throw ProxySelectionProviderMessageError.malformed }
        default:
            throw ProxySelectionProviderMessageError.malformed
        }

        var offset = responseHeaderBytes
        if bytes[4] == 19 {
            return .mitmNotifications(Data(bytes[responseHeaderBytes...]))
        }
        if bytes[4] == 18 {
            return .dnsQueries(Data(bytes[responseHeaderBytes...]))
        }
        if bytes[4] == 17 {
            return .dnsCacheFlushed
        }
        if bytes[4] == 16 {
            return .httpCaptures(Data(bytes[responseHeaderBytes...]))
        }
        if bytes[4] == 15 {
            return .mitmConfigApplied
        }
        if bytes[4] == 14 {
            let payload = Data(bytes[responseHeaderBytes...])
            guard let rawMap = try? JSONDecoder().decode([String: String].self, from: payload) else {
                throw ProxySelectionProviderMessageError.malformed
            }
            var decoded: [RoutingResourceKind: String] = [:]
            for (rawKey, digest) in rawMap {
                guard let kind = RoutingResourceKind(rawValue: rawKey) else {
                    throw ProxySelectionProviderMessageError.malformed
                }
                decoded[kind] = digest
            }
            return .routingResourceDigests(decoded)
        }
        if bytes[4] == 13 {
            return .routingResourceChunkStaged
        }
        if bytes[4] == 12 {
            let payload = Data(bytes[responseHeaderBytes...])
            guard let result = try? JSONDecoder().decode(RouteTraceResult.self, from: payload) else {
                throw ProxySelectionProviderMessageError.malformed
            }
            return .traceRoute(result)
        }
        if bytes[4] == 11 {
            return .diagnosticLogLevelApplied
        }
        if bytes[4] == 10 {
            return .recentLog(Data(bytes[responseHeaderBytes...]))
        }
        if bytes[4] == 9 {
            return .connectionsClosed(memberCount)
        }
        if bytes[4] == 8 {
            return .profileReloaded
        }
        if bytes[4] == 7 {
            return .networkReset
        }
        if bytes[4] == 6 {
            guard let mode = routingMode(code: bytes[5]) else {
                throw ProxySelectionProviderMessageError.malformed
            }
            return .routingMode(mode)
        }
        if bytes[4] == 5 {
            var counters: [UInt64] = []
            counters.reserveCapacity(Int(memberCount))
            for _ in 0..<memberCount {
                guard let value = readUInt64(bytes, at: offset) else {
                    throw ProxySelectionProviderMessageError.malformed
                }
                counters.append(value)
                offset += MemoryLayout<UInt64>.size
            }
            guard offset == bytes.count else {
                throw ProxySelectionProviderMessageError.malformed
            }
            return .diagnostics(
                ProviderDiagnosticSnapshot(
                    startupFailureCount: counters[0],
                    networkSettingsFailureCount: counters[1],
                    invalidControlRequestCount: counters[2],
                    unavailableControlRequestCount: counters[3],
                    rejectedControlRequestCount: counters[4],
                    oversizedControlResponseCount: counters[5],
                    internalControlFailureCount: counters[6],
                    flowAdmissionFailureCount: counters[7],
                    dataPlane: memberCount == diagnosticCounterCount + 6
                        ? try DataPlaneDiagnosticSnapshot(selectedValues: Array(counters[8..<14]))
                        : nil
                )
            )
        }
        if bytes[4] == 4 {
            let snapshot: NetworkTelemetrySnapshot
            do {
                snapshot = try NetworkTelemetryCodec.decode(
                    Data(bytes[responseHeaderBytes...])
                )
            } catch {
                throw ProxySelectionProviderMessageError.malformed
            }
            guard snapshot.connections.count == Int(memberCount) else {
                throw ProxySelectionProviderMessageError.malformed
            }
            return .telemetry(snapshot)
        }
        if bytes[4] == 3 {
            var results: [ProxyLatencyResult] = []
            results.reserveCapacity(Int(memberCount))
            for _ in 0..<memberCount {
                guard let length = readUInt32(bytes, at: offset) else {
                    throw ProxySelectionProviderMessageError.invalidLatency
                }
                offset += 4
                let end = try checkedEnd(
                    start: offset,
                    length: length,
                    limit: bytes.count
                )
                let member = try name(bytes[offset..<end])
                guard let delay = readUInt32(bytes, at: end) else {
                    throw ProxySelectionProviderMessageError.invalidLatency
                }
                offset = end + 4
                results.append(
                    ProxyLatencyResult(
                        member: member,
                        delayMilliseconds: delay == UInt32.max ? nil : delay
                    )
                )
            }
            guard offset == bytes.count else {
                throw ProxySelectionProviderMessageError.invalidLatency
            }
            return .latency(ProxyLatencyState(results: results))
        }
        var members: [String] = []
        members.reserveCapacity(Int(memberCount))
        for _ in 0..<memberCount {
            guard let length = readUInt32(bytes, at: offset) else {
                throw ProxySelectionProviderMessageError.invalidSnapshot
            }
            offset += 4
            let end = try checkedEnd(
                start: offset,
                length: length,
                limit: bytes.count
            )
            members.append(try name(bytes[offset..<end]))
            offset = end
        }
        guard offset == bytes.count else {
            throw ProxySelectionProviderMessageError.invalidSnapshot
        }
        let selected: String?
        if selectedIndex == noSelection {
            selected = nil
        } else {
            guard Int(selectedIndex) < members.count else {
                throw ProxySelectionProviderMessageError.invalidSnapshot
            }
            selected = members[Int(selectedIndex)]
        }
        return .snapshot(
            ProxySelectionState(selectedMember: selected, members: members)
        )
    }

    private static func nameData(_ value: String) throws -> Data {
        guard
            let data = value.data(using: .utf8),
            (1...maximumNameBytes).contains(data.count),
            !data.contains(0)
        else { throw ProxySelectionProviderMessageError.invalidName }
        return data
    }

    private static func routingModeCode(_ mode: RoutingMode) -> UInt8 {
        switch mode {
        case .rule: 0
        case .global: 1
        case .direct: 2
        }
    }

    private static func routingMode(code: UInt8) -> RoutingMode? {
        switch code {
        case 0: .rule
        case 1: .global
        case 2: .direct
        default: nil
        }
    }

    private static func name(_ bytes: ArraySlice<UInt8>) throws -> String {
        guard
            (1...maximumNameBytes).contains(bytes.count),
            !bytes.contains(0),
            let value = String(bytes: bytes, encoding: .utf8)
        else { throw ProxySelectionProviderMessageError.invalidName }
        return value
    }

    private static func urlData(_ value: String) throws -> Data {
        guard
            let data = value.data(using: .utf8),
            (1...maximumURLBytes).contains(data.count),
            !data.contains(0),
            value.hasPrefix("https://") || value.hasPrefix("http://")
        else { throw ProxySelectionProviderMessageError.invalidLatency }
        return data
    }

    private static func url(_ bytes: ArraySlice<UInt8>) throws -> String {
        guard
            (1...maximumURLBytes).contains(bytes.count),
            !bytes.contains(0),
            let value = String(bytes: bytes, encoding: .utf8),
            value.hasPrefix("https://") || value.hasPrefix("http://")
        else { throw ProxySelectionProviderMessageError.invalidLatency }
        return value
    }

    private static func checkedEnd(
        start: Int,
        length: UInt32,
        limit: Int
    ) throws -> Int {
        let (end, overflow) = start.addingReportingOverflow(Int(length))
        guard !overflow, end <= limit else {
            throw ProxySelectionProviderMessageError.malformed
        }
        return end
    }

    private static func appendUInt32(_ value: UInt32, to data: inout Data) {
        data.append(UInt8((value >> 24) & 0xff))
        data.append(UInt8((value >> 16) & 0xff))
        data.append(UInt8((value >> 8) & 0xff))
        data.append(UInt8(value & 0xff))
    }

    private static func appendUInt64(_ value: UInt64, to data: inout Data) {
        data.append(UInt8((value >> 56) & 0xff))
        data.append(UInt8((value >> 48) & 0xff))
        data.append(UInt8((value >> 40) & 0xff))
        data.append(UInt8((value >> 32) & 0xff))
        data.append(UInt8((value >> 24) & 0xff))
        data.append(UInt8((value >> 16) & 0xff))
        data.append(UInt8((value >> 8) & 0xff))
        data.append(UInt8(value & 0xff))
    }

    private static func readUInt32(
        _ bytes: [UInt8],
        at offset: Int
    ) -> UInt32? {
        guard offset >= 0, offset + 4 <= bytes.count else { return nil }
        return UInt32(bytes[offset]) << 24
            | UInt32(bytes[offset + 1]) << 16
            | UInt32(bytes[offset + 2]) << 8
            | UInt32(bytes[offset + 3])
    }

    private static func readUInt64(
        _ bytes: [UInt8],
        at offset: Int
    ) -> UInt64? {
        guard offset >= 0, offset + 8 <= bytes.count else { return nil }
        return UInt64(bytes[offset]) << 56
            | UInt64(bytes[offset + 1]) << 48
            | UInt64(bytes[offset + 2]) << 40
            | UInt64(bytes[offset + 3]) << 32
            | UInt64(bytes[offset + 4]) << 24
            | UInt64(bytes[offset + 5]) << 16
            | UInt64(bytes[offset + 6]) << 8
            | UInt64(bytes[offset + 7])
    }
}

/// Lightweight payload sent over the bounded IPC message channel to reload an
/// active profile in-place without tearing down the virtual tunnel interface or
/// resetting active sockets.
///
/// Routing resource databases (`Country.mmdb`, `GeoSite.dat`) are deliberately
/// excluded from this wire payload to keep IPC transmissions well below the
/// 128 KB Jetsam/IPC boundary. The provider retrieves existing verified
/// resources from its local runtime store.
public struct ReloadProfilePayload: Codable, Equatable, Sendable {
    public let profileYAML: String
    public let routingMode: RoutingMode
    public let bypassPolicy: BypassPolicy
    public let dnsPolicy: DNSRuntimePolicy
    public let proxySelections: [String: String]
    public let diagnosticLogLevel: DiagnosticLogLevel?
    public let routingResources: [RoutingResourceKind: Data]?

    public init(
        profileYAML: String,
        routingMode: RoutingMode,
        bypassPolicy: BypassPolicy,
        dnsPolicy: DNSRuntimePolicy,
        proxySelections: [String: String],
        diagnosticLogLevel: DiagnosticLogLevel? = nil,
        routingResources: [RoutingResourceKind: Data]? = nil
    ) {
        self.profileYAML = profileYAML
        self.routingMode = routingMode
        self.bypassPolicy = bypassPolicy
        self.dnsPolicy = dnsPolicy
        self.proxySelections = proxySelections
        self.diagnosticLogLevel = diagnosticLogLevel
        self.routingResources = routingResources?.isEmpty == true ? nil : routingResources
    }

    enum CodingKeys: String, CodingKey {
        case profileYAML
        case routingMode
        case bypassPolicy
        case dnsPolicy
        case proxySelections
        case diagnosticLogLevel
        case routingResources
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        profileYAML = try container.decode(String.self, forKey: .profileYAML)
        routingMode = try container.decode(RoutingMode.self, forKey: .routingMode)
        bypassPolicy = try container.decode(BypassPolicy.self, forKey: .bypassPolicy)
        dnsPolicy = try container.decode(DNSRuntimePolicy.self, forKey: .dnsPolicy)
        proxySelections = try container.decode([String: String].self, forKey: .proxySelections)
        diagnosticLogLevel = try container.decodeIfPresent(DiagnosticLogLevel.self, forKey: .diagnosticLogLevel)
        routingResources = try container.decodeIfPresent([RoutingResourceKind: Data].self, forKey: .routingResources)
    }
}

public enum ReloadProfilePayloadCodec {
    public static let maximumPayloadBytes = 512 * 1_024
    public static let maximumDecodedBytes = 16 * 1_024 * 1_024
    private static let compressedMagic = Data([0x41, 0x52, 0x5A, 0x31]) // "ARZ1"

    public static func encode(_ payload: ReloadProfilePayload) throws -> Data {
        do {
            return try encodeSingle(payload)
        } catch ProxySelectionProviderMessageError.tooLarge where payload.routingResources != nil {
            // Large routing databases are staged via `.stageRoutingResourceChunk`;
            // strip inline copies if they exceed the single-message reload frame.
            let stripped = ReloadProfilePayload(
                profileYAML: payload.profileYAML,
                routingMode: payload.routingMode,
                bypassPolicy: payload.bypassPolicy,
                dnsPolicy: payload.dnsPolicy,
                proxySelections: payload.proxySelections,
                diagnosticLogLevel: payload.diagnosticLogLevel,
                routingResources: nil
            )
            return try encodeSingle(stripped)
        }
    }

    private static func encodeSingle(_ payload: ReloadProfilePayload) throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(payload)
        guard data.count <= maximumDecodedBytes else {
            throw ProxySelectionProviderMessageError.tooLarge
        }
        if data.count <= maximumPayloadBytes {
            return data
        }
        let compressed = try (data as NSData).compressed(using: .zlib) as Data
        var framed = compressedMagic
        framed.append(compressed)
        guard framed.count <= maximumPayloadBytes else {
            throw ProxySelectionProviderMessageError.tooLarge
        }
        return framed
    }

    public static func decode(_ data: Data) throws -> ReloadProfilePayload {
        guard data.count <= maximumPayloadBytes else {
            throw ProxySelectionProviderMessageError.tooLarge
        }
        let plistData: Data
        if data.starts(with: compressedMagic) {
            let compressedBody = Data(data.dropFirst(compressedMagic.count))
            let decompressed = try (compressedBody as NSData).decompressed(using: .zlib) as Data
            guard decompressed.count <= maximumDecodedBytes else {
                throw ProxySelectionProviderMessageError.tooLarge
            }
            plistData = decompressed
        } else {
            plistData = data
        }
        return try PropertyListDecoder().decode(
            ReloadProfilePayload.self,
            from: plistData
        )
    }
}
