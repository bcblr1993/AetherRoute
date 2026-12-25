import Foundation
import XCTest
@testable import AetherRouteKit

final class Phase2UXAndHotReloadTests: XCTestCase {
    func testLatencyTestPreferencesPersistsCustomURLAndTimeoutWithBounds() {
        let suiteName = "Phase2LatencyPrefs-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertEqual(
            LatencyTestPreferences.probeURL(in: defaults),
            LatencyTestPreferences.defaultProbeURL
        )
        XCTAssertEqual(
            LatencyTestPreferences.timeoutMilliseconds(in: defaults),
            LatencyTestPreferences.defaultTimeoutMilliseconds
        )

        LatencyTestPreferences.setProbeURL("https://cp.cloudflare.com/generate_204", in: defaults)
        LatencyTestPreferences.setTimeoutMilliseconds(3_500, in: defaults)
        XCTAssertEqual(
            LatencyTestPreferences.probeURL(in: defaults),
            "https://cp.cloudflare.com/generate_204"
        )
        XCTAssertEqual(LatencyTestPreferences.timeoutMilliseconds(in: defaults), 3_500)

        // Invalid URL falls back safely; timeout clamps to valid bounds.
        LatencyTestPreferences.setProbeURL("ftp://bad.example", in: defaults)
        XCTAssertEqual(
            LatencyTestPreferences.probeURL(in: defaults),
            "https://cp.cloudflare.com/generate_204"
        )
        LatencyTestPreferences.setTimeoutMilliseconds(50, in: defaults)
        XCTAssertEqual(
            LatencyTestPreferences.timeoutMilliseconds(in: defaults),
            LatencyTestPreferences.minimumTimeoutMilliseconds
        )
    }

    func testProxyNodeFavoritesStorePersistsAndPinsToTop() {
        let suiteName = "Phase2Favorites-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = ProxyNodeFavoritesStore(defaults: defaults)
        XCTAssertFalse(store.isFavorite("JP-01"))
        store.toggle("JP-01")
        XCTAssertTrue(store.isFavorite("JP-01"))

        let ordered = store.prioritizingFavorites(["HK-01", "US-01", "JP-01", "SG-01"])
        XCTAssertEqual(ordered, ["JP-01", "HK-01", "US-01", "SG-01"])

        let reloaded = ProxyNodeFavoritesStore(defaults: defaults)
        XCTAssertTrue(reloaded.isFavorite("JP-01"))
    }

    func testProxyNodeDetailExtractorParsesServerPortSNITLSFingerprint() throws {
        let yaml = """
        proxies:
          - name: HK-Reality
            type: vless
            server: edge.hk.example.com
            port: 443
            tls: true
            servername: www.microsoft.com
            client-fingerprint: chrome
            network: tcp
            udp: true
            skip-cert-verify: false
          - { name: JP-Trojan, type: trojan, server: 203.0.113.20, port: 8443, sni: jp.example.com, fingerprint: firefox, udp: false }
        """
        let details = ProxyNodeDetailExtractor.extractDetails(from: yaml)
        let hk = try XCTUnwrap(details["HK-Reality"])
        XCTAssertEqual(hk.protocolType, "vless")
        XCTAssertEqual(hk.server, "edge.hk.example.com")
        XCTAssertEqual(hk.port, 443)
        XCTAssertEqual(hk.sni, "www.microsoft.com")
        XCTAssertEqual(hk.tls, true)
        XCTAssertEqual(hk.fingerprint, "chrome")
        XCTAssertEqual(hk.udp, true)

        let jp = try XCTUnwrap(details["JP-Trojan"])
        XCTAssertEqual(jp.server, "203.0.113.20")
        XCTAssertEqual(jp.port, 8443)
        XCTAssertEqual(jp.sni, "jp.example.com")
        XCTAssertEqual(jp.fingerprint, "firefox")
        XCTAssertEqual(jp.udp, false)
    }

    func testRuleHitCountTrackerDeduplicatesByConnectionIDAndTracksLastHit() {
        var tracker = RuleHitCountTracker(maxTrackedConnectionIDs: 128)
        let t1 = Date(timeIntervalSince1970: 1_700_000_000)
        let t2 = Date(timeIntervalSince1970: 1_700_000_010)

        tracker.record(connections: [
            (id: "c1", rule: "DOMAIN-SUFFIX,google.com"),
            (id: "c2", rule: "DOMAIN-SUFFIX,google.com"),
            (id: "c3", rule: "MATCH"),
        ], at: t1)
        // Re-observing c1 and c2 in next poll must not double-count.
        tracker.record(connections: [
            (id: "c1", rule: "DOMAIN-SUFFIX,google.com"),
            (id: "c2", rule: "DOMAIN-SUFFIX,google.com"),
            (id: "c4", rule: "DOMAIN-SUFFIX,google.com"),
        ], at: t2)

        let googleStat = tracker.stat(forRule: "DOMAIN-SUFFIX,google.com")
        XCTAssertEqual(googleStat?.hitCount, 3)
        XCTAssertEqual(googleStat?.lastHitAt, t2)
        XCTAssertEqual(tracker.stat(forRule: "MATCH")?.hitCount, 1)

        tracker.reset()
        XCTAssertNil(tracker.stat(forRule: "MATCH"))
    }

    func testRuleHitCountTrackerPreservesActiveFlowsWithoutCascadeEviction() {
        var tracker = RuleHitCountTracker(maxTrackedConnectionIDs: 128)
        let permanent: [(id: String, rule: String)] = (0..<100).map {
            (id: "live-\($0)", rule: "DOMAIN-SUFFIX,live\($0).example")
        }
        for tick in 1...250 {
            var batch = permanent
            batch.append((id: "ephemeral-\(tick)", rule: "MATCH"))
            tracker.record(connections: batch)
        }
        XCTAssertEqual(tracker.stat(forRule: "DOMAIN-SUFFIX,live0.example")?.hitCount, 1)
        XCTAssertEqual(tracker.stat(forRule: "DOMAIN-SUFFIX,live99.example")?.hitCount, 1)
        XCTAssertEqual(tracker.stat(forRule: "MATCH")?.hitCount, 250)
        XCTAssertLessThanOrEqual(tracker.trackedConnectionCount, 192)
    }

    func testRuleHitCountTrackerNormalizeRuleKeyFastPathMatchesLegacySemantics() {
        XCTAssertEqual(RuleHitCountTracker.normalizeRuleKey("  domain-suffix , Example.COM , Proxy "), "DOMAIN-SUFFIX,example.com")
        XCTAssertEqual(RuleHitCountTracker.normalizeRuleKey(" match "), "MATCH")
        XCTAssertEqual(RuleHitCountTracker.normalizeRuleKey(kind: "Domain-Suffix", payload: "Example.COM"), "DOMAIN-SUFFIX,example.com")
        XCTAssertEqual(RuleHitCountTracker.normalizeRuleKey(kind: "MATCH", payload: ""), "MATCH")
        XCTAssertEqual(RuleHitCountTracker.normalizeRuleKey(kind: "MATCH", payload: nil), "MATCH")
    }

    func testConnectionsExporterFormatsRFC4180CSVAndJSON() throws {
        let rows = [
            ConnectionExportRow(
                id: "conn-1",
                host: "api.example.com",
                destinationIP: "1.1.1.1",
                destinationPort: 443,
                network: "tcp",
                rule: "DOMAIN-SUFFIX,example.com",
                proxyChain: "Proxy -> HK-01",
                processName: "curl",
                uploadBytes: 512,
                downloadBytes: 2048
            )
        ]
        let csv = ConnectionsExporter.exportCSV(rows)
        XCTAssertTrue(csv.contains("\"DOMAIN-SUFFIX,example.com\""))
        XCTAssertTrue(csv.contains("api.example.com"))

        let jsonData = try ConnectionsExporter.exportJSON(rows)
        let decoded = try JSONDecoder().decode([ConnectionExportRow].self, from: jsonData)
        XCTAssertEqual(decoded, rows)
    }

    func testGlobalShortcutSupportsCustomRecordedBindingAndPerKeyConflictIsolation() throws {
        var prefs = GlobalShortcutPreferences(isEnabled: true)
        let custom = GlobalShortcutCustomBinding(
            keyCode: 35, // 'P'
            carbonModifiers: 0x0100 | 0x0200, // Cmd + Shift
            displayTitle: "⌘⇧P"
        )
        prefs.setCustomBinding(custom, for: .toggleConnection)
        XCTAssertEqual(prefs.effectiveDisplayTitle(for: .toggleConnection), "⌘⇧P")
        XCTAssertEqual(prefs.customBindings[.toggleConnection], custom)

        let encoded = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(GlobalShortcutPreferences.self, from: encoded)
        XCTAssertEqual(decoded.customBindings[.toggleConnection], custom)
    }

    func testStartupBehaviorPreferencesRoundTrip() {
        let suiteName = "Phase2Startup-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertFalse(StartupBehaviorPreferences.launchSilentlyInMenuBar(in: defaults))
        XCTAssertFalse(StartupBehaviorPreferences.autoConnectOnLaunch(in: defaults))

        StartupBehaviorPreferences.setLaunchSilentlyInMenuBar(true, in: defaults)
        StartupBehaviorPreferences.setAutoConnectOnLaunch(true, in: defaults)

        XCTAssertTrue(StartupBehaviorPreferences.launchSilentlyInMenuBar(in: defaults))
        XCTAssertTrue(StartupBehaviorPreferences.autoConnectOnLaunch(in: defaults))
    }
}
