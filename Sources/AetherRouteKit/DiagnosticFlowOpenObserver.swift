import Foundation

/// Routes native open outcomes and confirmed TCP/UDP writes to the running
/// provider's aggregate counters, without coupling the pump to the provider.
/// No endpoint, payload or error description crosses this boundary.
public final class DiagnosticFlowOpenObserver: @unchecked Sendable {
    public static let shared = DiagnosticFlowOpenObserver()

    private let lock = NSLock()
    private var aggregator: DiagnosticAggregator?

    private init() {}

    public func attach(_ aggregator: DiagnosticAggregator) {
        lock.lock()
        defer { lock.unlock() }
        self.aggregator = aggregator
    }

    public func detach() {
        lock.lock()
        defer { lock.unlock() }
        aggregator = nil
    }

    public func record(_ counter: DiagnosticCounter) {
        lock.lock()
        let target = aggregator
        lock.unlock()
        target?.record(counter)
    }

    public func record(transport: String, succeeded: Bool) {
        record(transport: transport, succeeded: succeeded, benignReset: false)
    }

    public func record(transport: String, succeeded: Bool, benignReset: Bool) {
        switch (transport, succeeded, benignReset) {
        case ("tcp", true, _): record(.tcpOpened)
        case ("tcp", false, true): record(.tcpOpenBenignReset)
        case ("tcp", false, false): record(.tcpOpenFailed)
        case ("udp", true, _): record(.udpOpened)
        case ("udp", false, true): record(.udpOpenBenignReset)
        case ("udp", false, false): record(.udpOpenFailed)
        default: break
        }
    }
}
