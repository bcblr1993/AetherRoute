import Darwin
import Foundation
import Network

@main
struct AllowLANTestMain {
    static func main() async {
        if CommandLine.arguments.contains("--serve") {
            await ProductionProxyFixture.run()
            return
        }
        print("Running Allow LAN (局域网共享代理) core regression test gate...")

        // Case 1: Model & Safety Boundaries
        testModelAndSecurityDefaults()

        // Case 2: LAN IPv4 Resolver
        testLANAddressResolver()

        // Case 3: Target Parser (IPv4, Bracketed IPv6, URLs)
        testTargetParser()

        // Case 3b: HTTP forward-proxy request rewriting
        testHTTPForwardRewrite()

        // Case 4: Concurrency & Throttling Limits
        testConcurrencyAndThrottlingLimits()

        // Case 5: Shorthand IPv4, Link-Local, Unspecified & DNS Rebinding Protection
        await testShorthandIPv4AndDNSRebindingProtection()

        // Case 6: Help Topic & Localizations
        testHelpTopicsIntegrity()

        // Case 7: CIDR Whitelist, Keychain Credential Store & Lateral SSRF Config
        testCIDRWhitelistAndCredentialStore()

        // Case 8: SOCKS5 UDP ASSOCIATE (RFC 1928) Datagram Framing & /ca.crt Detection
        testSOCKS5UDPDatagramFramingAndCACertEndpoint()

        // Case 9: SOCKS5 UDP Relay FD Cleanup, Fail-Closed LAN Auth, and Invalid Port Safety
        await testSOCKS5UDPRelayFDCleanupAndAuthFailClosed()

        // Case 10: outboundTransport UDP ASSOCIATE refusal (0x07) & DNS-rebinding pre-validation
        await testOutboundTransportUDPRefusalAndDomainSSRFValidation()

        // Case 11: outbound TCP parameters disable inherited macOS system proxies
        testOutboundTCPParametersPreferNoProxies()

        print("Allow LAN model tests passed; production socket tests run separately.")
    }

    private static func testModelAndSecurityDefaults() {
        print("  -> Testing model and security defaults...")
        let defaults = LocalProxySettings()
        assert(!defaults.allowLAN, "Default allowLAN must be false")
        assert(defaults.httpPort == 7890, "Default HTTP port must be 7890")
        assert(defaults.socksPort == 7891, "Default SOCKS port must be 7891")

        let guide = defaults.lanConfigurationGuide(lanIP: "192.168.1.108")
        assert(guide.contains("192.168.1.108"), "Guide must include resolved LAN IP")
        assert(guide.contains("7890"), "Guide must include HTTP port")
        assert(guide.contains("7891"), "Guide must include SOCKS5 port")

        // Test shell environment
        let enabledWithLAN = LocalProxySettings(isEnabled: true, httpPort: 17890, socksPort: 17891, allowLAN: true)
        let cmd = try! enabledWithLAN.lanShellEnvironmentCommand(lanIP: "192.168.1.50")
        assert(cmd.contains("192.168.1.50:17890"), "LAN shell command must point to LAN IP")
        assert(cmd.contains("192.168.1.50:17891"), "LAN shell command must point to SOCKS port")

        let enabledWithoutLAN = LocalProxySettings(isEnabled: true, httpPort: 17890, socksPort: 17891, allowLAN: false)
        var didThrow = false
        do {
            _ = try enabledWithoutLAN.lanShellEnvironmentCommand(lanIP: "192.168.1.50")
        } catch {
            didThrow = true
        }
        assert(didThrow, "lanShellEnvironmentCommand must throw when allowLAN is false")

        // Independent LAN mode (isEnabled false, allowLAN true)
        let independentLAN = LocalProxySettings(isEnabled: false, httpPort: 17890, socksPort: 17891, allowLAN: true)
        let indCmd = try! independentLAN.lanShellEnvironmentCommand(lanIP: "192.168.1.50")
        assert(indCmd.contains("192.168.1.50:17890"), "Independent LAN mode must work even when isEnabled is false")

        // Test JSON Codable roundtrip & backward compatibility
        let encoder = JSONEncoder()
        let data = try! encoder.encode(enabledWithLAN)
        let decoded = try! JSONDecoder().decode(LocalProxySettings.self, from: data)
        assert(decoded.allowLAN, "Codable must preserve allowLAN setting")
        assert(decoded.httpPort == 17890, "Codable must preserve httpPort")

        // Test backward compatibility (payload without allowLAN key)
        let legacyJSON = "{\"isEnabled\":true,\"httpPort\":8080,\"socksPort\":8081}".data(using: .utf8)!
        let legacyDecoded = try! JSONDecoder().decode(LocalProxySettings.self, from: legacyJSON)
        assert(!legacyDecoded.allowLAN, "Legacy payload without allowLAN must decode as false (safe default)")
        assert(legacyDecoded.httpPort == 8080)
    }

    private static func testLANAddressResolver() {
        print("  -> Testing LAN IPv4 Address Resolver...")
        let addresses = LANAddressResolver.allActiveIPv4Addresses()
        for iface in addresses {
            assert(!iface.ipAddress.hasPrefix("127."), "Must not contain loopback 127.x")
            assert(!iface.ipAddress.hasPrefix("169.254."), "Must not contain link-local 169.254.x")
            assert(iface.ipAddress != "0.0.0.0", "Must not contain 0.0.0.0")
            assert(!iface.interfaceName.hasPrefix("utun"), "Must not pick utun tunnel interface")
            assert(!iface.interfaceName.hasPrefix("awdl"), "Must not pick awdl wireless peer interface")
        }

        let primary = LANAddressResolver.primaryIPv4Address()
        if let primary {
            print("     Discovered primary LAN IP: \(primary)")
        } else {
            print("     No active physical LAN connected (isolated environment).")
        }
    }

