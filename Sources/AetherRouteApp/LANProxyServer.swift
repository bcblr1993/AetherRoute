import Darwin
import Foundation
import Network
import OSLog

#if canImport(AetherRouteKit)
import AetherRouteKit
#endif

/// Bidirectional TCP stream abstraction used when `LANProxyServerController`
/// routes outbound proxy requests through an in-process protocol engine
/// (Pure System Proxy Mode) instead of relying on a System Extension.
protocol LANProxyOutboundFlow: AnyObject, Sendable {
    func read(completion: @escaping @Sendable (Result<(Data, Bool), Error>) -> Void)
    func write(_ data: Data, completion: @escaping @Sendable (Error?) -> Void)
    func finishWrite(completion: @escaping @Sendable (Error?) -> Void)
    func cancel()
}

/// Pluggable outbound transport factory for `LANProxyServerController`.
/// When `nil`, sessions dial directly via `NWConnection` so traffic follows the
/// active TUN or Transparent Proxy System Extension.
protocol LANProxyOutboundTransport: AnyObject, Sendable {
    func openTCPFlow(
        host: String,
        port: UInt16,
        sourceHost: String?,
        sourcePort: UInt16?,
        completion: @escaping @Sendable (Result<any LANProxyOutboundFlow, Error>) -> Void
    )

    /// Opens an outbound TCP flow with LAN-origin SSRF context so Pure System
    /// Proxy `DIRECT` dialers can enforce loopback/private target filtering on
    /// the actual dialed IP without performing host `getaddrinfo` preflights.
    func openTCPFlow(
        host: String,
        port: UInt16,
        sourceHost: String?,
        sourcePort: UInt16?,
        clientIsLoopback: Bool,
        blockPrivateTargets: Bool,
        completion: @escaping @Sendable (Result<any LANProxyOutboundFlow, Error>) -> Void
    )
}

extension LANProxyOutboundTransport {
    func openTCPFlow(
        host: String,
        port: UInt16,
        sourceHost: String?,
        sourcePort: UInt16?,
        clientIsLoopback: Bool,
        blockPrivateTargets: Bool,
        completion: @escaping @Sendable (Result<any LANProxyOutboundFlow, Error>) -> Void
    ) {
        openTCPFlow(
            host: host,
            port: port,
            sourceHost: sourceHost,
            sourcePort: sourcePort,
            completion: completion
        )
    }
}

/// High-performance local area network (LAN) proxy gateway.
///
/// Listens on 0.0.0.0 and serves HTTP CONNECT, standard HTTP proxy, and SOCKS5
/// connection requests originating from other devices (e.g. phones, TVs, tablets)
/// on the same Wi-Fi / local network.
///
/// Running in the main application process avoids the strict 15MB NetworkExtension
/// Jetsam limit, and its outbound connections automatically follow whichever active
/// engine (TUN or Transparent Proxy) is running on this Mac.
@MainActor
final class LANProxyServerController: ObservableObject {
    static let shared = LANProxyServerController()
    nonisolated static let maxConcurrentSessions = 256

    @Published private(set) var isRunning = false
    @Published private(set) var isReady = false
    @Published private(set) var isLoopbackOnly = false
    @Published private(set) var activeHTTPPort: Int = 7_890
    @Published private(set) var activeSOCKSPort: Int = 7_891
    @Published private(set) var currentLANIP: String = "127.0.0.1"
    private(set) var activeConnectionsCount: Int = 0
    @Published private(set) var statusMessage: String?
    @Published private(set) var statusFailure: LANProxyStatusFailure?

    static var localizedFailureFormatter: (@MainActor (LANProxyStatusFailure) -> String)?

    var onListenerReady: (() -> Void)?
    var onListenerFailure: ((Int, Error) -> Void)?
    /// Optional in-process protocol engine transport for Pure System Proxy Mode.
    var outboundTransport: (any LANProxyOutboundTransport)? {
        didSet {
            let transport = outboundTransport
            let rt = runtime
            serverQueue.sync { rt.outboundTransport = transport }
        }
    }
    /// Optional provider returning the public MITM Root CA certificate (PEM/DER bytes)
    /// for LAN mobile device onboarding via `GET /ca.crt`. Never exposes private keys.
    var caCertificateProvider: (@Sendable () -> Data?)? {
        didSet {
            let provider = caCertificateProvider
            let rt = runtime
            serverQueue.sync { rt.caCertificateProvider = provider }
        }
    }

    private static let logger = Logger(
        subsystem: "com.aetherroute.desktop",
        category: "lan-proxy"
    )

    private var httpListener: NWListener?
    private var socksListener: NWListener?
    private var httpListenerReady = false
    private var socksListenerReady = false
    private var startGeneration: UInt64 = 0
    private let runtime = LANProxyServerRuntime()
    private var configuredAuthentication: LANProxyAuthentication?
    private var allowedClientCIDRs: [String] = []
    private var blockLANPrivateTargets: Bool = true
    private var pathMonitor: NWPathMonitor?
    private let pathMonitorQueue = DispatchQueue(
        label: "com.aetherroute.desktop.lan-proxy-monitor",
        qos: .utility
    )
    private let serverQueue = DispatchQueue(
        label: "com.aetherroute.desktop.lan-proxy-server",
        qos: .userInitiated
    )

    private init() {
        refreshLANIP()
        startPathMonitor()
    }

    deinit {
        pathMonitor?.cancel()
    }

    private func startPathMonitor() {
        guard pathMonitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let previousIP = self.currentLANIP
                self.refreshLANIP()
                if previousIP != self.currentLANIP {
                    Self.logger.info("stage=pathUpdate lan_ip_changed from=\(previousIP, privacy: .public) to=\(self.currentLANIP, privacy: .public)")
                }
            }
        }
        monitor.start(queue: pathMonitorQueue)
        self.pathMonitor = monitor
    }

    func refreshLANIP() {
        if let ip = LANAddressResolver.primaryIPv4Address() {
            currentLANIP = ip
        } else {
            currentLANIP = "127.0.0.1"
        }
        var localAddresses = Self.currentLocalInterfaceAddresses()
        localAddresses.insert(currentLANIP.lowercased())
        let ipSnapshot = currentLANIP
        let rt = runtime
        serverQueue.sync {
            rt.currentLANIP = ipSnapshot
            rt.cachedLocalInterfaceAddresses = localAddresses
        }
    }

    func updateConfiguration(
        settings: LocalProxySettings,
        lanPassword: String?,
        isTunnelConnected: Bool = false,
        allowStandaloneLoopback: Bool = false
    ) {
        refreshLANIP()
        let trimmedUser = settings.lanAuthenticationUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let missingRequiredAuth: Bool
        if settings.lanAuthenticationEnabled {
            if !trimmedUser.isEmpty,
               let password = lanPassword,
               !password.isEmpty {
                configuredAuthentication = LANProxyAuthentication(username: trimmedUser, password: password)
                missingRequiredAuth = false
            } else {
                configuredAuthentication = nil
                missingRequiredAuth = true
            }
        } else {
            configuredAuthentication = nil
            missingRequiredAuth = false
        }
        allowedClientCIDRs = settings.lanAllowedClientCIDRs
        blockLANPrivateTargets = settings.blockLANPrivateTargets
        syncPolicyToRuntime()

        let shouldRun = isTunnelConnected && (
            settings.allowLAN
                || (allowStandaloneLoopback && (
                    settings.setAsSystemProxy
                        || settings.isEnabled
                        || outboundTransport != nil
                ))
        )
        let loopbackOnly = !settings.allowLAN
        if shouldRun {
            // Fail CLOSED: never expose a non-loopback LAN proxy when authentication
            // is enabled but username or password is missing (e.g. Keychain locked).
            if !loopbackOnly && missingRequiredAuth {
                reportListenerFailure(
                    port: settings.httpPort,
                    type: "Authentication",
                    error: LANProxyError.authenticationCredentialsMissing
                )
                return
            }
            if isRunning && (
                activeHTTPPort != settings.httpPort
                    || activeSOCKSPort != settings.socksPort
                    || isLoopbackOnly != loopbackOnly
            ) {
                stop()
                start(
                    httpPort: settings.httpPort,
                    socksPort: settings.socksPort,
                    loopbackOnly: loopbackOnly
                )
            } else if !isRunning {
                start(
                    httpPort: settings.httpPort,
                    socksPort: settings.socksPort,
                    loopbackOnly: loopbackOnly
                )
            }
        } else {
            if isRunning {
                stop()
            }
        }
    }

    func start(httpPort: Int, socksPort: Int, loopbackOnly: Bool = false) {
        guard !isRunning else { return }
        refreshLANIP()
        startGeneration &+= 1
        let generation = startGeneration
        runtime.setGeneration(generation)
        httpListenerReady = false
        socksListenerReady = false
        isReady = false

        var portsToCheck = [httpPort]
        if httpPort != socksPort, (1...65_535).contains(socksPort) {
            portsToCheck.append(socksPort)
        }

        do {
            let httpParameters = NWParameters.tcp
            httpParameters.allowLocalEndpointReuse = true
            guard let httpPortValue = UInt16(exactly: httpPort),
                  httpPortValue > 0,
                  let httpNWPort = NWEndpoint.Port(rawValue: httpPortValue) else {
                throw LANProxyError.invalidPort(httpPort)
            }
            let newHTTPListener: NWListener
            if loopbackOnly {
                httpParameters.requiredLocalEndpoint = .hostPort(
                    host: .ipv4(.loopback),
                    port: httpNWPort
                )
                newHTTPListener = try NWListener(using: httpParameters)
            } else {
                newHTTPListener = try NWListener(using: httpParameters, on: httpNWPort)
            }

            let httpListenerID = ObjectIdentifier(newHTTPListener)
            let rt = self.runtime
            let queue = self.serverQueue
            let countCallback: @Sendable (Int) -> Void = { [weak self] count in
                Task { @MainActor [weak self] in
                    self?.activeConnectionsCount = count
                }
            }
            newHTTPListener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    self?.handleListenerState(
                        state,
                        listenerID: httpListenerID,
                        port: httpPort,
                        type: "Mixed/HTTP"
                    )
                }
            }

            newHTTPListener.newConnectionHandler = { connection in
                rt.acceptConnection(
                    connection,
                    listenerID: httpListenerID,
                    defaultMode: .mixed,
                    queue: queue,
                    onCountUpdate: countCallback
                )
            }

            self.httpListener = newHTTPListener
            self.activeHTTPPort = httpPort

            // Optional dedicated SOCKS5 listener if different from HTTP port
            var createdSOCKSListener: NWListener?
            var createdSOCKSListenerID: ObjectIdentifier?
            if httpPort != socksPort {
                guard let socksPortValue = UInt16(exactly: socksPort),
                      socksPortValue > 0,
                      let socksNWPort = NWEndpoint.Port(rawValue: socksPortValue) else {
                    throw LANProxyError.invalidPort(socksPort)
                }
                let socksParameters = NWParameters.tcp
                socksParameters.allowLocalEndpointReuse = true
                let newSOCKSListener: NWListener
                if loopbackOnly {
                    socksParameters.requiredLocalEndpoint = .hostPort(
                        host: .ipv4(.loopback),
                        port: socksNWPort
                    )
                    newSOCKSListener = try NWListener(using: socksParameters)
                } else {
                    newSOCKSListener = try NWListener(using: socksParameters, on: socksNWPort)
                }

                let socksListenerID = ObjectIdentifier(newSOCKSListener)
                createdSOCKSListenerID = socksListenerID
                newSOCKSListener.stateUpdateHandler = { [weak self] state in
                    Task { @MainActor [weak self] in
                        self?.handleListenerState(
                            state,
                            listenerID: socksListenerID,
                            port: socksPort,
                            type: "SOCKS5"
                        )
                    }
                }

                newSOCKSListener.newConnectionHandler = { connection in
                    rt.acceptConnection(
                        connection,
                        listenerID: socksListenerID,
                        defaultMode: .socks5Only,
                        queue: queue,
                        onCountUpdate: countCallback
                    )
                }

                self.socksListener = newSOCKSListener
                self.activeSOCKSPort = socksPort
                createdSOCKSListener = newSOCKSListener
            } else {
                self.activeSOCKSPort = socksPort
            }

            self.isLoopbackOnly = loopbackOnly
            self.isRunning = true
            self.statusFailure = nil
            self.statusMessage = nil

            let authSnapshot = configuredAuthentication
            let cidrsSnapshot = allowedClientCIDRs
            let blockPrivateSnapshot = blockLANPrivateTargets
            let transportSnapshot = outboundTransport
            let caProviderSnapshot = caCertificateProvider
            let socksIDSnapshot = createdSOCKSListenerID
            serverQueue.sync {
                rt.isRunning = true
                rt.isLoopbackOnly = loopbackOnly
                rt.activeHTTPPort = httpPort
                rt.activeSOCKSPort = socksPort
                rt.httpListenerID = httpListenerID
                rt.socksListenerID = socksIDSnapshot
                rt.configuredAuthentication = authSnapshot
                rt.allowedClientCIDRs = cidrsSnapshot
                rt.blockLANPrivateTargets = blockPrivateSnapshot
                rt.outboundTransport = transportSnapshot
                rt.caCertificateProvider = caProviderSnapshot
            }

            let checkPorts = portsToCheck
            let socksListenerToStart = createdSOCKSListener
            queue.async { [weak self] in
                guard rt.currentGeneration() == generation else { return }
                for checkPort in checkPorts {
                    if Self.isPortActivelyListening(checkPort) {
                        let conflictError = NSError(
                            domain: NSPOSIXErrorDomain,
                            code: Int(EADDRINUSE),
                            userInfo: [NSLocalizedDescriptionKey: String(cString: strerror(EADDRINUSE))]
                        )
                        Task { @MainActor [weak self] in
                            guard let self, self.isRunning, self.startGeneration == generation else { return }
                            self.reportListenerFailure(port: checkPort, type: "Prebind", error: conflictError)
                        }
                        return
                    }
                }
                guard rt.currentGeneration() == generation else { return }
                newHTTPListener.start(queue: queue)
                socksListenerToStart?.start(queue: queue)
            }
            Self.logger.info("stage=start lan_ip=\(self.currentLANIP, privacy: .public) http_port=\(httpPort) socks_port=\(socksPort)")
        } catch {
            Self.logger.error("stage=start failed error=\(error.localizedDescription, privacy: .public)")
            self.reportListenerFailure(port: httpPort, type: "Start", error: error)
        }
    }

    func stop() {
        startGeneration &+= 1
        runtime.setGeneration(startGeneration)
        httpListener?.cancel()
        httpListener = nil
        httpListenerReady = false

        socksListener?.cancel()
        socksListener = nil
        socksListenerReady = false

        let rt = runtime
        serverQueue.sync {
            rt.stopAllSessions()
        }
        activeConnectionsCount = 0
        isLoopbackOnly = false
        isReady = false
        isRunning = false
        statusFailure = nil
        statusMessage = nil
        Self.logger.info("stage=stop completed")
    }

    private func syncPolicyToRuntime() {
        let authSnapshot = configuredAuthentication
        let cidrsSnapshot = allowedClientCIDRs
        let blockPrivateSnapshot = blockLANPrivateTargets
        let transportSnapshot = outboundTransport
        let caProviderSnapshot = caCertificateProvider
        let rt = runtime
        serverQueue.sync {
            rt.configuredAuthentication = authSnapshot
            rt.allowedClientCIDRs = cidrsSnapshot
            rt.blockLANPrivateTargets = blockPrivateSnapshot
            rt.outboundTransport = transportSnapshot
            rt.caCertificateProvider = caProviderSnapshot
        }
    }

    /// Detects whether another process already owns an active TCP LISTEN socket on `127.0.0.1:port`
    /// before starting `NWListener` (which uses `allowLocalEndpointReuse` for `TIME_WAIT` recovery
    /// and could otherwise co-bind if the foreign process set `SO_REUSEPORT`).
    nonisolated private static func isPortActivelyListening(_ port: Int) -> Bool {
        guard (1...65_535).contains(port) else { return false }
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }

        let flags = Darwin.fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = Darwin.fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(port).bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if rc == 0 {
            return true
        }
        guard errno == EINPROGRESS else {
            return false
        }

        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        let pollRC = Darwin.poll(&pfd, 1, 40)
        guard pollRC > 0, (pfd.revents & Int16(POLLOUT)) != 0 else {
            return false
        }
        var soError: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        if Darwin.getsockopt(fd, SOL_SOCKET, SO_ERROR, &soError, &len) == 0 {
            return soError == 0
        }
        return false
    }

    private func isCurrentListener(_ listenerID: ObjectIdentifier) -> Bool {
        if let httpListener, ObjectIdentifier(httpListener) == listenerID {
            return true
        }
        if let socksListener, ObjectIdentifier(socksListener) == listenerID {
            return true
        }
        return false
    }

    private func reportListenerFailure(port: Int, type: String, error: Error) {
        Self.logger.error("stage=listenerFailed type=\(type, privacy: .public) port=\(port) error=\(error.localizedDescription, privacy: .public)")
        self.stop()
        let failure = LANProxyStatusFailure(port: port, error: error)
        self.statusFailure = failure
        self.statusMessage = Self.localizedFailureFormatter?(failure) ?? failure.localizedDescription
        self.onListenerFailure?(port, error)
    }

    private func handleListenerState(
        _ state: NWListener.State,
        listenerID: ObjectIdentifier,
        port: Int,
        type: String
    ) {
        guard isRunning, isCurrentListener(listenerID) else { return }
        switch state {
        case .ready:
            Self.logger.info("stage=listenerReady type=\(type, privacy: .public) port=\(port)")
            if let httpListener, ObjectIdentifier(httpListener) == listenerID {
                httpListenerReady = true
            }
            if let socksListener, ObjectIdentifier(socksListener) == listenerID {
                socksListenerReady = true
            }
            let allReady = httpListenerReady && (socksListener == nil || socksListenerReady)
            if allReady && !isReady {
                isReady = true
                onListenerReady?()
            }
        case let .failed(error):
            reportListenerFailure(port: port, type: type, error: error)
        case .cancelled:
            Self.logger.info("stage=listenerCancelled type=\(type, privacy: .public)")
        default:
            break
        }
    }

    private static func currentLocalInterfaceAddresses() -> Set<String> {
        var addresses: Set<String> = []
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return addresses }
        defer { freeifaddrs(first) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            guard let addr = current.pointee.ifa_addr else { continue }
            let family = Int32(addr.pointee.sa_family)
            if family == AF_INET {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let text = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                    addresses.insert(LANProxySession.normalizeHostString(text))
                }
            } else if family == AF_INET6 {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let text = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                    addresses.insert(LANProxySession.normalizeHostString(text))
                }
            }
        }
        return addresses
    }
}

