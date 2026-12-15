import Foundation
import XCTest
@testable import AetherRouteKit

final class Phase3EcosystemAndMITMTests: XCTestCase {
    // MARK: - 1. External Ecosystem Importer (Surge .sgmodule / Stash .stoverride / sing-box JSON / full Surge .conf)

    func testParseSurgeModuleExtractsAllSectionsAndReport() throws {
        let sgmodule = """
        #!name=YouTube AdBlock & Header Tools
        #!desc=Blocks ads and rewrites test headers
        [Rule]
        DOMAIN-SUFFIX,ads.example.com,REJECT
        IP-CIDR,198.51.100.0/24,DIRECT,no-resolve
        URL-REGEX,^https://unsupported\\.example\\.com/ad,REJECT

        [URL Rewrite]
        ^https?://old\\.example\\.com/(.*) https://new.example.com/$1 307
        ^https?://legacy\\.example\\.com/(.*) https://legacy2.example.com/$1 302
        ^https?://ads\\.example\\.com/banner - reject-200
        ^https?://ads\\.example\\.com/json - reject-dict

        [Header Rewrite]
        http-request ^https://api\\.example\\.com/ header-add X-Client-Tag AetherRoute
        http-response ^https://api\\.example\\.com/ header-replace Cache-Control max-age=0

        [MITM]
        hostname = %APPEND% api.example.com, *.ads.example.com, -excluded.example.com

        [Script]
        RewriteResp = type=http-response,pattern=^https://api\\.example\\.com/v1,requires-body=1,timeout=800,script-path=https://scripts.example.com/rewrite.js

        [Host]
        api.local.test = 192.0.2.10
        """

        let module = try ExternalEcosystemImporter.parseSurgeModule(sgmodule)
        XCTAssertEqual(module.sourceFormat, .surgeModule)
        XCTAssertEqual(module.name, "YouTube AdBlock & Header Tools")
        XCTAssertEqual(module.description, "Blocks ads and rewrites test headers")
        XCTAssertEqual(module.rules, [
            "DOMAIN-SUFFIX,ads.example.com,REJECT",
            "IP-CIDR,198.51.100.0/24,DIRECT,no-resolve",
        ])
        XCTAssertEqual(module.hosts["api.local.test"], "192.0.2.10")
        XCTAssertEqual(module.mitmHostnames, ["api.example.com", "*.ads.example.com"])
        XCTAssertEqual(module.excludedMITMHostnames, ["excluded.example.com"])
        XCTAssertEqual(module.urlRewrites.count, 4)
        XCTAssertEqual(module.urlRewrites[0].mode, .redirect307)
        XCTAssertEqual(module.urlRewrites[1].mode, .redirect302)
        XCTAssertEqual(module.urlRewrites[2].mode, .reject200)
        XCTAssertEqual(module.urlRewrites[3].mode, .rejectDict)
        XCTAssertEqual(module.headerRewrites.count, 2)
        XCTAssertEqual(module.headerRewrites[0].scope, .requestHeader)
        XCTAssertEqual(module.headerRewrites[0].headerName, "X-Client-Tag")
        XCTAssertEqual(module.headerRewrites[1].scope, .responseHeader)
        XCTAssertEqual(module.headerRewrites[1].headerName, "Cache-Control")
        XCTAssertEqual(module.scripts.count, 1)
        XCTAssertEqual(module.scripts[0].name, "RewriteResp")
        XCTAssertEqual(module.scripts[0].hook, .httpResponse)
        XCTAssertEqual(module.scripts[0].timeoutMs, 800)
        XCTAssertEqual(module.report.sourceFormat, .surgeModule)
        XCTAssertEqual(module.report.convertedRuleCount, 2)
        XCTAssertEqual(module.report.convertedURLRewriteCount, 4)
        XCTAssertEqual(module.report.convertedHeaderRewriteCount, 2)
        XCTAssertEqual(module.report.convertedMITMHostCount, 2)
        XCTAssertEqual(module.report.convertedHostCount, 1)
        XCTAssertEqual(module.report.convertedScriptCount, 1)
        XCTAssertGreaterThanOrEqual(module.report.skippedCount, 1)
    }

