import Foundation

/// Shared latency-testing preferences stored in `UserDefaults`, used by both
/// the Settings toggle and the latency measurement / presentation layers.
public enum LatencyTestPreferences {
    public static let unifiedDelayKey = "aetherroute.latency.unifiedDelayEnabled"
    public static let probeURLKey = "aetherroute.latency.probeURL"
    public static let timeoutMillisecondsKey = "aetherroute.latency.timeoutMilliseconds"

    public static let defaultProbeURL = "https://www.gstatic.com/generate_204"
    public static let defaultTimeoutMilliseconds: UInt32 = 5_000
    public static let minimumTimeoutMilliseconds: UInt32 = 500
    public static let maximumTimeoutMilliseconds: UInt32 = 30_000

    public static let presetProbeURLs: [String] = [
        "https://www.gstatic.com/generate_204",
        "https://cp.cloudflare.com/generate_204",
        "https://www.google.com/generate_204",
        "https://captive.apple.com/hotspot-detect.html",
    ]

    /// Whether latency tests measure unified pure-HTTP tunnel RTT (two
    /// keep-alive requests on the same stream, timing only the second) instead
    /// of full cold-start connection + TLS handshake latency. Defaults to `true`.
    public static var isUnifiedDelayEnabled: Bool {
        get { isUnifiedDelayEnabled(in: .standard) }
        set { setUnifiedDelayEnabled(newValue, in: .standard) }
    }

    public static func isUnifiedDelayEnabled(in defaults: UserDefaults) -> Bool {
        guard let raw = defaults.object(forKey: unifiedDelayKey) else {
            return true
        }
        if let flag = raw as? Bool {
            return flag
        }
        if let number = raw as? NSNumber {
            return number.boolValue
        }
        return true
    }

    public static func setUnifiedDelayEnabled(_ enabled: Bool, in defaults: UserDefaults) {
        defaults.set(enabled, forKey: unifiedDelayKey)
    }

    public static var probeURL: String {
        get { probeURL(in: .standard) }
        set { setProbeURL(newValue, in: .standard) }
    }

    public static func probeURL(in defaults: UserDefaults) -> String {
        guard let stored = defaults.string(forKey: probeURLKey),
              isValidProbeURL(stored) else {
            return defaultProbeURL
        }
        return stored
    }

    @discardableResult
    public static func setProbeURL(_ rawURL: String, in defaults: UserDefaults) -> Bool {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidProbeURL(trimmed) else { return false }
        defaults.set(trimmed, forKey: probeURLKey)
        return true
    }

    public static func isValidProbeURL(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = url.host,
              !host.isEmpty else {
            return false
        }
        return true
    }

    public static var timeoutMilliseconds: UInt32 {
        get { timeoutMilliseconds(in: .standard) }
        set { setTimeoutMilliseconds(newValue, in: .standard) }
    }

    public static func timeoutMilliseconds(in defaults: UserDefaults) -> UInt32 {
        let stored = defaults.integer(forKey: timeoutMillisecondsKey)
        guard stored > 0 else { return defaultTimeoutMilliseconds }
        return clampTimeout(UInt32(clamping: stored))
    }

    public static func setTimeoutMilliseconds(_ ms: UInt32, in defaults: UserDefaults) {
        defaults.set(Int(clampTimeout(ms)), forKey: timeoutMillisecondsKey)
    }

    public static func clampTimeout(_ ms: UInt32) -> UInt32 {
        min(max(ms, minimumTimeoutMilliseconds), maximumTimeoutMilliseconds)
    }
}

/// Color-band millisecond cutoffs for latency display.
///
/// Unified delay strips TCP/TLS cold-start overhead and uses standard client
/// thresholds (`<= 120 ms` green, `121–300 ms` orange, `> 300 ms` red); full
/// cold-start handshake mode retains the wider `200 / 500 ms` thresholds.
public struct LatencyBandThresholds: Equatable, Sendable {
    public let fastMaximum: UInt32
    public let moderateMaximum: UInt32

    public init(fastMaximum: UInt32, moderateMaximum: UInt32) {
        self.fastMaximum = fastMaximum
        self.moderateMaximum = moderateMaximum
    }

    public static let unifiedDelay = LatencyBandThresholds(fastMaximum: 120, moderateMaximum: 300)
    public static let fullHandshake = LatencyBandThresholds(fastMaximum: 200, moderateMaximum: 500)

    public static func forUnifiedDelay(_ unifiedDelay: Bool) -> LatencyBandThresholds {
        unifiedDelay ? .unifiedDelay : .fullHandshake
    }

    public static var current: LatencyBandThresholds {
        forUnifiedDelay(LatencyTestPreferences.isUnifiedDelayEnabled)
    }
}
