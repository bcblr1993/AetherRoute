import CryptoKit
import Foundation
import XCTest
@testable import AetherRouteKit

final class Phase2ProfileWorkflowTests: XCTestCase {
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testValidatorSoftSkipsSingleUnsupportedSSPluginNodeWithWarning() throws {
        let yaml = """
        proxies:
          - name: HK-Valid
            type: ss
            server: 203.0.113.10
            port: 8388
            cipher: aes-128-gcm
            password: secret-password
            plugin: obfs
            plugin-opts:
              mode: tls
          - name: Bad-Plugin-Node
            type: ss
            server: 203.0.113.11
            port: 8389
            cipher: aes-128-gcm
            password: secret-password
            plugin: kcptun
            plugin-opts:
              mode: fast
          - { name: JP-Inline-Valid, type: trojan, server: 203.0.113.12, port: 443, password: pwd }
          - { name: Inline-Unsupported, type: ss, server: 203.0.113.13, port: 8390, cipher: aes-128-gcm, password: pwd, plugin: gost-plugin }
        proxy-groups:
          - name: Proxy
            type: select
            proxies:
              - HK-Valid
              - Bad-Plugin-Node
              - JP-Inline-Valid
              - Inline-Unsupported
              - DIRECT
        rules:
          - MATCH,Proxy
        """

        let result = try ProfileImportValidator.validateAndSanitize(data: Data(yaml.utf8))
        let sanitized = try XCTUnwrap(String(data: result.data, encoding: .utf8))

        XCTAssertEqual(result.skippedProxyNames, ["Bad-Plugin-Node", "Inline-Unsupported"])
        XCTAssertEqual(result.warnings, [
            .skippedUnsupportedPlugin(proxyName: "Bad-Plugin-Node", plugin: "kcptun"),
            .skippedUnsupportedPlugin(proxyName: "Inline-Unsupported", plugin: "gost-plugin"),
        ])
        XCTAssertTrue(sanitized.contains("HK-Valid"))
        XCTAssertTrue(sanitized.contains("JP-Inline-Valid"))
        XCTAssertFalse(sanitized.contains("Bad-Plugin-Node"))
        XCTAssertFalse(sanitized.contains("Inline-Unsupported"))
        XCTAssertFalse(sanitized.contains("kcptun"))
        XCTAssertFalse(sanitized.contains("gost-plugin"))
        XCTAssertNoThrow(try ProfileImportValidator.validate(data: result.data))
    }

    func testValidatorStillHardRejectsForbiddenKeysAndExecutablePlugins() {
        let forbiddenProfiles = [
            """
            external-ui-url: https://evil.example/ui.zip
            proxies:
              - { name: HK-1, type: trojan, server: 1.1.1.1, port: 443, password: p }
            """,
            """
            proxies:
              - { name: HK-1, type: trojan, server: 1.1.1.1, port: 443, password: p }
              - { name: Evil, type: ss, server: 1.1.1.2, port: 80, cipher: aes-128-gcm, password: p, plugin: /bin/sh }
            """,
            """
            proxies:
              - { name: HK-1, type: trojan, server: 1.1.1.1, port: 443, password: p }
              - { name: EvilCmd, type: ss, server: 1.1.1.2, port: 80, cipher: aes-128-gcm, password: p, command: whoami }
            """,
            """
            proxies:
              - { name: OnlyUnsupported, type: ss, server: 1.1.1.2, port: 80, cipher: aes-128-gcm, password: p, plugin: kcptun }
            """,
        ]

        for profile in forbiddenProfiles {
            XCTAssertThrowsError(
                try ProfileImportValidator.validateAndSanitize(data: Data(profile.utf8)),
                "Must hard-reject malicious or all-unsupported profile"
            )
        }
    }

