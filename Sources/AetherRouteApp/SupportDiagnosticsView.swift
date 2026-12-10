import AetherRouteKit
import Darwin
import Foundation
import Network
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Diagnostic Data Models

public enum DiagnosticStageStatus: String, Sendable, Equatable {
    case pending
    case running
    case passed
    case warning
    case failed
}

public struct TunnelDiagnosticResult: Sendable, Equatable {
    public let isConnected: Bool
    public let routingMode: RoutingMode
    public let activeNodeName: String?
    public let protocolName: String?
    public let status: DiagnosticStageStatus
    public let detail: String
}

public struct DNSDiagnosticResult: Sendable, Equatable {
    public let domain: String
    public let resolvedIP: String?
    public let isFakeIP: Bool
    public let latencyMs: Double
    public let status: DiagnosticStageStatus
    public let detail: String
}

public struct DomesticDiagnosticResult: Sendable, Equatable {
    public let targetURL: String
    public let httpCode: Int?
    public let latencyMs: Double
    public let status: DiagnosticStageStatus
    public let detail: String
}

public struct ProxyDiagnosticResult: Sendable, Equatable {
    public let targetURL: String
    public let httpCode: Int?
    public let connectMs: Double?
    public let tlsMs: Double?
    public let totalMs: Double
    public let status: DiagnosticStageStatus
    public let detail: String
}

public enum DiagnosticVerdict: String, Sendable, Equatable {
    case allHealthy
    case proxyDegraded
    case proxyBlocked
    case offlineOrCaptive
    case tunnelDisconnected
    case dnsFailed
    case unknown

    public var titleKey: String {
        switch self {
        case .allHealthy:
            return "All Systems Operational"
        case .proxyDegraded:
            return "Proxy Latency Degraded"
        case .proxyBlocked:
            return "Proxy Connection Blocked"
        case .offlineOrCaptive:
            return "Local Network Offline / Captive Portal"
        case .tunnelDisconnected:
            return "Tunnel Disconnected"
        case .dnsFailed:
            return "DNS Resolution Failed"
        case .unknown:
            return "Diagnosis Inconclusive"
        }
    }

    public var recommendationKey: String {
        switch self {
        case .allHealthy:
            return "All network layers, Fake-IP resolution, domestic and outbound proxy tunnels are working properly."
        case .proxyDegraded:
            return "Outbound proxy handshake latency is high. Consider switching to a lower latency node in Proxies."
        case .proxyBlocked:
            return "Direct domestic network is fine, but the outbound proxy node failed to respond. The node port may be blocked. Please switch to an alternate proxy node."
        case .offlineOrCaptive:
            return "Both direct and proxy targets failed. Please check your physical Wi-Fi/Ethernet or complete the public Wi-Fi login portal."
        case .tunnelDisconnected:
            return "AetherRoute tunnel is currently disconnected. Please turn on connection to enable protected routing."
        case .dnsFailed:
            return "DNS queries timed out or failed. Please check your DNS settings or toggle connection to refresh resolver."
        case .unknown:
            return "Diagnostics finished with mixed results. Re-running diagnostics is recommended."
        }
    }
}

public struct ConnectivityDiagnosticReport: Sendable, Equatable {
    public let timestamp: Date
    public let tunnel: TunnelDiagnosticResult
    public let dns: DNSDiagnosticResult
    public let domestic: DomesticDiagnosticResult
    public let proxy: ProxyDiagnosticResult
    public let verdict: DiagnosticVerdict
    public let totalDurationMs: Double
}

// MARK: - Diagnostic Engine

@MainActor
public final class ConnectivityDiagnosticsEngine: ObservableObject {
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var currentStage: Int = 0 // 0: idle, 1: tunnel, 2: dns, 3: domestic, 4: proxy, 5: completed
    @Published public private(set) var tunnelResult: TunnelDiagnosticResult?
    @Published public private(set) var dnsResult: DNSDiagnosticResult?
    @Published public private(set) var domesticResult: DomesticDiagnosticResult?
    @Published public private(set) var proxyResult: ProxyDiagnosticResult?
    @Published public private(set) var report: ConnectivityDiagnosticReport?

    private final class MetricsDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var collectedMetrics: URLSessionTaskMetrics?

