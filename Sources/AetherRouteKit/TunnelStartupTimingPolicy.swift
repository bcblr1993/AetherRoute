import Foundation

/// Shared upper bounds for the host and packet-provider startup sequence.
///
/// Profiles that use GeoIP or GeoSite resources can spend several seconds
/// compiling their routing matchers before the protocol core reports ready.
/// The provider must therefore get a meaningful initialization window while
/// still finishing before the host watchdog supplies a final safety bound.
public enum TunnelStartupTimingPolicy {
    public static let providerCoreReadinessTimeoutSeconds = 20
    /// Guards only the window between requesting a connection and the provider
    /// reporting connected; it is cancelled the moment that happens. Route
    /// readiness runs afterwards in the background, so this bound is
    /// deliberately independent of the selector timeouts below — a slow node
    /// must never lengthen the time it takes to notice a stuck connection.
    public static let hostConnectionWatchdogTimeoutSeconds = 60
    /// Real VLESS/Hysteria2 cold starts in a fresh Network Extension can spend
    /// well over five seconds on DNS, transport and TLS even though the route
    /// is healthy — measured nodes have needed close to nine. Because readiness
    /// no longer gates the connection (the tunnel is usable as soon as its
    /// network settings install, and a failed probe only marks the route
    /// degraded), a longer budget costs the user nothing and stops healthy but
    /// distant nodes from being reported as dead.
    public static let selectorReadinessPerMemberTimeoutMilliseconds: UInt32 = 10_000
    /// Responsive timeout for probing the currently selected route during routine health checks.
    public static let activeRouteProbeTimeoutMilliseconds: UInt32 = 6_000
    public static let selectorReadinessMaximumMemberCount = 64
    public static let selectorReadinessMaximumConcurrency = 8
    public static let selectorReadinessResponseGraceSeconds = 2
    /// When the live traffic dashboard (or connections inspector / menu bar
    /// speed) is actively visible, telemetry polls at 1s cadence to align with
    /// the protocol core's 1s speed window without dropping intermediate samples.
    public static let activeTelemetryPollingIntervalSeconds = 1
    /// When the dashboard is idle, in background, or running in tray, telemetry
    /// steps down to 10 seconds to conserve battery and CPU.
    public static let backgroundTelemetryPollingIntervalSeconds = 10
    /// Traffic statistics alone. The engine's lifetime totals make the split
    /// exact however rarely it is sampled, so this only bounds how much a
    /// crash or an extension restart can lose.
    public static let statisticsTelemetryPollingIntervalSeconds = 60
    /// Legacy alias for backward compatibility with existing tests and call sites.
    public static let telemetryPollingIntervalSeconds = backgroundTelemetryPollingIntervalSeconds
    /// How often an automatic route is checked (15 s before 1.6.0). Each
    /// check is one active-node latency probe and one 204 request.
    public static let automaticRouteHealthIntervalSeconds = 10
    public static let automaticRouteFailoverAttemptCount = 8
    /// Routine health checks confirm a timeout once and allow one retry after
    /// child rescan / failover selection instead of exhausting all 8 cold-start retries.
    public static let automaticRouteRoutineHealthAttemptCount = 3
    public static let automaticRouteFailureThreshold = 2
    /// A failed check is repeated once on the same node after this pause
    /// before the group moves to another node, so a single lost probe does
    /// not switch a working route.
    public static let automaticRouteFailureConfirmationDelayMilliseconds = 1_000
    /// While failover mode uses a backup, the group is scanned this often to
    /// see whether the preferred node answers again.
    public static let failoverRecoveryScanIntervalSeconds = 60
    /// Consecutive scans the preferred node must answer before traffic goes
    /// back to it.
    public static let failoverRecoveryRequiredStreak = 2
    /// Groups with automatic switching that are checked after connecting,
    /// beyond the one the catch-all rule uses.
    public static let maximumMonitoredAutomaticGroupCount = 4
    /// Manual mode stays pinned to the selected leaf, but a single lost
    /// readiness request must not turn a healthy node into a failed profile
    /// switch. These retries never select a sibling node.
    public static let manualRouteReadinessAttemptCount = 3
    /// Immediately after a profile restart, the selector can report the
    /// pinned leaf as unavailable while its transport is still warming up.
    /// Space retries far enough apart to observe that transition instead of
    /// issuing three equivalent probes in the same scheduler slice.
    public static let activeRouteReadinessRetryDelayMilliseconds = 750
    /// The external data-plane check is intentionally independent from the
    /// selector probe. Retry the same active route so an isolated HTTP timeout
    /// cannot force an otherwise healthy connection to roll back.
    public static let routeDataPlaneReadinessAttemptCount = 3
    public static let routeReadinessRetryDelayMilliseconds = 250
    /// Candidates are already ordered by a common provider latency batch.
    /// This independent data-plane request mirrors the selector cold-start
    /// allowance so a node is never rejected by the stricter of two budgets.
    public static let automaticRouteCandidateProbeTimeoutSeconds = 10
    /// Covers all eight bounded selector batches (64 members / concurrency 8)
    /// at the member timeout, plus reply and scheduling grace.
    public static let automaticRouteProviderMessageTimeoutSeconds = 90
    /// `clash_shutdown` only cancels; the embedded Tokio runtime is not
    /// destroyed until every task observes that cancellation. Against a node
    /// that has stopped answering, tasks blocked on their own I/O deadlines
    /// have been measured taking over four minutes to unwind — far longer than
    /// any budget a user should wait behind. Disconnect therefore never blocks
    /// on the join; this bound applies to the opposite edge, where a *new*
    /// tunnel start finds the previous engine still winding down.
    ///
    /// The engine ABI is process-wide and handle-free, so the replacement
    /// cannot simply start alongside it. Wait this long for a clean handoff,
    /// then relaunch the extension process rather than run two engines that
    /// share one cancellation registry. Sized to leave the readiness budget
    /// intact underneath the host connection watchdog.
    public static let providerEngineHandoffWaitTimeoutSeconds = 15
    /// How long the provider keeps running after reporting a failed handoff, so
    /// the host receives the error over XPC before the process exits.
    public static let providerEngineRelaunchDelayMilliseconds = 1_000
    /// Upper bound on how long one recovery attempt waits for the engine to
    /// rebuild its network state.
    ///
    /// The reset is a synchronous FFI call, and when the host has *no* uplink
    /// at all it blocks inside the engine rather than failing fast — measured
    /// at 4.75s on a hotspot drop, and on the following attempt it never
    /// returned. Recovery must not inherit that: a reset which overruns this
    /// bound is abandoned and the attempt continues to the settings reinstall,
    /// which does not depend on the engine and can restore routing on its own.
    public static let providerNetworkResetWaitSeconds: TimeInterval = 3
    public static let hostDisconnectionWatchdogTimeoutSeconds = 35
    /// Upper bound on how long the host allows a tunnel in `.recovering` to stay
    /// reasserting before triggering an automatic reconnect.
    public static let hostRecoveryWatchdogTimeoutSeconds = 45