/// Queue-confined (`serverQueue`) runtime state for `LANProxyServerController`.
/// Handles incoming connection acceptance, CIDR checks, and session registry
/// entirely off `@MainActor` with a cached local-interface-address snapshot and
/// throttled UI connection-count updates.
private final class LANProxyServerRuntime: @unchecked Sendable {
    private static let logger = Logger(
        subsystem: "com.aetherroute.desktop",
        category: "lan-proxy"
    )
    private static let countSyncIntervalNs: UInt64 = 200_000_000 // 200 ms

    var isRunning = false
    var isLoopbackOnly = false
    var activeHTTPPort: Int = 7_890
    var activeSOCKSPort: Int = 7_891
    var currentLANIP: String = "127.0.0.1"
    var cachedLocalInterfaceAddresses: Set<String> = ["127.0.0.1", "::1"]
    var httpListenerID: ObjectIdentifier?
    var socksListenerID: ObjectIdentifier?
    var configuredAuthentication: LANProxyAuthentication?
    var allowedClientCIDRs: [String] = []
    var blockLANPrivateTargets: Bool = true
    var outboundTransport: (any LANProxyOutboundTransport)?
    var caCertificateProvider: (@Sendable () -> Data?)?
    var activeSessions: Set<LANProxySession> = []
    private var lastCountPublishNs: UInt64 = 0
    private var countSyncScheduled = false
    private var generationLock = os_unfair_lock()
    private var generationValue: UInt64 = 0

    func setGeneration(_ value: UInt64) {
        os_unfair_lock_lock(&generationLock)
        generationValue = value
        os_unfair_lock_unlock(&generationLock)
    }

    func currentGeneration() -> UInt64 {
        os_unfair_lock_lock(&generationLock)
        let value = generationValue
        os_unfair_lock_unlock(&generationLock)
        return value
    }

    func isCurrentListener(_ listenerID: ObjectIdentifier) -> Bool {
        listenerID == httpListenerID || listenerID == socksListenerID
    }

    func acceptConnection(
        _ connection: NWConnection,
        listenerID: ObjectIdentifier,
        defaultMode: LANProxyInitialMode,
        queue: DispatchQueue,
        onCountUpdate: @escaping @Sendable (Int) -> Void
    ) {
        guard isRunning, isCurrentListener(listenerID) else {
            connection.cancel()
            return
        }
        guard activeSessions.count < LANProxyServerController.maxConcurrentSessions else {
            Self.logger.warning("stage=connectionThrottled active=\(self.activeSessions.count) max=\(LANProxyServerController.maxConcurrentSessions)")
            connection.cancel()
            return
        }

        let clientIsLoopback = LANProxySession.endpointIsLoopback(connection.endpoint)
        if !isLoopbackOnly && !clientIsLoopback {
            guard let peerIP = LANProxySession.extractEndpointIPAddress(connection.endpoint),
                  LANClientCIDRMatcher.isClientAllowed(peerIP, configuredCIDRs: allowedClientCIDRs) else {
                Self.logger.warning("stage=connectionRejected reason=clientNotInCIDRWhitelist")
                connection.cancel()
                return
            }
        }

        var selfPorts: Set<Int> = [activeHTTPPort]
        if socksListenerID != nil {
            selfPorts.insert(activeSOCKSPort)
        }
        let localAddresses = cachedLocalInterfaceAddresses
        let sessionAuth = clientIsLoopback ? nil : configuredAuthentication

        let session = LANProxySession(
            clientConnection: connection,
            initialMode: defaultMode,
            queue: queue,
            selfPorts: selfPorts,
            localAddresses: localAddresses,
            clientIsLoopback: clientIsLoopback,
            authentication: sessionAuth,
            blockPrivateTargets: blockLANPrivateTargets,
            outboundTransport: outboundTransport,
            caCertificateProvider: caCertificateProvider,
            localBindAddress: isLoopbackOnly ? "127.0.0.1" : currentLANIP,
            onTerminated: { [weak self] closedSession in
                queue.async { [weak self] in
                    guard let self else { return }
                    self.activeSessions.remove(closedSession)
                    self.scheduleCountSync(queue: queue, onCountUpdate: onCountUpdate)
                }
            }
        )
        activeSessions.insert(session)
        scheduleCountSync(queue: queue, onCountUpdate: onCountUpdate)
        session.start()
    }

    func stopAllSessions() {
        isRunning = false
        httpListenerID = nil
        socksListenerID = nil
        countSyncScheduled = false
        for session in activeSessions {
            session.cancel()
        }
        activeSessions.removeAll()
    }

    private func scheduleCountSync(
        queue: DispatchQueue,
        onCountUpdate: @escaping @Sendable (Int) -> Void
    ) {
        let now = DispatchTime.now().uptimeNanoseconds
        let count = activeSessions.count
        if count == 0 || now &- lastCountPublishNs >= Self.countSyncIntervalNs {
            lastCountPublishNs = now
            onCountUpdate(count)
            return
        }
        guard !countSyncScheduled else { return }
        countSyncScheduled = true
        let remainingNs = Self.countSyncIntervalNs &- (now &- lastCountPublishNs)
        queue.asyncAfter(deadline: .now() + .nanoseconds(Int(remainingNs))) { [weak self] in
            guard let self else { return }
            self.countSyncScheduled = false
            self.lastCountPublishNs = DispatchTime.now().uptimeNanoseconds
            onCountUpdate(self.activeSessions.count)
        }
    }
}

enum LANProxyInitialMode: Sendable {
    case mixed
    case socks5Only
}

struct LANProxyAuthentication: Equatable, Sendable {
    let username: String
    let password: String

    func verify(username candidateUser: String, password candidatePassword: String) -> Bool {
        let userMatch = Self.constantTimeEquals(candidateUser, username)
        let passMatch = Self.constantTimeEquals(candidatePassword, password)
        return userMatch && passMatch
    }

    func verifyHTTPProxyAuthorization(_ headerValue: String) -> Bool {
        let trimmed = headerValue.trimmingCharacters(in: .whitespaces)
        let prefix = "basic "
        guard trimmed.lowercased().hasPrefix(prefix) else { return false }
        let encoded = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        guard !encoded.isEmpty,
              let decodedData = Data(base64Encoded: encoded),
              let decoded = String(data: decodedData, encoding: .utf8),
              let colonIndex = decoded.firstIndex(of: ":") else {
            return false
        }
        let user = String(decoded[..<colonIndex])
        let pass = String(decoded[decoded.index(after: colonIndex)...])
        return verify(username: user, password: pass)
    }

