import Darwin
import Foundation
import XCTest
@testable import AetherRouteTransparentProxySupport

final class TransparentProxySelfIdentityGuardTests: XCTestCase {
    private let tokenByteCount = MemoryLayout<audit_token_t>.size
    private let selfIdentifier = "com.aetherroute.desktop.transparent-proxy"

    // MARK: - Self egress must bypass ONLY when PID and code-signature anchor match

    func testMatchingSigningIdentifierWithoutAuditTokenMustNotBypass() {
        let guardUnderTest = makeGuard(pid: 41)

        let result = guardUnderTest.evaluate(
            signingIdentifier: selfIdentifier,
            auditToken: nil
        )

        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertFalse(result.shouldBypassProxy)
    }

    func testMatchingSigningIdentifierAndPIDAndAnchorBypasses() {
        let guardUnderTest = makeGuard(pid: 41, currentPID: 41)

        let result = guardUnderTest.evaluate(
            signingIdentifier: selfIdentifier,
            auditToken: validLengthToken()
        )

        XCTAssertEqual(result.disposition, .bypass)
        XCTAssertEqual(result.reason, .signingIdentifierMatchedSelf)
        XCTAssertTrue(result.shouldBypassProxy)
    }

    func testMatchingAuditTokenPIDBypassesWithoutSigningIdentifier() {
        let guardUnderTest = makeGuard(pid: 41, currentPID: 41)

        let result = guardUnderTest.evaluate(
            signingIdentifier: "",
            auditToken: validLengthToken()
        )

        XCTAssertEqual(result.disposition, .bypass)
        XCTAssertEqual(result.reason, .auditTokenMatchedSelf)
    }

    /// The host readiness request and a packet-tunnel sibling are ordinary
    /// client traffic. Only this extension's own egress (matching PID + anchor) may bypass capture.
    func testOnlyTransparentExtensionBundleWithMatchingPIDIsTreatedAsSelfEgress() {
        let guardUnderTest = TransparentProxySelfIdentityGuard(
            identityVerifier: StubIdentityVerifier(mode: .success(pid: 41)),
            currentProcessIdentifier: { 41 },
            selfSigningIdentifiers: [selfIdentifier]
        )

        XCTAssertEqual(
            guardUnderTest.evaluate(
                signingIdentifier: selfIdentifier,
                auditToken: validLengthToken()
            ).disposition,
            .bypass
        )

        for identifier in [
            "com.aetherroute.desktop",
            "com.aetherroute.desktop.tunnel",
            "com.aetherroute.desktop.evil.example",
        ] {
            XCTAssertEqual(
                guardUnderTest.evaluate(
                    signingIdentifier: identifier,
                    auditToken: validLengthToken()
                ).disposition,
                .proxy,
                "\(identifier) is client traffic, not extension self egress"
            )
        }
    }

    // MARK: - Everything else must be proxied, never closed

    /// The regression that took the product offline: a nil audit token is
    /// normal for system-process flows and must not close the connection.
    func testMissingAuditTokenIsProxiedNotRejected() {
        let guardUnderTest = makeGuard(pid: 41)

        let result = guardUnderTest.evaluate(auditToken: nil)

        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertEqual(result.reason, .systemProcessWithoutIdentity)
        XCTAssertNotEqual(result.disposition, .reject)
    }

    func testShortAuditTokenIsProxiedNotRejected() {
        let guardUnderTest = makeGuard(pid: 41)

        let result = guardUnderTest.evaluate(
            auditToken: Data(repeating: 0, count: tokenByteCount - 1)
        )

        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertEqual(result.auditTokenByteCount, tokenByteCount - 1)
    }

    func testLongAuditTokenIsProxiedNotRejected() {
        let guardUnderTest = makeGuard(pid: 41)

        let result = guardUnderTest.evaluate(
            auditToken: Data(repeating: 0, count: tokenByteCount + 1)
        )

        XCTAssertEqual(result.disposition, .proxy)
    }

    func testAuditTokenInspectionFailureIsProxiedNotRejected() {
        let guardUnderTest = TransparentProxySelfIdentityGuard(
            identityVerifier: StubIdentityVerifier(mode: .pidFailure),
            currentProcessIdentifier: { 41 },
            selfSigningIdentifiers: [selfIdentifier]
        )

        let result = guardUnderTest.evaluate(auditToken: validLengthToken())

        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertEqual(result.reason, .systemProcessWithoutIdentity)
    }