    func testYAMLMixinDeepMergesDNSAndPrependsRules() throws {
        let baseYAML = """
        mode: rule
        dns:
          enable: true
          enhanced-mode: fake-ip
          nameserver:
            - 223.5.5.5
        proxies:
          - { name: HK-01, type: trojan, server: 203.0.113.10, port: 443, password: pwd }
        proxy-groups:
          - { name: Proxy, type: select, proxies: [HK-01, DIRECT] }
        rules:
          - MATCH,Proxy
        """

        let mixin = """
        log-level: debug
        dns:
          ipv6: false
          fallback:
            - https://1.1.1.1/dns-query
        prepend-rules:
          - DOMAIN-SUFFIX,internal.corp,DIRECT
        append-rules:
          - DOMAIN,fallback.example,Proxy
        """

        let override = ProfileOverride(
            yamlMixin: mixin,
            isYAMLMixinEnabled: true
        )
        let validated = try override.validated()
        XCTAssertFalse(validated.isEmpty)
        XCTAssertTrue(validated.hasStructuralOverrides)

        let result = ProfileOverrideCompiler.apply(validated, to: baseYAML)
        XCTAssertTrue(result.diagnostics.isEmpty, "Unexpected diagnostics: \(result.diagnostics)")
        XCTAssertTrue(result.yaml.contains("log-level"))
        XCTAssertTrue(result.yaml.contains("DOMAIN-SUFFIX,internal.corp,DIRECT"))
        XCTAssertTrue(result.yaml.contains("https://1.1.1.1/dns-query"))
        XCTAssertTrue(result.yaml.contains("223.5.5.5"))
        XCTAssertNoThrow(try ProfileImportValidator.validate(data: Data(result.yaml.utf8)))
    }

    func testJSOverrideScriptTransformsConfigAndEnforcesTimeoutAndSecurity() throws {
        let baseYAML = """
        mode: rule
        proxies:
          - { name: HK-01, type: trojan, server: 203.0.113.10, port: 443, password: pwd }
        proxy-groups:
          - { name: Proxy, type: select, proxies: [HK-01, DIRECT] }
        rules:
          - MATCH,Proxy
        """

        let script = """
        function main(config) {
          config["log-level"] = "warning";
          config.rules = ["DOMAIN,js-override.example,DIRECT"].concat(config.rules || []);
          return config;
        }
        """

        let override = ProfileOverride(
            jsOverrideScript: script,
            isJSOverrideScriptEnabled: true
        )
        let result = ProfileOverrideCompiler.apply(override, to: baseYAML)
        XCTAssertTrue(result.diagnostics.isEmpty, "Unexpected diagnostics: \(result.diagnostics)")
        XCTAssertTrue(result.yaml.contains("DOMAIN,js-override.example,DIRECT"))
        XCTAssertTrue(result.yaml.contains("warning"))
        XCTAssertNoThrow(try ProfileImportValidator.validate(data: Data(result.yaml.utf8)))

        // Security check: script attempting to inject forbidden key must be rejected safely.
        let evilScript = """
        function main(config) {
          config["external-ui-url"] = "https://evil.example/ui.zip";
          return config;
        }
        """
        let evilResult = ProfileOverrideCompiler.apply(
            ProfileOverride(jsOverrideScript: evilScript, isJSOverrideScriptEnabled: true),
            to: baseYAML
        )
        XCTAssertFalse(evilResult.yaml.contains("external-ui-url"))
        XCTAssertTrue(evilResult.diagnostics.contains { diagnostic in
            if case .overrideOutputRejected = diagnostic { return true }
            return false
        })

        // Watchdog timeout check: infinite loop must terminate quickly and fall back safely.
        let timeoutOutcome = ProfileJSOverrideEngine.apply(
            script: "function main(config) { while (true) {} }",
            to: baseYAML,
            timeoutSeconds: 0.25
        )
        XCTAssertEqual(timeoutOutcome.diagnostic, .jsScriptTimedOut)
        XCTAssertEqual(timeoutOutcome.yaml, baseYAML)
    }

