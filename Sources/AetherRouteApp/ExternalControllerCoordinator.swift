import AetherRouteKit
import Darwin
import Foundation

final class ExternalControllerTunnelAdapter: ExternalControllerDelegate, @unchecked Sendable {
    private weak var tunnel: TunnelManager?
    private let connectionLock = NSLock()
    private var connectionsByID: [String: ConnectionTelemetry] = [:]
    private let logSequencerLock = NSLock()
    private var logSequencer = ExternalControllerLogSequencer(maxRetained: 256)

    init(tunnel: TunnelManager) {
        self.tunnel = tunnel
    }

    func controllerVersion() async -> ExternalControllerVersionPayload {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.9.2"
        return ExternalControllerVersionPayload(version: version, meta: true, premium: false)
    }

    func controllerConfigs() async -> ExternalControllerConfigsPayload {
        await MainActor.run {
            guard let tunnel else {
                return ExternalControllerConfigsPayload(
                    port: 0,
                    socksPort: 0,
                    mixedPort: 0,
                    allowLan: false,
                    mode: "rule",
                    logLevel: "info",
                    ipv6: false,
                    tunEnabled: false
                )
            }
            let local = tunnel.localProxySettings
            let activeLocalPort = (local.isEnabled || local.allowLAN || local.setAsSystemProxy) ? local.httpPort : 0
            let activeSocksPort = (local.isEnabled || local.allowLAN || local.setAsSystemProxy) ? local.socksPort : 0
            let logLevel = switch DiagnosticLogCenter.current.level {
            case .off: "silent"
            case .standard: "info"
            case .verbose: "debug"
            }
            let ipv6 = tunnel.activeProfileSummary?.allowsIPv6 ?? false
            let tunEnabled = tunnel.state == .connected && tunnel.networkEngineMode == .tun
            return ExternalControllerConfigsPayload(
                port: activeLocalPort,
                socksPort: activeSocksPort,
                mixedPort: activeLocalPort,
                allowLan: local.allowLAN,
                mode: tunnel.effectiveRoutingMode.rawValue,
                logLevel: logLevel,
                ipv6: ipv6,
                tunEnabled: tunEnabled
            )
        }
    }