    func testDifferentSigningIdentifierIsProxied() {
        let guardUnderTest = makeGuard(pid: 42, currentPID: 41)

        let result = guardUnderTest.evaluate(
            signingIdentifier: "com.apple.Safari",
            auditToken: validLengthToken()
        )

        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertEqual(result.reason, .signingIdentifierDiffers)
        XCTAssertEqual(result.sourceProcessIdentifier, 42)
    }

    func testDifferentPIDWithoutSigningIdentifierIsProxied() {
        let guardUnderTest = makeGuard(pid: 42, currentPID: 41)

        let result = guardUnderTest.evaluate(
            signingIdentifier: "",
            auditToken: validLengthToken()
        )

        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertEqual(result.reason, .auditTokenDiffers)
    }

    /// An invalid current PID must not turn ordinary traffic into a closed
    /// flow. The source is simply unidentifiable and gets proxied.
    func testInvalidCurrentPIDStillProxies() {
        let guardUnderTest = makeGuard(pid: 41, currentPID: 0)

        let result = guardUnderTest.evaluate(auditToken: validLengthToken())

        XCTAssertEqual(result.disposition, .proxy)
    }

    // MARK: - Contract guarantees

    /// Identity evaluation must never close a flow. `reject` stays in the
    /// enum for genuine internal inconsistency handled elsewhere.
    func testIdentityEvaluationNeverRejects() {
        let guardUnderTest = makeGuard(pid: 42, currentPID: 41)

        let evaluations = [
            guardUnderTest.evaluate(signingIdentifier: "", auditToken: nil),
            guardUnderTest.evaluate(
                signingIdentifier: "",
                auditToken: validLengthToken()
            ),
            guardUnderTest.evaluate(
                signingIdentifier: "com.apple.Safari",
                auditToken: nil
            ),
            guardUnderTest.evaluate(
                signingIdentifier: selfIdentifier,
                auditToken: nil
            ),
            guardUnderTest.evaluate(
                signingIdentifier: "",
                auditToken: Data(repeating: 0, count: 3)
            ),
        ]

        XCTAssertTrue(evaluations.allSatisfy { $0.disposition != .reject })
    }

    func testOnlySelfMatchesReportBypass() {
        let guardUnderTest = makeGuard(pid: 41, currentPID: 41)

        XCTAssertTrue(
            guardUnderTest.evaluate(
                signingIdentifier: selfIdentifier,
                auditToken: validLengthToken()
            ).shouldBypassProxy
        )
        XCTAssertFalse(
            guardUnderTest.evaluate(
                signingIdentifier: "com.apple.Safari",
                auditToken: validLengthToken()
            ).shouldBypassProxy
        )
    }

    /// P0-2 Regression: A local process forging our bundle ID via ad-hoc
    /// `codesign -s - -i <BundleID>` has `sourcePID != currentPID` and MUST NOT
    /// bypass the transparent proxy.
    func testSpoofedSelfSigningIdentifierFromDifferentPIDMustBeProxied() {
        let guardUnderTest = makeGuard(pid: 999, currentPID: 41)

        let result = guardUnderTest.evaluate(
            signingIdentifier: selfIdentifier,
            auditToken: validLengthToken()
        )

        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertFalse(result.shouldBypassProxy)
    }

    /// P0-2 Regression: Even when PID matches, failing code-signature / Team ID
    /// anchor verification must prevent self-bypass.
    func testFailedCodeSignatureAnchorVerificationPreventsBypass() {
        let guardUnderTest = TransparentProxySelfIdentityGuard(
            identityVerifier: StubIdentityVerifier(
                mode: .success(pid: 41),
                codeIdentityValid: false
            ),
            currentProcessIdentifier: { 41 },
            selfSigningIdentifiers: [selfIdentifier]
        )

        let result = guardUnderTest.evaluate(
            signingIdentifier: selfIdentifier,
            auditToken: validLengthToken()
        )

        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertFalse(result.shouldBypassProxy)
    }

    func testProductionVerifierUsesKernelAuditTokenSize() {
        XCTAssertEqual(
            SecurityTransparentProxyFlowIdentityVerifier().auditTokenByteCount,
            MemoryLayout<audit_token_t>.size
        )
        XCTAssertEqual(MemoryLayout<audit_token_t>.size, 32)
    }

