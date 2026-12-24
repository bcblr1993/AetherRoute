import Foundation

enum InstrumentMetrics {
    enum Latency: Equatable {
        case unknown, failed, measured(UInt32)
    }

    static func latency(tested: Bool, delay: UInt32?) -> Latency {
        guard tested else { return .unknown }
        guard let delay, delay > 0 else { return .failed }
        return .measured(delay)
    }

    struct Split {
        let proxied: Int
        let direct: Int
        let rejected: Int
        private var total: Int { proxied + direct + rejected }

        var proxyPercent: Int? {
            guard proxied + direct > 0 else { return nil }
            return Int((100 * Double(proxied) / Double(total)).rounded())
        }

        func dots(columns: Int) -> (Int, Int) {
            guard total > 0 else { return (0, 0) }
            let scale = Double(columns) / Double(total)
            // Round the boundary once so half-dot ties cannot overfill the scale.
            let proxyDots = Int((Double(proxied) * scale).rounded())
            let allowedDots = Int((Double(proxied + direct) * scale).rounded())
            return (proxyDots, allowedDots - proxyDots)
        }
    }

    struct Traffic {
        struct Slice: Identifiable {
            let name: String?
            let bytes: UInt64
            let fraction: CGFloat
            let id: String?
        }

        private var totals: [String: UInt64] = [:]
        private var labels: [String: String] = [:]
        var appCount: Int { totals.count - (totals["unknown"] == nil ? 0 : 1) }

        mutating func add(_ name: String, key: String? = nil, download: UInt64, upload: UInt64) {
            let key = key ?? name
            labels[key] = name
            for value in [download, upload] {
                let current = totals[key, default: 0]
                totals[key] = current + min(UInt64.max - current, value)
            }
        }

        var slices: [Slice] {
            let ordered = totals.filter { $0.value > 0 }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            let total = ordered.reduce(0.0) { $0 + Double($1.value) }
            guard total > 0 else { return [] }
            var result = ordered.prefix(3).map {
                Slice(name: labels[$0.key], bytes: $0.value, fraction: Double($0.value) / total, id: $0.key)
            }
            let rest = ordered.dropFirst(3)
            if !rest.isEmpty {
                let bytes = rest.reduce(UInt64.zero) { $0 + min(UInt64.max - $0, $1.value) }
                let fraction = rest.reduce(0.0) { $0 + Double($1.value) } / total
                result.append(Slice(name: nil, bytes: bytes, fraction: fraction, id: nil))
            }
            return result
        }
    }
}
