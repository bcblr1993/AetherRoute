import AetherRouteKit
import Foundation
import Network
@preconcurrency import NetworkExtension
import OSLog

private enum NativeFlowRuntimeLog {
    static let log = DiagnosticLogCenter.current.log(
        category: "transparent-native-flow"
    )
}

/// Stable, privacy-preserving translation of NetworkExtension failures. Error
/// descriptions can contain endpoint or profile details, so only the numeric
/// framework code crosses into the data-plane state machine.
public enum NetworkExtensionFlowErrorMapper {
    public static func map(_ error: any Error) -> FlowIOError {
        let value = error as NSError
        guard
            value.domain == NEAppProxyErrorDomain,
            let code = NEAppProxyFlowError.Code(rawValue: value.code)
        else {
            return .transport("NetworkExtension operation failed")
        }

        switch code {
        case .aborted:
            return .cancelled
        case .notConnected, .peerReset, .hostUnreachable, .refused, .timedOut:
            return .closed
        default:
            return .transport("NetworkExtension error \(value.code)")
        }
    }

    public static var refused: any Error {
        NEAppProxyFlowError(.refused)
    }

    public static var aborted: any Error {
        NEAppProxyFlowError(.aborted)
    }
}

/// Every call that touches one `NEAppProxyFlow` is issued by the same serial
/// executor. This is the runtime basis for the `@unchecked Sendable` wrappers:
/// Swift callers may arrive concurrently, while the Apple object never does.
final class NetworkExtensionFlowExecutor: @unchecked Sendable {
    private static let sharedQueues: [DispatchQueue] = (0..<32).map { index in
        DispatchQueue(
            label: "com.example.aetherroute.transparent-proxy.apple-flow.\(index)",
            qos: .userInitiated
        )
    }
    private static let indexLock = NSLock()
    private static nonisolated(unsafe) var nextQueueIndex = 0

    private let queue: DispatchQueue

    init(label _: String = "com.example.aetherroute.flow") {
        let slot = Self.indexLock.withLock { () -> Int in
            let current = Self.nextQueueIndex
            Self.nextQueueIndex = (current &+ 1) % Self.sharedQueues.count
            return current
        }
        queue = Self.sharedQueues[slot]
    }

    func execute(_ operation: @escaping @Sendable () -> Void) {
        queue.async(execute: operation)
    }
}

protocol NativeTCPFlowPrimitive: AnyObject, Sendable {
    func readData(
        completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void
    )
    func write(
        _ data: Data,
        withCompletionHandler completionHandler: @escaping @Sendable ((any Error)?) -> Void
    )
    func closeReadWithError(_ error: (any Error)?)
    func closeWriteWithError(_ error: (any Error)?)
}

private final class LiveNativeTCPFlowPrimitive:
    NativeTCPFlowPrimitive,
    @unchecked Sendable
{
    private let flow: NEAppProxyTCPFlow

    init(flow: NEAppProxyTCPFlow) {
        self.flow = flow
    }

    func readData(
        completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void
    ) {
        flow.readData(completionHandler: completionHandler)
    }

    func write(
        _ data: Data,
        withCompletionHandler completionHandler: @escaping @Sendable ((any Error)?) -> Void
    ) {
        flow.write(data, withCompletionHandler: completionHandler)
    }

    func closeReadWithError(_ error: (any Error)?) {
        flow.closeReadWithError(error)
    }

    func closeWriteWithError(_ error: (any Error)?) {
        flow.closeWriteWithError(error)
    }
}