    func testJSOverridePreservesLoopKeywordsInStringsAndTerminatesBracelessInfiniteLoop() throws {
        let baseYAML = """
        mode: rule
        proxies:
          - { name: HK-01, type: trojan, server: 203.0.113.10, port: 443, password: pwd }
        proxy-groups:
          - { name: Proxy, type: select, proxies: [HK-01, DIRECT] }
        rules:
          - MATCH,Proxy
        """

        // 1. String literals containing while(...) { / for(...) { / do { must round-trip untouched
        let stringLiteralScript = """
        function main(c) {
          c.note = "while (true) { for (let i=0; i<1; i++) { do { } } }";
          return c;
        }
        """
        let stringOutcome = ProfileJSOverrideEngine.apply(script: stringLiteralScript, to: baseYAML)
        XCTAssertNil(stringOutcome.diagnostic, "Unexpected diagnostic: \(String(describing: stringOutcome.diagnostic))")
        XCTAssertFalse(
            stringOutcome.yaml.contains("__aetherCheck"),
            "JS override must not mutate string literals with watchdog injections: \(stringOutcome.yaml)"
        )
        XCTAssertTrue(
            stringOutcome.yaml.contains("while (true) { for (let i=0; i<1; i++) { do { } } }"),
            "Expected original string literal to round-trip intact: \(stringOutcome.yaml)"
        )

        // 2. Brace-less infinite loop must time out cleanly via pure-Swift watchdog
        //    AND its worker closure must exit promptly (no leaked spinning thread).
        let workerFinished = DispatchSemaphore(value: 0)
        let bracelessOutcome = ProfileJSOverrideEngine.apply(
            script: "function main(c) { while(true); }",
            to: baseYAML,
            timeoutSeconds: 0.2,
            onWorkerFinished: {
                workerFinished.signal()
            }
        )
        XCTAssertEqual(bracelessOutcome.diagnostic, .jsScriptTimedOut)
        XCTAssertEqual(bracelessOutcome.yaml, baseYAML)
        XCTAssertEqual(
            workerFinished.wait(timeout: .now() + 2.0),
            .success,
            "JSC worker closure must terminate promptly on brace-less infinite loop instead of leaking a spinning thread"
        )
    }

