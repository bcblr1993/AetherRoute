import AetherRouteKit
import AppKit
import SwiftUI

/// Collapsible Overview card combining a quick route tester and live Top-5 active
/// bandwidth apps. Collapsed by default so Overview page-switch latency and
/// baseline memory stay minimal; mounts its telemetry observer only when expanded.
struct OverviewQuickDiagnosticsCard: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.openSettings) private var openSettings
    let telemetry: NetworkTelemetryViewModel

    @State private var isExpanded = false
    @State private var destinationInput = ""
    @State private var selectedNetwork: RouteTraceNetwork = .tcp
    @State private var isTestingRoute = false
    @State private var routeTraceResult: RouteTraceResult?
    @State private var staticAssessment: RouteMatchAssessment?
    @State private var routeValidationError: String?
    @State private var routeTestTask: Task<Void, Never>?

    var body: some View {
        let _ = locale
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(AetherVisual.animation(AetherVisual.accordionExpandSpring, reduceMotion: reduceMotion)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: AetherVisual.s3) {
                    AetherSubtleRowIcon(
                        symbol: "stethoscope",
                        color: AetherVisual.liquidAccentBlue,
                        size: AetherVisual.rowTileSize
                    )
                    VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        Text(AppLocalization.string("Quick Diagnostics & Top Apps"))
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                        Text(AppLocalization.string("Test any domain or IP route and inspect top bandwidth apps."))
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: AetherVisual.s2)
                    AetherDisclosureChevron(isExpanded: isExpanded)
                }
                .padding(.horizontal, AetherVisual.s1)
                .padding(.vertical, AetherVisual.s2)
                .frame(minHeight: AetherVisual.compactRowHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.aetherInteractiveRow(isActive: false))
            .accessibilityElement(children: .combine)
            .accessibilityValue(
                isExpanded
                    ? AppLocalization.string("Expanded")
                    : AppLocalization.string("Collapsed")
            )
            .accessibilityIdentifier("overview-quick-diagnostics-toggle")

            if isExpanded {
                AetherInstrumentHairline()
                expandedContent
                    .transition(AetherVisual.accordionExpand(reduceMotion: reduceMotion))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview-quick-diagnostics-card")
        .onChange(of: tunnel.activeProfileID) { _, _ in
            clearRouteTest()
        }
        .onDisappear {
            routeTestTask?.cancel()
            routeTestTask = nil
        }
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            quickRouteTestSection
            Divider()
            OverviewQuickDiagnosticsTopAppsLeaf(
                telemetry: telemetry,
                isConnected: tunnel.isConnected
            )
            Divider()
            fullDiagnosticsFooter
        }
        .padding(AetherVisual.s4)
    }

    private var fullDiagnosticsFooter: some View {
        HStack(spacing: AetherVisual.s2) {
            Text(AppLocalization.string("Need live tunnel diagnostics, node inventory, or extension logs?"))
                .font(.caption)
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: AetherVisual.s2)
            Button {
                AppWindowManager.shared.requestSettingsTab("diagnostics")
                openSettings()
            } label: {
                Label(
                    AppLocalization.string("Open Full Diagnostics & Logs…"),
                    systemImage: "arrow.up.forward.square"
                )
            }
            .aetherButton()
            .controlSize(.small)
            .lineLimit(1)
            .fixedSize()
            .accessibilityIdentifier("overview-open-full-diagnostics")
        }
    }

    private var quickRouteTestSection: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                Text(AppLocalization.string("Quick Route Test"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: AetherVisual.s2)
                if routeTraceResult != nil || staticAssessment != nil || routeValidationError != nil {
                    Button(AppLocalization.string("Clear")) {
                        clearRouteTest()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    .accessibilityIdentifier("overview-quick-route-clear")
                }
            }

            HStack(spacing: AetherVisual.s2) {
                TextField(
                    AppLocalization.string("Domain or IP (e.g. api.github.com)"),
                    text: $destinationInput
                )
                .textFieldStyle(.roundedBorder)
                .onSubmit { runRouteTest() }
                .onExitCommand { destinationInput = "" }
                .accessibilityIdentifier("overview-quick-route-input")

                AetherSegmentedPicker(
                    selection: $selectedNetwork,
                    options: [
                        .init(value: .tcp, title: AppLocalization.string("TCP")),
                        .init(value: .udp, title: AppLocalization.string("UDP")),
                    ],
                    accessibilityLabel: AppLocalization.string("Protocol"),
                    accessibilityIdentifier: "overview-quick-route-network"
                )
                .controlSize(.small)

                Button {
                    runRouteTest()
                } label: {
                    AetherProgressButtonLabel(
                        AppLocalization.string("Test"),
                        systemImage: "arrow.triangle.branch",
                        isWorking: isTestingRoute
                    )
                }
                .aetherButton(prominent: true)
                .controlSize(.small)
                .disabled(
                    isTestingRoute
                        || destinationInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
                .accessibilityIdentifier("overview-quick-route-run")
            }

            if let error = routeValidationError {
                AetherInlineMessage(text: error, kind: .failure, isCompact: true)
                    .accessibilityIdentifier("overview-quick-route-error")
            } else if let result = routeTraceResult {
                routeResultCard(result)
            } else if let assessment = staticAssessment {
                staticAssessmentCard(assessment)
            }
        }
    }

    private func routeResultCard(_ result: RouteTraceResult) -> some View {
        let chainText = result.outboundChain.isEmpty
            ? result.targetOutbound
            : result.outboundChain.joined(separator: " → ")
        let ruleText: String = {
            if let criteria = result.matchedRuleCriteria, !criteria.isEmpty {
                return "\(result.matchedRuleKind),\(criteria)"
            }
            return result.matchedRuleKind
        }()
        let sourceText = result.source == .liveProvider
            ? AppLocalization.string("Live core trace")
            : AppLocalization.string("Local rule simulation")

        return VStack(alignment: .leading, spacing: AetherVisual.sCompact) {
            HStack(spacing: AetherVisual.s2) {
                Text(verbatim: chainText)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: AetherVisual.s2)
                Text(sourceText)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(AetherVisual.secondaryText)
                    .padding(.horizontal, AetherVisual.sCompact)
                    .padding(.vertical, AetherVisual.sMicro)
                    .background(
                        AetherVisual.neutralFill,
                        in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                    )
            }
            HStack(spacing: AetherVisual.s3) {
                Text(AppLocalization.format("Mode: %@", result.routingMode.localizedTitle))
                if let order = result.matchedRuleOrder {
                    Text(AppLocalization.format("Rule #%lld: %@", Int64(order), ruleText))
                } else {
                    Text(AppLocalization.format("Rule: %@", ruleText))
                }
            }
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
            .lineLimit(2)

            if !result.dnsAddresses.isEmpty {
                Text(AppLocalization.format("Resolved: %@", result.dnsAddresses.joined(separator: ", ")))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AetherVisual.tertiaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(AetherVisual.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AetherVisual.cardFill,
            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
        }
        .accessibilityIdentifier("overview-quick-route-result")
    }

    private func staticAssessmentCard(_ assessment: RouteMatchAssessment) -> some View {
        let message: String = switch assessment {
        case let .matched(match):
            AppLocalization.format("Matched rule #%lld → %@", Int64(match.order), match.target)
        case let .indeterminate(ruleOrder):
            if let ruleOrder {
                AppLocalization.format("Requires live connection context at rule #%lld.", Int64(ruleOrder))
            } else {
                AppLocalization.string("Requires live connection context to evaluate.")
            }
        case .noMatch:
            AppLocalization.string("No matching rule in the current profile.")
        case .invalidDestination:
            AppLocalization.string("Enter a valid domain, IPv4, or IPv6 destination.")
        }
        return AetherInlineMessage(
            text: message,
            kind: assessment == .invalidDestination ? .failure : .info,
            isCompact: true
        )
        .accessibilityIdentifier("overview-quick-route-static-result")
    }

    private func clearRouteTest() {
        routeTestTask?.cancel()
        routeTestTask = nil
        isTestingRoute = false
        routeTraceResult = nil
        staticAssessment = nil
        routeValidationError = nil
    }

    private func runRouteTest() {
        let trimmed = destinationInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            routeValidationError = AppLocalization.string("Enter a domain or IP address to test.")
            return
        }

        let summary = tunnel.activeProfileSummary
        let rules = summary?.rules ?? []
        let assessment = RouteMatchEngine.assess(
            destination: trimmed,
            against: rules,
            totalRuleCount: summary?.ruleCount,
            geoSiteData: tunnel.slicedGeoSiteData(for: summary),
            network: selectedNetwork.rawValue
        )
        if case .invalidDestination = assessment {
            routeTraceResult = nil
            staticAssessment = nil
            routeValidationError = AppLocalization.string("Enter a valid domain, IPv4, or IPv6 destination.")
            return
        }

        routeValidationError = nil
        staticAssessment = assessment

        let parsed = Self.splitHostAndIP(trimmed)
        let request = RouteTraceRequest(
            host: parsed.host,
            ip: parsed.ip,
            port: parsed.port ?? (selectedNetwork == .udp ? 53 : 443),
            network: selectedNetwork
        )
        routeTestTask?.cancel()
        isTestingRoute = true
        routeTestTask = Task { @MainActor in
            defer { isTestingRoute = false }
            let result = await tunnel.traceRoute(request)
            guard !Task.isCancelled else { return }
            routeTraceResult = result
        }
    }

    private static func splitHostAndIP(_ input: String) -> (host: String, ip: String?, port: Int?) {
        var working = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let schemeRange = working.range(of: "://") {
            working = String(working[schemeRange.upperBound...])
        }
        if let slashIndex = working.firstIndex(of: "/") {
            working = String(working[..<slashIndex])
        }
        var port: Int?
        if working.hasPrefix("["), let closing = working.firstIndex(of: "]") {
            let inner = String(working[working.index(after: working.startIndex)..<closing])
            let remainder = working[working.index(after: closing)...]
            if remainder.hasPrefix(":"), let parsedPort = Int(remainder.dropFirst()), (1...65_535).contains(parsedPort) {
                port = parsedPort
            }
            working = inner
        } else if working.filter({ $0 == ":" }).count == 1, let colon = working.lastIndex(of: ":") {
            let portPart = String(working[working.index(after: colon)...])
            if let parsedPort = Int(portPart), (1...65_535).contains(parsedPort) {
                port = parsedPort
                working = String(working[..<colon])
            }
        }
        var ip4 = in_addr()
        var ip6 = in6_addr()
        let isIP = working.withCString { cStr in
            inet_pton(AF_INET, cStr, &ip4) == 1 || inet_pton(AF_INET6, cStr, &ip6) == 1
        }
        return (isIP ? "" : working, isIP ? working : nil, port)
    }
}

