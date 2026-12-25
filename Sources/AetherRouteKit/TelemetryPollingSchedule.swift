import Foundation

/// How often the host asks the extension for traffic numbers.
public enum TelemetryCadence: Equatable, Sendable {
    /// A surface showing live traffic is visible and frontmost.
    case realtime
    /// A surface showing live traffic is visible behind another app.
    case background
    /// Nothing showing traffic is visible, but traffic statistics are on.
    case statistics
    /// Nothing showing traffic is visible; only route health is checked.
    case healthOnly

    public var telemetryIntervalSeconds: Int? {
        switch self {
        case .realtime: TunnelStartupTimingPolicy.activeTelemetryPollingIntervalSeconds
        case .background: TunnelStartupTimingPolicy.backgroundTelemetryPollingIntervalSeconds
        case .statistics: TunnelStartupTimingPolicy.statisticsTelemetryPollingIntervalSeconds
        case .healthOnly: nil
        }
    }

    /// The strongest demand across surfaces wins.
    public static func resolve(
        realtimeSources: Int,
        backgroundSources: Int,
        isMenuBarTrafficEnabled: Bool = false,
        isTrafficStatisticsEnabled: Bool = false
    ) -> TelemetryCadence {
        if realtimeSources > 0 || isMenuBarTrafficEnabled { return .realtime }
        if backgroundSources > 0 { return .background }
        if isTrafficStatisticsEnabled { return .statistics }
        return .healthOnly
    }
}

/// Interleaves traffic refreshes with automatic route health checks.
///
/// The two run on independent countdowns so route health keeps its own
/// interval whatever the traffic cadence is: a 10 s traffic cadence does not
/// divide the 15 s health interval, and counting health in traffic ticks
/// would silently stretch it to 20 s.
public struct TelemetryPollingSchedule: Equatable, Sendable {
    public struct Step: Equatable, Sendable {
        public let sleepSeconds: Int
        public let refreshesTelemetry: Bool
        public let checksRouteHealth: Bool
    }

    private let cadence: TelemetryCadence
    private let telemetryInterval: Int?
    private let baseHealthInterval: Int
    private var currentHealthInterval: Int
    private var consecutiveHealthyChecks = 0
    private var untilTelemetry: Int?
    private var untilHealth: Int

    public init(
        cadence: TelemetryCadence,
        healthIntervalSeconds: Int = TunnelStartupTimingPolicy.automaticRouteHealthIntervalSeconds
    ) {
        self.cadence = cadence
        telemetryInterval = cadence.telemetryIntervalSeconds
        baseHealthInterval = max(1, healthIntervalSeconds)
        currentHealthInterval = baseHealthInterval
        untilTelemetry = telemetryInterval.map { max(1, $0) }
        untilHealth = currentHealthInterval
    }

    /// The next wait and what to do when it ends.
    public mutating func next() -> Step {
        let sleep = min(untilTelemetry ?? untilHealth, untilHealth)
        untilHealth -= sleep
        var refreshesTelemetry = false
        if let remaining = untilTelemetry, let interval = telemetryInterval {
            let left = remaining - sleep
            refreshesTelemetry = left <= 0
            untilTelemetry = refreshesTelemetry ? max(1, interval) : left
        }
        let checksRouteHealth = untilHealth <= 0
        if checksRouteHealth { untilHealth = currentHealthInterval }
        return Step(
            sleepSeconds: sleep,
            refreshesTelemetry: refreshesTelemetry,
            checksRouteHealth: checksRouteHealth
        )
    }

    /// Backs off periodic health probes once the route stays healthy for 3
    /// consecutive checks (`10s -> 20s -> 40s -> 60s`), including when 1s/10s
    /// traffic telemetry stays active (e.g. menu bar speed enabled), while
    /// resetting immediately back to `baseHealthInterval` on any failure.
    public mutating func recordRouteHealthOutcome(
        healthy: Bool,
        maxIdleIntervalSeconds: Int = 60
    ) {
        if healthy {
            consecutiveHealthyChecks = min(consecutiveHealthyChecks + 1, 16)
            if consecutiveHealthyChecks >= 3 {
                let effectiveMax = max(baseHealthInterval, maxIdleIntervalSeconds)
                var nextInterval = baseHealthInterval
                for _ in 0..<(consecutiveHealthyChecks - 2) {
                    if nextInterval >= effectiveMax {
                        nextInterval = effectiveMax
                        break
                    }
                    nextInterval = nextInterval > (effectiveMax / 2) ? effectiveMax : nextInterval * 2
                }
                currentHealthInterval = nextInterval
                untilHealth = currentHealthInterval
            }
        } else {
            consecutiveHealthyChecks = 0
            currentHealthInterval = baseHealthInterval
            untilHealth = min(untilHealth, baseHealthInterval)
        }
    }
}

/// Coalesces high-frequency telemetry and table/list updates while a primary
/// sidebar section switch is laying out and committing on the main run loop.
///
/// Deferring mutations until the next run-loop turn *after* AppKit finishes its
/// `beforeWaiting` layout/display/CA commit pass prevents telemetry ticks from
/// piling onto page switches and prevents reentrant `NSTableView` delegate
/// updates during visibility transitions.
@MainActor
public final class SectionTransitionCoalescer {
    public typealias SettleScheduler = (@escaping @MainActor () -> Void) -> Void

    public private(set) var isTransitionInFlight = false
    private var transitionGeneration: UInt64 = 0
    private var deferredOrder: [String] = []
    private var deferredActions: [String: @MainActor () -> Void] = [:]
    private let settleScheduler: SettleScheduler

    public init(settleScheduler: SettleScheduler? = nil) {
        self.settleScheduler = settleScheduler ?? Self.defaultSettleScheduler
    }

    /// Marks a navigation transition in flight until the main run loop commits
    /// layout/display, then flushes coalesced actions on the following turn.
    public func beginTransition() {
        transitionGeneration &+= 1
        let generation = transitionGeneration
        isTransitionInFlight = true
        settleScheduler { [weak self] in
            self?.finishTransition(generation: generation)
        }
    }

    /// Runs `action` immediately when idle, or coalesces it by `key` while a
    /// section transition is in flight so only the latest update runs once
    /// after layout settles.
    public func deferAction(key: String, _ action: @escaping @MainActor () -> Void) {
        guard isTransitionInFlight else {
            action()
            return
        }
        if deferredActions[key] == nil {
            deferredOrder.append(key)
        }
        deferredActions[key] = action
    }

    private func finishTransition(generation: UInt64) {
        guard generation == transitionGeneration else { return }
        isTransitionInFlight = false
        guard !deferredOrder.isEmpty else { return }
        let keys = deferredOrder
        let actions = deferredActions
        deferredOrder.removeAll(keepingCapacity: true)
        deferredActions.removeAll(keepingCapacity: true)
        for key in keys {
            actions[key]?()
        }
    }

    private static func defaultSettleScheduler(
        _ completion: @escaping @MainActor () -> Void
    ) {
        let observer = CFRunLoopObserverCreateWithHandler(
            kCFAllocatorDefault,
            CFRunLoopActivity.beforeWaiting.rawValue,
            false,
            CFIndex.max
        ) { _, _ in
            // Step onto the next main-queue turn after beforeWaiting so
            // deferred table/view updates never re-enter an active AppKit
            // layout or CoreAnimation commit pass.
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    completion()
                }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        CFRunLoopWakeUp(CFRunLoopGetMain())
    }
}
