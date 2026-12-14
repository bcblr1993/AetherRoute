import Foundation
import Security
import XCTest
@testable import AetherRouteKit

final class MITMTests: XCTestCase {
    private final class InMemoryCAStore: @unchecked Sendable {
        var data: Data?
    }

    func testCADefaultGenerationPersistsECDSAP256RootAndExportsValidPEMAndDER() throws {
        let box = InMemoryCAStore()
        let authority = MITMCertificateAuthority(
            read: { box.data },
            write: { box.data = $0 },
            delete: { box.data = nil }
        )

        XCTAssertFalse(authority.hasCertificate())
        let generated = try authority.loadOrCreateCA()
        XCTAssertTrue(authority.hasCertificate())
        XCTAssertTrue(generated.certificatePEM.contains("-----BEGIN CERTIFICATE-----"))
        XCTAssertTrue(generated.certificatePEM.contains("-----END CERTIFICATE-----"))
        XCTAssertTrue(generated.privateKeyPKCS8PEM.contains("-----BEGIN PRIVATE KEY-----"))
        XCTAssertTrue(generated.privateKeyPKCS8PEM.contains("-----END PRIVATE KEY-----"))
        XCTAssertFalse(generated.sha256Fingerprint.isEmpty)

        // Verify Security.framework parses the generated X.509 v3 certificate cleanly.
        let secCert = SecCertificateCreateWithData(nil, generated.certificateDER as CFData)
        XCTAssertNotNil(secCert)

        // Reload returns identical keypair & certificate without rotating.
        let reloaded = try authority.loadOrCreateCA()
        XCTAssertEqual(reloaded, generated)

        // Regenerate replaces CA with a brand-new keypair & certificate.
        let rotated = try authority.regenerateCA()
        XCTAssertNotEqual(rotated.sha256Fingerprint, generated.sha256Fingerprint)
        XCTAssertNotEqual(rotated.certificateDER, generated.certificateDER)

        try authority.deleteCA()
        XCTAssertFalse(authority.hasCertificate())
    }

    func testMITMConfigurationDefaultsValidationAndSerialization() throws {
        let cfg = MITMConfiguration()
        XCTAssertFalse(cfg.isEnabled)
        XCTAssertTrue(cfg.hostPatterns.isEmpty)
        XCTAssertTrue(cfg.bypassHosts.contains("*.apple.com"))
        XCTAssertTrue(cfg.urlRewrites.isEmpty)
        XCTAssertTrue(cfg.headerBodyRewrites.isEmpty)
        XCTAssertTrue(cfg.scripts.isEmpty)

        XCTAssertThrowsError(
            try MITMConfiguration(
                isEnabled: true,
                hostPatterns: ["valid.example.com"],
                urlRewrites: [
                    MITMURLRewriteRule(
                        pattern: "[unclosed-regex",
                        replacement: "https://example.com",
                        mode: .redirect302,
                        isEnabled: true
                    )
                ]
            ).validated()
        ) { error in
            XCTAssertEqual(error as? MITMConfigurationError, .invalidRegex("[unclosed-regex"))
        }

        let valid = try MITMConfiguration(
            isEnabled: true,
            hostPatterns: ["*.example.com", "api.test.local"],
            urlRewrites: [
                MITMURLRewriteRule(
                    pattern: "^https://old\\.example\\.com/(.*)$",
                    replacement: "https://new.example.com/$1",
                    mode: .redirect302,
                    isEnabled: true
                )
            ],
            headerBodyRewrites: [
                MITMHeaderBodyRewriteRule(
                    scope: .requestHeader,
                    urlPattern: "^https://api\\.test\\.local/.*",
                    headerName: "User-Agent",
                    pattern: "^.*$",
                    replacement: "AetherRoute/3.2",
                    isEnabled: true
                )
            ],
            scripts: [
                MITMJSScriptRule(
                    name: "Inject Header",
                    hook: .httpRequest,
                    urlPattern: "^https://api\\.test\\.local/.*",
                    scriptBody: "$request.headers['X-Test'] = '1'; $done({ headers: $request.headers });",
                    timeoutMs: 500,
                    isEnabled: true
                )
            ]
        ).validated()

        let encoded = try JSONEncoder().encode(valid)
        let decoded = try JSONDecoder().decode(MITMConfiguration.self, from: encoded)
        XCTAssertEqual(decoded, valid)
    }

