import CryptoKit
import Foundation
import Network
import OSLog

public enum ExternalControllerAuth {
    /// Constant-time UTF-8 byte comparison to avoid timing side-channels on bearer secrets.
    public static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        guard !a.isEmpty, a.count == b.count else {
            // Execute fixed dummy XOR work when lengths differ to avoid fast exit differences.
            var dummy: UInt8 = 1
            for byte in a { dummy ^= byte }
            for byte in b { dummy ^= byte }
            _ = dummy
            return false
        }
        var diff: UInt8 = 0
        for index in 0..<a.count {
            diff |= a[index] ^ b[index]
        }
        return diff == 0
    }
}

public enum ExternalControllerRouteError: Error, Sendable {
    case notFound(String)
    case badRequest(String)
    case gatewayTimeout(String)
    case internalError(String)
}

public struct ExternalControllerVersionPayload: Codable, Equatable, Sendable {
    public let version: String
    public let meta: Bool
    public let premium: Bool

    public init(version: String, meta: Bool = true, premium: Bool = false) {
        self.version = version
        self.meta = meta
        self.premium = premium
    }
}

public struct ExternalControllerTunConfigPayload: Codable, Equatable, Sendable {
    public let enable: Bool
    public let stack: String

    public init(enable: Bool, stack: String = "system") {
        self.enable = enable
        self.stack = stack
    }
}

public struct ExternalControllerConfigsPayload: Codable, Equatable, Sendable {
    public let port: Int
    public let socksPort: Int
    public let redirPort: Int
    public let tproxyPort: Int
    public let mixedPort: Int
    public let allowLan: Bool
    public let bindAddress: String
    public let mode: String
    public let logLevel: String
    public let ipv6: Bool
    public let tun: ExternalControllerTunConfigPayload

    public init(
        port: Int,
        socksPort: Int,
        mixedPort: Int,
        allowLan: Bool = false,
        bindAddress: String = "127.0.0.1",
        mode: String,
        logLevel: String,
        ipv6: Bool = false,
        tunEnabled: Bool
    ) {
        self.port = port
        self.socksPort = socksPort
        self.redirPort = 0
        self.tproxyPort = 0
        self.mixedPort = mixedPort
        self.allowLan = allowLan
        self.bindAddress = bindAddress
        self.mode = mode
        self.logLevel = logLevel
        self.ipv6 = ipv6
        self.tun = ExternalControllerTunConfigPayload(enable: tunEnabled)
    }

    private enum CodingKeys: String, CodingKey {
        case port
        case socksPort = "socks-port"
        case redirPort = "redir-port"
        case tproxyPort = "tproxy-port"
        case mixedPort = "mixed-port"
        case allowLan = "allow-lan"
        case bindAddress = "bind-address"
        case mode
        case logLevel = "log-level"
        case ipv6
        case tun
    }
}

public struct ExternalControllerConfigPatch: Codable, Equatable, Sendable {
    public let mode: String?
    public let logLevel: String?
    public let allowLan: Bool?

    public init(mode: String? = nil, logLevel: String? = nil, allowLan: Bool? = nil) {
        self.mode = mode
        self.logLevel = logLevel
        self.allowLan = allowLan
    }

    private enum CodingKeys: String, CodingKey {
        case mode
        case logLevel = "log-level"
        case allowLan = "allow-lan"
    }
}

public struct ExternalControllerDelayHistory: Codable, Equatable, Sendable {
    public let time: String
    public let delay: UInt32

    public init(time: String, delay: UInt32) {
        self.time = time
        self.delay = delay
    }
}

public struct ExternalControllerProxyInfo: Codable, Equatable, Sendable {
    public let name: String
    public let type: String
    public let now: String?
    public let all: [String]?
    public let history: [ExternalControllerDelayHistory]
    public let udp: Bool

    public init(
        name: String,
        type: String,
        now: String? = nil,
        all: [String]? = nil,
        history: [ExternalControllerDelayHistory] = [],
        udp: Bool = true
    ) {
        self.name = name
        self.type = type
        self.now = now
        self.all = all
        self.history = history
        self.udp = udp
    }
}

public struct ExternalControllerRuleInfo: Codable, Equatable, Sendable {
    public let type: String
    public let payload: String
    public let proxy: String

    public init(type: String, payload: String, proxy: String) {
        self.type = type
        self.payload = payload
        self.proxy = proxy
    }
}

public struct ExternalControllerConnectionMetadata: Codable, Equatable, Sendable {
    public let network: String
    public let type: String
    public let sourceIP: String
    public let destinationIP: String
    public let sourcePort: String
    public let destinationPort: String
    public let host: String
    public let dnsMode: String
    public let processPath: String

    public init(
        network: String,
        type: String,
        sourceIP: String,
        destinationIP: String,
        sourcePort: String,
        destinationPort: String,
        host: String,
        dnsMode: String,
        processPath: String
    ) {
        self.network = network
        self.type = type
        self.sourceIP = sourceIP
        self.destinationIP = destinationIP
        self.sourcePort = sourcePort
        self.destinationPort = destinationPort
        self.host = host
        self.dnsMode = dnsMode
        self.processPath = processPath
    }
}

public struct ExternalControllerConnectionInfo: Codable, Equatable, Sendable {
    public let id: String
    public let metadata: ExternalControllerConnectionMetadata
    public let upload: UInt64
    public let download: UInt64
    public let start: String
    public let chains: [String]
    public let rule: String
    public let rulePayload: String

    public init(
        id: String,
        metadata: ExternalControllerConnectionMetadata,
        upload: UInt64,
        download: UInt64,
        start: String,
        chains: [String],
        rule: String,
        rulePayload: String
    ) {
        self.id = id
        self.metadata = metadata
        self.upload = upload
        self.download = download
        self.start = start
        self.chains = chains
        self.rule = rule
        self.rulePayload = rulePayload
    }
}

public struct ExternalControllerConnectionsPayload: Codable, Equatable, Sendable {
    public let downloadTotal: UInt64
    public let uploadTotal: UInt64
    public let connections: [ExternalControllerConnectionInfo]
    public let memory: UInt64

    public init(
        downloadTotal: UInt64,
        uploadTotal: UInt64,
        connections: [ExternalControllerConnectionInfo],
        memory: UInt64
    ) {
        self.downloadTotal = downloadTotal
        self.uploadTotal = uploadTotal
        self.connections = connections
        self.memory = memory
    }
}

public struct ExternalControllerTrafficSample: Codable, Equatable, Sendable {
    public let up: UInt64
    public let down: UInt64

    public init(up: UInt64, down: UInt64) {
        self.up = up
        self.down = down
    }
}

public struct ExternalControllerMemorySample: Codable, Equatable, Sendable {
    public let inuse: UInt64
    public let oslimit: UInt64

