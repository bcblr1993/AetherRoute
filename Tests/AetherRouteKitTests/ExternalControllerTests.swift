import Foundation
import Security
import XCTest
@testable import AetherRouteKit

final class ExternalControllerTests: XCTestCase {
    private final class InMemoryKeychainBox: @unchecked Sendable {
        var value: Data?
    }

    func testDefaultsAndValidationWithPortCollisionChecks() throws {
        let settings = ExternalControllerSettings()
        XCTAssertFalse(settings.isEnabled)
        XCTAssertEqual(settings.port, 9_090)
        XCTAssertFalse(settings.controlledListenersEnabled)
        XCTAssertTrue(settings.controlledListeners.isEmpty)
        XCTAssertEqual(
            try settings.validated(localProxy: LocalProxySettings()),
            settings
        )

        XCTAssertThrowsError(
            try ExternalControllerSettings(port: 80).validated(localProxy: LocalProxySettings())
        ) { error in
            XCTAssertEqual(error as? ExternalControllerSettingsError, .invalidPort(80))
        }

        XCTAssertThrowsError(
            try ExternalControllerSettings(port: 7_890).validated(localProxy: LocalProxySettings())
        ) { error in
            XCTAssertEqual(
                error as? ExternalControllerSettingsError,
                .portConflict(7_890)
            )
        }

        let listener = ControlledListenerSpec(kind: .mixed, name: "dev-mixed", port: 9_090)
        XCTAssertThrowsError(
            try ExternalControllerSettings(
                isEnabled: true,
                port: 9_090,
                controlledListenersEnabled: true,
                controlledListeners: [listener]
            ).validated(localProxy: LocalProxySettings())
        ) { error in
            XCTAssertEqual(
                error as? ExternalControllerSettingsError,
                .portConflict(9_090)
            )
        }

        let validListeners = try ExternalControllerSettings(
            isEnabled: true,
            port: 9_090,
            controlledListenersEnabled: true,
            controlledListeners: [
                ControlledListenerSpec(kind: .http, name: "dev-http", port: 18_080),
                ControlledListenerSpec(kind: .socks, name: "dev-socks", port: 18_081),
                ControlledListenerSpec(kind: .mixed, name: "dev-mixed", port: 18_082),
            ]
        ).validated(localProxy: LocalProxySettings())
        XCTAssertEqual(validListeners.controlledListeners.count, 3)
    }

