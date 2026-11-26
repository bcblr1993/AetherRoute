import Foundation
import XCTest
@testable import AetherRouteKit

final class Wave1KitFixesTests: XCTestCase {
    // MARK: - Task 1: P0 DNS Lookup Accuracy

    func testDNSLookupInspectorResolutionSourceDistinguishesTunnelFromSystemAndOverrides() {
        let yaml = """
        dns:
          enable: true
          enhanced-mode: fake-ip
          respect-rules: true
          nameserver:
            - 223.5.5.5
        proxies:
          - {name: Edge-HK, type: ss, server: 1.1.1.1, port: 443, cipher: aes-128-gcm, password: secret}
        proxy-groups:
          - {name: Proxy, type: select, proxies: [Edge-HK]}
        rules:
          - DOMAIN-SUFFIX,example.com,Proxy
          - MATCH,DIRECT
        """
        let summary = ProfileConfigurationInspector.inspect(yaml: yaml)
        let customHosts = [
            CustomHostMapping(domain: "override.internal", ip: "10.20.30.40", isEnabled: true),
        ]

        // 1. Custom host override always wins regardless of tunnel state or engine mode
        let hostOverrideDisconnected = DNSLookupInspector.evaluate(
            query: "override.internal",
            summary: summary,
            customHosts: customHosts,
            isTunnelConnected: false,
            engineMode: .transparent
        )
        XCTAssertEqual(hostOverrideDisconnected?.matchedCustomHostIP, "10.20.30.40")
        XCTAssertEqual(hostOverrideDisconnected?.resolutionSource, .customHostOverride)
        XCTAssertEqual(hostOverrideDisconnected?.effectiveMode, .fakeIP)

        let hostOverrideConnected = DNSLookupInspector.evaluate(
            query: "override.internal",
            summary: summary,
            customHosts: customHosts,
            isTunnelConnected: true,
            engineMode: .tun
        )
        XCTAssertEqual(hostOverrideConnected?.resolutionSource, .customHostOverride)

        // 2. Disconnected -> systemResolverWhileDisconnected (static effectiveMode & route match stay intact)
        let disconnectedReport = DNSLookupInspector.evaluate(
            query: "api.example.com",
            summary: summary,
            customHosts: customHosts,
            resolvedAddresses: ["93.184.216.34"],
            latencyMilliseconds: 14,
            isTunnelConnected: false,
            engineMode: .tun
        )
        XCTAssertEqual(disconnectedReport?.resolutionSource, .systemResolverWhileDisconnected)
        XCTAssertEqual(disconnectedReport?.effectiveMode, .fakeIP)
        XCTAssertEqual(disconnectedReport?.matchedRouteTarget, "Proxy")
        XCTAssertEqual(disconnectedReport?.matchedRuleSummary, "DOMAIN-SUFFIX example.com")
        XCTAssertEqual(disconnectedReport?.resolvedAddresses, ["93.184.216.34"])

        // 3. Connected in transparent proxy -> systemResolverInTransparentProxy
        let transparentReport = DNSLookupInspector.evaluate(
            query: "api.example.com",
            summary: summary,
            customHosts: customHosts,
            resolvedAddresses: ["93.184.216.34"],
            isTunnelConnected: true,
            engineMode: .transparent
        )
        XCTAssertEqual(transparentReport?.resolutionSource, .systemResolverInTransparentProxy)
        XCTAssertEqual(transparentReport?.matchedRouteTarget, "Proxy")

        // 4. Connected in TUN (or nil engine mode) -> tunnelResolver
        let tunReport = DNSLookupInspector.evaluate(
            query: "api.example.com",
            summary: summary,
            customHosts: customHosts,
            resolvedAddresses: ["198.18.0.15"],
            isTunnelConnected: true,
            engineMode: .tun
        )
        XCTAssertEqual(tunReport?.resolutionSource, .tunnelResolver)
        XCTAssertEqual(tunReport?.containsFakeIPAddress, true)

        let connectedDefaultEngineReport = DNSLookupInspector.evaluate(
            query: "api.example.com",
            summary: summary,
            resolvedAddresses: ["198.18.0.16"],
            isTunnelConnected: true
        )
        XCTAssertEqual(connectedDefaultEngineReport?.resolutionSource, .tunnelResolver)
    }

    // MARK: - Task 2: P0 DNS Recent Query Truthfulness