    public init(inuse: UInt64, oslimit: UInt64 = 0) {
        self.inuse = inuse
        self.oslimit = oslimit
    }
}

public struct ExternalControllerLogSample: Codable, Equatable, Sendable {
    public let seq: UInt64
    public let type: String
    public let payload: String

    public init(seq: UInt64 = 0, type: String, payload: String) {
        self.seq = seq
        self.type = type
        self.payload = payload
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case payload
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.seq = 0
        self.type = try container.decode(String.self, forKey: .type)
        self.payload = try container.decode(String.self, forKey: .payload)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(payload, forKey: .payload)
    }
}

/// Assigns strictly monotonic sequence numbers (`seq: UInt64`) to a rolling window of raw log lines
/// so `/logs` WebSocket streams never stall once the log tail reaches its line cap.
public struct ExternalControllerLogSequencer: Sendable {
    private let maxRetained: Int
    private var previousLines: [String] = []
    private var retained: [ExternalControllerLogSample] = []
    private var nextSeq: UInt64 = 1

    public init(maxRetained: Int = 256) {
        self.maxRetained = max(1, maxRetained)
    }

    public mutating func ingest(lines: [String]) -> [ExternalControllerLogSample] {
        guard !lines.isEmpty else { return retained }
        let overlap = Self.longestSuffixPrefixOverlap(previous: previousLines, current: lines)
        let newLines = lines.dropFirst(overlap)
        for text in newLines {
            let lowered = text.lowercased()
            let level: String = if lowered.contains("error") || lowered.contains("fail") {
                "error"
            } else if lowered.contains("warn") {
                "warning"
            } else {
                "info"
            }
            retained.append(ExternalControllerLogSample(seq: nextSeq, type: level, payload: text))
            nextSeq &+= 1
        }
        if retained.count > maxRetained {
            retained.removeFirst(retained.count - maxRetained)
        }
        previousLines = lines
        return retained
    }

    private static func longestSuffixPrefixOverlap(previous: [String], current: [String]) -> Int {
        let maxPossible = min(previous.count, current.count)
        guard maxPossible > 0 else { return 0 }
        for k in stride(from: maxPossible, through: 1, by: -1) {
            let prevSlice = previous[(previous.count - k)..<previous.count]
            let currSlice = current[0..<k]
            if prevSlice.elementsEqual(currSlice) {
                return k
            }
        }
        return 0
    }
}

public struct ExternalControllerProxyProviderInfo: Codable, Equatable, Sendable {
    public let name: String
    public let type: String
    public let vehicleType: String
    public let proxies: [ExternalControllerProxyInfo]
    public let updatedAt: String

    public init(
        name: String,
        type: String = "Proxy",
        vehicleType: String = "Compatible",
        proxies: [ExternalControllerProxyInfo] = [],
        updatedAt: String = ""
    ) {
        self.name = name
        self.type = type
        self.vehicleType = vehicleType
        self.proxies = proxies
        self.updatedAt = updatedAt
    }
}

public struct ExternalControllerRuleProviderInfo: Codable, Equatable, Sendable {
    public let name: String
    public let type: String
    public let vehicleType: String
    public let behavior: String
    public let ruleCount: Int
    public let updatedAt: String

    public init(
        name: String,
        type: String = "Rule",
        vehicleType: String = "HTTP",
        behavior: String = "classical",
        ruleCount: Int = 0,
        updatedAt: String = ""
    ) {
        self.name = name
        self.type = type
        self.vehicleType = vehicleType
        self.behavior = behavior
        self.ruleCount = ruleCount
        self.updatedAt = updatedAt
    }
}

public struct ExternalControllerDNSQuestion: Codable, Equatable, Sendable {
    public let name: String
    public let type: String

    public init(name: String, type: String) {
        self.name = name
        self.type = type
    }
}

public struct ExternalControllerDNSAnswer: Codable, Equatable, Sendable {
    public let name: String
    public let type: String
    public let ttl: Int
    public let data: String

    public init(name: String, type: String, ttl: Int = 60, data: String) {
        self.name = name
        self.type = type
        self.ttl = ttl
        self.data = data
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case type
        case ttl = "TTL"
        case data
    }
}

public struct ExternalControllerDNSQueryPayload: Codable, Equatable, Sendable {
    public let status: Int
    public let question: [ExternalControllerDNSQuestion]
    public let answer: [ExternalControllerDNSAnswer]

    public init(
        status: Int = 0,
        question: [ExternalControllerDNSQuestion],
        answer: [ExternalControllerDNSAnswer]
    ) {
        self.status = status
        self.question = question
        self.answer = answer
    }

    private enum CodingKeys: String, CodingKey {
        case status = "Status"
        case question = "Question"
        case answer = "Answer"
    }
}

public struct ExternalControllerEnginePayload: Codable, Equatable, Sendable {
    public let engine: String
    public let connected: Bool
    public let systemProxyActive: Bool

    public init(engine: String, connected: Bool, systemProxyActive: Bool) {
        self.engine = engine
        self.connected = connected
        self.systemProxyActive = systemProxyActive
    }
}

public struct ExternalControllerProfileInfo: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isActive: Bool
    public let nodeCount: Int
    public let ruleCount: Int

    public init(id: String, name: String, isActive: Bool, nodeCount: Int, ruleCount: Int) {
        self.id = id
        self.name = name
        self.isActive = isActive
        self.nodeCount = nodeCount
        self.ruleCount = ruleCount
    }
}

public struct ExternalControllerRuleTestRequest: Codable, Equatable, Sendable {
    public let host: String?
    public let ip: String?
    public let port: Int?
    public let network: String?
    public let processPath: String?

    public init(
        host: String? = nil,
        ip: String? = nil,
        port: Int? = nil,
        network: String? = nil,
        processPath: String? = nil
    ) {
        self.host = host
        self.ip = ip
        self.port = port
        self.network = network
        self.processPath = processPath
    }
}

public struct ExternalControllerRuleTestResponse: Codable, Equatable, Sendable {
    public let matchedRule: String
    public let target: String
    public let finalNode: String

    public init(matchedRule: String, target: String, finalNode: String) {
        self.matchedRule = matchedRule
        self.target = target
        self.finalNode = finalNode
    }
}