/// Concrete Apple-side access for the bounded TCP adapter. It performs no
/// routing itself and never opens the flow; the provider keeps the required
/// create -> retain -> open -> activate ordering.
final class NetworkExtensionTCPFlowAccess:
    AppleTCPFlowAccess,
    @unchecked Sendable
{
    private let flow: any NativeTCPFlowPrimitive
    private let executor: NetworkExtensionFlowExecutor
    private let drainGate = NativeFlowDrainGate()
    // A terminal callback may arrive while a write is queued ahead of
    // its completion handler. Publish only terminal errors here. Clean EOF
    // leaves the reverse direction writable until finishWriting().
    private let terminalLock = NSLock()
    private var terminalObserved = false

    private func observeTerminal(_ error: (any Error)?) {
        guard let error, Self.isTerminalFlowError(error) else { return }
        terminalLock.withLock { terminalObserved = true }
    }

    // All flow close flags below are strictly confined to `executor`'s serial queue.
    private var isWriteClosed = false
    private var isReadClosed = false
    private var didCloseRead = false
    private var didCloseWrite = false
    private var cleanWriteClose = false

    convenience init(
        flow: NEAppProxyTCPFlow,
        executor: NetworkExtensionFlowExecutor
    ) {
        self.init(
            primitive: LiveNativeTCPFlowPrimitive(flow: flow),
            executor: executor
        )
    }

    init(
        primitive: any NativeTCPFlowPrimitive,
        executor: NetworkExtensionFlowExecutor
    ) {
        self.flow = primitive
        self.executor = executor
    }

    private static func isPeerClosedCode(_ code: Int) -> Bool {
        code == NEAppProxyFlowError.notConnected.rawValue
            || code == NEAppProxyFlowError.peerReset.rawValue
    }

    private static func isTerminalFlowError(_ error: any Error) -> Bool {
        switch NetworkExtensionFlowErrorMapper.map(error) {
        case .closed, .cancelled:
            return true
        case .invalidData, .transport:
            return false
        }
    }

    public func readData(
        completion: @escaping @Sendable (
            Result<Data?, FlowIOError>
        ) -> Void
    ) {
        executor.execute { [self] in
            guard drainGate.beginOperation() else {
                completion(.failure(.cancelled))
                return
            }
            let once = NativeOperationOnce()
            flow.readData { data, error in
                once.run { [self] in
                    observeTerminal(error)
                    executor.execute { [self] in
                        if let error {
                            let code = (error as NSError).code
                            let mapped = NetworkExtensionFlowErrorMapper.map(error)
                            if Self.isTerminalFlowError(error) {
                                isReadClosed = true
                                isWriteClosed = true
                                cleanWriteClose = true
                            }
                            if Self.isPeerClosedCode(code) || mapped == .cancelled {
                                NativeFlowRuntimeLog.log.verbose(
                                    "stage=tcpNativeRead peerClosed code=\(code)"
                                )
                            } else {
                                NativeFlowRuntimeLog.log.failure(
                                    "stage=tcpNativeRead failed code=\(code)"
                                )
                            }
                            completion(.failure(mapped))
                        } else {
                            let isEOF = data == nil || data?.isEmpty == true
                            if isEOF {
                                isReadClosed = true
                                if !didCloseRead {
                                    didCloseRead = true
                                    flow.closeReadWithError(nil)
                                }
                            }
                            NativeFlowRuntimeLog.log.verbose(
                                "stage=tcpNativeRead success bytes=\(data?.count ?? 0) eof=\(isEOF)"
                            )
                            completion(.success(data))
                        }
                        completeOperation()
                    }
                }
            }
        }
    }

    public func writeData(
        _ data: Data,
        completion: @escaping @Sendable (
            Result<Void, FlowIOError>
        ) -> Void
    ) {
        executor.execute { [self] in
            guard drainGate.beginOperation() else {
                completion(.failure(.cancelled))
                return
            }
            if isWriteClosed || terminalLock.withLock({ terminalObserved }) {
                DiagnosticFlowOpenObserver.shared.record(.tcpWriteSuppressed)
                completion(.failure(.closed))
                completeOperation()
                return
            }
            NativeFlowRuntimeLog.log.verbose(
                "stage=tcpNativeWrite submit bytes=\(data.count)"
            )
            let once = NativeOperationOnce()
            flow.write(data) { error in
                once.run { [self] in
                    observeTerminal(error)
                    executor.execute { [self] in
                        if let error {
                            // A client that closed its socket before the reply
                            // arrived is ordinary traffic, not a fault. Logging it
                            // at failure level buried real errors under hundreds of
                            // routine disconnects during a normal browsing session.
                            let code = (error as NSError).code
                            let mapped = NetworkExtensionFlowErrorMapper.map(error)
                            if Self.isTerminalFlowError(error) {
                                isWriteClosed = true
                                cleanWriteClose = true
                            }
                            if Self.isPeerClosedCode(code) {
                                NativeFlowRuntimeLog.log.verbose(
                                    "stage=tcpNativeWrite peerClosed code=\(code)"
                                )
                            } else {
                                NativeFlowRuntimeLog.log.failure(
                                    "stage=tcpNativeWrite failed code=\(code)"
                                )
                            }
                            completion(.failure(mapped))
                        } else {
                            NativeFlowRuntimeLog.log.verbose(
                                "stage=tcpNativeWrite success bytes=\(data.count)"
                            )
                            completion(.success(()))
                        }
                        completeOperation()
                    }
                }
            }
        }
    }

    public func finishWriting() {
        executor.execute { [self] in
            isWriteClosed = true
            cleanWriteClose = true
            guard drainGate.beginOperation() else { return }
            NativeFlowRuntimeLog.log.verbose("stage=tcpNativeFinishWrite")
            if !didCloseWrite {
                didCloseWrite = true
                flow.closeWriteWithError(nil)
            }
            completeOperation()
        }
    }

    public func cancel() {
        cancelAndDrain {}
    }

    public func cancelAndDrain(
        completion: @escaping @Sendable () -> Void
    ) {
        NativeFlowRuntimeLog.log.verbose("stage=tcpNativeDrain requested")
        let request = drainGate.requestCancel(completion: completion)
        request.completions.forEach { $0() }
        guard request.shouldIssueClose else { return }
        executor.execute { [self] in
            isWriteClosed = true
            NativeFlowRuntimeLog.log.verbose("stage=tcpNativeDrain close begin")
            let error = NetworkExtensionFlowErrorMapper.aborted
            if !didCloseRead {
                didCloseRead = true
                flow.closeReadWithError(isReadClosed ? nil : error)
            }
            if !didCloseWrite {
                didCloseWrite = true
                flow.closeWriteWithError(cleanWriteClose ? nil : error)
            }
            NativeFlowRuntimeLog.log.verbose("stage=tcpNativeDrain close success")
            drainGate.closeExecuted().forEach { $0() }
        }
    }

    private func completeOperation() {
        drainGate.operationReturned().forEach { $0() }
    }
}

