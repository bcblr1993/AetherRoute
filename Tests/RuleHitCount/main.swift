import AetherRouteKit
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

        // Ingest [A, B, C]
        store.ingest(connections: [connA, connB, connC])
        expect(store.stat(forRule: "DOMAIN-SUFFIX,a.example.com")?.hitCount == 1, "Expected A hitCount 1")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,b.example.com")?.hitCount == 1, "Expected B hitCount 1")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,c.example.com")?.hitCount == 1, "Expected C hitCount 1")

        // Replace middle element: [A, D, C] has identical count (3), firstStart (1000), and lastStart (3000).
        // Order-independent identity fingerprint must detect D and record its hit without double-counting A or C.
        store.ingest(connections: [connA, connD, connC])
        expect(store.stat(forRule: "DOMAIN-SUFFIX,d.example.com")?.hitCount == 1, "Mid-list replacement D was missed by fingerprint!")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,a.example.com")?.hitCount == 1, "A must not be double-counted")
        expect(store.stat(forRule: "DOMAIN-SUFFIX,c.example.com")?.hitCount == 1, "C must not be double-counted")

        // Re-ingesting identical set in different order must not double-count
        store.ingest(connections: [connC, connD, connA])
        expect(store.stat(forRule: "DOMAIN-SUFFIX,d.example.com")?.hitCount == 1, "Reordered set must not double-count D")

        print("RuleHitCount tests passed.")
    }
}
