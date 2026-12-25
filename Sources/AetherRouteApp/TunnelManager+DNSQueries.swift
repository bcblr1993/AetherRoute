import AetherRouteKit
import Foundation
import OSLog

/// Page-scoped observable store for recent DNS queries and Fake-IP (`198.18.0.0/15`)
/// reverse lookups. Isolated from `TunnelManager` and `NetworkTelemetryViewModel` so
/// DNS diagnostics updates never trigger unnecessary window-wide SwiftUI invalidations.
@MainActor
final class DNSRecentQueriesViewModel: ObservableObject {
    @Published private(set) var store = DNSRecentQueryStore()
    @Published private(set) var lastCacheClearStatus: String?
    @Published private(set) var lastCacheClearIsError = false
    @Published private(set) var isClearingCache = false

    private var lastSyncedSnapshotRevision: UInt64?
    private var lastSyncedRuntimePolicy: DNSRuntimePolicy?
    private var hasTrackedDNSConnections = false

    @discardableResult
    func recordLookupReport(
        _ report: DNSLookupReport,
        runtimePolicy: DNSRuntimePolicy?
    ) -> DNSRecentQueryRecord {
        lastCacheClearStatus = nil
        lastCacheClearIsError = false
        return store.recordLookupReport(report, runtimePolicy: runtimePolicy)
    }

    func ingestConnections(
        _ connections: [ConnectionTelemetry],
        runtimePolicy: DNSRuntimePolicy?,
        snapshotRevision: UInt64? = nil
    ) {
        if let snapshotRevision,
           lastSyncedSnapshotRevision == snapshotRevision,
           lastSyncedRuntimePolicy == runtimePolicy {
            return
        }
        lastSyncedSnapshotRevision = snapshotRevision
        lastSyncedRuntimePolicy = runtimePolicy

        guard !connections.isEmpty else {
            guard hasTrackedDNSConnections else { return }
            hasTrackedDNSConnections = false
            var updated = store
            updated.ingestConnections(connections, runtimePolicy: runtimePolicy)
            if updated != store {
                store = updated
            }
            return
        }

        let hasCandidate = Self.hasAnyDNSCandidate(in: connections)
        if !hasCandidate && !hasTrackedDNSConnections {
            return
        }
        hasTrackedDNSConnections = hasCandidate

        var updated = store
        updated.ingestConnections(connections, runtimePolicy: runtimePolicy)
        if updated != store {
            store = updated
        }
    }

    /// Zero-allocation single-pass pre-scan matching `DNSRecentQueryStore.mayContainDNSRecord`
    /// so snapshots with 2,000 ordinary flows skip `DNSRecentQueryStore` copying
    /// and 2,000-bucket `Set<String>` allocation altogether.
    private static func hasAnyDNSCandidate(in connections: [ConnectionTelemetry]) -> Bool {
        for connection in connections {
            if connection.dnsDurationMilliseconds != nil {
                return true
            }
            if destinationMayContainDNS(connection.destination) {
                return true
            }
            if !connection.rulePayload.isEmpty && containsFakeIPPrefix(connection.rulePayload) {
                return true
            }
        }
        return false
    }

    private static func destinationMayContainDNS(_ text: String) -> Bool {
        if let fast = text.utf8.withContiguousStorageIfAvailable({ buf -> Bool in
            let n = buf.count
            var i = 0
            while i < n {
                let b = buf[i]
                if b == 0x25 || b >= 0x80 {
                    return true
                }
                // Match strict Fake-IPv4 prefix "198.18." or "198.19." (198.18.0.0/15)
                // so ordinary hostnames like "host198.example" never false-positive.
                if b == 0x31 && i &+ 6 < n
                    && buf[i &+ 1] == 0x39
                    && buf[i &+ 2] == 0x38
                    && buf[i &+ 3] == 0x2E
                    && buf[i &+ 4] == 0x31
                    && (buf[i &+ 5] == 0x38 || buf[i &+ 5] == 0x39)
                    && buf[i &+ 6] == 0x2E {
                    return true
                }
                i &+= 1
            }
            return false
        }) {
            return fast
        }
        return text.utf8.contains { $0 == 0x25 || $0 >= 0x80 }
            || text.contains("198.18.")
            || text.contains("198.19.")
    }