/// Concrete Apple-side access for UDP using the macOS 15 typed Network
/// endpoint API. AetherRoute's native product baseline is macOS 15 so no
/// deprecated Objective-C endpoint representation enters the data plane.
final class NetworkExtensionUDPFlowAccess:
    AppleUDPFlowAccess,
    @unchecked Sendable
{
    private let flow: NEAppProxyUDPFlow
    private let executor: NetworkExtensionFlowExecutor
    private let readBatchGuard: NativeUDPReadBatchGuard
    private let drainGate = NativeFlowDrainGate()

    init(
        flow: NEAppProxyUDPFlow,
        executor: NetworkExtensionFlowExecutor,
        readBatchGuard: NativeUDPReadBatchGuard
    ) {
        self.flow = flow
        self.executor = executor
        self.readBatchGuard = readBatchGuard
    }

    public func readDatagrams(
        completion: @escaping @Sendable (
            Result<[UDPDatagram]?, FlowIOError>
        ) -> Void
    ) {
        executor.execute { [self] in
            guard drainGate.beginOperation() else {
                completion(.failure(.cancelled))
                return
            }
            let once = NativeOperationOnce()
            flow.readDatagrams { values, error in
                once.run { [self] in
                    Self.completeRead(
                        values,
                        error: error,
                        readBatchGuard: readBatchGuard,
                        completion: completion
                    )
                    completeOperation()
                }
            }
        }
    }

    private static let maximumWriteSliceCount = 16

    public func writeDatagrams(
        _ datagrams: [UDPDatagram],
        completion: @escaping @Sendable (
            Result<Void, FlowIOError>
        ) -> Void
    ) {
        let values: [(Data, Network.NWEndpoint)]
        do {
            values = try datagrams.map {
                ($0.payload, try NetworkFlowEndpointCodec.encode($0.remoteEndpoint))
            }
            NativeFlowRuntimeLog.log.verbose(
                "stage=udpNativeWrite submit datagrams=\(values.count) bytes=\(values.reduce(0) { $0 + $1.0.count })"
            )
        } catch {
            NativeFlowRuntimeLog.log.failure(
                "stage=udpNativeWrite endpointEncodeFailed"
            )
            completion(.failure(.invalidData("Invalid UDP endpoint from core")))
            return
        }

        executor.execute { [self] in
            guard drainGate.beginOperation() else {
                completion(.failure(.cancelled))
                return
            }
            if values.count <= Self.maximumWriteSliceCount {
                let once = NativeOperationOnce()
                flow.writeDatagrams(values) { error in
                    once.run { [self] in
                        Self.completeWrite(error, completion: completion)
                        completeOperation()
                    }
                }
            } else {
                writeSlicesSequentially(values: values, startIndex: 0, completion: completion)
            }
        }
    }

    private func writeSlicesSequentially(
        values: [(Data, Network.NWEndpoint)],
        startIndex: Int,
        completion: @escaping @Sendable (Result<Void, FlowIOError>) -> Void
    ) {
        guard drainGate.isAccepting else {
            completion(.failure(.cancelled))
            completeOperation()
            return
        }
        guard startIndex < values.count else {
            Self.completeWrite(nil, completion: completion)
            completeOperation()
            return
        }
        let endIndex = min(startIndex + Self.maximumWriteSliceCount, values.count)
        let slice = Array(values[startIndex..<endIndex])
        let once = NativeOperationOnce()
        flow.writeDatagrams(slice) { [self] error in
            once.run { [self] in
                if let error {
                    Self.completeWrite(error, completion: completion)
                    completeOperation()
                } else {
                    executor.execute { [self] in
                        writeSlicesSequentially(
                            values: values,
                            startIndex: endIndex,
                            completion: completion
                        )
                    }
                }
            }
        }
    }

    public func cancel() {
        cancelAndDrain {}
    }

    public func cancelAndDrain(
        completion: @escaping @Sendable () -> Void
    ) {
        NativeFlowRuntimeLog.log.verbose("stage=udpNativeDrain requested")
        let request = drainGate.requestCancel(completion: completion)
        request.completions.forEach { $0() }
        guard request.shouldIssueClose else { return }
        executor.execute { [self] in
            NativeFlowRuntimeLog.log.verbose("stage=udpNativeDrain close begin")
            let error = NetworkExtensionFlowErrorMapper.aborted
            flow.closeReadWithError(error)
            flow.closeWriteWithError(error)
            NativeFlowRuntimeLog.log.verbose("stage=udpNativeDrain close success")
            drainGate.closeExecuted().forEach { $0() }
        }
    }

    private static func completeRead(
        _ values: [(Data, Network.NWEndpoint)]?,
        error: (any Error)?,
        readBatchGuard: NativeUDPReadBatchGuard,
        completion: @escaping @Sendable (
            Result<[UDPDatagram]?, FlowIOError>
        ) -> Void
    ) {
        if let error {
            let code = (error as NSError).code
            let isPeerClosed =
                code == NEAppProxyFlowError.notConnected.rawValue
                || code == NEAppProxyFlowError.peerReset.rawValue
            if isPeerClosed {
                NativeFlowRuntimeLog.log.verbose(
                    "stage=udpNativeRead peerClosed code=\(code)"
                )
            } else {
                NativeFlowRuntimeLog.log.failure(
                    "stage=udpNativeRead failed code=\(code)"
                )
            }
            completion(.failure(NetworkExtensionFlowErrorMapper.map(error)))
            return
        }
        guard let values else {
            NativeFlowRuntimeLog.log.verbose("stage=udpNativeRead endOfStream")
            completion(.success(nil))
            return
        }
        // Check the native array before constructing UDPDatagram values or
        // decoding any endpoint. NetworkExtension has already allocated the
        // raw Data objects, but an oversized callback must not trigger a
        // second full-batch representation in the extension process.
        guard readBatchGuard.accepts(values, payloadByteCount: { $0.0.count }) else {
            NativeFlowRuntimeLog.log.failure(
                "stage=udpNativeRead stagingLimitExceeded datagrams=\(values.count)"
            )
            completion(
                .failure(.invalidData("Apple UDP staging limit exceeded"))
            )
            return
        }
        do {
            NativeFlowRuntimeLog.log.verbose(
                "stage=udpNativeRead success datagrams=\(values.count) bytes=\(values.reduce(0) { $0 + $1.0.count })"
            )
            completion(
                .success(
                    try values.map { payload, endpoint in
                        UDPDatagram(
                            payload: payload,
                            remoteEndpoint: try NetworkFlowEndpointCodec.decode(
                                endpoint,
                                transport: .udp
                            )
                        )
                    }
                )
            )
        } catch {
            NativeFlowRuntimeLog.log.failure(
                "stage=udpNativeRead endpointDecodeFailed"
            )
            completion(
                .failure(.invalidData("Invalid UDP endpoint from NetworkExtension"))
            )
        }
    }

    private static func completeWrite(
        _ error: (any Error)?,
        completion: @escaping @Sendable (
            Result<Void, FlowIOError>
        ) -> Void
    ) {
        if let error {
            let code = (error as NSError).code
            let isPeerClosed =
                code == NEAppProxyFlowError.notConnected.rawValue
                || code == NEAppProxyFlowError.peerReset.rawValue
            if isPeerClosed {
                NativeFlowRuntimeLog.log.verbose(
                    "stage=udpNativeWrite peerClosed code=\(code)"
                )
            } else {
                NativeFlowRuntimeLog.log.failure(
                    "stage=udpNativeWrite failed code=\(code)"
                )
            }
            completion(.failure(NetworkExtensionFlowErrorMapper.map(error)))
        } else {
            NativeFlowRuntimeLog.log.verbose("stage=udpNativeWrite success")
            completion(.success(()))
        }
    }

    private func completeOperation() {
        drainGate.operationReturned().forEach { $0() }
    }
}