        var metrics: URLSessionTaskMetrics? {
            lock.withLock { collectedMetrics }
        }

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            didFinishCollecting metrics: URLSessionTaskMetrics
        ) {
            lock.withLock {
                self.collectedMetrics = metrics
            }
        }
    }

    private var runGeneration: UInt64 = 0

    public init() {}

    public func cancel() {
        runGeneration &+= 1
        isRunning = false
        currentStage = 0
    }

    public func runDiagnostics(
        isConnected: Bool,
        isConnecting: Bool,
        routingMode: RoutingMode,
        engineMode: NetworkEngineMode = .tun,
        activeNodeName: String?,
        protocolName: String?
    ) async {
        guard !isRunning else { return }
        runGeneration &+= 1
        let generation = runGeneration
        isRunning = true
        self.report = nil
        self.tunnelResult = nil
        self.dnsResult = nil
        self.domesticResult = nil
        self.proxyResult = nil
        currentStage = 1
        defer {
            if runGeneration == generation {
                isRunning = false
            }
        }
        let startTime = CFAbsoluteTimeGetCurrent()

        let tunnelResult = inspectTunnel(
            isConnected: isConnected,
            isConnecting: isConnecting,
            routingMode: routingMode,
            activeNodeName: activeNodeName,
            protocolName: protocolName
        )
        guard !Task.isCancelled, runGeneration == generation else {
            if runGeneration == generation { currentStage = 0 }
            return
        }
        self.tunnelResult = tunnelResult
        currentStage = 2

        let dnsResult = await inspectDNS(
            domain: "www.google.com",
            isTransparentProxy: engineMode == .transparent
        )
        guard !Task.isCancelled, runGeneration == generation else {
            if runGeneration == generation { currentStage = 0 }
            return
        }
        self.dnsResult = dnsResult
        currentStage = 3

        let domesticResult = await inspectDomestic(
            targetURL: "https://connect.rom.miui.com/generate_204",
            isConnected: isConnected,
            routingMode: routingMode
        )
        guard !Task.isCancelled, runGeneration == generation else {
            if runGeneration == generation { currentStage = 0 }
            return
        }
        self.domesticResult = domesticResult
        currentStage = 4

        let proxyResult = await inspectProxy(
            targetURL: "https://www.google.com/generate_204",
            isConnected: isConnected,
            routingMode: routingMode
        )
        guard !Task.isCancelled, runGeneration == generation else {
            if runGeneration == generation { currentStage = 0 }
            return
        }
        self.proxyResult = proxyResult
        currentStage = 5

        let totalDuration = (CFAbsoluteTimeGetCurrent() - startTime) * 1000.0

        let verdict = evaluateVerdict(
            tunnel: tunnelResult,
            dns: dnsResult,
            domestic: domesticResult,
            proxy: proxyResult
        )

        let finalReport = ConnectivityDiagnosticReport(
            timestamp: Date(),
            tunnel: tunnelResult,
            dns: dnsResult,
            domestic: domesticResult,
            proxy: proxyResult,
            verdict: verdict,
            totalDurationMs: totalDuration
        )

        self.report = finalReport
    }

    private func inspectTunnel(
        isConnected: Bool,
        isConnecting: Bool,
        routingMode: RoutingMode,
        activeNodeName: String?,
        protocolName: String?
    ) -> TunnelDiagnosticResult {
        let status: DiagnosticStageStatus = isConnected ? .passed : (isConnecting ? .warning : .failed)
        let nodeDesc: String
        if routingMode == .direct {
            nodeDesc = AppLocalization.string("Direct outbound (no proxy)")
        } else {
            nodeDesc = activeNodeName ?? AppLocalization.string("Auto (Strategy Group)")
        }
        let protoDesc = (routingMode == .direct ? nil : protocolName).map { " [\($0)]" } ?? ""

        let detail: String
        if isConnected {
            detail = "\(nodeDesc)\(protoDesc) · \(routingMode.localizedTitle)"
        } else if isConnecting {
            detail = AppLocalization.string("Tunnel connecting...")
        } else {
            detail = AppLocalization.string("Tunnel inactive")
        }

        return TunnelDiagnosticResult(
            isConnected: isConnected,
            routingMode: routingMode,
            activeNodeName: activeNodeName,
            protocolName: protocolName,
            status: status,
            detail: detail
        )
    }

    private func inspectDNS(
        domain: String,
        isTransparentProxy: Bool
    ) async -> DNSDiagnosticResult {
        await Task.detached(priority: .userInitiated) {
            let start = CFAbsoluteTimeGetCurrent()
            var hints = addrinfo(
                ai_flags: AI_ADDRCONFIG,
                ai_family: AF_INET,
                ai_socktype: SOCK_STREAM,
                ai_protocol: IPPROTO_TCP,
                ai_addrlen: 0,
                ai_canonname: nil,
                ai_addr: nil,
                ai_next: nil
            )
            var res: UnsafeMutablePointer<addrinfo>?
            let err = getaddrinfo(domain, nil, &hints, &res)
            let latencyMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
            defer {
                if let res { freeaddrinfo(res) }
            }

            guard err == 0, let first = res else {
                return DNSDiagnosticResult(
                    domain: domain,
                    resolvedIP: nil,
                    isFakeIP: false,
                    latencyMs: latencyMs,
                    status: .failed,
                    detail: AppLocalization.string("Resolution timeout or host not found")
                )
            }

            var addr = sockaddr_in()
            memcpy(&addr, first.pointee.ai_addr, Int(first.pointee.ai_addrlen))
            var ipBuffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            inet_ntop(AF_INET, &addr.sin_addr, &ipBuffer, socklen_t(INET_ADDRSTRLEN))
            let ipString = ipBuffer.withUnsafeBufferPointer { ptr in
                ptr.baseAddress.map { String(cString: $0) } ?? ""
            }

            let isFakeIP = Self.isFakeIPAddress(addr.sin_addr.s_addr)
            let status: DiagnosticStageStatus = (isFakeIP || !ipString.isEmpty) ? .passed : .warning
            let detail: String
            if isFakeIP {
                detail = AppLocalization.format("%@ · Fake-IP (%.1f ms)", ipString, latencyMs)
            } else if isTransparentProxy {
                detail = AppLocalization.format("%@ · System DNS (%.1f ms)", ipString, latencyMs)
            } else {
                detail = AppLocalization.format("%@ · Real IP (%.1f ms)", ipString, latencyMs)
            }

            return DNSDiagnosticResult(
                domain: domain,
                resolvedIP: ipString,
                isFakeIP: isFakeIP,
                latencyMs: latencyMs,
                status: status,
                detail: detail
            )
        }.value
    }

    nonisolated private static func isFakeIPAddress(_ s_addr: in_addr_t) -> Bool {
        // 198.18.0.0/15 -> host byte order mask 0xFFFE0000 == 0xC6120000
        let hostOrder = CFSwapInt32BigToHost(s_addr)
        return (hostOrder & 0xFFFE0000) == 0xC6120000
    }

    private func inspectDomestic(
        targetURL: String,
        isConnected: Bool,
        routingMode: RoutingMode
    ) async -> DomesticDiagnosticResult {
        if isConnected && routingMode == .global {
            return DomesticDiagnosticResult(
                targetURL: targetURL,
                httpCode: nil,
                latencyMs: 0,
                status: .warning,
                detail: AppLocalization.string("Skipped in Global mode (all traffic routes through proxy)")
            )
        }
        guard let url = URL(string: targetURL) else {
            return DomesticDiagnosticResult(
                targetURL: targetURL,
                httpCode: nil,
                latencyMs: 0,
                status: .failed,
                detail: AppLocalization.string("Invalid URL")
            )
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4.0
        config.timeoutIntervalForResource = 5.0
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let start = CFAbsoluteTimeGetCurrent()
        do {
            let (_, response) = try await session.data(for: request)
            let latencyMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            let passed = (statusCode == 200 || statusCode == 204)
            return DomesticDiagnosticResult(
                targetURL: targetURL,
                httpCode: statusCode,
                latencyMs: latencyMs,
                status: passed ? .passed : .warning,
                detail: AppLocalization.format("HTTP %lld", Int64(statusCode))
                    + " · "
                    + AppLocalization.format("%.0f ms", latencyMs)
            )
        } catch {
            let latencyMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
            return DomesticDiagnosticResult(
                targetURL: targetURL,
                httpCode: nil,
                latencyMs: latencyMs,
                status: .failed,
                detail: AppLocalization.format("Direct connection failed (%@)", error.localizedDescription)
            )
        }
    }

    private func inspectProxy(
        targetURL: String,
        isConnected: Bool,
        routingMode: RoutingMode
    ) async -> ProxyDiagnosticResult {
        if isConnected && routingMode == .direct {
            return ProxyDiagnosticResult(
                targetURL: targetURL,
                httpCode: nil,
                connectMs: nil,
                tlsMs: nil,
                totalMs: 0,
                status: .passed,
                detail: AppLocalization.string("Skipped in Direct mode (traffic bypasses proxy)")
            )
        }
        guard let url = URL(string: targetURL) else {
            return ProxyDiagnosticResult(
                targetURL: targetURL,
                httpCode: nil,
                connectMs: nil,
                tlsMs: nil,
                totalMs: 0,
                status: .failed,
                detail: AppLocalization.string("Invalid URL")
            )
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5.0
        config.timeoutIntervalForResource = 6.0
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.waitsForConnectivity = false

        let delegate = MetricsDelegate()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let start = CFAbsoluteTimeGetCurrent()
        do {
            let (_, response) = try await session.data(for: request)
            let totalMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

            var connectMs: Double?
            var tlsMs: Double?
            if let transaction = delegate.metrics?.transactionMetrics.last {
                if let cStart = transaction.connectStartDate, let cEnd = transaction.connectEndDate {
                    connectMs = cEnd.timeIntervalSince(cStart) * 1000.0
                }
                if let sStart = transaction.secureConnectionStartDate, let sEnd = transaction.secureConnectionEndDate {
                    tlsMs = sEnd.timeIntervalSince(sStart) * 1000.0
                }
            }

            let isDegraded = totalMs > 2000.0 || (tlsMs ?? 0) > 1500.0
            let status: DiagnosticStageStatus = (statusCode == 204 || statusCode == 200)
                ? (isDegraded ? .warning : .passed)
                : .failed

            var detailParts: [String] = [AppLocalization.format("HTTP %lld", Int64(statusCode))]
            if let tls = tlsMs {
                detailParts.append(AppLocalization.format("TLS %.0f ms", tls))
            }
            detailParts.append(AppLocalization.format("Total %.0f ms", totalMs))

            return ProxyDiagnosticResult(
                targetURL: targetURL,
                httpCode: statusCode,
                connectMs: connectMs,
                tlsMs: tlsMs,
                totalMs: totalMs,
                status: status,
                detail: detailParts.joined(separator: " · ")
            )
        } catch {
            let totalMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
            return ProxyDiagnosticResult(
                targetURL: targetURL,
                httpCode: nil,
                connectMs: nil,
                tlsMs: nil,
                totalMs: totalMs,
                status: .failed,
                detail: AppLocalization.format("Proxy probe failed (%@)", error.localizedDescription)
            )
        }
    }

    private func evaluateVerdict(
        tunnel: TunnelDiagnosticResult,
        dns: DNSDiagnosticResult,
        domestic: DomesticDiagnosticResult,
        proxy: ProxyDiagnosticResult
    ) -> DiagnosticVerdict {
        if !tunnel.isConnected {
            return .tunnelDisconnected
        }
        if dns.status == .failed {
            return .dnsFailed
        }
        if tunnel.routingMode == .direct {
            if domestic.status == .failed {
                return .offlineOrCaptive
            }
            return .allHealthy
        }
        if domestic.status == .failed && proxy.status == .failed {
            return .offlineOrCaptive
        }
        if domestic.status == .passed && proxy.status == .failed {
            return .proxyBlocked
        }
        if proxy.status == .warning {
            return .proxyDegraded
        }
        if proxy.status == .passed {
            return .allHealthy
        }
        return .unknown
    }
}

// MARK: - Support Diagnostics View

struct DiagnosticReportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum SupportDiagnosticsSheet: Identifiable {
    case inventory
    case logs

    var id: Self { self }
}

@MainActor
final class SupportDiagnosticsPresentationState: ObservableObject {
    @Published var document: DiagnosticReportDocument?
    @Published var isExporterPresented = false
    @Published var statusMessage: String?
    @Published var statusIsError = false
    @Published var activeSheet: SupportDiagnosticsSheet?
}

struct SupportDiagnosticsView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @StateObject private var diagnosticsEngine = ConnectivityDiagnosticsEngine()
    @StateObject private var ownedModalState = SupportDiagnosticsPresentationState()
    var externalModalState: SupportDiagnosticsPresentationState? = nil
    @State private var isCreatingReport = false
    @State private var diagnosticsTask: Task<Void, Never>?

    /// Embedded in the Privacy & Diagnostics settings page, which owns the
    /// scroll view, page margins, and root modal/exporter presentation.
    var isEmbedded = false

    private var modalState: SupportDiagnosticsPresentationState {
        externalModalState ?? ownedModalState
    }

    var body: some View {
        if isEmbedded {
            settingsFormSections
                .onDisappear { cancelDiagnostics() }
        } else {
            ScrollView {
                diagnosticsContent
                    .padding(.horizontal, AetherVisual.pageHorizontalPadding)
                    .padding(.top, AetherVisual.pageTopPadding)
                    .padding(.bottom, AetherVisual.pageBottomPadding)
                    .frame(maxWidth: AetherVisual.formMaxWidth)
                    .frame(maxWidth: .infinity)
            }
            .modifier(reportExporter(for: modalState))
            .sheet(
                item: Binding(
                    get: { modalState.activeSheet },
                    set: { modalState.activeSheet = $0 }
                )
            ) { sheet in
                switch sheet {
                case .inventory:
                    ProxyInventorySheet()
                        .environmentObject(tunnel)
                case .logs:
                    DiagnosticLogViewer()
                        .environmentObject(tunnel)
                }
            }
            .onDisappear { cancelDiagnostics() }
        }
    }

    private var diagnosticsContent: some View {
            VStack(alignment: .leading, spacing: AetherVisual.s5) {
                // Page Header
                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    Text(AppLocalization.string("Diagnostics"))
                        .font(.title2.weight(.semibold))
                    Text(AppLocalization.string("Inspect end-to-end network health or generate a bounded support report."))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // 1. Interactive Live Connectivity Diagnostics Card
                liveDiagnosticsCard

                // 3. Export Support Report Card
                HStack {
                    VStack(alignment: .leading, spacing: AetherVisual.s1) {
                        Text(AppLocalization.string("Support report"))
                            .font(.subheadline.weight(.semibold))
                        Text(AppLocalization.string("Maximum 64 KiB. Review the file before sharing it."))
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button {
                        Task { await createReport() }
                    } label: {
                        AetherProgressButtonLabel(
                            AppLocalization.string("Export Diagnostic Report"),
                            systemImage: "square.and.arrow.up",
                            isWorking: isCreatingReport
                        )
                    }
                    .aetherButton(prominent: true)
                    .lineLimit(1)
                    .fixedSize()
                    .disabled(isCreatingReport)
                    .accessibilityIdentifier("export-diagnostics")
                }
                .padding(AetherVisual.cardPadding)
                .aetherPanel()

                if let statusMessage = modalState.statusMessage {
                    Label(
                        statusMessage,
                        systemImage: modalState.statusIsError
                            ? "exclamationmark.triangle.fill"
                            : "checkmark.circle.fill"
                    )
                    .font(.callout)
                    .foregroundStyle(AetherReadableTint(color: modalState.statusIsError ? .red : .green))
                    .accessibilityIdentifier("diagnostics-status")
                }

                diagnosticSection(
                    title: "Included",
                    symbol: "checkmark.circle.fill",
                    tint: .green,
                    items: [
                        "App, build, macOS, and Apple silicon version",
                        "Connection, engine, and routing state",
                        "Profile item counts and aggregate traffic totals",
                        "Fixed aggregate provider error counters when available",
                        "Up to 128 fixed lifecycle event codes",
                    ]
                )

                diagnosticSection(
                    title: "Always omitted",
                    symbol: "minus.circle",
                    tint: .secondary,
                    items: [
                        "Profile names, YAML, subscription URLs, and credentials",
                        "Source and destination addresses",
                        "Rule payloads, proxy chains, and account identifiers",
                    ]
                )
            }
    }

    static var defaultReportFilename: String {
        let day = Date.now.formatted(
            .iso8601.year().month().day().dateSeparator(.dash)
        )
        return "AetherRoute-Diagnostics-" + day
    }

    private func reportExporter(for state: SupportDiagnosticsPresentationState) -> DiagnosticReportExporter {
        DiagnosticReportExporter(
            state: state,
            defaultFilename: Self.defaultReportFilename
        )
    }

    // MARK: - Settings Form

    /// Privacy & Diagnostics in Settings: grouped-form sections with system
    /// section headers, like General and Network, instead of the page's
    /// own headings and cards.
    @ViewBuilder
    private var settingsFormSections: some View {
        Section {
            HStack(spacing: AetherVisual.s2) {
                AetherStatusBeacon(
                    isConnected: tunnel.isConnected,
                    isConnecting: tunnel.state == .connecting,
                    isFailed: tunnel.isFailed,
                    size: 6
                )
                Text(tunnel.compactStatusTitle)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                    .fixedSize()
                Text(tunnel.statusDetail)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: AetherVisual.s2)
                Button(AppLocalization.string("View connections")) {
                    NotificationCenter.default.post(
                        name: .aetherRouteNavigateToSection,
                        object: AppSection.connections.rawValue
                    )
                    AppWindowManager.shared.showMainWindow()
                }
                .buttonStyle(.link)
                .lineLimit(1)
                .fixedSize()
            }
            HStack(spacing: AetherVisual.s3) {
                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    Text(AppLocalization.string("Live Connectivity Diagnostics"))
                    Text(liveDiagnosticsDescription)
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: AetherVisual.s2)
                if diagnosticsEngine.isRunning {
                    HStack(spacing: AetherVisual.s2) {
                        ProgressView().controlSize(.small)
                        Button(AppLocalization.string("Cancel")) {
                            cancelDiagnostics()
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .lineLimit(1)
                        .fixedSize()
                    }
                } else {
                    Button(
                        diagnosticsEngine.report == nil
                            ? AppLocalization.string("Run Diagnostics")
                            : AppLocalization.string("Re-run Diagnostics")
                    ) {
                        triggerDiagnostics()
                    }
                    .aetherButton()
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier(diagnosticsEngine.report == nil ? "run-diagnostics" : "rerun-diagnostics")
                }
            }
            if diagnosticsEngine.isRunning || diagnosticsEngine.report != nil {
                stageRows
                if let report = diagnosticsEngine.report {
                    verdictBanner(report: report)
                }
            }
            // Moved here from the proxies page, which is for choosing nodes;
            // this list is for troubleshooting a profile.
            if let summary = tunnel.activeProfileSummary,
               summary.proxyCount > 0 || summary.proxyProviderCount > 0 {
                HStack(spacing: AetherVisual.s3) {
                    VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        Text(AppLocalization.string("Node inventory & providers"))
                        Text(AppLocalization.string("For troubleshooting subscription parsing or protocol support."))
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: AetherVisual.s2)
                    Button(AppLocalization.string("Show…")) {
                        modalState.activeSheet = .inventory
                    }
                    .aetherButton()
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("show-node-inventory")
                }
            }
            HStack(spacing: AetherVisual.s3) {
                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    Text(AppLocalization.string("Logs"))
                    Text(AppLocalization.string("What AetherRoute and its network extension recorded on this Mac."))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: AetherVisual.s2)
                Button(AppLocalization.string("View Logs…")) {
                    modalState.activeSheet = .logs
                }
                .aetherButton()
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier("view-logs")
            }
        } header: {
            Text(AppLocalization.string("Diagnostics"))
        }

        Section {
            HStack(spacing: AetherVisual.s3) {
                // The section header already says "Support report".
                Text(AppLocalization.string("Maximum 64 KiB. Review the file before sharing it."))
                    .foregroundStyle(AetherVisual.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: AetherVisual.s2)
                Button {
                    Task { await createReport() }
                } label: {
                    AetherProgressButtonLabel(
                        AppLocalization.string("Export Diagnostic Report"),
                        isWorking: isCreatingReport
                    )
                }
                .aetherButton()
                .lineLimit(1)
                .fixedSize()
                .disabled(isCreatingReport)
                .accessibilityIdentifier("export-diagnostics")
            }
            if let statusMessage = modalState.statusMessage {
                Label(
                    statusMessage,
                    systemImage: modalState.statusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                )
                .foregroundStyle(AetherReadableTint(color: modalState.statusIsError ? .red : .green))
                .accessibilityIdentifier("diagnostics-status")
            }
            DisclosureGroup(AppLocalization.string("What the report contains")) {
                reportItems(Self.includedItems, symbol: "checkmark.circle.fill", tint: .green)
                reportItems(Self.omittedItems, symbol: "minus.circle", tint: .secondary)
            }
        } header: {
            Text(AppLocalization.string("Support report"))
        }
    }

    private static let includedItems = [
        "App, build, macOS, and Apple silicon version",
        "Connection, engine, and routing state",
        "Profile item counts and aggregate traffic totals",
        "Fixed aggregate provider error counters when available",
        "Up to 128 fixed lifecycle event codes",
    ]

    private static let omittedItems = [
        "Profile names, YAML, subscription URLs, and credentials",
        "Source and destination addresses",
        "Rule payloads, proxy chains, and account identifiers",
    ]

    private func reportItems(_ items: [String], symbol: String, tint: Color) -> some View {
        ForEach(items, id: \.self) { item in
            Label {
                Text(verbatim: AppLocalization.string(item))
            } icon: {
                Image(systemName: symbol)
            }
            .labelStyle(DiagnosticItemLabelStyle(tint: tint))
        }
    }

    private var liveDiagnosticsDescription: String {
        tunnel.networkEngineMode == .transparent
            ? AppLocalization.string("Real-time inspection of Transparent Proxy, System DNS, and outbound TLS path.")
            : AppLocalization.string("Real-time inspection of tunnel adapter, Fake-IP DNS, and outbound TLS path.")
    }

    @ViewBuilder
    private var stageRows: some View {
        let tunnelRes = diagnosticsEngine.report?.tunnel ?? diagnosticsEngine.tunnelResult
        let dnsRes = diagnosticsEngine.report?.dns ?? diagnosticsEngine.dnsResult
        let domesticRes = diagnosticsEngine.report?.domestic ?? diagnosticsEngine.domesticResult
        let proxyRes = diagnosticsEngine.report?.proxy ?? diagnosticsEngine.proxyResult
        let isTransparent = tunnel.networkEngineMode == .transparent

        stageRow(
            index: 1,
            title: AppLocalization.string("Tunnel & Node"),
            symbol: "network",
            status: stageStatus(stageIndex: 1, resultStatus: tunnelRes?.status),
            detail: tunnelRes?.detail ?? (diagnosticsEngine.currentStage == 1 ? AppLocalization.string("Inspecting tunnel adapter and active profile...") : AppLocalization.string("Pending"))
        )
        stageRow(
            index: 2,
            title: isTransparent ? AppLocalization.string("System DNS") : AppLocalization.string("DNS & Fake-IP"),
            symbol: "wand.and.stars",
            status: stageStatus(stageIndex: 2, resultStatus: dnsRes?.status),
            detail: dnsRes?.detail ?? (diagnosticsEngine.currentStage == 2 ? (isTransparent ? AppLocalization.string("Testing system DNS resolution...") : AppLocalization.string("Testing Fake-IP pool (198.18.0.0/15) resolution...")) : AppLocalization.string("Pending"))
        )
        stageRow(
            index: 3,
            title: AppLocalization.string("Domestic Direct"),
            symbol: "bolt.fill",
            status: stageStatus(stageIndex: 3, resultStatus: domesticRes?.status),
            detail: domesticRes?.detail ?? (diagnosticsEngine.currentStage == 3 ? AppLocalization.string("Probing domestic high-speed connectivity endpoint...") : AppLocalization.string("Pending"))
        )
        stageRow(
            index: 4,
            title: AppLocalization.string("Outbound Proxy Path"),
            symbol: "globe.americas.fill",
            status: stageStatus(stageIndex: 4, resultStatus: proxyRes?.status),
            detail: proxyRes?.detail ?? (diagnosticsEngine.currentStage == 4 ? AppLocalization.string("Testing proxy node TCP connect and TLS handshake...") : AppLocalization.string("Pending"))
        )
    }

    // MARK: - Live Diagnostics Card

    private var liveDiagnosticsCard: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            // Card Header
            HStack(spacing: AetherVisual.s3) {
                // Indigo: the Privacy pane's tile, where diagnostics live.
                AetherIconTile(symbol: "stethoscope", color: .indigo, size: AetherVisual.cardTileSize)

                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    Text(AppLocalization.string("Live Connectivity Diagnostics"))
                        .font(.headline)
                    Text(liveDiagnosticsDescription)
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                if diagnosticsEngine.isRunning {
                    HStack(spacing: AetherVisual.s2) {
                        ProgressView()
                            .controlSize(.small)
                        Text(AppLocalization.string("Diagnosing..."))
                            .font(.subheadline)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                            .fixedSize()
                        Button(AppLocalization.string("Cancel")) {
                            cancelDiagnostics()
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .lineLimit(1)
                        .fixedSize()
                    }
                    .padding(.horizontal, AetherVisual.s2)
                } else if diagnosticsEngine.report != nil {
                    Button {
                        triggerDiagnostics()
                    } label: {
                        HStack(spacing: AetherVisual.s1) {
                            Image(systemName: "arrow.clockwise")
                            Text(AppLocalization.string("Re-run Diagnostics"))
                        }
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("rerun-diagnostics")
                } else {
                    Button {
                        triggerDiagnostics()
                    } label: {
                        HStack(spacing: AetherVisual.s1) {
                            Image(systemName: "play.fill")
                            Text(AppLocalization.string("Run Diagnostics"))
                        }
                    }
                    .aetherButton(prominent: true)
                    .controlSize(.small)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("run-diagnostics")
                }
            }

            // Current state, with a way to the live flow list: context for
            // the checks above rather than a card of its own.
            HStack(spacing: AetherVisual.s2) {
                AetherStatusBeacon(
                    isConnected: tunnel.isConnected,
                    isConnecting: tunnel.state == .connecting,
                    isFailed: tunnel.isFailed,
                    size: 6
                )
                Text(tunnel.compactStatusTitle)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .fixedSize()
                Text(tunnel.statusDetail)
                    .font(.callout)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: AetherVisual.s2)
                Button {
                    NotificationCenter.default.post(
                        name: .aetherRouteNavigateToSection,
                        object: AppSection.connections.rawValue
                    )
                    AppWindowManager.shared.showMainWindow()
                } label: {
                    HStack(spacing: AetherVisual.s1) {
                        Text(AppLocalization.string("View connections"))
                        Image(systemName: "chevron.right").imageScale(.small)
                    }
                }
                .buttonStyle(.link)
                .lineLimit(1)
                .fixedSize()
            }

            // Staged Pipeline Visualization
            if diagnosticsEngine.isRunning || diagnosticsEngine.report != nil {
                Divider()

                VStack(spacing: AetherVisual.s3) {
                    stageRows
                }

                // Verdict Banner
                if let report = diagnosticsEngine.report {
                    verdictBanner(report: report)
                }
            }
        }
        .padding(AetherVisual.cardPadding)
        .aetherPanel()
    }

    private func stageStatus(stageIndex: Int, resultStatus: DiagnosticStageStatus?) -> DiagnosticStageStatus {
        if let result = resultStatus {
            return result
        }
        if diagnosticsEngine.currentStage == stageIndex {
            return .running
        } else if diagnosticsEngine.currentStage > stageIndex {
            return .passed
        }
        return .pending
    }

    private func stageRow(
        index: Int,
        title: String,
        symbol: String,
        status: DiagnosticStageStatus,
        detail: String
    ) -> some View {
        HStack(spacing: AetherVisual.s3) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
                .frame(width: 22, alignment: .center)

            VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                HStack(spacing: AetherVisual.s2) {
                    Text(title)
                        .font(.body.weight(.medium))
                    Spacer()
                    stageStatusBadge(status: status)
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, AetherVisual.sMicro)
    }

    @ViewBuilder
    private func stageStatusBadge(status: DiagnosticStageStatus) -> some View {
        switch status {
        case .pending:
            Circle()
                .fill(AetherVisual.tertiaryText)
                .frame(width: 10, height: 10)
        case .running:
            ProgressView()
                .controlSize(.mini)
        case .passed:
            Image(systemName: "checkmark.circle.fill")
                .font(.body)
                .foregroundStyle(AetherReadableTint(color: .green))
        case .warning:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.body)
                .foregroundStyle(AetherReadableTint(color: .orange))
        case .failed:
            Image(systemName: "xmark.circle.fill")
                .font(.body)
                .foregroundStyle(AetherReadableTint(color: .red))
        }
    }

    private func verdictBanner(report: ConnectivityDiagnosticReport) -> some View {
        let tintColor: Color
        let symbol: String
        switch report.verdict {
        case .allHealthy:
            tintColor = .green
            symbol = "checkmark.seal.fill"
        case .proxyDegraded:
            tintColor = .orange
            symbol = "exclamationmark.triangle.fill"
        case .proxyBlocked:
            tintColor = .red
            symbol = "xmark.octagon.fill"
        case .offlineOrCaptive:
            tintColor = .red
            symbol = "wifi.slash"
        case .tunnelDisconnected:
            tintColor = .secondary
            symbol = "power"
        case .dnsFailed:
            tintColor = .red
            symbol = "exclamationmark.circle.fill"
        case .unknown:
            tintColor = .secondary
            symbol = "questionmark.circle.fill"
        }

        let foregroundStyle: AnyShapeStyle = tintColor == .secondary
            ? AnyShapeStyle(AetherVisual.secondaryText)
            : AnyShapeStyle(AetherReadableTint(color: tintColor))

        return VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                Image(systemName: symbol)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(foregroundStyle)
                Text(AppLocalization.string(report.verdict.titleKey))
                    .font(.body.weight(.bold))
                    .foregroundStyle(foregroundStyle)
                Spacer()
                Text(AppLocalization.format("%.0f ms", report.totalDurationMs))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AetherVisual.secondaryText)
            }

            Text(verdictRecommendation(for: report))
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AetherVisual.s3)
        .aetherCallout(tint: tintColor)
    }

    private func verdictRecommendation(for report: ConnectivityDiagnosticReport) -> String {
        if report.verdict == .allHealthy {
            if report.tunnel.routingMode == .direct {
                return AppLocalization.string("Direct network connectivity and DNS resolution are working properly.")
            }
            if tunnel.networkEngineMode == .transparent {
                return AppLocalization.string("Transparent Proxy, System DNS, and outbound proxy tunnels are working properly.")
            }
        }
        return AppLocalization.string(report.verdict.recommendationKey)
    }

    private func triggerDiagnostics() {
        let routingMode = tunnel.effectiveRoutingMode
        let engineMode = tunnel.networkEngineMode
        var activeNode: String?
        var protocolName: String?
        if let summary = tunnel.activeProfileSummary, routingMode != .direct {
            if routingMode == .global {
                activeNode = tunnel.proxySelections["GLOBAL"]?.selectedMember
                    ?? TunnelManager.resolvedGlobalTargetMember(in: summary)
            } else if let primaryGroup = tunnel.resolvedPrimaryRoutingGroup() {
                activeNode = tunnel.proxySelections[primaryGroup.name]?.selectedMember
            }
            if let node = activeNode {
                protocolName = summary.proxies.first(where: { $0.name == node })?.protocolName
            }
        }

        let isConnected = tunnel.isConnected
        let isConnecting = (tunnel.state == .connecting)

        diagnosticsTask?.cancel()
        diagnosticsTask = Task { @MainActor in
            await diagnosticsEngine.runDiagnostics(
                isConnected: isConnected,
                isConnecting: isConnecting,
                routingMode: routingMode,
                engineMode: engineMode,
                activeNodeName: activeNode,
                protocolName: protocolName
            )
            diagnosticsTask = nil
        }
    }

    private func cancelDiagnostics() {
        diagnosticsTask?.cancel()
        diagnosticsTask = nil
        diagnosticsEngine.cancel()
    }

    // MARK: - Support Report Details

    private func diagnosticSection(
        title: String,
        symbol: String,
        tint: Color,
        items: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            Text(verbatim: AppLocalization.string(title))
                .font(.caption.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
                .padding(.horizontal, AetherVisual.s1)

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    Label {
                        Text(verbatim: AppLocalization.string(item))
                    } icon: {
                        Image(systemName: symbol)
                    }
                    .labelStyle(DiagnosticItemLabelStyle(tint: tint))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AetherVisual.cardPadding)
            .aetherPanel()
        }
    }

    @MainActor
    private func createReport() async {
        guard !isCreatingReport else { return }
        isCreatingReport = true
        defer { isCreatingReport = false }
        do {
            modalState.document = DiagnosticReportDocument(
                data: try await tunnel.makeDiagnosticReport()
            )
            modalState.statusMessage = nil
            modalState.statusIsError = false
            modalState.isExporterPresented = true
        } catch {
            modalState.document = nil
            modalState.statusMessage = AppLocalization.string(
                "The diagnostic report could not be created."
            )
            modalState.statusIsError = true
        }
    }
}

private struct DiagnosticItemLabelStyle: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s2) {
            configuration.icon
                .foregroundStyle(
                    tint == .secondary
                        ? AnyShapeStyle(AetherVisual.secondaryText)
                        : AnyShapeStyle(AetherReadableTint(color: tint))
                )
            configuration.title
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.subheadline)
    }
}

struct DiagnosticReportExporter: ViewModifier {
    @ObservedObject var state: SupportDiagnosticsPresentationState
    let defaultFilename: String

    func body(content: Content) -> some View {
        content.fileExporter(
            isPresented: $state.isExporterPresented,
            document: state.document,
            contentType: .json,
            defaultFilename: defaultFilename
        ) { result in
            switch result {
            case .success:
                state.statusMessage = AppLocalization.string("Diagnostic report saved.")
                state.statusIsError = false
            case .failure:
                state.statusMessage = AppLocalization.string("The diagnostic report could not be saved.")
                state.statusIsError = true
            }
            state.document = nil
        }
    }
}