    private static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        guard !a.isEmpty, a.count == b.count else {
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

struct LANProxyStatusFailure: Equatable, Sendable, LocalizedError {
    enum Kind: Equatable, Sendable {
        case portInUse(Int)
        case invalidPort(Int)
        case permissionDenied(Int)
        case invalidHandshake
        case remoteConnectionFailed(String)
        case listenerFailed(port: Int, detail: String)
    }

    let kind: Kind

    init(port: Int, error: Error) {
        if let lanError = error as? LANProxyError {
            switch lanError {
            case let .invalidPort(invalidPort):
                self.kind = .invalidPort(invalidPort)
            case .invalidHandshake:
                self.kind = .invalidHandshake
            case let .remoteConnectionFailed(reason):
                self.kind = .remoteConnectionFailed(reason)
            case .authenticationCredentialsMissing:
                self.kind = .listenerFailed(port: port, detail: lanError.localizedDescription)
            }
            return
        }
        if let nwError = error as? NWError {
            switch nwError {
            case .posix(let code) where code == .EADDRINUSE:
                self.kind = .portInUse(port)
                return
            case .posix(let code) where code == .EACCES || code == .EPERM:
                self.kind = .permissionDenied(port)
                return
            default:
                break
            }
        }
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain {
            if nsError.code == Int(EADDRINUSE) {
                self.kind = .portInUse(port)
                return
            }
            if nsError.code == Int(EACCES) || nsError.code == Int(EPERM) {
                self.kind = .permissionDenied(port)
                return
            }
        }
        self.kind = .listenerFailed(port: port, detail: error.localizedDescription)
    }

    private static var activeLocale: Locale {
        #if canImport(AetherRouteKit)
        AppLocalizationLocaleBridge.currentLocale
        #else
        .autoupdatingCurrent
        #endif
    }

    var errorDescription: String? {
        let locale = Self.activeLocale
        switch kind {
        case let .portInUse(port):
            return String(
                format: String(localized: "Port %@ is already in use by another app.", locale: locale),
                locale: locale,
                String(port)
            )
        case let .invalidPort(port):
            return String(
                format: String(localized: "Port %@ is not valid.", locale: locale),
                locale: locale,
                String(port)
            )
        case let .permissionDenied(port):
            return String(
                format: String(localized: "Permission was denied to listen on port %@.", locale: locale),
                locale: locale,
                String(port)
            )
        case .invalidHandshake:
            return String(localized: "Invalid proxy handshake.", locale: locale)
        case let .remoteConnectionFailed(reason):
            return String(
                format: String(localized: "Remote connection failed: %@", locale: locale),
                locale: locale,
                reason
            )
        case let .listenerFailed(port, detail):
            return String(
                format: String(localized: "Port %@ could not start: %@", locale: locale),
                locale: locale,
                String(port),
                detail
            )
        }
    }
}

enum LANProxyError: LocalizedError, Sendable {
    case invalidPort(Int)
    case invalidHandshake
    case remoteConnectionFailed(String)
    case authenticationCredentialsMissing

    private static var activeLocale: Locale {
        #if canImport(AetherRouteKit)
        AppLocalizationLocaleBridge.currentLocale
        #else
        .autoupdatingCurrent
        #endif
    }

    var errorDescription: String? {
        let locale = Self.activeLocale
        switch self {
        case let .invalidPort(port):
            return String(
                format: String(localized: "Port %@ is not valid.", locale: locale),
                locale: locale,
                String(port)
            )
        case .invalidHandshake:
            return String(localized: "Invalid proxy handshake.", locale: locale)
        case let .remoteConnectionFailed(reason):
            return String(
                format: String(localized: "Remote connection failed: %@", locale: locale),
                locale: locale,
                reason
            )
        case .authenticationCredentialsMissing:
            return String(localized: "LAN proxy authentication is enabled, but the username or password is missing.", locale: locale)
        }
    }
}

/// Target parser supporting standard hostnames, IPv4, bracketed IPv6, and absolute URLs.
enum LANTargetParser: Sendable {
    static func parseHostAndPort(from target: String, defaultPort: Int) -> (host: String, port: Int)? {
        let trimmed = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let withoutScheme: String
        if let schemeRange = trimmed.range(of: "://") {
            withoutScheme = String(trimmed[schemeRange.upperBound...])
        } else {
            withoutScheme = trimmed
        }

        let authority = withoutScheme.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: true).first.map(String.init) ?? withoutScheme
        guard !authority.isEmpty else { return nil }

        // Bracketed IPv6: [2001:db8::1] or [2001:db8::1]:8080
        if authority.hasPrefix("[") {
            guard let closeBracketIndex = authority.firstIndex(of: "]") else {
                return nil
            }
            let hostPart = String(authority[authority.index(after: authority.startIndex)..<closeBracketIndex])
            guard !hostPart.isEmpty else { return nil }
            let remainder = authority[authority.index(after: closeBracketIndex)...]
            if remainder.hasPrefix(":") {
                let portStr = String(remainder.dropFirst())
                guard let port = Int(portStr), (1...65535).contains(port) else {
                    return nil
                }
                return (hostPart, port)
            } else if remainder.isEmpty {
                return (hostPart, defaultPort)
            } else {
                return nil
            }
        }

        // Standard host or IPv4: host:port or host
        let parts = authority.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2 {
            let host = String(parts[0])
            guard let port = Int(parts[1]), (1...65535).contains(port), !host.isEmpty else {
                return nil
            }
            return (host, port)
        } else if parts.count == 1 {
            let host = String(parts[0])
            guard !host.isEmpty else { return nil }
            return (host, defaultPort)
        } else {
            return nil
        }
    }
}

/// Rewrites a forward-proxy HTTP/1.x request header for the origin server.
///
/// The request line becomes origin-form, proxy-only and hop-by-hop fields are
/// dropped, and `Connection: close` limits the client connection to one origin
/// request: a keep-alive client could otherwise send a later request for another
/// host down the tunnel already bound to the first one.
enum LANHTTPForwardRequest: Sendable {
    struct Rewritten: Sendable, Equatable {
        let host: String
        let port: Int
        let header: String
        /// True unless the request upgrades the connection (e.g. WebSocket).
        let closesAfterResponse: Bool
    }

    static let hopByHopFields: Set<String> = [
        "connection", "proxy-connection", "keep-alive", "proxy-authorization",
        "proxy-authenticate", "te", "trailer", "upgrade",
    ]
    /// A `Connection` token naming these must not remove them: dropping message
    /// framing or the target would desynchronise the relayed body.
    static let protectedFields: Set<String> = ["host", "content-length", "transfer-encoding"]

    /// - Parameter header: Request line and fields, ending with an empty line.
    static func rewrite(_ header: String) -> Rewritten? {
        var lines = header.components(separatedBy: "\r\n")
        guard lines.count >= 3, lines.suffix(2).allSatisfy(\.isEmpty) else { return nil }
        lines.removeLast(2)

        // Strictly reject bare CR, bare LF, or NUL anywhere in request line, URI, or headers
        // to block HTTP request smuggling and header injection.
        guard !lines.contains(where: { Self.containsIllegalLineCharacters($0) }) else { return nil }

        let parts = lines[0].split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1.") else { return nil }
        let method = parts[0], target = parts[1], version = parts[2]
        guard Self.isValidHTTPToken(method),
              !target.isEmpty,
              !target.unicodeScalars.contains(where: { $0.value <= 0x20 || $0.value == 0x7F }) else {
            return nil
        }

        var fields: [(name: String, value: String, line: String)] = []
        for line in lines.dropFirst() {
            // Obsolete line folding and whitespace before the colon are rejected
            // as RFC 9112 requires of a proxy; they enable request smuggling.
            guard let colon = line.firstIndex(of: ":"), colon != line.startIndex,
                  Self.isValidHTTPToken(line[..<colon]) else { return nil }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard !value.unicodeScalars.contains(where: { ($0.value < 0x20 && $0.value != 0x09) || $0.value == 0x7F }) else {
                return nil
            }
            fields.append((line[..<colon].lowercased(), value, line))
        }
        func values(_ name: String) -> [String] { fields.filter { $0.name == name }.map(\.value) }
        // Both framings is the classic smuggling shape. RFC 9112 lets a proxy
        // reject it; the body is relayed verbatim, so it cannot be re-framed.
        guard values("content-length").isEmpty || values("transfer-encoding").isEmpty else { return nil }

        let connectionTokens = Set(values("connection")
            .flatMap { $0.split(separator: ",") }
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty })
        let upgrade = values("upgrade").first { !$0.isEmpty }
        let upgrades = upgrade != nil && connectionTokens.contains("upgrade")

        let authority: String
        let path: String
        if target.lowercased().hasPrefix("http://") {
            let rest = target.dropFirst(7)
            let end = rest.firstIndex { $0 == "/" || $0 == "?" || $0 == "#" } ?? rest.endIndex
            // Userinfo is a credential for the origin, never part of Host.
            let rawAuthority = rest[..<end]
            authority = String(rawAuthority.lastIndex(of: "@").map { rawAuthority[rawAuthority.index(after: $0)...] } ?? rawAuthority)
            let suffix = rest[end...].prefix { $0 != "#" }
            path = suffix.hasPrefix("/") ? String(suffix) : "/" + suffix
        } else if target.hasPrefix("/") || (target == "*" && method == "OPTIONS") {
            let hosts = values("host")
            guard hosts.count == 1 else { return nil }
            authority = hosts[0]
            path = String(target)
        } else {
            return nil
        }
        guard let (host, port) = LANTargetParser.parseHostAndPort(from: authority, defaultPort: 80) else {
            return nil
        }

        var output = ["\(method) \(path) \(version)", "Host: \(authority)"]
        for field in fields where field.name != "host" && !hopByHopFields.contains(field.name)
            && (protectedFields.contains(field.name) || !connectionTokens.contains(field.name)) {
            output.append(field.line)
        }
        if let upgrade, upgrades {
            output += ["Connection: Upgrade", "Upgrade: \(upgrade)"]
        } else {
            output.append("Connection: close")
        }
        return Rewritten(host: host, port: port, header: output.joined(separator: "\r\n") + "\r\n\r\n",
                         closesAfterResponse: !upgrades)
    }

    static func containsIllegalLineCharacters(_ line: String) -> Bool {
        line.unicodeScalars.contains { scalar in
            scalar.value == 0x0A || scalar.value == 0x0D || scalar.value == 0x00
        }
    }

    static func isValidHTTPToken<S: StringProtocol>(_ token: S) -> Bool {
        guard !token.isEmpty else { return false }
        return token.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            if (v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A) {
                return true
            }
            switch v {
            case 0x21, 0x23, 0x24, 0x25, 0x26, 0x27, 0x2A, 0x2B, 0x2D, 0x2E,
                 0x5E, 0x5F, 0x60, 0x7C, 0x7E:
                return true
            default:
                return false
            }
        }
    }
}

/// Manages a single client proxy session from handshaking to bidirectional data relay.
final class LANProxySession: Hashable, @unchecked Sendable {
    let id = UUID()
    private let clientConnection: NWConnection
    private let initialMode: LANProxyInitialMode
    private let queue: DispatchQueue
    private let onTerminated: @Sendable (LANProxySession) -> Void

    private var lock = os_unfair_lock_s()
    private var isCancelledInternal = false
    private var clientAlreadyCancelled = false
    private var remoteConnectionInternal: NWConnection?
    private var remoteFlowInternal: (any LANProxyOutboundFlow)?
    private var udpRelayInternal: SOCKS5UDPAssociationRelay?
    private var handshakeTimeoutItem: DispatchWorkItem?
    private var connectCompletionFired = false
    private var hasRelayStarted = false
    // Handshake state is confined to the connection callback queue. TCP reads
    // have no message boundaries; retain both partial frames and trailing data.
    private var handshakeBuffer = Data()
    private var clientReadComplete = false
    private var httpHeaderScanOffset = 0
    /// A forwarded plain-HTTP request ends with the origin's response.
    private var closesAfterResponse = false
    private var completedRelayDirections = 0
    private var halfCloseIdleItem: DispatchWorkItem?
    private var relayIdleItem: DispatchWorkItem?
    private var terminalGraceItem: DispatchWorkItem?
    private var lastRelayActivityNanoseconds: UInt64 = 0
    private static let maximumHTTPHeaderBytes = 65_536
    /// Production default idle timeout for an active bidirectional relay without traffic.
    nonisolated static let defaultIdleTimeout: TimeInterval = 120
    /// Idle bound for a half-closed relay whose peer never closes its side.
    /// Refreshed by traffic, so a long response after upload EOF continues.
    private let halfCloseTimeout: TimeInterval
    /// Maximum inactivity before an open bidirectional relay closes automatically.
    private let idleTimeout: TimeInterval
    /// Lets already received data finish forwarding after a terminal state.
    private let terminalStateGrace: TimeInterval
    private let clientIsLoopback: Bool
    private let selfPorts: Set<Int>
    private let localAddresses: Set<String>
    private let authentication: LANProxyAuthentication?
    private let blockPrivateTargets: Bool
    private let outboundTransport: (any LANProxyOutboundTransport)?
    private let caCertificateProvider: (@Sendable () -> Data?)?
    private let localBindAddress: String

    enum CACertificateEndpointKind: Equatable, Sendable {
        case certificateFile
        case landingPage
    }

    nonisolated static func caCertificateEndpointKind(
        method: String,
        target: String
    ) -> CACertificateEndpointKind? {
        guard method.uppercased() == "GET" else { return nil }
        let normalized = target.split(separator: "?", maxSplits: 1).first.map(String.init) ?? target
        switch normalized.lowercased() {
        case "/ca.crt", "/ca.pem":
            return .certificateFile
        case "/cert":
            return .landingPage
        default:
            return nil
        }
    }

    var isCancelled: Bool {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        return isCancelledInternal
    }

    init(
        clientConnection: NWConnection,
        initialMode: LANProxyInitialMode,
        queue: DispatchQueue,
        halfCloseTimeout: TimeInterval = 60,
        terminalStateGrace: TimeInterval = 5,
        idleTimeout: TimeInterval = LANProxySession.defaultIdleTimeout,
        selfPorts: Set<Int> = [],
        localAddresses: Set<String> = [],
        clientIsLoopback: Bool? = nil,
        authentication: LANProxyAuthentication? = nil,
        blockPrivateTargets: Bool = true,
        outboundTransport: (any LANProxyOutboundTransport)? = nil,
        caCertificateProvider: (@Sendable () -> Data?)? = nil,
        localBindAddress: String = "127.0.0.1",
        onTerminated: @escaping @Sendable (LANProxySession) -> Void
    ) {
        self.clientConnection = clientConnection
        self.initialMode = initialMode
        self.queue = queue
        self.halfCloseTimeout = halfCloseTimeout
        self.terminalStateGrace = terminalStateGrace
        self.idleTimeout = idleTimeout
        self.selfPorts = selfPorts
        self.localAddresses = localAddresses
        self.clientIsLoopback = clientIsLoopback ?? Self.endpointIsLoopback(clientConnection.endpoint)
        self.authentication = authentication
        self.blockPrivateTargets = blockPrivateTargets
        self.outboundTransport = outboundTransport
        self.caCertificateProvider = caCertificateProvider
        self.localBindAddress = localBindAddress
        self.onTerminated = onTerminated
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: LANProxySession, rhs: LANProxySession) -> Bool {
        lhs.id == rhs.id
    }

