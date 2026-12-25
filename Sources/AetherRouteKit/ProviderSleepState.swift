import Foundation

/// Tracks sleep and teardown suppression state for a Network Extension
/// provider (`PacketTunnelProvider` / `TransparentProxyProvider`).
///
/// On macOS, `NEProvider.sleep(completionHandler:)` may run when the host
/// suspends while `NEProvider.wake()` is delayed or never delivered on resume.
/// Host recovery therefore relies on `NSWorkspace.didWakeNotification` sending
/// an `.resetNetwork` app message (`handleResetNetwork()`). Clearing sleep
/// state only in `wake()` leaves recovery attempts and uplink monitors
/// permanently suppressed whenever `NEProvider.wake()` is dropped.
public struct ProviderSleepState: Sendable, Equatable {
    public struct WakeTransition: Sendable, Equatable {
        /// Whether a recovery run may be triggered (`false` when stopping).
        public let shouldTriggerRecovery: Bool
        /// Whether this transition cleared an active sleep flag (`isSleeping` was `true`).
        public let clearedSleepState: Bool

        public init(shouldTriggerRecovery: Bool, clearedSleepState: Bool) {
            self.shouldTriggerRecovery = shouldTriggerRecovery
            self.clearedSleepState = clearedSleepState
        }
    }

    public private(set) var isStopping: Bool
    public private(set) var isSleeping: Bool

    public init(isStopping: Bool = false, isSleeping: Bool = false) {
        self.isStopping = isStopping
        self.isSleeping = isSleeping
    }

    /// Whether recovery attempts and uplink change handlers must be suppressed.
    public var suppressesRecovery: Bool {
        isStopping || isSleeping
    }

    /// Resets lifecycle flags when `startTunnel` / `startProxy` begins a new session.
    public mutating func markStarted() {
        isStopping = false
        isSleeping = false
    }

    /// Marks the provider as tearing down (`stopTunnel` / `stopProxy`).
    public mutating func markStopping() {
        isStopping = true
        isSleeping = false
    }

    /// Records `NEProvider.sleep(completionHandler:)`.
    /// When the provider is already stopping, `isStopping` stays authoritative.
    public mutating func markSleeping() {
        guard !isStopping else { return }
        isSleeping = true
    }

    /// Records `NEProvider.wake()`.
    /// Clears `isSleeping` and permits recovery unless `isStopping`.
    @discardableResult
    public mutating func markWoken() -> WakeTransition {
        guard !isStopping else {
            isSleeping = false
            return WakeTransition(
                shouldTriggerRecovery: false,
                clearedSleepState: false
            )
        }
        let wasSleeping = isSleeping
        isSleeping = false
        return WakeTransition(
            shouldTriggerRecovery: true,
            clearedSleepState: wasSleeping
        )
    }

    /// Records an explicit host `appMessage(.resetNetwork)` request
    /// (`handleResetNetwork()`), such as on `NSWorkspace.didWakeNotification`
    /// when macOS drops `NEProvider.wake()`.
    ///
    /// Clears any stale `isSleeping` flag and permits recovery unless the
    /// provider is stopping (`isStopping == true`).
    @discardableResult
    public mutating func wakeForResetNetwork() -> WakeTransition {
        markWoken()
    }
}