public protocol ExternalControllerDelegate: AnyObject, Sendable {
    func controllerVersion() async -> ExternalControllerVersionPayload
    func controllerConfigs() async -> ExternalControllerConfigsPayload
    func patchControllerConfigs(_ patch: ExternalControllerConfigPatch) async throws
    func controllerProxies() async -> [String: ExternalControllerProxyInfo]
    func selectProxy(group: String, name: String) async throws
    func measureProxyDelay(name: String, url: String, timeoutMs: Int) async throws -> UInt32
    func controllerRules() async -> [ExternalControllerRuleInfo]
    func controllerConnectionsSnapshot() async -> ExternalControllerConnectionsPayload
    func closeConnection(id: String) async throws
    func closeAllConnections() async throws
    func controllerTrafficSample() async -> ExternalControllerTrafficSample
    func controllerMemorySample() async -> ExternalControllerMemorySample
    func controllerRecentLogs() async -> [ExternalControllerLogSample]
    func connectTunnel() async throws
    func disconnectTunnel() async throws
    func controllerProxyProviders() async -> [String: ExternalControllerProxyProviderInfo]
    func refreshProxyProvider(name: String) async throws
    func controllerRuleProviders() async -> [String: ExternalControllerRuleProviderInfo]
    func refreshRuleProvider(name: String) async throws
    func measureGroupDelay(name: String, url: String, timeoutMs: Int) async throws -> [String: UInt32]
    func flushFakeIPCache() async throws
    func flushDNSCache() async throws
    func queryDNS(name: String, type: String) async throws -> ExternalControllerDNSQueryPayload
    func controllerEngineStatus() async -> ExternalControllerEnginePayload
    func setControllerEngine(_ mode: String) async throws
    func controllerProfiles() async -> [ExternalControllerProfileInfo]
    func activateControllerProfile(idOrName: String) async throws
    func testRuleMatch(_ request: ExternalControllerRuleTestRequest) async throws -> ExternalControllerRuleTestResponse
}

public extension ExternalControllerDelegate {
    func connectTunnel() async throws {
        throw ExternalControllerRouteError.notFound("Connect endpoint not supported")
    }

    func disconnectTunnel() async throws {
        throw ExternalControllerRouteError.notFound("Disconnect endpoint not supported")
    }

    func controllerProxyProviders() async -> [String: ExternalControllerProxyProviderInfo] {
        [:]
    }

    func refreshProxyProvider(name: String) async throws {
        throw ExternalControllerRouteError.notFound("Proxy provider not found: \(name)")
    }

    func controllerRuleProviders() async -> [String: ExternalControllerRuleProviderInfo] {
        [:]
    }

    func refreshRuleProvider(name: String) async throws {
        throw ExternalControllerRouteError.notFound("Rule provider not found: \(name)")
    }

    func measureGroupDelay(name: String, url: String, timeoutMs: Int) async throws -> [String: UInt32] {
        let delay = try await measureProxyDelay(name: name, url: url, timeoutMs: timeoutMs)
        return [name: delay]
    }

    func flushFakeIPCache() async throws {}
    func flushDNSCache() async throws {}

    func queryDNS(name: String, type: String) async throws -> ExternalControllerDNSQueryPayload {
        ExternalControllerDNSQueryPayload(
            status: 0,
            question: [.init(name: name, type: type)],
            answer: []
        )
    }

    func controllerEngineStatus() async -> ExternalControllerEnginePayload {
        ExternalControllerEnginePayload(engine: "transparent", connected: false, systemProxyActive: false)
    }

    func setControllerEngine(_ mode: String) async throws {
        throw ExternalControllerRouteError.badRequest("Engine switching not supported")
    }

    func controllerProfiles() async -> [ExternalControllerProfileInfo] {
        []
    }

    func activateControllerProfile(idOrName: String) async throws {
        throw ExternalControllerRouteError.notFound("Profile not found: \(idOrName)")
    }

    func testRuleMatch(_ request: ExternalControllerRuleTestRequest) async throws -> ExternalControllerRuleTestResponse {
        throw ExternalControllerRouteError.notFound("Rule test endpoint not supported")
    }
}

public final class ExternalControllerServer: @unchecked Sendable {
    public enum WebSocketStreamKind: Sendable {
        case traffic
        case memory
        case connections
        case logs
    }

    private struct ParsedRequest {
        let method: String
        let path: String
        let percentEncodedPath: String
        let query: [String: String]
        let headers: [String: String]
        let body: Data
    }