    func patchControllerConfigs(_ patch: ExternalControllerConfigPatch) async throws {
        let target = await MainActor.run { tunnel }
        if let rawMode = patch.mode {
            guard let mode = RoutingMode(rawValue: rawMode.lowercased()) else {
                throw ExternalControllerRouteError.badRequest("Unsupported routing mode: \(rawMode)")
            }
            if let target {
                await target.setRoutingMode(mode)
            }
        }
        if let rawLogLevel = patch.logLevel {
            let mappedLevel: DiagnosticLogLevel
            switch rawLogLevel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "silent", "off":
                mappedLevel = .off
            case "info", "warning", "warn", "error", "standard":
                mappedLevel = .standard
            case "debug", "verbose":
                mappedLevel = .verbose
            default:
                throw ExternalControllerRouteError.badRequest("Unsupported log-level: \(rawLogLevel)")
            }
            if let target {
                await MainActor.run {
                    target.setDiagnosticLogLevel(mappedLevel)
                }
            }
        }
        if let allowLan = patch.allowLan {
            if let target {
                await target.setAllowLAN(allowLan, reconnectTUNIfNeeded: true)
            }
        }
    }

    func connectTunnel() async throws {
        let target = await MainActor.run { tunnel }
        guard let target else {
            throw ExternalControllerRouteError.internalError("Tunnel unavailable")
        }
        let canConnect: Bool = await MainActor.run {
            if target.isEnabled { return true }
            return target.canPerformPrimaryAction
        }
        guard canConnect else {
            throw ExternalControllerRouteError.badRequest("Cannot connect: no active profile or tunnel is unavailable")
        }
        await target.setEnabled(true)
    }

    func disconnectTunnel() async throws {
        let target = await MainActor.run { tunnel }
        guard let target else {
            throw ExternalControllerRouteError.internalError("Tunnel unavailable")
        }
        await target.setEnabled(false)
    }

    func controllerProxies() async -> [String: ExternalControllerProxyInfo] {
        await MainActor.run {
            guard let tunnel, let summary = tunnel.activeProfileSummary else {
                return [
                    "DIRECT": ExternalControllerProxyInfo(name: "DIRECT", type: "Direct", udp: true),
                    "REJECT": ExternalControllerProxyInfo(name: "REJECT", type: "Reject", udp: true),
                ]
            }

            let nowTimestamp = Date.now.ISO8601Format()
            var delayByMember: [String: UInt32] = [:]
            for latencyState in tunnel.proxyLatencies.values {
                for result in latencyState.results {
                    if let delay = result.delayMilliseconds, delayByMember[result.member] == nil {
                        delayByMember[result.member] = delay
                    }
                }
            }

            var result: [String: ExternalControllerProxyInfo] = [
                "DIRECT": ExternalControllerProxyInfo(name: "DIRECT", type: "Direct", udp: true),
                "REJECT": ExternalControllerProxyInfo(name: "REJECT", type: "Reject", udp: true),
            ]

            for proxy in summary.proxies {
                let history: [ExternalControllerDelayHistory] = if let ms = delayByMember[proxy.name] {
                    [ExternalControllerDelayHistory(time: nowTimestamp, delay: ms)]
                } else {
                    []
                }
                result[proxy.name] = ExternalControllerProxyInfo(
                    name: proxy.name,
                    type: Self.clashProxyType(for: proxy.protocolName),
                    now: nil,
                    all: nil,
                    history: history,
                    udp: true
                )
            }

            var groups = summary.proxyGroups
            if let globalGroup = tunnel.globalProxyGroup,
               !groups.contains(where: { $0.name == globalGroup.name }) {
                groups.append(globalGroup)
            }

            for group in groups {
                let members = tunnel.proxySelections[group.name]?.members ?? group.members
                let selected = tunnel.proxySelections[group.name]?.selectedMember
                    ?? tunnel.automaticGroupLeaves[group.name]
                    ?? members.first
                let history: [ExternalControllerDelayHistory] = if let selected,
                                                                  let ms = delayByMember[selected] {
                    [ExternalControllerDelayHistory(time: nowTimestamp, delay: ms)]
                } else {
                    []
                }
                result[group.name] = ExternalControllerProxyInfo(
                    name: group.name,
                    type: Self.clashGroupType(for: group.strategy),
                    now: selected,
                    all: members,
                    history: history,
                    udp: true
                )
            }

            return result
        }
    }

    func selectProxy(group: String, name: String) async throws {
        let tunnelRef: TunnelManager? = await MainActor.run { tunnel }
        guard let tunnel = tunnelRef else {
            throw ExternalControllerRouteError.internalError("Tunnel unavailable")
        }

        let isValidTarget: Bool = await MainActor.run {
            let groupMatches = (tunnel.activeProfileSummary?.proxyGroups ?? [])
                + (tunnel.globalProxyGroup.map { [$0] } ?? [])
            guard let targetGroup = groupMatches.first(where: { $0.name == group }) else {
                return false
            }
            let members = tunnel.proxySelections[group]?.members ?? targetGroup.members
            return members.contains(name)
        }
        guard isValidTarget else {
            throw ExternalControllerRouteError.notFound("Proxy group or member not found")
        }
        await tunnel.selectProxy(group: group, member: name)
    }

    func measureProxyDelay(name: String, url: String, timeoutMs: Int) async throws -> UInt32 {
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsedURL = URL(string: trimmedURL),
              let scheme = parsedURL.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = parsedURL.host,
              !host.isEmpty else {
            throw ExternalControllerRouteError.badRequest("Invalid delay test URL")
        }
        let clampedTimeoutMs = UInt32(min(max(timeoutMs, 100), 30_000))

        let tunnelRef: TunnelManager? = await MainActor.run { tunnel }
        guard let tunnel = tunnelRef else {
            throw ExternalControllerRouteError.internalError("Tunnel unavailable")
        }

        let target: (group: String, member: String)? = await MainActor.run {
            let snapshots = tunnel.latencyGroupsSnapshot()
            if let containing = snapshots.first(where: { $0.members.contains(name) }) {
                return (containing.name, name)
            }
            if let group = snapshots.first(where: { $0.name == name }) {
                let selected = tunnel.proxySelections[group.name]?.selectedMember
                    ?? tunnel.automaticGroupLeaves[group.name]
                    ?? group.members.first
                if let selected {
                    return (group.name, selected)
                }
            }
            return nil
        }

        guard let target else {
            throw ExternalControllerRouteError.notFound("Proxy not found: \(name)")
        }

        await tunnel.testSingleProxyLatency(
            group: target.group,
            member: target.member,
            url: trimmedURL,
            timeoutMilliseconds: clampedTimeoutMs
        )

        let measured: UInt32? = await MainActor.run {
            tunnel.proxyLatencies[target.group]?.resultsByMember[target.member]?.delayMilliseconds
        }
        guard let measured else {
            throw ExternalControllerRouteError.gatewayTimeout("Delay measurement timed out")
        }
        return measured
    }

    func controllerRules() async -> [ExternalControllerRuleInfo] {
        await MainActor.run {
            guard let summary = tunnel?.activeProfileSummary else { return [] }
            return summary.allRules.map { rule in
                ExternalControllerRuleInfo(
                    type: rule.kind,
                    payload: rule.criteria ?? "",
                    proxy: rule.target
                )
            }
        }
    }

    func controllerConnectionsSnapshot() async -> ExternalControllerConnectionsPayload {
        let snapshot: NetworkTelemetrySnapshot? = await MainActor.run {
            tunnel?.telemetryViewModel.snapshot
        }
        guard let snapshot else {
            return ExternalControllerConnectionsPayload(
                downloadTotal: 0,
                uploadTotal: 0,
                connections: [],
                memory: 0
            )
        }

        var indexed: [String: ConnectionTelemetry] = [:]
        indexed.reserveCapacity(snapshot.connections.count)
        let mapped = snapshot.connections.enumerated().map { idx, conn -> ExternalControllerConnectionInfo in
            let id = Self.connectionIdentifier(for: conn, disambiguator: idx)
            indexed[id] = conn
            let chains = conn.proxyChain
                .components(separatedBy: " → ")
                .filter { !$0.isEmpty }
            let startDate = Date(timeIntervalSince1970: Double(conn.startedAtUnixMilliseconds) / 1000.0)
            let isIP = conn.destination.contains(":") || conn.destination.split(separator: ".").allSatisfy { Int($0) != nil }
            return ExternalControllerConnectionInfo(
                id: id,
                metadata: ExternalControllerConnectionMetadata(
                    network: conn.transport == .udp ? "udp" : "tcp",
                    type: conn.transport == .udp ? "UDP" : "TCP",
                    sourceIP: "127.0.0.1",
                    destinationIP: isIP ? conn.destination : "",
                    sourcePort: "0",
                    destinationPort: String(conn.destinationPort),
                    host: isIP ? "" : conn.destination,
                    dnsMode: "normal",
                    processPath: conn.sourceAppPath.isEmpty ? conn.sourceAppIdentifier : conn.sourceAppPath
                ),
                upload: conn.uploadTotal,
                download: conn.downloadTotal,
                start: startDate.ISO8601Format(),
                chains: chains.isEmpty ? [conn.proxyChain] : chains,
                rule: conn.rule,
                rulePayload: conn.rulePayload
            )
        }

        connectionLock.withLock {
            connectionsByID = indexed
        }

        return ExternalControllerConnectionsPayload(
            downloadTotal: snapshot.downloadTotal,
            uploadTotal: snapshot.uploadTotal,
            connections: mapped,
            memory: snapshot.memoryBytes
        )
    }

    func closeConnection(id: String) async throws {
        let row = connectionLock.withLock { connectionsByID[id] }
        let tunnelRef: TunnelManager? = await MainActor.run { tunnel }
        guard let tunnel = tunnelRef else { return }
        if let row {
            _ = await tunnel.closeConnections(ConnectionCloseRequest(row: row))
        } else {
            throw ExternalControllerRouteError.notFound("Connection not found")
        }
    }

    func closeAllConnections() async throws {
        let tunnelRef: TunnelManager? = await MainActor.run { tunnel }
        guard let tunnel = tunnelRef else { return }
        _ = await tunnel.closeConnections(.all)
    }

    func controllerTrafficSample() async -> ExternalControllerTrafficSample {
        await MainActor.run {
            guard let snap = tunnel?.telemetryViewModel.snapshot else {
                return ExternalControllerTrafficSample(up: 0, down: 0)
            }
            return ExternalControllerTrafficSample(
                up: snap.uploadBytesPerSecond,
                down: snap.downloadBytesPerSecond
            )
        }
    }

    func controllerMemorySample() async -> ExternalControllerMemorySample {
        await MainActor.run {
            guard let snap = tunnel?.telemetryViewModel.snapshot else {
                return ExternalControllerMemorySample(inuse: 0, oslimit: 0)
            }
            return ExternalControllerMemorySample(inuse: snap.memoryBytes, oslimit: 0)
        }
    }

    func controllerProxyProviders() async -> [String: ExternalControllerProxyProviderInfo] {
        let proxiesMap = await controllerProxies()
        return await MainActor.run {
            let leafProxies = proxiesMap.values
                .filter { $0.all == nil && $0.name != "DIRECT" && $0.name != "REJECT" }
                .sorted { $0.name < $1.name }
            var providers: [String: ExternalControllerProxyProviderInfo] = [:]
            if !leafProxies.isEmpty {
                providers["default"] = ExternalControllerProxyProviderInfo(
                    name: "default",
                    type: "Proxy",
                    vehicleType: "Compatible",
                    proxies: leafProxies,
                    updatedAt: Date.now.ISO8601Format()
                )
            }
            if let tunnel {
                for managed in tunnel.profiles where managed.profile.subscription != nil {
                    let subUpdated = managed.profile.subscription?.lastUpdatedAt?.ISO8601Format() ?? managed.updatedAt.ISO8601Format()
                    providers[managed.profile.name] = ExternalControllerProxyProviderInfo(
                        name: managed.profile.name,
                        type: "Proxy",
                        vehicleType: "HTTP",
                        proxies: managed.id == tunnel.activeProfileID ? leafProxies : [],
                        updatedAt: subUpdated
                    )
                }
            }
            return providers
        }
    }

    func refreshProxyProvider(name: String) async throws {
        let target: (TunnelManager, UUID)? = await MainActor.run {
            guard let tunnel else { return nil }
            if name == "default", let activeID = tunnel.activeProfileID, tunnel.activeProfile?.subscription != nil {
                return (tunnel, activeID)
            }
            if let matched = tunnel.profiles.first(where: { $0.profile.name == name && $0.profile.subscription != nil }) {
                return (tunnel, matched.id)
            }
            return nil
        }
        guard let (tunnel, profileID) = target else {
            throw ExternalControllerRouteError.notFound("Proxy provider not found: \(name)")
        }
        await tunnel.refreshSubscription(id: profileID, isAutomatic: false)
    }

    func controllerRuleProviders() async -> [String: ExternalControllerRuleProviderInfo] {
        await MainActor.run {
            guard let tunnel else { return [:] }
            var result: [String: ExternalControllerRuleProviderInfo] = [:]
            for provider in tunnel.customRuleProviders {
                result[provider.name] = ExternalControllerRuleProviderInfo(
                    name: provider.name,
                    type: "Rule",
                    vehicleType: "HTTP",
                    behavior: provider.behavior.rawValue,
                    ruleCount: provider.ruleCount,
                    updatedAt: provider.lastUpdatedAt?.ISO8601Format() ?? ""
                )
            }
            return result
        }
    }

    func refreshRuleProvider(name: String) async throws {
        let target: (TunnelManager, UUID)? = await MainActor.run {
            guard let tunnel,
                  let provider = tunnel.customRuleProviders.first(where: { $0.name == name }) else {
                return nil
            }
            return (tunnel, provider.id)
        }
        guard let (tunnel, providerID) = target else {
            throw ExternalControllerRouteError.notFound("Rule provider not found: \(name)")
        }
        await tunnel.refreshCustomRuleProvider(id: providerID)
    }

    private static let dnsQueryQueue = DispatchQueue(
        label: "com.aetherroute.desktop.external-controller-dns",
        qos: .userInitiated,
        attributes: .concurrent
    )

    func measureGroupDelay(name: String, url: String, timeoutMs: Int) async throws -> [String: UInt32] {
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsedURL = URL(string: trimmedURL),
              let scheme = parsedURL.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = parsedURL.host,
              !host.isEmpty else {
            throw ExternalControllerRouteError.badRequest("Invalid delay test URL")
        }
        let clampedTimeoutMs = UInt32(min(max(timeoutMs, 100), 30_000))

        let tunnelRef: TunnelManager? = await MainActor.run { tunnel }
        guard let tunnel = tunnelRef else {
            throw ExternalControllerRouteError.internalError("Tunnel unavailable")
        }
        let exists: Bool = await MainActor.run {
            tunnel.latencyGroupsSnapshot().contains(where: { $0.name == name })
        }
        guard exists else {
            throw ExternalControllerRouteError.notFound("Proxy group not found: \(name)")
        }
        await tunnel.testProxyLatency(
            group: name,
            url: trimmedURL,
            timeoutMilliseconds: clampedTimeoutMs
        )
        return await MainActor.run {
            var delays: [String: UInt32] = [:]
            if let state = tunnel.proxyLatencies[name] {
                for entry in state.results {
                    if let ms = entry.delayMilliseconds {
                        delays[entry.member] = ms
                    }
                }
            }
            return delays
        }
    }

    func flushFakeIPCache() async throws {
        try await flushDNSCache()
    }

    func flushDNSCache() async throws {
        let tunnelRef: TunnelManager? = await MainActor.run { tunnel }
        guard let tunnel = tunnelRef else { return }
        await tunnel.clearDNSCache()
    }

    func queryDNS(name: String, type: String) async throws -> ExternalControllerDNSQueryPayload {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ExternalControllerRouteError.badRequest("Domain name is required")
        }
        let upperType = type.uppercased()
        let addresses: [String] = await withCheckedContinuation { continuation in
            final class OneShotResume: @unchecked Sendable {
                private let lock = NSLock()
                private var continuation: CheckedContinuation<[String], Never>?
                init(_ continuation: CheckedContinuation<[String], Never>) {
                    self.continuation = continuation
                }
                func resume(returning value: [String]) {
                    let cont: CheckedContinuation<[String], Never>? = lock.withLock {
                        let current = continuation
                        continuation = nil
                        return current
                    }
                    cont?.resume(returning: value)
                }
            }
            let gate = OneShotResume(continuation)
            Self.dnsQueryQueue.asyncAfter(deadline: .now() + .seconds(5)) {
                gate.resume(returning: [])
            }
            Self.dnsQueryQueue.async {
                var hints = addrinfo()
                hints.ai_socktype = SOCK_STREAM
                if upperType == "A" {
                    hints.ai_family = AF_INET
                } else if upperType == "AAAA" {
                    hints.ai_family = AF_INET6
                } else {
                    hints.ai_family = AF_UNSPEC
                }
                var resultPtr: UnsafeMutablePointer<addrinfo>?
                let status = Darwin.getaddrinfo(trimmed, nil, &hints, &resultPtr)
                var found: [String] = []
                if status == 0, let first = resultPtr {
                    defer { Darwin.freeaddrinfo(first) }
                    var seen = Set<String>()
                    var cursor: UnsafeMutablePointer<addrinfo>? = first
                    while let current = cursor {
                        defer { cursor = current.pointee.ai_next }
                        guard let addr = current.pointee.ai_addr else { continue }
                        var hostBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        if Darwin.getnameinfo(addr, current.pointee.ai_addrlen, &hostBuf, socklen_t(hostBuf.count), nil, 0, NI_NUMERICHOST) == 0 {
                            let ip = String(decoding: hostBuf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                            if !ip.isEmpty, seen.insert(ip).inserted {
                                found.append(ip)
                            }
                        }
                    }
                }
                gate.resume(returning: found)
            }
        }
        let answers = addresses.map { ip in
            ExternalControllerDNSAnswer(
                name: trimmed,
                type: ip.contains(":") ? "AAAA" : "A",
                ttl: 60,
                data: ip
            )
        }
        return ExternalControllerDNSQueryPayload(
            status: answers.isEmpty ? 3 : 0,
            question: [.init(name: trimmed, type: upperType)],
            answer: answers
        )
    }

    func controllerEngineStatus() async -> ExternalControllerEnginePayload {
        await MainActor.run {
            guard let tunnel else {
                return ExternalControllerEnginePayload(engine: "transparent", connected: false, systemProxyActive: false)
            }
            return ExternalControllerEnginePayload(
                engine: tunnel.networkEngineMode.rawValue,
                connected: tunnel.isConnected,
                systemProxyActive: tunnel.isSystemProxyActive
            )
        }
    }

    func setControllerEngine(_ mode: String) async throws {
        let lower = mode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parsed: NetworkEngineMode
        if let direct = NetworkEngineMode(rawValue: mode) ?? NetworkEngineMode(rawValue: lower) {
            parsed = direct
        } else {
            throw ExternalControllerRouteError.badRequest("Unsupported engine mode: \(mode)")
        }
        let tunnelRef: TunnelManager? = await MainActor.run { tunnel }
        guard let tunnel = tunnelRef else {
            throw ExternalControllerRouteError.internalError("Tunnel unavailable")
        }
        await tunnel.setNetworkEngineMode(parsed)
    }

    func controllerProfiles() async -> [ExternalControllerProfileInfo] {
        await MainActor.run {
            guard let tunnel else { return [] }
            return tunnel.profiles.map { managed in
                let isActive = managed.id == tunnel.activeProfileID
                let summary = isActive ? tunnel.activeProfileSummary : nil
                return ExternalControllerProfileInfo(
                    id: managed.id.uuidString,
                    name: managed.profile.name,
                    isActive: isActive,
                    nodeCount: summary?.proxyCount ?? 0,
                    ruleCount: summary?.ruleCount ?? 0
                )
            }
        }
    }

    func activateControllerProfile(idOrName: String) async throws {
        let target: (TunnelManager, UUID)? = await MainActor.run {
            guard let tunnel else { return nil }
            if let uuid = UUID(uuidString: idOrName),
               tunnel.profiles.contains(where: { $0.id == uuid }) {
                return (tunnel, uuid)
            }
            if let matched = tunnel.profiles.first(where: { $0.profile.name.caseInsensitiveCompare(idOrName) == .orderedSame }) {
                return (tunnel, matched.id)
            }
            return nil
        }
        guard let (tunnel, profileID) = target else {
            throw ExternalControllerRouteError.notFound("Profile not found: \(idOrName)")
        }
        await tunnel.activateProfile(id: profileID)
    }

    func testRuleMatch(_ request: ExternalControllerRuleTestRequest) async throws -> ExternalControllerRuleTestResponse {
        await MainActor.run {
            guard let tunnel else {
                return ExternalControllerRuleTestResponse(matchedRule: "UNAVAILABLE", target: "DIRECT", finalNode: "DIRECT")
            }
            let traceReq = RouteTraceRequest(
                host: request.host ?? "",
                ip: request.ip ?? "",
                port: request.port ?? 443,
                network: (request.network?.lowercased() == "udp") ? .udp : .tcp,
                processPath: request.processPath ?? ""
            )
            let result = RouteSimulationInspector.evaluate(
                request: traceReq,
                routingMode: tunnel.effectiveRoutingMode,
                profileYAML: tunnel.activeProfile?.yaml,
                summary: tunnel.activeProfileSummary,
                proxySelections: tunnel.proxySelections.compactMapValues(\.selectedMember),
                customRules: tunnel.customRules,
                source: .staticFallback
            )
            let matchedText: String
            if let criteria = result.matchedRuleCriteria, !criteria.isEmpty {
                matchedText = "\(result.matchedRuleKind),\(criteria)"
            } else {
                matchedText = result.matchedRuleKind
            }
            return ExternalControllerRuleTestResponse(
                matchedRule: matchedText,
                target: result.targetOutbound,
                finalNode: result.outboundChain.last ?? result.targetOutbound
            )
        }
    }

    func controllerRecentLogs() async -> [ExternalControllerLogSample] {
        let raw = DiagnosticLogCenter.current.recentLog(maximumBytes: 16_384)
        guard !raw.isEmpty else { return [] }
        let lines = raw
            .split(separator: "\n", omittingEmptySubsequences: true)
            .suffix(64)
            .map(String.init)
        return logSequencerLock.withLock {
            logSequencer.ingest(lines: lines)
        }
    }

    private static func connectionIdentifier(for conn: ConnectionTelemetry, disambiguator: Int) -> String {
        let raw = "\(conn.transport.rawValue)-\(conn.destination)-\(conn.destinationPort)-\(conn.startedAtUnixMilliseconds)-\(disambiguator)"
        return Data(raw.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func clashGroupType(for strategy: String) -> String {
        switch strategy.lowercased() {
        case "select", "selector": return "Selector"
        case "url-test", "urltest": return "URLTest"
        case "fallback": return "Fallback"
        case "load-balance", "loadbalance": return "LoadBalance"
        default: return strategy.capitalized
        }
    }

    private static func clashProxyType(for protocolName: String) -> String {
        switch protocolName.lowercased() {
        case "ss", "shadowsocks": return "Shadowsocks"
        case "ssr": return "ShadowsocksR"
        case "vmess": return "Vmess"
        case "vless": return "Vless"
        case "trojan": return "Trojan"
        case "hysteria2", "hy2": return "Hysteria2"
        case "tuic": return "Tuic"
        case "wireguard", "wg": return "WireGuard"
        case "ssh": return "SSH"
        case "socks5", "socks": return "Socks5"
        case "http": return "Http"
        default: return protocolName.capitalized
        }
    }
}