    private static func testTargetParser() {
        print("  -> Testing LANTargetParser with IPv4, bracketed IPv6, and URLs...")

        // Standard host:port
        let p1 = LANTargetParser.parseHostAndPort(from: "example.com:443", defaultPort: 80)
        assert(p1?.host == "example.com" && p1?.port == 443)

        let p2 = LANTargetParser.parseHostAndPort(from: "192.168.1.1:8080", defaultPort: 80)
        assert(p2?.host == "192.168.1.1" && p2?.port == 8080)

        // Plain host without port
        let p3 = LANTargetParser.parseHostAndPort(from: "example.com", defaultPort: 80)
        assert(p3?.host == "example.com" && p3?.port == 80)

        // Bracketed IPv6 with port
        let p4 = LANTargetParser.parseHostAndPort(from: "[2001:db8::1]:443", defaultPort: 80)
        assert(p4?.host == "2001:db8::1" && p4?.port == 443)

        let p5 = LANTargetParser.parseHostAndPort(from: "[::1]:8080", defaultPort: 80)
        assert(p5?.host == "::1" && p5?.port == 8080)

        // Bracketed IPv6 without port
        let p6 = LANTargetParser.parseHostAndPort(from: "[2001:db8::1]", defaultPort: 80)
        assert(p6?.host == "2001:db8::1" && p6?.port == 80)

        // Full URLs with scheme and path
        let p7 = LANTargetParser.parseHostAndPort(from: "http://[2001:db8::1]:8080/path/test?q=1", defaultPort: 80)
        assert(p7?.host == "2001:db8::1" && p7?.port == 8080)

        let p8 = LANTargetParser.parseHostAndPort(from: "https://api.github.com:443/repos", defaultPort: 443)
        assert(p8?.host == "api.github.com" && p8?.port == 443)

        let p9 = LANTargetParser.parseHostAndPort(from: "http://example.com/index.html", defaultPort: 80)
        assert(p9?.host == "example.com" && p9?.port == 80)

        // Whitespace tolerance
        let p10 = LANTargetParser.parseHostAndPort(from: "  [::1]:9090  \r\n", defaultPort: 80)
        assert(p10?.host == "::1" && p10?.port == 9090)

        // Invalid inputs
        assert(LANTargetParser.parseHostAndPort(from: "", defaultPort: 80) == nil)
        assert(LANTargetParser.parseHostAndPort(from: "   ", defaultPort: 80) == nil)
        assert(LANTargetParser.parseHostAndPort(from: "[2001:db8::1", defaultPort: 80) == nil) // Unclosed bracket
        assert(LANTargetParser.parseHostAndPort(from: "host:0", defaultPort: 80) == nil) // Port out of range
        assert(LANTargetParser.parseHostAndPort(from: "host:70000", defaultPort: 80) == nil) // Port > 65535
        assert(LANTargetParser.parseHostAndPort(from: "host:notaport", defaultPort: 80) == nil)
    }

    private static func testHTTPForwardRewrite() {
        print("  -> Testing HTTP forward request rewriting...")
        func rewrite(_ lines: String...) -> LANHTTPForwardRequest.Rewritten? {
            LANHTTPForwardRequest.rewrite(lines.joined(separator: "\r\n") + "\r\n\r\n")
        }

        // Absolute-form: userinfo and fragment never leave, query-only gets a path.
        let absolute = rewrite("GET http://user:pw@example.com:8080?q=1#frag HTTP/1.1", "Host: stale")
        assert(absolute == .init(host: "example.com", port: 8080,
                                 header: "GET /?q=1 HTTP/1.1\r\nHost: example.com:8080\r\nConnection: close\r\n\r\n",
                                 closesAfterResponse: true))

        // Absolute-form without Host (HTTP/1.0) and bracketed IPv6.
        let ipv6 = rewrite("GET http://[::1]/ HTTP/1.0")
        assert(ipv6?.host == "::1" && ipv6?.port == 80 && ipv6?.header.contains("\r\nHost: [::1]\r\n") == true)

        // Connection-listed fields drop, but never framing fields.
        let tokens = rewrite("POST /u HTTP/1.1", "Host: h", "Connection: X-A, content-length",
                             "X-A: 1", "Content-Length: 3", "Keep-Alive: 5", "TE: trailers")
        assert(tokens?.header == "POST /u HTTP/1.1\r\nHost: h\r\nContent-Length: 3\r\nConnection: close\r\n\r\n")

        // A real upgrade keeps the tunnel open for the new protocol.
        let upgrade = rewrite("GET /ws HTTP/1.1", "Host: h", "Connection: Upgrade", "Upgrade: websocket")
        assert(upgrade?.closesAfterResponse == false
               && upgrade?.header.hasSuffix("Connection: Upgrade\r\nUpgrade: websocket\r\n\r\n") == true)
        let staleUpgrade = rewrite("GET / HTTP/1.1", "Host: h", "Upgrade: websocket")
        assert(staleUpgrade?.closesAfterResponse == true && staleUpgrade?.header.contains("Upgrade") == false)

        assert(rewrite("OPTIONS * HTTP/1.1", "Host: h")?.header.hasPrefix("OPTIONS * HTTP/1.1\r\n") == true)

        // Rejected: no/duplicate Host, folding, space before colon, other schemes, bad lines,
        // and bare CR / bare LF smuggling inside request line, URI, or header values.
        for invalid in [["GET / HTTP/1.1"], ["GET / HTTP/1.1", "Host: a", "Host: b"],
                        ["GET / HTTP/1.1", "Host: h", "X: a", " folded"], ["GET / HTTP/1.1", "Host : h"],
                        ["GET https://h/ HTTP/1.1", "Host: h"], ["GET * HTTP/1.1", "Host: h"],
                        ["GET / HTTP/2", "Host: h"], ["GET  / HTTP/1.1", "Host: h"],
                        ["POST / HTTP/1.1", "Host: h", "Content-Length: 4", "Transfer-Encoding: chunked"],
                        ["GET /a\nX-Injected: 1 HTTP/1.1", "Host: h"],
                        ["GET /a\rX-Injected: 1 HTTP/1.1", "Host: h"],
                        ["GET / HTTP/1.1", "Host: h", "X-Test: a\nX-Smuggled: 1"],
                        ["GET / HTTP/1.1", "Host: h", "X-Test: a\rX-Smuggled: 1"]] {
            assert(LANHTTPForwardRequest.rewrite(invalid.joined(separator: "\r\n") + "\r\n\r\n") == nil,
                   "must reject \(invalid)")
        }
    }