    func testIngestConnectionsReportsTruthfulResolvedValueAndUpstreamLabel() throws {
        var store = DNSRecentQueryStore()

        // 1. Proxied non-direct domain must NOT leak proxyChain into resolvedValue
        let proxiedDomain = ConnectionTelemetry(
            transport: .tcp,
            destination: "claude.ai",
            destinationPort: 443,
            uploadTotal: 128,
            downloadTotal: 512,
            startedAtUnixMilliseconds: 1_700_000_001_000,
            rule: "DOMAIN-SUFFIX",
            rulePayload: "claude.ai",
            proxyChain: "Proxy → HK",
            dnsDurationMilliseconds: 3,
            connectDurationMilliseconds: 20
        )

        // 2. Fake-IP in rulePayload
        let fakeIPConn = ConnectionTelemetry(
            transport: .tcp,
            destination: "openai.com",
            destinationPort: 443,
            uploadTotal: 128,
            downloadTotal: 512,
            startedAtUnixMilliseconds: 1_700_000_002_000,
            rule: "DOMAIN",
            rulePayload: "198.18.0.42",
            proxyChain: "Proxy → US",
            dnsDurationMilliseconds: 1,
            connectDurationMilliseconds: 18
        )

        // 3. Rejected flows (REJECT and REJECT-DROP)
        let rejectConn = ConnectionTelemetry(
            transport: .tcp,
            destination: "ads.example.com",
            destinationPort: 443,
            uploadTotal: 0,
            downloadTotal: 0,
            startedAtUnixMilliseconds: 1_700_000_003_000,
            rule: "DOMAIN-SUFFIX",
            rulePayload: "ads.example.com",
            proxyChain: "REJECT",
            dnsDurationMilliseconds: 0,
            connectDurationMilliseconds: 0
        )
        let rejectDropConn = ConnectionTelemetry(
            transport: .udp,
            destination: "tracker.example.com",
            destinationPort: 443,
            uploadTotal: 0,
            downloadTotal: 0,
            startedAtUnixMilliseconds: 1_700_000_004_000,
            rule: "DOMAIN-SUFFIX",
            rulePayload: "tracker.example.com",
            proxyChain: "REJECT-DROP",
            dnsDurationMilliseconds: 0,
            connectDurationMilliseconds: 0
        )

        // 4. Literal IPv4 and IPv6 destinations
        let literalIPv4Conn = ConnectionTelemetry(
            transport: .tcp,
            destination: "93.184.216.34",
            destinationPort: 443,
            uploadTotal: 64,
            downloadTotal: 128,
            startedAtUnixMilliseconds: 1_700_000_005_000,
            rule: "IP-CIDR",
            rulePayload: "93.184.216.0/24",
            proxyChain: "DIRECT",
            dnsDurationMilliseconds: 0,
            connectDurationMilliseconds: 10
        )
        let literalIPv6PayloadConn = ConnectionTelemetry(
            transport: .tcp,
            destination: "edge.example.net",
            destinationPort: 443,
            uploadTotal: 64,
            downloadTotal: 128,
            startedAtUnixMilliseconds: 1_700_000_006_000,
            rule: "DST-IP",
            rulePayload: "2606:4700:4700::1111",
            proxyChain: "Proxy → SG",
            dnsDurationMilliseconds: 4,
            connectDurationMilliseconds: 15
        )

        // 5. Direct domain with active TUN runtimePolicy
        let directTUNConn = ConnectionTelemetry(
            transport: .tcp,
            destination: "apple.com",
            destinationPort: 443,
            uploadTotal: 128,
            downloadTotal: 256,
            startedAtUnixMilliseconds: 1_700_000_007_000,
            rule: "DOMAIN-SUFFIX",
            rulePayload: "apple.com",
            proxyChain: "DIRECT",
            dnsDurationMilliseconds: 6,
            connectDurationMilliseconds: 12
        )

        store.ingestConnections(
            [
                proxiedDomain,
                fakeIPConn,
                rejectConn,
                rejectDropConn,
                literalIPv4Conn,
                literalIPv6PayloadConn,
                directTUNConn,
            ],
            runtimePolicy: DNSRuntimePolicy(resolutionMode: .normal),
            engineMode: .tun
        )

        let byDomain = Dictionary(uniqueKeysWithValues: store.entries.map { ($0.domain, $0) })

        let proxiedRecord = try XCTUnwrap(byDomain["claude.ai"])
        XCTAssertEqual(proxiedRecord.resolvedValue, "Remote Resolved")
        XCTAssertNotEqual(proxiedRecord.resolvedValue, "Proxy → HK")
        XCTAssertEqual(proxiedRecord.matchedRouteTarget, "Proxy → HK")
        XCTAssertEqual(proxiedRecord.matchedRuleSummary, "DOMAIN-SUFFIX claude.ai")
        XCTAssertEqual(proxiedRecord.upstreamLabel, "Proxy Remote DNS")

        let fakeIPRecord = try XCTUnwrap(byDomain["openai.com"])
        XCTAssertEqual(fakeIPRecord.resolvedValue, "198.18.0.42")
        XCTAssertEqual(fakeIPRecord.kind, .fakeIP)
        XCTAssertEqual(fakeIPRecord.upstreamLabel, "Fake-IP")

        let rejectRecord = try XCTUnwrap(byDomain["ads.example.com"])
        XCTAssertEqual(rejectRecord.resolvedValue, "REJECT")
        XCTAssertEqual(rejectRecord.kind, .rejected)
        XCTAssertEqual(rejectRecord.upstreamLabel, "Rule Policy")

        let rejectDropRecord = try XCTUnwrap(byDomain["tracker.example.com"])
        XCTAssertEqual(rejectDropRecord.resolvedValue, "REJECT-DROP")
        XCTAssertEqual(rejectDropRecord.kind, .rejected)
        XCTAssertEqual(rejectDropRecord.upstreamLabel, "Rule Policy")

        let ipv4Record = try XCTUnwrap(byDomain["93.184.216.34"])
        XCTAssertEqual(ipv4Record.resolvedValue, "93.184.216.34")

        let ipv6PayloadRecord = try XCTUnwrap(byDomain["edge.example.net"])
        XCTAssertEqual(ipv6PayloadRecord.resolvedValue, "2606:4700:4700::1111")

        let directTUNRecord = try XCTUnwrap(byDomain["apple.com"])
        XCTAssertEqual(directTUNRecord.resolvedValue, "DIRECT")
        XCTAssertEqual(directTUNRecord.kind, .direct)
        XCTAssertEqual(directTUNRecord.upstreamLabel, "Tunnel DNS")

        // 6. Direct domain without runtimePolicy or in transparent proxy -> System DNS
        var systemStore = DNSRecentQueryStore()
        systemStore.ingestConnections(
            [directTUNConn],
            runtimePolicy: nil
        )
        XCTAssertEqual(systemStore.entries.first?.upstreamLabel, "System DNS")

        var transparentStore = DNSRecentQueryStore()
        transparentStore.ingestConnections(
            [directTUNConn],
            runtimePolicy: DNSRuntimePolicy(resolutionMode: .normal),
            engineMode: .transparent
        )
        XCTAssertEqual(transparentStore.entries.first?.upstreamLabel, "System DNS")
    }

