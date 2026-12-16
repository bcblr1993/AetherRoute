import Foundation
import Testing
@testable import AetherRouteKit

struct UplinkResetLedgerTests {
    private static let wifi: (UInt32, String) = (14, "en0:14|172.16.3.110")
    private static let ethernet: (UInt32, String) = (36, "en11:36|10.8.5.253")

    /// Plays one run the way the transparent proxy does at attempt 0 and
    /// returns whether it reset the engine.
    private static func run(
        _ ledger: inout UplinkResetLedger,
        reason: String,
        onto uplink: (UInt32, String)
    ) -> Bool {
        ledger.runStarted(reason: reason)
        guard ledger.needsReset(interfaceIndex: uplink.0, signature: uplink.1) else {
            return false
        }
        ledger.invalidate()
        ledger.resetCompleted(interfaceIndex: uplink.0, signature: uplink.1)
        return true
    }

    @Test("waking onto Wi-Fi before USB Ethernet returns resets twice, not three times")
    func wakeThenLateEthernetResetsTwice() {
        // Recorded 2026-11-03 09:01: wake, the same Wi-Fi path one second
        // later, then the AX88179A adapter five seconds after that.
        var ledger = UplinkResetLedger()
        _ = Self.run(&ledger, reason: "pathChanged", onto: Self.ethernet)
        let resets = [
            Self.run(&ledger, reason: "wake", onto: Self.wifi),
            Self.run(&ledger, reason: "pathChanged", onto: Self.wifi),
            Self.run(&ledger, reason: "pathChanged", onto: Self.ethernet),
        ]
        #expect(resets == [true, false, true])
        #expect(ledger.resetSucceeded)
    }

    @Test("wake and app requests reset even when the uplink is unchanged")
    func forcedReasonsAlwaysReset() {
        var ledger = UplinkResetLedger()
        let resets = [
            Self.run(&ledger, reason: "pathChanged", onto: Self.wifi),
            Self.run(&ledger, reason: "wake", onto: Self.wifi),
            Self.run(&ledger, reason: "appMessage", onto: Self.wifi),
        ]
        #expect(resets == [true, true, true])
    }

    @Test("a path change resets when the interface or its addresses differ")
    func pathChangeResetsOnRealChange() {
        var ledger = UplinkResetLedger()
        let resets = [
            Self.run(&ledger, reason: "pathChanged", onto: Self.wifi),
            Self.run(&ledger, reason: "physicalLinkChanged", onto: Self.ethernet),
            Self.run(&ledger, reason: "pathChanged", onto: (14, "en0:14|192.168.1.20")),
        ]
        #expect(resets == [true, true, true])
    }

    @Test("a path change after a failed reset retries the same uplink")
    func failedResetIsRetried() {
        var ledger = UplinkResetLedger()
        let first = Self.run(&ledger, reason: "wake", onto: Self.wifi)
        // Next attempt found no uplink, or the engine refused the reset.
        ledger.invalidate()
        let retried = Self.run(&ledger, reason: "pathChanged", onto: Self.wifi)
        #expect(first && retried)
    }

    @Test("a run rebuilds at most once and a new run may rebuild again")
    func rebuildOncePerRun() {
        var ledger = UplinkResetLedger()
        ledger.runStarted(reason: "wake")
        let first = ledger.claimRebuild()
        let second = ledger.claimRebuild()
        ledger.runStarted(reason: "pathChanged")
        let nextRun = ledger.claimRebuild()
        #expect([first, second, nextRun] == [true, false, true])
    }

    /// Plays one provider recovery attempt (preserveWakeRecord: true + resetAction).
    private static func runProviderAttempt(
        _ ledger: inout UplinkResetLedger,
        reason: String,
        onto uplink: (UInt32, String),
        at now: Date,
        probeHealthy: () -> Bool
    ) -> (didReset: Bool, didProbe: Bool, skippedCause: UplinkResetLedger.SkipCause?) {
        ledger.runStarted(reason: reason, preserveWakeRecord: true)
        switch ledger.resetAction(reason: reason, interfaceIndex: uplink.0, signature: uplink.1, at: now) {
        case let .skip(cause):
            return (false, false, cause)
        case .probeFirst:
            if probeHealthy() {
                ledger.recordHealthyProbe(at: now)
                return (false, true, .unchangedUplink)
            }
            ledger.invalidate()
            ledger.resetCompleted(interfaceIndex: uplink.0, signature: uplink.1, at: now)
            return (true, true, nil)
        case .reset:
            ledger.invalidate()
            ledger.resetCompleted(interfaceIndex: uplink.0, signature: uplink.1, at: now)
            return (true, false, nil)
        }
    }

    @Test("DarkWake on unchanged uplink probes health: healthy skips coreReset, unhealthy runs full coreReset")
    func darkWakeProbesHealthBeforeResettingUnchangedUplink() {
        var ledger = UplinkResetLedger(wakeDeduplicationCooldown: 5.0)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)

        // Initial connect/reset on Wi-Fi at t0
        ledger.resetCompleted(interfaceIndex: Self.wifi.0, signature: Self.wifi.1, at: t0)

        // DarkWake 10 minutes later on unchanged Wi-Fi with healthy data path -> probes, skips coreReset
        let darkWakeHealthy = Self.runProviderAttempt(
            &ledger,
            reason: "wake",
            onto: Self.wifi,
            at: t0.addingTimeInterval(600),
            probeHealthy: { true }
        )
        #expect(darkWakeHealthy.didProbe == true)
        #expect(darkWakeHealthy.didReset == false)
        #expect(ledger.resetSucceeded)