    private static func containsFakeIPPrefix(_ text: String) -> Bool {
        if let fast = text.utf8.withContiguousStorageIfAvailable({ buf -> Bool in
            let n = buf.count
            guard n >= 7 else { return false }
            let limit = n - 6
            var i = 0
            while i < limit {
                if buf[i] == 0x31
                    && buf[i &+ 1] == 0x39
                    && buf[i &+ 2] == 0x38
                    && buf[i &+ 3] == 0x2E
                    && buf[i &+ 4] == 0x31
                    && (buf[i &+ 5] == 0x38 || buf[i &+ 5] == 0x39)
                    && buf[i &+ 6] == 0x2E {
                    return true
                }
                i &+= 1
            }
            return false
        }) {
            return fast
        }
        return text.contains("198.18.") || text.contains("198.19.")
    }

    func ingestKernelEvents(_ events: [KernelDNSQueryEvent]) {
        guard !events.isEmpty else { return }
        var updated = store
        updated.ingestKernelEvents(events)
        if updated != store {
            store = updated
        }
    }

    func reverseLookup(fakeIP: String) -> FakeIPReverseLookupMatch? {
        store.reverseLookup(fakeIP: fakeIP)
    }

    func setClearing(_ clearing: Bool) {
        isClearingCache = clearing
    }

    func clearAll(
        statusMessage: String,
        isError: Bool = false,
        suppressingConnections: [ConnectionTelemetry] = []
    ) {
        lastSyncedSnapshotRevision = nil
        lastSyncedRuntimePolicy = nil
        hasTrackedDNSConnections = Self.hasAnyDNSCandidate(in: suppressingConnections)
        store.clear(suppressingActiveConnections: suppressingConnections)
        lastCacheClearStatus = statusMessage
        lastCacheClearIsError = isError
    }
}

@MainActor
private final class WeakTunnelManagerDNSBox {
    weak var manager: TunnelManager?
    let viewModel: DNSRecentQueriesViewModel

    init(manager: TunnelManager, viewModel: DNSRecentQueriesViewModel) {
        self.manager = manager
        self.viewModel = viewModel
    }
}

@MainActor
private var dnsQueriesViewModelRegistry: [ObjectIdentifier: WeakTunnelManagerDNSBox] = [:]

extension TunnelManager {
    /// Returns the bounded DNS query & Fake-IP reverse lookup view model scoped
    /// to this `TunnelManager` instance without adding stored properties to
    /// `TunnelManager.swift`.
    var dnsQueriesViewModel: DNSRecentQueriesViewModel {
        let key = ObjectIdentifier(self)
        if let existing = dnsQueriesViewModelRegistry[key], existing.manager === self {
            return existing.viewModel
        }
        dnsQueriesViewModelRegistry = dnsQueriesViewModelRegistry.filter { $0.value.manager != nil }
        let viewModel = DNSRecentQueriesViewModel()
        dnsQueriesViewModelRegistry[key] = WeakTunnelManagerDNSBox(manager: self, viewModel: viewModel)
        return viewModel
    }

    /// Pulls active connection telemetry into the bounded 64-entry DNS query store
    /// and Fake-IP reverse lookup index without observing high-frequency telemetry
    /// at the DNS page root.
    func syncRecentDNSQueriesFromTelemetry() {
        let revision = telemetryViewModel.snapshotRevision
        let connections = telemetryViewModel.snapshot.connections
        dnsQueriesViewModel.ingestConnections(
            connections,
            runtimePolicy: dnsRuntimePolicy,
            snapshotRevision: revision
        )
    }

    /// Queries the live kernel DNS query ring buffer over provider IPC and updates
    /// the bounded store + Fake-IP reverse lookup index without observing high-frequency
    /// telemetry at the DNS page root.
    func refreshKernelDNSQueries() async {
        guard state == .connected, !isUIReviewMode else { return }
        let connectionID = providerConnectionID
        let client = ProxySelectionProviderClient { [weak self] data in
            guard let self else {
                throw TunnelManagerError.providerSessionUnavailable
            }
            return try await self.sendProviderMessage(data, for: connectionID)
        }
        guard let events = try? await client.dnsQueries(), !events.isEmpty,
              !Task.isCancelled, providerConnectionID == connectionID, state == .connected else {
            return
        }
        dnsQueriesViewModel.ingestKernelEvents(events)
    }