/// Pure, allocation-free validation for one raw NetworkExtension UDP read.
/// The error surface intentionally contains no endpoint, packet index, or
/// payload size so a rejected callback cannot disclose flow metadata.
struct NativeUDPReadBatchGuard: Sendable {
    let maximumDatagrams: Int
    let maximumBytes: Int

    init(
        maximumDatagrams: Int,
        maximumBytes: Int
    ) throws {
        guard
            (1...BoundedAppleUDPFlowAdapter.defaultMaximumStagingDatagrams)
                .contains(maximumDatagrams),
            (1...BoundedAppleUDPFlowAdapter.defaultMaximumStagingBytes)
                .contains(maximumBytes)
        else {
            throw FlowStateMachineConfigurationError.invalidMaximumBatchBytes(
                maximumBytes
            )
        }
        self.maximumDatagrams = maximumDatagrams
        self.maximumBytes = maximumBytes
    }

    /// The collection count is checked before its elements are inspected.
    /// `payloadByteCount` is evaluated at most once per accepted-count item.
    func accepts<Payloads: Collection>(
        _ payloads: Payloads,
        payloadByteCount: (Payloads.Element) -> Int
    ) -> Bool {
        guard payloads.count <= maximumDatagrams else { return false }

        var aggregateBytes = 0
        for payload in payloads {
            let bytes = payloadByteCount(payload)
            guard
                (0...UDPBatchPolicy.maximumPayloadBytes).contains(bytes),
                bytes <= maximumBytes - aggregateBytes
            else { return false }
            aggregateBytes += bytes
        }
        return true
    }
}