        // Real wake another 10 minutes later where sockets went stale -> probes unhealthy, runs full coreReset
        let realWakeStale = Self.runProviderAttempt(
            &ledger,
            reason: "wake",
            onto: Self.wifi,
            at: t0.addingTimeInterval(1_200),
            probeHealthy: { false }
        )
        #expect(realWakeStale.didProbe == true)
        #expect(realWakeStale.didReset == true)
        #expect(ledger.resetSucceeded)
    }

    @Test("wake followed 500ms later by appMessage on unchanged uplink executes at most one coreReset")
    func wakeAndAppMessageWithinCooldownDeduplicate() {
        var ledger = UplinkResetLedger(wakeDeduplicationCooldown: 5.0)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)

        // Seed initial state before sleep
        ledger.resetCompleted(interfaceIndex: Self.wifi.0, signature: Self.wifi.1, at: t0)

        // Case A: Real wake (stale sockets) runs 1 coreReset at t0 + 300s,
        // then appMessage arrives 500ms later -> deduplicated (0 additional coreReset, 0 extra probe)
        let wakeResult = Self.runProviderAttempt(
            &ledger,
            reason: "wake",
            onto: Self.wifi,
            at: t0.addingTimeInterval(300.0),
            probeHealthy: { false }
        )
        let appMessageResult = Self.runProviderAttempt(
            &ledger,
            reason: "appMessage",
            onto: Self.wifi,
            at: t0.addingTimeInterval(300.5),
            probeHealthy: { false }
        )
        #expect(wakeResult.didReset == true)
        #expect(appMessageResult.didReset == false)
        #expect(appMessageResult.didProbe == false)
        #expect(appMessageResult.skippedCause == .deduplicated)

        // Case B: Healthy DarkWake probes at t0 + 600s (0 resets),
        // then appMessage arrives 500ms later -> deduplicated (0 resets, 0 extra probes)
        let darkWake = Self.runProviderAttempt(
            &ledger,
            reason: "wake",
            onto: Self.wifi,
            at: t0.addingTimeInterval(600.0),
            probeHealthy: { true }
        )
        let darkAppMessage = Self.runProviderAttempt(
            &ledger,
            reason: "appMessage",
            onto: Self.wifi,
            at: t0.addingTimeInterval(600.5),
            probeHealthy: { true }
        )
        #expect(darkWake.didReset == false && darkWake.didProbe == true)
        #expect(darkAppMessage.didReset == false && darkAppMessage.didProbe == false)
        #expect(darkAppMessage.skippedCause == .deduplicated)
    }

    @Test("real interface or signature changes always trigger immediate coreReset even within cooldown")
    func realInterfaceSwitchOverridesCooldown() {
        var ledger = UplinkResetLedger(wakeDeduplicationCooldown: 5.0)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        ledger.resetCompleted(interfaceIndex: Self.wifi.0, signature: Self.wifi.1, at: t0)

        // Switch to Ethernet 0.5s later during appMessage -> MUST reset immediately without probing
        let switchRes = Self.runProviderAttempt(
            &ledger,
            reason: "appMessage",
            onto: Self.ethernet,
            at: t0.addingTimeInterval(0.5),
            probeHealthy: { true }
        )
        #expect(switchRes.didReset == true)
        #expect(switchRes.didProbe == false)

        // IP change on same interface 0.5s later via physicalLinkChanged -> MUST reset immediately
        let ipChangeRes = Self.runProviderAttempt(
            &ledger,
            reason: "physicalLinkChanged",
            onto: (Self.ethernet.0, "en11:36|10.8.5.254"),
            at: t0.addingTimeInterval(1.0),
            probeHealthy: { true }
        )
        #expect(ipChangeRes.didReset == true)
        #expect(ipChangeRes.didProbe == false)
    }

    @Test("waitingForPhysicalUplink attempts never escalate directly to full engine rebuild before real uplink resets fail")
    func waitingForUplinkDoesNotCountTowardRebuildEscalation() {
        var ledger = UplinkResetLedger()
        ledger.runStarted(reason: "pathChanged")

        // Attempts 0, 1, 2 had no physical uplink (waitingForPhysicalUplink):
        // ledger.invalidate() runs, but recordUplinkAttempt() is NOT called.
        ledger.invalidate()
        ledger.invalidate()
        ledger.invalidate()
        #expect(ledger.uplinkAttemptsInRun == 0)

        // Attempt 3: Wi-Fi finally appears -> MUST NOT rebuild immediately (0 real uplink attempts so far)
        #expect(ledger.claimRebuildIfEligible(minimumFailedUplinkAttempts: 2) == false)
        #expect(ledger.recordUplinkAttempt() == 1)

        // Attempt 4: still only 1 failed uplink attempt -> MUST NOT rebuild yet
        #expect(ledger.claimRebuildIfEligible(minimumFailedUplinkAttempts: 2) == false)
        #expect(ledger.recordUplinkAttempt() == 2)

        // Attempt 5: 2 real uplink attempts failed -> eligible for exactly ONE rebuild in this run
        #expect(ledger.claimRebuildIfEligible(minimumFailedUplinkAttempts: 2) == true)
        #expect(ledger.claimRebuildIfEligible(minimumFailedUplinkAttempts: 2) == false)

        // Next run resets the per-run uplink attempt counter
        ledger.runStarted(reason: "wake", preserveWakeRecord: true)
        #expect(ledger.uplinkAttemptsInRun == 0)
        #expect(ledger.claimRebuildIfEligible(minimumFailedUplinkAttempts: 2) == false)
    }
}
