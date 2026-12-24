import AetherRouteKit
import Foundation

/// Each process rotates independently. Keep a bounded suffix as an overlap
/// marker, and request the full tail only on first read or a missed marker.
struct LiveLogCursor: Sendable {
    private var tails: [String: String] = [:]

    func marker(for process: String) -> String? {
        guard let tail = tails[process], !tail.isEmpty else { return nil }
        return String(tail.suffix(512))
    }

    func canResume(_ text: String, process: String) -> Bool {
        guard let marker = marker(for: process) else { return false }
        return text.range(of: marker, options: [.backwards, .literal]) != nil
    }

    mutating func consume(_ text: String, process: String, limit: Int = 262144) -> String {
        guard !text.isEmpty else { return "" }
        if let marker = marker(for: process),
           let match = text.range(of: marker, options: [.backwards, .literal]) {
            let delta = String(text[match.upperBound...])
            guard !delta.isEmpty else { return "" }
            let combined = (tails[process] ?? "") + delta
            if combined.utf8.count > limit {
                let suffix = combined.utf8.suffix(limit)
                tails[process] = String(decoding: suffix.drop(while: { $0 != 10 }).dropFirst(), as: UTF8.self)
            } else {
                tails[process] = combined
            }
            return delta
        }
        tails[process] = text
        return text
    }

    func snapshot(for process: String) -> String? { tails[process] }
}

struct LiveLogBatch: Sendable {
    enum Source: Sendable { case live, cached, appOnly }
    let lines: [DiagnosticLogLine]
    let cursor: LiveLogCursor
    let source: Source
}

enum LogSummary {
    @MainActor
    static func text(_ message: String) -> String {
        let fields = message.split(separator: " ")
        switch fields.first {
        case "stage=aggregate":
            guard let flows = fields.first(where: { $0.hasPrefix("flows=") })?.dropFirst(6),
                  let failures = fields.first(where: { $0.hasPrefix("sessionsFailed=") })?.dropFirst(15)
            else { return message }
            return AppLocalization.string("Flows") + " " + flows + " · " + AppLocalization.string("Failed") + " " + failures
        case "stage=connectionReadiness" where fields.dropFirst().first == "success":
            return AppLocalization.string("Connection ready")
        case "stage=handleRuntimeEnvironmentEvent" where fields.contains("wake"):
            return AppLocalization.string("System woke from sleep")
        case "stage=handleRuntimeEnvironmentEvent" where fields.contains("sleep"):
            return AppLocalization.string("System going to sleep")
        case "stage=flowRecovery" where fields.contains("event=recovered"):
            return AppLocalization.string("Network recovered")
        case "stage=stopVPNTunnel" where fields.contains("requested"):
            return AppLocalization.string("Disconnect requested")
        case "stage=startVPNTunnel" where fields.contains("begin"):
            return AppLocalization.string("Starting connection")
        default: return message
        }
    }
}
