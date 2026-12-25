import AetherRouteKit
import Combine
import Foundation

@MainActor
private func expect(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

private func makeConn(
    destination: String,
    port: UInt16 = 443,
    startedAt: UInt64,
    rule: String = "DOMAIN-SUFFIX",
    payload: String
) -> ConnectionTelemetry {
    ConnectionTelemetry(
        transport: .tcp,
        destination: destination,
        destinationPort: port,
        uploadTotal: 100,
        downloadTotal: 200,
        startedAtUnixMilliseconds: startedAt,
        rule: rule,
        rulePayload: payload,
        proxyChain: "Proxy"
    )
}

private func makeLargeFixtureConnections(count: Int) -> [ConnectionTelemetry] {
    var result: [ConnectionTelemetry] = []
    result.reserveCapacity(count)
    for index in 0..<count {
        let isUDP = index % 5 == 0
        let isRule = index % 2 == 0
        result.append(ConnectionTelemetry(
            transport: isUDP ? .udp : .tcp,
            destination: "host\(index).example",
            destinationPort: isUDP ? 53 : 443,
            uploadTotal: UInt64(1_000 + index * 37),
            downloadTotal: UInt64(10_000 + index * 911),
            startedAtUnixMilliseconds: 1_700_000_000_000 &+ UInt64(index) &* 1_000,
            rule: isRule ? "DOMAIN-SUFFIX" : "MATCH",
            rulePayload: isRule ? "site\(index).example" : "",
            proxyChain: index % 3 == 0 ? "DIRECT" : "Balanced"
        ))
    }
    return result
}

@main
struct RuleHitCountTestRunner {
    @MainActor
    static func main() {
        let store = RuleHitCountStore.shared
        store.reset()

        let connA = makeConn(destination: "a.example.com", startedAt: 1000, payload: "a.example.com")
        let connB = makeConn(destination: "b.example.com", startedAt: 2000, payload: "b.example.com")
        let connC = makeConn(destination: "c.example.com", startedAt: 3000, payload: "c.example.com")
        let connD = makeConn(destination: "d.example.com", startedAt: 2500, payload: "d.example.com")

        // 1. Mid-list replacement and reordering deduplication
        store.ingest(connections: [connA, connB, connC])
        expect(store.stat(forRule: "DOMAIN-SUFFIX,a.example.com")?.hitCount == 1, "Expected A hitCount 1")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,b.example.com")?.hitCount == 1, "Expected B hitCount 1")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,c.example.com")?.hitCount == 1, "Expected C hitCount 1")

        store.ingest(connections: [connA, connD, connC])
        expect(store.stat(forRule: "DOMAIN-SUFFIX,d.example.com")?.hitCount == 1, "Mid-list replacement D was missed by fingerprint!")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,a.example.com")?.hitCount == 1, "A must not be double-counted")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,c.example.com")?.hitCount == 1, "C must not be double-counted")

        store.ingest(connections: [connC, connD, connA])
        expect(store.stat(forRule: "DOMAIN-SUFFIX,d.example.com")?.hitCount == 1, "Reordered set must not double-count D")

        // 2. RuleHitCountTracker cascade eviction regression (100 permanent + 60 transient > 128 cap)
        var tracker = RuleHitCountTracker(maxTrackedConnectionIDs: 128)
        let permanentTrackerPairs: [(id: String, rule: String)] = (0..<100).map { i in
            (id: "perm-\(i)", rule: "DOMAIN-SUFFIX,perm\(i).example")
        }
        let trackerStart = DispatchTime.now().uptimeNanoseconds
        for tick in 1...60 {
            var batch = permanentTrackerPairs
            batch.append((id: "transient-\(tick)", rule: "MATCH"))
            tracker.record(connections: batch)
        }
        let trackerElapsedMs = Double(DispatchTime.now().uptimeNanoseconds - trackerStart) / 1_000_000.0
        print(String(format: "BENCH tracker_60_ticks_100_perm: %.2f ms", trackerElapsedMs))
        let perm0Count = tracker.stat(forRule: "DOMAIN-SUFFIX,perm0.example")?.hitCount ?? 0
        let perm50Count = tracker.stat(forRule: "DOMAIN-SUFFIX,perm50.example")?.hitCount ?? 0
        let trackerMatchCount = tracker.stat(forRule: "MATCH")?.hitCount ?? 0
        print("CHECK tracker perm0=\(perm0Count) perm50=\(perm50Count) match=\(trackerMatchCount)")

        // 3. RuleHitCountStore 2,000-flow large-fixture soak cascade eviction & hidden-page broadcast regression
        store.reset()
        var hiddenPublishCount = 0
        let cancellable = store.objectWillChange.sink { _ in
            hiddenPublishCount += 1
        }
        let baseConnections = makeLargeFixtureConnections(count: 2_000)
        let storeStart = DispatchTime.now().uptimeNanoseconds
        var oddTicks = 0
        for tick in 1...120 {
            var snapshot = baseConnections
            if tick % 2 == 1 {
                oddTicks += 1
                snapshot.append(makeConn(
                    destination: "review-transient-flow.example",
                    startedAt: 1_800_000_000_000 &+ UInt64(tick) &* 1_000,
                    rule: "MATCH",
                    payload: ""
                ))
            }
            store.ingest(connections: snapshot)
        }
        let storeElapsedMs = Double(DispatchTime.now().uptimeNanoseconds - storeStart) / 1_000_000.0
        cancellable.cancel()

        let site0Hits = store.stat(forRule: "DOMAIN-SUFFIX,site0.example")?.hitCount ?? 0
        let site2Hits = store.stat(forRule: "DOMAIN-SUFFIX,site2.example")?.hitCount ?? 0
        let matchHits = store.stat(forRule: "MATCH")?.hitCount ?? 0
        print(String(format: "BENCH store_120_ticks_2000_flows: %.2f ms (hiddenPublishes=%d, site0=%llu, site2=%llu, match=%llu)",
                     storeElapsedMs, hiddenPublishCount, site0Hits, site2Hits, matchHits))

        // Lookup benchmark: 500 rules x 100 passes (string parse path vs pre-normalized key path)
        let lookupStart = DispatchTime.now().uptimeNanoseconds
        var lookupHits: UInt64 = 0
        for _ in 0..<100 {
            for idx in 0..<500 {
                if let stat = store.stat(forRule: "DOMAIN-SUFFIX,site\(idx).example") {
                    lookupHits &+= stat.hitCount
                }
            }
        }
        let lookupElapsedMs = Double(DispatchTime.now().uptimeNanoseconds - lookupStart) / 1_000_000.0
        print(String(format: "BENCH store_50000_lookups_forRule: %.2f ms (hits=%llu)", lookupElapsedMs, lookupHits))

        let preNormalizedKeys = (0..<500).map { RuleHitCountStore.normalizedKey(kind: "DOMAIN-SUFFIX", criteria: "site\($0).example") }
        let fastLookupStart = DispatchTime.now().uptimeNanoseconds
        var fastLookupHits: UInt64 = 0
        for _ in 0..<100 {
            for key in preNormalizedKeys {
                if let stat = store.stat(normalizedKey: key) {
                    fastLookupHits &+= stat.hitCount
                }
            }
        }
        let fastLookupElapsedMs = Double(DispatchTime.now().uptimeNanoseconds - fastLookupStart) / 1_000_000.0
        print(String(format: "BENCH store_50000_lookups_normalizedKey: %.2f ms (hits=%llu)", fastLookupElapsedMs, fastLookupHits))

        // 4. Verify bounded pruning of 6,000 closed transient flows without evicting 2,000 live flows
        var transientBatch = baseConnections
        for tick in 1_000..<7_000 {
            transientBatch.append(makeConn(
                destination: "short-lived-\(tick).example",
                startedAt: 1_900_000_000_000 &+ UInt64(tick),
                rule: "MATCH",
                payload: ""
            ))
            if transientBatch.count >= 2_500 {
                store.ingest(connections: transientBatch)
                transientBatch = baseConnections
            }
        }
        store.ingest(connections: baseConnections)
        expect(store.trackedIdentityCount <= 4_608, "Expected bounded trackedIdentityCount <= 4608, got \(store.trackedIdentityCount)")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,site0.example")?.hitCount == 1, "Live flow site0 was evicted during closed-flow pruning")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,site1998.example")?.hitCount == 1, "Live flow site1998 was evicted during closed-flow pruning")

        // 5. Verify active UI observing coalesces objectWillChange cleanly
        var activePublishCount = 0
        let activeCancellable = store.objectWillChange.sink { _ in
            activePublishCount += 1
        }
        store.setUIObserving(true)
        var activeSnapshot = baseConnections
        activeSnapshot.append(makeConn(
            destination: "active-ui-flow-1.example",
            startedAt: 2_000_000_000_001,
            rule: "MATCH",
            payload: ""
        ))
        store.ingest(connections: activeSnapshot)
        activeSnapshot.append(makeConn(
            destination: "active-ui-flow-2.example",
            startedAt: 2_000_000_000_002,
            rule: "MATCH",
            payload: ""
        ))
        store.ingest(connections: activeSnapshot)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        store.setUIObserving(false)
        activeCancellable.cancel()
        expect(activePublishCount == 1, "Expected two back-to-back ingests while UI active to coalesce into 1 objectWillChange, got \(activePublishCount)")

        expect(perm0Count == 1, "RuleHitCountTracker cascade-evicted permanent connection perm0 (got hitCount=\(perm0Count), expected 1)")
        expect(perm50Count == 1, "RuleHitCountTracker cascade-evicted permanent connection perm50 (got hitCount=\(perm50Count), expected 1)")
        expect(trackerMatchCount == 60, "RuleHitCountTracker expected MATCH hitCount=60, got \(trackerMatchCount)")
        expect(site0Hits == 1, "RuleHitCountStore cascade-evicted permanent flow site0 (got hitCount=\(site0Hits), expected 1)")
        expect(site2Hits == 1, "RuleHitCountStore cascade-evicted permanent flow site2 (got hitCount=\(site2Hits), expected 1)")
        expect(matchHits == UInt64(1_000 + oddTicks), "RuleHitCountStore expected MATCH hitCount=\(1_000 + oddTicks), got \(matchHits)")
        expect(hiddenPublishCount == 0, "RuleHitCountStore must not fire objectWillChange while Rules UI is inactive (got \(hiddenPublishCount) publishes)")
        expect(fastLookupHits == lookupHits, "Pre-normalized lookup hits must match string-parse lookup hits")
        expect(storeElapsedMs < 200.0, "RuleHitCountStore 120 ticks x 2000 flows took \(storeElapsedMs)ms (budget < 200ms)")

        print("RuleHitCount tests passed.")
    }
}
