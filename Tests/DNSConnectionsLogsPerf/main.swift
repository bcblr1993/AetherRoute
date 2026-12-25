import AetherRouteKit
import Combine
import Foundation
import OSLog

// Minimal shims so TunnelManager+DNSQueries.swift and LiveLogStore.swift compile standalone
enum AppLocalization {
    static func string(_ key: String) -> String { key }
}

enum TunnelManagerError: Error {
    case providerSessionUnavailable
}

@MainActor
final class TunnelManager {
    enum State: Equatable {
        case disconnected
        case connected
    }

    var state: State = .disconnected
    var isUIReviewMode = true
    var providerConnectionID = UUID()
    var dnsRuntimePolicy = DNSRuntimePolicy()
    var telemetryViewModel = NetworkTelemetryViewModelShim()
    var telemetryRateSampler = TelemetryRateSampler()
    var effectiveTelemetryConnectionLimit: UInt16 = 2_000
    var loadHandler: () async -> [DiagnosticLogLine] = { [] }

    static let runtimeLogger = Logger(subsystem: "com.aetherroute.test", category: "perf")

    func sendProviderMessage(_ data: Data, for connectionID: UUID? = nil) async throws -> Data {
        throw TunnelManagerError.providerSessionUnavailable
    }

    func publishTelemetry(
        _ snapshot: NetworkTelemetrySnapshot,
        requestedConnectionLimit: UInt16,
        at now: Date
    ) {
        telemetryViewModel.snapshot = snapshot
        telemetryViewModel.snapshotRevision &+= 1
    }

    func liveLogBatch(after cursor: LiveLogCursor) async -> LiveLogBatch {
        LiveLogBatch(lines: await loadHandler(), cursor: cursor, source: .live)
    }
}

@MainActor
final class NetworkTelemetryViewModelShim {
    var snapshot: NetworkTelemetrySnapshot = .empty
    var snapshotRevision: UInt64 = 0
}

@main
struct DNSConnectionsLogsPerfTests {
    @MainActor private static var failures: [String] = []

    @MainActor
    static func expect(_ condition: Bool, _ message: String) {
        if !condition {
            fputs("FAIL: \(message)\n", stderr)
            failures.append(message)
        }
    }

    private static func makeLargeConnections(
        count: Int,
        now: TimeInterval = 1_700_000_000,
        byteBoost: UInt64 = 0,
        includeTransient: Bool = false,
        transientTick: UInt64 = 1
    ) -> [ConnectionTelemetry] {
        var result: [ConnectionTelemetry] = []
        result.reserveCapacity(count + (includeTransient ? 1 : 0))
        for index in 0..<count {
            let isUDP = index % 5 == 0
            let isRule = index % 2 == 0
            let age = Double(index % 3_600)
            let chain: String = index % 3 == 0 ? "DIRECT" : "Balanced → Singapore \(index % 500 + 1)"
            let started = UInt64(max(0, now - age) * 1_000)
            result.append(ConnectionTelemetry(
                transport: isUDP ? .udp : .tcp,
                destination: "host\(index).example",
                destinationPort: isUDP ? 53 : 443,
                uploadTotal: UInt64(1_000 + index * 37) &+ byteBoost,
                downloadTotal: UInt64(10_000 + index * 911) &+ byteBoost &* 3,
                startedAtUnixMilliseconds: started,
                rule: isRule ? "DomainSuffix" : "Match",
                rulePayload: isRule ? "site\(index).example" : "",
                proxyChain: chain
            ))
        }
        if includeTransient {
            result.append(ConnectionTelemetry(
                transport: .tcp,
                destination: "review-transient-flow.example",
                destinationPort: 443,
                uploadTotal: 12_000 &+ transientTick,
                downloadTotal: 48_000 &+ transientTick &* 2,
                startedAtUnixMilliseconds: 1_700_000_000_000 &+ transientTick &* 1_000,
                rule: "MATCH",
                rulePayload: "",
                proxyChain: "Proxy"
            ))
        }
        return result
    }