    func start() {
        armHandshakeTimeout()

        clientConnection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.readInitialRequest()
            case .failed:
                self?.handleTerminalConnectionState()
            case .cancelled:
                self?.markClientAlreadyCancelled()
                self?.handleTerminalConnectionState()
            default:
                break
            }
        }
        clientConnection.start(queue: queue)
    }

    func cancel() {
        os_unfair_lock_lock(&lock)
        if isCancelledInternal {
            os_unfair_lock_unlock(&lock)
            return
        }
        isCancelledInternal = true
        let shouldCancelClient = !clientAlreadyCancelled
        let client = clientConnection
        let remote = remoteConnectionInternal
        remoteConnectionInternal = nil
        let remoteFlow = remoteFlowInternal
        remoteFlowInternal = nil
        let udpRelay = udpRelayInternal
        udpRelayInternal = nil
        let timeoutItem = handshakeTimeoutItem
        handshakeTimeoutItem = nil
        let idleItem = halfCloseIdleItem
        halfCloseIdleItem = nil
        let relayItem = relayIdleItem
        relayIdleItem = nil
        let graceItem = terminalGraceItem
        terminalGraceItem = nil
        os_unfair_lock_unlock(&lock)

        timeoutItem?.cancel()
        idleItem?.cancel()
        relayItem?.cancel()
        graceItem?.cancel()
        if shouldCancelClient {
            client.cancel()
        }
        remote?.cancel()
        remoteFlow?.cancel()
        udpRelay?.cancel()

        onTerminated(self)
    }

    private func armHandshakeTimeout() {
        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.isCancelled else { return }
            self.cancel()
        }
        os_unfair_lock_lock(&lock)
        handshakeTimeoutItem = item
        os_unfair_lock_unlock(&lock)

        queue.asyncAfter(deadline: .now() + 15.0, execute: item)
    }

    private func disarmHandshakeTimeout() {
        os_unfair_lock_lock(&lock)
        let item = handshakeTimeoutItem
        handshakeTimeoutItem = nil
        os_unfair_lock_unlock(&lock)

        item?.cancel()
    }

    private func readInitialRequest() {
        requireHandshakeBytes(1) { [weak self] in
            guard let self else { return }
            if self.initialMode == .socks5Only || self.handshakeBuffer.first == 0x05 {
                self.handleSOCKS5Handshake()
            } else {
                self.readHTTPHeaders()
            }
        }
    }

    private func requireHandshakeBytes(_ count: Int, completion: @escaping @Sendable () -> Void) {
        guard !isCancelled else { return }
        if handshakeBuffer.count >= count {
            completion()
            return
        }
        guard !clientReadComplete else { cancel(); return }
        clientConnection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] content, _, isComplete, error in
            guard let self, !self.isCancelled else { return }
            guard error == nil else { self.cancel(); return }
            if let content { self.handshakeBuffer.append(content) }
            self.clientReadComplete = isComplete
            self.requireHandshakeBytes(count, completion: completion)
        }
    }

    private func consumeHandshakeBytes(_ count: Int) -> Data {
        let result = Data(handshakeBuffer.prefix(count))
        handshakeBuffer = Data(handshakeBuffer.dropFirst(count))
        return result
    }

    // MARK: - HTTP / HTTPS (CONNECT) Handling

    private func readHTTPHeaders() {
        // Resume where the previous scan stopped, keeping 3 bytes for a
        // terminator that straddles two reads.
        let scanStart = handshakeBuffer.startIndex + httpHeaderScanOffset
        if let boundary = handshakeBuffer.range(of: Data([13, 10, 13, 10]),
                                                in: scanStart..<handshakeBuffer.endIndex) {
            let length = boundary.upperBound
            guard length <= Self.maximumHTTPHeaderBytes else { cancel(); return }
            handleHTTPProxyRequest(header: consumeHandshakeBytes(length))
            return
        }
        guard handshakeBuffer.count < Self.maximumHTTPHeaderBytes else { cancel(); return }
        httpHeaderScanOffset = max(0, handshakeBuffer.count - 3)
        requireHandshakeBytes(handshakeBuffer.count + 1) { [weak self] in
            self?.readHTTPHeaders()
        }
    }

    private func handleHTTPProxyRequest(header: Data) {
        // Decode only the header. A coalesced body can contain arbitrary bytes.
        // Latin-1 maps every byte, so re-encoding with it is lossless.
        let encoding: String.Encoding = String(data: header, encoding: .utf8) != nil ? .utf8 : .isoLatin1
        guard let requestString = String(data: header, encoding: encoding) else { cancel(); return }
        var lines = requestString.components(separatedBy: "\r\n")
        guard lines.count >= 3, lines.suffix(2).allSatisfy(\.isEmpty) else { cancel(); return }
        lines.removeLast(2)
        guard !lines.contains(where: { LANHTTPForwardRequest.containsIllegalLineCharacters($0) }) else {
            cancel()
            return
        }
        let parts = lines[0].split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1.") else { cancel(); return }
        let method = parts[0].uppercased()
        let target = String(parts[1])

        // Serve public MITM Root CA onboarding endpoints (`/ca.crt`, `/ca.pem`, `/cert`)
        // directly to authorized LAN clients (CIDR whitelist already verified on accept).
        if let certEndpoint = Self.caCertificateEndpointKind(method: method, target: target),
           let provider = caCertificateProvider {
            serveCACertificateEndpoint(certEndpoint, provider: provider)
            return
        }

        if let auth = authentication {
            var authValues: [String] = []
            for line in lines.dropFirst() {
                guard let colon = line.firstIndex(of: ":") else { continue }
                let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                if name == "proxy-authorization" {
                    let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    authValues.append(value)
                }
            }
            guard authValues.count == 1, auth.verifyHTTPProxyAuthorization(authValues[0]) else {
                sendHTTPProxyAuthRequired()
                return
            }
        }

        if method == "CONNECT" {
            guard let (host, port) = LANTargetParser.parseHostAndPort(from: target, defaultPort: 443) else {
                cancel()
                return
            }
            connectRemote(host: host, port: port) { [weak self] success in
                guard let self, success else { self?.cancel(); return }
                let response = Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8)
                self.clientConnection.send(content: response, completion: .contentProcessed { [weak self] error in
                    guard let self, error == nil else { self?.cancel(); return }
                    self.startBidirectionalRelay()
                })
            }
        } else {
            guard let request = LANHTTPForwardRequest.rewrite(requestString),
                  let rewritten = request.header.data(using: encoding) else { cancel(); return }
            closesAfterResponse = request.closesAfterResponse
            connectRemote(host: request.host, port: request.port) { [weak self] success in
                guard let self, success else { self?.cancel(); return }
                self.startBidirectionalRelay(prefix: rewritten)
            }
        }
    }

    private func serveCACertificateEndpoint(
        _ kind: CACertificateEndpointKind,
        provider: @Sendable () -> Data?
    ) {
        disarmHandshakeTimeout()
        guard let certBytes = provider(), !certBytes.isEmpty else {
            let body = Data("AetherRoute MITM Root CA is not configured.\n".utf8)
            let header = "HTTP/1.1 404 Not Found\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
            clientConnection.send(content: Data(header.utf8) + body, completion: .contentProcessed { [weak self] _ in
                self?.cancel()
            })
            return
        }
        switch kind {
        case .certificateFile:
            let header = "HTTP/1.1 200 OK\r\nContent-Type: application/x-x509-ca-cert\r\nContent-Disposition: attachment; filename=\"AetherRoute-Root-CA.crt\"\r\nCache-Control: no-store\r\nContent-Length: \(certBytes.count)\r\nConnection: close\r\n\r\n"
            clientConnection.send(content: Data(header.utf8) + certBytes, completion: .contentProcessed { [weak self] _ in
                self?.cancel()
            })
        case .landingPage:
            let html = """
            <!doctype html>
            <html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>AetherRoute Root CA</title></head>
            <body style="font-family:-apple-system,system-ui,sans-serif;max-width:520px;margin:40px auto;padding:0 20px;line-height:1.5;">
            <h2>AetherRoute MITM Root CA</h2>
            <p>Download and install the public Root CA certificate on your device to inspect HTTPS traffic through AetherRoute LAN Proxy.</p>
            <p><a href="/ca.crt" style="display:inline-block;padding:10px 18px;background:#0a84ff;color:#fff;text-decoration:none;border-radius:8px;font-weight:600;">Download AetherRoute-Root-CA.crt</a></p>
            </body></html>
            """
            let body = Data(html.utf8)
            let header = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
            clientConnection.send(content: Data(header.utf8) + body, completion: .contentProcessed { [weak self] _ in
                self?.cancel()
            })
        }
    }

    private func sendHTTPProxyAuthRequired() {
        let response = Data(
            "HTTP/1.1 407 Proxy Authentication Required\r\nProxy-Authenticate: Basic realm=\"AetherRoute LAN Proxy\"\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"
                .utf8
        )
        clientConnection.send(content: response, completion: .contentProcessed { [weak self] _ in
            self?.cancel()
        })
    }

    // MARK: - SOCKS5 Handling

    private func handleSOCKS5Handshake() {
        requireHandshakeBytes(2) { [weak self] in
            guard let self else { return }
            guard self.handshakeBuffer[0] == 5, self.handshakeBuffer[1] > 0 else {
                self.cancel(); return
            }
            let length = 2 + Int(self.handshakeBuffer[1])
            self.requireHandshakeBytes(length) { [weak self] in
                guard let self else { return }
                let greeting = self.consumeHandshakeBytes(length)
                let offeredMethods = greeting.dropFirst(2)
                if let auth = self.authentication {
                    let supportsUserPass = offeredMethods.contains(0x02)
                    let response = Data([5, supportsUserPass ? 0x02 : 0xFF])
                    self.clientConnection.send(content: response, completion: .contentProcessed { [weak self] error in
                        guard let self, error == nil, supportsUserPass else { self?.cancel(); return }
                        self.handleSOCKS5UsernamePasswordAuth(expected: auth)
                    })
                } else {
                    let supportsNoAuth = offeredMethods.contains(0x00)
                    let response = Data([5, supportsNoAuth ? 0x00 : 0xFF])
                    self.clientConnection.send(content: response, completion: .contentProcessed { [weak self] error in
                        guard let self, error == nil, supportsNoAuth else { self?.cancel(); return }
                        self.readSOCKS5Request()
                    })
                }
            }
        }
    }

    private func handleSOCKS5UsernamePasswordAuth(expected: LANProxyAuthentication) {
        // RFC 1929: VER(1) | ULEN(1) | UNAME(ULEN) | PLEN(1) | PASSWD(PLEN)
        requireHandshakeBytes(2) { [weak self] in
            guard let self else { return }
            guard self.handshakeBuffer[0] == 0x01 else {
                self.sendSOCKS5AuthReply(status: 0x01)
                return
            }
            let ulen = Int(self.handshakeBuffer[1])
            self.requireHandshakeBytes(2 + ulen + 1) { [weak self] in
                guard let self else { return }
                let plen = Int(self.handshakeBuffer[2 + ulen])
                let totalLength = 2 + ulen + 1 + plen
                self.requireHandshakeBytes(totalLength) { [weak self] in
                    guard let self else { return }
                    let frame = self.consumeHandshakeBytes(totalLength)
                    let userData = frame[2..<(2 + ulen)]
                    let passStart = 2 + ulen + 1
                    let passData = frame[passStart..<(passStart + plen)]
                    guard let user = String(data: userData, encoding: .utf8),
                          let pass = String(data: passData, encoding: .utf8),
                          expected.verify(username: user, password: pass) else {
                        self.sendSOCKS5AuthReply(status: 0x01)
                        return
                    }
                    self.sendSOCKS5AuthReply(status: 0x00) { [weak self] in
                        self?.readSOCKS5Request()
                    }
                }
            }
        }
    }

    private func sendSOCKS5AuthReply(status: UInt8, completion: (@Sendable () -> Void)? = nil) {
        let reply = Data([0x01, status])
        clientConnection.send(content: reply, completion: .contentProcessed { [weak self] error in
            if error != nil || status != 0x00 {
                self?.cancel()
            } else {
                completion?()
            }
        })
    }

    private func readSOCKS5Request() {
        requireHandshakeBytes(4) { [weak self] in
            guard let self else { return }
            guard self.handshakeBuffer[0] == 5, self.handshakeBuffer[2] == 0 else {
                self.sendSOCKS5Reply(status: 1); return
            }
            let command = self.handshakeBuffer[1]
            guard command == 1 || command == 3 else {
                self.sendSOCKS5Reply(status: 7); return
            }
            switch self.handshakeBuffer[3] {
            case 1: self.readSOCKS5Target(command: command, length: 10)
            case 4: self.readSOCKS5Target(command: command, length: 22)
            case 3:
                self.requireHandshakeBytes(5) { [weak self] in
                    guard let self else { return }
                    let length = Int(self.handshakeBuffer[4])
                    guard length > 0 else { self.sendSOCKS5Reply(status: 8); return }
                    self.readSOCKS5Target(command: command, length: 7 + length)
                }
            default: self.sendSOCKS5Reply(status: 8)
            }
        }
    }

    private func readSOCKS5Target(command: UInt8, length: Int) {
        requireHandshakeBytes(length) { [weak self] in
            guard let self else { return }
            let data = self.consumeHandshakeBytes(length)
            let host: String?
            switch data[3] {
            case 1:
                host = data[4..<8].map { String($0) }.joined(separator: ".")
            case 3:
                host = String(data: data[5..<(length - 2)], encoding: .utf8)
            case 4:
                var address = in6_addr()
                _ = withUnsafeMutableBytes(of: &address) { destination in
                    data[4..<20].copyBytes(to: destination)
                }
                var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
                if inet_ntop(AF_INET6, &address, &buffer, socklen_t(INET6_ADDRSTRLEN)) != nil {
                    host = buffer.withUnsafeBufferPointer { $0.baseAddress.map { String(cString: $0) } }
                } else { host = nil }
            default: host = nil
            }
            let port = Int(data[length - 2]) * 256 + Int(data[length - 1])
            if command == 3 {
                // RFC 1928 Section 6: UDP ASSOCIATE
                self.startSOCKS5UDPAssociate(claimedHost: host, claimedPort: port)
                return
            }
            // 0x08 is "address type not supported"; an unusable but well-typed
            // address is a general failure (0x01).
            guard let host, !host.isEmpty, port > 0 else { self.sendSOCKS5Reply(status: 1); return }
            self.connectRemote(host: host, port: port) { [weak self] success in
                guard let self else { return }
                if success {
                    self.sendSOCKS5Reply(status: 0) { [weak self] in self?.startBidirectionalRelay() }
                } else { self.sendSOCKS5Reply(status: 5) }
            }
        }
    }

    private func startSOCKS5UDPAssociate(claimedHost: String?, claimedPort: Int) {
        _ = claimedPort
        // When routing through a TCP-only in-process `outboundTransport`, refuse
        // UDP ASSOCIATE cleanly (RFC 1928 status 0x07 = Command not supported)
        // instead of opening raw host UDP sockets that bypass the transport.
        if outboundTransport != nil {
            sendSOCKS5Reply(status: 7)
            return
        }
        let expectedClientIP = Self.extractEndpointIPAddress(clientConnection.endpoint)
            ?? (clientIsLoopback ? "127.0.0.1" : nil)
        guard let expectedClientIP, !expectedClientIP.isEmpty else {
            sendSOCKS5Reply(status: 1)
            return
        }
        // If the client specified a non-zero IP, ensure it matches the TCP control peer.
        if let claimedHost {
            let normalizedClaimed = Self.normalizeHostString(claimedHost)
            if !normalizedClaimed.isEmpty,
               normalizedClaimed != "0.0.0.0",
               normalizedClaimed != "::",
               let literal = Self.parseLiteralIP(normalizedClaimed) {
                let info = Self.classifyIP(literal)
                let canonical = info.mappedIPv4Address ?? info.canonicalAddress
                if canonical != expectedClientIP {
                    sendSOCKS5Reply(status: 2)
                    return
                }
            }
        }

        let bindIP = clientIsLoopback ? "127.0.0.1" : localBindAddress
        do {
            let relay = try SOCKS5UDPAssociationRelay(
                queue: queue,
                bindIP: bindIP,
                expectedClientIP: expectedClientIP,
                clientIsLoopback: clientIsLoopback,
                selfPorts: selfPorts,
                localAddresses: localAddresses,
                blockPrivateTargets: blockPrivateTargets,
                onActivity: { [weak self] in
                    self?.recordRelayActivity()
                },
                onError: { [weak self] in
                    self?.cancel()
                }
            )
            os_unfair_lock_lock(&lock)
            if isCancelledInternal {
                os_unfair_lock_unlock(&lock)
                relay.cancel()
                return
            }
            udpRelayInternal = relay
            hasRelayStarted = true
            os_unfair_lock_unlock(&lock)

            disarmHandshakeTimeout()
            armOrEvaluateRelayIdleTimer(resetActivity: true)
            let replyIP = relay.replyBindIP
            let replyPort = relay.boundPort
            sendSOCKS5Reply(status: 0, bindAddress: replyIP, bindPort: replyPort) { [weak self] in
                guard let self, !self.isCancelled else { return }
                relay.start()
                self.monitorSOCKS5UDPControlConnection()
            }
        } catch {
            sendSOCKS5Reply(status: 1)
        }
    }

    private func monitorSOCKS5UDPControlConnection() {
        guard !isCancelled else { return }
        clientConnection.receive(minimumIncompleteLength: 1, maximumLength: 256) { [weak self] _, _, isComplete, error in
            guard let self, !self.isCancelled else { return }
            if error != nil || isComplete {
                // RFC 1928: A UDP association terminates when the TCP control connection terminates.
                self.cancel()
                return
            }
            self.monitorSOCKS5UDPControlConnection()
        }
    }

    private func sendSOCKS5Reply(
        status: UInt8,
        bindAddress: String = "0.0.0.0",
        bindPort: UInt16 = 0,
        completion: (@Sendable () -> Void)? = nil
    ) {
        var reply = Data([5, status, 0])
        if let v4 = IPv4Address(bindAddress) {
            reply.append(1)
            reply.append(v4.rawValue)
        } else if let v6 = IPv6Address(bindAddress) {
            reply.append(4)
            reply.append(v6.rawValue)
        } else {
            reply.append(contentsOf: [1, 0, 0, 0, 0])
        }
        reply.append(UInt8((bindPort >> 8) & 0xFF))
        reply.append(UInt8(bindPort & 0xFF))
        clientConnection.send(content: reply, completion: .contentProcessed { [weak self] error in
            if error != nil || status != 0 { self?.cancel() }
            else { completion?() }
        })
    }

    // MARK: - Outbound Connection & Relay

    private static let dnsResolutionQueue = DispatchQueue(
        label: "com.aetherroute.desktop.lan-proxy-dns",
        qos: .userInitiated,
        attributes: .concurrent
    )

    enum ParsedHostLiteral: Sendable {
        case ipv4(IPv4Address)
        case ipv6(IPv6Address)
    }

    struct IPClassification: Sendable {
        let endpointHost: NWEndpoint.Host
        let canonicalAddress: String
        let mappedIPv4Address: String?
        let isLoopback: Bool
        let isLinkLocal: Bool
        let isUnspecified: Bool
        let isPrivateRFC1918: Bool
        let isCGNAT: Bool
        let isUniqueLocalIPv6: Bool

        var isPrivateOrLateral: Bool {
            isPrivateRFC1918 || isCGNAT || isUniqueLocalIPv6
        }
    }

    nonisolated static func normalizeHostString(_ host: String) -> String {
        var trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("["), trimmed.hasSuffix("]"), trimmed.count >= 2 {
            trimmed = String(trimmed.dropFirst().dropLast())
        }
        if let zoneIndex = trimmed.firstIndex(of: "%") {
            trimmed = String(trimmed[..<zoneIndex])
        }
        trimmed = trimmed.lowercased()
        while trimmed.hasSuffix("."), trimmed.count > 1 {
            trimmed.removeLast()
        }
        return trimmed
    }

    /// Parses standard dotted-quad, BSD shorthand (`127.1`, `127.0.1`), octal (`0177.0.0.1`),
    /// hex (`0x7f000001`), single-integer IPv4, IPv6, and shorthand IPv4-mapped IPv6 (`::ffff:127.1`).
    nonisolated static func parseLiteralIP(_ normalizedHost: String) -> ParsedHostLiteral? {
        guard !normalizedHost.isEmpty,
              !normalizedHost.contains(where: \.isWhitespace) else {
            return nil
        }
        if normalizedHost.contains(":") {
            if let ipv6 = IPv6Address(normalizedHost) {
                return .ipv6(ipv6)
            }
            if normalizedHost.hasPrefix("::ffff:") {
                let embedded = String(normalizedHost.dropFirst("::ffff:".count))
                if let ipv4 = parseBSDIPv4(embedded) {
                    var mapped = Data(repeating: 0, count: 10)
                    mapped.append(contentsOf: [0xff, 0xff])
                    mapped.append(ipv4.rawValue)
                    if let ipv6 = IPv6Address(mapped) {
                        return .ipv6(ipv6)
                    }
                }
            }
            return nil
        }
        if let ipv4 = parseBSDIPv4(normalizedHost) {
            return .ipv4(ipv4)
        }
        return nil
    }

    nonisolated private static func parseBSDIPv4(_ host: String) -> IPv4Address? {
        // Use POSIX inet_aton first so octal (`0177.0.0.1`), hex (`0x7f000001` / `0X7f.0.0.1`),
        // and shorthand (`127.1`) forms resolve identically to BSD getaddrinfo,
        // rather than letting IPv4Address("0177.0.0.1") misinterpret 0177 as decimal 177.
        if host.allSatisfy({ $0.isASCII && ($0.isHexDigit || $0 == "." || $0 == "x" || $0 == "X") }) {
            var addr = in_addr()
            let parsed = host.withCString { cStr in
                Darwin.inet_aton(cStr, &addr)
            }
            if parsed == 1 {
                let rawBytes = withUnsafeBytes(of: &addr.s_addr) { Data($0) }
                return IPv4Address(rawBytes)
            }
        }
        return IPv4Address(host)
    }

    nonisolated static func classifyIP(_ literal: ParsedHostLiteral) -> IPClassification {
        switch literal {
        case let .ipv4(ipv4):
            let bytes = [UInt8](ipv4.rawValue)
            let b0 = bytes.count > 0 ? bytes[0] : 0
            let b1 = bytes.count > 1 ? bytes[1] : 0
            let canonical = bytes.count == 4 ? "\(bytes[0]).\(bytes[1]).\(bytes[2]).\(bytes[3])" : "\(ipv4)"
            let isRFC1918 = b0 == 10
                || (b0 == 172 && (16...31).contains(b1))
                || (b0 == 192 && b1 == 168)
            let isCGNAT = b0 == 100 && (b1 & 0xC0) == 64
            return IPClassification(
                endpointHost: .ipv4(ipv4),
                canonicalAddress: canonical,
                mappedIPv4Address: nil,
                isLoopback: b0 == 127,
                isLinkLocal: b0 == 169 && b1 == 254,
                isUnspecified: b0 == 0,
                isPrivateRFC1918: isRFC1918,
                isCGNAT: isCGNAT,
                isUniqueLocalIPv6: false
            )
        case let .ipv6(ipv6):
            let bytes = [UInt8](ipv6.rawValue)
            var canonical = "\(ipv6)".lowercased()
            if let zoneIdx = canonical.firstIndex(of: "%") {
                canonical = String(canonical[..<zoneIdx])
            }
            let isV4Mapped = bytes.count == 16
                && bytes[0..<10].allSatisfy { $0 == 0 }
                && bytes[10] == 0xff
                && bytes[11] == 0xff
            if isV4Mapped {
                let b0 = bytes[12]
                let b1 = bytes[13]
                let mappedStr = "\(bytes[12]).\(bytes[13]).\(bytes[14]).\(bytes[15])"
                let isRFC1918 = b0 == 10
                    || (b0 == 172 && (16...31).contains(b1))
                    || (b0 == 192 && b1 == 168)
                let isCGNAT = b0 == 100 && (b1 & 0xC0) == 64
                return IPClassification(
                    endpointHost: .ipv6(ipv6),
                    canonicalAddress: canonical,
                    mappedIPv4Address: mappedStr,
                    isLoopback: b0 == 127,
                    isLinkLocal: b0 == 169 && b1 == 254,
                    isUnspecified: b0 == 0,
                    isPrivateRFC1918: isRFC1918,
                    isCGNAT: isCGNAT,
                    isUniqueLocalIPv6: false
                )
            }
            let isAllZero = bytes.count == 16 && bytes.allSatisfy { $0 == 0 }
            let isLinkLocalV6 = bytes.count == 16 && bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80
            let isULA = bytes.count == 16 && (bytes[0] & 0xfe) == 0xfc
            return IPClassification(
                endpointHost: .ipv6(ipv6),
                canonicalAddress: canonical,
                mappedIPv4Address: nil,
                isLoopback: ipv6.isLoopback,
                isLinkLocal: isLinkLocalV6,
                isUnspecified: isAllZero,
                isPrivateRFC1918: false,
                isCGNAT: false,
                isUniqueLocalIPv6: isULA
            )
        }
    }

    nonisolated static func shouldRejectClassifiedIP(
        _ info: IPClassification,
        port: Int,
        clientIsLoopback: Bool,
        selfPorts: Set<Int>,
        localAddresses: Set<String>,
        blockPrivateTargets: Bool = true
    ) -> Bool {
        if info.isUnspecified {
            return true
        }
        let matchesLocalInterface = localAddresses.contains(info.canonicalAddress)
            || (info.mappedIPv4Address.map { localAddresses.contains($0) } ?? false)
        let targetIsSelfHost = info.isLoopback || info.isLinkLocal || matchesLocalInterface
        if selfPorts.contains(port) && targetIsSelfHost {
            return true
        }
        if !clientIsLoopback {
            // Block ANY port on host's own interfaces, loopback, or link-local (prevents scanning host SSH/SMB/DB/Controller)
            if targetIsSelfHost {
                return true
            }
            // Optionally block lateral SSRF to RFC1918 / CGNAT (100.64.0.0/10) / IPv6 ULA (fc00::/7)
            if blockPrivateTargets && info.isPrivateOrLateral {
                return true
            }
        }
        return false
    }

    nonisolated static func extractEndpointIPAddress(_ endpoint: NWEndpoint) -> String? {
        switch endpoint {
        case let .hostPort(host, _):
            switch host {
            case let .ipv4(ipv4):
                return classifyIP(.ipv4(ipv4)).canonicalAddress
            case let .ipv6(ipv6):
                let info = classifyIP(.ipv6(ipv6))
                return info.mappedIPv4Address ?? info.canonicalAddress
            case let .name(name, _):
                let normalized = normalizeHostString(name)
                if let literal = parseLiteralIP(normalized) {
                    let info = classifyIP(literal)
                    return info.mappedIPv4Address ?? info.canonicalAddress
                }
                return nil
            @unknown default:
                return nil
            }
        default:
            return nil
        }
    }

    nonisolated static func endpointIsLoopback(_ endpoint: NWEndpoint) -> Bool {
        switch endpoint {
        case let .hostPort(host, _):
            switch host {
            case let .ipv4(ipv4):
                return classifyIP(.ipv4(ipv4)).isLoopback
            case let .ipv6(ipv6):
                return classifyIP(.ipv6(ipv6)).isLoopback
            case let .name(name, _):
                return isLoopbackTargetHost(name)
            @unknown default:
                return false
            }
        default:
            return false
        }
    }

    /// Returns true for RFC 6761 localhost hostnames (`localhost`, `*.localhost`,
    /// `localhost.localdomain`, `*.localhost.localdomain`) after host normalization
    /// (case-insensitive, trailing dots stripped).
    nonisolated static func isLocalhostDomainName(_ normalizedHost: String) -> Bool {
        normalizedHost == "localhost"
            || normalizedHost.hasSuffix(".localhost")
            || normalizedHost == "localhost.localdomain"
            || normalizedHost.hasSuffix(".localhost.localdomain")
    }

    nonisolated static func isLoopbackTargetHost(_ rawHost: String) -> Bool {
        let host = normalizeHostString(rawHost)
        guard !host.isEmpty else { return false }
        if isLocalhostDomainName(host) {
            return true
        }
        if let literal = parseLiteralIP(host) {
            let info = classifyIP(literal)
            return info.isLoopback || info.isUnspecified
        }
        return false
    }

    nonisolated static func shouldRejectOutboundTarget(
        host: String,
        port: Int,
        clientIsLoopback: Bool,
        selfPorts: Set<Int>,
        localAddresses: Set<String>,
        blockPrivateTargets: Bool = true
    ) -> Bool {
        guard (1...65_535).contains(port) else { return true }
        let normalized = normalizeHostString(host)
        guard !normalized.isEmpty else { return true }

        if isLocalhostDomainName(normalized) {
            if !clientIsLoopback || selfPorts.contains(port) {
                return true
            }
            return false
        }
        if let literal = parseLiteralIP(normalized) {
            let info = classifyIP(literal)
            return shouldRejectClassifiedIP(
                info,
                port: port,
                clientIsLoopback: clientIsLoopback,
                selfPorts: selfPorts,
                localAddresses: localAddresses,
                blockPrivateTargets: blockPrivateTargets
            )
        }
        if (!clientIsLoopback || selfPorts.contains(port)) && localAddresses.contains(normalized) {
            return true
        }
        return false
    }

    /// Validates all DNS-resolved IP strings for a domain name. Returns empty when ANY resolved
    /// address violates loopback, link-local, unspecified, local interface, private/lateral, or self-port safety rules (blocking
    /// multi-record DNS Rebinding attacks such as `[93.184.216.34, 127.0.0.1]`).
    nonisolated static func validateResolvedAddresses(
        _ rawAddresses: [String],
        port: Int,
        clientIsLoopback: Bool,
        selfPorts: Set<Int>,
        localAddresses: Set<String>,
        blockPrivateTargets: Bool = true
    ) -> [NWEndpoint.Host] {
        guard (1...65_535).contains(port), !rawAddresses.isEmpty else { return [] }
        var verified: [NWEndpoint.Host] = []
        var seenCanonical = Set<String>()
        for raw in rawAddresses {
            let normalized = normalizeHostString(raw)
            guard let literal = parseLiteralIP(normalized) else {
                return []
            }
            let info = classifyIP(literal)
            if shouldRejectClassifiedIP(
                info,
                port: port,
                clientIsLoopback: clientIsLoopback,
                selfPorts: selfPorts,
                localAddresses: localAddresses,
                blockPrivateTargets: blockPrivateTargets
            ) {
                return []
            }
            if seenCanonical.insert(info.canonicalAddress).inserted {
                verified.append(info.endpointHost)
            }
        }
        return verified
    }

    nonisolated static func resolveDomainAddressesSync(_ domain: String, port: Int) -> [String] {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP

        var resultPointer: UnsafeMutablePointer<addrinfo>?
        let status = domain.withCString { hostCStr in
            String(port).withCString { portCStr in
                Darwin.getaddrinfo(hostCStr, portCStr, &hints, &resultPointer)
            }
        }
        guard status == 0, let first = resultPointer else {
            return []
        }
        defer { Darwin.freeaddrinfo(first) }

        var resolved: [String] = []
        var cursor: UnsafeMutablePointer<addrinfo>? = first
        while let current = cursor {
            defer { cursor = current.pointee.ai_next }
            guard let sockaddrPtr = current.pointee.ai_addr else { continue }
            let addrLen = current.pointee.ai_addrlen
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if Darwin.getnameinfo(
                sockaddrPtr,
                addrLen,
                &buffer,
                socklen_t(buffer.count),
                nil,
                0,
                NI_NUMERICHOST
            ) == 0 {
                let ipString = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                if !ipString.isEmpty {
                    resolved.append(ipString)
                }
            }
        }
        return resolved
    }

    private func connectRemote(host: String, port: Int, completion: @escaping @Sendable (Bool) -> Void) {
        if Self.shouldRejectOutboundTarget(
            host: host,
            port: port,
            clientIsLoopback: clientIsLoopback,
            selfPorts: selfPorts,
            localAddresses: localAddresses,
            blockPrivateTargets: blockPrivateTargets
        ) {
            fireConnectCompletion(completion, result: false)
            return
        }
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            fireConnectCompletion(completion, result: false)
            return
        }

        let normalized = Self.normalizeHostString(host)
        if let outboundTransport, let targetPort = UInt16(exactly: port) {
            // Preserve domain names so the in-process protocol engine matches
            // DOMAIN / GEOSITE rules directly without leaking plaintext queries
            // to host DNS or breaking remote-only / GFW-poisoned domains.
            // Literal IPs are checked via `shouldRejectClassifiedIP`, and RFC 6761
            // localhost names are ALWAYS blocked for non-loopback LAN clients
            // regardless of `blockPrivateTargets`.
            if let literal = Self.parseLiteralIP(normalized) {
                let info = Self.classifyIP(literal)
                guard !Self.shouldRejectClassifiedIP(
                    info,
                    port: port,
                    clientIsLoopback: clientIsLoopback,
                    selfPorts: selfPorts,
                    localAddresses: localAddresses,
                    blockPrivateTargets: blockPrivateTargets
                ) else {
                    fireConnectCompletion(completion, result: false)
                    return
                }
                openOutboundTCPFlow(
                    transport: outboundTransport,
                    host: normalized,
                    port: targetPort,
                    completion: completion
                )
                return
            }

            guard Self.validateDomainForOutboundTransport(
                normalized,
                port: port,
                clientIsLoopback: clientIsLoopback,
                selfPorts: selfPorts,
                localAddresses: localAddresses,
                blockPrivateTargets: blockPrivateTargets
            ) else {
                fireConnectCompletion(completion, result: false)
                return
            }

            openOutboundTCPFlow(
                transport: outboundTransport,
                host: normalized,
                port: targetPort,
                completion: completion
            )
            return
        }

        if let literal = Self.parseLiteralIP(normalized) {
            let info = Self.classifyIP(literal)
            guard !Self.shouldRejectClassifiedIP(
                info,
                port: port,
                clientIsLoopback: clientIsLoopback,
                selfPorts: selfPorts,
                localAddresses: localAddresses,
                blockPrivateTargets: blockPrivateTargets
            ) else {
                fireConnectCompletion(completion, result: false)
                return
            }
            dialVerifiedHosts([info.endpointHost], index: 0, port: nwPort, completion: completion)
            return
        }

        let isLoopbackClient = clientIsLoopback
        let ports = selfPorts
        let localIPs = localAddresses
        let blockPrivate = blockPrivateTargets
        let callbackQueue = queue
        Self.dnsResolutionQueue.async { [weak self] in
            guard let self, !self.isCancelled else {
                self?.fireConnectCompletion(completion, result: false)
                return
            }
            let rawAddresses = Self.resolveDomainAddressesSync(normalized, port: port)
            let verifiedHosts = Self.validateResolvedAddresses(
                rawAddresses,
                port: port,
                clientIsLoopback: isLoopbackClient,
                selfPorts: ports,
                localAddresses: localIPs,
                blockPrivateTargets: blockPrivate
            )
            callbackQueue.async { [weak self] in
                guard let self, !self.isCancelled else {
                    self?.fireConnectCompletion(completion, result: false)
                    return
                }
                guard !verifiedHosts.isEmpty else {
                    self.fireConnectCompletion(completion, result: false)
                    return
                }
                self.dialVerifiedHosts(verifiedHosts, index: 0, port: nwPort, completion: completion)
            }
        }
    }

    static func validateDomainForOutboundTransport(
        _ rawHost: String,
        port: Int,
        clientIsLoopback: Bool,
        selfPorts: Set<Int>,
        localAddresses: Set<String>,
        blockPrivateTargets: Bool
    ) -> Bool {
        guard (1...65_535).contains(port) else { return false }
        let normalized = normalizeHostString(rawHost)
        guard !normalized.isEmpty else { return false }

        // Always reject RFC 6761 localhost names for non-loopback LAN clients
        // regardless of `blockPrivateTargets`, and reject self-loopback ports
        // for all clients.
        if isLocalhostDomainName(normalized) {
            return clientIsLoopback && !selfPorts.contains(port)
        }

        if let literal = parseLiteralIP(normalized) {
            let info = classifyIP(literal)
            return !shouldRejectClassifiedIP(
                info,
                port: port,
                clientIsLoopback: clientIsLoopback,
                selfPorts: selfPorts,
                localAddresses: localAddresses,
                blockPrivateTargets: blockPrivateTargets
            )
        }

        if (!clientIsLoopback || selfPorts.contains(port)) && localAddresses.contains(normalized) {
            return false
        }

        // Do NOT run host `Darwin.getaddrinfo` here: doing so leaks plaintext
        // DNS queries locally and breaks remote-only / GFW-poisoned domains.
        // Downstream Pure System Proxy `DIRECT` dialers receive `clientIsLoopback`
        // and `blockPrivateTargets` to enforce SSRF checks on actual dialed IPs.
        return true
    }

    private func openOutboundTCPFlow(
        transport: any LANProxyOutboundTransport,
        host: String,
        port: UInt16,
        completion: @escaping @Sendable (Bool) -> Void
    ) {
        let sourceHost = Self.extractEndpointIPAddress(clientConnection.endpoint)
        let sourcePort: UInt16?
        if case let .hostPort(_, clientPort) = clientConnection.endpoint {
            sourcePort = clientPort.rawValue
        } else {
            sourcePort = nil
        }
        transport.openTCPFlow(
            host: host,
            port: port,
            sourceHost: sourceHost,
            sourcePort: sourcePort,
            clientIsLoopback: clientIsLoopback,
            blockPrivateTargets: blockPrivateTargets
        ) { [weak self] result in
            guard let self else {
                if case let .success(flow) = result {
                    flow.cancel()
                }
                return
            }
            self.queue.async { [weak self] in
                guard let self else {
                    if case let .success(flow) = result {
                        flow.cancel()
                    }
                    return
                }
                switch result {
                case let .success(flow):
                    os_unfair_lock_lock(&self.lock)
                    if self.isCancelledInternal {
                        os_unfair_lock_unlock(&self.lock)
                        flow.cancel()
                        self.fireConnectCompletion(completion, result: false)
                        return
                    }
                    let previousFlow = self.remoteFlowInternal
                    self.remoteFlowInternal = flow
                    os_unfair_lock_unlock(&self.lock)
                    previousFlow?.cancel()
                    self.fireConnectCompletion(completion, result: true)
                case .failure:
                    self.fireConnectCompletion(completion, result: false)
                }
            }
        }
    }

    nonisolated static func makeOutboundTCPParameters() -> NWParameters {
        let parameters = NWParameters.tcp
        // Never inherit macOS System Proxy settings on outbound relay sockets,
        // or transparent-mode local HTTP/SOCKS5 listeners silently chain
        // through another active proxy client (or loop back into themselves).
        parameters.preferNoProxies = true
        return parameters
    }

    private func dialVerifiedHosts(
        _ hosts: [NWEndpoint.Host],
        index: Int,
        port: NWEndpoint.Port,
        completion: @escaping @Sendable (Bool) -> Void
    ) {
        guard index < hosts.count else {
            fireConnectCompletion(completion, result: false)
            return
        }

        let endpoint = NWEndpoint.hostPort(host: hosts[index], port: port)
        let remote = NWConnection(to: endpoint, using: Self.makeOutboundTCPParameters())

        os_unfair_lock_lock(&lock)
        if isCancelledInternal {
            os_unfair_lock_unlock(&lock)
            remote.cancel()
            fireConnectCompletion(completion, result: false)
            return
        }
        let previousRemote = remoteConnectionInternal
        remoteConnectionInternal = remote
        os_unfair_lock_unlock(&lock)
        previousRemote?.stateUpdateHandler = nil
        previousRemote?.cancel()

        remote.stateUpdateHandler = { [weak self, weak remote] state in
            guard let self else { return }
            os_unfair_lock_lock(&self.lock)
            let isCurrent = remote != nil && self.remoteConnectionInternal === remote
            let relayStarted = self.hasRelayStarted
            os_unfair_lock_unlock(&self.lock)
            guard isCurrent else { return }

            switch state {
            case .ready:
                self.fireConnectCompletion(completion, result: true)
            case .waiting, .failed:
                if !relayStarted, index + 1 < hosts.count {
                    self.dialVerifiedHosts(hosts, index: index + 1, port: port, completion: completion)
                } else {
                    let currentRemote = self.takeRemoteIfCurrent(remote)
                    currentRemote?.cancel()
                    self.fireConnectCompletion(completion, result: false)
                    self.handleTerminalConnectionState()
                }
            case .cancelled:
                _ = self.takeRemoteIfCurrent(remote)
                self.fireConnectCompletion(completion, result: false)
                self.handleTerminalConnectionState()
            default:
                break
            }
        }

        remote.start(queue: queue)
    }

    private func markClientAlreadyCancelled() {
        os_unfair_lock_lock(&lock)
        clientAlreadyCancelled = true
        os_unfair_lock_unlock(&lock)
    }

    private func takeRemoteIfCurrent(_ remote: NWConnection?) -> NWConnection? {
        guard let remote else { return nil }
        os_unfair_lock_lock(&lock)
        let isCurrent = remoteConnectionInternal === remote
        if isCurrent {
            remoteConnectionInternal = nil
        }
        os_unfair_lock_unlock(&lock)
        return isCurrent ? remote : nil
    }

    private func handleTerminalConnectionState() {
        os_unfair_lock_lock(&lock)
        let relayStarted = hasRelayStarted
        os_unfair_lock_unlock(&lock)
        // A terminal state can arrive before an already received final response
        // finishes forwarding to the other socket; cancelling at once discards
        // that data. Send/receive completions normally finish the relay first,
        // and the grace deadline reclaims it when no pending I/O reports.
        guard relayStarted else { cancel(); return }
        let item = DispatchWorkItem { [weak self] in self?.cancel() }
        os_unfair_lock_lock(&lock)
        guard !isCancelledInternal, terminalGraceItem == nil else {
            os_unfair_lock_unlock(&lock)
            return
        }
        terminalGraceItem = item
        os_unfair_lock_unlock(&lock)
        queue.asyncAfter(deadline: .now() + terminalStateGrace, execute: item)
    }

    /// Restarts the idle deadline once one relay direction has finished.
    /// - Parameter force: Arms the timer when the first direction finishes.
    private func refreshHalfCloseIdleTimer(force: Bool = false) {
        os_unfair_lock_lock(&lock)
        // Runs per relayed chunk; allocate only once half-closed.
        guard !isCancelledInternal, force || halfCloseIdleItem != nil else {
            os_unfair_lock_unlock(&lock)
            return
        }
        let item = DispatchWorkItem { [weak self] in self?.cancel() }
        let previous = halfCloseIdleItem
        halfCloseIdleItem = item
        os_unfair_lock_unlock(&lock)

        previous?.cancel()
        queue.asyncAfter(deadline: .now() + halfCloseTimeout, execute: item)
    }

    private func recordRelayActivity() {
        let now = DispatchTime.now().uptimeNanoseconds
        os_unfair_lock_lock(&lock)
        lastRelayActivityNanoseconds = now
        os_unfair_lock_unlock(&lock)
    }

    /// Closes an open bidirectional relay after `idleTimeout` without traffic.
    /// Records chunk timestamps under lock and schedules at most one timer per window.
    private func armOrEvaluateRelayIdleTimer(resetActivity: Bool = false) {
        guard idleTimeout > 0, idleTimeout.isFinite else { return }
        let boundedSeconds = min(idleTimeout, 86_400 * 365)
        let timeoutNanoseconds = UInt64((boundedSeconds * 1_000_000_000).rounded(.up))
        let now = DispatchTime.now().uptimeNanoseconds

        os_unfair_lock_lock(&lock)
        guard !isCancelledInternal else {
            relayIdleItem = nil
            os_unfair_lock_unlock(&lock)
            return
        }
        if resetActivity || lastRelayActivityNanoseconds == 0 {
            lastRelayActivityNanoseconds = now
        }
        let elapsed = now >= lastRelayActivityNanoseconds
            ? now - lastRelayActivityNanoseconds
            : 0
        if elapsed >= timeoutNanoseconds {
            relayIdleItem = nil
            os_unfair_lock_unlock(&lock)
            cancel()
            return
        }
        let remainingNanoseconds = timeoutNanoseconds - elapsed
        let item = DispatchWorkItem { [weak self] in
            self?.armOrEvaluateRelayIdleTimer()
        }
        let previous = relayIdleItem
        relayIdleItem = item
        os_unfair_lock_unlock(&lock)

        previous?.cancel()
        let clampedNanos = Int(min(remainingNanoseconds, UInt64(Int.max)))
        queue.asyncAfter(deadline: .now() + .nanoseconds(clampedNanos), execute: item)
    }

    private func fireConnectCompletion(_ completion: @escaping @Sendable (Bool) -> Void, result: Bool) {
        os_unfair_lock_lock(&lock)
        if connectCompletionFired || isCancelledInternal {
            os_unfair_lock_unlock(&lock)
            return
        }
        connectCompletionFired = true
        os_unfair_lock_unlock(&lock)

        completion(result)
    }

    private func startBidirectionalRelay(prefix: Data = Data()) {
        disarmHandshakeTimeout()

        os_unfair_lock_lock(&lock)
        if isCancelledInternal || hasRelayStarted {
            os_unfair_lock_unlock(&lock)
            return
        }
        hasRelayStarted = true
        let remote = remoteConnectionInternal
        let remoteFlow = remoteFlowInternal
        os_unfair_lock_unlock(&lock)

        if let remoteFlow {
            armOrEvaluateRelayIdleTimer(resetActivity: true)
            let initialData = prefix + consumeHandshakeBytes(handshakeBuffer.count)
            let clientFinished = clientReadComplete
            relayFromOutboundFlow(remoteFlow, to: clientConnection)
            if initialData.isEmpty {
                if clientFinished { finishRelayDirectionToOutboundFlow(remoteFlow) }
                else { relayFromClient(clientConnection, to: remoteFlow) }
            } else {
                remoteFlow.write(initialData) { [weak self] error in
                    guard let self else { return }
                    self.queue.async { [weak self] in
                        guard let self, !self.isCancelled else { return }
                        guard error == nil else { self.cancel(); return }
                        self.recordRelayActivity()
                        if clientFinished { self.finishRelayDirectionToOutboundFlow(remoteFlow) }
                        else { self.relayFromClient(self.clientConnection, to: remoteFlow) }
                    }
                }
            }
            return
        }

        guard let remote else {
            cancel()
            return
        }

        armOrEvaluateRelayIdleTimer(resetActivity: true)

        let initialData = prefix + consumeHandshakeBytes(handshakeBuffer.count)
        let clientFinished = clientReadComplete
        relayStream(from: remote, to: clientConnection)
        if initialData.isEmpty {
            if clientFinished { finishRelayDirection(to: remote) }
            else { relayStream(from: clientConnection, to: remote) }
        } else {
            remote.send(content: initialData, completion: .contentProcessed { [weak self] error in
                guard let self, !self.isCancelled else { return }
                guard error == nil else { self.cancel(); return }
                self.recordRelayActivity()
                if clientFinished { self.finishRelayDirection(to: remote) }
                else { self.relayStream(from: self.clientConnection, to: remote) }
            })
        }
    }

    private func relayStream(from source: NWConnection?, to destination: NWConnection?) {
        guard let sourceConn = source, let destConn = destination, !isCancelled else { return }

        sourceConn.receive(minimumIncompleteLength: 1, maximumLength: 32768) { [weak self, weak sourceConn, weak destConn] content, _, isComplete, error in
            guard let self, !self.isCancelled else { return }
            if error != nil {
                self.cancel()
                return
            }

            if let data = content, !data.isEmpty, let dest = destConn {
                self.recordRelayActivity()
                dest.send(content: data, completion: .contentProcessed { [weak self, weak sourceConn, weak destConn] sendError in
                    guard let self, !self.isCancelled else { return }
                    if sendError != nil { self.cancel(); return }
                    self.recordRelayActivity()
                    self.refreshHalfCloseIdleTimer()
                    if isComplete, let destConn { self.finishRelayDirection(to: destConn) }
                    else { self.relayStream(from: sourceConn, to: destConn) }
                })
            } else if isComplete, let destConn {
                self.finishRelayDirection(to: destConn)
            } else {
                self.relayStream(from: sourceConn, to: destConn)
            }
        }
    }

    private func finishRelayDirection(to destination: NWConnection) {
        // Propagate FIN only after this direction's pending writes. The peer
        // may still be producing a response after our client finishes upload.
        destination.send(content: nil, contentContext: .finalMessage, isComplete: true,
                         completion: .contentProcessed { [weak self] error in
            guard let self, !self.isCancelled else { return }
            guard error == nil else { self.cancel(); return }
            os_unfair_lock_lock(&self.lock)
            self.completedRelayDirections += 1
            let bothFinished = self.completedRelayDirections == 2
            os_unfair_lock_unlock(&self.lock)
            // The origin was told to close after its response; once that has
            // reached the client nothing else may use this tunnel.
            if bothFinished || (destination === self.clientConnection && self.closesAfterResponse) {
                self.cancel()
            } else {
                // The other peer may keep its side open forever; release the
                // session slot instead of holding it until the process exits.
                self.refreshHalfCloseIdleTimer(force: true)
            }
        })
    }

    private func relayFromOutboundFlow(
        _ flow: any LANProxyOutboundFlow,
        to client: NWConnection
    ) {
        guard !isCancelled else { return }
        flow.read { [weak self, weak flow, weak client] result in
            guard let self else { return }
            self.queue.async { [weak self, weak flow, weak client] in
                guard let self, !self.isCancelled, let flow, let client else { return }
                switch result {
                case let .success((data, isComplete)):
                    if !data.isEmpty {
                        self.recordRelayActivity()
                        client.send(content: data, completion: .contentProcessed { [weak self, weak flow, weak client] sendError in
                            guard let self, !self.isCancelled else { return }
                            if sendError != nil { self.cancel(); return }
                            self.recordRelayActivity()
                            self.refreshHalfCloseIdleTimer()
                            if isComplete, let client {
                                self.finishRelayDirection(to: client)
                            } else if let flow, let client {
                                self.relayFromOutboundFlow(flow, to: client)
                            }
                        })
                    } else if isComplete {
                        self.finishRelayDirection(to: client)
                    } else {
                        self.relayFromOutboundFlow(flow, to: client)
                    }
                case .failure:
                    self.cancel()
                }
            }
        }
    }

    private func relayFromClient(
        _ client: NWConnection,
        to flow: any LANProxyOutboundFlow
    ) {
        guard !isCancelled else { return }
        client.receive(minimumIncompleteLength: 1, maximumLength: 32_768) { [weak self, weak client, weak flow] content, _, isComplete, error in
            guard let self, !self.isCancelled, let client, let flow else { return }
            if error != nil {
                self.cancel()
                return
            }
            if let data = content, !data.isEmpty {
                self.recordRelayActivity()
                flow.write(data) { [weak self, weak client, weak flow] writeError in
                    guard let self else { return }
                    self.queue.async { [weak self, weak client, weak flow] in
                        guard let self, !self.isCancelled, let client, let flow else { return }
                        if writeError != nil { self.cancel(); return }
                        self.recordRelayActivity()
                        self.refreshHalfCloseIdleTimer()
                        if isComplete {
                            self.finishRelayDirectionToOutboundFlow(flow)
                        } else {
                            self.relayFromClient(client, to: flow)
                        }
                    }
                }
            } else if isComplete {
                self.finishRelayDirectionToOutboundFlow(flow)
            } else {
                self.relayFromClient(client, to: flow)
            }
        }
    }

    private func finishRelayDirectionToOutboundFlow(_ flow: any LANProxyOutboundFlow) {
        flow.finishWrite { [weak self] error in
            guard let self else { return }
            self.queue.async { [weak self] in
                guard let self, !self.isCancelled else { return }
                guard error == nil else { self.cancel(); return }
                os_unfair_lock_lock(&self.lock)
                self.completedRelayDirections += 1
                let bothFinished = self.completedRelayDirections == 2
                os_unfair_lock_unlock(&self.lock)
                if bothFinished {
                    self.cancel()
                } else {
                    self.refreshHalfCloseIdleTimer(force: true)
                }
            }
        }
    }
}