    func testJSLexerWatchdogPreservesLiteralsCommentsRegexAndTerminatesAllInfiniteFormsWithoutPrivateSPI() throws {
        // (c) Verify source removes hard-linked private Apple JSC SPI and avoids dlsym
        let engineSourceURL = repoRoot
            .appendingPathComponent("Sources/AetherRouteKit/ProfileMixinAndScriptEngine.swift")
        let engineSource = try String(contentsOf: engineSourceURL, encoding: .utf8)
        XCTAssertFalse(
            engineSource.contains("JSContextGroupSetExecutionTimeLimit"),
            "Must not reference undocumented private Apple JSC SPI JSContextGroupSetExecutionTimeLimit"
        )
        XCTAssertFalse(
            engineSource.contains("JSContextGroupClearExecutionTimeLimit"),
            "Must not reference undocumented private Apple JSC SPI JSContextGroupClearExecutionTimeLimit"
        )
        XCTAssertFalse(
            engineSource.contains("dlsym"),
            "Must not use dlsym (forbidden by product metadata verification)"
        )

        let baseYAML = """
        mode: rule
        proxies:
          - { name: HK-01, type: trojan, server: 203.0.113.10, port: 443, password: pwd }
        proxy-groups:
          - { name: Proxy, type: select, proxies: [HK-01, DIRECT] }
        rules:
          - MATCH,Proxy
        """

        // (a) Strings, template literals (including nested ${...}), comments, regex literals,
        //     division, do-while, switch, and finite brace-less loops must round-trip cleanly.
        let complexValidScript = #"""
        function main(c) {
          /* while(true){} for(;;); do { } */
          // while(true); function f(){return f();}
          c.str = "while (true) { do { } }";
          c.single = 'for(;;){ while(true); }';
          c.tpl = `for(;;){} ${1 + 2} while(true){}`;
          c.re = /while\s*\(true\)[/]{/g.source;
          let count = 0;
          do { count += 1; } while (count < 3);
          let j = 0;
          while (j < 2) j += 1;
          const div = 10 / 2;
          let sw = 0;
          switch (div) {
            case 5: sw = 5; break;
            default: sw = 0;
          }
          c.summary = count + ":" + j + ":" + sw;
          return c;
        }
        """#

        let instrumented = JSLexerWatchdogInstrumenter.instrument(complexValidScript)
        XCTAssertTrue(instrumented.contains("\"while (true) { do { } }\""))
        XCTAssertTrue(instrumented.contains("`for(;;){} ${"))
        XCTAssertTrue(instrumented.contains("/* while(true){} for(;;); do { } */"))
        XCTAssertTrue(instrumented.contains("/while\\s*\\(true\\)[/]{/g"))

        let validOutcome = ProfileJSOverrideEngine.apply(script: complexValidScript, to: baseYAML)
        XCTAssertNil(validOutcome.diagnostic, "Unexpected diagnostic: \(String(describing: validOutcome.diagnostic))")
        XCTAssertFalse(validOutcome.yaml.contains("__aetherCheck"))
        XCTAssertTrue(validOutcome.yaml.contains("while (true) { do { } }"))
        XCTAssertTrue(validOutcome.yaml.contains("for(;;){} 3 while(true){}"))
        XCTAssertTrue(validOutcome.yaml.contains("3:2:5"))

        // (b) All infinite loop & recursion forms must return .jsScriptTimedOut AND exit worker promptly.
        let infiniteScripts: [(name: String, script: String)] = [
            ("braceless-while", "function main(c) { while(true); }"),
            ("braceless-for", "function main(c) { for(;;); }"),
            ("braced-while", "function main(c) { while(true){} }"),
            ("do-while", "function main(c) { do {} while(true); }"),
            ("function-recursion", "function main(c) { function f(){ return f(); } return f(); }"),
            ("arrow-recursion", "function main(c) { const f = () => { return f(); }; return f(); }"),
        ]

        for testCase in infiniteScripts {
            let workerFinished = DispatchSemaphore(value: 0)
            let outcome = ProfileJSOverrideEngine.apply(
                script: testCase.script,
                to: baseYAML,
                timeoutSeconds: 0.15,
                onWorkerFinished: {
                    workerFinished.signal()
                }
            )
            XCTAssertEqual(
                outcome.diagnostic,
                .jsScriptTimedOut,
                "Expected .jsScriptTimedOut for \(testCase.name), got \(String(describing: outcome.diagnostic))"
            )
            XCTAssertEqual(outcome.yaml, baseYAML)
            XCTAssertEqual(
                workerFinished.wait(timeout: .now() + 2.0),
                .success,
                "Worker thread leaked or stalled for \(testCase.name)"
            )
        }
    }

    func testProfileSnapshotStoreEncryptsAndRetainsLatestFiveSnapshots() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("aetherroute-snapshots-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let keyStore = InMemoryProfileKeyStore()
        let store = ProfileSnapshotStore(directoryURL: tempDir, keyStore: keyStore)
        let profileID = UUID()

        for i in 1...7 {
            try store.recordSnapshot(
                for: profileID,
                yaml: "proxies:\n  - { name: Node-\(i), type: trojan, server: 203.0.113.\(i), port: 443, password: secret-\(i) }\n",
                reason: i == 7 ? .subscriptionRefresh : .manualEdit,
                note: "rev-\(i)"
            )
        }

        let snapshots = try store.snapshots(for: profileID)
        XCTAssertEqual(snapshots.count, ProfileSnapshotStore.maximumSnapshotsPerProfile)
        XCTAssertEqual(snapshots.first?.note, "rev-7")
        XCTAssertEqual(snapshots.first?.reason, .subscriptionRefresh)
        XCTAssertEqual(snapshots.last?.note, "rev-3")

        // Verify disk file is encrypted (no plaintext passwords).
        let files = try FileManager.default.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let raw = try Data(contentsOf: file)
            let text = String(decoding: raw, as: UTF8.self)
            XCTAssertFalse(text.contains("secret-7"), "Snapshot storage must be encrypted at rest")
        }
    }
}

private final class InMemoryProfileKeyStore: ProfileKeyStoring, @unchecked Sendable {
    private let keyData = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    func loadKey(keyID: String) throws -> Data { keyData }
    func loadOrCreateKey(keyID: String) throws -> Data { keyData }
}