struct NativeDrainRequest {
    let shouldIssueClose: Bool
    let completions: [@Sendable () -> Void]
}

/// Counts callbacks accepted by one concrete Apple flow access. NetworkExtension
/// does not guarantee that an outstanding read callback is delivered after the
/// provider closes a flow during stop. Close execution is therefore the native
/// cancellation barrier: late callbacks retain their own access object, are
/// ignored by the bounded adapter, and cannot replay drain completion.
final class NativeFlowDrainGate: @unchecked Sendable {
    private let lock = NSLock()
    private var accepting = true
    private var closeHasExecuted = false
    private var pendingOperationCount = 0
    private var drainCompletions: [@Sendable () -> Void] = []

    var isAccepting: Bool {
        lock.withLock { accepting }
    }

    func beginOperation() -> Bool {
        lock.withLock {
            guard accepting else { return false }
            pendingOperationCount += 1
            return true
        }
    }

    func requestCancel(
        completion: @escaping @Sendable () -> Void
    ) -> NativeDrainRequest {
        lock.withLock {
            if !accepting, closeHasExecuted, pendingOperationCount == 0 {
                return NativeDrainRequest(
                    shouldIssueClose: false,
                    completions: [completion]
                )
            }
            drainCompletions.append(completion)
            guard accepting else {
                return NativeDrainRequest(
                    shouldIssueClose: false,
                    completions: []
                )
            }
            accepting = false
            return NativeDrainRequest(
                shouldIssueClose: true,
                completions: []
            )
        }
    }