    func testParseStashOverrideExtractsRulesHTTPDNSHosts() throws {
        let stoverride = """
        name: Stash Demo Override
        desc: Demo Stash YAML override
        rules:
          - DOMAIN-SUFFIX,tracker.example.net,REJECT
          - DOMAIN,direct.example.net,DIRECT
        hosts:
          service.internal: 198.51.100.42
        dns:
          nameserver:
            - https://dns.quad9.net/dns-query
            - 223.5.5.5
        http:
          mitm:
            - "*.api.stash.test"
            - "auth.stash.test"
          rewrite:
            - ^https://old\\.stash\\.test/(.*) https://new.stash.test/$1 307
            - ^https://ad\\.stash\\.test/ - reject-200
          script:
            - match: ^https://api\\.stash\\.test/profile
              name: stash-profile-hook
              type: response
              timeout: 600
        """

        let module = try ExternalEcosystemImporter.parseStashOverride(stoverride)
        XCTAssertEqual(module.sourceFormat, .stashOverride)
        XCTAssertEqual(module.name, "Stash Demo Override")
        XCTAssertEqual(module.description, "Demo Stash YAML override")
        XCTAssertEqual(module.rules, [
            "DOMAIN-SUFFIX,tracker.example.net,REJECT",
            "DOMAIN,direct.example.net,DIRECT",
        ])
        XCTAssertEqual(module.hosts["service.internal"], "198.51.100.42")
        XCTAssertEqual(module.dnsNameservers, ["https://dns.quad9.net/dns-query", "223.5.5.5"])
        XCTAssertEqual(module.mitmHostnames, ["*.api.stash.test", "auth.stash.test"])
        XCTAssertEqual(module.urlRewrites.count, 2)
        XCTAssertEqual(module.urlRewrites[0].mode, .redirect307)
        XCTAssertEqual(module.urlRewrites[1].mode, .reject200)
        XCTAssertEqual(module.scripts.count, 1)
        XCTAssertEqual(module.scripts[0].name, "stash-profile-hook")
        XCTAssertEqual(module.scripts[0].hook, .httpResponse)
        XCTAssertEqual(module.scripts[0].timeoutMs, 600)
    }

    func testConvertSingBoxJSONToValidClashYAMLAndReport() throws {
        let singBoxJSON = """
        {
          "log": { "level": "info" },
          "dns": {
            "servers": [
              { "tag": "cf", "address": "https://1.1.1.1/dns-query" },
              { "tag": "local", "address": "223.5.5.5" }
            ],
            "fakeip": { "enabled": true }
          },
          "inbounds": [
            { "type": "mixed", "tag": "mixed-in", "listen": "127.0.0.1", "listen_port": 7890 }
          ],
          "outbounds": [
            {
              "type": "selector",
              "tag": "Proxy",
              "outbounds": ["Auto", "HK-VLESS", "JP-SS", "direct"]
            },
            {
              "type": "urltest",
              "tag": "Auto",
              "outbounds": ["HK-VLESS", "JP-SS"],
              "url": "https://www.gstatic.com/generate_204",
              "interval": "5m"
            },
            {
              "type": "vless",
              "tag": "HK-VLESS",
              "server": "hk.example.com",
              "server_port": 443,
              "uuid": "11111111-2222-3333-4444-555555555555",
              "flow": "xtls-rprx-vision",
              "tls": {
                "enabled": true,
                "server_name": "www.cloudflare.com",
                "utls": { "enabled": true, "fingerprint": "chrome" },
                "reality": {
                  "enabled": true,
                  "public_key": "dGVzdC1wdWJsaWMta2V5LTMzLWJ5dGVzLXBhZGRpbmc",
                  "short_id": "1a2b3c4d"
                }
              }
            },
            {
              "type": "shadowsocks",
              "tag": "JP-SS",
              "server": "jp.example.com",
              "server_port": 8388,
              "method": "aes-256-gcm",
              "password": "secret-password"
            },
            { "type": "direct", "tag": "direct" },
            { "type": "block", "tag": "block" }
          ],
          "route": {
            "rules": [
              { "domain_suffix": ["cn", "baidu.com"], "outbound": "direct" },
              { "ip_cidr": ["192.168.0.0/16"], "outbound": "direct" },
              { "geosite": ["category-ads-all"], "outbound": "block" }
            ],
            "final": "Proxy"
          }
        }
        """

        let normalized = try SubscriptionPayloadNormalizer.normalizeWithReport(Data(singBoxJSON.utf8))
        let yaml = try XCTUnwrap(String(data: normalized.data, encoding: .utf8))
        try ProfileImportValidator.validate(data: normalized.data)
        XCTAssertTrue(yaml.contains("HK-VLESS"))
        XCTAssertTrue(yaml.contains("JP-SS"))
        XCTAssertTrue(yaml.contains("Proxy"))
        XCTAssertTrue(yaml.contains("Auto"))
        XCTAssertTrue(yaml.contains("DOMAIN-SUFFIX,cn,DIRECT"))
        XCTAssertTrue(yaml.contains("IP-CIDR,192.168.0.0/16,DIRECT"))
        XCTAssertTrue(yaml.contains("GEOSITE,category-ads-all,REJECT"))
        XCTAssertTrue(yaml.contains("MATCH,Proxy"))
        XCTAssertTrue(yaml.contains("enhanced-mode: fake-ip"))

        let report = try XCTUnwrap(normalized.report.migrationReport)
        XCTAssertEqual(report.sourceFormat, .singBoxJSON)
        XCTAssertEqual(report.convertedNodeCount, 2)
        XCTAssertEqual(report.convertedGroupCount, 2)
        XCTAssertGreaterThanOrEqual(report.convertedRuleCount, 4)
    }

