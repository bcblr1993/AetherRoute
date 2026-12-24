import Foundation

typealias Metrics = InstrumentMetrics
for rejected in [0, 10] {
    let split = Metrics.Split(proxied: 0, direct: 0, rejected: rejected)
    precondition(split.proxyPercent == nil)
    precondition(split.dots(columns: 20) == (0, 0))
}
let split = Metrics.Split(proxied: 1, direct: 1, rejected: 8)
precondition(split.proxyPercent == 10 && split.dots(columns: 20) == (2, 2))
precondition(Metrics.latency(tested: false, delay: nil) == .unknown)
precondition(Metrics.latency(tested: true, delay: nil) == .failed)
precondition(Metrics.latency(tested: true, delay: 0) == .failed)
precondition(Metrics.latency(tested: true, delay: 123) == .measured(123))
var traffic = Metrics.Traffic()
for _ in 0..<100 { traffic.add("A", download: 0, upload: 0) }
precondition(traffic.slices.isEmpty)
traffic.add("B", download: 40000, upload: 10000)
precondition(traffic.slices.first?.bytes == 50000 && traffic.slices.first?.fraction == 1)
for name in ["D", "C", "E", "F"] { traffic.add(name, download: 1, upload: 0) }
let parts = traffic.slices
precondition(parts.count == 4 && parts[3].name == nil && parts[3].bytes == 2)
precondition(parts[0].fraction > 0.99 && parts[1].fraction < 0.001)
precondition(abs(parts.map(\.fraction).reduce(0,+) - 1) < 1e-10)
precondition(parts[1].name == "C")
print("PASS: instrument metrics")

var apps = Metrics.Traffic()
apps.add("Browser", key: "id:a", download: 1, upload: 2)
apps.add("Browser", key: "id:b", download: 2, upload: 3)
apps.add("Helper", key: "id:a", download: 4, upload: 0)
apps.add("Unknown", key: "unknown", download: 2, upload: 0)
precondition(apps.appCount == 2 && apps.slices.count == 3 && apps.slices.first?.bytes == 7)
for columns in [8, 10, 20, 22] {
    for proxied in 0...20 {
        for direct in 0...20 {
            let sample = Metrics.Split(proxied: proxied, direct: direct, rejected: 0)
            let (p, d) = sample.dots(columns: columns)
            if proxied + direct > 0 && p + d != columns {
                print("FAIL: \(proxied) proxied and \(direct) direct filled \(p + d) of \(columns) dots")
                exit(1)
            }
        }
    }
}
