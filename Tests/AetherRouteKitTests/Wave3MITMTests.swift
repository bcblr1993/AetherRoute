import Foundation
import Security
import XCTest
@testable import AetherRouteKit

final class Wave3MITMTests: XCTestCase {
    private final class InMemoryCAStore: @unchecked Sendable {
        var data: Data?
    }

    func testCaptureEntryDetectsBodyTruncationAndNotesInCurl() {
        let shortEntry = MITMHTTPCaptureEntry(
            id: 1,
            timestampUnixMs: 1_795_400_000_000,
            method: "POST",
            url: "https://api.example.com/v1/echo",
            host: "api.example.com",
            statusCode: 200,
            durationMs: 12,
            requestHeaders: ["Content-Type": "application/json", "Content-Length": "11"],
            responseHeaders: ["Content-Type": "application/json", "Content-Length": "11"],
            requestBodyPreview: "{\"ok\":true}",
            responseBodyPreview: "{\"ok\":true}",
            appliedRules: []
        )
        XCTAssertFalse(shortEntry.hasTruncatedRequestBody)
        XCTAssertFalse(shortEntry.hasTruncatedResponseBody)
        XCTAssertFalse(shortEntry.hasTruncatedBody)
        XCTAssertFalse(shortEntry.cURLCommand().contains("truncated"))

        let maxPreviewBody = String(repeating: "a", count: MITMHTTPCaptureEntry.maxBodyPreviewBytes)
        let truncatedRequestEntry = MITMHTTPCaptureEntry(
            id: 2,
            timestampUnixMs: 1_795_400_001_000,
            method: "POST",
            url: "https://api.example.com/v1/upload",
            host: "api.example.com",
            statusCode: 201,
            durationMs: 45,
            requestHeaders: ["Content-Type": "text/plain", "Content-Length": "8192"],
            responseHeaders: ["Content-Type": "application/json"],
            requestBodyPreview: maxPreviewBody,
            responseBodyPreview: "{\"saved\":true}",
            appliedRules: []
        )
        XCTAssertTrue(truncatedRequestEntry.hasTruncatedRequestBody)
        XCTAssertFalse(truncatedRequestEntry.hasTruncatedResponseBody)
        XCTAssertTrue(truncatedRequestEntry.hasTruncatedBody)
        let curl = truncatedRequestEntry.cURLCommand()
        XCTAssertTrue(curl.hasPrefix("curl -X POST "))
        XCTAssertTrue(curl.localizedCaseInsensitiveContains("truncated"))

        let contentLengthMismatchEntry = MITMHTTPCaptureEntry(
            id: 3,
            timestampUnixMs: 1_795_400_002_000,
            method: "GET",
            url: "https://api.example.com/v1/large",
            host: "api.example.com",
            statusCode: 200,
            durationMs: 30,
            requestHeaders: [:],
            responseHeaders: ["Content-Length": "10240"],
            requestBodyPreview: "",
            responseBodyPreview: "{\"partial\":true}",
            appliedRules: []
        )
        XCTAssertFalse(contentLengthMismatchEntry.hasTruncatedRequestBody)
        XCTAssertTrue(contentLengthMismatchEntry.hasTruncatedResponseBody)
        XCTAssertTrue(contentLengthMismatchEntry.hasTruncatedBody)
    }