    func testHTTPCaptureFormatsShellSafeCurlCommand() {
        let capture = MITMHTTPCaptureEntry(
            id: 7,
            timestampUnixMs: 1_795_400_000_000,
            method: "POST",
            url: "https://api.example.com/v1/items?a=1&b='quoted'",
            host: "api.example.com",
            statusCode: 200,
            durationMs: 28,
            requestHeaders: [
                "Content-Type": "application/json",
                "X-Custom": "hello'world",
            ],
            responseHeaders: ["Content-Type": "application/json"],
            requestBodyPreview: "{\"k\":\"v's\"}",
            responseBodyPreview: "{\"ok\":true}",
            appliedRules: ["header-rewrite"]
        )

        let curl = capture.cURLCommand()
        XCTAssertTrue(curl.hasPrefix("curl -X 'POST' "))
        XCTAssertTrue(curl.contains("'https://api.example.com/v1/items?a=1&b='\"'\"'quoted'\"'\"''"))
        XCTAssertTrue(curl.contains("-H 'Content-Type: application/json'"))
        XCTAssertTrue(curl.contains("-H 'X-Custom: hello'\"'\"'world'"))
        XCTAssertTrue(curl.contains("--data-raw '{\"k\":\"v'\"'\"'s\"}'"))
    }

    func testKeychainBaseQueryUsesDataProtectionKeychainAndLocalOnly() {
        let query = MITMCertificateAuthority.keychainBaseQuery(
            service: MITMCertificateAuthority.defaultService,
            account: MITMCertificateAuthority.defaultAccount
        )
        XCTAssertEqual(query[kSecClass as String] as? String, kSecClassGenericPassword as String)
        XCTAssertEqual(query[kSecAttrService as String] as? String, MITMCertificateAuthority.defaultService)
        XCTAssertEqual(query[kSecAttrAccount as String] as? String, MITMCertificateAuthority.defaultAccount)
        XCTAssertEqual(query[kSecUseDataProtectionKeychain as String] as? Bool, true)
        XCTAssertEqual(query[kSecAttrSynchronizable as String] as? Bool, false)
    }