// MARK: - RFC 1928 SOCKS5 UDP ASSOCIATE Framing & Bidirectional Relay

/// RFC 1928 Section 7 UDP request/response datagram envelope:
/// `+----+------+------+----------+----------+----------+`
/// `|RSV | FRAG | ATYP | DST.ADDR | DST.PORT |   DATA   |`
/// `+----+------+------+----------+----------+----------+`
/// `| 2  |  1   |  1   | Variable |    2     | Variable |`
struct SOCKS5UDPDatagram: Equatable, Sendable {
    let host: String
    let port: UInt16
    let payload: Data

    nonisolated static func parse(_ data: Data) -> SOCKS5UDPDatagram? {
        guard data.count >= 4 else { return nil }
        let base = data.startIndex
        // RSV must be 0x0000; FRAG must be 0x00 (fragmentation is not supported per RFC 1928 §7).
        guard data[base] == 0x00, data[base + 1] == 0x00, data[base + 2] == 0x00 else {
            return nil
        }
        let atyp = data[base + 3]
        let host: String
        let portOffset: Int
        switch atyp {
        case 0x01: // IPv4
            guard data.count >= 10 else { return nil }
            host = "\(data[base + 4]).\(data[base + 5]).\(data[base + 6]).\(data[base + 7])"
            portOffset = 8
        case 0x03: // Domain
            guard data.count >= 5 else { return nil }
            let domainLength = Int(data[base + 4])
            guard domainLength > 0, data.count >= 7 + domainLength else { return nil }
            let domainSlice = data[(base + 5)..<(base + 5 + domainLength)]
            guard let decoded = String(data: domainSlice, encoding: .utf8), !decoded.isEmpty else {
                return nil
            }
            host = decoded
            portOffset = 5 + domainLength
        case 0x04: // IPv6
            guard data.count >= 22 else { return nil }
            var addr6 = in6_addr()
            _ = withUnsafeMutableBytes(of: &addr6) { dst in
                data[(base + 4)..<(base + 20)].copyBytes(to: dst)
            }
            var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            guard inet_ntop(AF_INET6, &addr6, &buf, socklen_t(INET6_ADDRSTRLEN)) != nil else {
                return nil
            }
            host = buf.withUnsafeBufferPointer { ptr in
                ptr.baseAddress.map { String(cString: $0) } ?? ""
            }
            guard !host.isEmpty else { return nil }
            portOffset = 20
        default:
            return nil
        }
        let port = (UInt16(data[base + portOffset]) << 8) | UInt16(data[base + portOffset + 1])
        guard port > 0 else { return nil }
        let payloadStart = base + portOffset + 2
        let payload = Data(data[payloadStart..<data.endIndex])
        return SOCKS5UDPDatagram(host: host, port: port, payload: payload)
    }

