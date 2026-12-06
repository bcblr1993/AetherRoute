import Foundation
import XCTest
@testable import AetherRouteKit

final class Phase2ExternalControllerTests: XCTestCase {
    private final class Phase2MockDelegate: ExternalControllerDelegate, @unchecked Sendable {
        var flushedFakeIP = false
        var flushedDNS = false
        var engineMode = "transparent"
        var activeProfileID = "prof-1"

        func controllerVersion() async -> ExternalControllerVersionPayload {
            ExternalControllerVersionPayload(version: "3.6.0")
        }
        func controllerConfigs() async -> ExternalControllerConfigsPayload {
            ExternalControllerConfigsPayload(
                port: 7890, socksPort: 7891, mixedPort: 7890,
                mode: "rule", logLevel: "info", tunEnabled: false
            )
        }
        func patchControllerConfigs(_ patch: ExternalControllerConfigPatch) async throws {}
        func controllerProxies() async -> [String: ExternalControllerProxyInfo] {
            [
                "HK-01": ExternalControllerProxyInfo(name: "HK-01", type: "Trojan"),
                "Proxy": ExternalControllerProxyInfo(name: "Proxy", type: "Selector", now: "HK-01", all: ["HK-01", "DIRECT"]),
            ]
        }
        func selectProxy(group: String, name: String) async throws {}
        func measureProxyDelay(name: String, url: String, timeoutMs: Int) async throws -> UInt32 { 45 }
        func controllerRules() async -> [ExternalControllerRuleInfo] {
            [ExternalControllerRuleInfo(type: "MATCH", payload: "", proxy: "Proxy")]
        }
        func controllerConnectionsSnapshot() async -> ExternalControllerConnectionsPayload {
            ExternalControllerConnectionsPayload(downloadTotal: 100, uploadTotal: 50, connections: [], memory: 1024)
        }
        func closeAllConnections() async throws {}
        func closeConnection(id: String) async throws {}
        func controllerTrafficSample() async -> ExternalControllerTrafficSample {
            ExternalControllerTrafficSample(up: 10, down: 20)
        }
        func controllerMemorySample() async -> ExternalControllerMemorySample {
            ExternalControllerMemorySample(inuse: 1024, oslimit: 0)
        }
        func controllerRecentLogs() async -> [ExternalControllerLogSample] {
            [ExternalControllerLogSample(type: "info", payload: "engine ready")]
        }

        // Phase 2 new delegate methods
        func controllerProxyProviders() async -> [String: ExternalControllerProxyProviderInfo] {
            [
                "default": ExternalControllerProxyProviderInfo(
                    name: "default",
                    type: "Proxy",
                    vehicleType: "Compatible",
                    proxies: [ExternalControllerProxyInfo(name: "HK-01", type: "Trojan")],
                    updatedAt: "2026-12-06T00:00:00Z"
                )
            ]
        }
        func controllerRuleProviders() async -> [String: ExternalControllerRuleProviderInfo] {
            [
                "reject": ExternalControllerRuleProviderInfo(
                    name: "reject",
                    type: "Rule",
                    vehicleType: "HTTP",
                    behavior: "domain",
                    ruleCount: 42,
                    updatedAt: "2026-12-06T00:00:00Z"
                )
            ]
        }
        func measureGroupDelay(name: String, url: String, timeoutMs: Int) async throws -> [String: UInt32] {
            guard name == "Proxy" else { throw ExternalControllerRouteError.notFound("Group not found") }
            return ["HK-01": 38]
        }
        func flushFakeIPCache() async throws { flushedFakeIP = true }
        func flushDNSCache() async throws { flushedDNS = true }
        func queryDNS(name: String, type: String) async throws -> ExternalControllerDNSQueryPayload {
            ExternalControllerDNSQueryPayload(
                status: 0,
                question: [.init(name: name, type: type)],
                answer: [.init(name: name, type: type, ttl: 60, data: "93.184.216.34")]
            )
        }
        func controllerEngineStatus() async -> ExternalControllerEnginePayload {
            ExternalControllerEnginePayload(engine: engineMode, connected: true, systemProxyActive: true)
        }
        func setControllerEngine(_ mode: String) async throws {
            engineMode = mode
        }
        func controllerProfiles() async -> [ExternalControllerProfileInfo] {
            [ExternalControllerProfileInfo(id: "prof-1", name: "Main", isActive: true, nodeCount: 1, ruleCount: 1)]
        }
        func activateControllerProfile(idOrName: String) async throws {
            activeProfileID = idOrName
        }
        func testRuleMatch(_ request: ExternalControllerRuleTestRequest) async throws -> ExternalControllerRuleTestResponse {
            ExternalControllerRuleTestResponse(
                matchedRule: "MATCH",
                target: "Proxy",
                finalNode: "HK-01"
            )
        }
    }