    /// Records a forward DNS lookup performed from the DNS diagnostics card.
    @discardableResult
    func recordDNSLookupReport(_ report: DNSLookupReport) -> DNSRecentQueryRecord {
        dnsQueriesViewModel.recordLookupReport(
            report,
            runtimePolicy: dnsRuntimePolicy
        )
    }

    /// Performs an O(1) Fake-IP (`198.18.0.0/15`) reverse lookup after refreshing
    /// the in-app index from current connection telemetry.
    func reverseLookupFakeIP(_ fakeIP: String) -> FakeIPReverseLookupMatch? {
        syncRecentDNSQueriesFromTelemetry()
        return dnsQueriesViewModel.reverseLookup(fakeIP: fakeIP)
    }

    /// Clears the in-app DNS query log and Fake-IP reverse lookup table, and when
    /// connected to Packet Tunnel flushes the running Rust core's DNS LRU cache,
    /// reverse-lookup cache, and Fake-IP mappings via provider IPC.
    @discardableResult
    func clearDNSCache() async -> String {
        let viewModel = dnsQueriesViewModel
        viewModel.setClearing(true)
        defer { viewModel.setClearing(false) }

        let preClearConnections = telemetryViewModel.snapshot.connections
        let status: String
        if state == .connected && !isUIReviewMode {
            let localOnlyMessage = AppLocalization.string(
                "Cleared local DNS log and Fake-IP lookup history; extension DNS cache resets on reconnect."
            )
            let kernelFlushedMessage = AppLocalization.string(
                "Cleared local DNS log, kernel DNS cache, and Fake-IP mappings."
            )
            viewModel.clearAll(
                statusMessage: localOnlyMessage,
                isError: false,
                suppressingConnections: preClearConnections
            )
            do {
                let client = ProxySelectionProviderClient { [weak self] data in
                    guard let self else {
                        throw TunnelManagerError.providerSessionUnavailable
                    }
                    return try await self.sendProviderMessage(data)
                }
                var flushedKernelCache = false
                do {
                    try await client.flushDNSCache()
                    flushedKernelCache = true
                } catch ProxySelectionProviderClientError.providerFailure(.rejected) {
                    flushedKernelCache = false
                }
                let requestedLimit = effectiveTelemetryConnectionLimit
                let wireLimit = min(
                    requestedLimit,
                    UInt16(clamping: NetworkTelemetryCodec.maximumConnections)
                )
                let rawSnapshot = try await client.telemetry(
                    maximumConnections: wireLimit
                )
                let now = Date()
                let resolvedSnapshot = telemetryRateSampler.resolve(
                    snapshot: rawSnapshot,
                    at: now
                )
                let successMessage = flushedKernelCache ? kernelFlushedMessage : localOnlyMessage
                viewModel.clearAll(
                    statusMessage: successMessage,
                    isError: false,
                    suppressingConnections: preClearConnections + resolvedSnapshot.connections
                )
                publishTelemetry(
                    resolvedSnapshot,
                    requestedConnectionLimit: requestedLimit,
                    at: now
                )
                status = successMessage
            } catch {
                let errorMessage = AppLocalization.string(
                    "Cleared local DNS log and Fake-IP lookup history, but could not refresh the live session."
                )
                viewModel.clearAll(
                    statusMessage: errorMessage,
                    isError: true,
                    suppressingConnections: preClearConnections
                )
                status = errorMessage
                Self.runtimeLogger.error("stage=clearDNSCache ipcRefreshFailed error=\(String(reflecting: error), privacy: .public)")
            }
        } else {
            status = AppLocalization.string("Cleared local DNS log and Fake-IP lookup history.")
            viewModel.clearAll(
                statusMessage: status,
                isError: false,
                suppressingConnections: preClearConnections
            )
        }

        Self.runtimeLogger.info("stage=clearDNSCache connected=\(self.state == .connected, privacy: .public)")
        return status
    }
}