    nonisolated func encode() -> Data? {
        guard port > 0 else { return nil }
        var out = Data([0x00, 0x00, 0x00])
        if let v4 = IPv4Address(host) {
            out.append(0x01)
            out.append(v4.rawValue)
        } else if let v6 = IPv6Address(host) {
            out.append(0x04)
            out.append(v6.rawValue)
        } else {
            let domainBytes = Data(host.utf8)
            guard !domainBytes.isEmpty, domainBytes.count <= 255 else { return nil }
            out.append(0x03)
            out.append(UInt8(domainBytes.count))
            out.append(domainBytes)
        }
        out.append(UInt8((port >> 8) & 0xFF))
        out.append(UInt8(port & 0xFF))
        out.append(payload)
        return out
    }
}

/// Manages a single RFC 1928 SOCKS5 `UDP ASSOCIATE` bidirectional datagram relay.
/// Confined to `queue`; torn down automatically when the parent TCP control session closes.
final class SOCKS5UDPAssociationRelay: @unchecked Sendable {
    private static let maxUpstreamSockets = 64
    private static let maxDatagramBytes = 65_535

    private let queue: DispatchQueue
    private let expectedClientIP: String
    private let clientIsLoopback: Bool
    private let selfPorts: Set<Int>
    private let localAddresses: Set<String>
    private let blockPrivateTargets: Bool
    private let onActivity: @Sendable () -> Void
    private let onError: @Sendable () -> Void