    func closeExecuted() -> [@Sendable () -> Void] {
        lock.withLock {
            closeHasExecuted = true
            pendingOperationCount = 0
            return takeCompletionsIfDrainedLocked()
        }
    }

    func operationReturned() -> [@Sendable () -> Void] {
        lock.withLock {
            guard pendingOperationCount > 0 else { return [] }
            pendingOperationCount -= 1
            return takeCompletionsIfDrainedLocked()
        }
    }

    private func takeCompletionsIfDrainedLocked() -> [@Sendable () -> Void] {
        guard
            !accepting,
            closeHasExecuted,
            pendingOperationCount == 0
        else { return [] }
        defer { drainCompletions.removeAll(keepingCapacity: false) }
        return drainCompletions
    }
}

private final class NativeOperationOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false

    func run(_ operation: () -> Void) {
        let shouldRun = lock.withLock { () -> Bool in
            guard !completed else { return false }
            completed = true
            return true
        }
        if shouldRun { operation() }
    }
}

private extension NSLock {
    func withLock<Value>(_ body: () -> Value) -> Value {
        lock()
        defer { unlock() }
        return body()
    }
}

public enum NetworkExtensionFlowLifecycle {
    public static func open(
        _ flow: NEAppProxyFlow,
        completion: @escaping @Sendable (Result<Void, FlowIOError>) -> Void
    ) {
        // Captured before the call so the completion closure stays Sendable
        // without retaining the non-Sendable flow.
        let transport = flow is NEAppProxyTCPFlow ? "tcp" : "udp"
        let remote = (flow as? NEAppProxyTCPFlow)
            .map { String(describing: $0.remoteFlowEndpoint) } ?? "n/a"
        let startedAt = DispatchTime.now().uptimeNanoseconds
        flow.open(withLocalFlowEndpoint: nil) { error in
            completeOpen(
                error,
                transport: transport,
                remote: remote,
                startedAt: startedAt,
                completion: completion
            )
        }
    }

    public static func tcpDestination(
        for flow: NEAppProxyTCPFlow
    ) throws -> FlowEndpoint {
        let decoded = try NetworkFlowEndpointCodec.decode(
            flow.remoteFlowEndpoint,
            transport: .tcp
        )
        return try resolveTCPDestination(
            decodedEndpoint: decoded,
            remoteHostname: flow.remoteHostname
        )
    }

    public static func resolveTCPDestination(
        decodedEndpoint: FlowEndpoint,
        remoteHostname: String?
    ) throws -> FlowEndpoint {
        guard let rawHostname = remoteHostname?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !rawHostname.isEmpty else {
            return decodedEndpoint
        }

        var candidateHost = rawHostname
        if candidateHost.hasPrefix("["), candidateHost.hasSuffix("]"), candidateHost.count >= 2 {
            candidateHost = String(candidateHost.dropFirst().dropLast())
        }

        // Encode IPv4/IPv6 literals as IP endpoints rather than `.name(...)` so
        // the core's Fake-IP reverse lookup and ClientHello SNI recovery run.
        var addr4 = in_addr()
        if candidateHost.withCString({ inet_pton(AF_INET, $0, &addr4) }) == 1 {
            let bytes = withUnsafeBytes(of: addr4) { Array($0) }
            return try FlowEndpoint(
                host: .ipv4(bytes),
                port: decodedEndpoint.port,
                transport: .tcp
            ).validated()
        }

        let ipv6Parts = candidateHost.split(separator: "%", maxSplits: 1, omittingEmptySubsequences: false)
        let ipv6Literal = String(ipv6Parts[0])
        var addr6 = in6_addr()
        if ipv6Literal.withCString({ inet_pton(AF_INET6, $0, &addr6) }) == 1 {
            let bytes = withUnsafeBytes(of: addr6) { Array($0) }
            let defaultScope: UInt32 = if case let .ipv6(_, existingScope) = decodedEndpoint.host {
                existingScope
            } else {
                0
            }
            let scopeID: UInt32
            if ipv6Parts.count == 2 {
                let zone = String(ipv6Parts[1])
                if let numericScope = UInt32(zone) {
                    scopeID = numericScope
                } else {
                    let resolvedIndex = zone.withCString { if_nametoindex($0) }
                    scopeID = resolvedIndex > 0 ? resolvedIndex : defaultScope
                }
            } else {
                scopeID = defaultScope
            }
            return try FlowEndpoint(
                host: .ipv6(bytes, scopeID: scopeID),
                port: decodedEndpoint.port,
                transport: .tcp
            ).validated()
        }

        if let namedEndpoint = try? FlowEndpoint(
            host: .name(candidateHost),
            port: decodedEndpoint.port,
            transport: .tcp
        ).validated() {
            return namedEndpoint
        }

        // Fall back to the already-validated socket remote endpoint instead of
        // failing closed with ECONNREFUSED on non-standard host metadata.
        return decodedEndpoint
    }