    func testSecretStoreGeneratesPersistsAndRegenerates32CharSecret() throws {
        let box = InMemoryKeychainBox()
        let store = ExternalControllerSecretStore(
            read: { _ in box.value },
            write: { _, data in box.value = data },
            delete: { _ in box.value = nil }
        )

        let first = try store.loadOrCreateSecret()
        XCTAssertEqual(first.count, 32)
        XCTAssertTrue(first.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) })
        let reloaded = try store.loadOrCreateSecret()
        XCTAssertEqual(first, reloaded)

        let regenerated = try store.regenerateSecret()
        XCTAssertEqual(regenerated.count, 32)
        XCTAssertTrue(regenerated.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) })
        XCTAssertNotEqual(first, regenerated)
        XCTAssertEqual(try store.loadOrCreateSecret(), regenerated)
    }

    func testSecretStoreQueriesUseDataProtectionKeychainAndLocalOnly() throws {
        final class QueryCaptureBox: @unchecked Sendable {
            var readQuery: [String: Any]?
            var writeQuery: [String: Any]?
            var deleteQuery: [String: Any]?
            var stored: Data?
        }

        let box = QueryCaptureBox()
        let store = ExternalControllerSecretStore(
            read: { query in
                box.readQuery = query
                return box.stored
            },
            write: { query, data in
                box.writeQuery = query
                box.stored = data
            },
            delete: { query in
                box.deleteQuery = query
                box.stored = nil
            }
        )

        _ = try store.loadOrCreateSecret()
        _ = try store.regenerateSecret()
        try store.clearSecret()

        for query in [box.readQuery, box.writeQuery, box.deleteQuery] {
            let dict = try XCTUnwrap(query)
            XCTAssertEqual(dict[kSecUseDataProtectionKeychain as String] as? Bool, true)
            XCTAssertEqual(dict[kSecAttrSynchronizable as String] as? Bool, false)
        }
    }

    func testWebUIURLBuildersUseLoopbackPortAndSecret() {
        let xd = ExternalControllerURLBuilder.metacubexdURL(port: 9_090, secret: "Abc123Secret")
        let zb = ExternalControllerURLBuilder.zashboardURL(port: 9_090, secret: "Abc123Secret")
        XCTAssertEqual(
            xd?.absoluteString,
            "https://metacubexd.pages.dev/#/setup?hostname=127.0.0.1&port=9090&secret=Abc123Secret"
        )
        XCTAssertEqual(
            zb?.absoluteString,
            "https://board.zash.run.place/#/setup?hostname=127.0.0.1&port=9090&secret=Abc123Secret"
        )
    }

    func testConstantTimeComparisonRejectsPrefixAndLengthMismatches() {
        XCTAssertTrue(ExternalControllerAuth.constantTimeEquals("secret123", "secret123"))
        XCTAssertFalse(ExternalControllerAuth.constantTimeEquals("secret123", "secret124"))
        XCTAssertFalse(ExternalControllerAuth.constantTimeEquals("secret123", "secret12"))
        XCTAssertFalse(ExternalControllerAuth.constantTimeEquals("secret", ""))
    }

    func testLoopbackServerRESTAuthCORSAndWebSocketStreams() async throws {
        let box = SendableStateBox()
        let delegate = TestExternalControllerDelegate(box: box)
        let server = ExternalControllerServer(secret: "SuperSecretToken32Chars1234567890", delegate: delegate)
        let port = try await server.start(port: 0)
        defer { server.stop() }
        XCTAssertGreaterThan(port, 0)

        let base = "http://127.0.0.1:\(port)"
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }

        // 1. Missing/invalid Bearer or query token returns 401
        let unauth = try await request(session: session, method: "GET", url: "\(base)/configs")
        XCTAssertEqual(unauth.status, 401)
        let wrong = try await request(
            session: session,
            method: "GET",
            url: "\(base)/configs",
            headers: ["Authorization": "Bearer wrong-token"]
        )
        XCTAssertEqual(wrong.status, 401)

        // 2. OPTIONS CORS preflight succeeds for trusted origin without auth headers (exact origin echoed, never *)
        let cors = try await request(
            session: session,
            method: "OPTIONS",
            url: "\(base)/proxies",
            headers: ["Origin": "https://metacubexd.pages.dev"]
        )
        XCTAssertEqual(cors.status, 204)
        XCTAssertEqual(cors.headers["access-control-allow-origin"], "https://metacubexd.pages.dev")
        XCTAssertTrue((cors.headers["access-control-allow-headers"] ?? "").contains("Authorization"))

        // 2b. Untrusted Origin is rejected on preflight and state-changing requests
        let badCors = try await request(
            session: session,
            method: "OPTIONS",
            url: "\(base)/proxies",
            headers: ["Origin": "https://evil.example.com"]
        )
        XCTAssertEqual(badCors.status, 403)
        XCTAssertNil(badCors.headers["access-control-allow-origin"])

        let badOriginWrite = try await request(
            session: session,
            method: "PATCH",
            url: "\(base)/configs",
            headers: [
                "Authorization": "Bearer SuperSecretToken32Chars1234567890",
                "Origin": "https://evil.example.com",
                "Content-Type": "application/json",
            ],
            body: Data("{\"mode\":\"direct\"}".utf8)
        )
        XCTAssertEqual(badOriginWrite.status, 403)

        // 3. GET / & /version & /configs & PATCH /configs
        let rootRes = try await request(
            session: session,
            method: "GET",
            url: "\(base)/",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(rootRes.status, 200)
        XCTAssertTrue(rootRes.bodyString.contains("\"hello\":\"clash\""))

        let verRes = try await request(
            session: session,
            method: "GET",
            url: "\(base)/version?token=SuperSecretToken32Chars1234567890"
        )
        XCTAssertEqual(verRes.status, 200)
        XCTAssertTrue(verRes.bodyString.contains("\"meta\":true"))

        let cfgRes = try await request(
            session: session,
            method: "GET",
            url: "\(base)/configs",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(cfgRes.status, 200)
        XCTAssertTrue(cfgRes.bodyString.contains("\"mode\":\"rule\""))

        let patchCfg = try await request(
            session: session,
            method: "PATCH",
            url: "\(base)/configs",
            headers: [
                "Authorization": "Bearer SuperSecretToken32Chars1234567890",
                "Content-Type": "application/json",
            ],
            body: Data("{\"mode\":\"global\"}".utf8)
        )
        XCTAssertEqual(patchCfg.status, 204)
        XCTAssertEqual(box.snapshotMode, "global")

        // 4. Proxies list, select, delay, rules, connections close
        let proxiesRes = try await request(
            session: session,
            method: "GET",
            url: "\(base)/proxies",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(proxiesRes.status, 200)
        XCTAssertTrue(proxiesRes.bodyString.contains("\"Proxy\""))

        let selectRes = try await request(
            session: session,
            method: "PUT",
            url: "\(base)/proxies/Proxy",
            headers: [
                "Authorization": "Bearer SuperSecretToken32Chars1234567890",
                "Content-Type": "application/json",
            ],
            body: Data("{\"name\":\"Node-B\"}".utf8)
        )
        XCTAssertEqual(selectRes.status, 204)
        XCTAssertEqual(box.selectedProxy, "Node-B")

        let delayRes = try await request(
            session: session,
            method: "GET",
            url: "\(base)/proxies/Node-B/delay?url=https://www.gstatic.com/generate_204&timeout=5000",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(delayRes.status, 200)
        XCTAssertTrue(delayRes.bodyString.contains("\"delay\":42"))

        let rulesRes = try await request(
            session: session,
            method: "GET",
            url: "\(base)/rules",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(rulesRes.status, 200)
        XCTAssertTrue(rulesRes.bodyString.contains("\"DOMAIN-SUFFIX\""))

        let connsRes = try await request(
            session: session,
            method: "GET",
            url: "\(base)/connections",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(connsRes.status, 200)
        XCTAssertTrue(connsRes.bodyString.contains("\"api.example.com\""))

        let delOneRes = try await request(
            session: session,
            method: "DELETE",
            url: "\(base)/connections/conn-1",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(delOneRes.status, 204)
        XCTAssertEqual(box.closedConnectionIDs, ["conn-1"])

        let delAllRes = try await request(
            session: session,
            method: "DELETE",
            url: "\(base)/connections",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(delAllRes.status, 204)
        XCTAssertTrue(box.closedAll)

        // 4b. POST /aether/connect & POST /aether/disconnect
        let connectUnauth = try await request(session: session, method: "POST", url: "\(base)/aether/connect")
        XCTAssertEqual(connectUnauth.status, 401)

        let connectRes = try await request(
            session: session,
            method: "POST",
            url: "\(base)/aether/connect",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(connectRes.status, 204)
        XCTAssertEqual(box.lock.withLock { box.connectCalls }, 1)

        let disconnectRes = try await request(
            session: session,
            method: "POST",
            url: "\(base)/aether/disconnect",
            headers: ["Authorization": "Bearer SuperSecretToken32Chars1234567890"]
        )
        XCTAssertEqual(disconnectRes.status, 204)
        XCTAssertEqual(box.lock.withLock { box.disconnectCalls }, 1)

        // 5. RFC 6455 WebSocket streams on /traffic, /memory, /connections, /logs
        for path in ["/traffic", "/memory", "/connections", "/logs"] {
            let wsURL = URL(string: "ws://127.0.0.1:\(port)\(path)?token=SuperSecretToken32Chars1234567890")!
            let task = session.webSocketTask(with: wsURL)
            task.resume()
            let message = try await task.receive()
            switch message {
            case let .string(text):
                XCTAssertTrue(text.contains("{"))
                if path == "/traffic" { XCTAssertTrue(text.contains("\"up\"")) }
                if path == "/memory" { XCTAssertTrue(text.contains("\"inuse\"")) }
                if path == "/connections" { XCTAssertTrue(text.contains("\"uploadTotal\"")) }
                if path == "/logs" { XCTAssertTrue(text.contains("\"payload\"")) }
            case .data:
                XCTFail("Expected text JSON WebSocket frame on \(path)")
            @unknown default:
                XCTFail("Unknown WebSocket message case")
            }
            task.cancel(with: .normalClosure, reason: nil)
        }
    }

    func testHostHeaderDNSRebindingRejectedAndSlowlorisTimeoutEnforced() async throws {
        let box = SendableStateBox()
        let delegate = TestExternalControllerDelegate(box: box)
        let server = ExternalControllerServer(
            secret: "SuperSecretToken32Chars1234567890",
            delegate: delegate,
            maxConcurrentConnections: 4,
            requestReadTimeout: 0.4
        )
        let port = try await server.start(port: 0)
        defer { server.stop() }

        // 1. Forged Host header (DNS Rebinding) must return 403
        let rawResp = try Self.sendRawLoopbackTCP(
            port: port,
            payload: Data("GET /version HTTP/1.1\r\nHost: evil.example.com:\(port)\r\nAuthorization: Bearer SuperSecretToken32Chars1234567890\r\n\r\n".utf8)
        )
        XCTAssertTrue(rawResp.hasPrefix("HTTP/1.1 403 "), "Expected 403 for forged Host, got: \(rawResp)")

        // 2. Subdomain spoofing Host header must also return 403
        let rawResp2 = try Self.sendRawLoopbackTCP(
            port: port,
            payload: Data("GET /version HTTP/1.1\r\nHost: 127.0.0.1.evil.com:\(port)\r\nAuthorization: Bearer SuperSecretToken32Chars1234567890\r\n\r\n".utf8)
        )
        XCTAssertTrue(rawResp2.hasPrefix("HTTP/1.1 403 "), "Expected 403 for spoofed Host, got: \(rawResp2)")

        // 3. Slowloris partial header without terminator times out and closes promptly
        let start = Date()
        let slowResp = try Self.sendRawLoopbackTCP(
            port: port,
            payload: Data("GET /version HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n".utf8),
            timeoutSeconds: 3.0
        )
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertLessThan(elapsed, 2.5, "Slowloris connection should be closed promptly")
        XCTAssertTrue(slowResp.isEmpty || slowResp.hasPrefix("HTTP/1.1 408 "))
    }

    func testWebSocketLogsUsesMonotonicSequenceAndNeverFreezesPast64Entries() async throws {
        // 1. Unit test sequencer across a sliding 64-line window
        var sequencer = ExternalControllerLogSequencer(maxRetained: 64)
        let initial64 = (1...64).map { "line-\($0)" }
        let firstBatch = sequencer.ingest(lines: initial64)
        XCTAssertEqual(firstBatch.count, 64)
        XCTAssertEqual(firstBatch.last?.seq, 64)

        let shifted65 = (2...65).map { "line-\($0)" }
        let secondBatch = sequencer.ingest(lines: shifted65)
        XCTAssertEqual(secondBatch.count, 64)
        XCTAssertEqual(secondBatch.last?.seq, 65)
        XCTAssertEqual(secondBatch.last?.payload, "line-65")

        // 2. Live WS /logs stream pushes entry #65 even though delegate always returns 64 items
        let box = SendableStateBox()
        box.lock.withLock {
            box.slidingLogBase = 1
        }
        let delegate = TestExternalControllerDelegate(box: box)
        let server = ExternalControllerServer(secret: "SuperSecretToken32Chars1234567890", delegate: delegate)
        let port = try await server.start(port: 0)
        defer { server.stop() }

        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let wsURL = URL(string: "ws://127.0.0.1:\(port)/logs?token=SuperSecretToken32Chars1234567890")!
        let task = session.webSocketTask(with: wsURL)
        task.resume()
        defer { task.cancel(with: .normalClosure, reason: nil) }

        // Drain initial 64 entries
        var receivedPayloads: [String] = []
        for _ in 0..<64 {
            if case let .string(text) = try await task.receive() {
                receivedPayloads.append(text)
            }
        }
        XCTAssertEqual(receivedPayloads.count, 64)

        // Advance sliding window (still 64 items total, seq 2..65)
        box.lock.withLock { box.slidingLogBase = 2 }
        if case let .string(nextText) = try await task.receive() {
            XCTAssertTrue(nextText.contains("log-seq-65"), "Expected new entry 65 past 64-line cap, got: \(nextText)")
        } else {
            XCTFail("Expected text frame for entry 65")
        }
    }

    func testControlURLSchemeTokenStoreMigratesFromUserDefaultsToKeychain() throws {
        // Use an in-memory UserDefaults subclass rather than a random persistent
        // suiteName so cfprefsd never writes a lingering `.plist` file into
        // `~/Library/Preferences/` after the test finishes.
        final class InMemoryUserDefaults: UserDefaults {
            private let storageLock = NSLock()
            private var storage: [String: Any] = [:]

            override func object(forKey defaultName: String) -> Any? {
                storageLock.withLock { storage[defaultName] }
            }

            override func string(forKey defaultName: String) -> String? {
                storageLock.withLock { storage[defaultName] as? String }
            }

            override func set(_ value: Any?, forKey defaultName: String) {
                storageLock.withLock { storage[defaultName] = value }
            }

            override func removeObject(forKey defaultName: String) {
                storageLock.withLock { _ = storage.removeValue(forKey: defaultName) }
            }
        }

        let defaults = InMemoryUserDefaults()

        let legacyKey = "AetherRoute.ControlURLSchemeToken"
        let legacyToken = "0123456789abcdef0123456789abcdef"
        defaults.set(legacyToken, forKey: legacyKey)

        final class QueryBox: @unchecked Sendable {
            var stored: Data?
            var lastWriteQuery: [String: Any]?
        }
        let qbox = QueryBox()
        let store = ControlURLSchemeTokenStore(
            read: { _ in qbox.stored },
            write: { query, data in
                qbox.lastWriteQuery = query
                qbox.stored = data
            },
            delete: { _ in qbox.stored = nil }
        )

        let migrated = try store.loadOrCreateToken(migratingFrom: defaults, legacyKey: legacyKey)
        XCTAssertEqual(migrated, legacyToken)
        XCTAssertNil(defaults.string(forKey: legacyKey), "Legacy plaintext UserDefaults token must be deleted after migration")
        XCTAssertEqual(qbox.stored, Data(legacyToken.utf8))
        XCTAssertEqual(qbox.lastWriteQuery?[kSecUseDataProtectionKeychain as String] as? Bool, true)
        XCTAssertEqual(qbox.lastWriteQuery?[kSecAttrSynchronizable as String] as? Bool, false)

        let regenerated = try store.regenerateToken(clearingLegacyDefaults: defaults, legacyKey: legacyKey)
        XCTAssertNotEqual(regenerated, legacyToken)
        XCTAssertEqual(regenerated.count, 32)
        XCTAssertNil(defaults.string(forKey: legacyKey))
    }

    private static func sendRawLoopbackTCP(port: UInt16, payload: Data, timeoutSeconds: Double = 3.0) throws -> String {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { Darwin.close(fd) }

        var tv = timeval(tv_sec: Int(timeoutSeconds), tv_usec: Int32((timeoutSeconds - floor(timeoutSeconds)) * 1_000_000))
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        _ = setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let connectRC = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard connectRC == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }

        _ = payload.withUnsafeBytes { raw in
            Darwin.send(fd, raw.baseAddress, raw.count, 0)
        }

        var response = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.recv(fd, &buf, buf.count, 0)
            if n <= 0 { break }
            response.append(buf, count: n)
        }
        return String(data: response, encoding: .utf8) ?? ""
    }

    private struct HTTPResponse {
        let status: Int
        let headers: [String: String]
        let body: Data
        var bodyString: String { String(data: body, encoding: .utf8) ?? "" }
    }

    private func request(
        session: URLSession,
        method: String,
        url: String,
        headers: [String: String] = [:],
        body: Data? = nil
    ) async throws -> HTTPResponse {
        var req = URLRequest(url: URL(string: url)!)
        req.httpMethod = method
        req.httpBody = body
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        let (data, response) = try await session.data(for: req)
        let http = response as! HTTPURLResponse
        var normalizedHeaders: [String: String] = [:]
        for (k, v) in http.allHeaderFields {
            if let ks = k as? String, let vs = v as? String {
                normalizedHeaders[ks.lowercased()] = vs
            }
        }
        return HTTPResponse(status: http.statusCode, headers: normalizedHeaders, body: data)
    }

    private final class SendableStateBox: @unchecked Sendable {
        let lock = NSLock()
        var mode = "rule"
        var selected = "Node-A"
        var closedIDs: [String] = []
        var closedAll = false
        var connectCalls = 0
        var disconnectCalls = 0
        var slidingLogBase: UInt64 = 0

        var snapshotMode: String { lock.withLock { mode } }
        var selectedProxy: String { lock.withLock { selected } }
        var closedConnectionIDs: [String] { lock.withLock { closedIDs } }
    }

    private final class TestExternalControllerDelegate: ExternalControllerDelegate, @unchecked Sendable {
        let box: SendableStateBox
        init(box: SendableStateBox) { self.box = box }

        func controllerVersion() -> ExternalControllerVersionPayload {
            ExternalControllerVersionPayload(version: "3.2.0", meta: true, premium: false)
        }

        func controllerConfigs() -> ExternalControllerConfigsPayload {
            ExternalControllerConfigsPayload(
                port: 7_890,
                socksPort: 7_891,
                mixedPort: 7_890,
                allowLan: false,
                mode: box.snapshotMode,
                logLevel: "info",
                tunEnabled: true
            )
        }

        func patchControllerConfigs(_ patch: ExternalControllerConfigPatch) async throws {
            if let mode = patch.mode {
                box.lock.withLock { box.mode = mode }
            }
        }

        func controllerProxies() -> [String: ExternalControllerProxyInfo] {
            [
                "Proxy": ExternalControllerProxyInfo(
                    name: "Proxy",
                    type: "Selector",
                    now: box.selectedProxy,
                    all: ["Node-A", "Node-B"],
                    history: [ExternalControllerDelayHistory(time: "2026-11-23T00:00:00Z", delay: 42)],
                    udp: true
                ),
                "Node-B": ExternalControllerProxyInfo(
                    name: "Node-B",
                    type: "Shadowsocks",
                    now: nil,
                    all: [],
                    history: [ExternalControllerDelayHistory(time: "2026-11-23T00:00:00Z", delay: 42)],
                    udp: true
                ),
            ]
        }

        func selectProxy(group: String, name: String) async throws {
            guard group == "Proxy" else {
                throw ExternalControllerRouteError.notFound("Group not found")
            }
            box.lock.withLock { box.selected = name }
        }

        func measureProxyDelay(name: String, url: String, timeoutMs: Int) async throws -> UInt32 {
            guard name == "Node-B" else {
                throw ExternalControllerRouteError.notFound("Proxy not found")
            }
            return 42
        }

        func controllerRules() -> [ExternalControllerRuleInfo] {
            [ExternalControllerRuleInfo(type: "DOMAIN-SUFFIX", payload: "example.com", proxy: "Proxy")]
        }

        func controllerConnectionsSnapshot() -> ExternalControllerConnectionsPayload {
            ExternalControllerConnectionsPayload(
                downloadTotal: 2_048,
                uploadTotal: 1_024,
                connections: [
                    ExternalControllerConnectionInfo(
                        id: "conn-1",
                        metadata: ExternalControllerConnectionMetadata(
                            network: "tcp",
                            type: "HTTPS",
                            sourceIP: "127.0.0.1",
                            destinationIP: "",
                            sourcePort: "54321",
                            destinationPort: "443",
                            host: "api.example.com",
                            dnsMode: "normal",
                            processPath: "/usr/bin/curl"
                        ),
                        upload: 512,
                        download: 1_024,
                        start: "2026-11-23T00:00:00Z",
                        chains: ["Proxy", "Node-B"],
                        rule: "DOMAIN-SUFFIX",
                        rulePayload: "example.com"
                    )
                ],
                memory: 32 * 1024 * 1024
            )
        }

        func closeConnection(id: String) async throws {
            box.lock.withLock { box.closedIDs.append(id) }
        }

        func closeAllConnections() async throws {
            box.lock.withLock { box.closedAll = true }
        }

        func controllerTrafficSample() -> ExternalControllerTrafficSample {
            ExternalControllerTrafficSample(up: 120, down: 480)
        }

        func controllerMemorySample() -> ExternalControllerMemorySample {
            ExternalControllerMemorySample(inuse: 32 * 1024 * 1024, oslimit: 0)
        }

        func controllerRecentLogs() -> [ExternalControllerLogSample] {
            let base = box.lock.withLock { box.slidingLogBase }
            if base > 0 {
                return (base..<(base + 64)).map { seq in
                    ExternalControllerLogSample(seq: seq, type: "info", payload: "log-seq-\(seq)")
                }
            }
            return [ExternalControllerLogSample(seq: 1, type: "info", payload: "External controller active")]
        }

        func connectTunnel() async throws {
            box.lock.withLock { box.connectCalls += 1 }
        }

        func disconnectTunnel() async throws {
            box.lock.withLock { box.disconnectCalls += 1 }
        }
    }

    func testPercentEncodedSlashAndLiteralPercentInProxyAndGroupRoutes() async throws {
        let box = SendableStateBox()
        final class SpecialNamesDelegate: ExternalControllerDelegate, @unchecked Sendable {
            let lock = NSLock()
            var selectedGroup: String?
            var selectedMember: String?
            var measuredProxy: String?
            var measuredGroup: String?

            func controllerVersion() -> ExternalControllerVersionPayload {
                ExternalControllerVersionPayload(version: "3.9.2", meta: true, premium: false)
            }
            func controllerConfigs() -> ExternalControllerConfigsPayload {
                ExternalControllerConfigsPayload(port: 7890, socksPort: 7891, mixedPort: 7890, allowLan: false, mode: "rule", logLevel: "info", tunEnabled: true)
            }
            func patchControllerConfigs(_ patch: ExternalControllerConfigPatch) async throws {}
            func controllerProxies() -> [String: ExternalControllerProxyInfo] {
                [
                    "HK/01": ExternalControllerProxyInfo(name: "HK/01", type: "Trojan", now: nil, all: [], history: [], udp: true),
                    "Netflix / Disney+": ExternalControllerProxyInfo(name: "Netflix / Disney+", type: "Selector", now: "HK/01", all: ["HK/01"], history: [], udp: true),
                    "US/West": ExternalControllerProxyInfo(name: "US/West", type: "Selector", now: "HK/01", all: ["HK/01"], history: [], udp: true),
                ]
            }
            func selectProxy(group: String, name: String) async throws {
                lock.withLock {
                    selectedGroup = group
                    selectedMember = name
                }
            }
            func measureProxyDelay(name: String, url: String, timeoutMs: Int) async throws -> UInt32 {
                lock.withLock { measuredProxy = name }
                return 33
            }
            func measureGroupDelay(name: String, url: String, timeoutMs: Int) async throws -> [String: UInt32] {
                lock.withLock { measuredGroup = name }
                return ["HK/01": 33]
            }
            func controllerRules() -> [ExternalControllerRuleInfo] { [] }
            func controllerConnectionsSnapshot() -> ExternalControllerConnectionsPayload {
                ExternalControllerConnectionsPayload(downloadTotal: 0, uploadTotal: 0, connections: [], memory: 0)
            }
            func closeConnection(id: String) async throws {}
            func closeAllConnections() async throws {}
            func controllerTrafficSample() -> ExternalControllerTrafficSample { ExternalControllerTrafficSample(up: 0, down: 0) }
            func controllerMemorySample() -> ExternalControllerMemorySample { ExternalControllerMemorySample(inuse: 0, oslimit: 0) }
            func controllerRecentLogs() -> [ExternalControllerLogSample] { [] }
            func connectTunnel() async throws {}
            func disconnectTunnel() async throws {}
        }

        _ = box
        let delegate = SpecialNamesDelegate()
        let secret = "SuperSecretToken32Chars1234567890"
        let server = ExternalControllerServer(secret: secret, delegate: delegate)
        let port = try await server.start(port: 0)
        defer { server.stop() }

        let base = "http://127.0.0.1:\(port)"
        let auth = ["Authorization": "Bearer \(secret)"]
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }

        // 1. GET /proxies/HK%2F01 -> 200 and exact decoded name "HK/01"
        let getSlash = try await request(session: session, method: "GET", url: "\(base)/proxies/HK%2F01", headers: auth)
        XCTAssertEqual(getSlash.status, 200, "Encoded slash proxy name must not 404: \(getSlash.bodyString)")
        XCTAssertTrue(getSlash.bodyString.contains("\"HK\\/01\"") || getSlash.bodyString.contains("\"HK/01\""))

        // 2. PUT /proxies/Netflix%20%2F%20Disney%2B -> 204 and exact decoded group "Netflix / Disney+"
        var putHeaders = auth
        putHeaders["Content-Type"] = "application/json"
        let putGroup = try await request(
            session: session,
            method: "PUT",
            url: "\(base)/proxies/Netflix%20%2F%20Disney%2B",
            headers: putHeaders,
            body: Data("{\"name\":\"HK/01\"}".utf8)
        )
        XCTAssertEqual(putGroup.status, 204, "Encoded slash+plus group select must not 404: \(putGroup.bodyString)")
        XCTAssertEqual(delegate.lock.withLock { delegate.selectedGroup }, "Netflix / Disney+")
        XCTAssertEqual(delegate.lock.withLock { delegate.selectedMember }, "HK/01")

        // 3. GET /proxies/100%2520/delay -> 200 and single-decoded "100%20" (not double-decoded "100 ")
        let delayPercent = try await request(
            session: session,
            method: "GET",
            url: "\(base)/proxies/100%2520/delay?url=https://www.gstatic.com/generate_204&timeout=1000",
            headers: auth
        )
        XCTAssertEqual(delayPercent.status, 200)
        XCTAssertEqual(delegate.lock.withLock { delegate.measuredProxy }, "100%20")

        // 4. GET /group/US%2FWest/delay -> 200 and exact decoded group "US/West"
        let groupDelay = try await request(
            session: session,
            method: "GET",
            url: "\(base)/group/US%2FWest/delay?url=https://www.gstatic.com/generate_204&timeout=1000",
            headers: auth
        )
        XCTAssertEqual(groupDelay.status, 200)
        XCTAssertEqual(delegate.lock.withLock { delegate.measuredGroup }, "US/West")

        // 5. GET /group/US%2FWest -> 200
        let getGroup = try await request(session: session, method: "GET", url: "\(base)/group/US%2FWest", headers: auth)
        XCTAssertEqual(getGroup.status, 200)

        // 6. Unencoded extra slash MUST still return 404
        let unencodedSlash = try await request(session: session, method: "GET", url: "\(base)/proxies/HK/01", headers: auth)
        XCTAssertEqual(unencodedSlash.status, 404)
    }

    func testConsumeWebSocketFrameParsesMaskedPingAndSplitFrames() {
        // Masked Ping (opcode 0x9) with payload "hi" and mask key [0x12, 0x34, 0x56, 0x78]
        let mask: [UInt8] = [0x12, 0x34, 0x56, 0x78]
        let rawPayload: [UInt8] = Array("hi".utf8)
        let maskedPayload = rawPayload.enumerated().map { $0.element ^ mask[$0.offset & 3] }
        let pingFrame = Data([0x89, 0x82] + mask + maskedPayload)

        // Feed split across two chunks; partial buffer must wait instead of misparsing
        var buf = Data(pingFrame.prefix(4))
        XCTAssertNil(ExternalControllerServer.consumeWebSocketFrame(from: &buf))
        buf.append(pingFrame.dropFirst(4))

        let parsed = ExternalControllerServer.consumeWebSocketFrame(from: &buf)
        XCTAssertEqual(parsed?.opcode, 0x9)
        XCTAssertEqual(parsed?.payload, Data("hi".utf8))
        XCTAssertTrue(buf.isEmpty)
    }
}
