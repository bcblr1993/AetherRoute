import AetherRouteKit
import SwiftUI

struct ProfileSwitcherMenu: View {
    enum Style {
        case toolbarPill
        case overviewRow
        case menuBarRow
    }

    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: Style
    var opensMainWindowOnManage = false
    let accessibilityIdentifier: String

    @State private var isExpanded = false
    @State private var hoveredProfileID: UUID?

    var body: some View {
        switch style {
        case .toolbarPill:
            toolbarPillBody
        case .overviewRow:
            overviewRowBody
        case .menuBarRow:
            menuBarRowBody
        }
    }

    private var toolbarPillBody: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous)
        return Button {
            isExpanded.toggle()
        } label: {
            HStack(spacing: AetherVisual.sCompact) {
                activeIndicatorContent(font: .callout.weight(.medium))
                chevronUpDownIndicator
            }
            .padding(.horizontal, AetherVisual.sRow)
            .frame(maxWidth: AetherVisual.searchFieldWidth, minHeight: AetherVisual.controlHeightCompact, alignment: .leading)
            .background(
                isExpanded ? AetherVisual.instrumentChipSelected : AetherVisual.instrumentChipTrack,
                in: shape
            )
            .overlay {
                shape.strokeBorder(
                    isExpanded ? AetherVisual.instrumentChipSelectedStroke : AetherVisual.subtleHairlineStroke,
                    lineWidth: 0.5
                )
            }
            .contentShape(shape)
        }
        .buttonStyle(.aetherLiquidChip)
        .fixedSize()
        .help(Text(verbatim: activeHelpText))
        .accessibilityLabel(AppLocalization.string("Profile"))
        .accessibilityValue(Text(verbatim: activeProfileTitle))
        .accessibilityIdentifier(accessibilityIdentifier)
        .popover(isPresented: $isExpanded, arrowEdge: .bottom) {
            toolbarPopoverContent
                .environmentObject(tunnel)
        }
        .onChange(of: tunnel.activeProfileID) { _, _ in
            collapseDrawer()
        }
        .onDisappear {
            isExpanded = false
            hoveredProfileID = nil
        }
    }

    private var toolbarPopoverContent: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            HStack(spacing: AetherVisual.s2) {
                Text(AppLocalization.string("Switch Profile"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AetherVisual.secondaryText)
                if !tunnel.profiles.isEmpty {
                    AetherCountBadge(count: tunnel.profiles.count)
                }
                Spacer(minLength: AetherVisual.s2)
            }
            .padding(.horizontal, AetherVisual.s3)
            .padding(.top, AetherVisual.s2)

            inlineProfileDrawer(isCompact: false)
        }
        .padding(.vertical, AetherVisual.s1)
        .frame(width: AetherVisual.toolbarPopoverWidth)
        .background(AetherVisual.popoverSlateBackground)
    }

    private var overviewRowBody: some View {
        Button {
            isExpanded.toggle()
        } label: {
            OverviewRow(
                symbol: "doc.text.fill",
                tint: AppSection.profiles.tileColor,
                title: AppLocalization.string("Profile")
            ) {
                HStack(spacing: AetherVisual.s2) {
                    activeValueLabel(font: .body, highlightsSelection: isExpanded)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isExpanded ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.tertiaryText))
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.aetherInteractiveRow(isActive: isExpanded))
        .help(Text(verbatim: activeHelpText))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(AppLocalization.string("Profile"))
        .accessibilityValue(Text(verbatim: activeProfileTitle))
        .accessibilityIdentifier(accessibilityIdentifier)
        .popover(isPresented: $isExpanded, arrowEdge: .bottom) {
            overviewPopoverContent
                .environmentObject(tunnel)
        }
        .onChange(of: tunnel.activeProfileID) { _, _ in
            collapseDrawer()
        }
        .onDisappear {
            isExpanded = false
            hoveredProfileID = nil
        }
    }

    private var overviewPopoverContent: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            HStack(spacing: AetherVisual.s2) {
                Text(AppLocalization.string("Switch Profile"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AetherVisual.secondaryText)
                Spacer(minLength: AetherVisual.s2)
            }
            .padding(.horizontal, AetherVisual.s3)
            .padding(.top, AetherVisual.s2)

            inlineProfileDrawer(isCompact: false)
        }
        .padding(.vertical, AetherVisual.s1)
        .frame(width: AetherVisual.overviewPopoverWidth)
        .background(AetherVisual.popoverSlateBackground)
    }

    private var menuBarRowBody: some View {
        VStack(spacing: 0) {
            Button {
                toggleDrawer()
            } label: {
                HStack(spacing: AetherVisual.s2) {
                    AetherSubtleRowIcon(
                        symbol: "doc.text.fill",
                        color: AppSection.profiles.tileColor,
                        size: AetherVisual.rowTileSize
                    )
                    Text(AppLocalization.string("Profile"))
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .fixedSize()
                    Spacer(minLength: AetherVisual.s2)
                    activeValueLabel(font: .callout.weight(.medium))
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isExpanded ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.tertiaryText))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .animation(
                            AetherVisual.animation(AetherVisual.disclosure, reduceMotion: reduceMotion),
                            value: isExpanded
                        )
                        .frame(width: AetherVisual.s3)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: AetherVisual.listRowHeight)
                .padding(.horizontal, AetherVisual.s1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.aetherInteractiveRow(isActive: isExpanded))
            .help(Text(verbatim: activeHelpText))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(AppLocalization.string("Profile"))
            .accessibilityValue(Text(verbatim: activeProfileTitle))
            .accessibilityIdentifier(accessibilityIdentifier)

            if isExpanded {
                AetherInstrumentHairline(leadingInset: AetherVisual.rowTileSize + AetherVisual.s2)
                inlineProfileDrawer(isCompact: true)
                    .transition(.opacity)
            }
        }
        .onChange(of: tunnel.activeProfileID) { _, _ in
            collapseDrawer()
        }
        .onDisappear {
            isExpanded = false
            hoveredProfileID = nil
        }
    }

    @ViewBuilder
    private func inlineProfileDrawer(isCompact: Bool) -> some View {
        let items = displayItems
        let horizontalInset = isCompact ? AetherVisual.s3 : AetherVisual.s2
        let listMaxHeight = isCompact ? AetherVisual.emptyStateMinHeight : AetherVisual.sheetFormMinHeight

        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            if !items.isEmpty {
                Group {
                    if items.count > 5 {
                        ScrollView {
                            drawerRows(items: items, isCompact: isCompact)
                        }
                        .frame(maxHeight: listMaxHeight)
                    } else {
                        drawerRows(items: items, isCompact: isCompact)
                    }
                }
                Divider()
                    .padding(.horizontal, horizontalInset)
            }

            HStack(spacing: AetherVisual.s2) {
                Button {
                    collapseDrawer()
                    openManageProfiles()
                } label: {
                    HStack(spacing: AetherVisual.s2) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AetherVisual.secondaryText)
                            .frame(width: AetherVisual.iconTileSize, height: AetherVisual.iconTileSize)
                            .accessibilityHidden(true)
                        Text(AppLocalization.string("Manage Profiles…"))
                            .font(isCompact ? .callout : .body)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, AetherVisual.s2)
                    .padding(.vertical, AetherVisual.sCompact)
                    .contentShape(RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
                }
                .buttonStyle(.aetherPressable)
                .accessibilityIdentifier("\(accessibilityIdentifier)-manage-profiles")

                Spacer(minLength: AetherVisual.s2)

                if tunnel.profiles.contains(where: { $0.profile.subscription != nil }) {
                    Button {
                        tunnel.clearProfileMessage()
                        Task { await tunnel.refreshAllSubscriptions() }
                    } label: {
                        AetherProgressButtonLabel(
                            AppLocalization.string("Update All"),
                            systemImage: "arrow.triangle.2.circlepath",
                            isWorking: tunnel.isRefreshingSubscription
                        )
                        .font(isCompact ? .caption.weight(.medium) : .callout.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .padding(.horizontal, AetherVisual.s2)
                        .padding(.vertical, AetherVisual.sCompact)
                        .contentShape(RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
                    }
                    .buttonStyle(.aetherPressable)
                    .fixedSize()
                    .disabled(!tunnel.canRefreshAnySubscription || tunnel.isRefreshingSubscription)
                    .help(AppLocalization.string("Check all subscriptions for updates"))
                    .accessibilityIdentifier("\(accessibilityIdentifier)-refresh-subscriptions")
                }
            }
            .padding(.horizontal, isCompact ? AetherVisual.s1 : AetherVisual.s2)
        }
        .padding(.vertical, isCompact ? AetherVisual.s2 : AetherVisual.s1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(accessibilityIdentifier)-drawer")
    }

    private func drawerRows(items: [ProfileSwitcherItem], isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
            ForEach(items) { item in
                drawerItemRow(item, isCompact: isCompact)
            }
        }
        .padding(.horizontal, isCompact ? AetherVisual.s1 : AetherVisual.s2)
    }

    private func drawerItemRow(_ item: ProfileSwitcherItem, isCompact: Bool) -> some View {
        let tint = sourceTint(for: item.sourceKind)
        let isHovered = hoveredProfileID == item.id
        let isActivatingThis = tunnel.activatingProfileID == item.id
        let isDisabled = !item.isSelected && (!tunnel.canActivateProfile || tunnel.activatingProfileID != nil)
        let subtitle = enrichedSubtitle(for: item)

        return Button {
            collapseDrawer()
            guard !item.isSelected else { return }
            Task { await tunnel.activateProfile(id: item.id) }
        } label: {
            HStack(spacing: AetherVisual.s2) {
                AetherSubtleRowIcon(
                    symbol: sourceSymbol(for: item.sourceKind),
                    color: tint,
                    size: AetherVisual.rowTileSize
                )

                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: item.title)
                        .font(
                            isCompact
                                ? .callout.weight(item.isSelected ? .semibold : .regular)
                                : .body.weight(item.isSelected ? .semibold : .regular)
                        )
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let subtitle, !subtitle.isEmpty {
                        Text(verbatim: subtitle)
                            .font(.caption2)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: AetherVisual.s2)

                if isActivatingThis {
                    AetherMiniSpinner(pausesWhenInactive: style != .menuBarRow)
                } else if item.isSelected {
                    Circle()
                        .fill(AetherVisual.liquidConnectedGreen)
                        .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, AetherVisual.s2)
            .padding(.vertical, AetherVisual.sCompact)
            .background(
                rowBackground(isSelected: item.isSelected, isHovered: isHovered),
                in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { hovering in
            if hovering {
                hoveredProfileID = item.id
            } else if hoveredProfileID == item.id {
                hoveredProfileID = nil
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(item.isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("\(accessibilityIdentifier)-profile-\(item.id.uuidString)")
    }

    @ViewBuilder
    private func activeValueLabel(font: Font, highlightsSelection: Bool = false) -> some View {
        if tunnel.activatingProfileID != nil {
            HStack(spacing: AetherVisual.s1) {
                AetherMiniSpinner(pausesWhenInactive: style != .menuBarRow)
                Text(AppLocalization.string("Switching…"))
                    .font(font)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
            }
        } else {
            Text(verbatim: activeProfileTitle)
                .font(font)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    @ViewBuilder
    private func activeIndicatorContent(font: Font) -> some View {
        if tunnel.activatingProfileID != nil {
            AetherMiniSpinner(pausesWhenInactive: style != .menuBarRow)
            Text(AppLocalization.string("Switching…"))
                .font(font)
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
        } else {
            Image(systemName: "doc.text")
                .font(.caption.weight(.medium))
                .foregroundStyle(AetherVisual.secondaryText)
                .accessibilityHidden(true)
            Text(verbatim: activeProfileTitle)
                .font(font)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private var chevronUpDownIndicator: some View {
        Image(systemName: "chevron.up.chevron.down")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(AetherVisual.tertiaryText)
            .accessibilityHidden(true)
    }

    private func enrichedSubtitle(for item: ProfileSwitcherItem) -> String? {
        var parts: [String] = []
        if let base = item.subtitle, !base.isEmpty {
            parts.append(base)
        }
        if let managed = tunnel.profiles.first(where: { $0.id == item.id }),
           let usage = managed.profile.subscription?.usage {
            let alert = SubscriptionUsageAlert.evaluate(usage, now: .now)
            switch alert {
            case .expired:
                parts.append(AppLocalization.string("Expired"))
            case .exhausted:
                parts.append(AppLocalization.string("Traffic used up"))
            default:
                if let remaining = usage.remainingBytes {
                    let formatted = Int64(clamping: remaining).formatted(
                        .byteCount(style: .binary).locale(AppLocalization.currentLocale)
                    )
                    parts.append(AppLocalization.format("%@ left", formatted))
                } else if let expiresAt = usage.expiresAt {
                    parts.append(
                        AppLocalization.format(
                            "Expires %@",
                            AppLocalization.date(expiresAt, date: .abbreviated, time: .omitted)
                        )
                    )
                }
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var displayItems: [ProfileSwitcherItem] {
        ProfileSwitcherFormatting.displayItems(
            for: tunnel.profiles,
            activeProfileID: tunnel.activeProfileID,
            activeProxyCount: tunnel.activeProfileSummary?.proxyCount,
            labels: ProfileSwitcherFormattingLabels(
                httpsSubscription: AppLocalization.string("HTTPS subscription"),
                manualNodes: AppLocalization.string("Manual nodes"),
                localProfile: AppLocalization.string("Local profile"),
                nodeCount: { AppLocalization.format("%lld nodes", Int64($0)) },
                shortDate: { AppLocalization.date($0, date: .abbreviated, time: .shortened) }
            )
        )
    }

    private func toggleDrawer() {
        if style == .menuBarRow {
            withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                isExpanded.toggle()
            }
        } else {
            isExpanded.toggle()
        }
    }

    private func collapseDrawer() {
        if style == .menuBarRow {
            withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                isExpanded = false
            }
        } else {
            isExpanded = false
        }
    }

    private func openManageProfiles() {
        if opensMainWindowOnManage {
            AppWindowManager.shared.showMainWindow()
        }
        NotificationCenter.default.post(
            name: .aetherRouteNavigateToSection,
            object: AppSection.profiles.rawValue
        )
    }

    private func rowBackground(isSelected: Bool, isHovered: Bool) -> Color {
        if isSelected {
            return AetherVisual.selectionFill
        }
        if isHovered {
            return AetherVisual.hoverFill
        }
        return Color.clear
    }

    private func sourceSymbol(for kind: ProfileSwitcherSourceKind) -> String {
        switch kind {
        case .subscription: return "link"
        case .manualNodes: return "point.3.connected.trianglepath.dotted"
        case .local: return "doc.text.fill"
        }
    }

    private func sourceTint(for kind: ProfileSwitcherSourceKind) -> Color {
        switch kind {
        case .subscription: return AetherVisual.subscriptionTint
        case .manualNodes: return AetherVisual.manualNodesTint
        case .local: return AetherVisual.localProfileTint
        }
    }

    private var activeProfileTitle: String {
        if let active = tunnel.activeProfile {
            return active.name
        }
        return tunnel.profiles.isEmpty
            ? AppLocalization.string("No Profile")
            : AppLocalization.string("Select Profile")
    }

    private var activeHelpText: String {
        if tunnel.activatingProfileID != nil {
            return AppLocalization.string("Switching…")
        }
        return activeProfileTitle
    }

    private var activeProfileSymbol: String {
        guard let active = tunnel.activeProfile else {
            return "doc.text.fill"
        }
        if active.subscription != nil {
            return "link"
        }
        if active.nativeNodes != nil {
            return "point.3.connected.trianglepath.dotted"
        }
        return "doc.text.fill"
    }

    private var activeProfileTint: Color {
        guard let active = tunnel.activeProfile else {
            return AppSection.profiles.tileColor
        }
        if active.subscription != nil {
            return AetherVisual.subscriptionTint
        }
        if active.nativeNodes != nil {
            return AetherVisual.manualNodesTint
        }
        return AetherVisual.localProfileTint
    }
}