    func testHAREncoderProducesValidHAR12JSON() throws {
        let entry1 = MITMHTTPCaptureEntry(
            id: 10,
            timestampUnixMs: 1_795_400_000_250,
            method: "POST",
            url: "https://api.example.com/v1/items?page=2&filter=active",
            host: "api.example.com",
            statusCode: 201,
            durationMs: 42,
            requestHeaders: [
                "Content-Type": "application/json",
                "X-Trace": "abc-123",
            ],
            responseHeaders: [
                "Content-Type": "application/json; charset=utf-8",
                "Location": "https://api.example.com/v1/items/99",
            ],
            requestBodyPreview: "{\"name\":\"widget\"}",
            responseBodyPreview: "{\"id\":99}",
            appliedRules: ["header-rewrite", "js-hook"]
        )
        let entry2 = MITMHTTPCaptureEntry(
            id: 11,
            timestampUnixMs: 1_795_400_001_000,
            method: "GET",
            url: "https://api.example.com/v1/items/99",
            host: "api.example.com",
            statusCode: 200,
            durationMs: 15,
            requestHeaders: ["Accept": "application/json"],
            responseHeaders: ["Content-Type": "application/json"],
            requestBodyPreview: "",
            responseBodyPreview: "{\"id\":99,\"name\":\"widget\"}",
            appliedRules: []
        )

        let data = try MITMHAREncoder.encode(entries: [entry1, entry2])
        let jsonObject = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let log = try XCTUnwrap(jsonObject?["log"] as? [String: Any])
        XCTAssertEqual(log["version"] as? String, "1.2")

        let creator = try XCTUnwrap(log["creator"] as? [String: Any])
        XCTAssertEqual(creator["name"] as? String, "AetherRoute")
        XCTAssertFalse((creator["version"] as? String ?? "").isEmpty)

        let harEntries = try XCTUnwrap(log["entries"] as? [[String: Any]])
        XCTAssertEqual(harEntries.count, 2)

        let first = harEntries[0]
        XCTAssertEqual(first["time"] as? Double, 42)
        let startedDateTime = try XCTUnwrap(first["startedDateTime"] as? String)
        XCTAssertTrue(startedDateTime.hasSuffix("Z"))
        XCTAssertTrue(startedDateTime.contains("T"))

        let request = try XCTUnwrap(first["request"] as? [String: Any])
        XCTAssertEqual(request["method"] as? String, "POST")
        XCTAssertEqual(request["url"] as? String, "https://api.example.com/v1/items?page=2&filter=active")
        XCTAssertEqual(request["httpVersion"] as? String, "HTTP/1.1")
        let queryString = try XCTUnwrap(request["queryString"] as? [[String: Any]])
        XCTAssertEqual(queryString.count, 2)
        XCTAssertEqual(queryString[0]["name"] as? String, "page")
        XCTAssertEqual(queryString[0]["value"] as? String, "2")
        let postData = try XCTUnwrap(request["postData"] as? [String: Any])
        XCTAssertEqual(postData["mimeType"] as? String, "application/json")
        XCTAssertEqual(postData["text"] as? String, "{\"name\":\"widget\"}")

        let response = try XCTUnwrap(first["response"] as? [String: Any])
        XCTAssertEqual(response["status"] as? Int, 201)
        XCTAssertEqual(response["redirectURL"] as? String, "https://api.example.com/v1/items/99")
        let content = try XCTUnwrap(response["content"] as? [String: Any])
        XCTAssertEqual(content["text"] as? String, "{\"id\":99}")
        XCTAssertEqual(content["mimeType"] as? String, "application/json; charset=utf-8")

        let timings = try XCTUnwrap(first["timings"] as? [String: Any])
        XCTAssertEqual(timings["wait"] as? Double, 42)
        XCTAssertNotNil(first["cache"])
        XCTAssertEqual(first["comment"] as? String, "Applied rules: header-rewrite, js-hook")

        let second = harEntries[1]
        let secondRequest = try XCTUnwrap(second["request"] as? [String: Any])
        XCTAssertNil(secondRequest["postData"])
    }

    func testRootCATrustInspectionIsNonPromptingAndFalseForUntrustedOrMissingCA() throws {
        let box = InMemoryCAStore()
        let authority = MITMCertificateAuthority(
            read: { box.data },
            write: { box.data = $0 },
            delete: { box.data = nil }
        )

        XCTAssertFalse(authority.isRootCATrusted())

        let generated = try authority.loadOrCreateCA()
        XCTAssertFalse(authority.isRootCATrusted())
        XCTAssertFalse(MITMCertificateAuthority.isCertificateTrusted(generated.certificateDER))
        XCTAssertFalse(MITMCertificateAuthority.isCertificateTrusted(Data()))
    }
}