    let replyBindIP: String
    let boundPort: UInt16

    private var clientSocketFD: Int32
    private var clientReadSource: DispatchSourceRead?
    private var upstreamV4FD: Int32 = -1
    private var upstreamV4Source: DispatchSourceRead?
    private var upstreamV6FD: Int32 = -1
    private var upstreamV6Source: DispatchSourceRead?
    private var clientPeerAddress: sockaddr_storage?
    private var clientPeerAddressLength: socklen_t = 0
    private var seenTargets: Set<String> = []
    private var seenTargetOrder: [String] = []
    private var clientReadBuffer: [UInt8] = [UInt8](repeating: 0, count: SOCKS5UDPAssociationRelay.maxDatagramBytes)
    private var upstreamReadBuffer: [UInt8] = [UInt8](repeating: 0, count: SOCKS5UDPAssociationRelay.maxDatagramBytes)
    private var isCancelled = false

    deinit {
        if let source = clientReadSource {
            source.cancel()
        } else if clientSocketFD >= 0 {
            Darwin.close(clientSocketFD)
        }
        if let src4 = upstreamV4Source {
            src4.cancel()
        } else if upstreamV4FD >= 0 {
            Darwin.close(upstreamV4FD)
        }
        if let src6 = upstreamV6Source {
            src6.cancel()
        } else if upstreamV6FD >= 0 {
            Darwin.close(upstreamV6FD)
        }
    }