    private static func measureMs(_ work: () -> Void) -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        work()
        let end = DispatchTime.now().uptimeNanoseconds
        return Double(end - start) / 1_000_000.0
    }

    @MainActor
    static func main() async {
        // -----------------------------------------------------------------
        // 1. Connections: ConnectionLiveRateTracker O(N) churn & correctness
        // -----------------------------------------------------------------
        do {
            // Correctness: occurrence shift fallback when one of two identical concurrent flows closes
            var tracker = ConnectionLiveRateTracker()
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)
            let dupA = ConnectionTelemetry(
                transport: .tcp, destination: "dup.example", destinationPort: 443,
                uploadTotal: 1_000, downloadTotal: 10_000, startedAtUnixMilliseconds: 1_700_000_000_000,
                rule: "MATCH", rulePayload: "", proxyChain: "Proxy"
            )
            let dupB = ConnectionTelemetry(
                transport: .tcp, destination: "dup.example", destinationPort: 443,
                uploadTotal: 5_000, downloadTotal: 50_000, startedAtUnixMilliseconds: 1_700_000_000_000,
                rule: "MATCH", rulePayload: "", proxyChain: "Proxy"
            )
            _ = tracker.update(items: ConnectionTableItem.identify([dupA, dupB]), at: t0)
            // dupA closed; dupB survived (now at occurrence 0) and gained +1000 up / +2000 down in 1s.
            let dupBSurvived = ConnectionTelemetry(
                transport: .tcp, destination: "dup.example", destinationPort: 443,
                uploadTotal: 6_000, downloadTotal: 52_000, startedAtUnixMilliseconds: 1_700_000_000_000,
                rule: "MATCH", rulePayload: "", proxyChain: "Proxy"
            )
            let shiftedItems = ConnectionTableItem.identify([dupBSurvived])
            let rates = tracker.update(items: shiftedItems, at: t0.addingTimeInterval(1.0))
            expect(rates[shiftedItems[0].id] != nil, "Rate tracker must compute rate for surviving shifted duplicate flow")
        }

        do {
            // Benchmark: 2,000 connections with 500 rotating new flows (exposes O(N^2) fallback scan)
            var tracker = ConnectionLiveRateTracker()
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)
            let base = makeLargeConnections(count: 2_000)
            let baseItems = ConnectionTableItem.identify(base)
            _ = tracker.update(items: baseItems, at: t0)

            var rotated = Array(base.dropFirst(500))
            for i in 0..<500 {
                rotated.append(ConnectionTelemetry(
                    transport: .tcp,
                    destination: "new-burst-\(i).example",
                    destinationPort: 443,
                    uploadTotal: UInt64(500 + i),
                    downloadTotal: UInt64(5_000 + i * 10),
                    startedAtUnixMilliseconds: 1_700_000_001_000 + UInt64(i),
                    rule: "MATCH",
                    rulePayload: "",
                    proxyChain: "Proxy"
                ))
            }
            let rotatedItems = ConnectionTableItem.identify(rotated)
            let burstMs = measureMs {
                let rates = tracker.update(items: rotatedItems, at: t0.addingTimeInterval(1.0))
                expect(rates.count == 1_500, "Expected 1500 surviving rates, got \(rates.count)")
            }
            print(String(format: "BENCH connection_rate_tracker_500_churn_ms=%.2f", burstMs))
            expect(burstMs < 25.0, "ConnectionLiveRateTracker 500-flow churn took \(String(format: "%.2f", burstMs))ms (O(N^2) regression; budget < 25ms)")
        }

        do {
            // Benchmark: 20 steady-state live-review ticks (2,000 connections + toggling transient flow)
            var tracker = ConnectionLiveRateTracker()
            var guardState = ConnectionTruncationGuard()
            var closedBuffer = RecentlyClosedConnectionBuffer()
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)
            let steadyMs = measureMs {
                for tick in 1...20 {
                    let conns = makeLargeConnections(
                        count: 2_000,
                        byteBoost: UInt64(tick) * 1_024,
                        includeTransient: tick % 2 == 1,
                        transientTick: UInt64(tick)
                    )
                    let items = ConnectionTableItem.identify(conns)
                    _ = tracker.update(items: items, at: t0.addingTimeInterval(Double(tick)))
                    guardState.record(active: conns, isTruncated: false, into: &closedBuffer)
                }
            }
            print(String(format: "BENCH connections_20_ticks_2000_flows_ms=%.2f", steadyMs))
        }

        // -----------------------------------------------------------------
        // 2. DNS: DNSRecentQueriesViewModel fast-path & revision memoization
        // -----------------------------------------------------------------
        do {
            let viewModel = DNSRecentQueriesViewModel()
            let ordinary = makeLargeConnections(count: 2_000)
            var publishCount = 0
            let cancellable = viewModel.objectWillChange.sink { _ in
                publishCount += 1
            }
            let dnsMs = measureMs {
                for _ in 0..<200 {
                    viewModel.ingestConnections(ordinary, runtimePolicy: nil)
                }
            }
            print(String(format: "BENCH dns_ingest_200x2000_ordinary_ms=%.2f", dnsMs))
            expect(publishCount == 0, "Ordinary flows without DNS data must never publish DNSRecentQueriesViewModel changes")
            expect(dnsMs < 100.0, "DNS ingest of 200x2000 ordinary flows took \(String(format: "%.2f", dnsMs))ms (budget < 100ms)")

            // Verify DNS record WITH timing still ingests properly after ordinary fast-path
            let dnsFlow = ConnectionTelemetry(
                transport: .tcp,
                destination: "api.example.com",
                destinationPort: 443,
                uploadTotal: 100,
                downloadTotal: 200,
                startedAtUnixMilliseconds: 1_700_000_000_000,
                rule: "DomainSuffix",
                rulePayload: "example.com",
                proxyChain: "DIRECT",
                dnsDurationMilliseconds: 12
            )
            viewModel.ingestConnections(ordinary + [dnsFlow], runtimePolicy: nil)
            expect(viewModel.store.count == 1, "Expected 1 DNS query record after ingesting measured DNS flow, got \(viewModel.store.count)")
            expect(publishCount == 1, "Expected exactly 1 publish when a new DNS record arrives, got \(publishCount)")

            // Closing the DNS flow (reverting to ordinary flows) must still clean up active key tracking
            viewModel.ingestConnections(ordinary, runtimePolicy: nil)
            // Re-opening same dedupe key after clear must stay suppressed when suppressed, and not duplicate while in LRU
            viewModel.ingestConnections(ordinary + [dnsFlow], runtimePolicy: nil)
            expect(viewModel.store.count == 1, "Previously seen closed DNS flow in LRU must not duplicate")

            // Fake-IP 198.18.x.x / 198.19.x.x flows (direct or in rulePayload) must still ingest
            let fakeIPFlow = ConnectionTelemetry(
                transport: .tcp,
                destination: "198.19.12.34",
                destinationPort: 443,
                uploadTotal: 100,
                downloadTotal: 200,
                startedAtUnixMilliseconds: 1_700_000_002_000,
                rule: "DomainSuffix",
                rulePayload: "fakeip.example.com",
                proxyChain: "Proxy"
            )
            let withDNSAndFakeIP = ordinary + [dnsFlow, fakeIPFlow]
            viewModel.ingestConnections(withDNSAndFakeIP, runtimePolicy: nil, snapshotRevision: 42)
            expect(viewModel.store.count == 2, "Fake-IP 198.19.12.34 flow must still ingest into DNS store")
            expect(viewModel.reverseLookup(fakeIP: "198.19.12.34")?.domain == "fakeip.example.com", "Fake-IP reverse lookup must resolve domain")

            // Revision memoization: repeated calls with same revision skip immediately
            let revMs = measureMs {
                for _ in 0..<200 {
                    viewModel.ingestConnections(withDNSAndFakeIP, runtimePolicy: nil, snapshotRevision: 42)
                }
            }
            print(String(format: "BENCH dns_ingest_200_same_revision_ms=%.3f", revMs))
            expect(revMs < 1.0, "Same-revision DNS ingest took \(String(format: "%.3f", revMs))ms (expected < 1ms)")
            _ = cancellable
        }

        // -----------------------------------------------------------------
        // 3. Logs: LiveLogStore publish coalescing & preformatted display cache
        // -----------------------------------------------------------------
        do {
            let tunnel = TunnelManager()
            let store = LiveLogStore()
            var lines: [DiagnosticLogLine] = []
            lines.reserveCapacity(2_000)
            for idx in 0..<2_000 {
                lines.append(DiagnosticLogLine(
                    id: idx,
                    process: "tunnel",
                    timestamp: "2026-12-25T12:00:0\(idx % 10).123Z",
                    kind: idx.isMultiple(of: 10) ? .error : .lifecycle,
                    category: idx.isMultiple(of: 2) ? "dns" : "flow",
                    message: idx.isMultiple(of: 3)
                        ? "stage=aggregate flows=\(idx) sessionsFailed=0"
                        : "stage=connectionReadiness success id=\(idx)"
                ))
            }
            tunnel.loadHandler = { lines }
            store.activate(tunnel: tunnel, isWindowVisible: false)

            var changeNotifications = 0
            let sub = store.objectWillChange.sink { _ in
                changeNotifications += 1
            }

            let start = DispatchTime.now().uptimeNanoseconds
            await store.refreshNow()
            let end = DispatchTime.now().uptimeNanoseconds
            let ingestMs = Double(end - start) / 1_000_000.0
            print(String(format: "BENCH livelog_ingest_2000_ms=%.2f notifications=%d", ingestMs, changeNotifications))
            expect(store.entries.count == 2_000, "Expected 2000 log entries")
            expect(changeNotifications <= 2, "LiveLogStore.refreshNow() fired \(changeNotifications) objectWillChange notifications (expected <= 2, coalesced)")

            // Incremental tick with 1 new line should fire <= 2 notifications and keep dedup intact
            changeNotifications = 0
            let nextLine = DiagnosticLogLine(
                id: 2_001,
                process: "tunnel",
                timestamp: "2026-12-25T12:01:00.456Z",
                kind: .lifecycle,
                category: "flow",
                message: "stage=connectionReadiness success"
            )
            tunnel.loadHandler = { [nextLine] }
            await store.refreshNow()
            expect(changeNotifications <= 2, "Incremental LiveLogStore.refreshNow() fired \(changeNotifications) objectWillChange notifications (expected <= 2)")

            // Verify unchanged poll fires 0 notifications
            changeNotifications = 0
            await store.refreshNow()
            expect(changeNotifications == 0, "Duplicate LiveLogStore.refreshNow() must fire 0 notifications, got \(changeNotifications)")

            store.deactivate()
            _ = sub
        }

        if !failures.isEmpty {
            fputs("DNSConnectionsLogsPerfTests failed with \(failures.count) failure(s).\n", stderr)
            exit(1)
        }
        print("DNSConnectionsLogsPerfTests passed!")
    }
}
