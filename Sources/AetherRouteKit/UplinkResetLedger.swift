import Foundation

/// Remembers which physical uplink the engine was last reset onto, so a
/// recovery run only resets when the uplink actually differs.
///
/// Every run used to forget the last reset when it started. Waking a Mac with
/// Wi-Fi and a USB Ethernet adapter then reset the engine three times in five
/// seconds: the wake run reset onto Wi-Fi, the path monitor reported the same
/// Wi-Fi uplink a second later (it still compared against the pre-sleep
/// Ethernet path) and that run reset onto it again, and finally the adapter
/// came back. Each reset closes every proxied connection.
///
/// Runs started by a path change now keep the record, because the change they
/// report may be one an earlier run has already handled. Wake and app requests
/// still force a reset: sockets that slept are stale even on the same uplink.
public struct UplinkResetLedger: Sendable, Equatable {
    /// Reasons whose run reports a new uplink rather than stale sockets.
    public static let pathDrivenReasons: Set<String> = [
        "pathChanged",
        "physicalLinkChanged",
    ]

    /// Wake and host-wake reasons that can reuse a healthy unchanged uplink
    /// (or deduplicate back-to-back triggers within the cooldown window).
    public static let wakeDrivenReasons: Set<String> = [
        "wake",
        "appMessage",
    ]

    /// Default cooldown window (in seconds) within which a repeated wake/appMessage
    /// on the exact same uplink after a successful reset or healthy probe is skipped.
    public static let defaultWakeDeduplicationCooldown: TimeInterval = 5.0

    public enum SkipCause: String, Sendable, Equatable {
        case unchangedUplink
        case deduplicated
    }

    public enum ResetAction: Sendable, Equatable {
        /// Perform a full core reset (uplink changed, prior reset invalidated, or forced reason).
        case reset
        /// Skip core reset without probing (path-driven unchanged uplink or wake/appMessage within cooldown).
        case skip(SkipCause)
        /// Wake/appMessage on an unchanged uplink beyond cooldown: probe data path health first,
        /// and only invalidate + reset if the probe fails.
        case probeFirst
    }

    /// Whether the last reset succeeded and nothing has invalidated it since.
    /// The health check is meaningless before one has.
    public private(set) var resetSucceeded = false
    public private(set) var rebuiltDuringRun = false
    /// Counts recovery attempts within the current run where a physical uplink
    /// actually existed (excluding `waitingForPhysicalUplink` attempts).
    public private(set) var uplinkAttemptsInRun = 0
    public private(set) var lastResetTimestamp: Date?
    public let wakeDeduplicationCooldown: TimeInterval
    private var lastResetInterface: UInt32?
    private var lastResetSignature: String?

    public init(wakeDeduplicationCooldown: TimeInterval = UplinkResetLedger.defaultWakeDeduplicationCooldown) {
        self.wakeDeduplicationCooldown = max(0, wakeDeduplicationCooldown)
    }

    public mutating func runStarted(reason: String, preserveWakeRecord: Bool = false) {
        rebuiltDuringRun = false
        uplinkAttemptsInRun = 0
        guard !Self.pathDrivenReasons.contains(reason) else { return }
        if preserveWakeRecord, Self.wakeDrivenReasons.contains(reason) {
            return
        }
        resetSucceeded = false
        lastResetInterface = nil
        lastResetSignature = nil
        lastResetTimestamp = nil
    }

    /// Whether resetting onto this uplink would change anything.
    public func needsReset(interfaceIndex: UInt32, signature: String?) -> Bool {
        !resetSucceeded
            || lastResetInterface != interfaceIndex
            || lastResetSignature != signature
    }

    /// Decides whether a recovery attempt should immediately reset, skip, or probe first.
    ///
    /// - Real interface/signature changes and invalidated ledgers always return `.reset`.
    /// - Path-driven reasons (`pathChanged`, `physicalLinkChanged`) on an unchanged uplink
    ///   return `.skip(.unchangedUplink)`.
    /// - Wake-driven reasons (`wake`, `appMessage`) on an unchanged uplink return:
    ///   - `.skip(.deduplicated)` if `now` is within `wakeDeduplicationCooldown` of `lastResetTimestamp`;
    ///   - `.probeFirst` otherwise, so DarkWake / healthy wakes avoid dropping live connections
    ///     while truly stale sockets still fall back to full `coreReset`.
    public func resetAction(
        reason: String,
        interfaceIndex: UInt32,
        signature: String?,
        at now: Date = Date()
    ) -> ResetAction {
        guard !needsReset(interfaceIndex: interfaceIndex, signature: signature) else {
            return .reset
        }
        if Self.pathDrivenReasons.contains(reason) {
            return .skip(.unchangedUplink)
        }
        if Self.wakeDrivenReasons.contains(reason) {
            if let lastResetTimestamp {
                let elapsed = now.timeIntervalSince(lastResetTimestamp)
                if elapsed >= 0, elapsed < wakeDeduplicationCooldown {
                    return .skip(.deduplicated)
                }
            }
            return .probeFirst
        }
        return .reset
    }

    /// Call before a reset, and when no uplink is available.
    public mutating func invalidate() {
        resetSucceeded = false
        lastResetTimestamp = nil
    }

    public mutating func resetCompleted(
        interfaceIndex: UInt32,
        signature: String?,
        at now: Date = Date()
    ) {
        lastResetInterface = interfaceIndex
        lastResetSignature = signature
        lastResetTimestamp = now
        resetSucceeded = true
    }

    /// Refreshes the cooldown timestamp after a `.probeFirst` check proves the
    /// unchanged uplink is still healthy, so a follow-up `appMessage` arriving
    /// shortly after `wake` is cleanly deduplicated.
    public mutating func recordHealthyProbe(at now: Date = Date()) {
        guard resetSucceeded else { return }
        lastResetTimestamp = now
    }

    /// Records one recovery attempt that ran with an actual physical uplink
    /// present (do not call when `waitingForPhysicalUplink`), returning the new
    /// per-run count.
    @discardableResult
    public mutating func recordUplinkAttempt() -> Int {
        uplinkAttemptsInRun += 1
        return uplinkAttemptsInRun
    }

    /// Returns `true` at most once per run, and only after at least
    /// `minimumFailedUplinkAttempts` attempts with an actual physical uplink
    /// have already failed in this run. Prevents slow Wi-Fi association or
    /// DarkWake `waitingForPhysicalUplink` retries from escalating straight to
    /// a full engine rebuild before a single `coreReset` has been tried.
    public mutating func claimRebuildIfEligible(minimumFailedUplinkAttempts: Int) -> Bool {
        guard !rebuiltDuringRun,
              uplinkAttemptsInRun >= max(0, minimumFailedUplinkAttempts) else {
            return false
        }
        rebuiltDuringRun = true
        return true
    }

    /// Returns `true` the first time in a run, so a run rebuilds at most once.
    public mutating func claimRebuild() -> Bool {
        guard !rebuiltDuringRun else { return false }
        rebuiltDuringRun = true
        return true
    }
}