    private static let udpDNSQueue = DispatchQueue(
        label: "com.aetherroute.desktop.lan-proxy-udp-dns",
        qos: .userInitiated,
        attributes: .concurrent
    )

    init(
        queue: DispatchQueue,
        bindIP: String,
        expectedClientIP: String,
        clientIsLoopback: Bool,
        selfPorts: Set<Int>,
        localAddresses: Set<String>,
        blockPrivateTargets: Bool,
        onActivity: @escaping @Sendable () -> Void,
        onError: @escaping @Sendable () -> Void
    ) throws {
        self.queue = queue
        self.expectedClientIP = expectedClientIP
        self.clientIsLoopback = clientIsLoopback
        self.selfPorts = selfPorts
        self.localAddresses = localAddresses
        self.blockPrivateTargets = blockPrivateTargets
        self.onActivity = onActivity
        self.onError = onError

        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        Self.configureNonBlockingSocket(fd)

        var bindAddr = sockaddr_in()
        bindAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        bindAddr.sin_family = sa_family_t(AF_INET)
        bindAddr.sin_port = 0
        if clientIsLoopback {
            bindAddr.sin_addr.s_addr = inet_addr("127.0.0.1")
        } else {
            bindAddr.sin_addr.s_addr = INADDR_ANY.bigEndian
        }

        let bindRC = withUnsafePointer(to: &bindAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindRC == 0 else {
            let err = errno
            Darwin.close(fd)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(err))
        }

        var assigned = sockaddr_in()
        var assignedLen = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameRC = withUnsafeMutablePointer(to: &assigned) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(fd, $0, &assignedLen)
            }
        }
        guard nameRC == 0 else {
            let err = errno
            Darwin.close(fd)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(err))
        }

        self.clientSocketFD = fd
        self.boundPort = UInt16(bigEndian: assigned.sin_port)
        self.replyBindIP = clientIsLoopback ? "127.0.0.1" : (IPv4Address(bindIP) != nil ? bindIP : "127.0.0.1")
    }

    func start() {
        queue.async { [weak self] in
            guard let self, !self.isCancelled, self.clientSocketFD >= 0, self.clientReadSource == nil else { return }
            let fdToClose = self.clientSocketFD
            let source = DispatchSource.makeReadSource(fileDescriptor: fdToClose, queue: self.queue)
            source.setEventHandler { [weak self] in
                self?.drainClientDatagrams()
            }
            source.setCancelHandler {
                Darwin.close(fdToClose)
            }
            self.clientReadSource = source
            source.resume()
        }
    }

    func cancel() {
        // Capture `self` strongly so dropping the caller's reference immediately after
        // `cancel()` cannot deallocate the relay before DispatchSources are cancelled
        // and their sockets closed.
        queue.async {
            guard !self.isCancelled else { return }
            self.isCancelled = true
            if let source = self.clientReadSource {
                self.clientReadSource = nil
                self.clientSocketFD = -1
                source.cancel()
            } else if self.clientSocketFD >= 0 {
                Darwin.close(self.clientSocketFD)
                self.clientSocketFD = -1
            }
            if let src4 = self.upstreamV4Source {
                self.upstreamV4Source = nil
                self.upstreamV4FD = -1
                src4.cancel()
            } else if self.upstreamV4FD >= 0 {
                Darwin.close(self.upstreamV4FD)
                self.upstreamV4FD = -1
            }
            if let src6 = self.upstreamV6Source {
                self.upstreamV6Source = nil
                self.upstreamV6FD = -1
                src6.cancel()
            } else if self.upstreamV6FD >= 0 {
                Darwin.close(self.upstreamV6FD)
                self.upstreamV6FD = -1
            }
            self.seenTargets.removeAll()
            self.seenTargetOrder.removeAll()
        }
    }

    private func drainClientDatagrams() {
        guard !isCancelled else { return }
        while !isCancelled {
            var srcStorage = sockaddr_storage()
            var srcLen = socklen_t(MemoryLayout<sockaddr_storage>.size)
            let n = clientReadBuffer.withUnsafeMutableBytes { bufPtr -> ssize_t in
                withUnsafeMutablePointer(to: &srcStorage) { storagePtr in
                    storagePtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                        Darwin.recvfrom(clientSocketFD, bufPtr.baseAddress, bufPtr.count, 0, saPtr, &srcLen)
                    }
                }
            }
            if n < 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK { break }
                onError()
                return
            }
            guard n > 0 else { break }
            guard let sourceIP = Self.extractIPString(from: &srcStorage, length: srcLen),
                  sourceIP == expectedClientIP else {
                // Drop packets from unexpected peers (RFC 1928 §7 security requirement).
                continue
            }
            clientPeerAddress = srcStorage
            clientPeerAddressLength = srcLen

            let rawPacket = Data(clientReadBuffer.prefix(Int(n)))
            guard let datagram = SOCKS5UDPDatagram.parse(rawPacket) else {
                continue
            }
            onActivity()
            forwardClientDatagram(datagram)
        }
    }

    private func forwardClientDatagram(_ datagram: SOCKS5UDPDatagram) {
        let portInt = Int(datagram.port)
        guard !LANProxySession.shouldRejectOutboundTarget(
            host: datagram.host,
            port: portInt,
            clientIsLoopback: clientIsLoopback,
            selfPorts: selfPorts,
            localAddresses: localAddresses,
            blockPrivateTargets: blockPrivateTargets
        ) else {
            return
        }

        let targetKey = "\(datagram.host.lowercased()):\(datagram.port)"
        if !seenTargets.contains(targetKey) {
            if seenTargets.count >= Self.maxUpstreamSockets, !seenTargetOrder.isEmpty {
                let evicted = seenTargetOrder.removeFirst()
                seenTargets.remove(evicted)
            }
            seenTargets.insert(targetKey)
            seenTargetOrder.append(targetKey)
        }

        let normalized = LANProxySession.normalizeHostString(datagram.host)
        if let literal = LANProxySession.parseLiteralIP(normalized) {
            let info = LANProxySession.classifyIP(literal)
            guard !LANProxySession.shouldRejectClassifiedIP(
                info,
                port: portInt,
                clientIsLoopback: clientIsLoopback,
                selfPorts: selfPorts,
                localAddresses: localAddresses,
                blockPrivateTargets: blockPrivateTargets
            ) else {
                return
            }
            sendUpstreamPayload(datagram.payload, to: info.endpointHost, port: datagram.port)
            return
        }

        let clientIsLoopback = self.clientIsLoopback
        let selfPorts = self.selfPorts
        let localAddresses = self.localAddresses
        let blockPrivateTargets = self.blockPrivateTargets
        Self.udpDNSQueue.async { [weak self] in
            let resolved = LANProxySession.resolveDomainAddressesSync(normalized, port: portInt)
            let verified = LANProxySession.validateResolvedAddresses(
                resolved,
                port: portInt,
                clientIsLoopback: clientIsLoopback,
                selfPorts: selfPorts,
                localAddresses: localAddresses,
                blockPrivateTargets: blockPrivateTargets
            )
            let preferredHost = verified.first(where: {
                if case .ipv4 = $0 { return true }
                return false
            }) ?? verified.first
            guard let firstHost = preferredHost else { return }
            self?.queue.async { [weak self] in
                guard let self, !self.isCancelled else { return }
                self.sendUpstreamPayload(datagram.payload, to: firstHost, port: datagram.port)
            }
        }
    }

    private func ensureUpstreamV4Socket() -> Int32? {
        if upstreamV4FD >= 0 { return upstreamV4FD }
        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return nil }
        Self.configureNonBlockingSocket(fd)
        var bindAddr = sockaddr_in()
        bindAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        bindAddr.sin_family = sa_family_t(AF_INET)
        bindAddr.sin_port = 0
        bindAddr.sin_addr.s_addr = INADDR_ANY.bigEndian
        let rc = withUnsafePointer(to: &bindAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard rc == 0 else {
            Darwin.close(fd)
            return nil
        }
        upstreamV4FD = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            self?.drainUpstreamDatagrams(fd: fd)
        }
        source.setCancelHandler {
            Darwin.close(fd)
        }
        upstreamV4Source = source
        source.resume()
        return fd
    }

    private func ensureUpstreamV6Socket() -> Int32? {
        if upstreamV6FD >= 0 { return upstreamV6FD }
        let fd = Darwin.socket(AF_INET6, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return nil }
        Self.configureNonBlockingSocket(fd)
        var bindAddr = sockaddr_in6()
        bindAddr.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        bindAddr.sin6_family = sa_family_t(AF_INET6)
        bindAddr.sin6_port = 0
        bindAddr.sin6_addr = in6addr_any
        let rc = withUnsafePointer(to: &bindAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in6>.size))
            }
        }
        guard rc == 0 else {
            Darwin.close(fd)
            return nil
        }
        upstreamV6FD = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            self?.drainUpstreamDatagrams(fd: fd)
        }
        source.setCancelHandler {
            Darwin.close(fd)
        }
        upstreamV6Source = source
        source.resume()
        return fd
    }

    private func sendUpstreamPayload(_ payload: Data, to host: NWEndpoint.Host, port: UInt16) {
        switch host {
        case let .ipv4(ipv4):
            guard let fd = ensureUpstreamV4Socket() else { return }
            var dst = sockaddr_in()
            dst.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            dst.sin_family = sa_family_t(AF_INET)
            dst.sin_port = port.bigEndian
            _ = withUnsafeMutableBytes(of: &dst.sin_addr) { raw in
                ipv4.rawValue.copyBytes(to: raw)
            }
            payload.withUnsafeBytes { buf in
                _ = withUnsafePointer(to: &dst) { dstPtr in
                    dstPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                        Darwin.sendto(fd, buf.baseAddress, buf.count, 0, saPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
        case let .ipv6(ipv6):
            guard let fd = ensureUpstreamV6Socket() else { return }
            var dst = sockaddr_in6()
            dst.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
            dst.sin6_family = sa_family_t(AF_INET6)
            dst.sin6_port = port.bigEndian
            _ = withUnsafeMutableBytes(of: &dst.sin6_addr) { raw in
                ipv6.rawValue.copyBytes(to: raw)
            }
            payload.withUnsafeBytes { buf in
                _ = withUnsafePointer(to: &dst) { dstPtr in
                    dstPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                        Darwin.sendto(fd, buf.baseAddress, buf.count, 0, saPtr, socklen_t(MemoryLayout<sockaddr_in6>.size))
                    }
                }
            }
        default:
            break
        }
    }

    private func drainUpstreamDatagrams(fd: Int32) {
        guard !isCancelled else { return }
        while !isCancelled {
            var srcStorage = sockaddr_storage()
            var srcLen = socklen_t(MemoryLayout<sockaddr_storage>.size)
            let n = upstreamReadBuffer.withUnsafeMutableBytes { bufPtr -> ssize_t in
                withUnsafeMutablePointer(to: &srcStorage) { storagePtr in
                    storagePtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                        Darwin.recvfrom(fd, bufPtr.baseAddress, bufPtr.count, 0, saPtr, &srcLen)
                    }
                }
            }
            if n < 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK { break }
                return
            }
            guard n > 0,
                  let peerStorage = clientPeerAddress,
                  let (remoteIP, remotePort) = Self.extractIPAndPort(from: &srcStorage, length: srcLen) else {
                continue
            }
            onActivity()
            let responseDatagram = SOCKS5UDPDatagram(
                host: remoteIP,
                port: remotePort,
                payload: Data(upstreamReadBuffer.prefix(Int(n)))
            )
            guard let wire = responseDatagram.encode() else { continue }
            var peerCopy = peerStorage
            let peerLen = clientPeerAddressLength
            wire.withUnsafeBytes { buf in
                _ = withUnsafePointer(to: &peerCopy) { dstPtr in
                    dstPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                        Darwin.sendto(clientSocketFD, buf.baseAddress, buf.count, 0, saPtr, peerLen)
                    }
                }
            }
        }
    }

    private static func configureNonBlockingSocket(_ fd: Int32) {
        let flags = Darwin.fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = Darwin.fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }
        var one: Int32 = 1
        _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
    }

    private static func extractIPString(from storage: inout sockaddr_storage, length: socklen_t) -> String? {
        extractIPAndPort(from: &storage, length: length)?.0
    }

    private static func extractIPAndPort(from storage: inout sockaddr_storage, length: socklen_t) -> (String, UInt16)? {
        let family = Int32(storage.ss_family)
        if family == AF_INET {
            var addr4 = sockaddr_in()
            _ = withUnsafePointer(to: &storage) { src in
                memcpy(&addr4, src, min(Int(length), MemoryLayout<sockaddr_in>.size))
            }
            var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &addr4.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil else {
                return nil
            }
            let ip = buf.withUnsafeBufferPointer { $0.baseAddress.map { String(cString: $0) } } ?? ""
            return ip.isEmpty ? nil : (ip, UInt16(bigEndian: addr4.sin_port))
        } else if family == AF_INET6 {
            var addr6 = sockaddr_in6()
            _ = withUnsafePointer(to: &storage) { src in
                memcpy(&addr6, src, min(Int(length), MemoryLayout<sockaddr_in6>.size))
            }
            var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            guard inet_ntop(AF_INET6, &addr6.sin6_addr, &buf, socklen_t(INET6_ADDRSTRLEN)) != nil else {
                return nil
            }
            let ip = buf.withUnsafeBufferPointer { $0.baseAddress.map { String(cString: $0) } } ?? ""
            return ip.isEmpty ? nil : (ip, UInt16(bigEndian: addr6.sin6_port))
        }
        return nil
    }
}