    // MARK: - Verified overlay VPN (Tailscale) kernel bypass

    func testVerifiedTailscaleOverlayVPNBypassesTransparentProxy() {
        let guardUnderTest = TransparentProxySelfIdentityGuard(
            identityVerifier: StubIdentityVerifier(
                mode: .success(pid: 777),
                trustedOverlayTeamIDs: ["W5364U7YZB"]
            ),
            currentProcessIdentifier: { 41 },
            selfSigningIdentifiers: [selfIdentifier]
        )

        for tailscaleID in [
            "io.tailscale.ipn.macos.network-extension",
            "io.tailscale.ipn.macsys.network-extension",
            "io.tailscale.ipn.macos",
            "io.tailscale.ipn.macsys",
        ] {
            let result = guardUnderTest.evaluate(
                signingIdentifier: tailscaleID,
                auditToken: validLengthToken()
            )
            XCTAssertEqual(
                result.disposition,
                .bypass,
                "\(tailscaleID) with verified Tailscale Team ID must bypass Transparent Proxy at kernel admission"
            )
            XCTAssertEqual(result.reason, .trustedOverlayVPN)
            XCTAssertTrue(result.shouldBypassProxy)
        }
    }

    func testSpoofedTailscaleOverlayWithoutValidTeamAnchorIsProxied() {
        let guardUnderTest = TransparentProxySelfIdentityGuard(
            identityVerifier: StubIdentityVerifier(
                mode: .success(pid: 777),
                trustedOverlayTeamIDs: []
            ),
            currentProcessIdentifier: { 41 },
            selfSigningIdentifiers: [selfIdentifier]
        )

        let result = guardUnderTest.evaluate(
            signingIdentifier: "io.tailscale.ipn.macos.network-extension",
            auditToken: validLengthToken()
        )
        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertEqual(result.reason, .spoofedOverlaySigningIdentifier)
        XCTAssertFalse(result.shouldBypassProxy)
    }

    func testTailscaleOverlayWithoutAuditTokenMustNotBypass() {
        let guardUnderTest = TransparentProxySelfIdentityGuard(
            identityVerifier: StubIdentityVerifier(
                mode: .success(pid: 777),
                trustedOverlayTeamIDs: ["W5364U7YZB"]
            ),
            currentProcessIdentifier: { 41 },
            selfSigningIdentifiers: [selfIdentifier]
        )

        let result = guardUnderTest.evaluate(
            signingIdentifier: "io.tailscale.ipn.macos.network-extension",
            auditToken: nil
        )
        XCTAssertEqual(result.disposition, .proxy)
        XCTAssertFalse(result.shouldBypassProxy)
    }

    private func makeGuard(
        pid: pid_t,
        currentPID: pid_t = 41
    ) -> TransparentProxySelfIdentityGuard {
        TransparentProxySelfIdentityGuard(
            identityVerifier: StubIdentityVerifier(mode: .success(pid: pid)),
            currentProcessIdentifier: { currentPID },
            selfSigningIdentifiers: [selfIdentifier]
        )
    }

    private func validLengthToken() -> Data {
        Data(repeating: 0xA5, count: tokenByteCount)
    }
}

private struct StubIdentityVerifier: TransparentProxyFlowIdentityVerifying {
    enum Mode: Sendable {
        case success(pid: pid_t)
        case pidFailure
    }

    let auditTokenByteCount = MemoryLayout<audit_token_t>.size
    let mode: Mode
    var codeIdentityValid: Bool = true
    var trustedOverlayTeamIDs: Set<String> = []

    func processIdentifier(from auditToken: Data) throws -> pid_t {
        switch mode {
        case let .success(pid):
            pid
        case .pidFailure:
            throw StubError.expectedFailure
        }
    }

    func verifySelfCodeIdentity(for auditToken: Data) -> Bool {
        codeIdentityValid
    }

    func verifyTrustedOverlayCodeIdentity(
        for auditToken: Data,
        expectedTeamIdentifier: String
    ) -> Bool {
        trustedOverlayTeamIDs.contains(expectedTeamIdentifier)
    }

    private enum StubError: Error {
        case expectedFailure
    }
}