    func testFullSurgeConfPreservesGroupsRulesHostsAndReportsMITM() throws {
        let surgeConf = """
        [General]
        loglevel = notify

        [Proxy]
        HK-01 = trojan, hk.example.com, 443, password=secret-pass, sni=hk.example.com
        US-01 = ss, us.example.com, 8388, encrypt-method=aes-256-gcm, password=ss-pass

        [Proxy Group]
        Proxy = select, Auto, HK-01, US-01, DIRECT
        Auto = url-test, HK-01, US-01, url=http://www.gstatic.com/generate_204, interval=300

        [Rule]
        DOMAIN-SUFFIX,google.com,Proxy
        DOMAIN,direct.example.org,DIRECT
        IP-CIDR,10.0.0.0/8,DIRECT,no-resolve
        FINAL,Proxy

        [Host]
        nas.home = 192.168.1.50

        [URL Rewrite]
        ^https?://old\\.surge\\.test/(.*) https://new.surge.test/$1 307

        [MITM]
        hostname = %APPEND% api.surge.test
        """

        let normalized = try SubscriptionPayloadNormalizer.normalizeWithReport(Data(surgeConf.utf8))
        let yaml = try XCTUnwrap(String(data: normalized.data, encoding: .utf8))
        try ProfileImportValidator.validate(data: normalized.data)
        XCTAssertTrue(yaml.contains("HK-01"))
        XCTAssertTrue(yaml.contains("US-01"))
        XCTAssertTrue(yaml.contains("name: Proxy") || yaml.contains("name: \"Proxy\""))
        XCTAssertTrue(yaml.contains("type: url-test"))
        XCTAssertTrue(yaml.contains("DOMAIN-SUFFIX,google.com,Proxy"))
        XCTAssertTrue(yaml.contains("MATCH,Proxy"))
        XCTAssertTrue(yaml.contains("nas.home"))

        let report = try XCTUnwrap(normalized.report.migrationReport)
        XCTAssertEqual(report.sourceFormat, .surgeConf)
        XCTAssertEqual(report.convertedNodeCount, 2)
        XCTAssertEqual(report.convertedGroupCount, 2)
        XCTAssertEqual(report.convertedRuleCount, 4)
        XCTAssertEqual(report.convertedHostCount, 1)
        XCTAssertEqual(report.convertedURLRewriteCount, 1)
        XCTAssertEqual(report.convertedMITMHostCount, 1)
    }

    // MARK: - 2. MITM Workbench Models (307, Static Mock, Map Local, Breakpoint, JSON Inspector)

    func testMITMConfigurationExtendedRulesValidationAndSerialization() throws {
        let tempFixture = FileManager.default.temporaryDirectory
            .appendingPathComponent("aetherroute-phase3-fixture-\(UUID().uuidString).json")
        try "{\"ok\":true}".write(to: tempFixture, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tempFixture) }

        let config = MITMConfiguration(
            isEnabled: true,
            hostPatterns: ["api.example.com"],
            urlRewrites: [
                MITMURLRewriteRule(
                    pattern: "^https://api\\.example\\.com/v1/(.*)$",
                    replacement: "https://api.example.com/v2/$1",
                    mode: .redirect307
                ),
            ],
            staticMocks: [
                MITMStaticMockRule(
                    name: "Mock User",
                    urlPattern: "^https://api\\.example\\.com/me$",
                    method: "GET",
                    statusCode: 200,
                    responseHeaders: ["Content-Type": "application/json"],
                    responseBody: "{\"ok\":true}"
                ),
            ],
            mapLocalRules: [
                MITMMapLocalRule(
                    name: "Local Fixture",
                    urlPattern: "^https://api\\.example\\.com/config\\.json$",
                    localFilePath: tempFixture.path,
                    contentType: "application/json",
                    statusCode: 200
                ),
            ],
            breakpoints: [
                MITMBreakpointRule(
                    name: "Pause Login",
                    urlPattern: "^https://api\\.example\\.com/login$",
                    method: "POST",
                    phase: .both
                ),
            ]
        )