    // MARK: - Task 3: VMess URI Export Fix

    func testVMessURIExportPreservesAlterIdSniAlpnFingerprintAndAllowInsecure() throws {
        let node = AetherNode(
            name: "HK-VMess-Full",
            protocolID: .vmess,
            server: "vmess-full.example.com",
            port: 8443,
            uuid: "b831381d-6324-4d53-ad4f-8cda48b30811",
            cipher: "aes-128-gcm",
            alterID: 16,
            tls: AetherNodeTLS(
                enabled: true,
                serverName: "sni.vmess-full.example.com",
                skipCertificateVerification: true,
                clientFingerprint: "firefox"
            ),
            transport: AetherNodeTransportOptions(
                kind: .webSocket,
                path: "/ws-v2",
                host: "cdn.vmess-full.example.com"
            ),
            alpn: ["h2", "http/1.1"]
        )

        let uri = try AetherNodeURIParser.format(node)
        XCTAssertTrue(uri.hasPrefix("vmess://"))

        let encoded = String(uri.dropFirst("vmess://".count))
        let jsonData = try XCTUnwrap(Data(base64Encoded: encoded))
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: jsonData) as? [String: String]
        )

        XCTAssertEqual(json["aid"], "16")
        XCTAssertEqual(json["sni"], "sni.vmess-full.example.com")
        XCTAssertEqual(json["alpn"], "h2,http/1.1")
        XCTAssertEqual(json["fp"], "firefox")
        XCTAssertEqual(json["allowInsecure"], "1")

        // Round-trip parse preserves all exported attributes
        let reparsed = try AetherNodeURIParser.parse(uri)
        XCTAssertEqual(reparsed.alterID, 16)
        XCTAssertEqual(reparsed.tls.serverName, "sni.vmess-full.example.com")
        XCTAssertEqual(reparsed.alpn, ["h2", "http/1.1"])
        XCTAssertEqual(reparsed.tls.clientFingerprint, "firefox")
        XCTAssertTrue(reparsed.tls.skipCertificateVerification)

        // Secure node exports allowInsecure = "0"
        var secureNode = node
        secureNode.tls.skipCertificateVerification = false
        let secureURI = try AetherNodeURIParser.format(secureNode)
        let secureData = try XCTUnwrap(Data(base64Encoded: String(secureURI.dropFirst(8))))
        let secureJSON = try XCTUnwrap(
            JSONSerialization.jsonObject(with: secureData) as? [String: String]
        )
        XCTAssertEqual(secureJSON["allowInsecure"], "0")
        let reparsedSecure = try AetherNodeURIParser.parse(secureURI)
        XCTAssertFalse(reparsedSecure.tls.skipCertificateVerification)

        // Backward compatibility: legacy vmess JSON without fp/alpn/allowInsecure still parses cleanly
        let legacyJSON = #"{"v":"2","ps":"Legacy","add":"legacy.example","port":"443","id":"b831381d-6324-4d53-ad4f-8cda48b30811","aid":"0","scy":"auto","net":"tcp","type":"none","tls":"tls","sni":"legacy.example"}"#
        let legacyURI = "vmess://\(Data(legacyJSON.utf8).base64EncodedString())"
        let legacyNode = try AetherNodeURIParser.parse(legacyURI)
        XCTAssertEqual(legacyNode.alterID, 0)
        XCTAssertEqual(legacyNode.alpn, [])
        XCTAssertFalse(legacyNode.tls.skipCertificateVerification)
        XCTAssertEqual(legacyNode.tls.clientFingerprint, "chrome")
    }

    // MARK: - Task 4: LAN Virtual NIC Filter

    func testLANAddressResolverFiltersVMenetAndFethVirtualInterfaces() {
        XCTAssertTrue(LANAddressResolver.isIgnoredInterface("vmenet0"))
        XCTAssertTrue(LANAddressResolver.isIgnoredInterface("vmenet12"))
        XCTAssertTrue(LANAddressResolver.isIgnoredInterface("feth0"))
        XCTAssertTrue(LANAddressResolver.isIgnoredInterface("feth5001"))

        // Existing virtual exclusions remain active
        XCTAssertTrue(LANAddressResolver.isIgnoredInterface("lo0"))
        XCTAssertTrue(LANAddressResolver.isIgnoredInterface("utun4"))
        XCTAssertTrue(LANAddressResolver.isIgnoredInterface("awdl0"))
        XCTAssertTrue(LANAddressResolver.isIgnoredInterface("llw0"))
        XCTAssertTrue(LANAddressResolver.isIgnoredInterface("bridge100"))

        // Physical interfaces are not filtered
        XCTAssertFalse(LANAddressResolver.isIgnoredInterface("en0"))
        XCTAssertFalse(LANAddressResolver.isIgnoredInterface("en1"))

        for iface in LANAddressResolver.allActiveIPv4Addresses() {
            XCTAssertFalse(iface.interfaceName.hasPrefix("vmenet"))
            XCTAssertFalse(iface.interfaceName.hasPrefix("feth"))
        }
    }

    // MARK: - Task 5: Quick Copy Presets

    func testTerminalProxyEnvGeneratorQuickCopyPresets() throws {
        let curlHTTP = try XCTUnwrap(
            TerminalProxyEnvGenerator.curlCommand(httpPort: 7890, socksPort: 7891)
        )
        XCTAssertTrue(curlHTTP.contains("127.0.0.1:7890"))
        XCTAssertTrue(curlHTTP.contains("curl"))

        let curlSOCKSOnly = try XCTUnwrap(
            TerminalProxyEnvGenerator.curlCommand(httpPort: 0, socksPort: 7891)
        )
        XCTAssertTrue(curlSOCKSOnly.contains("socks5h://127.0.0.1:7891"))
        XCTAssertNil(TerminalProxyEnvGenerator.curlCommand(httpPort: 0, socksPort: 0))
        XCTAssertNil(TerminalProxyEnvGenerator.curlCommand(httpPort: -1, socksPort: -1))

        let gitHTTP = try XCTUnwrap(
            TerminalProxyEnvGenerator.gitProxyCommand(httpPort: 17890, socksPort: 17891)
        )
        XCTAssertTrue(gitHTTP.contains("http://127.0.0.1:17890"))
        XCTAssertTrue(gitHTTP.contains("http.proxy"))
        XCTAssertTrue(gitHTTP.contains("https.proxy"))

        let gitSOCKSOnly = try XCTUnwrap(
            TerminalProxyEnvGenerator.gitProxyCommand(httpPort: 0, socksPort: 17891)
        )
        XCTAssertTrue(gitSOCKSOnly.contains("socks5h://127.0.0.1:17891"))
        XCTAssertNil(TerminalProxyEnvGenerator.gitProxyCommand(httpPort: 0, socksPort: 0))

        let sshSOCKS = try XCTUnwrap(
            TerminalProxyEnvGenerator.sshProxyCommand(socksPort: 7891)
        )
        XCTAssertTrue(sshSOCKS.contains("127.0.0.1:7891"))
        XCTAssertTrue(sshSOCKS.contains("ProxyCommand"))
        XCTAssertNil(TerminalProxyEnvGenerator.sshProxyCommand(socksPort: 0))
        XCTAssertNil(TerminalProxyEnvGenerator.sshProxyCommand(socksPort: -5))
    }
}