/// Isolated leaf observer on `NetworkTelemetryViewModel` mounted ONLY while
/// `OverviewQuickDiagnosticsCard` is expanded.
private struct OverviewQuickDiagnosticsTopAppsLeaf: View {
    @ObservedObject var telemetry: NetworkTelemetryViewModel
    let isConnected: Bool

    private struct AppBandwidthEntry: Identifiable {
        let id: String
        let presentation: SourceAppPresentation
        let downloadBytesPerSecond: UInt64
        let uploadBytesPerSecond: UInt64
        let totalBytes: UInt64
        let connectionCount: Int

        var totalRate: UInt64 {
            downloadBytesPerSecond &+ uploadBytesPerSecond
        }
    }

    var body: some View {
        let entries = topApps
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack {
                Text(AppLocalization.string("Top Active Apps"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: AetherVisual.s2)
                if isConnected {
                    Text(AppLocalization.string("Live bandwidth"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                }
            }

            if !isConnected {
                Text(AppLocalization.string("Connect to view live per-app bandwidth."))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .padding(.vertical, AetherVisual.s1)
            } else if entries.isEmpty {
                Text(AppLocalization.string("No active application traffic yet."))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .padding(.vertical, AetherVisual.s1)
            } else {
                VStack(spacing: AetherVisual.sCompact) {
                    ForEach(entries) { entry in
                        HStack(spacing: AetherVisual.s2) {
                            Image(nsImage: SourceAppDirectory.shared.icon(for: entry.presentation))
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: AetherVisual.appIconSize, height: AetherVisual.appIconSize)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 0) {
                                Text(verbatim: entry.presentation.displayName)
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Text(AppLocalization.format("%lld flows", Int64(entry.connectionCount)))
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(AetherVisual.tertiaryText)
                            }

                            Spacer(minLength: AetherVisual.s2)

                            HStack(spacing: AetherVisual.s3) {
                                Text(verbatim: "↓ \(formattedRate(entry.downloadBytesPerSecond))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.primary)
                                    .aetherLiveValue()
                                Text(verbatim: "↑ \(formattedRate(entry.uploadBytesPerSecond))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AetherVisual.secondaryText)
                                    .aetherLiveValue()
                            }
                        }
                        .padding(.horizontal, AetherVisual.s2)
                        .padding(.vertical, AetherVisual.sCompact)
                        .background(
                            AetherVisual.cardFill,
                            in: RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
                        )
                    }
                }
                .accessibilityIdentifier("overview-quick-top-apps-list")
            }
        }
    }

    private var topApps: [AppBandwidthEntry] {
        guard isConnected else { return [] }
        let items = telemetry.identifiedSnapshotConnections()
        guard !items.isEmpty else { return [] }
        let rates = telemetry.connectionRates
        var grouped: [String: (
            presentation: SourceAppPresentation,
            downRate: UInt64,
            upRate: UInt64,
            totalBytes: UInt64,
            count: Int
        )] = [:]

        for item in items {
            let presentation = SourceAppDirectory.shared.presentation(for: item.connection)
            let key = presentation.groupingKey
            let rate = rates[item.id] ?? .zero
            let flowBytes = item.connection.downloadTotal &+ item.connection.uploadTotal
            if var existing = grouped[key] {
                existing.downRate &+= rate.downloadBytesPerSecond
                existing.upRate &+= rate.uploadBytesPerSecond
                existing.totalBytes &+= flowBytes
                existing.count += 1
                grouped[key] = existing
            } else {
                grouped[key] = (
                    presentation: presentation,
                    downRate: rate.downloadBytesPerSecond,
                    upRate: rate.uploadBytesPerSecond,
                    totalBytes: flowBytes,
                    count: 1
                )
            }
        }

        return grouped.map { key, value in
            AppBandwidthEntry(
                id: key,
                presentation: value.presentation,
                downloadBytesPerSecond: value.downRate,
                uploadBytesPerSecond: value.upRate,
                totalBytes: value.totalBytes,
                connectionCount: value.count
            )
        }
        .sorted { lhs, rhs in
            if lhs.totalRate != rhs.totalRate {
                return lhs.totalRate > rhs.totalRate
            }
            if lhs.totalBytes != rhs.totalBytes {
                return lhs.totalBytes > rhs.totalBytes
            }
            return lhs.connectionCount > rhs.connectionCount
        }
        .prefix(5)
        .map { $0 }
    }
}