        let validated = try config.validated()
        XCTAssertEqual(validated.urlRewrites.first?.mode, .redirect307)
        XCTAssertEqual(validated.staticMocks.count, 1)
        XCTAssertEqual(validated.mapLocalRules.count, 1)
        XCTAssertEqual(validated.breakpoints.count, 1)

        let coreData = try validated.corePayloadData(caCertPEM: "CERT", caKeyPEM: "KEY")
        let coreObj = try XCTUnwrap(JSONSerialization.jsonObject(with: coreData) as? [String: Any])
        XCTAssertNil(coreObj["staticMocks"])
        XCTAssertNil(coreObj["mapLocalRules"])
        XCTAssertNil(coreObj["breakpoints"])
        XCTAssertEqual((coreObj["urlRewrites"] as? [[String: Any]])?.count, 3)

        // Backwards compatibility: v1 JSON without staticMocks/mapLocalRules/breakpoints decodes cleanly
        let legacyJSON = """
        {"version":1,"isEnabled":false,"hostPatterns":["a.com"],"bypassHosts":["localhost"],"urlRewrites":[],"headerBodyRewrites":[],"scripts":[]}
        """
        let decodedLegacy = try JSONDecoder().decode(MITMConfiguration.self, from: Data(legacyJSON.utf8))
        XCTAssertTrue(decodedLegacy.staticMocks.isEmpty)
        XCTAssertTrue(decodedLegacy.mapLocalRules.isEmpty)
        XCTAssertTrue(decodedLegacy.breakpoints.isEmpty)