    func testCorePayloadTranslatesEnabledStaticMocksAndMapLocalIntoURLRewrites() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("aetherroute-mitm-maplocal-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let jsonFixture = tempDir.appendingPathComponent("fixture.json")
        try "{\"mapped\":true}".write(to: jsonFixture, atomically: true, encoding: .utf8)

        let htmlFixture = tempDir.appendingPathComponent("page.html")
        try "<h1>Hello</h1>".write(to: htmlFixture, atomically: true, encoding: .utf8)

        let oversizedFixture = tempDir.appendingPathComponent("oversized.txt")
        try Data(repeating: 0x41, count: (4 * 1024 * 1024) + 1).write(to: oversizedFixture)

        let config = MITMConfiguration(
            isEnabled: true,
            hostPatterns: ["api.example.com"],
            urlRewrites: [
                MITMURLRewriteRule(
                    pattern: "^https://api\\.example\\.com/v1/(.*)$",
                    replacement: "https://api.example.com/v2/$1",
                    mode: .redirect307,
                    isEnabled: true
                ),
                MITMURLRewriteRule(
                    pattern: "^https://api\\.example\\.com/disabled$",
                    replacement: "",
                    mode: .reject,
                    isEnabled: false
                ),
            ],
            staticMocks: [
                MITMStaticMockRule(
                    name: "POST Mock",
                    urlPattern: "^https://api\\.example\\.com/orders$",
                    method: " post ",
                    statusCode: 201,
                    responseHeaders: ["Content-Type": "application/json", "X-Mock": "1"],
                    responseBody: "{\"created\":true}",
                    isEnabled: true
                ),
                MITMStaticMockRule(
                    name: "Wildcard Method Mock",
                    urlPattern: "^https://api\\.example\\.com/any$",
                    method: "ALL",
                    statusCode: 200,
                    responseHeaders: ["Content-Type": "text/plain"],
                    responseBody: "ok",
                    isEnabled: true
                ),
                MITMStaticMockRule(
                    name: "Star Method Mock",
                    urlPattern: "^https://api\\.example\\.com/star$",
                    method: "*",
                    statusCode: 204,
                    responseHeaders: [:],
                    responseBody: "",
                    isEnabled: true
                ),
                MITMStaticMockRule(
                    name: "Disabled Mock",
                    urlPattern: "^https://api\\.example\\.com/off$",
                    method: "GET",
                    statusCode: 500,
                    responseHeaders: [:],
                    responseBody: "no",
                    isEnabled: false
                ),
            ],
            mapLocalRules: [
                MITMMapLocalRule(
                    name: "Inferred JSON Map Local",
                    urlPattern: "^https://api\\.example\\.com/config$",
                    localFilePath: jsonFixture.path,
                    contentType: nil,
                    statusCode: 200,
                    isEnabled: true
                ),
                MITMMapLocalRule(
                    name: "Explicit Content-Type Map Local",
                    urlPattern: "^https://api\\.example\\.com/page$",
                    localFilePath: htmlFixture.path,
                    contentType: "text/html; charset=utf-8",
                    statusCode: 202,
                    isEnabled: true
                ),
                MITMMapLocalRule(
                    name: "Disabled Map Local",
                    urlPattern: "^https://api\\.example\\.com/disabled-local$",
                    localFilePath: jsonFixture.path,
                    contentType: nil,
                    statusCode: 200,
                    isEnabled: false
                ),
                MITMMapLocalRule(
                    name: "Oversized Map Local",
                    urlPattern: "^https://api\\.example\\.com/too-big$",
                    localFilePath: oversizedFixture.path,
                    contentType: "text/plain",
                    statusCode: 200,
                    isEnabled: true
                ),
                MITMMapLocalRule(
                    name: "Directory Map Local",
                    urlPattern: "^https://api\\.example\\.com/dir$",
                    localFilePath: tempDir.path,
                    contentType: nil,
                    statusCode: 200,
                    isEnabled: true
                ),
                MITMMapLocalRule(
                    name: "Traversal Map Local",
                    urlPattern: "^https://api\\.example\\.com/traversal$",
                    localFilePath: tempDir.path + "/../" + tempDir.lastPathComponent + "/fixture.json",
                    contentType: nil,
                    statusCode: 200,
                    isEnabled: true
                ),
            ]
        )

        let payloadData = try config.corePayloadData(caCertPEM: "CERT", caKeyPEM: "KEY")
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: payloadData) as? [String: Any])
        let rewrites = try XCTUnwrap(root["urlRewrites"] as? [[String: Any]])

        // Expected: 1 enabled urlRewrite + 3 enabled staticMocks + 2 valid enabled mapLocalRules = 6
        XCTAssertEqual(rewrites.count, 6)

        // 0: existing redirect307
        XCTAssertEqual(rewrites[0]["pattern"] as? String, "^https://api\\.example\\.com/v1/(.*)$")
        XCTAssertEqual(rewrites[0]["mode"] as? String, "redirect307")
        XCTAssertNil(rewrites[0]["method"])

        // 1: POST static mock
        XCTAssertEqual(rewrites[1]["pattern"] as? String, "^https://api\\.example\\.com/orders$")
        XCTAssertEqual(rewrites[1]["mode"] as? String, "mock")
        XCTAssertEqual(rewrites[1]["method"] as? String, "POST")
        XCTAssertEqual(rewrites[1]["mockStatus"] as? Int, 201)
        XCTAssertEqual(rewrites[1]["mockBody"] as? String, "{\"created\":true}")
        XCTAssertEqual((rewrites[1]["mockHeaders"] as? [String: String])?["X-Mock"], "1")
        XCTAssertEqual(rewrites[1]["isEnabled"] as? Bool, true)

        // 2 & 3: ALL and * methods normalized to nil (match all methods)
        XCTAssertEqual(rewrites[2]["mode"] as? String, "mock")
        XCTAssertNil(rewrites[2]["method"])
        XCTAssertEqual(rewrites[3]["mode"] as? String, "mock")
        XCTAssertNil(rewrites[3]["method"])
        XCTAssertEqual(rewrites[3]["mockStatus"] as? Int, 204)

        // 4: Inferred JSON Map Local (inlined body, no localFile path leaked to extension)
        XCTAssertEqual(rewrites[4]["pattern"] as? String, "^https://api\\.example\\.com/config$")
        XCTAssertEqual(rewrites[4]["mode"] as? String, "mock")
        XCTAssertNil(rewrites[4]["method"])
        XCTAssertEqual(rewrites[4]["mockStatus"] as? Int, 200)
        XCTAssertEqual(rewrites[4]["mockBody"] as? String, "{\"mapped\":true}")
        XCTAssertNil(rewrites[4]["localFile"])
        let inferredCT = (rewrites[4]["mockHeaders"] as? [String: String])?["Content-Type"]
        XCTAssertEqual(inferredCT, "application/json; charset=utf-8")

        // 5: Explicit Content-Type Map Local
        XCTAssertEqual(rewrites[5]["pattern"] as? String, "^https://api\\.example\\.com/page$")
        XCTAssertEqual(rewrites[5]["mode"] as? String, "mock")
        XCTAssertEqual(rewrites[5]["mockStatus"] as? Int, 202)
        XCTAssertEqual(rewrites[5]["mockBody"] as? String, "<h1>Hello</h1>")
        XCTAssertEqual((rewrites[5]["mockHeaders"] as? [String: String])?["Content-Type"], "text/html; charset=utf-8")
    }
}
