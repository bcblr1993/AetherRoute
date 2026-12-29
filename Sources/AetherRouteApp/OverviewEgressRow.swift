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
        AetherWrapPairLayout(horizontalGap: AetherVisual.s3, verticalGap: AetherVisual.s2) {
            headerLabel
            HStack(spacing: AetherVisual.s2) {
                trailingContent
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
        let trayShape = RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: AetherVisual.s1) {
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
        .padding(AetherVisual.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AetherVisual.insetTrayFill, in: trayShape)
        .overlay {
            trayShape.strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.5)
        }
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
        let trayShape = RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: AetherVisual.s1) {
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
        .padding(AetherVisual.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AetherVisual.insetTrayFill, in: trayShape)
        .overlay {
            trayShape.strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.5)
        }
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
        .padding(AetherVisual.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            AetherVisual.insetTrayFill,
            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                .strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.5)
        }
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
        let cellShape = RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        let readout = serviceReadout(for: item)

        return VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                EgressServiceBrandIcon(
                    service: item.service,
                    isDimmed: isUnknown
                )
                Text(verbatim: item.service.displayName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isUnknown ? AnyShapeStyle(AetherVisual.secondaryText) : AnyShapeStyle(.primary))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: AetherVisual.s1)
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
            }

            HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s2) {
                Text(verbatim: readout.statusLabel)
                    .font(.caption2)
                    .foregroundStyle(AetherVisual.tertiaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: AetherVisual.s1)
                Text(verbatim: readout.metricText)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(readout.metricStyle)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AetherVisual.s3)
        .padding(.vertical, AetherVisual.sRow)
        .background(AetherVisual.insetTrayFill, in: cellShape)
        .clipShape(cellShape)
        .overlay {
            cellShape.strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.5)
        }
        .help(Text(verbatim: "\(item.service.displayName) · \(serviceSubtitle(for: item))"))
        .accessibilityElement(children: .combine)
    }

    private func serviceReadout(
        for item: EgressServiceProbeResult
    ) -> (statusLabel: String, metricText: String, metricStyle: AnyShapeStyle) {
        switch item.status {
        case .available(let detail):
            if let detail {
                let localized = localizedDetail(detail)
                if let ms = item.latencyMilliseconds {
                    return (localized, formattedCompactLatency(ms), latencyStyle(for: ms))
                }
                return (AppLocalization.string("Available"), localized, AnyShapeStyle(AetherReadableTint(color: .green)))
            }
            if let ms = item.latencyMilliseconds {
                let label = ms > 1_200
                    ? AppLocalization.string("Slow")
                    : AppLocalization.string("Available")
                return (label, formattedCompactLatency(ms), latencyStyle(for: ms))
            }
            return (AppLocalization.string("Available"), AppLocalization.string("Available"), AnyShapeStyle(AetherReadableTint(color: .green)))
        case .limited(let detail):
            let text = detail.map(localizedDetail) ?? AppLocalization.string("Limited")
            return (AppLocalization.string("Limited"), text, AnyShapeStyle(AetherReadableTint(color: .orange)))
        case .unavailable(let detail):
            let text = detail.map(localizedDetail) ?? AppLocalization.string("Unavailable")
            return (AppLocalization.string("Unavailable"), text, AnyShapeStyle(AetherReadableTint(color: .red)))
        case .unknown:
            return (AppLocalization.string("Not checked yet"), "—", AnyShapeStyle(AetherVisual.tertiaryText))
        }
    }

    private func formattedCompactLatency(_ ms: Int) -> String {
        let formattedNumber = ms.formatted(.number)
        return "\(formattedNumber) ms"
    }

    /// Semantic latency color tiers: <400ms green, 400...1200ms amber, >1200ms red.
    private func latencyStyle(for ms: Int) -> AnyShapeStyle {
        if ms < 400 {
            return AnyShapeStyle(AetherReadableTint(color: .green))
        }
        if ms <= 1_200 {
            return AnyShapeStyle(AetherReadableTint(color: .orange))
        }
        return AnyShapeStyle(AetherReadableTint(color: .red))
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

/// Official-colored geometric vector brand marks for each egress availability
/// service (ChatGPT, Claude, Gemini, GitHub Copilot, Netflix, Disney+, YouTube,
/// TikTok), using calibrated Light/Dark tokens from `AetherVisual.EgressBrand`.
private struct EgressServiceBrandIcon: View {
    @Environment(\.colorScheme) private var colorScheme
    let service: EgressServiceKind
    var isDimmed: Bool = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
        ZStack {
            shape.fill(tileBackground)
            glyph
                .opacity(isDimmed ? 0.42 : 1.0)
        }
        .frame(width: AetherVisual.iconTileSize, height: AetherVisual.iconTileSize)
        .accessibilityHidden(true)
    }

    private var tileBackground: Color {
        if isDimmed {
            return AetherVisual.subtleFill
        }
        switch service {
        case .chatGPT:
            return AetherVisual.EgressBrand.chatGPTWash(colorScheme)
        case .claude:
            return AetherVisual.EgressBrand.claudeWash(colorScheme)
        case .gemini:
            return AetherVisual.EgressBrand.geminiWash(colorScheme)
        case .githubCopilot:
            return AetherVisual.EgressBrand.copilotWash(colorScheme)
        case .netflix:
            return AetherVisual.EgressBrand.netflixWash(colorScheme)
        case .disneyPlus:
            return AetherVisual.EgressBrand.disneyWash(colorScheme)
        case .youtube:
            return AetherVisual.EgressBrand.youtubeWash(colorScheme)
        case .tiktok:
            return AetherVisual.EgressBrand.tiktokWash(colorScheme)
        }
    }

    @ViewBuilder
    private var glyph: some View {
        switch service {
        case .chatGPT:
            // Official OpenAI 6-lobe interwoven hexagonal blossom in #10A37F
            Canvas { context, size in
                let tint = AetherVisual.EgressBrand.chatGPTPrimary(colorScheme)
                let c = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let unit = min(size.width, size.height)
                let strokeW = unit * 0.068
                let lobeW = unit * 0.255
                let lobeH = unit * 0.345
                let offsetY = -unit * 0.145
                for i in 0..<6 {
                    let angle = CGFloat(i) * (.pi / 3.0)
                    var ctx = context
                    ctx.translateBy(x: c.x, y: c.y)
                    ctx.rotate(by: .radians(angle))
                    let lobeRect = CGRect(
                        x: -lobeW * 0.5,
                        y: offsetY - lobeH * 0.5,
                        width: lobeW,
                        height: lobeH
                    )
                    ctx.stroke(
                        Path(roundedRect: lobeRect, cornerRadius: lobeW * 0.5),
                        with: .color(tint),
                        style: StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round)
                    )
                }
            }
        case .claude:
            // Official Anthropic Claude 12-ray warm terracotta sunburst (#D97757)
            Canvas { context, size in
                let tint = AetherVisual.EgressBrand.claudePrimary(colorScheme)
                let c = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let unit = min(size.width, size.height)
                let inner = unit * 0.055
                let outerLong = unit * 0.345
                let outerShort = unit * 0.265
                for i in 0..<12 {
                    let angle = CGFloat(i) * (.pi / 6.0) - .pi / 12.0
                    let outer = i.isMultiple(of: 2) ? outerLong : outerShort
                    var ray = Path()
                    ray.move(to: CGPoint(x: c.x + cos(angle) * inner, y: c.y + sin(angle) * inner))
                    ray.addLine(to: CGPoint(x: c.x + cos(angle) * outer, y: c.y + sin(angle) * outer))
                    context.stroke(
                        ray,
                        with: .color(tint),
                        style: StrokeStyle(
                            lineWidth: i.isMultiple(of: 2) ? unit * 0.072 : unit * 0.056,
                            lineCap: .round
                        )
                    )
                }
            }
        case .gemini:
            // Official Google Gemini 4-point concave star with Blue → Violet → Coral gradient
            Canvas { context, size in
                let c = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let r = min(size.width, size.height) * 0.35
                var star = Path()
                star.move(to: CGPoint(x: c.x, y: c.y - r))
                star.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: c)
                star.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: c)
                star.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: c)
                star.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: c)
                star.closeSubpath()
                let gradient = Gradient(colors: AetherVisual.EgressBrand.geminiGradientColors(colorScheme))
                context.fill(
                    star,
                    with: .linearGradient(
                        gradient,
                        startPoint: CGPoint(x: c.x - r * 0.85, y: c.y - r * 0.7),
                        endPoint: CGPoint(x: c.x + r * 0.85, y: c.y + r * 0.75)
                    )
                )
            }
        case .githubCopilot:
            // Official GitHub Copilot helmet dome + violet side pods + goggle visor + blue eyes
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let frame = AetherVisual.EgressBrand.copilotFrame(colorScheme)
                let accent = AetherVisual.EgressBrand.copilotAccent(colorScheme)
                let eyeColor = AetherVisual.EgressBrand.copilotEye(colorScheme)

                // Top helmet crown arch
                var crown = Path()
                crown.move(to: CGPoint(x: w * 0.28, y: h * 0.34))
                crown.addQuadCurve(
                    to: CGPoint(x: w * 0.72, y: h * 0.34),
                    control: CGPoint(x: w * 0.50, y: h * 0.16)
                )
                context.stroke(crown, with: .color(accent), style: StrokeStyle(lineWidth: 1.35, lineCap: .round))

                // Side headset ear pods
                let leftEar = CGRect(x: w * 0.13, y: h * 0.41, width: w * 0.08, height: h * 0.22)
                let rightEar = CGRect(x: w * 0.79, y: h * 0.41, width: w * 0.08, height: h * 0.22)
                context.fill(Path(roundedRect: leftEar, cornerRadius: AetherVisual.instrumentBarRadius), with: .color(accent))
                context.fill(Path(roundedRect: rightEar, cornerRadius: AetherVisual.instrumentBarRadius), with: .color(accent))

                // Main goggle visor
                let visor = CGRect(x: w * 0.21, y: h * 0.33, width: w * 0.58, height: h * 0.39)
                context.stroke(
                    Path(roundedRect: visor, cornerRadius: h * 0.16),
                    with: .color(frame),
                    lineWidth: 1.4
                )

                // Signature dual Copilot eyes
                let eyeW = w * 0.095
                let eyeH = h * 0.175
                let leftEye = CGRect(x: w * 0.38 - eyeW * 0.5, y: h * 0.525 - eyeH * 0.5, width: eyeW, height: eyeH)
                let rightEye = CGRect(x: w * 0.62 - eyeW * 0.5, y: h * 0.525 - eyeH * 0.5, width: eyeW, height: eyeH)
                context.fill(Path(roundedRect: leftEye, cornerRadius: AetherVisual.instrumentBarRadius), with: .color(eyeColor))
                context.fill(Path(roundedRect: rightEye, cornerRadius: AetherVisual.instrumentBarRadius), with: .color(eyeColor))
            }
        case .netflix:
            // Official two-tone Netflix crimson ribbon N (#B20710 stems + #E50914 diagonal ribbon)
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let stemColor = AetherVisual.EgressBrand.netflixStem(colorScheme)
                let ribbonColor = AetherVisual.EgressBrand.netflixRibbon(colorScheme)

                let leftX = w * 0.26
                let rightX = w * 0.60
                let barW = w * 0.14
                let topY = h * 0.20
                let botY = h * 0.80

                let leftStem = Path(CGRect(x: leftX, y: topY, width: barW, height: botY - topY))
                let rightStem = Path(CGRect(x: rightX, y: topY, width: barW, height: botY - topY))
                context.fill(leftStem, with: .color(stemColor))
                context.fill(rightStem, with: .color(stemColor))

                var ribbon = Path()
                ribbon.move(to: CGPoint(x: leftX, y: topY))
                ribbon.addLine(to: CGPoint(x: leftX + barW, y: topY))
                ribbon.addLine(to: CGPoint(x: rightX + barW, y: botY))
                ribbon.addLine(to: CGPoint(x: rightX, y: botY))
                ribbon.closeSubpath()
                context.fill(ribbon, with: .color(ribbonColor))
            }
        case .disneyPlus:
            // Official Disney+ sweeping Royal-Blue → Aqua arc + crisp + mark
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let colors = AetherVisual.EgressBrand.disneyGradientColors(colorScheme)
                let shading = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: colors),
                    startPoint: CGPoint(x: w * 0.16, y: h * 0.56),
                    endPoint: CGPoint(x: w * 0.84, y: h * 0.34)
                )

                var arc = Path()
                arc.move(to: CGPoint(x: w * 0.16, y: h * 0.58))
                arc.addQuadCurve(
                    to: CGPoint(x: w * 0.80, y: h * 0.42),
                    control: CGPoint(x: w * 0.46, y: h * 0.14)
                )
                context.stroke(arc, with: shading, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))

                var plus = Path()
                let px = w * 0.65
                let py = h * 0.65
                let arm = w * 0.125
                plus.move(to: CGPoint(x: px - arm, y: py))
                plus.addLine(to: CGPoint(x: px + arm, y: py))
                plus.move(to: CGPoint(x: px, y: py - arm))
                plus.addLine(to: CGPoint(x: px, y: py + arm))
                context.stroke(plus, with: shading, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
            }
        case .youtube:
            // Official solid YouTube Red (#FF0000) rounded badge + crisp white play triangle
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let box = CGRect(x: w * 0.14, y: h * 0.25, width: w * 0.72, height: h * 0.50)
                context.fill(
                    Path(roundedRect: box, cornerRadius: h * 0.15),
                    with: .color(AetherVisual.EgressBrand.youtubeRed(colorScheme))
                )
                var tri = Path()
                tri.move(to: CGPoint(x: w * 0.43, y: h * 0.38))
                tri.addLine(to: CGPoint(x: w * 0.63, y: h * 0.50))
                tri.addLine(to: CGPoint(x: w * 0.43, y: h * 0.62))
                tri.closeSubpath()
                context.fill(tri, with: .color(AetherVisual.EgressBrand.youtubePlayTriangle()))
            }
        case .tiktok:
            // Official 3-layer RGB chromatic TikTok musical note (#25F4EE + #FE2C55 + core)
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let shift = min(w, h) * 0.036

                func drawNote(in ctx: GraphicsContext, offsetX: CGFloat, offsetY: CGFloat, color: Color) {
                    var shifted = ctx
                    shifted.translateBy(x: offsetX, y: offsetY)

                    // Vertical stem + top-right sweeping flag
                    var stem = Path()
                    stem.move(to: CGPoint(x: w * 0.55, y: h * 0.23))
                    stem.addLine(to: CGPoint(x: w * 0.55, y: h * 0.64))
                    stem.addArc(
                        center: CGPoint(x: w * 0.43, y: h * 0.64),
                        radius: w * 0.12,
                        startAngle: .degrees(0),
                        endAngle: .degrees(260),
                        clockwise: false
                    )
                    shifted.stroke(stem, with: .color(color), style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))

                    var flag = Path()
                    flag.move(to: CGPoint(x: w * 0.55, y: h * 0.24))
                    flag.addQuadCurve(
                        to: CGPoint(x: w * 0.73, y: h * 0.36),
                        control: CGPoint(x: w * 0.59, y: h * 0.35)
                    )
                    shifted.stroke(flag, with: .color(color), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                }

                drawNote(in: context, offsetX: -shift, offsetY: -shift * 0.85, color: AetherVisual.EgressBrand.tiktokCyan())
                drawNote(in: context, offsetX: shift, offsetY: shift * 0.85, color: AetherVisual.EgressBrand.tiktokMagenta())
                drawNote(in: context, offsetX: 0, offsetY: 0, color: AetherVisual.EgressBrand.tiktokCore(colorScheme))
            }
        }
    }
}