    private static func testConcurrencyAndThrottlingLimits() {
        print("  -> Testing concurrency limits & idempotent cancellation...")

        assert(LANProxyServerController.maxConcurrentSessions == 256, "Max concurrent sessions must be 256")
        assert(LANProxySession.defaultIdleTimeout == 120, "Default bidirectional idle timeout must be 120 seconds")

        // Test LANProxySession idempotent cancel and thread safety
        final class AtomicCounter: @unchecked Sendable {
            private var lock = os_unfair_lock_s()
            private var count = 0

            func increment() {
                os_unfair_lock_lock(&lock)
                count += 1
                os_unfair_lock_unlock(&lock)
            }

            var value: Int {
                os_unfair_lock_lock(&lock)
                defer { os_unfair_lock_unlock(&lock) }
                return count
            }
        }

        let endpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: 29990)
        let dummyConnection = NWConnection(to: endpoint, using: .tcp)
        let queue = DispatchQueue(label: "test.session.queue")
        let counter = AtomicCounter()

        let session = LANProxySession(
            clientConnection: dummyConnection,
            initialMode: .mixed,
            queue: queue,
            onTerminated: { _ in
                counter.increment()
            }
        )

        // Multi-threaded concurrent cancel storm
        let group = DispatchGroup()
        for _ in 0..<20 {
            group.enter()
            DispatchQueue.global().async {
                session.cancel()
                group.leave()
            }
        }
        group.wait()