    public static func udpLocalSource(
        for flow: NEAppProxyUDPFlow
    ) throws -> FlowEndpoint? {
        try udpLocalSource(from: flow.localFlowEndpoint)
    }

    /// NetworkExtension legitimately reports an unspecified local port for
    /// virtual DNS and some system-owned UDP flows. That value is not a usable
    /// socket identity, so it must enter the existing synthetic-source lease
    /// path rather than being rejected as a malformed remote endpoint.
    static func udpLocalSource(
        from rawEndpoint: Network.NWEndpoint?
    ) throws -> FlowEndpoint? {
        guard let rawEndpoint else { return nil }
        guard !NetworkFlowEndpointCodec.hasUnspecifiedPort(rawEndpoint) else {
            return nil
        }
        guard let endpoint = try? NetworkFlowEndpointCodec.decode(
            rawEndpoint,
            transport: .udp
        ) else {
            return nil
        }
        return try? normalizeUDPLocalSource(endpoint)
    }

    /// Wildcard addresses do not identify an actual socket namespace. Treat
    /// them as missing so the provider must acquire one unique synthetic lease
    /// instead of colliding with the pool's 0.0.0.0 identity space.
    public static func normalizeUDPLocalSource(
        _ endpoint: FlowEndpoint?
    ) throws -> FlowEndpoint? {
        guard let endpoint else { return nil }
        return try normalizeLocalIPAddress(endpoint, transport: .udp)
    }

    private static func normalizeLocalIPAddress(
        _ endpoint: FlowEndpoint,
        transport: FlowTransport
    ) throws -> FlowEndpoint? {
        let validated = try endpoint.validated()
        guard validated.transport == transport else {
            throw NetworkFlowEndpointCodecError.invalidAddress
        }
        switch validated.host {
        case let .ipv4(bytes):
            return bytes.allSatisfy { $0 == 0 } ? nil : validated
        case let .ipv6(bytes, _):
            return bytes.allSatisfy { $0 == 0 } ? nil : validated
        case .name:
            throw NetworkFlowEndpointCodecError.invalidAddress
        }
    }

    static func completeOpen(
        _ error: (any Error)?,
        transport: String,
        remote: String,
        startedAt: UInt64,
        completion: @escaping @Sendable (Result<Void, FlowIOError>) -> Void
    ) {
        let elapsedMicroseconds =
            (DispatchTime.now().uptimeNanoseconds &- startedAt) / 1_000
        if let error {
            let nsError = error as NSError
            let isBenignAbortOrReset = nsError.domain == NEAppProxyErrorDomain
                && (nsError.code == NEAppProxyFlowError.peerReset.rawValue
                    || nsError.code == NEAppProxyFlowError.aborted.rawValue
                    || nsError.code == NEAppProxyFlowError.notConnected.rawValue)
            DiagnosticFlowOpenObserver.shared.record(
                transport: transport,
                succeeded: false,
                benignReset: isBenignAbortOrReset
            )
            if isBenignAbortOrReset {
                NativeFlowRuntimeLog.log.verbose(
                    """
                    stage=nativeOpen benignReset transport=\(transport) \
                    domain=\(nsError.domain) \
                    code=\(nsError.code) \
                    remote=\(remote) \
                    elapsedUs=\(elapsedMicroseconds)
                    """
                )
            } else {
                NativeFlowRuntimeLog.log.failure(
                    """
                    stage=nativeOpen failed transport=\(transport) \
                    domain=\(nsError.domain) \
                    code=\(nsError.code) \
                    remote=\(remote) \
                    elapsedUs=\(elapsedMicroseconds)
                    """
                )
            }
            completion(.failure(NetworkExtensionFlowErrorMapper.map(error)))
        } else {
            // Notice level so the success path survives in the default log
            // store. `info` is not persisted by default, which previously made
            // field captures look as if no flow had ever opened.
            DiagnosticFlowOpenObserver.shared.record(
                transport: transport, succeeded: true
            )
            NativeFlowRuntimeLog.log.verbose(
                """
                stage=nativeOpen success transport=\(transport) \
                remote=\(remote) \
                elapsedUs=\(elapsedMicroseconds)
                """
            )
            completion(.success(()))
        }
    }
}