        // Validation catches invalid status code
        var badMock = config
        badMock.staticMocks[0].statusCode = 999
        XCTAssertThrowsError(try badMock.validated())
    }

    func testMITMJSONInspectorBuildsTreeAndPrettyPrints() throws {
        let raw = "{\"user\":{\"id\":42,\"active\":true,\"tags\":[\"vip\",\"mac\"]}}"
        let pretty = try XCTUnwrap(MITMJSONInspector.prettyPrinted(raw))
        XCTAssertTrue(pretty.contains("\n"))
        XCTAssertTrue(pretty.contains("\"id\""))

        let nodes = try XCTUnwrap(MITMJSONInspector.parseTree(raw))
        XCTAssertEqual(nodes.count, 1)
        XCTAssertEqual(nodes[0].key, "user")
        XCTAssertEqual(nodes[0].children?.count, 3)

        XCTAssertNil(MITMJSONInspector.parseTree("not-json-body"))
    }

    // MARK: - 3. Unified Portable Archive v2 & Cross-Platform Cloud Sync Preferences + Conflict Copies

    func testPortableProfileArchiveV2RoundTripsCatalogRulesBypassAndProviders() throws {
        let profile = ActiveProfile(
            name: "Main",
            yaml: "mode: rule\nproxies:\n  - name: Node1\n    type: ss\n    server: 198.51.100.1\n    port: 8388\n    cipher: aes-256-gcm\n    password: test\nproxy-groups:\n  - name: Proxy\n    type: select\n    proxies:\n      - Node1\nrules:\n  - MATCH,Proxy\n"
        )
        let managed = ManagedProfile(profile: profile)
        let catalog = ProfileCatalog(activeProfileID: managed.id, profiles: [managed])
        let rules = [
            CustomRule(kind: .domainSuffix, value: "example.org", target: .direct),
        ]
        let bypass = try BypassPolicy(rules: [
            BypassRule(kind: .domainSuffix, value: "local.test"),
        ]).validated()
        let providers = [
            RuleProviderMetadata(
                name: "reject-list",
                url: URL(string: "https://rules.example.com/reject.yaml")!,
                behavior: .domain,
                format: .yaml
            ),
        ]

        let codec = PortableProfileArchiveCodec(iterationCount: 100_000)
        let sealed = try codec.seal(
            catalog: catalog,
            customRules: rules,
            bypassPolicy: bypass,
            ruleProviders: providers,
            password: "strong-password-123"
        )
        let opened = try codec.open(sealed, password: "strong-password-123")
        XCTAssertEqual(opened.formatVersion, 2)
        XCTAssertEqual(opened.catalog.profiles.count, 1)
        XCTAssertEqual(opened.customRules, rules)
        XCTAssertEqual(opened.bypassPolicy, bypass)
        XCTAssertEqual(opened.ruleProviders?.count, 1)
        XCTAssertEqual(opened.ruleProviders?.first?.name, "reject-list")
    }

    func testCloudSyncPreferencesSnapshotMergeAndConflictCopyPreservation() throws {
        XCTAssertEqual(CloudSyncPayload.preferencesStorageKey, "aetherroute.preferences.sync.v1")
        XCTAssertEqual(CloudKitSyncRecordKind.preferences.recordName, "preferences.v1")
        XCTAssertEqual(CloudKitSyncRecordKind.preferences.purpose, "preferences")

        let t1 = Date(timeIntervalSince1970: 1_700_000_100)
        let t2 = Date(timeIntervalSince1970: 1_700_000_200)
        let local = CloudSyncPreferencesSnapshot(
            updatedAt: t1,
            routingMode: "rule",
            routingModeUpdatedAt: t1,
            proxySelections: ["digestA": ["Proxy": "HK-01"]],
            proxySelectionsUpdatedAt: ["digestA": t2],
            dnsPolicies: ["digestA": DNSRuntimePolicy(resolutionMode: .fakeIP, ipv6: .disabled)],
            dnsPoliciesUpdatedAt: ["digestA": t1]
        )
        let remote = CloudSyncPreferencesSnapshot(
            updatedAt: t2,
            routingMode: "global",
            routingModeUpdatedAt: t2,
            proxySelections: ["digestA": ["Proxy": "US-01"], "digestB": ["Proxy": "JP-01"]],
            proxySelectionsUpdatedAt: ["digestA": t1, "digestB": t2],
            dnsPolicies: ["digestA": DNSRuntimePolicy(resolutionMode: .normal, ipv6: .enabled)],
            dnsPoliciesUpdatedAt: ["digestA": t2]
        )

        let merged = CloudSyncPreferencesMerge.merge(local: local, remote: remote)
        XCTAssertEqual(merged.routingMode, "global")
        XCTAssertEqual(merged.proxySelections["digestA"]?["Proxy"], "HK-01")
        XCTAssertEqual(merged.proxySelections["digestB"]?["Proxy"], "JP-01")
        XCTAssertEqual(merged.dnsPolicies["digestA"]?.resolutionMode, .normal)

        // Conflict copy preservation in ProfileCatalogStore
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("aether-conflict-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let keyStore = InMemoryProfileKeyStoreForPhase3()
        let store = ProfileCatalogStore(directoryURL: tempDir, keyStore: keyStore)
        let sharedID = UUID()
        let localProfile = ActiveProfile(
            name: "Work",
            yaml: "mode: rule\nproxies:\n  - name: LocalNode\n    type: ss\n    server: 198.51.100.1\n    port: 8388\n    cipher: aes-256-gcm\n    password: local\nproxy-groups:\n  - name: Proxy\n    type: select\n    proxies:\n      - LocalNode\nrules:\n  - MATCH,Proxy\n"
        )
        let remoteProfile = ActiveProfile(
            name: "Work",
            yaml: "mode: rule\nproxies:\n  - name: RemoteNode\n    type: ss\n    server: 198.51.100.2\n    port: 8388\n    cipher: aes-256-gcm\n    password: remote\nproxy-groups:\n  - name: Proxy\n    type: select\n    proxies:\n      - RemoteNode\nrules:\n  - MATCH,Proxy\n"
        )

        _ = try store.reconcileCloudSync(
            ProfileCatalog(
                activeProfileID: sharedID,
                profiles: [ManagedProfile(id: sharedID, profile: localProfile, updatedAt: t1)]
            )
        )

        let outcome = try store.reconcileCloudSyncWithConflicts(
            ProfileCatalog(
                activeProfileID: sharedID,
                profiles: [ManagedProfile(id: sharedID, profile: remoteProfile, updatedAt: t2)]
            ),
            sourceDeviceName: "iPhone"
        )

        XCTAssertEqual(outcome.conflicts.count, 1)
        XCTAssertEqual(outcome.catalog.profiles.count, 2)
        XCTAssertEqual(outcome.catalog.profiles.first(where: { $0.id == sharedID })?.profile.yaml, remoteProfile.yaml)
        let conflictCopy = try XCTUnwrap(outcome.catalog.profiles.first(where: { $0.id != sharedID }))
        XCTAssertEqual(conflictCopy.profile.yaml, localProfile.yaml)
        XCTAssertEqual(outcome.conflicts[0].originalProfileID, sharedID)
        XCTAssertEqual(outcome.conflicts[0].conflictCopyProfileID, conflictCopy.id)
        XCTAssertEqual(outcome.conflicts[0].sourceDeviceName, "iPhone")

        // Idempotent: re-running same remote catalog does not create another conflict copy
        let secondOutcome = try store.reconcileCloudSyncWithConflicts(
            ProfileCatalog(
                activeProfileID: sharedID,
                profiles: [ManagedProfile(id: sharedID, profile: remoteProfile, updatedAt: t2)]
            ),
            sourceDeviceName: "iPhone"
        )
        XCTAssertTrue(secondOutcome.conflicts.isEmpty)
        XCTAssertEqual(secondOutcome.catalog.profiles.count, 2)
    }

    func testKernelDNSQueryStreamIngestDeduplicatesAndIndexesFakeIP() throws {
        let json = """
        [
          {
            "id": 10,
            "timestampUnixMs": 1733500000000,
            "domain": "api.openai.com",
            "qtype": "A",
            "upstream": "1.1.1.1",
            "latencyMs": 14,
            "status": "fakeip",
            "answerSummary": "198.18.0.42"
          },
          {
            "id": 11,
            "timestampUnixMs": 1733500001000,
            "domain": "blocked.ads.example",
            "qtype": "AAAA",
            "upstream": "Rule Policy",
            "latencyMs": 0,
            "status": "rejected",
            "answerSummary": "REJECT"
          }
        ]
        """
        let events = try JSONDecoder().decode([KernelDNSQueryEvent].self, from: Data(json.utf8))
        XCTAssertEqual(events.count, 2)

        var store = DNSRecentQueryStore()
        store.ingestKernelEvents(events)
        XCTAssertEqual(store.count, 2)
        XCTAssertEqual(store.entries.first?.domain, "blocked.ads.example")
        XCTAssertEqual(store.entries.first?.kind, .rejected)
        XCTAssertEqual(store.entries.first?.queryType, .aaaa)

        let reverse = try XCTUnwrap(store.reverseLookup(fakeIP: "198.18.0.42"))
        XCTAssertEqual(reverse.domain, "api.openai.com")

        // Re-ingesting the same IDs must deduplicate cleanly
        store.ingestKernelEvents(events)
        XCTAssertEqual(store.count, 2)

        // Clearing updates kernel watermark so old IDs do not return on next poll
        store.clear()
        store.ingestKernelEvents(events)
        XCTAssertEqual(store.count, 0)
    }

    func testProviderMessageCodecRoundTripsDNSQueriesAndMITMNotifications() throws {
        let dnsReq = try ProxySelectionProviderMessageCodec.encode(request: .dnsQueries)
        XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeRequest(dnsReq), .dnsQueries)

        let notifReq = try ProxySelectionProviderMessageCodec.encode(request: .mitmNotifications)
        XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeRequest(notifReq), .mitmNotifications)

        let payload = Data(#"[{"id":1,"timestampUnixMs":1733500000000,"scriptName":"demo","title":"Hi","subtitle":"","body":"OK"}]"#.utf8)
        let notifResp = try ProxySelectionProviderMessageCodec.encode(response: .mitmNotifications(payload))
        XCTAssertEqual(try ProxySelectionProviderMessageCodec.decodeResponse(notifResp), .mitmNotifications(payload))

        let decoded = try JSONDecoder().decode([MITMScriptNotification].self, from: payload)
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded.first?.scriptName, "demo")
    }
}

private final class InMemoryProfileKeyStoreForPhase3: ProfileKeyStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: Data] = [:]

    func loadKey(keyID: String) throws -> Data {
        lock.lock()
        defer { lock.unlock() }
        guard let data = storage[keyID] else { throw ProfileKeyStoreError.keyNotFound }
        return data
    }

    func loadOrCreateKey(keyID: String) throws -> Data {
        lock.lock()
        defer { lock.unlock() }
        if let existing = storage[keyID] { return existing }
        let key = Data((0..<32).map { UInt8(($0 * 17 + 5) & 0xFF) })
        storage[keyID] = key
        return key
    }

    func saveKey(_ key: Data, keyID: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[keyID] = key
    }

    func deleteKey(keyID: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: keyID)
    }
}