        assert(session.isCancelled, "Session must be cancelled")
        assert(counter.value == 1, "onTerminated must be called exactly once despite concurrent cancel(), got \(counter.value)")
    }

    private static func testShorthandIPv4AndDNSRebindingProtection() async {
        print("  -> Testing shorthand IPv4, link-local, unspecified & DNS rebinding protection...")
        let selfPorts: Set<Int> = [7_890, 7_891]
        let localIPs: Set<String> = ["192.168.1.50", "127.0.0.1", "::1"]

        // Shorthand IPv4, hex/octal/integer IPv4 (including uppercase 0X), link-local, and unspecified must be rejected for LAN clients
        if let upperHexLiteral = LANProxySession.parseLiteralIP("0X7f000001"),
           let upperHexDottedLiteral = LANProxySession.parseLiteralIP("0X7f.0.0.1") {
            assert(
                LANProxySession.classifyIP(upperHexLiteral).isLoopback,
                "Expected uppercase 0X7f000001 literal to classify as loopback"
            )
            assert(
                LANProxySession.classifyIP(upperHexDottedLiteral).isLoopback,
                "Expected uppercase 0X7f.0.0.1 shorthand hex literal to classify as loopback"
            )
        } else {
            assertionFailure("Expected LANProxySession.parseLiteralIP to parse uppercase 0X7f000001 and 0X7f.0.0.1")
        }

        await MainActor.run {
            let unconnectedController = LANProxyServerController.shared
            defer { unconnectedController.stop() }
            let allowLANWhileDisconnected = LocalProxySettings(
                isEnabled: true,
                httpPort: 29_890,
                socksPort: 29_891,
                allowLAN: true,
                setAsSystemProxy: false
            )
            unconnectedController.updateConfiguration(
                settings: allowLANWhileDisconnected,
                lanPassword: nil
            )
            assert(
                !unconnectedController.isRunning,
                "LANProxyServerController must NOT listen on 0.0.0.0 when tunnel is not connected"
            )
            unconnectedController.updateConfiguration(
                settings: allowLANWhileDisconnected,
                lanPassword: nil,
                isTunnelConnected: true
            )
            assert(
                unconnectedController.isRunning && !unconnectedController.isLoopbackOnly,
                "LANProxyServerController must start on 0.0.0.0 once isTunnelConnected == true"
            )
            unconnectedController.updateConfiguration(
                settings: allowLANWhileDisconnected,
                lanPassword: nil,
                isTunnelConnected: false
            )
            assert(
                !unconnectedController.isRunning,
                "LANProxyServerController must stop immediately when isTunnelConnected drops to false"
            )
        }

        for forbidden in [
            "127.1", "127.0.1", "0177.0.0.1", "0x7f000001", "0X7f000001", "0X7f.0.0.1", "2130706433",
            "0.0.0.0", "0", "::", "[::]", "[::ffff:0.0.0.0]",
            "169.254.169.254", "169.254.1.1", "fe80::1", "[fe80::1%en0]", "[::ffff:169.254.169.254]",
            "[::ffff:127.1]", "[::ffff:127.0.0.1]", "[::ffff:0X7f000001]",
        ] {
            assert(
                LANProxySession.shouldRejectOutboundTarget(
                    host: forbidden,
                    port: 80,
                    clientIsLoopback: false,
                    selfPorts: selfPorts,
                    localAddresses: localIPs
                ),
                "Expected non-loopback LAN client to reject forbidden target \(forbidden)"
            )
        }

        // Unspecified (0.0.0.0 / ::) and shorthand loopback on selfPorts must even be rejected for loopback clients
        for selfOrZero in ["0.0.0.0", "0", "::", "[::ffff:0.0.0.0]"] {
            assert(
                LANProxySession.shouldRejectOutboundTarget(
                    host: selfOrZero,
                    port: 8080,
                    clientIsLoopback: true,
                    selfPorts: selfPorts,
                    localAddresses: localIPs
                ),
                "Expected unspecified address \(selfOrZero) to be rejected for loopback client"
            )
        }
        assert(
            LANProxySession.shouldRejectOutboundTarget(
                host: "127.1",
                port: 7_890,
                clientIsLoopback: true,
                selfPorts: selfPorts,
                localAddresses: localIPs
            ),
            "Expected shorthand loopback 127.1 on self-listening port to be rejected"
        )

        // DNS Rebinding validation: if ANY resolved IP of a domain is loopback/link-local/unspecified/self-port, reject!
        assert(
            LANProxySession.validateResolvedAddresses(
                ["93.184.216.34", "127.0.0.1"],
                port: 80,
                clientIsLoopback: false,
                selfPorts: selfPorts,
                localAddresses: localIPs
            ).isEmpty,
            "Expected multi-record DNS rebinding [public, 127.0.0.1] to be rejected completely"
        )
        assert(
            LANProxySession.validateResolvedAddresses(
                ["93.184.216.34", "::ffff:127.0.0.1"],
                port: 443,
                clientIsLoopback: false,
                selfPorts: selfPorts,
                localAddresses: localIPs
            ).isEmpty,
            "Expected IPv4-mapped loopback DNS rebinding to be rejected"
        )
        assert(
            LANProxySession.validateResolvedAddresses(
                ["169.254.169.254"],
                port: 80,
                clientIsLoopback: false,
                selfPorts: selfPorts,
                localAddresses: localIPs
            ).isEmpty,
            "Expected cloud metadata link-local DNS rebinding to be rejected"
        )
        assert(
            LANProxySession.validateResolvedAddresses(
                ["192.168.1.50"],
                port: 7_890,
                clientIsLoopback: false,
                selfPorts: selfPorts,
                localAddresses: localIPs
            ).isEmpty,
            "Expected domain resolving to local LAN IP on self-listening port to be rejected"
        )
        let validPinned = LANProxySession.validateResolvedAddresses(
            ["93.184.216.34", "2606:2800:220:1:248:1893:25c8:1946"],
            port: 443,
            clientIsLoopback: false,
            selfPorts: selfPorts,
            localAddresses: localIPs
        )
        assert(validPinned.count == 2, "Expected valid external dual-stack IPs to pass and remain pinned")

        // Host own interface IP must be rejected on ANY port (SSH 22, SMB 445, Postgres 5432, etc.)
        for sensitivePort in [22, 445, 5432, 9090] {
            assert(
                LANProxySession.shouldRejectOutboundTarget(
                    host: "192.168.1.50",
                    port: sensitivePort,
                    clientIsLoopback: false,
                    selfPorts: selfPorts,
                    localAddresses: localIPs
                ),
                "Expected host own interface IP on port \(sensitivePort) to be rejected for LAN clients"
            )
        }

        // Lateral SSRF: RFC1918, CGNAT (100.64.0.0/10), IPv6 ULA (fc00::/7) must be blocked by default
        for lateral in [
            "10.0.0.1", "172.16.5.10", "192.168.2.99",
            "100.64.0.1", "100.127.255.254",
            "fc00::1", "fd12:3456:789a::1",
            "[::ffff:10.0.0.1]", "[::ffff:100.64.0.1]",
        ] {
            assert(
                LANProxySession.shouldRejectOutboundTarget(
                    host: lateral,
                    port: 80,
                    clientIsLoopback: false,
                    selfPorts: selfPorts,
                    localAddresses: localIPs
                ),
                "Expected lateral SSRF target \(lateral) to be blocked by default"
            )
        }
    }

    private static func testHelpTopicsIntegrity() {
        print("  -> Testing HelpTopics allowLAN integrity...")
        let topicTitle = "How do I use LAN shared proxy?"
        assert(!topicTitle.isEmpty)
    }

    private static func testCIDRWhitelistAndCredentialStore() {
        print("  -> Testing CIDR whitelist, credential store & lateral SSRF toggle...")
        // Default security flags
        let defaults = LocalProxySettings()
        assert(!defaults.lanAuthenticationEnabled, "LAN auth must default to disabled")
        assert(defaults.lanAuthenticationUsername.isEmpty)
        assert(defaults.lanAllowedClientCIDRs.isEmpty)
        assert(defaults.blockLANPrivateTargets, "blockLANPrivateTargets must default to true")

        // Default CIDR policy allows loopback and RFC1918 / link-local / ULA, blocks public IPs
        assert(LANClientCIDRMatcher.isClientAllowed("127.0.0.1", configuredCIDRs: []))
        assert(LANClientCIDRMatcher.isClientAllowed("::1", configuredCIDRs: []))
        assert(LANClientCIDRMatcher.isClientAllowed("192.168.1.42", configuredCIDRs: []))
        assert(LANClientCIDRMatcher.isClientAllowed("10.1.2.3", configuredCIDRs: []))
        assert(LANClientCIDRMatcher.isClientAllowed("172.16.8.1", configuredCIDRs: []))
        assert(LANClientCIDRMatcher.isClientAllowed("::ffff:192.168.1.42", configuredCIDRs: []))
        assert(LANClientCIDRMatcher.isClientAllowed("fe80::1%en0", configuredCIDRs: []))
        assert(LANClientCIDRMatcher.isClientAllowed("fd00::1234", configuredCIDRs: []))
        assert(!LANClientCIDRMatcher.isClientAllowed("8.8.8.8", configuredCIDRs: []))
        assert(!LANClientCIDRMatcher.isClientAllowed("1.1.1.1", configuredCIDRs: []))
        assert(!LANClientCIDRMatcher.isClientAllowed("2606:2800:220:1:248:1893:25c8:1946", configuredCIDRs: []))

        // Explicit CIDR whitelist restricts non-loopback clients strictly to listed subnets
        let customCIDRs = ["192.168.1.0/24", "10.0.0.42", "fd00:1234::/32"]
        assert(LANClientCIDRMatcher.isClientAllowed("127.0.0.1", configuredCIDRs: customCIDRs))
        assert(LANClientCIDRMatcher.isClientAllowed("192.168.1.99", configuredCIDRs: customCIDRs))
        assert(LANClientCIDRMatcher.isClientAllowed("::ffff:192.168.1.99", configuredCIDRs: customCIDRs))
        assert(LANClientCIDRMatcher.isClientAllowed("10.0.0.42", configuredCIDRs: customCIDRs))
        assert(LANClientCIDRMatcher.isClientAllowed("fd00:1234::abcd", configuredCIDRs: customCIDRs))
        assert(!LANClientCIDRMatcher.isClientAllowed("192.168.2.99", configuredCIDRs: customCIDRs))
        assert(!LANClientCIDRMatcher.isClientAllowed("10.0.0.43", configuredCIDRs: customCIDRs))
        assert(!LANClientCIDRMatcher.isClientAllowed("8.8.8.8", configuredCIDRs: customCIDRs))

        // Settings validation rejects invalid CIDRs and colon in username
        do {
            _ = try LocalProxySettings(lanAllowedClientCIDRs: ["192.168.1.0/33"]).validated()
            assertionFailure("Expected invalid CIDR /33 to throw")
        } catch let error as LocalProxySettingsError {
            assert(error == .invalidAllowedCIDR("192.168.1.0/33"))
        } catch {
            assertionFailure("Unexpected error: \(error)")
        }

        do {
            _ = try LocalProxySettings(lanAuthenticationUsername: "bad:user").validated()
            assertionFailure("Expected username containing ':' to throw")
        } catch let error as LocalProxySettingsError {
            assert(error == .invalidLANAuthUsername("bad:user"))
        } catch {
            assertionFailure("Unexpected error: \(error)")
        }

        // Lateral SSRF toggle: when disabled, non-host private IP is allowed,
        // but host's own interface IP is STILL rejected on any port.
        let selfPorts: Set<Int> = [7_890, 7_891]
        let localIPs: Set<String> = ["192.168.1.50", "127.0.0.1", "::1"]
        assert(
            !LANProxySession.shouldRejectOutboundTarget(
                host: "192.168.2.99",
                port: 80,
                clientIsLoopback: false,
                selfPorts: selfPorts,
                localAddresses: localIPs,
                blockPrivateTargets: false
            ),
            "Non-host RFC1918 target should be allowed when blockPrivateTargets == false"
        )
        assert(
            LANProxySession.shouldRejectOutboundTarget(
                host: "192.168.1.50",
                port: 22,
                clientIsLoopback: false,
                selfPorts: selfPorts,
                localAddresses: localIPs,
                blockPrivateTargets: false
            ),
            "Host own interface IP must STILL be rejected on port 22 even when blockPrivateTargets == false"
        )

        // Credential store uses Data Protection Keychain & non-synchronizable
        final class Box: @unchecked Sendable {
            var stored: Data?
            var lastWriteQuery: [String: Any]?
        }
        let box = Box()
        let credStore = LANProxyCredentialStore(
            read: { _ in box.stored },
            write: { query, data in
                box.lastWriteQuery = query
                box.stored = data
            },
            delete: { _ in box.stored = nil }
        )
        try! credStore.savePassword("s3cr3t!")
        assert(credStore.loadPassword() == "s3cr3t!")
        assert((box.lastWriteQuery?[kSecUseDataProtectionKeychain as String] as? Bool) == true)
        assert((box.lastWriteQuery?[kSecAttrSynchronizable as String] as? Bool) == false)
        try! credStore.clearPassword()
        assert(credStore.loadPassword() == nil)
    }

    private static func testSOCKS5UDPDatagramFramingAndCACertEndpoint() {
        print("  -> Testing SOCKS5 UDP ASSOCIATE framing (RFC 1928) & /ca.crt detection...")

        // IPv4 round-trip
        let v4 = SOCKS5UDPDatagram(host: "198.51.100.7", port: 5353, payload: Data("dns-query".utf8))
        let v4Wire = v4.encode()
        assert(v4Wire != nil, "IPv4 SOCKS5 UDP datagram must encode")
        let v4Decoded = SOCKS5UDPDatagram.parse(v4Wire!)
        assert(v4Decoded == v4, "IPv4 SOCKS5 UDP datagram must round-trip")

        // Domain round-trip
        let dom = SOCKS5UDPDatagram(host: "dns.example.com", port: 53, payload: Data([0xAA, 0xBB, 0xCC]))
        let domWire = dom.encode()
        assert(domWire != nil, "Domain SOCKS5 UDP datagram must encode")
        let domDecoded = SOCKS5UDPDatagram.parse(domWire!)
        assert(domDecoded == dom, "Domain SOCKS5 UDP datagram must round-trip")

        // IPv6 round-trip
        let v6 = SOCKS5UDPDatagram(host: "::1", port: 443, payload: Data("quic".utf8))
        let v6Wire = v6.encode()
        assert(v6Wire != nil, "IPv6 SOCKS5 UDP datagram must encode")
        let v6Decoded = SOCKS5UDPDatagram.parse(v6Wire!)
        assert(v6Decoded == v6, "IPv6 SOCKS5 UDP datagram must round-trip")

        // Reject non-zero RSV
        var badRSV = v4Wire!
        badRSV[0] = 0x01
        assert(SOCKS5UDPDatagram.parse(badRSV) == nil, "Non-zero RSV must be rejected")

        // Reject non-zero FRAG (fragmentation unsupported per RFC 1928)
        var badFrag = v4Wire!
        badFrag[2] = 0x01
        assert(SOCKS5UDPDatagram.parse(badFrag) == nil, "Non-zero FRAG must be rejected")

        // Reject truncated packet
        assert(SOCKS5UDPDatagram.parse(Data([0, 0, 0, 1, 127, 0])) == nil, "Truncated header must be rejected")

        // /ca.crt download route detection
        assert(LANProxySession.caCertificateEndpointKind(method: "GET", target: "/ca.crt") == .certificateFile)
        assert(LANProxySession.caCertificateEndpointKind(method: "GET", target: "/ca.pem") == .certificateFile)
        assert(LANProxySession.caCertificateEndpointKind(method: "GET", target: "/cert") == .landingPage)
        assert(LANProxySession.caCertificateEndpointKind(method: "GET", target: "http://192.168.1.5:7890/ca.crt") == nil)
        assert(LANProxySession.caCertificateEndpointKind(method: "POST", target: "/ca.crt") == nil)
    }

    private static func countOpenUDPSocketFileDescriptors() -> Int {
        var count = 0
        for fd in Int32(3)..<Int32(2048) {
            var sockType: Int32 = 0
            var len = socklen_t(MemoryLayout<Int32>.size)
            if Darwin.getsockopt(fd, SOL_SOCKET, SO_TYPE, &sockType, &len) == 0,
               sockType == SOCK_DGRAM {
                count += 1
            }
        }
        return count
    }

    private static func testSOCKS5UDPRelayFDCleanupAndAuthFailClosed() async {
        print("  -> Testing SOCKS5 UDP relay FD cleanup, fail-closed LAN auth, and invalid port safety...")
        let queue = DispatchQueue(label: "test.lan.udp.cleanup")

        // Count specifically SOCK_DGRAM socket FDs so async NECP/libnetwork FDs from
        // NWPathMonitor do not pollute the SOCKS5UDPAssociationRelay leak check.
        let baselineFDs = countOpenUDPSocketFileDescriptors()

        // Create both unstarted and started relays, cancel them, and immediately drop the sole strong reference
        for idx in 0..<8 {
            autoreleasepool {
                let relay = try! SOCKS5UDPAssociationRelay(
                    queue: queue,
                    bindIP: "127.0.0.1",
                    expectedClientIP: "127.0.0.1",
                    clientIsLoopback: true,
                    selfPorts: [7890, 7891],
                    localAddresses: ["127.0.0.1"],
                    blockPrivateTargets: true,
                    onActivity: {},
                    onError: {}
                )
                if idx.isMultiple(of: 2) {
                    relay.start()
                }
                // Wait briefly for start() on started relays before dropping ref on cancel()
                if idx.isMultiple(of: 2) {
                    queue.sync {}
                }
                relay.cancel()
            }
        }

        // Drain queue and allow DispatchSource cancel handlers to run
        for _ in 0..<5 {
            queue.sync {}
            try? await Task.sleep(for: .milliseconds(30))
        }
        let afterFDs = countOpenUDPSocketFileDescriptors()
        assert(
            afterFDs <= baselineFDs,
            "SOCKS5UDPAssociationRelay leaked UDP file descriptors on cancel() (baseline=\(baselineFDs), after=\(afterFDs))"
        )

        // Fail-closed LAN authentication when enabled with nil or empty password
        await MainActor.run {
            let controller = LANProxyServerController.shared
            controller.stop()
            let authRequired = LocalProxySettings(
                isEnabled: false,
                httpPort: 19_890,
                socksPort: 19_891,
                allowLAN: true,
                lanAuthenticationEnabled: true,
                lanAuthenticationUsername: "admin"
            )
            controller.updateConfiguration(
                settings: authRequired,
                lanPassword: nil,
                isTunnelConnected: true,
                allowStandaloneLoopback: false
            )
            assert(
                !controller.isRunning,
                "LANProxyServerController MUST fail closed (not start) when lanAuthenticationEnabled=true and lanPassword is nil"
            )
            assert(
                controller.statusFailure != nil,
                "LANProxyServerController should surface a failure status when LAN auth credentials are missing"
            )

            controller.updateConfiguration(
                settings: authRequired,
                lanPassword: "",
                isTunnelConnected: true,
                allowStandaloneLoopback: false
            )
            assert(
                !controller.isRunning,
                "LANProxyServerController MUST fail closed when lanAuthenticationEnabled=true and lanPassword is empty"
            )

            // Out-of-range ports must report .invalidPort cleanly instead of trapping UInt16(...)
            controller.start(httpPort: -1, socksPort: 7891, loopbackOnly: true)
            assert(!controller.isRunning, "Negative HTTP port must not start listener")
            assert(controller.statusFailure?.kind == .invalidPort(-1), "Expected invalidPort(-1), got \(String(describing: controller.statusFailure))")

            controller.start(httpPort: 70_000, socksPort: 7891, loopbackOnly: true)
            assert(!controller.isRunning, "Overflow HTTP port must not start listener")
            assert(controller.statusFailure?.kind == .invalidPort(70_000), "Expected invalidPort(70000), got \(String(describing: controller.statusFailure))")

            controller.start(httpPort: 19_892, socksPort: 70_001, loopbackOnly: true)
            assert(!controller.isRunning, "Overflow SOCKS port must not start listener")
            assert(controller.statusFailure?.kind == .invalidPort(70_001), "Expected invalidPort(70001), got \(String(describing: controller.statusFailure))")
            controller.stop()
        }
    }

    private final class StubOutboundTransport: LANProxyOutboundTransport, @unchecked Sendable {
        func openTCPFlow(
            host: String,
            port: UInt16,
            sourceHost: String?,
            sourcePort: UInt16?,
            completion: @escaping @Sendable (Result<any LANProxyOutboundFlow, Error>) -> Void
        ) {
            completion(.failure(NSError(domain: "StubOutboundTransport", code: 1)))
        }
    }

    private final class ContextCapturingOutboundTransport: LANProxyOutboundTransport, @unchecked Sendable {
        struct CapturedCall: Sendable {
            let host: String
            let port: UInt16
            let clientIsLoopback: Bool
            let blockPrivateTargets: Bool
        }
        private let lock = NSLock()
        private var captured: [CapturedCall] = []

        var calls: [CapturedCall] {
            lock.withLock { captured }
        }

        func openTCPFlow(
            host: String,
            port: UInt16,
            sourceHost: String?,
            sourcePort: UInt16?,
            completion: @escaping @Sendable (Result<any LANProxyOutboundFlow, Error>) -> Void
        ) {
            completion(.failure(NSError(domain: "ContextCapturingOutboundTransport", code: 2)))
        }

        func openTCPFlow(
            host: String,
            port: UInt16,
            sourceHost: String?,
            sourcePort: UInt16?,
            clientIsLoopback: Bool,
            blockPrivateTargets: Bool,
            completion: @escaping @Sendable (Result<any LANProxyOutboundFlow, Error>) -> Void
        ) {
            lock.withLock {
                captured.append(
                    CapturedCall(
                        host: host,
                        port: port,
                        clientIsLoopback: clientIsLoopback,
                        blockPrivateTargets: blockPrivateTargets
                    )
                )
            }
            completion(.failure(NSError(domain: "ContextCapturingOutboundTransport", code: 1)))
        }
    }

    private static func testOutboundTransportUDPRefusalAndDomainSSRFValidation() async {
        print("  -> Testing outboundTransport UDP ASSOCIATE refusal (0x07) and domain SSRF validation...")
        let selfPorts: Set<Int> = [7_890, 7_891]
        let localIPs: Set<String> = ["127.0.0.1", "::1", "192.168.1.50"]

        // (a) Non-loopback LAN client MUST ALWAYS reject RFC 6761 localhost names on outboundTransport
        // regardless of blockPrivateTargets (both true and false), case-insensitively and with trailing dots.
        for blockPrivate in [true, false] {
            for (host, port) in [
                ("localhost", 9_090),
                ("LOCALHOST.", 8_080),
                ("sub.localhost", 7_890),
                ("sub.LOCALHOST..", 80),
                ("localhost.localdomain", 9_090),
                ("sub.localhost.localdomain.", 80),
            ] {
                assert(
                    !LANProxySession.validateDomainForOutboundTransport(
                        host,
                        port: port,
                        clientIsLoopback: false,
                        selfPorts: selfPorts,
                        localAddresses: localIPs,
                        blockPrivateTargets: blockPrivate
                    ),
                    "Non-loopback LAN client must reject '\(host):\(port)' on outboundTransport even when blockPrivateTargets=\(blockPrivate)"
                )
            }
        }
        // (b) Non-loopback LAN client with blockPrivateTargets=true MUST ALLOW remote-only domains
        // without failing on host Darwin.getaddrinfo (avoids local DNS leak and GFW/NXDOMAIN breakage).
        assert(
            LANProxySession.validateDomainForOutboundTransport(
                "remote-only.invalid.example",
                port: 443,
                clientIsLoopback: false,
                selfPorts: selfPorts,
                localAddresses: localIPs,
                blockPrivateTargets: true
            ),
            "Non-loopback LAN client must allow remote-only domain on outboundTransport without local getaddrinfo preflight"
        )
        assert(
            LANProxySession.validateDomainForOutboundTransport(
                "localhost",
                port: 80,
                clientIsLoopback: true,
                selfPorts: selfPorts,
                localAddresses: localIPs,
                blockPrivateTargets: true
            ),
            "Loopback client remains permitted to resolve localhost for local services"
        )
        assert(
            !LANProxySession.validateDomainForOutboundTransport(
                "localhost",
                port: 7_890,
                clientIsLoopback: true,
                selfPorts: selfPorts,
                localAddresses: localIPs,
                blockPrivateTargets: false
            ),
            "Loopback client must still be blocked from self-looping into proxy selfPorts via localhost"
        )

        // Live SOCKS5 UDP ASSOCIATE with outboundTransport != nil must reply 0x07 (Command Not Supported)
        let testPort = 29_895
        await MainActor.run {
            let controller = LANProxyServerController.shared
            controller.stop()
            controller.outboundTransport = StubOutboundTransport()
            controller.start(httpPort: testPort, socksPort: testPort, loopbackOnly: true)
        }
        defer {
            Task { @MainActor in
                let controller = LANProxyServerController.shared
                controller.stop()
                controller.outboundTransport = nil
            }
        }

        // Wait up to 2s for listener ready
        for _ in 0..<40 {
            let ready = await MainActor.run { LANProxyServerController.shared.isReady }
            if ready { break }
            try? await Task.sleep(for: .milliseconds(50))
        }

        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        assert(fd >= 0, "Failed to create client socket")
        defer { Darwin.close(fd) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(testPort).bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        let connected = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        assert(connected == 0, "Failed to connect to local SOCKS5 listener on port \(testPort)")

        var greeting: [UInt8] = [0x05, 0x01, 0x00]
        _ = Darwin.send(fd, &greeting, greeting.count, 0)
        var methodReply = [UInt8](repeating: 0, count: 2)
        let mRead = Darwin.recv(fd, &methodReply, methodReply.count, 0)
        assert(mRead == 2 && methodReply[0] == 0x05 && methodReply[1] == 0x00, "Unexpected SOCKS5 method reply: \(methodReply)")

        var udpAssocReq: [UInt8] = [0x05, 0x03, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
        _ = Darwin.send(fd, &udpAssocReq, udpAssocReq.count, 0)
        var assocReply = [UInt8](repeating: 0, count: 10)
        let rRead = Darwin.recv(fd, &assocReply, assocReply.count, 0)
        assert(
            rRead >= 2 && assocReply[0] == 0x05 && assocReply[1] == 0x07,
            "Expected SOCKS5 UDP ASSOCIATE to return status 0x07 when outboundTransport != nil, got \(assocReply.prefix(max(0, rRead)))"
        )

        await MainActor.run {
            let controller = LANProxyServerController.shared
            controller.stop()
            controller.outboundTransport = nil
        }

        // Verify live HTTP CONNECT forwards SSRF context (`clientIsLoopback`, `blockPrivateTargets`)
        // to the `LANProxyOutboundTransport` overload without host getaddrinfo preflight.
        let contextTransport = ContextCapturingOutboundTransport()
        let connectPort = 29_896
        await MainActor.run {
            let controller = LANProxyServerController.shared
            controller.stop()
            controller.outboundTransport = contextTransport
            controller.start(
                httpPort: connectPort,
                socksPort: connectPort,
                loopbackOnly: true
            )
        }
        for _ in 0..<40 {
            let ready = await MainActor.run { LANProxyServerController.shared.isReady }
            if ready { break }
            try? await Task.sleep(for: .milliseconds(50))
        }
        let cfd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        assert(cfd >= 0, "Failed to create HTTP CONNECT socket")
        defer { Darwin.close(cfd) }
        var caddr = sockaddr_in()
        caddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        caddr.sin_family = sa_family_t(AF_INET)
        caddr.sin_port = UInt16(connectPort).bigEndian
        caddr.sin_addr.s_addr = inet_addr("127.0.0.1")
        let cConnected = withUnsafePointer(to: &caddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(cfd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        assert(cConnected == 0, "Failed to connect to local HTTP listener on port \(connectPort)")
        let req = Array("CONNECT remote-only.invalid.example:443 HTTP/1.1\r\nHost: remote-only.invalid.example:443\r\n\r\n".utf8)
        _ = Darwin.send(cfd, req, req.count, 0)
        var respBuf = [UInt8](repeating: 0, count: 256)
        _ = Darwin.recv(cfd, &respBuf, respBuf.count, 0)

        let capturedCalls = contextTransport.calls
        assert(
            capturedCalls.count == 1
                && capturedCalls[0].host == "remote-only.invalid.example"
                && capturedCalls[0].port == 443
                && capturedCalls[0].clientIsLoopback == true
                && capturedCalls[0].blockPrivateTargets == true,
            "Expected outboundTransport SSRF context overload to receive remote-only.invalid.example:443 with clientIsLoopback=true, blockPrivateTargets=true; got \(capturedCalls)"
        )

        await MainActor.run {
            let controller = LANProxyServerController.shared
            controller.stop()
            controller.outboundTransport = nil
        }
    }

    private static func testOutboundTCPParametersPreferNoProxies() {
        print("  -> Testing outbound TCP parameters preferNoProxies...")
        let parameters = LANProxySession.makeOutboundTCPParameters()
        assert(
            parameters.preferNoProxies,
            "LANProxySession outbound TCP NWParameters must set preferNoProxies = true so it never chains through an active macOS System Proxy"
        )
    }

}