/// Retains the Apple flow while a session is staged and exposes only the open
/// operation to the lifecycle coordinator.
final class NetworkExtensionFlowOpening:
    AppleProxyFlowOpening,
    @unchecked Sendable
{
    private let flow: NEAppProxyFlow
    private let executor: NetworkExtensionFlowExecutor

    init(
        flow: NEAppProxyFlow,
        executor: NetworkExtensionFlowExecutor
    ) {
        self.flow = flow
        self.executor = executor
    }

    public func open(
        completion: @escaping @Sendable (Result<Void, FlowIOError>) -> Void
    ) {
        executor.execute { [self] in
            NetworkExtensionFlowLifecycle.open(flow, completion: completion)
        }
    }
}

/// Production construction path for one Apple TCP flow. The opening and all
/// subsequent flow calls are structurally tied to the same serial executor.
public struct NetworkExtensionTCPFlowComponents: Sendable {
    /// The only public product is a sealed same-flow bundle. Exposing the raw
    /// opening and IO components separately would let another target combine
    /// values created for different native flows.
    public let ingress: TransparentTCPIngressComponents

    public init(
        flow: NEAppProxyTCPFlow,
        stagingBudget: FlowStagingMemoryBudget = .shared
    ) throws {
        let identity = TransparentProxyAppleFlowIdentity()
        let executor = NetworkExtensionFlowExecutor(
            label: "com.example.aetherroute.apple-tcp-flow"
        )
        let opening = NetworkExtensionFlowOpening(
            flow: flow,
            executor: executor
        )
        let boundedFlow = try BoundedAppleTCPFlowAdapter(
            access: NetworkExtensionTCPFlowAccess(
                flow: flow,
                executor: executor
            ),
            stagingBudget: stagingBudget
        )
        ingress = TransparentTCPIngressComponents(
            opening: opening,
            flow: boundedFlow,
            openingIdentity: identity,
            flowIdentity: identity
        )
    }
}

/// Production construction path for one Apple UDP flow. The opening and all
/// subsequent flow calls are structurally tied to the same serial executor.
public struct NetworkExtensionUDPFlowComponents: Sendable {
    public let ingress: TransparentUDPIngressComponents

    public init(
        flow: NEAppProxyUDPFlow,
        maximumStagingDatagrams: Int =
            BoundedAppleUDPFlowAdapter.defaultMaximumStagingDatagrams,
        maximumStagingBytes: Int =
            BoundedAppleUDPFlowAdapter.defaultMaximumStagingBytes,
        stagingBudget: FlowStagingMemoryBudget = .shared
    ) throws {
        let identity = TransparentProxyAppleFlowIdentity()
        let executor = NetworkExtensionFlowExecutor(
            label: "com.example.aetherroute.apple-udp-flow"
        )
        let readBatchGuard = try NativeUDPReadBatchGuard(
            maximumDatagrams: maximumStagingDatagrams,
            maximumBytes: maximumStagingBytes
        )
        let opening = NetworkExtensionFlowOpening(
            flow: flow,
            executor: executor
        )
        let boundedFlow = try BoundedAppleUDPFlowAdapter(
            access: NetworkExtensionUDPFlowAccess(
                flow: flow,
                executor: executor,
                readBatchGuard: readBatchGuard
            ),
            maximumStagingDatagrams: maximumStagingDatagrams,
            maximumStagingBytes: maximumStagingBytes,
            stagingBudget: stagingBudget
        )
        ingress = TransparentUDPIngressComponents(
            opening: opening,
            flow: boundedFlow,
            openingIdentity: identity,
            flowIdentity: identity
        )
    }
}
