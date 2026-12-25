import Testing
@testable import AetherRouteKit

@Suite("Telemetry polling schedule")
struct TelemetryPollingScheduleTests {
    /// Runs the schedule for `seconds` and returns when each action happened.
    private func timeline(_ cadence: TelemetryCadence, seconds: Int) -> (telemetry: [Int], health: [Int]) {
        var schedule = TelemetryPollingSchedule(cadence: cadence, healthIntervalSeconds: 15)
        var clock = 0
        var telemetry: [Int] = []
        var health: [Int] = []
        while clock < seconds {
            let step = schedule.next()
            #expect(step.sleepSeconds > 0)
            clock += step.sleepSeconds
            if step.refreshesTelemetry { telemetry.append(clock) }
            if step.checksRouteHealth { health.append(clock) }
        }
        return (telemetry, health)
    }

    @Test("the strongest demand across surfaces decides the cadence")
    func strongestDemandWins() {
        #expect(TelemetryCadence.resolve(realtimeSources: 1, backgroundSources: 2) == .realtime)
        #expect(TelemetryCadence.resolve(realtimeSources: 0, backgroundSources: 1) == .background)
        #expect(TelemetryCadence.resolve(realtimeSources: 0, backgroundSources: 0) == .healthOnly)
    }

    @Test("menu bar real-time traffic keeps 1 s polling when windows are closed or backgrounded")
    func menuBarTrafficKeepsRealtimePolling() {
        #expect(
            TelemetryCadence.resolve(
                realtimeSources: 0,
                backgroundSources: 0,
                isMenuBarTrafficEnabled: true,
                isTrafficStatisticsEnabled: false
            ) == .realtime
        )
        #expect(
            TelemetryCadence.resolve(
                realtimeSources: 0,
                backgroundSources: 1,
                isMenuBarTrafficEnabled: true,
                isTrafficStatisticsEnabled: true
            ) == .realtime
        )
        #expect(
            TelemetryCadence.resolve(
                realtimeSources: 0,
                backgroundSources: 0,
                isMenuBarTrafficEnabled: false,
                isTrafficStatisticsEnabled: true
            ) == .statistics
        )
    }

    @Test("frontmost: traffic every 1 s, route health every 15 s")
    func realtimeCadence() {
        let result = timeline(.realtime, seconds: 30)
        #expect(result.telemetry == Array(1...30))
        #expect(result.health == [15, 30])
    }

    @Test("visible behind another app: traffic every 10 s, route health still every 15 s")
    func backgroundCadenceKeepsHealthInterval() {
        let result = timeline(.background, seconds: 60)
        #expect(result.telemetry == [10, 20, 30, 40, 50, 60])
        #expect(result.health == [15, 30, 45, 60])
    }

    @Test("statistics only: traffic once a minute, route health still every 15 s")
    func statisticsCadenceKeepsHealthInterval() {
        let result = timeline(.statistics, seconds: 120)
        #expect(result.telemetry == [60, 120])
        #expect(result.health == [15, 30, 45, 60, 75, 90, 105, 120])
    }

    @Test("nothing visible: no traffic polling, route health every 15 s")
    func healthOnlyCadence() {
        let result = timeline(.healthOnly, seconds: 45)
        #expect(result.telemetry.isEmpty)
        #expect(result.health == [15, 30, 45])
    }

    @Test("idle health-only schedule backs off after 3 healthy checks and resets immediately on failure")
    func idleHealthOnlyScheduleBacksOffAfterHealthyStreakAndResetsOnFailure() {
        var schedule = TelemetryPollingSchedule(cadence: .healthOnly, healthIntervalSeconds: 10)
        // First 2 healthy steps stay at base 10s interval.
        let s1 = schedule.next()
        #expect(s1.sleepSeconds == 10)
        #expect(s1.checksRouteHealth)
        schedule.recordRouteHealthOutcome(healthy: true, maxIdleIntervalSeconds: 60)

        let s2 = schedule.next()
        #expect(s2.sleepSeconds == 10)
        schedule.recordRouteHealthOutcome(healthy: true, maxIdleIntervalSeconds: 60)

        let s3 = schedule.next()
        #expect(s3.sleepSeconds == 10)
        // 3rd consecutive healthy check steps interval up: 10 -> 20 -> 40 -> 60.
        schedule.recordRouteHealthOutcome(healthy: true, maxIdleIntervalSeconds: 60)
        #expect(schedule.next().sleepSeconds == 20)

        schedule.recordRouteHealthOutcome(healthy: true, maxIdleIntervalSeconds: 60)
        #expect(schedule.next().sleepSeconds == 40)

        schedule.recordRouteHealthOutcome(healthy: true, maxIdleIntervalSeconds: 60)
        #expect(schedule.next().sleepSeconds == 60)

        schedule.recordRouteHealthOutcome(healthy: true, maxIdleIntervalSeconds: 60)
        #expect(schedule.next().sleepSeconds == 60)

        // Failure resets immediately back to 10s.
        schedule.recordRouteHealthOutcome(healthy: false, maxIdleIntervalSeconds: 60)
        #expect(schedule.next().sleepSeconds == 10)
    }

    @Test("realtime cadence still backs off route health probes after healthy streak while preserving 1 s telemetry")
    func realtimeCadenceBacksOffRouteHealthAfterHealthyStreakAndResetsOnFailure() {
        var schedule = TelemetryPollingSchedule(cadence: .realtime, healthIntervalSeconds: 10)
        for expectedTick in 1...30 {
            let step = schedule.next()
            #expect(step.sleepSeconds == 1)
            #expect(step.refreshesTelemetry)
            if step.checksRouteHealth {
                #expect([10, 20, 30].contains(expectedTick))
                schedule.recordRouteHealthOutcome(healthy: true, maxIdleIntervalSeconds: 60)
            }
        }
        // After 3rd healthy check at 30s, interval doubles to 20s -> next health check at 50s (tick 20 after 30).
        var healthTicksAfter30: [Int] = []
        for offset in 1...30 {
            let step = schedule.next()
            #expect(step.sleepSeconds == 1)
            #expect(step.refreshesTelemetry)
            if step.checksRouteHealth {
                healthTicksAfter30.append(30 + offset)
                schedule.recordRouteHealthOutcome(healthy: true, maxIdleIntervalSeconds: 60)
            }
        }
        #expect(healthTicksAfter30 == [50])

        // A single failure resets the interval immediately back to <= 10s.
        schedule.recordRouteHealthOutcome(healthy: false, maxIdleIntervalSeconds: 60)
        var firstHealthAfterFailure: Int?
        for offset in 1...15 {
            let step = schedule.next()
            if step.checksRouteHealth {
                firstHealthAfterFailure = offset
                break
            }
        }
        #expect(firstHealthAfterFailure == 10)
    }

    @MainActor
    @Test("section transition coalescer defers mid-switch updates and flushes latest once per key")
    func sectionTransitionCoalescerDefersAndFlushesLatestPerKey() {
        var callbacks: [@MainActor () -> Void] = []
        let coalescer = SectionTransitionCoalescer { completion in
            callbacks.append(completion)
        }

        var log: [String] = []
        coalescer.deferAction(key: "telemetry") { log.append("idle") }
        #expect(log == ["idle"])

        coalescer.beginTransition()
        #expect(coalescer.isTransitionInFlight)
        coalescer.deferAction(key: "telemetry") { log.append("t1") }
        coalescer.deferAction(key: "table.connections") { log.append("r1") }
        coalescer.deferAction(key: "telemetry") { log.append("t2") }
        coalescer.beginTransition()
        coalescer.deferAction(key: "table.connections") { log.append("r2") }

        #expect(log == ["idle"])
        #expect(callbacks.count == 2)

        // Stale first settle callback must not end the newer transition.
        callbacks[0]()
        #expect(coalescer.isTransitionInFlight)
        #expect(log == ["idle"])

        // Latest settle callback completes transition and flushes latest per key once.
        callbacks[1]()
        #expect(!coalescer.isTransitionInFlight)
        #expect(log == ["idle", "t2", "r2"])
    }
}
