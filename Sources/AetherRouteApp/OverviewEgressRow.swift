import AetherRouteKit
import AppKit
import SwiftUI

/// Always-available full-width collapsible egress IP & AI/Streaming availability card inside
/// `OverviewView`. Automatically checks when connected unless in UI review mode.
extension Notification.Name {
    static let aetherRouteExpandOverviewEgress = Notification.Name("aetherRouteExpandOverviewEgress")
}

struct OverviewEgressRow: View {
    @EnvironmentObject private var tunnel: TunnelManager

    var body: some View {
        OverviewEgressRowContent(
            tunnel: tunnel,
            egressStore: tunnel.egressProbeStore
        )
    }
}

private struct OverviewEgressRowContent: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @ObservedObject var tunnel: TunnelManager
    @ObservedObject var egressStore: EgressProbeStore
    @AppStorage("AetherRouteOverviewEgressExpanded") private var isExpanded = false
    @State private var revealsFullIP = false
    @State private var didCopyIP = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var isCompactWidth = false
    @State private var isCompactHeader = false
    @State private var isWideServiceGrid = true
    @State private var showsFullSummaryLabels = true

    private var report: EgressProbeReport? {
        tunnel.latestEgressReportForCurrentNode()
    }

    private var isDirectMode: Bool {
        tunnel.effectiveRoutingMode == .direct
    }

    private var currentErrorMessage: String? {
        guard let message = egressStore.probeErrorMessage,
              egressStore.probeErrorNodeName == tunnel.currentEgressProbeNodeName else {
            return nil
        }
        return message
    }

    private var autoProbeTriggerKey: String {
        [
            tunnel.isConnected ? "1" : "0",
            String(describing: tunnel.providerConnectionID),
            tunnel.effectiveRoutingMode.rawValue,
            tunnel.currentEgressProbeNodeName ?? "",
        ].joined(separator: "|")
    }

    var body: some View {
        let _ = locale
        VStack(spacing: 0) {
            headerRow

            if isExpanded, tunnel.isConnected {
                AetherInstrumentHairline()
                expandedDrawer(for: report)
                    .transition(AetherVisual.accordionExpand(reduceMotion: reduceMotion))
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            guard width > 0 else { return }
            let nextCompactHeader = width < 480
            let nextCompactWidth = width < 560
            let nextWideServiceGrid = width >= 600
            let nextFullSummary = width >= 660
            if isCompactHeader != nextCompactHeader {
                isCompactHeader = nextCompactHeader
            }
            if isCompactWidth != nextCompactWidth {
                isCompactWidth = nextCompactWidth
            }
            if isWideServiceGrid != nextWideServiceGrid {
                isWideServiceGrid = nextWideServiceGrid
            }
            if showsFullSummaryLabels != nextFullSummary {
                showsFullSummaryLabels = nextFullSummary
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview-egress-row")
        .aetherAnimation(AetherVisual.accordionExpandSpring, value: isExpanded)
        .aetherAnimation(AetherVisual.gentleSpring, value: egressStore.isProbing)
        .onChange(of: isExpanded) { _, expanded in
            if !expanded {
                revealsFullIP = false
                didCopyIP = false
            }
        }
        .onChange(of: tunnel.isConnected) { _, connected in
            if !connected {
                revealsFullIP = false
                didCopyIP = false
            }
        }
        .onChange(of: tunnel.currentEgressProbeNodeName) { _, _ in
            revealsFullIP = false
            didCopyIP = false
            if egressStore.isProbing {
                tunnel.cancelEgressAvailabilityProbe()
            }
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
        }
        .task(id: autoProbeTriggerKey) {
            guard tunnel.isConnected,
                  tunnel.effectiveRoutingMode != .direct,
                  !tunnel.isUIReviewMode,
                  report == nil,
                  !egressStore.isProbing else {
                return
            }
            await tunnel.runEgressAvailabilityProbe()
        }
    }

    @ViewBuilder
    private var headerRow: some View {
        Group {
            if isCompactHeader {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    headerLabel
                    HStack(spacing: AetherVisual.s2) {
                        trailingContent
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, AetherVisual.s3)
            } else {
                HStack(spacing: AetherVisual.s3) {
                    headerLabel
                    Spacer(minLength: AetherVisual.s2)
                    trailingContent
                }
            }
        }
        .frame(minHeight: AetherVisual.compactRowHeight)
        .padding(.horizontal, AetherVisual.s1)
    }

    @ViewBuilder
    private var headerLabel: some View {
        let content = HStack(spacing: AetherVisual.s3) {
            AetherSubtleRowIcon(
                symbol: "network.badge.shield.half.filled",
                color: .teal,
                size: AetherVisual.rowTileSize
            )
            Text(AppLocalization.string("Egress & AI availability"))
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .layoutPriority(1)

        if tunnel.isConnected {
            Button {
                withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                    isExpanded.toggle()
                }
            } label: {
                content
                    .padding(.vertical, AetherVisual.s1)
                    .padding(.horizontal, AetherVisual.sCompact)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.aetherInteractiveRow(isActive: false))
            .onReceive(NotificationCenter.default.publisher(for: .aetherRouteExpandOverviewEgress)) { _ in
                withAnimation(AetherVisual.animation(AetherVisual.accordionExpandSpring, reduceMotion: reduceMotion)) {
                    isExpanded = true
                }
            }
            .help(
                isExpanded
                    ? AppLocalization.string("Collapse Egress & AI availability")
                    : AppLocalization.string("Expand Egress & AI availability")
            )
            .accessibilityLabel(AppLocalization.string("Egress & AI availability"))
            .accessibilityValue(
                isExpanded
                    ? AppLocalization.string("Expanded")
                    : AppLocalization.string("Collapsed")
            )
        } else {
            content
        }
    }

    @ViewBuilder
    private var trailingContent: some View {
        if !tunnel.isConnected {
            Text(AppLocalization.string("Available once connected"))
                .font(.subheadline)
                .foregroundStyle(AetherVisual.secondaryText)
                .accessibilityIdentifier("overview-egress-disconnected")
        } else if let report {
            HStack(spacing: AetherVisual.s2) {
                summaryPill(for: report)

                if egressStore.isProbing {
                    HStack(spacing: AetherVisual.s2) {
                        ProgressView()
                            .controlSize(.small)
                        Text(AppLocalization.string("Checking…"))
                            .font(.subheadline)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                    }
                    .accessibilityIdentifier("overview-egress-probing")
                } else {
                    Button {
                        runCheck()
                    } label: {
                        Text(AppLocalization.string("Recheck"))
                    }
                    .buttonStyle(.aetherGlassCapsule(tier: .compact))
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("overview-egress-check-button")
                }

                expandToggleButton
            }
        } else if egressStore.isProbing {
            HStack(spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s2) {
                    ProgressView()
                        .controlSize(.small)
                    Text(AppLocalization.string("Checking…"))
                        .font(.subheadline)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .lineLimit(1)
                }
                .accessibilityIdentifier("overview-egress-probing")

                expandToggleButton
            }
        } else if currentErrorMessage != nil {
            HStack(spacing: AetherVisual.s2) {
                Label(AppLocalization.string("Check failed"), systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(AetherReadableTint(color: .red))
                    .lineLimit(1)
                    .accessibilityIdentifier("overview-egress-error-status")
                Button {
                    runCheck()
                } label: {
                    Text(AppLocalization.string("Retry"))
                }
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier("overview-egress-check-button")

                expandToggleButton
            }
        } else {
            HStack(spacing: AetherVisual.s2) {
                Text(AppLocalization.string("On-demand check"))
                    .font(.subheadline)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                Button {
                    runCheck()
                } label: {
                    Text(AppLocalization.string("Check"))
                }
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier("overview-egress-check-button")

                expandToggleButton
            }
        }
    }

    private var expandToggleButton: some View {
        Button {
            withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                isExpanded.toggle()
            }
        } label: {
            AetherDisclosureChevron(isExpanded: isExpanded)
                .frame(width: AetherVisual.iconButtonSize, height: AetherVisual.iconButtonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.aetherPressable)
        .help(
            isExpanded
                ? AppLocalization.string("Collapse Egress & AI availability")
                : AppLocalization.string("Expand Egress & AI availability")
        )
        .accessibilityLabel(AppLocalization.string("Egress & AI availability"))
        .accessibilityValue(
            isExpanded
                ? AppLocalization.string("Expanded")
                : AppLocalization.string("Collapsed")
        )
        .accessibilityHint(
            isExpanded
                ? AppLocalization.string("Hide details")
                : AppLocalization.string("Show details")
        )
        .accessibilityIdentifier("overview-egress-expand-toggle")
    }

    private func runCheck() {
        isExpanded = true
        Task {
            await tunnel.runEgressAvailabilityProbe()
        }
    }

    private func summaryPill(for report: EgressProbeReport) -> some View {
        HStack(spacing: AetherVisual.sCompact) {
            if let identity = report.identity {
                let normalizedCode = identity.countryCode?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .uppercased()
                if let region = normalizedCode.flatMap(AetherRegionFlag.region(forCountryCode:))
                    ?? identity.countryName.flatMap(AetherRegionFlag.region(for:)) {
                    AetherRegionCode(countryCode: region.code, showsCodeWithFlag: true, reservesSlot: false)
                } else if let normalizedCode, !normalizedCode.isEmpty {
                    Text(verbatim: normalizedCode)
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(AetherVisual.secondaryText)
                        .padding(.horizontal, AetherVisual.s1)
                        .padding(.vertical, AetherVisual.sMicro)
                        .frame(minWidth: AetherVisual.rowTileSize)
                        .background(
                            AetherVisual.neutralFill,
                            in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                        )
                        .accessibilityHidden(true)
                } else if let countryName = identity.countryName, !countryName.isEmpty {
                    Text(verbatim: countryName)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                let pTint = purityTint(identity.purity.level)
                let purityText = showsFullSummaryLabels
                    ? AppLocalization.format("IP Purity %lld/100", Int64(identity.purity.score))
                    : "\(identity.purity.score)/100"
                Text(verbatim: purityText)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(
                        pTint == .orange || pTint == .red
                            ? AnyShapeStyle(AetherReadableTint(color: pTint))
                            : AnyShapeStyle(AetherVisual.secondaryText)
                    )
                    .padding(.horizontal, AetherVisual.sCompact)
                    .padding(.vertical, AetherVisual.sMicro)
                    .background(
                        AetherVisual.instrumentChipTrack,
                        in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                    )
                    .help(
                        Text(
                            verbatim: "\(AppLocalization.string("IP Purity")) · \(AppLocalization.format("%lld / 100", Int64(identity.purity.score)))"
                        )
                    )
            }

            let aiCount = report.availableAICount
            let aiTotal = max(report.aiServices.count, EgressServiceKind.aiServices.count)
            let isRestricted = !isDirectMode && report.isAIRestricted
            Text(AppLocalization.format("AI %lld/%lld", Int64(aiCount), Int64(aiTotal)))
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(
                    isRestricted
                        ? AnyShapeStyle(AetherReadableTint(color: .orange))
                        : AnyShapeStyle(AetherVisual.secondaryText)
                )
                .padding(.horizontal, AetherVisual.sCompact)
                .padding(.vertical, AetherVisual.sMicro)
                .background(
                    isRestricted ? AetherVisual.tintFill(.orange) : AetherVisual.instrumentChipTrack,
                    in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                )

            if !report.streamingServices.isEmpty {
                let streamingCount = report.availableStreamingCount
                let streamingTotal = report.streamingServices.count
                Group {
                    if isWideServiceGrid {
                        Text(
                            AppLocalization.format(
                                "Streaming %lld/%lld",
                                Int64(streamingCount),
                                Int64(streamingTotal)
                            )
                        )
                    } else {
                        HStack(spacing: AetherVisual.sMicro) {
                            Image(systemName: "play.tv")
                                .font(.caption2.weight(.semibold))
                                .accessibilityHidden(true)
                            Text(verbatim: "\(streamingCount)/\(streamingTotal)")
                        }
                    }
                }
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(AetherVisual.secondaryText)
                .padding(.horizontal, AetherVisual.sCompact)
                .padding(.vertical, AetherVisual.sMicro)
                .background(
                    AetherVisual.instrumentChipTrack,
                    in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                )
                .help(
                    AppLocalization.format(
                        "Streaming %lld/%lld",
                        Int64(streamingCount),
                        Int64(streamingTotal)
                    )
                )
            }
        }
    }

    private func expandedDrawer(for report: EgressProbeReport?) -> some View {
        let aiResults = report?.aiServices ?? Self.placeholderServices(for: EgressServiceKind.aiServices)
        let streamingResults = report?.streamingServices ?? Self.placeholderServices(for: EgressServiceKind.streamingServices)
        let identityColumns = isCompactWidth
            ? Array(repeating: GridItem(.flexible(), spacing: AetherVisual.s2), count: 1)
            : Array(repeating: GridItem(.flexible(), spacing: AetherVisual.s3), count: 3)

        return VStack(alignment: .leading, spacing: AetherVisual.s3) {
            if egressStore.isProbing {
                HStack(spacing: AetherVisual.s2) {
                    ProgressView()
                        .controlSize(.small)
                    Text(AppLocalization.string("Updating egress details…"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                }
                .accessibilityIdentifier("overview-egress-refreshing-banner")
            }

            if let errorMessage = currentErrorMessage, !egressStore.isProbing {
                HStack(spacing: AetherVisual.s2) {
                    AetherInlineMessage(text: errorMessage, kind: .failure, isCompact: true)
                    Spacer(minLength: AetherVisual.s2)
                    Button {
                        runCheck()
                    } label: {
                        Text(AppLocalization.string("Retry"))
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .accessibilityIdentifier("overview-egress-error-retry")
                }
                .padding(AetherVisual.s3)
                .aetherCallout(tint: .red)
                .accessibilityIdentifier("overview-egress-error-banner")
            }

            if report == nil, isDirectMode, !egressStore.isProbing, currentErrorMessage == nil {
                HStack(spacing: AetherVisual.s2) {
                    AetherInlineMessage(
                        text: AppLocalization.string("Direct mode uses your local network without a proxy. Click Check if you want to test your current ISP egress."),
                        kind: .info,
                        isCompact: true
                    )
                    Spacer(minLength: AetherVisual.s2)
                }
                .padding(AetherVisual.s3)
                .aetherCallout(tint: .accentColor)
                .accessibilityIdentifier("overview-egress-direct-notice")
            } else if report != nil || currentErrorMessage == nil {
                // Full-width 1×3 borderless Fanito identity strip on >= 560pt (single-column stack on narrower widths).
                LazyVGrid(
                    columns: identityColumns,
                    alignment: .leading,
                    spacing: isCompactWidth ? AetherVisual.s2 : AetherVisual.s4
                ) {
                    ipInsetCard(identity: report?.identity)
                    asnInsetCard(identity: report?.identity)
                    purityInsetCard(identity: report?.identity)
                }
                .opacity(egressStore.isProbing ? 0.65 : 1)

                AetherInstrumentHairline()

                // Full-width 1×4 borderless service rows on >= 600pt (3/2 columns on narrower widths).
                serviceGridSection(
                    title: AppLocalization.string("AI Services"),
                    results: aiResults
                )
                .opacity(egressStore.isProbing ? 0.65 : 1)

                AetherInstrumentHairline()

                serviceGridSection(
                    title: AppLocalization.string("Streaming"),
                    results: streamingResults
                )
                .opacity(egressStore.isProbing ? 0.65 : 1)
            }

            if let report, report.isAIRestricted, !isDirectMode {
                aiRestrictedCallout(identity: report.identity)
            }

            HStack(spacing: AetherVisual.s2) {
                Image(systemName: "network.badge.shield.half.filled")
                    .font(.caption)
                    .foregroundStyle(AetherVisual.tertiaryText)
                    .accessibilityHidden(true)
                Text(
                    isDirectMode
                        ? AppLocalization.string("Automatic egress checks are paused in Direct mode.")
                        : AppLocalization.string("Automatically checks on connect or node switch while Overview is open. Tap Recheck anytime.")
                )
                .font(.caption)
                .foregroundStyle(AetherVisual.tertiaryText)
                Spacer(minLength: AetherVisual.s2)
                if let report {
                    Text(
                        AppLocalization.date(report.checkedAt, date: .omitted, time: .shortened)
                    )
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(AetherVisual.tertiaryText)
                }
            }
        }
        .padding(.horizontal, AetherVisual.s2)
        .padding(.vertical, AetherVisual.s3)
        .accessibilityIdentifier("overview-egress-drawer")
    }

    private static func placeholderServices(
        for kinds: [EgressServiceKind]
    ) -> [EgressServiceProbeResult] {
        kinds.map {
            EgressServiceProbeResult(service: $0, status: .unknown, latencyMilliseconds: nil)
        }
    }

    private func ipInsetCard(identity: EgressIdentity?) -> some View {
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            HStack(spacing: AetherVisual.s1) {
                Text(AppLocalization.string("Egress IP"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherVisual.secondaryText)
                Spacer(minLength: AetherVisual.s1)
                if let identity {
                    Button {
                        copyEgressIP(identity.ip)
                    } label: {
                        AetherRowIconLabel(symbol: didCopyIP ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.aetherPressable)
                    .help(
                        didCopyIP
                            ? AppLocalization.string("Copied")
                            : AppLocalization.string("Copy egress IP")
                    )
                    .accessibilityLabel(
                        didCopyIP
                            ? AppLocalization.string("Copied")
                            : AppLocalization.string("Copy egress IP")
                    )
                    .accessibilityIdentifier("overview-egress-ip-copy")

                    Button {
                        revealsFullIP.toggle()
                    } label: {
                        AetherRowIconLabel(symbol: revealsFullIP ? "eye.slash" : "eye")
                    }
                    .buttonStyle(.aetherPressable)
                    .help(
                        revealsFullIP
                            ? AppLocalization.string("Hide full IP")
                            : AppLocalization.string("Show full IP")
                    )
                    .accessibilityLabel(
                        revealsFullIP
                            ? AppLocalization.string("Hide full IP")
                            : AppLocalization.string("Show full IP")
                    )
                    .accessibilityIdentifier("overview-egress-ip-visibility")
                }
            }

            let displayedIP = identity.map { revealsFullIP ? $0.ip : $0.maskedIP } ?? "—"
            Text(verbatim: displayedIP)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .help(Text(verbatim: displayedIP))

            let locationText: String = {
                guard let identity else {
                    return AppLocalization.string("Not fetched")
                }
                let place = [identity.countryName ?? identity.countryCode, identity.city]
                    .compactMap { $0 }
                    .joined(separator: " · ")
                return place.isEmpty ? (identity.countryCode ?? AppLocalization.string("Not fetched")) : place
            }()
            HStack(spacing: AetherVisual.s1) {
                if let code = identity?.countryCode,
                   AetherRegionFlag.region(forCountryCode: code) != nil {
                    AetherRegionCode(countryCode: code, showsCodeWithFlag: false, reservesSlot: false)
                }
                Text(verbatim: locationText)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(Text(verbatim: locationText))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.vertical, AetherVisual.s1)
    }

    private func copyEgressIP(_ ip: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ip, forType: .string)
        didCopyIP = true
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            didCopyIP = false
        }
    }

    private func asnInsetCard(identity: EgressIdentity?) -> some View {
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            HStack(spacing: AetherVisual.s1) {
                Text(AppLocalization.string("ASN & Type"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherVisual.secondaryText)
                Spacer(minLength: AetherVisual.s1)
                if let ipType = identity?.ipType {
                    ipTypeBadge(ipType)
                }
            }

            let asnText = identity?.asn ?? "—"
            Text(verbatim: asnText)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .textSelection(.enabled)
                .help(Text(verbatim: asnText))

            let orgText = identity?.organization ?? AppLocalization.string("Unknown network")
            Text(verbatim: orgText)
                .font(.caption)
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(Text(verbatim: orgText))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.vertical, AetherVisual.s1)
    }

    private func purityInsetCard(identity: EgressIdentity?) -> some View {
        let purity = identity?.purity
        let tint = purityTint(purity?.level)
        let summaryText = puritySummary(for: purity?.level)
        return VStack(alignment: .leading, spacing: AetherVisual.s1) {
            HStack(spacing: AetherVisual.s1) {
                Text(AppLocalization.string("IP Purity"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherVisual.secondaryText)
                Spacer(minLength: AetherVisual.s1)
                if let level = purity?.level {
                    Text(purityLevelLabel(level))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(
                            (tint == .orange || tint == .red)
                                ? AnyShapeStyle(AetherReadableTint(color: tint))
                                : AnyShapeStyle(AetherVisual.secondaryText)
                        )
                        .padding(.horizontal, AetherVisual.s1)
                        .padding(.vertical, AetherVisual.sMicro)
                        .background(
                            AetherVisual.instrumentChipTrack,
                            in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                        )
                }
            }

            Text(purity.map { AppLocalization.format("%lld / 100", Int64($0.score)) } ?? "—")
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)

            Text(summaryText)
                .font(.caption)
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(summaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.vertical, AetherVisual.s1)
    }

    private func serviceGridSection(
        title: String,
        results: [EgressServiceProbeResult]
    ) -> some View {
        let columns: [GridItem] = if isWideServiceGrid {
            Array(repeating: GridItem(.flexible(), spacing: AetherVisual.s2), count: 4)
        } else if !isCompactHeader && results.count.isMultiple(of: 3) {
            Array(repeating: GridItem(.flexible(), spacing: AetherVisual.s2), count: 3)
        } else {
            Array(repeating: GridItem(.flexible(), spacing: AetherVisual.s2), count: 2)
        }
        return VStack(alignment: .leading, spacing: AetherVisual.s2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
            LazyVGrid(columns: columns, alignment: .leading, spacing: AetherVisual.s2) {
                ForEach(results) { item in
                    serviceCell(item)
                }
            }
        }
    }

    private func serviceCell(_ item: EgressServiceProbeResult) -> some View {
        let style = availabilityStyle(item.status)
        let isUnknown: Bool = if case .unknown = item.status { true } else { false }
        return HStack(spacing: AetherVisual.s2) {
            if isUnknown {
                Circle()
                    .strokeBorder(AetherVisual.tertiaryText, lineWidth: 1.25)
                    .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    .accessibilityHidden(true)
            } else {
                Circle()
                    .fill(style.foreground)
                    .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    .accessibilityHidden(true)
            }
            Text(verbatim: item.service.displayName)
                .font(.caption.weight(.medium))
                .foregroundStyle(isUnknown ? AnyShapeStyle(AetherVisual.secondaryText) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: AetherVisual.s1)
            Text(serviceSubtitle(for: item))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(isUnknown ? AetherVisual.tertiaryText : AetherVisual.secondaryText)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, AetherVisual.s1)
        .padding(.trailing, AetherVisual.s2)
        .help(Text(verbatim: "\(item.service.displayName) · \(serviceSubtitle(for: item))"))
        .accessibilityElement(children: .combine)
    }

    private func aiRestrictedCallout(identity: EgressIdentity?) -> some View {
        HStack(alignment: .center, spacing: AetherVisual.s3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.callout.weight(.semibold))
                .foregroundStyle(AetherReadableTint(color: .orange))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                Text(
                    AppLocalization.string("AI services appear restricted on this exit")
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                Text(aiRestrictedDetail(identity: identity))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: AetherVisual.s2)
            Button {
                NotificationCenter.default.post(
                    name: .aetherRouteNavigateToSection,
                    object: AppSection.rules.rawValue
                )
            } label: {
                Text(AppLocalization.string("AI Routing Rules"))
            }
            .aetherButton()
            .controlSize(.small)
            .lineLimit(1)
            .fixedSize()
            .accessibilityIdentifier("overview-egress-open-rules")
        }
        .padding(AetherVisual.s3)
        .aetherCallout(tint: .orange)
        .accessibilityIdentifier("overview-egress-ai-restricted-callout")
    }

    private func ipTypeBadge(_ ipType: EgressIPType) -> some View {
        let isWarn = ipType == .datacenter
        let label: String = switch ipType {
        case .residential: AppLocalization.string("Residential")
        case .isp: AppLocalization.string("ISP")
        case .datacenter: AppLocalization.string("Datacenter")
        case .unknown: AppLocalization.string("Unknown")
        }
        return Text(label)
            .font(.caption2.weight(.medium))
            .foregroundStyle(isWarn ? AnyShapeStyle(AetherReadableTint(color: .orange)) : AnyShapeStyle(AetherVisual.secondaryText))
            .padding(.horizontal, AetherVisual.s1)
            .padding(.vertical, AetherVisual.sMicro)
            .background(
                AetherVisual.instrumentChipTrack,
                in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
            )
    }

    private func purityTint(_ level: EgressPurityLevel?) -> Color {
        switch level {
        case .clean: return .green
        case .moderate: return .orange
        case .elevated: return .red
        case nil: return .secondary
        }
    }

    private func purityLevelLabel(_ level: EgressPurityLevel) -> String {
        switch level {
        case .clean: return AppLocalization.string("Clean")
        case .moderate: return AppLocalization.string("Moderate")
        case .elevated: return AppLocalization.string("Elevated")
        }
    }

    private func puritySummary(for level: EgressPurityLevel?) -> String {
        switch level {
        case .clean:
            return AppLocalization.string("Low captcha & block risk")
        case .moderate:
            return AppLocalization.string("Shared cloud / datacenter IP")
        case .elevated:
            return AppLocalization.string("High block or challenge risk")
        case nil:
            return AppLocalization.string("Not assessed")
        }
    }

    private func availabilityStyle(
        _ status: EgressServiceAvailability
    ) -> (symbol: String, foreground: AnyShapeStyle) {
        switch status {
        case .available:
            return ("checkmark.circle.fill", AnyShapeStyle(AetherReadableTint(color: .green)))
        case .limited:
            return ("exclamationmark.circle.fill", AnyShapeStyle(AetherReadableTint(color: .orange)))
        case .unavailable:
            return ("xmark.circle.fill", AnyShapeStyle(AetherReadableTint(color: .red)))
        case .unknown:
            return ("questionmark.circle", AnyShapeStyle(AetherVisual.secondaryText))
        }
    }

    private func serviceSubtitle(for item: EgressServiceProbeResult) -> String {
        switch item.status {
        case .available(let detail):
            if let detail {
                return localizedDetail(detail)
            }
            if let ms = item.latencyMilliseconds {
                return AppLocalization.format("%lld ms", Int64(ms))
            }
            return AppLocalization.string("Available")
        case .limited(let detail):
            if let detail {
                return localizedDetail(detail)
            }
            return AppLocalization.string("Limited")
        case .unavailable(let detail):
            if let detail {
                return localizedDetail(detail)
            }
            return AppLocalization.string("Unavailable")
        case .unknown:
            return AppLocalization.string("Unknown")
        }
    }

    private func localizedDetail(_ detail: String) -> String {
        switch detail {
        case "Full":
            return AppLocalization.string("Full")
        case "Originals only":
            return AppLocalization.string("Originals only")
        case "No Premium":
            return AppLocalization.string("No Premium")
        case "Region blocked":
            return AppLocalization.string("Region blocked")
        case "Blocked":
            return AppLocalization.string("Blocked")
        case "Challenge":
            return AppLocalization.string("Challenge")
        case "Rate limited":
            return AppLocalization.string("Rate limited")
        default:
            return detail
        }
    }

    private func aiRestrictedDetail(identity: EgressIdentity?) -> String {
        if let code = identity?.countryCode, EgressProbeReport.aiRestrictedCountryCodes.contains(code) {
            return AppLocalization.format(
                "Exit region (%@) is commonly restricted by AI providers. Route AI traffic to a US/JP/SG node in Rules.",
                code
            )
        }
        return AppLocalization.string("Multiple AI services are unreachable from this exit. Consider routing AI domains to another node in Rules.")
    }
}
