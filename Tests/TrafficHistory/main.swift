import Foundation

@main struct TrafficHistoryTests {
    static func main() {
        let origin = Date(timeIntervalSince1970: 1_000)
        var history = TrafficHistory()
        for i in 0...60 {
            history.append(download: Double(i), upload: 0, at: origin.addingTimeInterval(Double(i)))
        }
        precondition(history.samples.count == 31)
        precondition(history.samples.first?.download == 30)
        var background = TrafficHistory()
        for i in stride(from: 0, through: 60, by: 10) {
            background.append(download: Double(i), upload: 0, at: origin.addingTimeInterval(Double(i)))
        }
        precondition(background.samples.map(\.download) == [30, 40, 50, 60])
        let now = origin.addingTimeInterval(60)
        precondition(TrafficHistory.position(of: background.samples[1], at: now) > 0.33)
        precondition(TrafficHistory.position(of: background.samples[1], at: now) < 0.34)
        precondition(background.visible(at: origin.addingTimeInterval(91)).isEmpty)
        background.append(download: 9, upload: 7, at: origin.addingTimeInterval(120))
        precondition(background.samples.count == 1, "A long gap must not fabricate 30 seconds of samples")
        background.append(download: 10, upload: 8, at: origin.addingTimeInterval(120.2))
        precondition(background.samples.count == 1 && background.samples[0].download == 10)
        background.append(download: 2, upload: 0, at: origin)
        var realtime3s = TrafficHistory()
        for i in stride(from: 0, through: 60, by: 3) {
            realtime3s.append(download: Double(i), upload: 0, at: origin.addingTimeInterval(Double(i)))
        }
        precondition(realtime3s.samples.count == 11)
        precondition(realtime3s.samples.first?.download == 30)
        precondition(realtime3s.samples.last?.download == 60)
        precondition(background.visible(at: origin.addingTimeInterval(-1)).isEmpty)

        var idleHistory = TrafficHistory()
        precondition(!idleHistory.hasActiveTraffic, "Empty history must report no active traffic")
        idleHistory.append(download: 0, upload: 0, at: origin)
        idleHistory.append(download: 0, upload: 0, at: origin.addingTimeInterval(3))
        precondition(!idleHistory.hasActiveTraffic, "Zero-rate history samples must report no active traffic so 12 FPS TimelineView pauses")
        idleHistory.append(download: 512, upload: 0, at: origin.addingTimeInterval(6))
        precondition(idleHistory.hasActiveTraffic, "Non-zero rate sample must activate traffic history animation")

        // Memory telemetry history, peak tracking, sparkline normalization, and host footprint reader.
        let hostFootprint = ProcessMemoryFootprint.currentBytes()
        precondition(hostFootprint > 512 * 1_024, "Host process physical footprint (\(hostFootprint)) must be positive")

        var memoryHistory = TrafficHistory()
        memoryHistory.append(
            download: 1_000,
            upload: 500,
            coreMemoryBytes: 14_000_000,
            appMemoryBytes: 48_000_000,
            at: origin
        )
        memoryHistory.append(
            download: 2_000,
            upload: 800,
            coreMemoryBytes: 15_500_000,
            appMemoryBytes: 51_200_000,
            at: origin.addingTimeInterval(3)
        )
        memoryHistory.append(
            download: 1_500,
            upload: 600,
            coreMemoryBytes: 14_800_000,
            appMemoryBytes: 49_500_000,
            at: origin.addingTimeInterval(6)
        )
        let visibleMemory = memoryHistory.visible(at: origin.addingTimeInterval(6))
        precondition(visibleMemory.count == 3)
        precondition(TrafficHistory.peakCoreMemory(in: visibleMemory) == 15_500_000)
        precondition(TrafficHistory.peakAppMemory(in: visibleMemory) == 51_200_000)

        let normalizedCore = TrafficHistory.normalizedMemorySeries(
            visibleMemory.map(\.coreMemoryBytes)
        )
        precondition(normalizedCore.count == 3)
        precondition(normalizedCore.allSatisfy { (0.15...0.85).contains($0) }, "Normalized memory sparkline must stay within breathing-room bounds: \(normalizedCore)")
        precondition(normalizedCore[1] > normalizedCore[0] && normalizedCore[1] > normalizedCore[2], "Peak sample must sit highest on the sparkline")

        let flatSeries = TrafficHistory.normalizedMemorySeries([48_000_000, 48_000_000, 48_000_000])
        precondition(flatSeries == [0.5, 0.5, 0.5], "Steady memory must render centered rather than pinned to 0 or 1")

        // Extended 5-minute retention for 1m / 5m Overview windows.
        var extended = TrafficHistory(retentionWindow: TrafficHistory.extendedRetentionWindow)
        for sec in stride(from: 0, through: 420, by: 10) {
            extended.append(download: Double(sec + 100), upload: 50, at: origin.addingTimeInterval(Double(sec)))
        }
        let end = origin.addingTimeInterval(420)
        precondition(extended.samples.first?.date == origin.addingTimeInterval(120), "Extended retention must prune samples older than 5 minutes")
        precondition(extended.visible(at: end, window: 60).count == 7, "1-minute window should expose 7 samples at 10s spacing")
        precondition(extended.visible(at: end, window: 5 * 60).count == 31, "5-minute window should expose 31 samples at 10s spacing")

        print("Traffic history passed: 1s/3s/10s samples, 30s/5m retention, time axis, gaps, coalescing, clock rollback, active-traffic detection, memory telemetry.")
    }
}