    private static let logger = Logger(
        subsystem: "com.aetherroute.desktop",
        category: "external-controller"
    )
    private static let websocketGUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
    private static let maxHTTPHeaderBytes = 32 * 1024
    private static let maxHTTPBodyBytes = 1024 * 1024
    public static let defaultMaxConcurrentConnections = 64
    public static let defaultRequestReadTimeout: TimeInterval = 10.0
    public static let defaultAllowedOrigins: Set<String> = [
        "https://metacubexd.pages.dev",
        "https://board.zash.run.place",
        "https://yacd.metacubexd.pages.dev",
        "https://yacd.haishan.me",
    ]
    private static let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        return enc
    }()

    private let secretLock = NSLock()
    private var secret: String
    private weak var delegate: (any ExternalControllerDelegate)?
    private let maxConcurrentConnections: Int
    private let requestReadTimeout: TimeInterval
    private let allowedOrigins: Set<String>
    private let queue = DispatchQueue(
        label: "com.aetherroute.external-controller.server",
        qos: .userInitiated
    )
    private let stateLock = NSLock()
    private var listener: NWListener?
    private var boundPort: UInt16 = 0
    private var activeConnections: [ObjectIdentifier: NWConnection] = [:]
    private var streamTasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    private var readTimeouts: [ObjectIdentifier: DispatchWorkItem] = [:]

    public init(
        secret: String,
        delegate: any ExternalControllerDelegate,
        maxConcurrentConnections: Int = ExternalControllerServer.defaultMaxConcurrentConnections,
        requestReadTimeout: TimeInterval = ExternalControllerServer.defaultRequestReadTimeout,
        allowedOrigins: Set<String> = ExternalControllerServer.defaultAllowedOrigins
    ) {
        self.secret = secret
        self.delegate = delegate
        self.maxConcurrentConnections = max(1, maxConcurrentConnections)
        self.requestReadTimeout = max(0.1, requestReadTimeout)
        self.allowedOrigins = Set(allowedOrigins.map { $0.lowercased() })
    }

    public var currentPort: UInt16 {
        stateLock.withLock { boundPort }
    }

    public func updateSecret(_ newSecret: String) {
        secretLock.withLock {
            secret = newSecret
        }
    }

    public func start(port: UInt16) async throws -> UInt16 {
        stop()

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        let nwPort: NWEndpoint.Port = port == 0 ? .any : (NWEndpoint.Port(rawValue: port) ?? .any)
        params.requiredLocalEndpoint = .hostPort(
            host: .ipv4(IPv4Address("127.0.0.1")!),
            port: nwPort
        )

        let newListener = try NWListener(using: params)

        return try await withCheckedThrowingContinuation { continuation in
            final class ResumeOnce: @unchecked Sendable {
                private let lock = NSLock()
                private var done = false
                func resume(_ action: () -> Void) {
                    lock.lock()
                    let should = !done
                    done = true
                    lock.unlock()
                    if should { action() }
                }
            }
            let resumeOnce = ResumeOnce()

            newListener.stateUpdateHandler = { [weak self, weak newListener] state in
                guard let self else {
                    resumeOnce.resume {
                        continuation.resume(throwing: CancellationError())
                    }
                    return
                }
                switch state {
                case .ready:
                    let actualPort = newListener?.port?.rawValue ?? port
                    self.stateLock.withLock {
                        self.boundPort = actualPort
                    }
                    resumeOnce.resume {
                        continuation.resume(returning: actualPort)
                    }
                case let .failed(error):
                    self.stateLock.withLock {
                        if self.listener === newListener {
                            self.listener = nil
                            self.boundPort = 0
                        }
                    }
                    resumeOnce.resume {
                        continuation.resume(throwing: error)
                    }
                case .cancelled:
                    resumeOnce.resume {
                        continuation.resume(throwing: CancellationError())
                    }
                default:
                    break
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }

            stateLock.withLock {
                self.listener = newListener
            }
            newListener.start(queue: queue)
        }
    }

    public func stop() {
        let (oldListener, conns, tasks, timeouts) = stateLock.withLock {
            let l = self.listener
            self.listener = nil
            self.boundPort = 0
            let c = Array(self.activeConnections.values)
            self.activeConnections.removeAll()
            let t = Array(self.streamTasks.values)
            self.streamTasks.removeAll()
            let r = Array(self.readTimeouts.values)
            self.readTimeouts.removeAll()
            return (l, c, t, r)
        }
        oldListener?.cancel()
        for timeout in timeouts { timeout.cancel() }
        for task in tasks { task.cancel() }
        for conn in conns { conn.cancel() }
    }

    private func currentSecret() -> String {
        secretLock.withLock { secret }
    }

    private func accept(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        let accepted: Bool = stateLock.withLock {
            guard activeConnections.count < maxConcurrentConnections else {
                return false
            }
            activeConnections[id] = connection
            return true
        }
        guard accepted else {
            Self.logger.warning("ExternalController connection limit reached (\(self.maxConcurrentConnections))")
            connection.cancel()
            return
        }
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.cleanupConnection(id: id)
            default:
                break
            }
        }
        connection.start(queue: queue)
        armReadTimeout(for: connection, id: id)
        readHTTPRequest(connection: connection, id: id, buffer: Data())
    }

    private func armReadTimeout(for connection: NWConnection, id: ObjectIdentifier) {
        let workItem = DispatchWorkItem { [weak self, weak connection] in
            guard let self, let connection else { return }
            let stillPending = self.stateLock.withLock {
                self.readTimeouts.removeValue(forKey: id) != nil
            }
            guard stillPending else { return }
            Self.logger.warning("ExternalController closing slow/stalled HTTP client (read timeout)")
            self.sendHTTPResponseAndClose(
                connection: connection,
                status: 408,
                reason: "Request Timeout",
                allowedOrigin: nil,
                body: Data("{\"message\":\"Request read timeout\"}".utf8)
            )
        }
        let previous = stateLock.withLock { () -> DispatchWorkItem? in
            let prev = readTimeouts[id]
            readTimeouts[id] = workItem
            return prev
        }
        previous?.cancel()
        queue.asyncAfter(deadline: .now() + requestReadTimeout, execute: workItem)
    }

    private func disarmReadTimeout(id: ObjectIdentifier) {
        let item = stateLock.withLock { readTimeouts.removeValue(forKey: id) }
        item?.cancel()
    }

    private func cleanupConnection(id: ObjectIdentifier) {
        let (task, timeout) = stateLock.withLock { () -> (Task<Void, Never>?, DispatchWorkItem?) in
            activeConnections.removeValue(forKey: id)
            return (streamTasks.removeValue(forKey: id), readTimeouts.removeValue(forKey: id))
        }
        timeout?.cancel()
        task?.cancel()
    }

    private func readHTTPRequest(connection: NWConnection, id: ObjectIdentifier, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let error {
                Self.logger.debug("ExternalController receive error: \(String(describing: error), privacy: .public)")
                connection.cancel()
                return
            }
            var accumulated = buffer
            if let data {
                accumulated.append(data)
            }
            if accumulated.count > Self.maxHTTPHeaderBytes + Self.maxHTTPBodyBytes {
                self.disarmReadTimeout(id: id)
                self.sendHTTPResponseAndClose(connection: connection, status: 413, reason: "Payload Too Large", allowedOrigin: nil, body: Data("{\"message\":\"Payload too large\"}".utf8))
                return
            }
            if let headerSeparator = accumulated.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = accumulated[..<headerSeparator.lowerBound]
                guard let headerText = String(data: headerData, encoding: .utf8),
                      let contentLength = Self.parseContentLength(in: headerText) else {
                    self.disarmReadTimeout(id: id)
                    self.sendHTTPResponseAndClose(connection: connection, status: 400, reason: "Bad Request", allowedOrigin: nil, body: Data("{\"message\":\"Malformed HTTP request\"}".utf8))
                    return
                }
                guard contentLength <= Self.maxHTTPBodyBytes else {
                    self.disarmReadTimeout(id: id)
                    self.sendHTTPResponseAndClose(connection: connection, status: 413, reason: "Payload Too Large", allowedOrigin: nil, body: Data("{\"message\":\"Payload too large\"}".utf8))
                    return
                }
                let bodyStart = headerSeparator.upperBound
                let currentBodyLength = accumulated.count - bodyStart
                if currentBodyLength < contentLength {
                    if isComplete {
                        self.disarmReadTimeout(id: id)
                        connection.cancel()
                        return
                    }
                    self.readHTTPRequest(connection: connection, id: id, buffer: accumulated)
                    return
                }
                self.disarmReadTimeout(id: id)
                let body = accumulated[bodyStart..<(bodyStart + contentLength)]
                guard let parsed = Self.parseHTTPHeader(headerText: headerText, body: Data(body)) else {
                    self.sendHTTPResponseAndClose(connection: connection, status: 400, reason: "Bad Request", allowedOrigin: nil, body: Data("{\"message\":\"Malformed HTTP header\"}".utf8))
                    return
                }
                Task { [weak self] in
                    await self?.handleParsedRequest(parsed, on: connection)
                }
                return
            }

            if accumulated.count > Self.maxHTTPHeaderBytes {
                self.disarmReadTimeout(id: id)
                self.sendHTTPResponseAndClose(connection: connection, status: 431, reason: "Request Header Fields Too Large", allowedOrigin: nil, body: Data("{\"message\":\"Headers too large\"}".utf8))
                return
            }
            if isComplete {
                self.disarmReadTimeout(id: id)
                connection.cancel()
                return
            }
            self.readHTTPRequest(connection: connection, id: id, buffer: accumulated)
        }
    }

    private func handleParsedRequest(_ request: ParsedRequest, on connection: NWConnection) async {
        // 0. Host header validation to prevent DNS Rebinding attacks
        if let hostHeader = request.headers["host"], !Self.isLoopbackHostHeader(hostHeader) {
            sendJSONError(connection: connection, status: 403, reason: "Forbidden", allowedOrigin: nil, message: "Forbidden Host header")
            return
        }

        // 0b. Strict CORS Origin evaluation
        let rawOrigin = request.headers["origin"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowedOrigin: String?
        if let rawOrigin, !rawOrigin.isEmpty {
            if isAllowedOrigin(rawOrigin) {
                allowedOrigin = rawOrigin
            } else {
                allowedOrigin = nil
                let isWriteOrUpgrade = request.method == "OPTIONS"
                    || request.method == "POST"
                    || request.method == "PUT"
                    || request.method == "PATCH"
                    || request.method == "DELETE"
                    || (request.headers["upgrade"]?.lowercased() == "websocket")
                if isWriteOrUpgrade {
                    sendJSONError(connection: connection, status: 403, reason: "Forbidden", allowedOrigin: nil, message: "Origin not allowed")
                    return
                }
            }
        } else {
            allowedOrigin = nil
        }

        // 1. CORS preflight allowed without credentials only for trusted origins (or no Origin)
        if request.method == "OPTIONS" {
            sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())
            return
        }

        // 1b. Built-in local single-page dashboard (/ui) — self-contained static shell,
        // never embeds the controller secret or private data; API calls from /ui still
        // require Bearer authentication below.
        if request.method == "GET", request.path == "/ui" || request.path == "/ui/" {
            sendHTMLResponseAndClose(
                connection: connection,
                html: ExternalControllerDashboardHTML.document
            )
            return
        }

        // 2. Bearer / ?token= authentication (constant-time comparison)
        guard isAuthorized(request) else {
            sendJSONError(connection: connection, status: 401, reason: "Unauthorized", allowedOrigin: allowedOrigin, message: "Unauthorized")
            return
        }

        // 3. RFC 6455 WebSocket upgrade if requested
        if let upgrade = request.headers["upgrade"], upgrade.lowercased() == "websocket" {
            await handleWebSocketUpgrade(request, allowedOrigin: allowedOrigin, on: connection)
            return
        }

        // 4. Clash REST v1 + AetherRoute local control routing
        guard let delegate else {
            sendJSONError(connection: connection, status: 503, reason: "Service Unavailable", allowedOrigin: allowedOrigin, message: "Controller unavailable")
            return
        }

        do {
            switch (request.method, request.path) {
            case ("GET", "/"):
                sendJSONData(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, data: Data("{\"hello\":\"clash\"}".utf8))

            case ("GET", "/version"):
                let payload = await delegate.controllerVersion()
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: payload)

            case ("GET", "/configs"):
                let payload = await delegate.controllerConfigs()
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: payload)

            case ("PATCH", "/configs"), ("PUT", "/configs"):
                let patch = try JSONDecoder().decode(ExternalControllerConfigPatch.self, from: request.body)
                try await delegate.patchControllerConfigs(patch)
                sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())

            case ("POST", "/aether/connect"):
                try await delegate.connectTunnel()
                sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())

            case ("POST", "/aether/disconnect"):
                try await delegate.disconnectTunnel()
                sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())

            case ("GET", "/proxies"):
                let proxies = await delegate.controllerProxies()
                struct ProxiesEnvelope: Encodable {
                    let proxies: [String: ExternalControllerProxyInfo]
                }
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: ProxiesEnvelope(proxies: proxies))

            case ("GET", "/rules"):
                let rules = await delegate.controllerRules()
                struct RulesEnvelope: Encodable {
                    let rules: [ExternalControllerRuleInfo]
                }
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: RulesEnvelope(rules: rules))

            case ("GET", "/connections"):
                let snapshot = await delegate.controllerConnectionsSnapshot()
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: snapshot)

            case ("DELETE", "/connections"):
                try await delegate.closeAllConnections()
                sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())

            case ("GET", "/providers/proxies"):
                let providers = await delegate.controllerProxyProviders()
                struct ProvidersEnvelope: Encodable {
                    let providers: [String: ExternalControllerProxyProviderInfo]
                }
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: ProvidersEnvelope(providers: providers))

            case ("GET", "/providers/rules"):
                let providers = await delegate.controllerRuleProviders()
                struct RuleProvidersEnvelope: Encodable {
                    let providers: [String: ExternalControllerRuleProviderInfo]
                }
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: RuleProvidersEnvelope(providers: providers))

            case ("GET", "/group"):
                let allProxies = await delegate.controllerProxies()
                let groups = allProxies.values
                    .filter { $0.all != nil }
                    .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                struct GroupListEnvelope: Encodable {
                    let proxies: [ExternalControllerProxyInfo]
                }
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: GroupListEnvelope(proxies: groups))

            case ("POST", "/cache/fakeip/flush"):
                try await delegate.flushFakeIPCache()
                sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())

            case ("POST", "/cache/dns/flush"):
                try await delegate.flushDNSCache()
                sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())

            case ("GET", "/dns/query"):
                let rawName = (request.query["name"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !rawName.isEmpty else {
                    sendJSONError(connection: connection, status: 400, reason: "Bad Request", allowedOrigin: allowedOrigin, message: "Missing DNS query name")
                    return
                }
                let qType = (request.query["type"] ?? "A").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let answer = try await delegate.queryDNS(name: rawName, type: qType.isEmpty ? "A" : qType)
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: answer)

            case ("GET", "/aether/profiles"):
                let profiles = await delegate.controllerProfiles()
                struct ProfilesEnvelope: Encodable {
                    let profiles: [ExternalControllerProfileInfo]
                }
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: ProfilesEnvelope(profiles: profiles))

            case ("GET", "/aether/engine"):
                let status = await delegate.controllerEngineStatus()
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: status)

            case ("PUT", "/aether/engine"), ("PATCH", "/aether/engine"):
                struct EngineBody: Decodable { let engine: String }
                let body = try JSONDecoder().decode(EngineBody.self, from: request.body)
                try await delegate.setControllerEngine(body.engine)
                sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())

            case ("POST", "/aether/rule-test"):
                let testReq = try JSONDecoder().decode(ExternalControllerRuleTestRequest.self, from: request.body)
                let testResp = try await delegate.testRuleMatch(testReq)
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: testResp)

            case ("GET", "/aether/logs"):
                let rawLogs = await delegate.controllerRecentLogs()
                let levelFilter = request.query["level"]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let limit = min(max(Int(request.query["limit"] ?? "") ?? 100, 1), 500)
                let filtered = rawLogs.filter { entry in
                    guard let levelFilter, !levelFilter.isEmpty else { return true }
                    return entry.type.lowercased() == levelFilter
                        || (levelFilter == "warn" && entry.type.lowercased() == "warning")
                }
                struct LogsEnvelope: Encodable {
                    let logs: [ExternalControllerLogSample]
                }
                try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: LogsEnvelope(logs: Array(filtered.suffix(limit))))

            default:
                let rawPath = request.percentEncodedPath
                if rawPath.hasPrefix("/group/") {
                    let remainder = String(rawPath.dropFirst("/group/".count))
                    if request.method == "GET", remainder.hasSuffix("/delay") {
                        let rawName = String(remainder.dropLast("/delay".count))
                        if !rawName.isEmpty, !rawName.contains("/") {
                            let groupName = rawName.removingPercentEncoding ?? rawName
                            let targetURL = request.query["url"] ?? LatencyTestPreferences.probeURL
                            let timeout = Int(request.query["timeout"] ?? "") ?? Int(LatencyTestPreferences.timeoutMilliseconds)
                            let delays = try await delegate.measureGroupDelay(name: groupName, url: targetURL, timeoutMs: timeout)
                            try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: delays)
                            return
                        }
                    } else if request.method == "GET", !remainder.isEmpty, !remainder.contains("/") {
                        let groupName = remainder.removingPercentEncoding ?? remainder
                        let proxies = await delegate.controllerProxies()
                        guard let info = proxies[groupName], info.all != nil else {
                            sendJSONError(connection: connection, status: 404, reason: "Not Found", allowedOrigin: allowedOrigin, message: "Proxy group not found")
                            return
                        }
                        try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: info)
                        return
                    }
                } else if request.method == "PUT", rawPath.hasPrefix("/providers/proxies/") {
                    let rawName = String(rawPath.dropFirst("/providers/proxies/".count))
                    if !rawName.isEmpty, !rawName.contains("/") {
                        let name = rawName.removingPercentEncoding ?? rawName
                        try await delegate.refreshProxyProvider(name: name)
                        sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())
                        return
                    }
                } else if request.method == "PUT", rawPath.hasPrefix("/providers/rules/") {
                    let rawName = String(rawPath.dropFirst("/providers/rules/".count))
                    if !rawName.isEmpty, !rawName.contains("/") {
                        let name = rawName.removingPercentEncoding ?? rawName
                        try await delegate.refreshRuleProvider(name: name)
                        sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())
                        return
                    }
                } else if request.method == "PUT", rawPath.hasPrefix("/aether/profiles/") {
                    let rawID = String(rawPath.dropFirst("/aether/profiles/".count))
                    if !rawID.isEmpty, !rawID.contains("/") {
                        let idOrName = rawID.removingPercentEncoding ?? rawID
                        try await delegate.activateControllerProfile(idOrName: idOrName)
                        sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())
                        return
                    }
                } else if rawPath.hasPrefix("/proxies/") {
                    let remainder = String(rawPath.dropFirst("/proxies/".count))
                    if request.method == "GET", remainder.hasSuffix("/delay") {
                        let rawName = String(remainder.dropLast("/delay".count))
                        if !rawName.isEmpty, !rawName.contains("/") {
                            let name = rawName.removingPercentEncoding ?? rawName
                            let targetURL = request.query["url"] ?? "https://www.gstatic.com/generate_204"
                            let timeout = Int(request.query["timeout"] ?? "") ?? 5_000
                            let delay = try await delegate.measureProxyDelay(name: name, url: targetURL, timeoutMs: timeout)
                            struct DelayPayload: Encodable { let delay: UInt32 }
                            try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: DelayPayload(delay: delay))
                            return
                        }
                    } else if request.method == "GET", !remainder.isEmpty, !remainder.contains("/") {
                        let name = remainder.removingPercentEncoding ?? remainder
                        let proxies = await delegate.controllerProxies()
                        guard let info = proxies[name] else {
                            sendJSONError(connection: connection, status: 404, reason: "Not Found", allowedOrigin: allowedOrigin, message: "Proxy not found")
                            return
                        }
                        try sendEncodable(connection: connection, status: 200, reason: "OK", allowedOrigin: allowedOrigin, value: info)
                        return
                    } else if request.method == "PUT", !remainder.isEmpty, !remainder.contains("/") {
                        let name = remainder.removingPercentEncoding ?? remainder
                        struct SelectBody: Decodable { let name: String }
                        let body = try JSONDecoder().decode(SelectBody.self, from: request.body)
                        try await delegate.selectProxy(group: name, name: body.name)
                        sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())
                        return
                    }
                } else if request.method == "DELETE", rawPath.hasPrefix("/connections/") {
                    let rawID = String(rawPath.dropFirst("/connections/".count))
                    if !rawID.isEmpty, !rawID.contains("/") {
                        let connID = rawID.removingPercentEncoding ?? rawID
                        try await delegate.closeConnection(id: connID)
                        sendHTTPResponseAndClose(connection: connection, status: 204, reason: "No Content", allowedOrigin: allowedOrigin, body: Data())
                        return
                    }
                }
                sendJSONError(connection: connection, status: 404, reason: "Not Found", allowedOrigin: allowedOrigin, message: "Not found")
            }
        } catch let routeError as ExternalControllerRouteError {
            switch routeError {
            case let .notFound(msg):
                sendJSONError(connection: connection, status: 404, reason: "Not Found", allowedOrigin: allowedOrigin, message: msg)
            case let .badRequest(msg):
                sendJSONError(connection: connection, status: 400, reason: "Bad Request", allowedOrigin: allowedOrigin, message: msg)
            case let .gatewayTimeout(msg):
                sendJSONError(connection: connection, status: 504, reason: "Gateway Timeout", allowedOrigin: allowedOrigin, message: msg)
            case let .internalError(msg):
                sendJSONError(connection: connection, status: 500, reason: "Internal Server Error", allowedOrigin: allowedOrigin, message: msg)
            }
        } catch is DecodingError {
            sendJSONError(connection: connection, status: 400, reason: "Bad Request", allowedOrigin: allowedOrigin, message: "Invalid JSON request body")
        } catch {
            sendJSONError(connection: connection, status: 500, reason: "Internal Server Error", allowedOrigin: allowedOrigin, message: error.localizedDescription)
        }
    }

    private func handleWebSocketUpgrade(_ request: ParsedRequest, allowedOrigin: String?, on connection: NWConnection) async {
        let kind: WebSocketStreamKind
        switch request.path {
        case "/traffic": kind = .traffic
        case "/memory": kind = .memory
        case "/connections": kind = .connections
        case "/logs": kind = .logs
        default:
            sendJSONError(connection: connection, status: 404, reason: "Not Found", allowedOrigin: allowedOrigin, message: "Unknown WebSocket stream")
            return
        }

        guard let wsKey = request.headers["sec-websocket-key"], !wsKey.isEmpty else {
            sendJSONError(connection: connection, status: 400, reason: "Bad Request", allowedOrigin: allowedOrigin, message: "Missing Sec-WebSocket-Key")
            return
        }

        let acceptDigest = Insecure.SHA1.hash(data: Data((wsKey + Self.websocketGUID).utf8))
        let acceptValue = Data(acceptDigest).base64EncodedString()
        var headers = [
            "HTTP/1.1 101 Switching Protocols",
            "Upgrade: websocket",
            "Connection: Upgrade",
            "Sec-WebSocket-Accept: \(acceptValue)",
        ]
        if let allowedOrigin {
            headers.append("Access-Control-Allow-Origin: \(allowedOrigin)")
            headers.append("Vary: Origin")
        }
        headers.append("")
        headers.append("")
        let responseHeaders = headers.joined(separator: "\r\n")

        connection.send(content: Data(responseHeaders.utf8), completion: .contentProcessed { [weak self] error in
            guard let self, error == nil else {
                connection.cancel()
                return
            }
            self.startWebSocketPump(kind: kind, on: connection)
            self.drainWebSocketInbound(on: connection)
        })
    }

    private func startWebSocketPump(kind: WebSocketStreamKind, on connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        let task = Task { [weak self] in
            var lastDeliveredSeq: UInt64 = 0
            var sentPlaceholder = false
            var fallbackSequencer = ExternalControllerLogSequencer(maxRetained: 256)
            while !Task.isCancelled {
                guard let self, let delegate = self.delegate else { break }
                do {
                    switch kind {
                    case .traffic:
                        let sample = await delegate.controllerTrafficSample()
                        let payload = try Self.encoder.encode(sample)
                        try await self.sendWebSocketTextFrame(payload, on: connection)
                    case .memory:
                        let sample = await delegate.controllerMemorySample()
                        let payload = try Self.encoder.encode(sample)
                        try await self.sendWebSocketTextFrame(payload, on: connection)
                    case .connections:
                        let snapshot = await delegate.controllerConnectionsSnapshot()
                        let payload = try Self.encoder.encode(snapshot)
                        try await self.sendWebSocketTextFrame(payload, on: connection)
                    case .logs:
                        let rawEntries = await delegate.controllerRecentLogs()
                        if rawEntries.isEmpty {
                            if !sentPlaceholder && lastDeliveredSeq == 0 {
                                let placeholder = ExternalControllerLogSample(type: "info", payload: "Connected to AetherRoute log stream")
                                let payload = try Self.encoder.encode(placeholder)
                                try await self.sendWebSocketTextFrame(payload, on: connection)
                                sentPlaceholder = true
                            }
                        } else {
                            let sequencedEntries: [ExternalControllerLogSample]
                            if rawEntries.contains(where: { $0.seq > 0 }) {
                                sequencedEntries = rawEntries
                            } else {
                                sequencedEntries = fallbackSequencer.ingest(lines: rawEntries.map(\.payload))
                            }
                            let pending = sequencedEntries
                                .filter { $0.seq > lastDeliveredSeq }
                                .sorted { $0.seq < $1.seq }
                            for entry in pending {
                                let payload = try Self.encoder.encode(entry)
                                try await self.sendWebSocketTextFrame(payload, on: connection)
                                lastDeliveredSeq = entry.seq
                            }
                        }
                    }
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    break
                }
            }
            connection.cancel()
        }
        stateLock.withLock {
            if activeConnections[id] != nil {
                streamTasks[id] = task
            } else {
                task.cancel()
            }
        }
    }

    private func drainWebSocketInbound(
        on connection: NWConnection,
        buffer: Data = Data()
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8_192) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if error != nil || isComplete {
                connection.cancel()
                return
            }
            var accumulated = buffer
            if let data {
                // Guard against unbounded framing buffers from misbehaving clients.
                if accumulated.count + data.count > 65_536 {
                    connection.cancel()
                    return
                }
                accumulated.append(data)
            }

            while let parsed = Self.consumeWebSocketFrame(from: &accumulated) {
                switch parsed.opcode {
                case 0x8:
                    let closeFrame = Self.encodeWebSocketFrame(opcode: 0x8, payload: Data())
                    connection.send(content: closeFrame, completion: .contentProcessed { _ in
                        connection.cancel()
                    })
                    return
                case 0x9:
                    // RFC 6455 §5.5.3: Pong must echo the exact Ping application data.
                    let pongFrame = Self.encodeWebSocketFrame(opcode: 0xA, payload: parsed.payload)
                    connection.send(content: pongFrame, completion: .contentProcessed { _ in })
                default:
                    break
                }
            }
            self.drainWebSocketInbound(on: connection, buffer: accumulated)
        }
    }

    public static func consumeWebSocketFrame(from buffer: inout Data) -> (opcode: UInt8, payload: Data)? {
        guard buffer.count >= 2 else { return nil }
        let first = buffer[buffer.startIndex]
        let second = buffer[buffer.index(buffer.startIndex, offsetBy: 1)]
        let opcode = first & 0x0F
        let masked = (second & 0x80) != 0
        var length = UInt64(second & 0x7F)
        var offset = 2
        if length == 126 {
            guard buffer.count >= offset + 2 else { return nil }
            let hi = UInt64(buffer[buffer.index(buffer.startIndex, offsetBy: offset)])
            let lo = UInt64(buffer[buffer.index(buffer.startIndex, offsetBy: offset + 1)])
            length = (hi << 8) | lo
            offset += 2
        } else if length == 127 {
            guard buffer.count >= offset + 8 else { return nil }
            var extended: UInt64 = 0
            for i in 0..<8 {
                extended = (extended << 8) | UInt64(buffer[buffer.index(buffer.startIndex, offsetBy: offset + i)])
            }
            length = extended
            offset += 8
        }
        guard length <= 65_536 else {
            buffer.removeAll()
            return (opcode: 0x8, payload: Data())
        }
        let maskLen = masked ? 4 : 0
        let totalNeeded = offset + maskLen + Int(length)
        guard buffer.count >= totalNeeded else { return nil }
        var maskKey: [UInt8] = []
        if masked {
            maskKey = Array(buffer[buffer.index(buffer.startIndex, offsetBy: offset)..<buffer.index(buffer.startIndex, offsetBy: offset + 4)])
            offset += 4
        }
        let payloadStart = buffer.index(buffer.startIndex, offsetBy: offset)
        let payloadEnd = buffer.index(payloadStart, offsetBy: Int(length))
        var payload = Data(buffer[payloadStart..<payloadEnd])
        if masked, maskKey.count == 4 {
            for i in 0..<payload.count {
                payload[i] ^= maskKey[i & 3]
            }
        }
        buffer.removeFirst(totalNeeded)
        return (opcode: opcode, payload: payload)
    }

    private func sendWebSocketTextFrame(_ payload: Data, on connection: NWConnection) async throws {
        let frame = Self.encodeWebSocketFrame(opcode: 0x1, payload: payload)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: frame, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            })
        }
    }

    public static func encodeWebSocketFrame(opcode: UInt8, payload: Data) -> Data {
        var frame = Data()
        frame.append(0x80 | (opcode & 0x0F))
        let count = payload.count
        if count <= 125 {
            frame.append(UInt8(count))
        } else if count <= Int(UInt16.max) {
            frame.append(126)
            var len = UInt16(count).bigEndian
            frame.append(Data(bytes: &len, count: 2))
        } else {
            frame.append(127)
            var len = UInt64(count).bigEndian
            frame.append(Data(bytes: &len, count: 8))
        }
        frame.append(payload)
        return frame
    }

    private func isAuthorized(_ request: ParsedRequest) -> Bool {
        let expected = currentSecret()
        if let auth = request.headers["authorization"] {
            let trimmed = auth.trimmingCharacters(in: .whitespaces)
            let prefix = "bearer "
            if trimmed.lowercased().hasPrefix(prefix) {
                let provided = String(trimmed.dropFirst(prefix.count))
                return ExternalControllerAuth.constantTimeEquals(provided, expected)
            }
        }
        if let queryToken = request.query["token"] {
            return ExternalControllerAuth.constantTimeEquals(queryToken, expected)
        }
        return false
    }

    private func isAllowedOrigin(_ origin: String) -> Bool {
        let lowered = origin.lowercased()
        if allowedOrigins.contains(lowered) {
            return true
        }
        guard let components = URLComponents(string: lowered),
              let scheme = components.scheme,
              (scheme == "http" || scheme == "https"),
              let host = components.host else {
            return false
        }
        return host == "127.0.0.1" || host == "localhost" || host == "::1" || host == "[::1]"
    }

    private static func isLoopbackHostHeader(_ rawHost: String) -> Bool {
        let trimmed = rawHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty,
              !trimmed.contains("/"),
              !trimmed.contains("@"),
              !trimmed.contains(where: \.isWhitespace) else {
            return false
        }
        if trimmed.hasPrefix("[") {
            guard let closeIdx = trimmed.firstIndex(of: "]") else { return false }
            let hostPart = String(trimmed[trimmed.index(after: trimmed.startIndex)..<closeIdx])
            let remainder = trimmed[trimmed.index(after: closeIdx)...]
            if !remainder.isEmpty {
                guard remainder.hasPrefix(":"),
                      let port = Int(remainder.dropFirst()),
                      (1...65_535).contains(port) else { return false }
            }
            return hostPart == "::1"
        }
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2 {
            guard let port = Int(parts[1]), (1...65_535).contains(port) else { return false }
            return parts[0] == "127.0.0.1" || parts[0] == "localhost"
        } else if parts.count == 1 {
            return parts[0] == "127.0.0.1" || parts[0] == "localhost"
        }
        return false
    }

    private func sendEncodable<T: Encodable>(
        connection: NWConnection,
        status: Int,
        reason: String,
        allowedOrigin: String?,
        value: T
    ) throws {
        let data = try Self.encoder.encode(value)
        sendJSONData(connection: connection, status: status, reason: reason, allowedOrigin: allowedOrigin, data: data)
    }

    private func sendJSONError(
        connection: NWConnection,
        status: Int,
        reason: String,
        allowedOrigin: String?,
        message: String
    ) {
        struct ErrorEnvelope: Encodable { let message: String }
        let data = (try? Self.encoder.encode(ErrorEnvelope(message: message)))
            ?? Data("{\"message\":\"Error\"}".utf8)
        sendJSONData(connection: connection, status: status, reason: reason, allowedOrigin: allowedOrigin, data: data)
    }

    private func sendJSONData(
        connection: NWConnection,
        status: Int,
        reason: String,
        allowedOrigin: String?,
        data: Data
    ) {
        sendHTTPResponseAndClose(
            connection: connection,
            status: status,
            reason: reason,
            allowedOrigin: allowedOrigin,
            contentType: "application/json; charset=utf-8",
            body: data
        )
    }

    private func sendHTMLResponseAndClose(
        connection: NWConnection,
        html: String
    ) {
        let body = Data(html.utf8)
        let lines = [
            "HTTP/1.1 200 OK",
            "Connection: close",
            "Content-Type: text/html; charset=utf-8",
            "Content-Length: \(body.count)",
            "Cache-Control: no-store",
            "X-Frame-Options: DENY",
            "X-Content-Type-Options: nosniff",
            "Content-Security-Policy: \(ExternalControllerDashboardHTML.cspHeaderValue)",
            "",
            "",
        ]
        var payload = Data(lines.joined(separator: "\r\n").utf8)
        payload.append(body)
        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func sendHTTPResponseAndClose(
        connection: NWConnection,
        status: Int,
        reason: String,
        allowedOrigin: String?,
        contentType: String? = nil,
        body: Data
    ) {
        var lines = [
            "HTTP/1.1 \(status) \(reason)",
            "Connection: close",
            "Content-Length: \(body.count)",
        ]
        if let allowedOrigin {
            lines.append("Access-Control-Allow-Origin: \(allowedOrigin)")
            lines.append("Vary: Origin")
            lines.append("Access-Control-Allow-Methods: GET, POST, PUT, PATCH, DELETE, OPTIONS")
            lines.append("Access-Control-Allow-Headers: Authorization, Content-Type, X-Requested-With")
            lines.append("Access-Control-Allow-Private-Network: true")
            lines.append("Access-Control-Max-Age: 86400")
        }
        if let contentType {
            lines.append("Content-Type: \(contentType)")
        }
        lines.append("")
        lines.append("")
        var payload = Data(lines.joined(separator: "\r\n").utf8)
        payload.append(body)
        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private static func parseContentLength(in headerText: String) -> Int? {
        for line in headerText.split(separator: "\r\n") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            if name == "content-length" {
                let raw = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                guard let value = Int(raw), value >= 0 else { return nil }
                return value
            }
        }
        return 0
    }

    private static func parseHTTPHeader(headerText: String, body: Data) -> ParsedRequest? {
        let rawLines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = rawLines.first else { return nil }
        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else { return nil }
        let method = String(parts[0]).uppercased()
        let rawTarget = String(parts[1])

        let normalizedTarget = rawTarget.hasPrefix("/") ? rawTarget : "/\(rawTarget)"
        let components = URLComponents(string: "http://127.0.0.1" + normalizedTarget)
        let path = components?.path ?? normalizedTarget
        let rawPathFallback = normalizedTarget
            .split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            .first
            .map(String.init) ?? normalizedTarget
        let percentEncodedPath = components?.percentEncodedPath ?? rawPathFallback
        var query: [String: String] = [:]
        for item in components?.queryItems ?? [] {
            if let value = item.value {
                query[item.name] = value
            }
        }

        var headers: [String: String] = [:]
        for line in rawLines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        return ParsedRequest(
            method: method,
            path: path,
            percentEncodedPath: percentEncodedPath,
            query: query,
            headers: headers,
            body: body
        )
    }
}