    func testPhase2EndpointsAndBuiltInLocalUIDashboard() async throws {
        let delegate = Phase2MockDelegate()
        let secret = "phase2-secret-token"
        let server = ExternalControllerServer(secret: secret, delegate: delegate)
        let port = try await server.start(port: 0)
        defer { server.stop() }
        XCTAssertGreaterThan(port, 0)

        func send(_ method: String, _ path: String, auth: Bool = true, body: Data? = nil) async throws -> (Int, HTTPURLResponse, Data) {
            var req = URLRequest(url: URL(string: "http://127.0.0.1:\(port)\(path)")!)
            req.httpMethod = method
            if auth {
                req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
            }
            if let body {
                req.httpBody = body
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            let (data, resp) = try await URLSession.shared.data(for: req)
            let http = try XCTUnwrap(resp as? HTTPURLResponse)
            return (http.statusCode, http, data)
        }

        // 1. /ui local dashboard (serves HTML without embedding secret or external CDN)
        let (uiStatus, uiResp, uiData) = try await send("GET", "/ui", auth: false)
        XCTAssertEqual(uiStatus, 200)
        XCTAssertTrue((uiResp.value(forHTTPHeaderField: "Content-Type") ?? "").contains("text/html"))
        XCTAssertEqual(uiResp.value(forHTTPHeaderField: "X-Frame-Options"), "DENY")
        let uiHTML = try XCTUnwrap(String(data: uiData, encoding: .utf8))
        XCTAssertTrue(uiHTML.contains("AetherRoute"))
        XCTAssertFalse(uiHTML.contains(secret), "Dashboard HTML must never embed controller secret")
        XCTAssertFalse(uiHTML.contains("https://cdn"), "Dashboard must be self-contained with zero external CDN requests")

        // 2. /providers/proxies and /providers/rules
        let (ppStatus, _, ppData) = try await send("GET", "/providers/proxies")
        XCTAssertEqual(ppStatus, 200)
        XCTAssertTrue(String(decoding: ppData, as: UTF8.self).contains("HK-01"))

        let (rpStatus, _, rpData) = try await send("GET", "/providers/rules")
        XCTAssertEqual(rpStatus, 200)
        XCTAssertTrue(String(decoding: rpData, as: UTF8.self).contains("reject"))

        // 3. /group and /group/:name/delay
        let (grpStatus, _, grpData) = try await send("GET", "/group")
        XCTAssertEqual(grpStatus, 200)
        XCTAssertTrue(String(decoding: grpData, as: UTF8.self).contains("Proxy"))

        let (delayStatus, _, delayData) = try await send("GET", "/group/Proxy/delay?url=https://www.gstatic.com/generate_204&timeout=3000")
        XCTAssertEqual(delayStatus, 200)
        let delayMap = try JSONDecoder().decode([String: UInt32].self, from: delayData)
        XCTAssertEqual(delayMap["HK-01"], 38)

        // 4. /cache/fakeip/flush & /cache/dns/flush
        let (fakeStatus, _, _) = try await send("POST", "/cache/fakeip/flush")
        XCTAssertEqual(fakeStatus, 204)
        XCTAssertTrue(delegate.flushedFakeIP)

        let (dnsFlushStatus, _, _) = try await send("POST", "/cache/dns/flush")
        XCTAssertEqual(dnsFlushStatus, 204)
        XCTAssertTrue(delegate.flushedDNS)

        // 5. /dns/query
        let (dnsStatus, _, dnsData) = try await send("GET", "/dns/query?name=example.com&type=A")
        XCTAssertEqual(dnsStatus, 200)
        XCTAssertTrue(String(decoding: dnsData, as: UTF8.self).contains("93.184.216.34"))

        // 6. /aether/profiles, /aether/engine, /aether/rule-test, /aether/logs
        let (profStatus, _, profData) = try await send("GET", "/aether/profiles")
        XCTAssertEqual(profStatus, 200)
        XCTAssertTrue(String(decoding: profData, as: UTF8.self).contains("Main"))

        let (engStatus, _, engData) = try await send("GET", "/aether/engine")
        XCTAssertEqual(engStatus, 200)
        XCTAssertTrue(String(decoding: engData, as: UTF8.self).contains("transparent"))

        let (setEngStatus, _, _) = try await send("PUT", "/aether/engine", body: Data("{\"engine\":\"systemProxy\"}".utf8))
        XCTAssertEqual(setEngStatus, 204)
        XCTAssertEqual(delegate.engineMode, "systemProxy")

        let (rtStatus, _, rtData) = try await send("POST", "/aether/rule-test", body: Data("{\"host\":\"example.com\",\"port\":443,\"network\":\"tcp\"}".utf8))
        XCTAssertEqual(rtStatus, 200)
        XCTAssertTrue(String(decoding: rtData, as: UTF8.self).contains("HK-01"))

        let (logsStatus, _, logsData) = try await send("GET", "/aether/logs?limit=20")
        XCTAssertEqual(logsStatus, 200)
        XCTAssertTrue(String(decoding: logsData, as: UTF8.self).contains("engine ready"))
    }
}