    /// The embedded selector runs bounded batches and adds a two-second reply
    /// grace period. Keep the host deadline beyond that hard upper bound so a
    /// large subscription cannot be mistaken for a dead provider while still
    /// keeping cancellation and shutdown finite.
    public static let selectorReadinessProviderMessageTimeoutSeconds =
        ((selectorReadinessMaximumMemberCount
            + selectorReadinessMaximumConcurrency - 1)
            / selectorReadinessMaximumConcurrency)
        * Int(selectorReadinessPerMemberTimeoutMilliseconds / 1_000)
        + selectorReadinessResponseGraceSeconds
        + 4

    public static var providerCoreReadinessTimeout: Duration {
        .seconds(providerCoreReadinessTimeoutSeconds)
    }

    public static var hostConnectionWatchdogTimeout: Duration {
        .seconds(hostConnectionWatchdogTimeoutSeconds)
    }

    public static var hostDisconnectionWatchdogTimeout: Duration {
        .seconds(hostDisconnectionWatchdogTimeoutSeconds)
    }

    public static var hostRecoveryWatchdogTimeout: Duration {
        .seconds(hostRecoveryWatchdogTimeoutSeconds)
    }

    public static var selectorReadinessProviderMessageTimeout: Duration {
        .seconds(selectorReadinessProviderMessageTimeoutSeconds)
    }

    public static var automaticRouteProviderMessageTimeout: Duration {
        .seconds(automaticRouteProviderMessageTimeoutSeconds)
    }

    /// Default timeout for general provider messages (status, telemetry, diagnostics).
    /// Elevated to 10 seconds to accommodate cold start IPC queueing and slow upstream DNS resolution.
    public static let standardProviderMessageTimeoutSeconds = 10
    public static var standardProviderMessageTimeout: Duration {
        .seconds(standardProviderMessageTimeoutSeconds)
    }
}
