import AetherRouteKit
import SwiftUI

/// Choosing a node and testing latency, nothing else: the groups beside the
/// nodes of the chosen one. Inventory and provider details for
/// troubleshooting live in Settings › Privacy & Diagnostics.
///
/// The page itself does not scroll (2.10): the group column and the node
/// list scroll on their own, so the group's header, search, sort and
/// latency test stay in view however long a subscription is.
private enum ProxiesOverrideSheet: Identifiable {
    case newGroup(defaultParent: String?)
    case chainedProxy(defaultParent: String?)
    case regionGroups(defaultParent: String?)
    case hiddenNodes
    case editCustomGroup(CustomProxyGroup)
    case editChainedProxy(ChainedProxyOverride)
    case qrShare(title: String, payload: String, subtitle: String?)
    case batchCreateGroup(members: [String], defaultParent: String?)

    var id: String {
        switch self {
        case .newGroup: "new-group"
        case .chainedProxy: "chained-proxy"
        case .regionGroups: "region-groups"
        case .hiddenNodes: "hidden-nodes"
        case let .editCustomGroup(group): "edit-custom-group-\(group.id)"
        case let .editChainedProxy(chain): "edit-chained-proxy-\(chain.id)"
        case let .qrShare(title, payload, _): "qr-share-\(title)-\(payload.hashValue)"
        case .batchCreateGroup: "batch-create-group"
        }
    }
}

struct ProxiesView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// By name rather than summary id: the synthetic GLOBAL group shown in
    /// global mode is not part of the profile summary.
    @State private var selectedGroupName: String?
    @State private var activeOverrideSheet: ProxiesOverrideSheet?
    /// Kept here rather than in the group card so switching groups keeps
    /// the search, the sort and the filter.
    @State private var sort: ProxyNodeSort = .default
    @State private var searchText = ""
    @State private var hidesTimedOutNodes = false
    @State private var filtersAIAvailableOnly = false
    @State private var isBatchSelectionMode = false
    @State private var selectedNodeNames: Set<String> = []
    @State private var pageWidth: CGFloat? = nil
    @State private var cachedSummary: ProfileConfigurationSummary? = nil
    @State private var cachedInventory: ProxyInventoryIndex = .empty
    @AppStorage("aetherroute.proxies.layoutStyle") private var layoutStyle = "grid"
    @AppStorage("aetherroute.proxies.showsSubscriptionNotices") private var showsSubscriptionNotices = false

    private var usesGridLayoutBinding: Binding<Bool> {
        Binding(
            get: { layoutStyle != "list" },
            set: { layoutStyle = $0 ? "grid" : "list" }
        )
    }

    var body: some View {
        Group {
            if tunnel.activeProfile != nil,
               let summary = tunnel.activeProfileSummary {
                content(summary: summary)
            } else if tunnel.activeProfile != nil {
                ScrollView {
                    VStack(alignment: .leading, spacing: AetherVisual.sectionSpacing) {
                        AetherPageHeader(.proxies) {
                            if !tunnel.profiles.isEmpty {
                                ProfileSwitcherMenu(
                                    style: .toolbarPill,
                                    accessibilityIdentifier: "proxies-profile-switcher"
                                )
                            }
                        }
                        VStack(spacing: AetherVisual.s3) {
                            ProgressView()
                                .controlSize(.regular)
                            Text(AppLocalization.string("Loading profile…"))
                                .font(.callout)
                                .foregroundStyle(AetherVisual.secondaryText)
                        }
                        .frame(maxWidth: .infinity, minHeight: AetherVisual.emptyStateMinHeight)
                        .aetherPanel()
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("proxies-loading-profile")
                    }
                    .aetherPageContent(.wide)
                }
                .scrollIndicators(.hidden)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: AetherVisual.sectionSpacing) {
                        AetherPageHeader(.proxies) {
                            if !tunnel.profiles.isEmpty {
                                ProfileSwitcherMenu(
                                    style: .toolbarPill,
                                    accessibilityIdentifier: "proxies-profile-switcher"
                                )
                            }
                        }
                        ContentUnavailableView {
                            Label(
                                AppLocalization.string("No proxies yet"),
                                systemImage: "point.3.connected.trianglepath.dotted"
                            )
                        } description: {
                            Text(AppLocalization.string("Import a validated profile to inspect its endpoints and proxy groups."))
                        } actions: {
                            Button(AppLocalization.string("Go to Profiles")) {
                                NotificationCenter.default.post(
                                    name: .aetherRouteNavigateToSection,
                                    object: AppSection.profiles.rawValue
                                )
                            }
                            .aetherButton(prominent: true)
                            .accessibilityIdentifier("proxies-go-to-profiles")
                        }
                        .frame(maxWidth: .infinity, minHeight: AetherVisual.emptyStateMinHeight)
                        .aetherPanel()
                    }
                    .aetherPageContent(.wide)
                }
                .scrollIndicators(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("proxies-page")
        .onChange(of: tunnel.activeProfileID) { _, _ in
            activeOverrideSheet = nil
            selectedGroupName = nil
            searchText = ""
            filtersAIAvailableOnly = false
            hidesTimedOutNodes = false
            isBatchSelectionMode = false
            selectedNodeNames.removeAll()
            sort = .default
            cachedSummary = nil
            cachedInventory = .empty
        }
        .onChange(of: tunnel.effectiveRoutingMode) { _, mode in
            if mode == .global, let global = tunnel.globalProxyGroup {
                selectedGroupName = global.name
            } else if mode != .global, selectedGroupName == "GLOBAL" {
                selectedGroupName = nil
            }
        }
        .sheet(item: $activeOverrideSheet) { sheet in
            switch sheet {
            case let .newGroup(defaultParent):
                CustomProxyGroupSheet(defaultParent: defaultParent) { savedName in
                    if let savedName {
                        selectedGroupName = savedName
                    }
                }
            case let .chainedProxy(defaultParent):
                ChainedProxySheet(defaultParent: defaultParent)
            case let .regionGroups(defaultParent):
                RegionGroupsSheet(defaultParent: defaultParent)
            case .hiddenNodes:
                HiddenNodesSheet()
            case let .editCustomGroup(group):
                CustomProxyGroupSheet(initial: group) { savedName in
                    selectedGroupName = savedName
                }
            case let .editChainedProxy(chain):
                ChainedProxySheet(initial: chain)
            case let .qrShare(title, payload, subtitle):
                QRCodeShareSheet(title: title, payload: payload, subtitle: subtitle)
            case let .batchCreateGroup(members, defaultParent):
                BatchCreateCustomGroupSheet(
                    members: members,
                    defaultParent: defaultParent
                ) { savedName in
                    isBatchSelectionMode = false
                    selectedNodeNames.removeAll()
                    if let savedName {
                        selectedGroupName = savedName
                    }
                }
            }
        }
#if DEBUG
        .task {
            // Isolated screenshot review only: open one sheet on launch.
            let defaultParent = tunnel.activeProfileSummary.flatMap { catchAllGroup(in: $0) }
            switch ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_SHEET"] {
            case "new-group": activeOverrideSheet = .newGroup(defaultParent: defaultParent)
            case "region-groups": activeOverrideSheet = .regionGroups(defaultParent: defaultParent)
            case "hidden-nodes": activeOverrideSheet = .hiddenNodes
            case "chained-proxy": activeOverrideSheet = .chainedProxy(defaultParent: defaultParent)
            default: break
            }
        }
#endif
    }

    private func content(summary: ProfileConfigurationSummary) -> some View {
        let measuredWidth = pageWidth ?? 700
        return groupsAndCard(
            summary: summary,
            pageWidth: measuredWidth
        )
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            guard newWidth > 0 else { return }
            if let existing = pageWidth {
                if Self.gridColumnCount(for: existing) != Self.gridColumnCount(for: newWidth) {
                    withAnimation(AetherVisual.animation(AetherVisual.panelSpring, reduceMotion: reduceMotion)) {
                        pageWidth = newWidth
                    }
                } else if abs(existing - newWidth) >= 2 {
                    pageWidth = newWidth
                }
            } else {
                pageWidth = newWidth
            }
        }
        .onAppear {
            refreshInventoryIfNeeded(for: summary)
        }
        .onChange(of: summary) { _, updated in
            refreshInventoryIfNeeded(for: updated)
        }
    }

    private func refreshInventoryIfNeeded(for summary: ProfileConfigurationSummary) {
        guard cachedSummary != summary else { return }
        cachedSummary = summary
        cachedInventory = ProxyInventoryIndex.build(from: summary)
    }

    private func groupsAndCard(
        summary: ProfileConfigurationSummary,
        pageWidth: CGFloat
    ) -> some View {
        let groups = displayedGroups(summary: summary)
        let columns = Self.gridColumnCount(for: pageWidth)
        return VStack(alignment: .leading, spacing: AetherVisual.sectionSpacing) {
            AetherPageHeader(.proxies) {
                if !tunnel.profiles.isEmpty {
                    ProfileSwitcherMenu(
                        style: .toolbarPill,
                        accessibilityIdentifier: "proxies-profile-switcher"
                    )
                }
                overrideActions(in: summary)
            }
            ProfileCompatibilityNotice(report: summary.compatibility)
            if let notice = summary.subscriptionNotice {
                ProxySubscriptionNoticeBar(notice: notice)
            }
            routingModeBanner

            if !groups.isEmpty {
                VStack(alignment: .leading, spacing: AetherVisual.s3) {
                    proxyGroupStrip(groups: groups, summary: summary)

                    activeGroupView(
                        summary: summary,
                        groups: groups,
                        gridColumnCount: columns
                    )
                    .frame(maxHeight: .infinity, alignment: .top)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                HStack(spacing: AetherVisual.s2) {
                    Spacer(minLength: 0)
                    newGroupButton(in: summary)
                }
            }

            if summary.proxyCount == 0,
               summary.proxyGroupCount == 0,
               summary.proxyProviderCount == 0 {
                FeatureEmptyState(
                    symbol: "point.3.connected.trianglepath.dotted",
                    title: AppLocalization.string("No proxy definitions"),
                    detail: AppLocalization.string("The active profile passed import checks but does not expose inline endpoints, groups, or providers.")
                )
                Spacer(minLength: 0)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // Not in the shared page glass container: on macOS 27 it kept the
        // click areas of glass panels that had moved or gone (layout
        // switches, a new group card), and those swallowed clicks on the
        // groups, so often only one group could be chosen.
        .aetherPageContent(.full, sharesGlassContainer: false)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppLocalization.string("Proxy configuration"))
        .accessibilityIdentifier("proxies-page-content")
    }

    @ViewBuilder
    private var routingModeBanner: some View {
        switch tunnel.effectiveRoutingMode {
        case .direct:
            Label {
                Text(AppLocalization.string("Direct mode is active. All traffic connects directly without using proxy groups."))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "arrow.forward.circle")
                    .foregroundStyle(AetherReadableTint(color: .orange))
            }
            .font(.callout)
            .foregroundStyle(AetherVisual.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AetherVisual.s3)
            .padding(.vertical, AetherVisual.s2)
            .background(AetherVisual.tintFill(.orange), in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("proxies-direct-mode-banner")
        case .global:
            Label {
                Text(AppLocalization.string("Global mode is active. All traffic routes through the GLOBAL exit group."))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "globe")
                    .foregroundStyle(Color.accentColor)
            }
            .font(.callout)
            .foregroundStyle(AetherVisual.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AetherVisual.s3)
            .padding(.vertical, AetherVisual.s2)
            .background(AetherVisual.subtleFill, in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("proxies-global-mode-banner")
        case .rule:
            EmptyView()
        }
    }

    /// The profile's groups, with GLOBAL first while global mode routes
    /// every connection through it.
    private func displayedGroups(summary: ProfileConfigurationSummary) -> [ProxyGroupConfigurationSummary] {
        guard tunnel.effectiveRoutingMode == .global,
              let global = tunnel.globalProxyGroup else {
            return summary.proxyGroups
        }
        return [global] + summary.proxyGroups.filter { $0.name != global.name }
    }

    private func catchAllGroup(in summary: ProfileConfigurationSummary) -> String? {
        let excludedParentGroups = Set(tunnel.activeProfileOverrides.groups.map(\.name))
            .union(tunnel.standaloneChainedProxyGroupName.map { [$0] } ?? [])
        return ProfileOverrideSuggestions.defaultParentGroup(
            in: summary,
            excluding: excludedParentGroups
        )
    }

    /// New groups and hidden nodes change only this app's view of the
    /// profile (1.7.0); the subscription is never edited. Creating a group
    /// is a side task, so it is a light "+" rather than the page's main
    /// button.
    private func newGroupButton(in summary: ProfileConfigurationSummary) -> some View {
        Button {
            activeOverrideSheet = .newGroup(defaultParent: catchAllGroup(in: summary))
        } label: {
            Image(systemName: "plus")
        }
        .aetherButton()
        .controlSize(.small)
        .fixedSize()
        .disabled(!canEditOverrides)
        .help(AppLocalization.string("New Group"))
        .accessibilityLabel(AppLocalization.string("New Group"))
        .accessibilityIdentifier("proxies-new-group")
    }

    @ViewBuilder
    private func overrideActions(in summary: ProfileConfigurationSummary) -> some View {
        Menu {
            Button(AppLocalization.string("New Group") + "…", systemImage: "plus.rectangle.on.folder") {
                activeOverrideSheet = .newGroup(defaultParent: catchAllGroup(in: summary))
            }
            .disabled(!canEditOverrides)
            .accessibilityIdentifier("proxies-more-new-group")
            Divider()
            Button(AppLocalization.string("Chained Proxy…"), systemImage: "link.badge.plus") {
                activeOverrideSheet = .chainedProxy(defaultParent: catchAllGroup(in: summary))
            }
            .disabled(!canEditOverrides)
            .accessibilityIdentifier("proxies-chained-proxy")
            Button(AppLocalization.string("Groups by Region…"), systemImage: "globe.asia.australia") {
                activeOverrideSheet = .regionGroups(defaultParent: catchAllGroup(in: summary))
            }
            .disabled(!canEditOverrides)
            .accessibilityIdentifier("proxies-region-groups")
            Button(AppLocalization.string("Hide Nodes…"), systemImage: "eye.slash") {
                activeOverrideSheet = .hiddenNodes
            }
            .disabled(!canEditOverrides)
            .accessibilityIdentifier("proxies-hidden-nodes")
            Divider()
            Toggle(
                AppLocalization.string("Show subscription info entries"),
                isOn: $showsSubscriptionNotices
            )
            .accessibilityIdentifier("proxies-show-subscription-notices")
        } label: {
            AetherVisual.menuButtonText(
                title: AppLocalization.string("More"),
                systemImage: "ellipsis.circle"
            )
        }
        .menuIndicator(.hidden)
        .menuStyle(.button)
        .buttonStyle(.aetherGlassCapsule(tier: .compact))
        .fixedSize()
        .accessibilityLabel(AppLocalization.string("More"))
        .accessibilityIdentifier("proxies-more-menu")
    }

    /// Overrides can change while connected (the running profile reloads),
    /// but not in the middle of a connect, engine switch, or privacy gate.
    private var canEditOverrides: Bool {
        tunnel.hasAcceptedPrivacyDisclosure
            && !tunnel.isTransitioning
            && !tunnel.isSwitchingNetworkEngine
            && !tunnel.isUpdatingProfiles
            && !tunnel.isRefreshingSubscription
    }

    private static func gridColumnCount(for pageWidth: CGFloat) -> Int {
        if pageWidth >= 980 { return 4 }
        if pageWidth >= 680 { return 3 }
        return 2
    }

    @ViewBuilder
    private func activeGroupView(
        summary: ProfileConfigurationSummary,
        groups: [ProxyGroupConfigurationSummary],
        gridColumnCount: Int
    ) -> some View {
        if let activeGroup = currentGroup(from: groups, summary: summary) {
            let inventory = (cachedSummary == summary)
                ? cachedInventory
                : ProxyInventoryIndex.build(from: summary)
            let selectionState = tunnel.proxySelections[activeGroup.name]
            let rawSelected = selectionState?.selectedMember
            let selectionMode = tunnel.proxySelectionMode(for: activeGroup.name)
            let preferred = selectionMode == .failover
                ? tunnel.preferredProxyMembers[activeGroup.name]
                : nil
            let effectiveSelected = activeGroup.strategy.lowercased() == "select"
                ? rawSelected
                : (tunnel.automaticGroupLeaves[activeGroup.name] ?? rawSelected)
            let backup = (preferred != nil && effectiveSelected != nil && effectiveSelected != preferred)
                ? effectiveSelected
                : nil
            let failoverSince = backup.flatMap { currentBackup in
                tunnel.proxySwitchLog.latest(forGroup: activeGroup.name).flatMap { event in
                    event.reason == .unresponsive && event.to == currentBackup ? event.date : nil
                }
            }
            let inputs = ActiveProxyGroupInputs(
                profileID: tunnel.activeProfileID,
                group: activeGroup,
                rawMembers: selectionState?.members ?? activeGroup.members,
                selectedMember: rawSelected,
                automaticLeaf: tunnel.automaticGroupLeaves[activeGroup.name],
                nestedSelectedLeaf: rawSelected.flatMap { tunnel.automaticGroupLeaves[$0] },
                selectionMode: selectionMode,
                preferredMember: preferred,
                backupMember: backup,
                failoverSince: failoverSince,
                isSelectionBusy: tunnel.proxySelectionRequests.contains(activeGroup.name),
                selectionMessage: tunnel.proxySelectionMessages[activeGroup.name],
                customGroup: tunnel.customProxyGroup(named: activeGroup.name),
                chainedOverrides: tunnel.activeProfileOverrides.chainedProxies,
                groupNames: Set(summary.proxyGroups.map(\.name)),
                isConnected: tunnel.isConnected,
                isTransitioning: tunnel.isTransitioning,
                isSwitchingNetworkEngine: tunnel.isSwitchingNetworkEngine,
                isPrivacyConsentRequired: tunnel.state == .privacyConsentRequired,
                inventory: inventory
            )
            ActiveProxyGroupView(
                tunnel: tunnel,
                inputs: inputs,
                canEditOverrides: canEditOverrides,
                gridColumnCount: gridColumnCount,
                sort: $sort,
                searchText: $searchText,
                hidesTimedOutNodes: $hidesTimedOutNodes,
                filtersAIAvailableOnly: $filtersAIAvailableOnly,
                usesGridLayout: usesGridLayoutBinding,
                isBatchSelectionMode: $isBatchSelectionMode,
                selectedNodeNames: $selectedNodeNames,
                showsSubscriptionNotices: showsSubscriptionNotices,
                onEditCustomGroup: { customGroup in
                    activeOverrideSheet = .editCustomGroup(customGroup)
                },
                onEditChainedProxy: { chainedOverride in
                    activeOverrideSheet = .editChainedProxy(chainedOverride)
                },
                onShowQRCode: { title, payload, subtitle in
                    activeOverrideSheet = .qrShare(title: title, payload: payload, subtitle: subtitle)
                },
                onCreateGroupFromSelection: { members in
                    activeOverrideSheet = .batchCreateGroup(
                        members: members,
                        defaultParent: catchAllGroup(in: summary)
                    )
                },
                onDrillIntoGroup: { member in
                    withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                        selectedGroupName = member
                    }
                }
            )
        }
    }

    private func proxyGroupStrip(
        groups: [ProxyGroupConfigurationSummary],
        summary: ProfileConfigurationSummary
    ) -> some View {
        let activeGroupName = currentGroup(from: groups, summary: summary)?.name
        let dockShape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        return AetherScrollableDockLayout(spacing: AetherVisual.glassMinimumSpacing) {
            ScrollViewReader { scroller in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: AetherVisual.sCompact) {
                        ForEach(groups) { group in
                            groupButton(group, in: groups, summary: summary)
                                .id(group.name)
                        }
                    }
                    .padding(AetherVisual.sMicro)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(AppLocalization.string("Proxy groups"))
                }
                .aetherHorizontalSoftScrollEdgeEffect()
                .fixedSize(horizontal: false, vertical: true)
                .onAppear {
                    scrollGroupStrip(scroller, to: activeGroupName, animated: false)
                }
                .onChange(of: activeGroupName) { _, target in
                    scrollGroupStrip(scroller, to: target, animated: true)
                }
                .onChange(of: tunnel.activeProfileID) { _, _ in
                    scrollGroupStrip(scroller, to: currentGroup(from: groups, summary: summary)?.name, animated: false)
                }
                .onChange(of: tunnel.effectiveRoutingMode) { _, _ in
                    scrollGroupStrip(scroller, to: currentGroup(from: groups, summary: summary)?.name, animated: true)
                }
            }

            HStack(alignment: .center, spacing: AetherVisual.glassMinimumSpacing) {
                Divider()
                    .frame(height: AetherVisual.inlineSeparatorHeight)

                if groups.count > 4 {
                    allGroupsOverflowMenu(groups: groups, activeGroupName: activeGroupName)
                }

                newGroupButton(in: summary)
            }
        }
        .padding(AetherVisual.s1)
        .background(AetherVisual.instrumentChipTrack, in: dockShape)
        .overlay {
            dockShape.strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.5)
        }
    }

    private func scrollGroupStrip(
        _ scroller: ScrollViewProxy,
        to groupName: String?,
        animated: Bool
    ) {
        guard let groupName else { return }
        if animated {
            withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                scroller.scrollTo(groupName, anchor: .center)
            }
        } else {
            scroller.scrollTo(groupName, anchor: .center)
        }
    }

    private func allGroupsOverflowMenu(
        groups: [ProxyGroupConfigurationSummary],
        activeGroupName: String?
    ) -> some View {
        Menu {
            Picker(
                AppLocalization.string("All proxy groups"),
                selection: Binding(
                    get: { activeGroupName ?? "" },
                    set: { nextName in
                        guard !nextName.isEmpty else { return }
                        withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                            selectedGroupName = nextName
                        }
                    }
                )
            ) {
                ForEach(groups) { group in
                    let displayName = proxyGroupDisplayName(group.name)
                    let member = currentMemberDescription(for: group)
                    let title = member.map { "\(displayName) · \($0)" } ?? displayName
                    Text(verbatim: title).tag(group.name)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            AetherVisual.menuButtonText(
                title: AppLocalization.format("All groups (%lld)", Int64(groups.count)),
                systemImage: "square.stack.3d.up"
            )
            .font(.caption.weight(.medium))
        }
        .menuIndicator(.hidden)
        .aetherButton()
        .controlSize(.small)
        .fixedSize()
        .help(AppLocalization.string("All proxy groups"))
        .accessibilityLabel(AppLocalization.string("All proxy groups"))
        .accessibilityIdentifier("proxy-groups-all-menu")
    }

    private func groupButton(
        _ group: ProxyGroupConfigurationSummary,
        in groups: [ProxyGroupConfigurationSummary],
        summary: ProfileConfigurationSummary
    ) -> some View {
        let inventory = (cachedSummary == summary)
            ? cachedInventory
            : ProxyInventoryIndex.build(from: summary)
        return ProxyGroupTabButton(
            group: group,
            title: proxyGroupDisplayName(group.name),
            isSelected: currentGroup(from: groups, summary: summary)?.name == group.name,
            currentMember: currentMemberDescription(for: group),
            memberCount: visibleMemberCount(for: group),
            activeLeafMember: activeLatencyMember(for: group, inventory: inventory),
            latencyStore: tunnel.latencyStore,
            onSelect: {
                withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                    selectedGroupName = group.name
                }
            }
        )
    }

    private func visibleMemberCount(for group: ProxyGroupConfigurationSummary) -> Int {
        let all = ProxyPageNodeOrder.uniqueMembersPreservingOrder(
            tunnel.proxySelections[group.name]?.members ?? group.members
        )
        if showsSubscriptionNotices {
            return all.count
        }
        return all.filter { !InitialProxySelectionPolicy.isSubscriptionMetadata($0) }.count
    }

    private func activeLatencyMember(
        for group: ProxyGroupConfigurationSummary,
        inventory: ProxyInventoryIndex
    ) -> String? {
        let candidate: String? = if group.strategy.lowercased() == "select" {
            tunnel.proxySelections[group.name]?.selectedMember
        } else {
            tunnel.automaticGroupLeaves[group.name]
                ?? tunnel.proxySelections[group.name]?.selectedMember
        }
        guard let candidate else { return nil }
        let outlets: Set<String> = ["DIRECT", "REJECT", "REJECT-DROP"]
        if outlets.contains(candidate.uppercased())
            || outlets.contains(inventory.protocols[candidate]?.uppercased() ?? "") {
            return nil
        }
        return candidate
    }

    /// The node a group uses now. A url-test, fallback or load-balance group
    /// reports it through the live connections; a select group whose choice
    /// is itself an automatic group shows where that leads ("Auto → Tokyo").
    private func currentMemberDescription(for group: ProxyGroupConfigurationSummary) -> String? {
        let selected = tunnel.proxySelections[group.name]?.selectedMember
        guard group.strategy.lowercased() == "select" else {
            return tunnel.automaticGroupLeaves[group.name] ?? selected
        }
        guard let selected else { return nil }
        if let leaf = tunnel.automaticGroupLeaves[selected], leaf != selected {
            return "\(selected) → \(leaf)"
        }
        return selected
    }

    private func currentGroup(
        from groups: [ProxyGroupConfigurationSummary],
        summary: ProfileConfigurationSummary?
    ) -> ProxyGroupConfigurationSummary? {
        if let name = selectedGroupName, let found = groups.first(where: { $0.name == name }) {
            return found
        }
        return defaultGroup(from: groups, summary: summary)
    }

    /// GLOBAL in global mode; otherwise the group the profile's catch-all
    /// rule sends traffic to, never one of the person's own groups (a new
    /// custom group used to take over the page).
    private func defaultGroup(
        from groups: [ProxyGroupConfigurationSummary],
        summary: ProfileConfigurationSummary?
    ) -> ProxyGroupConfigurationSummary? {
        if tunnel.effectiveRoutingMode == .global,
           let global = tunnel.globalProxyGroup,
           let found = groups.first(where: { $0.name == global.name }) {
            return found
        }
        if let primary = tunnel.resolvedPrimaryNodeSelectionGroup(),
           let found = groups.first(where: { $0.name == primary.name }) {
            return found
        }
        if let summary, let primary = primaryProxyGroup(in: summary, tunnel: tunnel),
           let found = groups.first(where: { $0.name == primary.name }) {
            return found
        }
        return groups.first { $0.strategy.lowercased() == "select" } ?? groups.first
    }
}

/// The group a person most likely means by "the proxy": the unwrapped node
/// selection target of the profile's catch-all rule, skipping groups this app
/// added. Shared by the proxies page and the command palette.
@MainActor
func primaryProxyGroup(
    in summary: ProfileConfigurationSummary,
    tunnel: TunnelManager
) -> ProxyGroupConfigurationSummary? {
    let groups = summary.proxyGroups
    let excluded = Set(tunnel.activeProfileOverrides.groups.map(\.name))
        .union(tunnel.standaloneChainedProxyGroupName.map { [$0] } ?? [])
    let selections = tunnel.proxySelections.compactMapValues(\.selectedMember)
    if let name = summary.primaryNodeSelectionGroup(persistedSelections: selections, excluding: excluded),
       let found = groups.first(where: { $0.name == name }) {
        return found
    }
    if let name = summary.primaryOutboundGroup(excluding: excluded),
       let found = groups.first(where: { $0.name == name }) {
        return found
    }
    return groups.first { $0.strategy.lowercased() == "select" && !excluded.contains($0.name) }
        ?? groups.first { !excluded.contains($0.name) }
        ?? groups.first
}

/// GLOBAL is a Clash keyword; say what it is.
func proxyGroupDisplayName(_ name: String) -> String {
    guard name == "GLOBAL" else { return name }
    return AppLocalization.string("GLOBAL (Global exit)")
}

/// Shared with the overview, which shows a group when one is the outlet.
func proxyGroupSymbol(_ strategy: String) -> String {
    switch strategy.lowercased() {
    case "select": return "square.stack.3d.up.fill"
    case "url-test": return "bolt.fill"
    case "fallback": return "arrow.triangle.branch"
    case "load-balance": return "scale.3d"
    case "smart": return "sparkles"
    default: return "point.3.connected.trianglepath.dotted"
    }
}

/// The group's tile colour, by strategy, so the kinds tell apart at a glance.
func proxyGroupTint(_ strategy: String) -> Color {
    switch strategy.lowercased() {
    case "select": .indigo
    case "url-test": .green
    case "fallback": .orange
    case "load-balance": .teal
    case "smart": .purple
    default: .gray
    }
}

/// The strategy badge in the reader's language. Profile files spell these
/// as Clash keywords (SELECT, URL-TEST…), which meant nothing in a Chinese
/// interface; an unknown strategy keeps its keyword.
func proxyGroupStrategyTitle(_ strategy: String) -> String {
    switch strategy.lowercased() {
    case "select": AppLocalization.string("Strategy select")
    case "url-test": AppLocalization.string("Strategy url-test")
    case "fallback": AppLocalization.string("Strategy fallback")
    case "load-balance": AppLocalization.string("Strategy load-balance")
    case "smart": AppLocalization.string("Strategy smart")
    case "relay": AppLocalization.string("Strategy relay")
    default: strategy.uppercased()
    }
}

// MARK: - Subscription notice

/// What a provider wrote into fake node names ("剩余流量：154.92 GB",
/// "套餐到期：…"), read once and shown as one quiet line instead of rows
/// that look like servers.
private struct ProxySubscriptionNoticeBar: View {
    let notice: SubscriptionNoticeSummary

    var body: some View {
        Label {
            Text(message)
                .lineLimit(1)
                .truncationMode(.tail)
        } icon: {
            Image(systemName: "info.circle")
                .foregroundStyle(Color.accentColor)
        }
        .font(.callout)
        .foregroundStyle(AetherVisual.secondaryText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AetherVisual.s3)
        .padding(.vertical, AetherVisual.s2)
        .background(AetherVisual.subtleFill, in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
        .help(notice.noticeNames.joined(separator: "\n"))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("proxy-subscription-notice-bar")
    }

    private var message: String {
        var parts: [String] = []
        if let remaining = notice.remainingTraffic {
            parts.append(AppLocalization.format("Remaining %@", remaining))
        }
        if notice.isLongTerm {
            parts.append(AppLocalization.string("No expiry"))
        } else if let expiry = notice.expiry {
            parts.append(AppLocalization.format("Expires %@", expiry))
        }
        if parts.isEmpty, let first = notice.contacts.first ?? notice.noticeNames.first {
            parts.append(first)
        } else if parts.isEmpty {
            parts.append(AppLocalization.string("Subscription info"))
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Group button

/// A strategy group tab in the horizontal strip: subtle tinted symbol, name,
/// active exit/leaf summary, quiet node count, and live semantic latency dot.
private struct ProxyGroupTabButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let group: ProxyGroupConfigurationSummary
    let title: String
    let isSelected: Bool
    let currentMember: String?
    let memberCount: Int
    let activeLeafMember: String?
    let latencyStore: ProxyLatencyStore
    let onSelect: () -> Void
    @State private var isHovered = false

    var body: some View {
        Group {
            if isSelected {
                selectedTabBody
            } else {
                Button(action: onSelect) {
                    unselectedTabBody
                }
                .buttonStyle(.aetherPressable)
                .accessibilityLabel(title)
                .accessibilityValue(subtitle)
                .accessibilityIdentifier("proxy-group-\(group.name)")
            }
        }
        .help(Text(verbatim: "\(title) · \(subtitle)"))
        .onHover { hovering in
            withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                isHovered = hovering
            }
        }
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: isSelected)
    }

    private var groupStatusDot: some View {
        Circle()
            .fill(group.name == "GLOBAL" ? Color.accentColor : proxyGroupTint(group.strategy))
            .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
            .accessibilityHidden(true)
    }

    private var selectedTabBody: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        return HStack(spacing: AetherVisual.s2) {
            Button(action: onSelect) {
                groupStatusDot
                    .frame(minWidth: AetherVisual.s3, minHeight: AetherVisual.iconTileSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(subtitle)
            .accessibilityAddTraits([.isSelected])
            .accessibilityIdentifier("proxy-group-\(group.name)")

            tabLabelStack(isSelected: true)
            tabLatencyLeaf
        }
        .padding(.horizontal, AetherVisual.sRow)
        .padding(.vertical, AetherVisual.sCompact)
        .contentShape(shape)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .background(chipFill, in: shape)
        .overlay {
            shape.strokeBorder(
                AetherVisual.instrumentChipSelectedStroke,
                lineWidth: AetherVisual.groupTabSelectedBorderWidth
            )
        }
    }

    private var unselectedTabBody: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        return HStack(spacing: AetherVisual.s2) {
            groupStatusDot
                .frame(minWidth: AetherVisual.s3, minHeight: AetherVisual.iconTileSize)
            tabLabelStack(isSelected: false)
            tabLatencyLeaf
        }
        .padding(.horizontal, AetherVisual.sRow)
        .padding(.vertical, AetherVisual.sCompact)
        .contentShape(shape)
        .background(chipFill, in: shape)
    }

    private func tabLabelStack(isSelected: Bool) -> some View {
        VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
            HStack(spacing: AetherVisual.sCompact) {
                if isSelected {
                    Text(title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("proxy-active-group-name")
                    AetherCountBadge(count: memberCount)
                        .accessibilityHidden(true)
                } else {
                    Text(title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    AetherCountBadge(count: memberCount)
                }
            }
            if isSelected {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .accessibilityIdentifier("proxy-current-node")
            } else {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .frame(maxWidth: AetherVisual.groupTabTextMaxWidth, alignment: .leading)
    }

    @ViewBuilder
    private var tabLatencyLeaf: some View {
        if let activeLeafMember {
            ProxyGroupTabLatencyLeaf(
                groupName: group.name,
                member: activeLeafMember,
                latencyStore: latencyStore
            )
        }
    }

    private var chipFill: AnyShapeStyle {
        if isSelected {
            return AnyShapeStyle(AetherVisual.instrumentChipSelected)
        }
        return AnyShapeStyle(isHovered ? AetherVisual.instrumentBlockHover : Color.clear)
    }

    /// Current member (or leaf chain) for the tab; a group with no node yet says
    /// what its strategy does instead.
    private var subtitle: String {
        if let currentMember {
            return currentMember
        }
        let strategy = proxyGroupStrategyTitle(group.strategy)
        return switch group.strategy.lowercased() {
        case "url-test": AppLocalization.string("Auto select fastest")
        case "fallback": AppLocalization.string("Uses the first available node")
        case "load-balance": AppLocalization.string("Spreads traffic across nodes")
        case "smart": AppLocalization.string("Picks a working node by quality")
        default: strategy
        }
    }
}

private struct ProxyGroupTabLatencyLeaf: View {
    let groupName: String
    let member: String
    @ObservedObject var latencyStore: ProxyLatencyStore

    var body: some View {
        let status = ProxyLatencyStatus.status(
            member: member,
            state: latencyStore.proxyLatencies[groupName],
            isTesting: false
        )
        if status.isMeasured || status == .timedOut {
            AetherLatencyDot(
                text: status.localizedTitle,
                color: status.tint,
                isHollow: status == .timedOut
            )
            .accessibilityIdentifier("proxy-group-tab-latency-\(groupName)")
        }
    }
}

private struct ProxyInventoryIndex: Equatable {
    let protocols: [String: String]
    let transports: [String: String]
    let dialers: [String: String]
    let recognitions: [String: ProxyConfigurationSummary.Recognition]

    static let empty = ProxyInventoryIndex(
        protocols: [:],
        transports: [:],
        dialers: [:],
        recognitions: [:]
    )

    static func build(from summary: ProfileConfigurationSummary) -> ProxyInventoryIndex {
        var protocols: [String: String] = [:]
        var transports: [String: String] = [:]
        var dialers: [String: String] = [:]
        var recognitions: [String: ProxyConfigurationSummary.Recognition] = [:]
        protocols.reserveCapacity(summary.proxies.count)
        recognitions.reserveCapacity(summary.proxies.count)
        for proxy in summary.proxies {
            if protocols[proxy.name] == nil {
                protocols[proxy.name] = proxy.protocolName
            }
            if transports[proxy.name] == nil, let transportName = proxy.transportName {
                transports[proxy.name] = transportName
            }
            if dialers[proxy.name] == nil, let dialerProxy = proxy.dialerProxy {
                dialers[proxy.name] = dialerProxy
            }
            if recognitions[proxy.name] == nil {
                recognitions[proxy.name] = proxy.recognition
            }
        }
        return ProxyInventoryIndex(
            protocols: protocols,
            transports: transports,
            dialers: dialers,
            recognitions: recognitions
        )
    }
}

// MARK: - The chosen group

private struct ActiveProxyGroupInputs: Equatable {
    let profileID: UUID?
    let group: ProxyGroupConfigurationSummary
    let rawMembers: [String]
    let selectedMember: String?
    let automaticLeaf: String?
    let nestedSelectedLeaf: String?
    let selectionMode: ProxySelectionMode
    let preferredMember: String?
    let backupMember: String?
    let failoverSince: Date?
    let isSelectionBusy: Bool
    let selectionMessage: String?
    let customGroup: CustomProxyGroup?
    let chainedOverrides: [ChainedProxyOverride]
    let groupNames: Set<String>
    let isConnected: Bool
    let isTransitioning: Bool
    let isSwitchingNetworkEngine: Bool
    let isPrivacyConsentRequired: Bool
    let inventory: ProxyInventoryIndex

    var isManuallySelectable: Bool {
        group.strategy.lowercased() == "select"
    }

    var isAutomaticSelectionMode: Bool {
        selectionMode == .fastest
    }
}

@MainActor
private final class ActiveProxyGroupListModel: ObservableObject {
    struct Query: Equatable {
        let inputs: ActiveProxyGroupInputs
        let sort: ProxyNodeSort
        let searchText: String
        let hidesTimedOutNodes: Bool
        let filtersAIAvailableOnly: Bool
        let showsSubscriptionNotices: Bool
        let pendingMember: String?
        let favoriteNodes: Set<String>
        let favoritesOnly: Bool
        let selectedRegionCode: String?
        let selectedProtocolKind: String?
    }

    @Published private(set) var rows: [ProxyMemberTableItem] = []
    @Published private(set) var visibleMembers: Set<String> = []
    @Published private(set) var allMembersCount: Int = 0
    @Published private(set) var hasTestableMembers: Bool = false
    @Published private(set) var resolvedSelectedMember: String?
    @Published private(set) var availableRegions: [NodeRegion] = []
    @Published private(set) var availableProtocols: [String] = []

    private weak var latencyStore: ProxyLatencyStore?
    private weak var egressStore: EgressProbeStore?
    private var currentQuery: Query
    private var lastAppliedQuery: Query?
    private var lastLatencyState: ProxyLatencyState?
    private var lastGroupIsTesting = false
    private var lastGroupMemberRequests: Set<String> = []
    private var lastAINodes: Set<String> = []

    init(
        initialQuery: Query,
        latencyStore: ProxyLatencyStore,
        egressStore: EgressProbeStore
    ) {
        self.currentQuery = initialQuery
        self.latencyStore = latencyStore
        self.egressStore = egressStore
        recompute(force: true)
    }

    func update(query: Query) {
        guard query != currentQuery || lastAppliedQuery == nil else { return }
        currentQuery = query
        recompute(force: true)
    }

    func refreshForLatencyChange() {
        guard currentQuery.sort == .latency || currentQuery.hidesTimedOutNodes else { return }
        recompute(force: false)
    }

    func refreshForEgressChange() {
        guard currentQuery.filtersAIAvailableOnly else { return }
        recompute(force: false)
    }

    private func recompute(force: Bool) {
        let query = currentQuery
        let inputs = query.inputs
        let groupName = inputs.group.name
        let needsLatency = query.sort == .latency || query.hidesTimedOutNodes

        let latencyState = needsLatency ? latencyStore?.proxyLatencies[groupName] : nil
        let groupIsTesting = needsLatency ? (latencyStore?.proxyLatencyRequests.contains(groupName) ?? false) : false
        let prefix = "\(groupName):"
        let groupMemberRequests: Set<String> = needsLatency
            ? Set((latencyStore?.memberLatencyRequests ?? []).filter { $0.hasPrefix(prefix) })
            : []
        let aiNodes: Set<String> = query.filtersAIAvailableOnly
            ? (egressStore?.aiAvailableNodeNames ?? [])
            : []

        if !force,
           lastAppliedQuery == query,
           lastLatencyState == latencyState,
           lastGroupIsTesting == groupIsTesting,
           lastGroupMemberRequests == groupMemberRequests,
           lastAINodes == aiNodes {
            return
        }

        lastAppliedQuery = query
        lastLatencyState = latencyState
        lastGroupIsTesting = groupIsTesting
        lastGroupMemberRequests = groupMemberRequests
        lastAINodes = aiNodes

        let uniqueAll = ProxyPageNodeOrder.uniqueMembersPreservingOrder(inputs.rawMembers)
        let allMembers = query.showsSubscriptionNotices
            ? uniqueAll
            : uniqueAll.filter { !InitialProxySelectionPolicy.isSubscriptionMetadata($0) }

        let nextAllCount = allMembers.count
        let nextHasTestable = allMembers.contains {
            !Self.isBuiltInOutlet($0, protocols: inputs.inventory.protocols)
                && (inputs.inventory.recognitions[$0]?.isSelectable ?? true)
        }
        let currentSelected: String? = {
            if !inputs.isManuallySelectable,
               let leaf = inputs.automaticLeaf,
               allMembers.contains(leaf) {
                return leaf
            }
            return inputs.selectedMember
        }()

        let nextRows: [ProxyMemberTableItem]
        if allMembers.isEmpty {
            nextRows = []
        } else {
            let statusByMember: [String: ProxyLatencyStatus] = needsLatency
                ? Self.latencyStatusMap(
                    for: allMembers,
                    groupName: groupName,
                    state: latencyState,
                    groupIsTesting: groupIsTesting,
                    memberRequests: groupMemberRequests
                )
                : [:]
            var resolvedTypeLabels: [String: String] = [:]
            var resolvedKinds: [String: String] = [:]
            resolvedTypeLabels.reserveCapacity(allMembers.count)
            for member in allMembers {
                let resolved = Self.memberType(
                    member,
                    protocols: inputs.inventory.protocols,
                    groupNames: inputs.groupNames
                )
                resolvedTypeLabels[member] = resolved.label
                if let kind = resolved.canonicalKind {
                    resolvedKinds[member] = kind
                }
            }
            let chainedByName: [String: ChainedProxyOverride] = Dictionary(
                inputs.chainedOverrides.map { ($0.name, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let sorted = ProxyPageNodeOrder.sorted(members: allMembers, by: query.sort) {
                Self.latencyRank(statusByMember[$0] ?? .untested)
            }
            let ordered = NodeRegion.filterMembers(
                sorted,
                protocolByName: resolvedTypeLabels,
                transportByName: inputs.inventory.transports,
                dialerByName: inputs.inventory.dialers,
                query: query.searchText,
                hideTimedOut: query.hidesTimedOutNodes,
                isTimedOut: { statusByMember[$0] == .timedOut },
                selectedMember: currentSelected
            )
            let aiFiltered = query.filtersAIAvailableOnly
                ? ordered.filter { aiNodes.contains($0) }
                : ordered

            // Collect dynamic Region & Protocol facets from the current group members
            var regionOrder: [NodeRegion] = []
            var seenRegions = Set<String>()
            var protoOrder: [String] = []
            var seenProtos = Set<String>()
            for member in allMembers {
                if let region = NodeRegion.resolve(from: member),
                   seenRegions.insert(region.code).inserted {
                    regionOrder.append(region)
                }
                if let protoLabel = resolvedTypeLabels[member],
                   !protoLabel.isEmpty,
                   !Self.isBuiltInOutlet(member, protocols: inputs.inventory.protocols),
                   seenProtos.insert(protoLabel).inserted {
                    protoOrder.append(protoLabel)
                }
            }
            availableRegions = regionOrder
            availableProtocols = protoOrder

            var facetFiltered = aiFiltered
            if query.favoritesOnly {
                facetFiltered = facetFiltered.filter { query.favoriteNodes.contains($0) }
            }
            if let regionCode = query.selectedRegionCode {
                facetFiltered = facetFiltered.filter { NodeRegion.resolve(from: $0)?.code == regionCode }
            }
            if let protoFilter = query.selectedProtocolKind {
                facetFiltered = facetFiltered.filter { resolvedTypeLabels[$0] == protoFilter }
            }
            if !query.favoriteNodes.isEmpty {
                let pinned = facetFiltered.filter { query.favoriteNodes.contains($0) }
                let unpinned = facetFiltered.filter { !query.favoriteNodes.contains($0) }
                facetFiltered = pinned + unpinned
            }

            let pending = inputs.isSelectionBusy ? query.pendingMember : nil
            nextRows = facetFiltered.map { member in
                ProxyMemberTableItem(
                    member: member,
                    protocolName: resolvedTypeLabels[member],
                    canonicalProtocolKind: resolvedKinds[member],
                    transportName: inputs.inventory.transports[member],
                    dialerProxy: inputs.inventory.dialers[member],
                    recognition: inputs.inventory.recognitions[member],
                    chainedOverride: chainedByName[member],
                    isSelected: member == currentSelected,
                    isBusy: inputs.isSelectionBusy,
                    isPending: member == pending,
                    showsLatency: !Self.isBuiltInOutlet(member, protocols: inputs.inventory.protocols),
                    badge: member == inputs.preferredMember
                        ? .preferred
                        : (member == inputs.backupMember ? .backupInUse : nil)
                )
            }
        }

        let nextVisible = Set(nextRows.map(\.member))
        if rows != nextRows {
            rows = nextRows
        }
        if visibleMembers != nextVisible {
            visibleMembers = nextVisible
        }
        if allMembersCount != nextAllCount {
            allMembersCount = nextAllCount
        }
        if hasTestableMembers != nextHasTestable {
            hasTestableMembers = nextHasTestable
        }
        if resolvedSelectedMember != currentSelected {
            resolvedSelectedMember = currentSelected
        }
    }

    private static func latencyStatusMap(
        for uniqueMembers: [String],
        groupName: String,
        state: ProxyLatencyState?,
        groupIsTesting: Bool,
        memberRequests: Set<String>
    ) -> [String: ProxyLatencyStatus] {
        var map: [String: ProxyLatencyStatus] = [:]
        map.reserveCapacity(uniqueMembers.count)
        for member in uniqueMembers {
            let isMemberTesting = groupIsTesting
                || memberRequests.contains("\(groupName):\(member)")
            map[member] = ProxyLatencyStatus.status(
                member: member,
                state: state,
                isTesting: isMemberTesting
            )
        }
        return map
    }

    private static func memberType(
        _ member: String,
        protocols: [String: String],
        groupNames: Set<String>
    ) -> (label: String, canonicalKind: String?) {
        switch member.uppercased() {
        case "DIRECT": return (AppLocalization.string("Direct"), "DIRECT")
        case "REJECT", "REJECT-DROP": return (AppLocalization.string("Reject"), "REJECT")
        default:
            if let protocolName = protocols[member] {
                return (protocolName.uppercased(), protocolName.uppercased())
            }
            if groupNames.contains(member) {
                return (AppLocalization.string("Proxy group"), nil)
            }
            return (AppLocalization.string("Unknown"), nil)
        }
    }

    private static func isBuiltInOutlet(_ member: String, protocols: [String: String]) -> Bool {
        let outlets: Set<String> = ["DIRECT", "REJECT", "REJECT-DROP"]
        return outlets.contains(member.uppercased())
            || outlets.contains(protocols[member]?.uppercased() ?? "")
    }

    private static func latencyRank(_ status: ProxyLatencyStatus) -> Int {
        switch status {
        case let .responded(milliseconds): Int(milliseconds)
        case .timedOut: Int.max - 2
        case .testing: Int.max - 1
        case .untested: Int.max
        }
    }
}

/// One card: the group and its current node with its controls pinned on
/// top, then the nodes, which scroll on their own.
private struct ActiveProxyGroupView: View {
    @Environment(\.aetherPageActive) private var pageActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A choice made while disconnected takes effect later; say so for a
    /// moment instead of keeping a permanent caption on the card.
    @State private var showsNextConnectionNote = false
    @State private var lastSelectedNodeName: String?
    @State private var nextConnectionNoteToken = UUID()
    @State private var showsSwitchHistory = false
    /// The row just clicked, per group, so only it shows a spinner while
    /// the switch is applied.
    @State private var pendingSelections: [String: String] = [:]
    @State private var activeLatencyTask: Task<Void, Never>?
    @State private var activeBatchLatencyTask: Task<Void, Never>?
    @State private var isBatchTestingLatency = false
    @State private var isApplyingBatchOverride = false
    @State private var overrideActionError: String?
    @State private var batchCopiedCount: Int?
    @StateObject private var listModel: ActiveProxyGroupListModel
    let tunnel: TunnelManager
    let inputs: ActiveProxyGroupInputs
    let canEditOverrides: Bool
    let gridColumnCount: Int
    @Binding var sort: ProxyNodeSort
    @Binding var searchText: String
    @Binding var hidesTimedOutNodes: Bool
    @Binding var filtersAIAvailableOnly: Bool
    @Binding var usesGridLayout: Bool
    @Binding var isBatchSelectionMode: Bool
    @Binding var selectedNodeNames: Set<String>
    var showsSubscriptionNotices = false
    let onEditCustomGroup: (CustomProxyGroup) -> Void
    let onEditChainedProxy: (ChainedProxyOverride) -> Void
    let onShowQRCode: (_ title: String, _ payload: String, _ subtitle: String?) -> Void
    let onCreateGroupFromSelection: ([String]) -> Void
    let onDrillIntoGroup: (String) -> Void

    @State private var favoriteNodes: Set<String> = ProxyNodeFavoritesStore().allFavorites
    @State private var favoritesOnly = false
    @State private var selectedRegionCode: String? = nil
    @State private var selectedProtocolFilter: String? = nil
    @State private var showsLatencySettingsPopover = false
    @State private var inspectedNodeDetail: ProxyNodeDetail? = nil
    private let favoritesStore = ProxyNodeFavoritesStore()

    init(
        tunnel: TunnelManager,
        inputs: ActiveProxyGroupInputs,
        canEditOverrides: Bool,
        gridColumnCount: Int,
        sort: Binding<ProxyNodeSort>,
        searchText: Binding<String>,
        hidesTimedOutNodes: Binding<Bool>,
        filtersAIAvailableOnly: Binding<Bool>,
        usesGridLayout: Binding<Bool>,
        isBatchSelectionMode: Binding<Bool>,
        selectedNodeNames: Binding<Set<String>>,
        showsSubscriptionNotices: Bool = false,
        onEditCustomGroup: @escaping (CustomProxyGroup) -> Void,
        onEditChainedProxy: @escaping (ChainedProxyOverride) -> Void,
        onShowQRCode: @escaping (_ title: String, _ payload: String, _ subtitle: String?) -> Void,
        onCreateGroupFromSelection: @escaping ([String]) -> Void,
        onDrillIntoGroup: @escaping (String) -> Void
    ) {
        self.tunnel = tunnel
        self.inputs = inputs
        self.canEditOverrides = canEditOverrides
        self.gridColumnCount = gridColumnCount
        self._sort = sort
        self._searchText = searchText
        self._hidesTimedOutNodes = hidesTimedOutNodes
        self._filtersAIAvailableOnly = filtersAIAvailableOnly
        self._usesGridLayout = usesGridLayout
        self._isBatchSelectionMode = isBatchSelectionMode
        self._selectedNodeNames = selectedNodeNames
        self.showsSubscriptionNotices = showsSubscriptionNotices
        self.onEditCustomGroup = onEditCustomGroup
        self.onEditChainedProxy = onEditChainedProxy
        self.onShowQRCode = onShowQRCode
        self.onCreateGroupFromSelection = onCreateGroupFromSelection
        self.onDrillIntoGroup = onDrillIntoGroup
        let initialQuery = ActiveProxyGroupListModel.Query(
            inputs: inputs,
            sort: sort.wrappedValue,
            searchText: searchText.wrappedValue,
            hidesTimedOutNodes: hidesTimedOutNodes.wrappedValue,
            filtersAIAvailableOnly: filtersAIAvailableOnly.wrappedValue,
            showsSubscriptionNotices: showsSubscriptionNotices,
            pendingMember: nil,
            favoriteNodes: ProxyNodeFavoritesStore().allFavorites,
            favoritesOnly: false,
            selectedRegionCode: nil,
            selectedProtocolKind: nil
        )
        _listModel = StateObject(
            wrappedValue: ActiveProxyGroupListModel(
                initialQuery: initialQuery,
                latencyStore: tunnel.latencyStore,
                egressStore: tunnel.egressProbeStore
            )
        )
    }

    private static let listTopAnchor = "proxy-node-list-top"

    private var group: ProxyGroupConfigurationSummary { inputs.group }
    private var selectionMode: ProxySelectionMode { inputs.selectionMode }
    private var isManuallySelectable: Bool { inputs.isManuallySelectable }
    private var isAutomaticSelectionMode: Bool { inputs.isAutomaticSelectionMode }
    private var preferredMember: String? { inputs.preferredMember }
    private var backupMember: String? { inputs.backupMember }
    private var customGroup: CustomProxyGroup? { inputs.customGroup }

    private var currentQuery: ActiveProxyGroupListModel.Query {
        ActiveProxyGroupListModel.Query(
            inputs: inputs,
            sort: sort,
            searchText: searchText,
            hidesTimedOutNodes: hidesTimedOutNodes,
            filtersAIAvailableOnly: filtersAIAvailableOnly,
            showsSubscriptionNotices: showsSubscriptionNotices,
            pendingMember: pendingSelections[inputs.group.name],
            favoriteNodes: favoriteNodes,
            favoritesOnly: favoritesOnly,
            selectedRegionCode: selectedRegionCode,
            selectedProtocolKind: selectedProtocolFilter
        )
    }

    private var canSelect: Bool {
        isManuallySelectable
            && !inputs.isTransitioning
            && !inputs.isSwitchingNetworkEngine
            && !inputs.isPrivacyConsentRequired
    }

    var body: some View {
        let query = currentQuery
        let rows = listModel.rows
        let totalCount = listModel.allMembersCount
        let selected = listModel.resolvedSelectedMember
        let needsLatencyObservation = sort == .latency || hidesTimedOutNodes
        let hasTestableMembers = listModel.hasTestableMembers

        return ScrollViewReader { scroller in
            VStack(alignment: .leading, spacing: AetherVisual.s3) {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    toolbar(
                        displayedCount: rows.count,
                        totalCount: totalCount,
                        selectedMember: selected,
                        hasTestableMembers: hasTestableMembers,
                        scroller: scroller
                    )

                    if totalCount > 0 && (!listModel.availableRegions.isEmpty || !listModel.availableProtocols.isEmpty || !favoriteNodes.isEmpty) {
                        Divider()
                        facetFilterChipStrip
                    }

                    if !isManuallySelectable || isAutomaticSelectionMode {
                        Label {
                            Text(
                                !isManuallySelectable
                                    ? automaticGroupNote
                                    : selectionMode.localizedExplanation
                            )
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "info.circle")
                                .foregroundStyle(AetherVisual.tertiaryText)
                        }
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .accessibilityIdentifier("proxy-group-automatic-note")
                    }
                }
                .padding(.horizontal, AetherVisual.s3)
                .padding(.vertical, AetherVisual.sRow)
                .background(
                    AetherVisual.dynamicPanelFill,
                    in: RoundedRectangle(cornerRadius: AetherVisual.compactPanelRadius, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AetherVisual.compactPanelRadius, style: .continuous)
                        .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                }

                if isBatchSelectionMode, totalCount > 0 {
                    batchActionBar(rows: rows)
                        .transition(AetherVisual.insertion)
                }

                if let overrideActionError {
                    AetherInlineMessage(text: overrideActionError, kind: .failure, isCompact: true)
                        .transition(AetherVisual.insertion)
                }

                if inputs.isConnected, let preferredMember, let backupMember {
                    FailoverBackupBanner(
                        preferred: preferredMember,
                        backup: backupMember,
                        since: inputs.failoverSince
                    )
                    .transition(AetherVisual.insertion)
                }

                if let message = inputs.selectionMessage {
                    AetherInlineMessage(text: message, isCompact: true)
                        .transition(AetherVisual.insertion)
                }

                if !inputs.isConnected,
                   showsNextConnectionNote,
                   let nodeName = lastSelectedNodeName {
                    quickConnectBanner(nodeName: nodeName)
                        .transition(AetherVisual.insertion)
                }

                ScrollView {
                    Color.clear.frame(height: 0).id(Self.listTopAnchor)
                    if !pageActive {
                        EmptyView()
                    } else if totalCount == 0 {
                        Text(AppLocalization.string("This group has no nodes."))
                            .font(.subheadline)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, AetherVisual.s4)
                    } else if needsLatencyObservation {
                        ActiveProxyGroupLatencySortedList(
                            groupName: group.name,
                            latencyStore: tunnel.latencyStore,
                            egressStore: tunnel.egressProbeStore,
                            observesEgress: filtersAIAvailableOnly,
                            rows: rows,
                            onLatencyChange: { listModel.refreshForLatencyChange() },
                            onEgressChange: { listModel.refreshForEgressChange() },
                            nodeRow: { row in nodeRow(row, isCompact: usesGridLayout) },
                            emptyView: { filteredEmptyState },
                            usesGridLayout: usesGridLayout,
                            gridColumnCount: gridColumnCount
                        )
                    } else if filtersAIAvailableOnly {
                        ActiveProxyGroupAIObservingList(
                            egressStore: tunnel.egressProbeStore,
                            rows: rows,
                            onEgressChange: { listModel.refreshForEgressChange() },
                            nodeRow: { row in nodeRow(row, isCompact: usesGridLayout) },
                            emptyView: { filteredEmptyState },
                            usesGridLayout: usesGridLayout,
                            gridColumnCount: gridColumnCount
                        )
                    } else if rows.isEmpty {
                        filteredEmptyState
                    } else {
                        nodeList(rows: rows)
                    }
                }
                .frame(minHeight: AetherVisual.rowHeight * 2, maxHeight: .infinity, alignment: .top)
                .scrollIndicators(.hidden)
                .accessibilityIdentifier("proxy-node-scroll")
            }
            .onChange(of: group.name) { _, _ in
                resetTransientGroupState(scroller: scroller)
            }
            .onChange(of: inputs.profileID) { _, _ in
                resetTransientGroupState(scroller: scroller)
            }
        }
        .onAppear {
            listModel.update(query: query)
        }
        .onChange(of: query) { _, nextQuery in
            listModel.update(query: nextQuery)
        }
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: inputs.selectionMessage)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: showsNextConnectionNote)
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: backupMember)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isBatchSelectionMode)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: overrideActionError)
        .task(id: pageActive ? "\(inputs.profileID?.uuidString ?? "none")|\(group.name)|\(inputs.isConnected)" : nil) {
            guard pageActive else { return }
            if isManuallySelectable {
                await tunnel.refreshProxySelection(group: group.name)
            }
            guard !Task.isCancelled else { return }
            let task = Task {
                await tunnel.testLatencyOnOpenIfDue(group: group.name)
            }
            activeLatencyTask = task
            await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
        }
        .task(id: nextConnectionNoteToken) {
            guard showsNextConnectionNote else { return }
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            showsNextConnectionNote = false
            lastSelectedNodeName = nil
        }
        .onChange(of: inputs.isConnected) { _, _ in
            showsNextConnectionNote = false
            lastSelectedNodeName = nil
        }
        .onChange(of: selectionMode) { _, mode in
            if !mode.switchesAutomatically {
                showsSwitchHistory = false
            }
        }
        .onChange(of: inputs.isSelectionBusy) { _, isBusy in
            if !isBusy {
                pendingSelections.removeValue(forKey: group.name)
            }
        }
        .onChange(of: pageActive) { _, active in
            if !active { stopLatencyTasks() }
        }
        .onDisappear { stopLatencyTasks() }
    }

    private func stopLatencyTasks() {
        activeLatencyTask?.cancel()
        activeLatencyTask = nil
        activeBatchLatencyTask?.cancel()
        activeBatchLatencyTask = nil
        isBatchTestingLatency = false
    }

    private func resetTransientGroupState(scroller: ScrollViewProxy) {
        activeLatencyTask?.cancel()
        activeLatencyTask = nil
        activeBatchLatencyTask?.cancel()
        activeBatchLatencyTask = nil
        isBatchTestingLatency = false
        selectedNodeNames.removeAll()
        overrideActionError = nil
        batchCopiedCount = nil
        showsNextConnectionNote = false
        lastSelectedNodeName = nil
        showsSwitchHistory = false
        scroller.scrollTo(Self.listTopAnchor, anchor: .top)
    }

    private func quickConnectBanner(nodeName: String) -> some View {
        HStack(spacing: AetherVisual.s3) {
            Label {
                Text(AppLocalization.format("Selected “%@”. It will take effect when connected.", nodeName))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.accentColor)
            }
            .font(.callout)
            .foregroundStyle(AetherVisual.secondaryText)
            Spacer(minLength: AetherVisual.s2)
            Button(AppLocalization.string("Connect Now")) {
                Task { await tunnel.setEnabled(true) }
            }
            .aetherButton(prominent: true)
            .controlSize(.small)
            .disabled(!tunnel.canPerformPrimaryAction)
            .accessibilityIdentifier("proxy-quick-connect-button")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AetherVisual.s3)
        .padding(.vertical, AetherVisual.s2)
        .background(
            AetherVisual.tintWash(.accentColor),
            in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                .strokeBorder(AetherVisual.tintBorder(.accentColor), lineWidth: 0.5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("proxy-quick-connect-banner")
    }

    // MARK: Utility toolbar

    /// Single compact utility toolbar directly above the node canvas: search,
    /// node count, filters, view toggles, strategy mode, custom-group edit and
    /// latency test.
    private func toolbar(
        displayedCount: Int,
        totalCount: Int,
        selectedMember: String?,
        hasTestableMembers: Bool,
        scroller: ScrollViewProxy
    ) -> some View {
        AetherWrapPairLayout(horizontalGap: AetherVisual.s2, verticalGap: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                if totalCount > 0 {
                    AetherSearchField(
                        text: $searchText,
                        prompt: AppLocalization.string("Search nodes"),
                        accessibilityIdentifier: "proxy-node-search-field"
                    )
                    .frame(
                        minWidth: AetherVisual.searchFieldMinWidth,
                        idealWidth: AetherVisual.searchFieldMinWidth + AetherVisual.s6 + AetherVisual.s4,
                        maxWidth: AetherVisual.searchFieldWidth
                    )
                }
                nodeCountText(displayedCount: displayedCount, totalCount: totalCount)
            }
            AetherFlowLayout(spacing: AetherVisual.glassMinimumSpacing) {
                if totalCount > 0 {
                    if hidesTimedOutNodes {
                        hideTimedOutFilterPill
                    }
                    aiFilterPill
                }
                if totalCount > 0 || selectionMode.switchesAutomatically {
                    HStack(spacing: AetherVisual.s1) {
                        if totalCount > 0 {
                            batchSelectToggleButton
                            sortMenu
                            layoutToggle
                            ProxyLocateSelectedButton(
                                selectedMember: selectedMember,
                                isVisible: selectedMember.map { listModel.visibleMembers.contains($0) } ?? false,
                                scroller: scroller
                            )
                        }
                        if selectionMode.switchesAutomatically {
                            switchHistoryButton
                        }
                    }
                    .padding(.horizontal, AetherVisual.s1)
                    .frame(minHeight: AetherVisual.controlHeightCompact)
                    .background(AetherVisual.dynamicControlGlassFill, in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(AetherVisual.controlGlassOuterStroke, lineWidth: 0.5)
                    }
                }
                if let customGroup {
                    Text(AppLocalization.string("Custom"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AetherVisual.secondaryText)
                        .padding(.horizontal, AetherVisual.sCompact)
                        .padding(.vertical, AetherVisual.s1)
                        .background(
                            AetherVisual.subtleFill,
                            in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                        }
                        .accessibilityIdentifier("proxy-group-custom-badge")
                    Button {
                        onEditCustomGroup(customGroup)
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .buttonStyle(.aetherGlassCapsule(tier: .compact))
                    .disabled(!canEditOverrides)
                    .help(AppLocalization.string("Edit group"))
                    .accessibilityLabel(AppLocalization.string("Edit group"))
                    .accessibilityIdentifier("proxy-edit-custom-group")
                }
                if isManuallySelectable, !isGlobalGroup {
                    selectionModeMenu
                        .disabled(
                            inputs.isTransitioning
                                || inputs.isSwitchingNetworkEngine
                                || !canEditOverrides
                                || (group.memberCount <= 1 && selectionMode == .manual)
                        )
                }
                ProxyGroupTestLatencyButton(
                    groupName: group.name,
                    hasTestableMembers: hasTestableMembers,
                    latencyStore: tunnel.latencyStore,
                    action: {
                        activeLatencyTask?.cancel()
                        activeLatencyTask = Task {
                            await tunnel.testProxyLatency(group: group.name)
                        }
                    },
                    onCancel: {
                        activeLatencyTask?.cancel()
                        activeLatencyTask = nil
                        tunnel.cancelProxyLatency(group: group.name)
                    }
                )
                Button {
                    showsLatencySettingsPopover = true
                } label: {
                    Image(systemName: "slider.horizontal.2.square")
                }
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .help(AppLocalization.string("Latency test URL & timeout"))
                .accessibilityLabel(AppLocalization.string("Latency test URL & timeout"))
                .accessibilityIdentifier("proxy-latency-settings-button")
                .popover(isPresented: $showsLatencySettingsPopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: AetherVisual.s3) {
                        Text(AppLocalization.string("Latency Test Settings"))
                            .font(.headline)
                        LatencyTestSettingsControls()
                    }
                    .padding(AetherVisual.s4)
                    .frame(width: 380)
                }
            }
        }
        .sheet(item: $inspectedNodeDetail) { detail in
            ProxyNodeDetailSheet(detail: detail)
        }
    }

    private var facetFilterChipStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AetherVisual.s1) {
                let hasFacet = favoritesOnly || selectedRegionCode != nil || selectedProtocolFilter != nil
                facetChip(title: AppLocalization.string("All"), isSelected: !hasFacet) {
                    favoritesOnly = false
                    selectedRegionCode = nil
                    selectedProtocolFilter = nil
                }
                if !favoriteNodes.isEmpty || favoritesOnly {
                    facetChip(
                        title: "★ \(AppLocalization.string("Favorites"))",
                        isSelected: favoritesOnly
                    ) {
                        favoritesOnly.toggle()
                    }
                }
                ForEach(listModel.availableRegions.prefix(12), id: \.code) { region in
                    facetChip(
                        title: AetherRegionFlag.filterChipTitle(for: region),
                        isSelected: selectedRegionCode == region.code
                    ) {
                        selectedRegionCode = (selectedRegionCode == region.code) ? nil : region.code
                    }
                }
                if !listModel.availableRegions.isEmpty && !listModel.availableProtocols.isEmpty {
                    Divider()
                        .frame(height: AetherVisual.inlineSeparatorHeight)
                        .padding(.horizontal, AetherVisual.sMicro)
                }
                ForEach(listModel.availableProtocols.prefix(8), id: \.self) { proto in
                    facetChip(
                        title: proto,
                        isSelected: selectedProtocolFilter == proto
                    ) {
                        selectedProtocolFilter = (selectedProtocolFilter == proto) ? nil : proto
                    }
                }
            }
            .padding(.vertical, AetherVisual.sMicro)
        }
    }

    private func facetChip(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous)
        return Button(action: action) {
            Text(verbatim: title)
                .font(.caption.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                .padding(.horizontal, AetherVisual.sRow)
                .padding(.vertical, AetherVisual.s1)
                .background(
                    isSelected ? AetherVisual.instrumentChipSelected : AetherVisual.instrumentChipTrack,
                    in: shape
                )
                .overlay {
                    shape
                        .strokeBorder(
                            isSelected ? AetherVisual.instrumentChipSelectedStroke : AetherVisual.subtleHairlineStroke,
                            lineWidth: 0.5
                        )
                }
        }
        .buttonStyle(.aetherLiquidChip)
    }

    private func nodeCountText(displayedCount: Int, totalCount: Int) -> some View {
        let text = displayedCount == totalCount
            ? AppLocalization.format("%lld nodes", Int64(totalCount))
            : AppLocalization.format("%lld of %lld nodes", Int64(displayedCount), Int64(totalCount))
        return Text(text)
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .accessibilityIdentifier("proxy-group-node-count")
    }

    private var filteredEmptyState: some View {
        ContentUnavailableView {
            Label(
                AppLocalization.string("No matching nodes"),
                systemImage: "magnifyingglass"
            )
        } description: {
            Text(
                filtersAIAvailableOnly
                    ? AppLocalization.string("Try clearing filters or running an AI availability check from Overview.")
                    : AppLocalization.string("No nodes in this group match your current search or filters.")
            )
        } actions: {
            Button(AppLocalization.string("Clear filters")) {
                withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                    searchText = ""
                    filtersAIAvailableOnly = false
                    hidesTimedOutNodes = false
                    favoritesOnly = false
                    selectedRegionCode = nil
                    selectedProtocolFilter = nil
                }
            }
            .aetherButton()
            .accessibilityIdentifier("proxy-clear-filters")
        }
        .frame(maxWidth: .infinity)
        .padding(AetherVisual.s4)
    }

    private var hideTimedOutFilterPill: some View {
        Button {
            withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                hidesTimedOutNodes = false
            }
        } label: {
            HStack(spacing: AetherVisual.s1) {
                Image(systemName: "eye.slash")
                    .font(.caption.weight(.semibold))
                Text(AppLocalization.string("Hiding timed-out"))
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Image(systemName: "xmark.circle.fill")
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(AetherReadableTint(color: .orange))
            .padding(.horizontal, AetherVisual.s2)
            .padding(.vertical, AetherVisual.s1)
            .background(AetherVisual.tintFill(.orange), in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(AetherVisual.tintBorder(.orange), lineWidth: 0.5)
            }
        }
        .buttonStyle(.aetherLiquidChip)
        .help(AppLocalization.string("Clear timed-out filter"))
        .accessibilityLabel(AppLocalization.string("Clear timed-out filter"))
        .accessibilityIdentifier("proxy-filter-hide-timed-out-pill")
    }

    private var batchSelectToggleButton: some View {
        Button {
            withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                isBatchSelectionMode.toggle()
                if !isBatchSelectionMode {
                    selectedNodeNames.removeAll()
                    batchCopiedCount = nil
                }
            }
        } label: {
            Group {
                if isBatchSelectionMode {
                    Text(AppLocalization.string("Done"))
                } else {
                    Label(AppLocalization.string("Select"), systemImage: "checklist")
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(isBatchSelectionMode ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(AetherVisual.secondaryText))
            .padding(.horizontal, AetherVisual.sCompact)
            .padding(.vertical, AetherVisual.s1)
            .background(
                isBatchSelectionMode ? AetherVisual.selectionFill : Color.clear,
                in: Capsule()
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.aetherLiquidChip)
        .accessibilityIdentifier("proxy-batch-select-toggle")
    }

    private func batchActionBar(rows: [ProxyMemberTableItem]) -> some View {
        let displayedMembers = rows.map(\.member)
        let selectedInOrder = displayedMembers.filter { selectedNodeNames.contains($0) }
        let allDisplayedSelected = !displayedMembers.isEmpty && selectedInOrder.count == displayedMembers.count
        let testableSelected = selectedInOrder.filter {
            !isBuiltInOutlet($0) && (inputs.inventory.recognitions[$0]?.isSelectable ?? true)
        }
        let hideableSelected = selectedInOrder.filter {
            !isBuiltInOutlet($0) && !inputs.groupNames.contains($0)
        }
        let isGroupSweeping = tunnel.latencyStore.proxyLatencyRequests.contains(group.name)

        return AetherWrapPairLayout(horizontalGap: AetherVisual.s3, verticalGap: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                Text(
                    selectedInOrder.isEmpty
                        ? AppLocalization.string("Select nodes")
                        : AppLocalization.format("%lld selected", Int64(selectedInOrder.count))
                )
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(selectedInOrder.isEmpty ? AnyShapeStyle(AetherVisual.secondaryText) : AnyShapeStyle(.primary))
                .accessibilityIdentifier("proxy-batch-selection-count")

                Button(allDisplayedSelected ? AppLocalization.string("Clear") : AppLocalization.string("Select All")) {
                    if allDisplayedSelected {
                        selectedNodeNames.subtract(displayedMembers)
                    } else {
                        selectedNodeNames.formUnion(displayedMembers)
                    }
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(displayedMembers.isEmpty)
                .accessibilityIdentifier("proxy-batch-select-all")
            }

            AetherFlowLayout(spacing: AetherVisual.s2) {
                if isBatchTestingLatency {
                    Button {
                        activeBatchLatencyTask?.cancel()
                        activeBatchLatencyTask = nil
                        isBatchTestingLatency = false
                    } label: {
                        Label(AppLocalization.string("Stop"), systemImage: "xmark.circle")
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .accessibilityIdentifier("proxy-batch-stop-latency")
                } else {
                    Button {
                        startBatchLatencyTest(members: testableSelected)
                    } label: {
                        Label(AppLocalization.string("Test Latency"), systemImage: "bolt")
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .disabled(testableSelected.isEmpty || isGroupSweeping)
                    .accessibilityIdentifier("proxy-batch-test-latency")
                }

                Menu {
                    Button {
                        copyBatchShareLinks(resolveSharePayloads(for: hideableSelected))
                    } label: {
                        Label(AppLocalization.string("Copy Share Links"), systemImage: "doc.on.doc")
                    }
                    Button {
                        showBatchQRCode(resolveSharePayloads(for: hideableSelected))
                    } label: {
                        Label(AppLocalization.string("Show QR Code…"), systemImage: "qrcode")
                    }
                } label: {
                    if let batchCopiedCount {
                        Label(
                            AppLocalization.format("Copied %lld links", Int64(batchCopiedCount)),
                            systemImage: "checkmark"
                        )
                    } else {
                        Label(AppLocalization.string("Share Links"), systemImage: "square.and.arrow.up")
                    }
                }
                .menuIndicator(.hidden)
                .aetherButton()
                .controlSize(.small)
                .fixedSize()
                .disabled(hideableSelected.isEmpty)
                .accessibilityIdentifier("proxy-batch-share-links")

                Button {
                    hideNodes(hideableSelected)
                } label: {
                    Label(AppLocalization.string("Hide Selected"), systemImage: "eye.slash")
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(hideableSelected.isEmpty || !canEditOverrides || isApplyingBatchOverride)
                .accessibilityIdentifier("proxy-batch-hide-selected")

                Button {
                    onCreateGroupFromSelection(selectedInOrder)
                } label: {
                    Label(AppLocalization.string("Create Group"), systemImage: "rectangle.stack.badge.plus")
                }
                .aetherButton(prominent: true)
                .controlSize(.small)
                .disabled(selectedInOrder.isEmpty || !canEditOverrides || isApplyingBatchOverride)
                .accessibilityIdentifier("proxy-batch-create-group")
            }
        }
        .padding(.horizontal, AetherVisual.s3)
        .padding(.vertical, AetherVisual.s2)
        .background(
            AetherVisual.subtleFill,
            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("proxy-batch-action-bar")
    }

    private var aiFilterPill: some View {
        let label = AppLocalization.string("AI Available")
        let shape = Capsule()
        return Button {
            withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                filtersAIAvailableOnly.toggle()
            }
        } label: {
            HStack(spacing: AetherVisual.s1) {
                Image(systemName: filtersAIAvailableOnly ? "sparkles" : "sparkle")
                    .font(.caption.weight(.semibold))
                Text(label)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(
                filtersAIAvailableOnly
                    ? AnyShapeStyle(AetherReadableTint(color: .green))
                    : AnyShapeStyle(AetherVisual.secondaryText)
            )
            .padding(.horizontal, AetherVisual.s3)
            .frame(minHeight: AetherVisual.controlHeightCompact)
            .contentShape(shape)
            .aetherControlGlass(in: shape, tint: filtersAIAvailableOnly ? .green : nil)
        }
        .buttonStyle(.aetherLiquidChip)
        .help(
            AppLocalization.string("Show only nodes verified as AI-available by an egress check")
        )
        .accessibilityLabel(label)
        .accessibilityAddTraits(filtersAIAvailableOnly ? [.isSelected] : [])
        .accessibilityIdentifier("proxy-filter-ai-available")
    }

    private var layoutToggle: some View {
        Button {
            withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                usesGridLayout.toggle()
            }
        } label: {
            Image(systemName: usesGridLayout ? "list.bullet" : "square.grid.2x2")
                .font(.caption.weight(.medium))
                .foregroundStyle(AetherVisual.secondaryText)
                .padding(.horizontal, AetherVisual.sCompact)
                .padding(.vertical, AetherVisual.s1)
                .contentShape(RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
                .aetherSymbolReplaceTransition(reduceMotion: reduceMotion)
        }
        .buttonStyle(.aetherLiquidChip)
        .help(layoutToggleTitle)
        .accessibilityLabel(layoutToggleTitle)
        .accessibilityIdentifier("proxy-layout-toggle")
    }

    private var layoutToggleTitle: String {
        usesGridLayout
            ? AppLocalization.string("Show as list")
            : AppLocalization.string("Show as grid")
    }

    /// Manual, fastest or failover, in a compact menu instead of a row of
    /// its own that pushed the nodes down.
    private var selectionModeMenu: some View {
        let canChangeMode = !inputs.isTransitioning
            && !inputs.isSwitchingNetworkEngine
            && canEditOverrides
            && (group.memberCount > 1 || selectionMode != .manual)
        return Menu {
            Picker(
                AppLocalization.string("Node selection"),
                selection: Binding(
                    get: { selectionMode },
                    set: { mode in
                        guard group.memberCount > 1 || mode == .manual else { return }
                        Task {
                            await tunnel.setProxySelectionMode(
                                group: group.name,
                                mode: mode
                            )
                        }
                    }
                )
            ) {
                ForEach(ProxySelectionMode.allCases, id: \.self) { mode in
                    Label(mode.localizedTitle, systemImage: mode.symbol)
                        .tag(mode)
                        .disabled(group.memberCount <= 1 && mode != .manual)
                }
            }
            .pickerStyle(.inline)
            Divider()
            Text(selectionMode.localizedExplanation)
                .accessibilityIdentifier("proxy-selection-mode-explanation")
        } label: {
            AetherVisual.menuButtonText(
                title: selectionMode.localizedTitle,
                systemImage: selectionMode.symbol
            )
        }
        .menuIndicator(.hidden)
        .menuStyle(.button)
        .buttonStyle(.aetherGlassCapsule(tier: .compact))
        .controlSize(.small)
        .fixedSize()
        .disabled(!canChangeMode)
        .help(selectionMode.localizedExplanation)
        .accessibilityLabel(AppLocalization.string("Node selection"))
        .accessibilityValue(selectionMode.localizedTitle)
        .accessibilityIdentifier("proxy-selection-mode-\(group.name)")
    }

    private var switchHistoryButton: some View {
        Button {
            showsSwitchHistory.toggle()
        } label: {
            Image(systemName: "clock.arrow.circlepath")
                .font(.caption.weight(.medium))
                .foregroundStyle(showsSwitchHistory ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(AetherVisual.secondaryText))
                .padding(.horizontal, AetherVisual.sCompact)
                .padding(.vertical, AetherVisual.s1)
                .background(
                    showsSwitchHistory ? AetherVisual.selectionFill : Color.clear,
                    in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
        }
        .buttonStyle(.aetherLiquidChip)
        .help(AppLocalization.string("Automatic switches"))
        .accessibilityLabel(AppLocalization.string("Automatic switches"))
        .accessibilityIdentifier("proxy-switch-history-button")
        .popover(isPresented: $showsSwitchHistory, arrowEdge: .bottom) {
            ProxySwitchHistoryView(events: tunnel.proxySwitchLog.events(forGroup: group.name))
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker(AppLocalization.string("Sort"), selection: $sort) {
                ForEach(ProxyNodeSort.allCases) { option in
                    Text(option.localizedTitle).tag(option)
                }
            }
            .pickerStyle(.inline)
            Divider()
            Toggle(AppLocalization.string("Hide timed-out nodes"), isOn: $hidesTimedOutNodes)
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.caption.weight(.medium))
                .foregroundStyle(sort != .default || hidesTimedOutNodes ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(AetherVisual.secondaryText))
                .padding(.horizontal, AetherVisual.sCompact)
                .padding(.vertical, AetherVisual.s1)
                .contentShape(RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.aetherLiquidChip)
        .fixedSize()
        .help(AppLocalization.format("Sort: %@", sort.localizedTitle))
        .accessibilityLabel(AppLocalization.string("Sort"))
        .accessibilityValue(sort.localizedTitle)
        .accessibilityIdentifier("proxy-sort-picker")
    }

    /// What a group that picks its own node does, so its rows not being
    /// clickable is explained rather than discovered.
    private var automaticGroupNote: String {
        switch group.strategy.lowercased() {
        case "url-test": AppLocalization.string("This group automatically uses the node with the lowest latency.")
        case "fallback": AppLocalization.string("This group uses the first node that responds, in list order.")
        case "load-balance": AppLocalization.string("This group spreads connections across its nodes.")
        case "smart": AppLocalization.string("This group chooses a node automatically based on latency and stability.")
        default: AppLocalization.string("This group chooses its node automatically.")
        }
    }

    // MARK: Nodes

    @ViewBuilder
    private func nodeList(rows: [ProxyMemberTableItem]) -> some View {
        // Lazy: a group can hold hundreds of nodes.
        ProxyMembersCollectionView(
            rows: rows,
            usesGridLayout: usesGridLayout,
            gridColumnCount: gridColumnCount
        ) { row in
            nodeRow(row, isCompact: usesGridLayout)
        }
        .animation(
            rows.count <= 60 ? AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion) : nil,
            value: rows.map(\.id)
        )
    }

    private func resolveSharePayload(for member: String) -> ProxySharePayload? {
        guard let profile = tunnel.activeProfile else { return nil }
        return ProxySharePayloadIndex.payload(
            forMember: member,
            yaml: profile.yaml,
            nativeNodes: profile.nativeNodes,
            chainedProxies: inputs.chainedOverrides
        )
    }

    private func resolveSharePayloads(for members: [String]) -> [(member: String, share: ProxySharePayload)] {
        guard !members.isEmpty, let profile = tunnel.activeProfile else { return [] }
        let resolved = ProxySharePayloadIndex.payloads(
            forMembers: Set(members),
            yaml: profile.yaml,
            nativeNodes: profile.nativeNodes,
            chainedProxies: inputs.chainedOverrides
        )
        return members.compactMap { member in
            guard let share = resolved[member] else { return nil }
            return (member, share)
        }
    }

    private func nodeRow(_ row: ProxyMemberTableItem, isCompact: Bool) -> some View {
        let canShareNode = !isBuiltInOutlet(row.member) && !inputs.groupNames.contains(row.member)
        let canHideThisNode = canShareNode
        let canDrillIntoGroup = inputs.groupNames.contains(row.member) && row.member != group.name
        return ProxyNodeRow(
            groupName: group.name,
            row: row,
            canSelect: canSelect,
            showsSelectionControl: isManuallySelectable,
            canEditOverrides: canEditOverrides,
            isCompact: isCompact,
            isBatchSelectionMode: isBatchSelectionMode,
            isBatchSelected: selectedNodeNames.contains(row.member),
            isFavorite: favoriteNodes.contains(row.member),
            canShareNode: canShareNode,
            latencyStore: tunnel.latencyStore,
            tunnel: tunnel,
            onToggleFavorite: {
                _ = favoritesStore.toggle(row.member)
                favoriteNodes = favoritesStore.allFavorites
            },
            onInspectDetails: {
                if let yaml = tunnel.activeProfile?.yaml {
                    let details = ProxyNodeDetailExtractor.extractDetails(from: yaml)
                    inspectedNodeDetail = details[row.member] ?? ProxyNodeDetail(
                        name: row.member,
                        protocolType: row.protocolName ?? "unknown",
                        server: "—"
                    )
                }
            },
            onSelect: {
                guard canSelect, row.isSelectable else { return }
                pendingSelections[group.name] = row.member
                Task {
                    if isAutomaticSelectionMode, !isGlobalGroup {
                        await tunnel.setProxySelectionMode(group: group.name, mode: .manual)
                    }
                    await tunnel.selectProxy(group: group.name, member: row.member)
                    if pendingSelections[group.name] == row.member {
                        pendingSelections[group.name] = nil
                    }
                    if !tunnel.isConnected,
                       tunnel.proxySelectionMessages[group.name] == nil,
                       tunnel.proxySelections[group.name]?.selectedMember == row.member {
                        lastSelectedNodeName = row.member
                        nextConnectionNoteToken = UUID()
                        showsNextConnectionNote = true
                    }
                }
            },
            onToggleBatchSelection: {
                if selectedNodeNames.contains(row.member) {
                    selectedNodeNames.remove(row.member)
                } else {
                    selectedNodeNames.insert(row.member)
                }
            },
            onTest: {
                guard row.isSelectable else { return }
                Task { await tunnel.testSingleProxyLatency(group: group.name, member: row.member) }
            },
            onEditChained: row.chainedOverride.map { item in
                { onEditChainedProxy(item) }
            },
            onCopyShareLink: canShareNode ? {
                guard let info = resolveSharePayload(for: row.member) else { return }
                NSPasteboard.general.clearContents()
                _ = NSPasteboard.general.setString(info.uri, forType: .string)
            } : nil,
            onShowQRCode: canShareNode ? {
                guard let info = resolveSharePayload(for: row.member) else { return }
                onShowQRCode(row.member, info.uri, info.subtitle)
            } : nil,
            onHideNode: canHideThisNode ? {
                hideNodes([row.member])
            } : nil,
            onDrillIntoGroup: canDrillIntoGroup ? {
                onDrillIntoGroup(row.member)
            } : nil
        )
        .id(row.member)
    }

    private func startBatchLatencyTest(members: [String]) {
        activeBatchLatencyTask?.cancel()
        guard !members.isEmpty else { return }
        let tunnelRef = tunnel
        let groupName = group.name
        isBatchTestingLatency = true
        activeBatchLatencyTask = Task {
            defer {
                isBatchTestingLatency = false
                activeBatchLatencyTask = nil
            }
            await withTaskGroup(of: Void.self) { taskGroup in
                var iterator = members.makeIterator()
                var active = 0
                while active < 6, let member = iterator.next() {
                    active += 1
                    taskGroup.addTask {
                        await tunnelRef.testSingleProxyLatency(group: groupName, member: member)
                    }
                }
                while await taskGroup.next() != nil {
                    if Task.isCancelled {
                        taskGroup.cancelAll()
                        break
                    }
                    if let nextMember = iterator.next() {
                        taskGroup.addTask {
                            await tunnelRef.testSingleProxyLatency(group: groupName, member: nextMember)
                        }
                    }
                }
            }
        }
    }

    private func copyBatchShareLinks(_ items: [(member: String, share: ProxySharePayload)]) {
        guard !items.isEmpty else { return }
        let payload = items.map(\.share.uri).joined(separator: "\n")
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(payload, forType: .string) {
            let count = items.count
            batchCopiedCount = count
            Task {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                if batchCopiedCount == count {
                    batchCopiedCount = nil
                }
            }
        }
    }

    private func showBatchQRCode(_ items: [(member: String, share: ProxySharePayload)]) {
        guard !items.isEmpty else { return }
        if items.count == 1 {
            let item = items[0]
            onShowQRCode(item.member, item.share.uri, item.share.subtitle)
            return
        }
        let payload = items.map(\.share.uri).joined(separator: "\n")
        onShowQRCode(
            AppLocalization.format("%lld selected", Int64(items.count)),
            payload,
            AppLocalization.format("Exportable links for %lld nodes", Int64(items.count))
        )
    }

    private func hideNodes(_ members: [String]) {
        guard canEditOverrides, !members.isEmpty else { return }
        overrideActionError = nil
        var overrides = tunnel.activeProfileOverrides
        for member in members {
            let trimmed = member.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !overrides.hiddenNodeKeywords.contains(where: {
                      $0.caseInsensitiveCompare(trimmed) == .orderedSame
                  }) else {
                continue
            }
            overrides.hiddenNodeKeywords.append(trimmed)
        }
        isApplyingBatchOverride = true
        Task {
            let saved = await tunnel.setProfileOverrides(overrides)
            isApplyingBatchOverride = false
            if saved {
                selectedNodeNames.subtract(members)
            } else {
                overrideActionError = (tunnel.profileMessageIsError ? tunnel.profileMessage : nil)
                    ?? AppLocalization.string("Could not save overrides. Check the active profile and try again.")
            }
        }
    }

    /// DIRECT and REJECT are not servers: a delay measured through them says
    /// nothing about choosing a node, and a slow direct probe read as a fault.
    /// A profile node of `type: direct` behaves the same under another name.
    private func isBuiltInOutlet(_ member: String) -> Bool {
        let outlets: Set<String> = ["DIRECT", "REJECT", "REJECT-DROP"]
        return outlets.contains(member.uppercased())
            || outlets.contains(inputs.inventory.protocols[member]?.uppercased() ?? "")
    }

    private var isGlobalGroup: Bool {
        group.name == "GLOBAL"
    }
}

private struct ProxyLocateSelectedButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let selectedMember: String?
    let isVisible: Bool
    let scroller: ScrollViewProxy

    var body: some View {
        let title = AppLocalization.string("Locate current node")
        let isDisabled = selectedMember == nil || !isVisible
        Button {
            guard let selectedMember, isVisible else { return }
            withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                scroller.scrollTo(selectedMember, anchor: .center)
            }
        } label: {
            Image(systemName: "scope")
                .font(.caption.weight(.medium))
                .foregroundStyle(isDisabled ? AnyShapeStyle(AetherVisual.tertiaryText) : AnyShapeStyle(AetherVisual.secondaryText))
                .padding(.horizontal, AetherVisual.sCompact)
                .padding(.vertical, AetherVisual.s1)
                .contentShape(RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
        }
        .buttonStyle(.aetherLiquidChip)
        .disabled(isDisabled)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityIdentifier("proxy-locate-current-node")
    }
}

private struct ProxyMembersCollectionView<RowContent: View>: View {
    let rows: [ProxyMemberTableItem]
    let usesGridLayout: Bool
    let gridColumnCount: Int
    let nodeRow: (ProxyMemberTableItem) -> RowContent

    var body: some View {
        Group {
            if usesGridLayout {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: AetherVisual.s2),
                        count: max(1, gridColumnCount)
                    ),
                    spacing: AetherVisual.s2
                ) {
                    ForEach(rows, content: nodeRow)
                }
            } else {
                LazyVStack(spacing: AetherVisual.sCompact) {
                    ForEach(rows, content: nodeRow)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppLocalization.string("Proxy group members"))
        .accessibilityIdentifier("proxy-group-members-table")
    }
}

private struct ActiveProxyGroupAIObservingList<RowContent: View, EmptyContent: View>: View {
    @ObservedObject var egressStore: EgressProbeStore
    let rows: [ProxyMemberTableItem]
    let onEgressChange: () -> Void
    let nodeRow: (ProxyMemberTableItem) -> RowContent
    let emptyView: () -> EmptyContent
    let usesGridLayout: Bool
    let gridColumnCount: Int

    var body: some View {
        Group {
            if rows.isEmpty {
                emptyView()
            } else {
                ProxyMembersCollectionView(
                    rows: rows,
                    usesGridLayout: usesGridLayout,
                    gridColumnCount: gridColumnCount,
                    nodeRow: nodeRow
                )
            }
        }
        .onChange(of: egressStore.cache) { _, _ in
            onEgressChange()
        }
    }
}

/// Observes `ProxyLatencyStore` only when the user sorts by latency or hides timed-out nodes.
/// Coalesces 100ms batch ticks into ~300ms windows so large lists do not thrash layout.
private struct ActiveProxyGroupLatencySortedList<RowContent: View, EmptyContent: View>: View {
    let groupName: String
    @ObservedObject var latencyStore: ProxyLatencyStore
    @ObservedObject var egressStore: EgressProbeStore
    let observesEgress: Bool
    let rows: [ProxyMemberTableItem]
    let onLatencyChange: () -> Void
    let onEgressChange: () -> Void
    let nodeRow: (ProxyMemberTableItem) -> RowContent
    let emptyView: () -> EmptyContent
    let usesGridLayout: Bool
    let gridColumnCount: Int
    @State private var coalescedLatencyTask: Task<Void, Never>?

    var body: some View {
        let memberPrefix = "\(groupName):"
        Group {
            if rows.isEmpty {
                emptyView()
            } else {
                ProxyMembersCollectionView(
                    rows: rows,
                    usesGridLayout: usesGridLayout,
                    gridColumnCount: gridColumnCount,
                    nodeRow: nodeRow
                )
            }
        }
        .onChange(of: latencyStore.proxyLatencies[groupName]) { _, _ in
            scheduleLatencyRefresh()
        }
        .onChange(of: latencyStore.proxyLatencyRequests.contains(groupName)) { _, isTesting in
            if isTesting {
                scheduleLatencyRefresh()
            } else {
                flushLatencyRefreshNow()
            }
        }
        .onChange(of: latencyStore.memberLatencyRequests) { previous, current in
            let prevForGroup = previous.filter { $0.hasPrefix(memberPrefix) }
            let nextForGroup = current.filter { $0.hasPrefix(memberPrefix) }
            if prevForGroup != nextForGroup {
                scheduleLatencyRefresh()
            }
        }
        .onChange(of: egressStore.cache) { _, _ in
            if observesEgress {
                onEgressChange()
            }
        }
        .onChange(of: groupName) { _, _ in
            coalescedLatencyTask?.cancel()
            coalescedLatencyTask = nil
        }
        .onDisappear {
            coalescedLatencyTask?.cancel()
            coalescedLatencyTask = nil
        }
    }

    private func scheduleLatencyRefresh() {
        guard latencyStore.proxyLatencyRequests.contains(groupName) else {
            flushLatencyRefreshNow()
            return
        }
        guard coalescedLatencyTask == nil else { return }
        coalescedLatencyTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            coalescedLatencyTask = nil
            onLatencyChange()
        }
    }

    private func flushLatencyRefreshNow() {
        coalescedLatencyTask?.cancel()
        coalescedLatencyTask = nil
        onLatencyChange()
    }
}

private struct ProxyGroupTestLatencyButton: View {
    let groupName: String
    let hasTestableMembers: Bool
    @ObservedObject var latencyStore: ProxyLatencyStore
    let action: () -> Void
    let onCancel: () -> Void

    var body: some View {
        let isTesting = latencyStore.proxyLatencyRequests.contains(groupName)
        HStack(spacing: AetherVisual.glassMinimumSpacing) {
            testLatencyButton(isTesting: isTesting)
                // Retain .aetherButton(prominent: !isTesting) outside the innermost
                // Liquid Glass style for v3.5.2 regression guard compatibility.
                .aetherButton(prominent: !isTesting)
                .disabled(isTesting || !hasTestableMembers)
                .help(lastTestedHelp)
                .accessibilityIdentifier("proxy-test-latency-\(groupName)")

            if isTesting {
                Button(action: onCancel) {
                    Image(systemName: "xmark.circle")
                }
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .help(AppLocalization.string("Stop testing"))
                .accessibilityLabel(AppLocalization.string("Stop testing"))
                .accessibilityIdentifier("proxy-cancel-latency-\(groupName)")
            }
        }
    }

    @ViewBuilder
    private func testLatencyButton(isTesting: Bool) -> some View {
        let base = Button(action: action) {
            AetherProgressButtonLabel(AppLocalization.string("Test latency"), systemImage: "bolt", isWorking: isTesting)
                .fixedSize(horizontal: true, vertical: false)
                .frame(minWidth: 72)
        }
        if isTesting {
            base.buttonStyle(.aetherGlassCapsule(tier: .compact))
        } else {
            base.buttonStyle(.aetherGlassProminent(tier: .compact))
        }
    }

    private var lastTestedHelp: String {
        guard hasTestableMembers else {
            return AppLocalization.string("This group has no testable nodes")
        }
        guard let latest = latencyStore.latencyMeasuredAt[groupName]?.values.max() else {
            return AppLocalization.string("Test latency for current group nodes")
        }
        return AppLocalization.format(
            "Last tested at %@",
            AppLocalization.date(latest, date: .omitted, time: .standard)
        )
    }
}

// MARK: - Node row

/// High-signal proxy node card (or aligned list row) sitting directly on the
/// page canvas: region code + name + selection/drilldown on the top row,
/// borderless plain-text metadata + semantic `AetherLatencyDot` on the bottom.
private struct ProxyNodeRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let groupName: String
    let row: ProxyMemberTableItem
    let canSelect: Bool
    let showsSelectionControl: Bool
    let canEditOverrides: Bool
    var isCompact = false
    var isBatchSelectionMode = false
    var isBatchSelected = false
    var isFavorite = false
    var canShareNode = false
    let latencyStore: ProxyLatencyStore
    let tunnel: TunnelManager
    var onToggleFavorite: (() -> Void)? = nil
    var onInspectDetails: (() -> Void)? = nil
    let onSelect: () -> Void
    var onToggleBatchSelection: () -> Void = {}
    let onTest: () -> Void
    var onEditChained: (() -> Void)? = nil
    var onCopyShareLink: (() -> Void)? = nil
    var onShowQRCode: (() -> Void)? = nil
    var onHideNode: (() -> Void)? = nil
    var onDrillIntoGroup: (() -> Void)? = nil
    @State private var isHovered = false

    private var isSelectionDisabled: Bool {
        if isBatchSelectionMode {
            return false
        }
        return (row.isBusy && !row.isPending) || !canSelect || !row.isSelectable
    }

    private var isRowInteractive: Bool {
        isBatchSelectionMode || showsSelectionControl
    }

    private var isRowHighlighted: Bool {
        isBatchSelectionMode ? isBatchSelected : row.isSelected
    }

    private var suppressesTopRightCheckmark: Bool {
        onDrillIntoGroup != nil && !isBatchSelectionMode
    }

    private var rowPrimaryAction: () -> Void {
        isBatchSelectionMode ? onToggleBatchSelection : onSelect
    }

    private var subgroupLeafHint: String? {
        guard onDrillIntoGroup != nil else { return nil }
        let leaf = tunnel.resolvedLeafNode(from: row.member)
        if !leaf.isEmpty, leaf != row.member {
            return leaf
        }
        if let selected = tunnel.proxySelections[row.member]?.selectedMember,
           !selected.isEmpty,
           selected != row.member {
            return selected
        }
        return nil
    }

    private var accessibilityValueSummary: String {
        var parts: [String] = []
        if let leafHint = subgroupLeafHint {
            parts.append(leafHint)
        }
        if let protocolName = row.protocolName {
            if let transportName = row.transportName, !transportName.isEmpty {
                parts.append("\(protocolName) \(transportName)")
            } else {
                parts.append(protocolName)
            }
        }
        if let dialer = row.dialerProxy {
            parts.append(AppLocalization.format("via %@", dialer))
        }
        if !showsSelectionControl && row.isSelected {
            parts.append(AppLocalization.string("Current"))
        }
        if let badge = row.badge {
            parts.append(
                badge == .preferred
                    ? AppLocalization.string("Preferred")
                    : AppLocalization.string("Backup in use")
            )
        }
        if let report = tunnel.egressProbeStore.report(forNode: row.member) {
            parts.append(
                report.isAIAvailable
                    ? AppLocalization.string("AI")
                    : AppLocalization.string("AI Limited")
            )
        }
        if let recognition = row.recognition, !recognition.isSelectable {
            parts.append(recognition.localizedTitle)
        }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        Group {
            if isCompact {
                gridCardBody
            } else {
                listRowBody
            }
        }
        .onHover { isHovered = $0 }
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isHovered)
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: isRowHighlighted)
        .contextMenu {
            if showsSelectionControl {
                Button(AppLocalization.string("Switch to this node"), action: onSelect)
                    .disabled((row.isBusy && !row.isPending) || !canSelect || !row.isSelectable)
            }
            if row.showsLatency {
                Button(AppLocalization.string("Test latency"), action: onTest)
                    .disabled(!row.isSelectable)
            }
            if let onToggleFavorite {
                Button(action: onToggleFavorite) {
                    Label(
                        isFavorite
                            ? AppLocalization.string("Unpin Favorite")
                            : AppLocalization.string("Pin to Favorites"),
                        systemImage: isFavorite ? "star.slash" : "star.fill"
                    )
                }
            }
            if let onInspectDetails, row.showsLatency {
                Button(action: onInspectDetails) {
                    Label(AppLocalization.string("View Node Details…"), systemImage: "info.circle")
                }
            }
            if let onCopyShareLink, let onShowQRCode, canShareNode {
                Divider()
                Button(action: onCopyShareLink) {
                    Label(AppLocalization.string("Copy Share Link"), systemImage: "link")
                }
                Button(action: onShowQRCode) {
                    Label(AppLocalization.string("Show QR Code…"), systemImage: "qrcode")
                }
            }
            if let onEditChained {
                Divider()
                Button(AppLocalization.string("Edit Chained Proxy…"), action: onEditChained)
                    .disabled(!canEditOverrides)
            }
            if let onHideNode {
                Divider()
                Button(action: onHideNode) {
                    Label(AppLocalization.string("Hide This Node"), systemImage: "eye.slash")
                }
                .disabled(!canEditOverrides)
            }
            Divider()
            Button(AppLocalization.string("Copy node name")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(row.member, forType: .string)
            }
        }
    }

    private var gridCardBody: some View {
        let cardShape = RoundedRectangle(cornerRadius: AetherVisual.proxyNodeCardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s1) {
                if isRowInteractive {
                    Button(action: rowPrimaryAction) {
                        gridTopLine
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSelectionDisabled)
                    .accessibilityLabel(row.member)
                    .accessibilityValue(accessibilityValueSummary)
                    .accessibilityAddTraits(isRowHighlighted ? [.isSelected] : [])
                    .modifier(OptionalChainedProxyActionModifier(action: canEditOverrides ? onEditChained : nil))
                } else {
                    gridTopLine
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(row.member)
                        .accessibilityValue(accessibilityValueSummary)
                        .accessibilityAddTraits(isRowHighlighted ? [.isSelected] : [])
                        .modifier(OptionalChainedProxyActionModifier(action: canEditOverrides ? onEditChained : nil))
                }

                if let onDrillIntoGroup, !isBatchSelectionMode {
                    drillIntoGroupButton(onDrillIntoGroup)
                }
            }

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: AetherVisual.s2) {
                nodeMetadataLine
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let onEditChained, !isBatchSelectionMode {
                    editChainedButton(onEditChained)
                }
                if row.showsLatency {
                    ProxyNodeLatencyAccessory(
                        groupName: groupName,
                        member: row.member,
                        isNodeSelectable: row.isSelectable,
                        recognitionHint: row.recognition?.localizedTitle,
                        isCompact: true,
                        latencyStore: latencyStore,
                        tunnel: tunnel,
                        onTest: onTest
                    )
                } else {
                    builtInOutletReadout
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AetherVisual.s3)
        .padding(.vertical, AetherVisual.s3)
        .frame(maxWidth: .infinity, minHeight: AetherVisual.twoLineRowHeight, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(cardShape)
        .onTapGesture {
            guard isRowInteractive, !isSelectionDisabled else { return }
            rowPrimaryAction()
        }
        .background(cardFill, in: cardShape)
        .overlay {
            cardShape.strokeBorder(
                cardBorderStyle,
                lineWidth: isRowHighlighted ? AetherVisual.proxyNodeSelectedBorderWidth : 0.5
            )
        }
    }

    private var gridTopLine: some View {
        HStack(spacing: AetherVisual.s2) {
            if isBatchSelectionMode {
                batchCheckboxIcon
            } else if suppressesTopRightCheckmark, isRowHighlighted {
                Circle()
                    .fill(AetherVisual.liquidConnectedGreen)
                    .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    .accessibilityHidden(true)
            }
            AetherRegionCode(name: row.member, reservesSlot: false)
            Text(row.member)
                .font(.callout.weight(isRowHighlighted ? .semibold : .medium))
                .foregroundStyle(row.isSelectable ? AnyShapeStyle(.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                .strikethrough(!row.isSelectable)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(memberTooltip)
            Spacer(minLength: AetherVisual.s1)
            if row.showsLatency {
                AetherNodeMiniLatencyHistogram(
                    groupName: groupName,
                    member: row.member,
                    isHighlighted: isRowHighlighted,
                    latencyStore: latencyStore
                )
            }
            selectionAccessory
        }
    }

    /// Quiet borderless plain-text metadata joined by middots (`HY2 · AI 可用`,
    /// `VLESS · WS`, `策略组 · 首尔-Hysteria2-优化`), replacing stacked pills.
    private var nodeMetadataLine: some View {
        let baseText = primaryMetadataText
        let hasUnsupported = row.recognition.map { !$0.isSelectable } ?? false
        let hasBadge = row.badge != nil
        let hasLeadingBeforeUnsupported = baseText != nil
        let hasLeadingBeforeBadge = hasLeadingBeforeUnsupported || hasUnsupported
        let hasLeadingBeforeAI = hasLeadingBeforeBadge || hasBadge

        return HStack(spacing: AetherVisual.s1) {
            if let baseText {
                Text(verbatim: baseText)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(row.dialerProxy ?? baseText)
                    .accessibilityHidden(true)
            }
            if let recognition = row.recognition, !recognition.isSelectable {
                if hasLeadingBeforeUnsupported {
                    metadataSeparator
                }
                Text(AppLocalization.string("Unsupported"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherReadableTint(color: .orange))
                    .lineLimit(1)
                    .fixedSize()
                    .help(recognition.localizedTitle)
                    .accessibilityIdentifier("proxy-node-unsupported-badge-\(row.member)")
            }
            if let badge = row.badge {
                if hasLeadingBeforeBadge {
                    metadataSeparator
                }
                Text(
                    badge == .preferred
                        ? AppLocalization.string("Preferred")
                        : AppLocalization.string("Backup in use")
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(
                    AetherReadableTint(color: badge == .preferred ? .accentColor : .orange)
                )
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier(
                    badge == .preferred ? "proxy-node-badge-preferred" : "proxy-node-badge-backup"
                )
                .transition(.opacity)
            }
            ProxyNodeAIMetadataLabel(
                member: row.member,
                hasLeadingMetadata: hasLeadingBeforeAI,
                egressStore: tunnel.egressProbeStore
            )
        }
    }

    private var metadataSeparator: some View {
        Text(verbatim: "·")
            .font(.caption)
            .foregroundStyle(AetherVisual.tertiaryText)
            .accessibilityHidden(true)
    }

    private var primaryMetadataText: String? {
        var parts: [String] = []
        if let leafHint = subgroupLeafHint {
            parts.append(row.protocolName ?? AppLocalization.string("Proxy group"))
            parts.append(leafHint)
        } else if !row.showsLatency {
            let kind = (row.canonicalProtocolKind ?? row.member).uppercased()
            switch kind {
            case "DIRECT":
                parts.append(AppLocalization.string("Local network direct"))
            case "REJECT", "REJECT-DROP":
                parts.append(AppLocalization.string("Blocks matched traffic"))
            default:
                if let protocolName = row.protocolName {
                    parts.append(protocolName)
                }
            }
        } else if let protocolName = row.protocolName {
            parts.append(Self.abbreviatedProtocol(protocolName))
            if let transport = row.transportName?.trimmingCharacters(in: .whitespacesAndNewlines),
               !transport.isEmpty,
               transport.lowercased() != "tcp" {
                parts.append(transport.uppercased())
            }
        }
        if let dialer = row.dialerProxy {
            parts.append(AppLocalization.format("via %@", dialer))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func abbreviatedProtocol(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let upper = trimmed.uppercased()
        if upper == "HYSTERIA2" { return "HY2" }
        if upper == "HYSTERIA" { return "HY1" }
        if upper == "SHADOWSOCKS" { return "SS" }
        if upper == "SHADOWSOCKSR" { return "SSR" }
        return trimmed
    }

    private var builtInOutletReadout: some View {
        let kind = (row.canonicalProtocolKind ?? row.member).uppercased()
        let tint: Color = switch kind {
        case "DIRECT": .green
        case "REJECT", "REJECT-DROP": .red
        default: .secondary
        }
        return AetherLatencyDot(
            text: row.protocolName ?? kind,
            color: tint
        )
        .accessibilityHidden(true)
    }

    private var listRowBody: some View {
        let rowShape = RoundedRectangle(cornerRadius: AetherVisual.proxyNodeCardRadius, style: .continuous)
        return HStack(spacing: AetherVisual.s2) {
            if isRowInteractive {
                Button(action: rowPrimaryAction) {
                    listRowContent.contentShape(Rectangle())
                }
                .buttonStyle(.aetherPressable)
                .disabled(isSelectionDisabled)
                .accessibilityLabel(row.member)
                .accessibilityValue(accessibilityValueSummary)
                .accessibilityAddTraits(isRowHighlighted ? [.isSelected] : [])
                .modifier(OptionalChainedProxyActionModifier(action: canEditOverrides ? onEditChained : nil))
            } else {
                // Not a disabled button: that would grey out rows that are
                // simply not meant to be clicked.
                listRowContent
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(row.member)
                    .accessibilityValue(accessibilityValueSummary)
                    .accessibilityAddTraits(isRowHighlighted ? [.isSelected] : [])
                    .modifier(OptionalChainedProxyActionModifier(action: canEditOverrides ? onEditChained : nil))
            }

            nodeMetadataLine
                .frame(maxWidth: 240, alignment: .trailing)
                .layoutPriority(-1)

            if let onEditChained, !isBatchSelectionMode {
                editChainedButton(onEditChained)
            }

            if row.showsLatency {
                ProxyNodeLatencyAccessory(
                    groupName: groupName,
                    member: row.member,
                    isNodeSelectable: row.isSelectable,
                    recognitionHint: row.recognition?.localizedTitle,
                    latencyStore: latencyStore,
                    tunnel: tunnel,
                    onTest: onTest
                )
            } else {
                builtInOutletReadout
            }

            if let onDrillIntoGroup, !isBatchSelectionMode {
                drillIntoGroupButton(onDrillIntoGroup)
            }
        }
        .padding(.horizontal, AetherVisual.s3)
        .frame(minHeight: AetherVisual.listRowHeight)
        .contentShape(rowShape)
        .onTapGesture {
            guard isRowInteractive, !isSelectionDisabled else { return }
            rowPrimaryAction()
        }
        .background(listRowFill, in: rowShape)
        .overlay {
            rowShape.strokeBorder(
                cardBorderStyle,
                lineWidth: isRowHighlighted ? AetherVisual.proxyNodeSelectedBorderWidth : 0.5
            )
        }
    }

    private var listRowContent: some View {
        HStack(spacing: AetherVisual.s2) {
            if isBatchSelectionMode {
                batchCheckboxIcon
            } else if suppressesTopRightCheckmark, isRowHighlighted {
                Circle()
                    .fill(AetherVisual.liquidConnectedGreen)
                    .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    .accessibilityHidden(true)
            }
            AetherRegionCode(name: row.member, reservesSlot: true)
            Text(row.member)
                .font(.callout.weight(isRowHighlighted ? .semibold : .medium))
                .foregroundStyle(row.isSelectable ? AnyShapeStyle(.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                .strikethrough(!row.isSelectable)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(memberTooltip)
            Spacer(minLength: AetherVisual.s2)
            selectionAccessory
        }
    }

    private var batchCheckboxIcon: some View {
        Image(systemName: isBatchSelected ? "checkmark.circle.fill" : "circle")
            .font(.callout)
            .foregroundStyle(
                isBatchSelected
                    ? AnyShapeStyle(Color.primary)
                    : AnyShapeStyle(AetherVisual.tertiaryText)
            )
            .accessibilityHidden(true)
    }

    private var memberTooltip: String {
        if let recognition = row.recognition, !recognition.isSelectable {
            return "\(row.member) · \(recognition.localizedTitle)"
        }
        return row.member
    }

    @ViewBuilder
    private var selectionAccessory: some View {
        if showsSelectionControl {
            if row.isPending {
                AetherMiniSpinner()
            } else if row.isSelected && !suppressesTopRightCheckmark {
                Image(systemName: "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(AetherVisual.instrumentInkPrimary)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        } else if row.isSelected {
            Text(AppLocalization.string("Current"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(AetherReadableTint(color: .green))
                .fixedSize()
                .accessibilityIdentifier("proxy-node-badge-current")
                .transition(.opacity)
        }
    }

    private func editChainedButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "slider.horizontal.3")
                .font(.caption)
                .foregroundStyle(AetherVisual.secondaryText)
                .frame(minWidth: AetherVisual.iconButtonSize, minHeight: AetherVisual.iconButtonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canEditOverrides)
        .help(AppLocalization.string("Edit chained proxy"))
        .accessibilityLabel(AppLocalization.string("Edit chained proxy"))
        .accessibilityIdentifier("proxy-edit-chained-\(row.member)")
    }

    private func drillIntoGroupButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
                .padding(.horizontal, AetherVisual.s2)
                .padding(.vertical, AetherVisual.s1)
                .background(AetherVisual.subtleFill, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(AppLocalization.string("View nodes in this group"))
        .accessibilityLabel(AppLocalization.string("View nodes in this group"))
        .accessibilityIdentifier("proxy-drill-group-\(row.member)")
    }

    private var cardFill: AnyShapeStyle {
        if isRowHighlighted {
            return AnyShapeStyle(AetherVisual.proxyNodeSelectedFill)
        }
        return isHovered ? AnyShapeStyle(AetherVisual.dynamicPanelHoverFill) : AnyShapeStyle(AetherVisual.dynamicPanelFill)
    }

    private var listRowFill: AnyShapeStyle {
        if isRowHighlighted {
            return AnyShapeStyle(AetherVisual.proxyNodeSelectedFill)
        }
        return isHovered ? AnyShapeStyle(AetherVisual.dynamicPanelHoverFill) : AnyShapeStyle(AetherVisual.dynamicPanelFill)
    }

    private var cardBorderStyle: AnyShapeStyle {
        if isRowHighlighted {
            return AnyShapeStyle(AetherVisual.proxyNodeSelectedStroke)
        }
        return isHovered
            ? AnyShapeStyle(AetherVisual.panelStroke)
            : AnyShapeStyle(AetherVisual.subtleHairlineStroke)
    }
}

private struct OptionalChainedProxyActionModifier: ViewModifier {
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content.accessibilityAction(named: AppLocalization.string("Edit Chained Proxy…"), action)
        } else {
            content
        }
    }
}

/// Leaf observer so 10Hz latency flushes only redraw visible node badges and
/// sparklines rather than rebuilding the full 500-node group view.
private struct ProxyNodeLatencyAccessory: View {
    let groupName: String
    let member: String
    var isNodeSelectable = true
    var recognitionHint: String? = nil
    var isCompact = false
    @ObservedObject var latencyStore: ProxyLatencyStore
    let tunnel: TunnelManager
    let onTest: () -> Void
    @State private var showsHistoryPopover = false

    var body: some View {
        let isTestingMember = latencyStore.proxyLatencyRequests.contains(groupName)
            || latencyStore.memberLatencyRequests.contains("\(groupName):\(member)")
        let status = ProxyLatencyStatus.status(
            member: member,
            state: latencyStore.proxyLatencies[groupName],
            isTesting: isTestingMember
        )
        let confidence: ProxyLatencyConfidence? = status.isMeasured
            ? tunnel.latencyConfidence(group: groupName, member: member)
            : nil
        let stats = tunnel.latencyStats(for: member)
        let measuredAt = latencyStore.latencyMeasuredAt[groupName]?[member]
        let showsSparkline = status != .untested && (isCompact
            ? (stats.samples.count >= 2 || stats.lossRate > 0)
            : !stats.samples.isEmpty)

        HStack(spacing: AetherVisual.s1) {
            if showsSparkline {
                historySparklineButton(stats: stats)
            }
            Button(action: onTest) {
                latencyReadout(status: status, confidence: confidence)
            }
            .buttonStyle(.aetherPressable)
            .disabled(status == .testing || !isNodeSelectable)
            .fixedSize()
            .help(
                isNodeSelectable
                    ? latencyHelp(measuredAt: measuredAt, stats: stats, confidence: confidence)
                    : (recognitionHint ?? AppLocalization.string("Unsupported"))
            )
            .accessibilityLabel(
                AppLocalization.format("Latency: %@", status.localizedTitle)
            )
            .accessibilityHint(
                isNodeSelectable
                    ? AppLocalization.string("Tests this node again")
                    : (recognitionHint ?? AppLocalization.string("Unsupported"))
            )
        }
        .fixedSize()
    }

    @ViewBuilder
    private func latencyReadout(
        status: ProxyLatencyStatus,
        confidence: ProxyLatencyConfidence?
    ) -> some View {
        if status == .testing {
            AetherMiniSpinner()
                .padding(.horizontal, AetherVisual.s1)
                .padding(.vertical, AetherVisual.s1)
                .transition(.opacity)
        } else {
            HStack(spacing: AetherVisual.s1) {
                if status.isMeasured, confidence == .reachability {
                    Text(verbatim: "TCP")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AetherVisual.tertiaryText)
                        .accessibilityIdentifier("proxy-latency-tcp-badge")
                }
                AetherLatencyDot(
                    text: status.localizedTitle,
                    color: status.tint,
                    isHollow: status == .timedOut || status == .untested
                )
            }
            .padding(.horizontal, AetherVisual.s1)
            .padding(.vertical, AetherVisual.s1)
            .contentShape(Rectangle())
        }
    }

    private func historySparklineButton(stats: ProxyLatencyStats) -> some View {
        Button {
            showsHistoryPopover.toggle()
        } label: {
            HStack(spacing: AetherVisual.s1) {
                ProxyLatencySparkline(stats: stats)
                    .frame(
                        width: isCompact ? AetherVisual.s6 + AetherVisual.s1 : AetherVisual.s6 + AetherVisual.s3,
                        height: AetherVisual.s3
                    )
                if !isCompact, let jitter = stats.jitterMilliseconds {
                    Text(AppLocalization.format("±%lld ms", Int64(jitter)))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AetherVisual.secondaryText)
                }
                if stats.lossRate > 0 {
                    let lossPercent = Int((stats.lossRate * 100.0).rounded())
                    Text(AppLocalization.format("%lld%%", Int64(lossPercent)))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(
                            AetherReadableTint(
                                color: stats.lossRate >= 0.25 ? .red : .orange
                            )
                        )
                        .padding(.horizontal, AetherVisual.sMicro)
                        .background(
                            AetherVisual.tintWash(
                                stats.lossRate >= 0.25 ? .red : .orange
                            ),
                            in: RoundedRectangle(
                                cornerRadius: AetherVisual.badgeRadius,
                                style: .continuous
                            )
                        )
                }
            }
            .padding(.horizontal, AetherVisual.sCompact)
            .padding(.vertical, AetherVisual.s1)
            .background(
                AetherVisual.subtleFill,
                in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(AppLocalization.string("Latency history, jitter & packet loss"))
        .accessibilityLabel(AppLocalization.string("Latency history, jitter & packet loss"))
        .accessibilityIdentifier("proxy-latency-sparkline-\(member)")
        .popover(isPresented: $showsHistoryPopover, arrowEdge: .bottom) {
            ProxyLatencyHistoryPopover(member: member, stats: stats)
        }
    }

    private func latencyHelp(
        measuredAt: Date?,
        stats: ProxyLatencyStats,
        confidence: ProxyLatencyConfidence?
    ) -> String {
        var lines: [String] = []
        if let measuredAt {
            lines.append(AppLocalization.format(
                "Last tested at %@",
                AppLocalization.date(measuredAt, date: .omitted, time: .standard)
            ))
        } else {
            lines.append(AppLocalization.string("Test latency"))
        }
        if let jitter = stats.jitterMilliseconds {
            lines.append(
                AppLocalization.format("Jitter: ±%lld ms", Int64(jitter))
            )
        }
        if !stats.samples.isEmpty {
            let lossPercent = Int((stats.lossRate * 100.0).rounded())
            lines.append(
                AppLocalization.format("Loss: %lld%%", Int64(lossPercent))
            )
        }
        if let confidence {
            lines.append(confidence.localizedHint)
        }
        return lines.joined(separator: "\n")
    }
}

private struct ProxyMemberTableItem: Identifiable, Equatable {
    enum Badge: Equatable {
        /// Failover mode's preferred node.
        case preferred
        /// The node failover mode is using while the preferred one is down.
        case backupInUse
    }

    let member: String
    let protocolName: String?
    var canonicalProtocolKind: String? = nil
    var transportName: String? = nil
    var dialerProxy: String? = nil
    var recognition: ProxyConfigurationSummary.Recognition? = nil
    var chainedOverride: ChainedProxyOverride? = nil
    let isSelected: Bool
    let isBusy: Bool
    var isPending = false
    let showsLatency: Bool
    var badge: Badge?

    var isSelectable: Bool { recognition?.isSelectable ?? true }
    var id: String { member }
}

private struct ProxyLatencySparkline: View {
    let stats: ProxyLatencyStats

    var body: some View {
        Canvas { context, size in
            let samples = stats.samples
            guard !samples.isEmpty else { return }

            let validValues = samples.compactMap(\.latencyMilliseconds).map(Double.init)
            let minVal = validValues.min() ?? 0
            let maxVal = max((validValues.max() ?? 100), minVal + 1)
            let span = max(1, maxVal - minVal)
            let count = samples.count
            let stepX = count > 1 ? size.width / CGFloat(count - 1) : size.width
            let lineTint: Color = {
                if stats.lossRate >= 0.25 {
                    return .red
                }
                if let jitter = stats.jitterMilliseconds, jitter >= 60 {
                    return .orange
                }
                return .green
            }()
            let lineShading = GraphicsContext.Shading.style(AetherReadableTint(color: lineTint))
            let lossShading = GraphicsContext.Shading.style(AetherReadableTint(color: .red))

            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: size.height - 1))
            baseline.addLine(to: CGPoint(x: size.width, y: size.height - 1))
            context.stroke(baseline, with: .color(Color(nsColor: .separatorColor)), lineWidth: 0.5)

            var linePath = Path()
            var hasStarted = false
            for (index, sample) in samples.enumerated() {
                let x = count > 1 ? CGFloat(index) * stepX : size.width * 0.5
                if let ms = sample.latencyMilliseconds {
                    let normalized = (Double(ms) - minVal) / span
                    let y = max(1.5, min(size.height - 2.0, (1.0 - normalized) * (size.height - 3.5) + 1.5))
                    let point = CGPoint(x: x, y: y)
                    if !hasStarted {
                        linePath.move(to: point)
                        hasStarted = true
                    } else {
                        linePath.addLine(to: point)
                    }
                    let dotRect = CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2)
                    if count <= 8 {
                        context.fill(Path(ellipseIn: dotRect), with: lineShading)
                    }
                } else {
                    hasStarted = false
                    var lossTick = Path()
                    lossTick.move(to: CGPoint(x: x, y: max(0, size.height - 5)))
                    lossTick.addLine(to: CGPoint(x: x, y: size.height))
                    context.stroke(lossTick, with: lossShading, lineWidth: 1.5)
                }
            }
            if hasStarted || validValues.count >= 2 {
                context.stroke(
                    linePath,
                    with: lineShading,
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ProxyLatencyHistoryPopover: View {
    let member: String
    let stats: ProxyLatencyStats

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            Text(member)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)

            VStack(alignment: .leading, spacing: AetherVisual.s1) {
                ProxyLatencySparkline(stats: stats)
                    .frame(maxWidth: .infinity)
                    .frame(height: AetherVisual.s6 * 2)

                if let firstSample = stats.samples.first,
                   let lastSample = stats.samples.last {
                    HStack(spacing: AetherVisual.s2) {
                        Text(AppLocalization.date(firstSample.testedAt, date: .omitted, time: .standard))
                        Spacer(minLength: AetherVisual.s2)
                        if stats.samples.count > 1 {
                            Text(AppLocalization.date(lastSample.testedAt, date: .omitted, time: .standard))
                        }
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AetherVisual.tertiaryText)
                    .accessibilityIdentifier("proxy-latency-history-time-axis")
                }
            }
            .padding(AetherVisual.s2)
            .background(
                AetherVisual.subtleFill,
                in: RoundedRectangle(
                    cornerRadius: AetherVisual.insetRadius,
                    style: .continuous
                )
            )

            HStack(spacing: AetherVisual.s4) {
                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    Text(AppLocalization.string("Avg RTT"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                    Text(
                        stats.averageLatencyMilliseconds.map { AppLocalization.format("%lld ms", Int64($0)) } ?? "—"
                    )
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                }

                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    Text(AppLocalization.string("Jitter"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                    Text(
                        stats.jitterMilliseconds.map { AppLocalization.format("±%lld ms", Int64($0)) } ?? "—"
                    )
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                }

                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    Text(AppLocalization.string("Packet Loss"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                    let lossPercent = Int((stats.lossRate * 100.0).rounded())
                    Text(AppLocalization.format("%lld%%", Int64(lossPercent)))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(
                            lossPercent > 0
                                ? AnyShapeStyle(AetherReadableTint(
                                    color: lossPercent >= 25 ? .red : .orange
                                ))
                                : AnyShapeStyle(.primary)
                        )
                }

                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    Text(AppLocalization.string("Samples"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                    Text(verbatim: "\(stats.samples.count)/\(ProxyLatencyIndex.maxHistoryCount)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                }
            }
        }
        .padding(AetherVisual.s4)
        .frame(width: AetherVisual.popoverWidth, alignment: .leading)
        .accessibilityIdentifier("proxy-latency-history-popover")
    }
}

/// A latency result as coloured text, matching the app's unified delay bands.
/// When a measured value came from a bare TCP connect probe rather than a full
/// protocol round-trip, a small `TCP` caption precedes the number.
struct ProxyLatencyText: View {
    let status: ProxyLatencyStatus
    var confidence: ProxyLatencyConfidence? = nil

    var body: some View {
        if status == .testing {
            AetherMiniSpinner()
                .transition(.opacity)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s1) {
                if status.isMeasured, confidence == .reachability {
                    Text(verbatim: "TCP")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AetherVisual.secondaryText)
                        .accessibilityIdentifier("proxy-latency-tcp-badge")
                }
                Text(status.localizedTitle)
                    .font(.subheadline.weight(isResult ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(foregroundStyle)
                    .aetherNumericValue(status)
            }
        }
    }

    private var isResult: Bool {
        status.isMeasured || status == .timedOut
    }

    private var foregroundStyle: AnyShapeStyle {
        switch status.band {
        case .fast:
            return AnyShapeStyle(AetherReadableTint(color: .green))
        case .moderate:
            return AnyShapeStyle(AetherReadableTint(color: .orange))
        case .slow:
            return AnyShapeStyle(AetherReadableTint(color: .red))
        case nil:
            return status == .timedOut
                ? AnyShapeStyle(AetherReadableTint(color: .red))
                : AnyShapeStyle(AetherVisual.secondaryText)
        }
    }
}

private extension ProxyLatencyStatus {
    static func status(
        member: String,
        state: ProxyLatencyState?,
        isTesting: Bool
    ) -> ProxyLatencyStatus {
        switch ProxyLatencyReading.resolve(
            member: member,
            state: state,
            isTesting: isTesting
        ) {
        case .untested: .untested
        case .testing: .testing
        case let .responded(delay): .responded(delay)
        case .timedOut: .timedOut
        }
    }
}

/// Lightweight leaf observer so egress probe updates only redraw probed
/// nodes' inline AI availability text, without pill clutter.
private struct ProxyNodeAIMetadataLabel: View {
    let member: String
    let hasLeadingMetadata: Bool
    @ObservedObject var egressStore: EgressProbeStore

    var body: some View {
        if let report = egressStore.report(forNode: member) {
            let isAvailable = report.isAIAvailable
            let tint: Color = isAvailable ? .green : .orange
            let label = isAvailable
                ? AppLocalization.string("AI")
                : AppLocalization.string("AI Limited")
            let total = max(report.aiServices.count, EgressServiceKind.aiServices.count)
            HStack(spacing: AetherVisual.s1) {
                if hasLeadingMetadata {
                    Text(verbatim: "·")
                        .font(.caption)
                        .foregroundStyle(AetherVisual.tertiaryText)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherReadableTint(color: tint))
                    .lineLimit(1)
                    .fixedSize()
            }
            .help(
                AppLocalization.format(
                    "AI services available: %lld/%lld",
                    Int64(report.availableAICount),
                    Int64(total)
                )
            )
            .accessibilityIdentifier("proxy-node-ai-badge-\(member)")
        }
    }
}

/// Shown while failover mode uses a backup: which node is down, since when,
/// and that traffic returns on its own.
private struct FailoverBackupBanner: View {
    let preferred: String
    let backup: String
    let since: Date?

    var body: some View {
        Label {
            Text(message)
                .lineLimit(4)
        } icon: {
            Image(systemName: "arrow.triangle.branch")
                .foregroundStyle(AetherReadableTint(color: .orange))
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AetherVisual.s3)
        .background(AetherVisual.tintFill(.orange), in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("proxy-failover-backup-banner")
    }

    private var message: String {
        if let since {
            return AppLocalization.format(
                "%1$@ stopped answering, so %2$@ took over at %3$@. Traffic returns to %1$@ once it answers again.",
                preferred,
                backup,
                AppLocalization.date(since, date: .omitted, time: .shortened)
            )
        }
        return AppLocalization.format(
            "%1$@ is not answering, so %2$@ is in use. Traffic returns to %1$@ once it answers again.",
            preferred,
            backup
        )
    }
}

/// The group's recent automatic switches, newest first. Kept for this run
/// only.
private struct ProxySwitchHistoryView: View {
    let events: [ProxySwitchEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            Text(AppLocalization.string("Automatic switches"))
                .font(.headline)
            if events.isEmpty {
                Text(AppLocalization.string("No automatic switches yet."))
                    .font(.callout)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .padding(.vertical, AetherVisual.s2)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(events) { event in
                            row(event)
                            if event.id != events.last?.id {
                                Divider()
                            }
                        }
                    }
                }
                .frame(
                    minHeight: min(CGFloat(max(1, events.count)) * AetherVisual.compactRowHeight, 140),
                    idealHeight: min(CGFloat(max(1, events.count)) * 52, 240),
                    maxHeight: 280
                )
            }
            Text(AppLocalization.string("Kept until AetherRoute quits."))
                .font(.caption)
                .foregroundStyle(AetherVisual.tertiaryText)
        }
        .padding(AetherVisual.s4)
        .frame(width: AetherVisual.toolbarPopoverWidth)
        .aetherPopoverSurface()
        .accessibilityIdentifier("proxy-switch-history")
    }

    private func row(_ event: ProxySwitchEvent) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s3) {
            Text(AppLocalization.date(event.date, date: .omitted, time: .standard))
                .font(.caption.monospacedDigit())
                .foregroundStyle(AetherVisual.secondaryText)
            VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                HStack(spacing: AetherVisual.s1) {
                    Text(event.from ?? "—")
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Image(systemName: "arrow.right")
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                    Text(event.to)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(.callout)
                Text(event.reason.localizedTitle)
                    .font(.caption)
                    .foregroundStyle(event.reason == .unresponsive
                        ? AnyShapeStyle(AetherReadableTint(color: .orange))
                        : AnyShapeStyle(AetherVisual.secondaryText))
            }
        }
        .padding(.vertical, AetherVisual.s2)
        .accessibilityElement(children: .combine)
    }
}

extension ProxySelectionMode {
    var symbol: String {
        switch self {
        case .manual: "hand.point.up.left"
        case .fastest: "bolt.fill"
        case .failover: "arrow.triangle.branch"
        }
    }

    var localizedTitle: String {
        switch self {
        case .manual: AppLocalization.string("Manual")
        case .fastest: AppLocalization.string("Fastest")
        case .failover: AppLocalization.string("Failover")
        }
    }

    var localizedExplanation: String {
        switch self {
        case .manual:
            AppLocalization.string("The node you pick stays in use, even when it stops answering.")
        case .fastest:
            AppLocalization.string("Uses the fastest node that works, and moves on as soon as it stops answering.")
        case .failover:
            AppLocalization.string("Uses the node you pick. When it stops answering, the fastest working node takes over until it answers again.")
        }
    }
}

extension ProxySwitchEvent.Reason {
    var localizedTitle: String {
        switch self {
        case .unresponsive: AppLocalization.string("Previous node stopped answering")
        case .preferredRecovered: AppLocalization.string("Preferred node answers again")
        }
    }
}

// MARK: - Inventory (opened from Settings › Privacy & Diagnostics)

/// Every node and provider in the active profile, for troubleshooting
/// subscription parsing or protocol support.
struct ProxyInventorySheet: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "server.rack",
                title: AppLocalization.string("Node inventory & providers"),
                subtitle: AppLocalization.string("For troubleshooting subscription parsing or protocol support."),
                tint: AppSection.proxies.tileColor
            )
            if let summary = tunnel.activeProfileSummary {
                if !summary.proxies.isEmpty {
                    ProxyNodeInventory(
                        proxies: summary.proxies,
                        groups: summary.proxyGroups,
                        totalProxyCount: summary.proxyCount
                    )
                    .frame(maxHeight: .infinity)
                }
                if !summary.proxyProviders.isEmpty {
                    FeatureSection(title: AppLocalization.string("Providers")) {
                        if summary.proxyProviders.count <= 3 && !summary.proxies.isEmpty {
                            providersList(summary.proxyProviders)
                                .aetherPanel()
                        } else {
                            ScrollView {
                                providersList(summary.proxyProviders)
                            }
                            .frame(maxHeight: summary.proxies.isEmpty ? .infinity : AetherVisual.emptyStateMinHeight)
                            .aetherPanel()
                        }
                    }
                }
                if summary.proxies.isEmpty && summary.proxyProviders.isEmpty {
                    Spacer(minLength: 0)
                }
            } else {
                Spacer(minLength: 0)
            }
            HStack {
                Spacer()
                Button(AppLocalization.string("Done")) { dismiss() }
                    .aetherButton(prominent: true)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(AetherVisual.dialogPadding)
        .aetherLargeSheetFrame()
        .accessibilityIdentifier("proxy-inventory-sheet")
    }

    private func providersList(_ providers: [ProviderConfigurationSummary]) -> some View {
        VStack(spacing: 0) {
            ForEach(providers) { provider in
                ProviderRow(provider: provider)
                if provider.id != providers.last?.id {
                    Divider().padding(.leading, AetherVisual.rowDividerInset)
                }
            }
        }
    }
}

private struct ProxyNodeInventory: View {
    let proxies: [ProxyConfigurationSummary]
    let groups: [ProxyGroupConfigurationSummary]
    let totalProxyCount: Int

    var body: some View {
        let membershipByNode = precomputedMemberships()
        FeatureSection(title: AppLocalization.string("Nodes")) {
            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                Text(inventorySummary)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)

                Table(proxies) {
                    TableColumn(AppLocalization.string("Name")) { proxy in
                        Text(proxy.name)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .strikethrough(!proxy.recognition.isSelectable)
                            .lineLimit(1)
                            .help(proxy.name)
                    }
                    .width(min: 84, ideal: 96)
                    TableColumn(AppLocalization.string("Protocol")) { proxy in
                        let protocolSummary = "\(proxy.protocolName.uppercased()) · \(proxy.effectiveTransportName)"
                        Text(verbatim: protocolSummary)
                            .font(.subheadline.monospaced().weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .help(protocolSummary)
                    }
                    .width(min: 88, ideal: 108, max: 136)
                    TableColumn(AppLocalization.string("In groups")) { proxy in
                        let label = membershipByNode[proxy.name] ?? AppLocalization.string("In no group")
                        Text(label)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .help(label)
                    }
                    .width(min: 80, ideal: 96, max: 170)
                    TableColumn(AppLocalization.string("Core status")) { proxy in
                        Label(
                            proxy.recognition.localizedTitle,
                            systemImage: proxy.recognition.symbol
                        )
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .labelStyle(.titleAndIcon)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(proxy.recognition.localizedTitle)
                    }
                    .width(min: 128, ideal: 176, max: 260)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: false))
                .scrollContentBackground(.hidden)
                .accessibilityLabel(AppLocalization.string("Proxy nodes"))
                .accessibilityIdentifier("proxy-node-inventory-table")
                .scrollIndicators(.hidden, axes: .horizontal)
                .environment(\.defaultMinListRowHeight, AetherVisual.tableRowHeight)
                .frame(minHeight: AetherVisual.twoLineRowHeight * 2, maxHeight: .infinity)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: AetherVisual.panelRadius,
                        style: .continuous
                    )
                )
                .aetherPanel()

                TruncationNotice(
                    visibleCount: proxies.count,
                    totalCount: totalProxyCount
                )
            }
        }
    }

    private var inventorySummary: String {
        let usable = proxies.filter {
            $0.recognition.isUsable && !InitialProxySelectionPolicy.isSubscriptionMetadata($0.name)
        }
        let realCount = proxies.filter { !InitialProxySelectionPolicy.isSubscriptionMetadata($0.name) }.count
        return AppLocalization.format(
            "%lld total · %lld usable · %lld unsupported",
            Int64(realCount),
            Int64(usable.count),
            Int64(realCount - usable.count)
        )
    }

    private func precomputedMemberships() -> [String: String] {
        var ownersByNode: [String: [String]] = [:]
        for group in groups {
            for member in group.members {
                ownersByNode[member, default: []].append(group.name)
            }
        }
        return ownersByNode.mapValues { $0.joined(separator: " · ") }
    }
}

// MARK: - Share link export & batch group creation

private struct ProxySharePayload: Equatable {
    let uri: String
    let subtitle: String
}

private enum ProxySharePayloadIndex {
    static func payload(
        forMember member: String,
        yaml: String,
        nativeNodes: [AetherNode]?,
        chainedProxies: [ChainedProxyOverride]
    ) -> ProxySharePayload? {
        payloads(
            forMembers: [member],
            yaml: yaml,
            nativeNodes: nativeNodes,
            chainedProxies: chainedProxies
        )[member]
    }

    static func payloads(
        forMembers targets: Set<String>,
        yaml: String,
        nativeNodes: [AetherNode]?,
        chainedProxies: [ChainedProxyOverride]
    ) -> [String: ProxySharePayload] {
        guard !targets.isEmpty else { return [:] }
        var remaining = targets
        var result: [String: ProxySharePayload] = [:]
        if let nativeNodes {
            for node in nativeNodes where remaining.contains(node.name) {
                if let share = formatSharePayload(node) {
                    result[node.name] = share
                    remaining.remove(node.name)
                }
            }
        }
        if !remaining.isEmpty {
            for chain in chainedProxies where remaining.contains(chain.name) {
                if case let .customNode(node) = chain.target,
                   let share = formatSharePayload(node) {
                    result[chain.name] = share
                    remaining.remove(chain.name)
                }
            }
        }
        if !remaining.isEmpty, !yaml.isEmpty {
            for node in parseYAMLNodes(from: yaml, matching: remaining) where result[node.name] == nil {
                if let share = formatSharePayload(node) {
                    result[node.name] = share
                }
            }
        }
        return result
    }

    static func build(
        yaml: String,
        nativeNodes: [AetherNode]?,
        chainedProxies: [ChainedProxyOverride]
    ) -> [String: ProxySharePayload] {
        var result: [String: ProxySharePayload] = [:]
        if let nativeNodes {
            for node in nativeNodes {
                if let share = formatSharePayload(node) {
                    result[node.name] = share
                }
            }
        }
        for chain in chainedProxies {
            if case let .customNode(node) = chain.target,
               let share = formatSharePayload(node) {
                result[chain.name] = share
            }
        }
        if !yaml.isEmpty {
            for node in parseYAMLNodes(from: yaml, matching: nil) where result[node.name] == nil {
                if let share = formatSharePayload(node) {
                    result[node.name] = share
                }
            }
        }
        return result
    }

    private static func formatSharePayload(_ node: AetherNode) -> ProxySharePayload? {
        guard let uri = try? AetherNodeURIParser.format(node) else { return nil }
        return ProxySharePayload(
            uri: uri,
            subtitle: "\(node.protocolID.displayName) · \(node.server):\(node.port)"
        )
    }

    private static func parseYAMLNodes(from yaml: String, matching targets: Set<String>?) -> [AetherNode] {
        var inProxies = false
        var itemIndent: Int?
        var current: [String] = []
        var parsed: [AetherNode] = []
        var remaining = targets

        func flushCurrent() {
            guard !current.isEmpty else { return }
            let block = current
            current.removeAll(keepingCapacity: true)
            if let remaining {
                // Fast pre-check: skip YAML blocks that cannot contain any requested node name.
                let mentionsTarget = block.contains { line in
                    remaining.contains { target in line.contains(target) }
                }
                guard mentionsTarget else { return }
            }
            if let node = parseProxyBlock(block) {
                if var rem = remaining {
                    guard rem.remove(node.name) != nil else { return }
                    remaining = rem
                }
                parsed.append(node)
            }
        }

        yaml.enumerateLines { line, stop in
            let trimmed = stripYAMLComment(line).trimmingCharacters(in: .whitespaces)
            let indent = line.prefix(while: { $0 == " " }).count
            if indent == 0 && !trimmed.isEmpty {
                if trimmed == "proxies:" || trimmed.hasPrefix("proxies:") {
                    inProxies = true
                    let remainder = String(trimmed.dropFirst("proxies:".count)).trimmingCharacters(in: .whitespaces)
                    if remainder == "[]" {
                        inProxies = false
                    }
                    return
                }
                if inProxies {
                    flushCurrent()
                    inProxies = false
                    stop = true
                    return
                }
                return
            }
            guard inProxies, !trimmed.isEmpty else { return }
            let isDash = trimmed.hasPrefix("- ") || trimmed == "-"
            if isDash && (itemIndent == nil || indent <= itemIndent!) {
                itemIndent = indent
                flushCurrent()
                if let rem = remaining, rem.isEmpty {
                    stop = true
                    return
                }
                current = [line]
            } else if !current.isEmpty {
                current.append(line)
            }
        }
        flushCurrent()

        return parsed
    }

    private static func parseProxyBlock(_ block: [String]) -> AetherNode? {
        guard let first = block.first else { return nil }
        let firstTrimmed = stripYAMLComment(first).trimmingCharacters(in: .whitespaces)
        guard firstTrimmed.hasPrefix("-") else { return nil }
        let afterDash = String(firstTrimmed.dropFirst()).trimmingCharacters(in: .whitespaces)

        var scalars: [String: String] = [:]
        var nested: [String: [String: String]] = [:]
        var nestedLists: [String: [String]] = [:]

        if afterDash.hasPrefix("{") {
            let flow = block
                .map { stripYAMLComment($0).trimmingCharacters(in: .whitespaces) }
                .joined(separator: " ")
            guard let open = flow.firstIndex(of: "{"),
                  let close = flow.lastIndex(of: "}") else {
                return nil
            }
            let body = String(flow[flow.index(after: open)..<close])
            parseFlowMapping(body, scalars: &scalars, nested: &nested, nestedLists: &nestedLists)
        } else {
            if let (k, v) = splitKeyValue(afterDash) {
                assignEntry(key: k, value: v, scalars: &scalars, nested: &nested, nestedLists: &nestedLists)
            }
            let baseIndent = first.prefix(while: { $0 == " " }).count
            var activeSection: String?
            var activeSectionIndent = Int.max
            var activeSubSection: String?
            var activeSubIndent = Int.max

            for rawLine in block.dropFirst() {
                let indent = rawLine.prefix(while: { $0 == " " }).count
                let trimmed = stripYAMLComment(rawLine).trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { continue }
                if indent <= activeSectionIndent {
                    activeSection = nil
                    activeSectionIndent = Int.max
                    activeSubSection = nil
                    activeSubIndent = Int.max
                } else if indent <= activeSubIndent {
                    activeSubSection = nil
                    activeSubIndent = Int.max
                }

                if trimmed.hasPrefix("- "), let section = activeSection {
                    let item = unquoteYAML(String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces))
                    nestedLists[section, default: []].append(item)
                    continue
                }
                guard let (rawKey, rawValue) = splitKeyValue(trimmed) else { continue }
                let key = rawKey.lowercased()
                let value = rawValue.trimmingCharacters(in: .whitespaces)

                if value.isEmpty {
                    if activeSection == nil || indent <= baseIndent + 4 {
                        activeSection = key
                        activeSectionIndent = indent
                    } else {
                        activeSubSection = key
                        activeSubIndent = indent
                    }
                    continue
                }
                if value.hasPrefix("{") && value.hasSuffix("}") {
                    var subScalars: [String: String] = [:]
                    var ignoredNested: [String: [String: String]] = [:]
                    var ignoredLists: [String: [String]] = [:]
                    parseFlowMapping(
                        String(value.dropFirst().dropLast()),
                        scalars: &subScalars,
                        nested: &ignoredNested,
                        nestedLists: &ignoredLists
                    )
                    nested[key, default: [:]].merge(subScalars) { _, new in new }
                    continue
                }
                if value.hasPrefix("[") && value.hasSuffix("]") {
                    nestedLists[key] = parseFlowList(value)
                    continue
                }
                if let sub = activeSubSection, sub == "headers", let section = activeSection {
                    if key == "host" {
                        nested[section, default: [:]]["host"] = unquoteYAML(value)
                    }
                } else if let section = activeSection {
                    nested[section, default: [:]][key] = unquoteYAML(value)
                } else {
                    assignEntry(key: key, value: value, scalars: &scalars, nested: &nested, nestedLists: &nestedLists)
                }
            }
        }

        return buildAetherNode(scalars: scalars, nested: nested, nestedLists: nestedLists)
    }

    private static func assignEntry(
        key rawKey: String,
        value rawValue: String,
        scalars: inout [String: String],
        nested: inout [String: [String: String]],
        nestedLists: inout [String: [String]]
    ) {
        let key = rawKey.lowercased()
        let value = rawValue.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("{") && value.hasSuffix("}") {
            var sub: [String: String] = [:]
            var ignoredNested: [String: [String: String]] = [:]
            var ignoredLists: [String: [String]] = [:]
            parseFlowMapping(
                String(value.dropFirst().dropLast()),
                scalars: &sub,
                nested: &ignoredNested,
                nestedLists: &ignoredLists
            )
            nested[key, default: [:]].merge(sub) { _, new in new }
        } else if value.hasPrefix("[") && value.hasSuffix("]") {
            nestedLists[key] = parseFlowList(value)
        } else {
            scalars[key] = unquoteYAML(value)
        }
    }

    private static func parseFlowMapping(
        _ body: String,
        scalars: inout [String: String],
        nested: inout [String: [String: String]],
        nestedLists: inout [String: [String]]
    ) {
        for field in splitTopLevelFlow(body) {
            guard let (k, v) = splitKeyValue(field) else { continue }
            assignEntry(key: k, value: v, scalars: &scalars, nested: &nested, nestedLists: &nestedLists)
        }
    }

    private static func parseFlowList(_ raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        return splitTopLevelFlow(inner)
            .map(unquoteYAML)
            .filter { !$0.isEmpty }
    }

    private static func buildAetherNode(
        scalars: [String: String],
        nested: [String: [String: String]],
        nestedLists: [String: [String]]
    ) -> AetherNode? {
        guard let name = scalars["name"], !name.isEmpty,
              let rawType = scalars["type"]?.lowercased(), !rawType.isEmpty,
              let server = scalars["server"], !server.isEmpty else {
            return nil
        }

        let protocolID: AetherNodeProtocol
        switch rawType {
        case "ss", "shadowsocks": protocolID = .shadowsocks
        case "ssr", "shadowsocksr": protocolID = .shadowsocksR
        case "vmess": protocolID = .vmess
        case "vless": protocolID = .vless
        case "trojan": protocolID = .trojan
        case "hysteria": protocolID = .hysteria
        case "hysteria2", "hy2": protocolID = .hysteria2
        case "tuic": protocolID = .tuic
        case "snell": protocolID = .snell
        case "mieru": protocolID = .mieru
        case "anytls": protocolID = .anyTLS
        case "socks5", "socks": protocolID = .socks5
        case "http", "https": protocolID = .http
        case "wireguard": protocolID = .wireGuard
        case "ssh": protocolID = .ssh
        case "shadowquic": protocolID = .shadowQUIC
        case "naive", "naiveproxy": protocolID = .naive
        case "juicity": protocolID = .juicity
        case "masque": protocolID = .masque
        default: return nil
        }

        let portRange = scalars["port-range"] ?? scalars["port_range"] ?? ""
        let port: UInt16
        if let explicitPort = scalars["port"].flatMap(UInt16.init), explicitPort > 0 {
            port = explicitPort
        } else if protocolID == .mieru,
                  let firstPort = portRange.split(separator: "-").first.flatMap({ UInt16($0.trimmingCharacters(in: .whitespaces)) }),
                  firstPort > 0 {
            port = firstPort
        } else {
            return nil
        }

        let reality = nested["reality-opts"] ?? [:]
        let wsOpts = nested["ws-opts"] ?? [:]
        let h2Opts = nested["h2-opts"] ?? [:]
        let grpcOpts = nested["grpc-opts"] ?? [:]
        let xhttpOpts = nested["xhttp-opts"] ?? [:]
        let pluginOpts = nested["plugin-opts"] ?? [:]
        let obfsOpts = nested["obfs-opts"] ?? [:]

        let network = (scalars["network"] ?? "tcp").lowercased()
        let transport: AetherNodeTransportOptions
        switch network {
        case "", "tcp", "raw", "none":
            transport = AetherNodeTransportOptions(kind: .tcp)
        case "ws", "websocket":
            transport = AetherNodeTransportOptions(
                kind: .webSocket,
                path: wsOpts["path"] ?? "",
                host: wsOpts["host"] ?? "",
                httpUpgrade: parseYAMLBool(wsOpts["v2ray-http-upgrade"])
            )
        case "httpupgrade":
            transport = AetherNodeTransportOptions(
                kind: .webSocket,
                path: wsOpts["path"] ?? "",
                host: wsOpts["host"] ?? "",
                httpUpgrade: true
            )
        case "h2", "http":
            transport = AetherNodeTransportOptions(
                kind: .http2,
                path: h2Opts["path"] ?? "",
                host: h2Opts["host"] ?? nestedLists["h2-opts"]?.first ?? ""
            )
        case "grpc":
            transport = AetherNodeTransportOptions(
                kind: .grpc,
                grpcServiceName: grpcOpts["grpc-service-name"] ?? ""
            )
        case "xhttp", "splithttp":
            transport = AetherNodeTransportOptions(
                kind: .xhttp,
                path: xhttpOpts["path"] ?? "",
                host: xhttpOpts["host"] ?? "",
                xhttpMode: xhttpOpts["mode"] ?? ""
            )
        default:
            return nil
        }

        let defaultTLS = (protocolID == .trojan || protocolID == .hysteria || protocolID == .hysteria2 || protocolID == .tuic || protocolID == .anyTLS || protocolID == .shadowQUIC || protocolID == .naive || protocolID == .juicity || protocolID == .masque || rawType == "https")
        let tlsEnabled = scalars["tls"].map(parseYAMLBool) ?? (!reality.isEmpty ? true : defaultTLS)
        let sni = scalars["servername"] ?? scalars["sni"] ?? scalars["peer"] ?? ""
        let tls = AetherNodeTLS(
            enabled: tlsEnabled || parseYAMLBool(pluginOpts["tls"]),
            serverName: sni,
            skipCertificateVerification: parseYAMLBool(scalars["skip-cert-verify"]),
            realityPublicKey: reality["public-key"] ?? "",
            realityShortID: reality["short-id"] ?? "",
            clientFingerprint: scalars["client-fingerprint"] ?? "chrome",
            certificateFingerprint: scalars["fingerprint"] ?? ""
        )

        let pluginRaw = (scalars["plugin"] ?? "").lowercased()
        let plugin: String
        switch pluginRaw {
        case "simple-obfs", "obfs-local": plugin = "obfs"
        case "shadowtls": plugin = "shadow-tls"
        default: plugin = pluginRaw
        }

        let password = scalars["password"]
            ?? scalars["psk"]
            ?? scalars["auth-str"]
            ?? scalars["auth_str"]
            ?? scalars["auth"]
            ?? ""

        return AetherNode(
            name: name,
            protocolID: protocolID,
            server: server,
            port: port,
            username: scalars["username"] ?? "",
            password: password,
            uuid: scalars["uuid"] ?? "",
            cipher: scalars["cipher"] ?? "",
            alterID: (scalars["alterid"] ?? scalars["alter-id"]).flatMap(UInt16.init) ?? 0,
            udp: scalars["udp"].map(parseYAMLBool) ?? true,
            tls: tls,
            transport: transport,
            flow: scalars["flow"] ?? "",
            vlessEncryption: scalars["encryption"] ?? "",
            obfuscation: scalars["obfs"] ?? obfsOpts["mode"] ?? "",
            obfuscationPassword: scalars["obfs-password"] ?? scalars["obfs-param"] ?? "",
            uploadMbps: parseSpeedMbps(scalars["up"] ?? scalars["upmbps"]),
            downloadMbps: parseSpeedMbps(scalars["down"] ?? scalars["downmbps"]),
            congestionController: scalars["congestion-controller"] ?? scalars["congestion-control"] ?? "",
            udpRelayMode: scalars["udp-relay-mode"] ?? "",
            privateKey: scalars["private-key"] ?? "",
            publicKey: scalars["public-key"] ?? "",
            preSharedKey: scalars["pre-shared-key"] ?? scalars["preshared-key"] ?? "",
            localAddress: scalars["ip"] ?? scalars["address"] ?? "",
            localIPv6Address: scalars["ipv6"] ?? "",
            allowedIPs: nestedLists["allowed-ips"] ?? [],
            mtu: (scalars["mtu"] ?? scalars["initial-mtu"]).flatMap(UInt16.init),
            dialerProxy: scalars["dialer-proxy"],
            ssrProtocol: scalars["protocol"] ?? "",
            ssrProtocolParam: scalars["protocol-param"] ?? "",
            ssrObfs: scalars["obfs"] ?? "",
            ssrObfsParam: scalars["obfs-param"] ?? "",
            hysteriaProtocol: protocolID == .hysteria ? (scalars["protocol"] ?? "udp") : "",
            alpn: nestedLists["alpn"] ?? [],
            tuicToken: scalars["token"] ?? "",
            tuicVersion: scalars["version"].flatMap(UInt8.init),
            tuicReduceRTT: parseYAMLBool(scalars["reduce-rtt"]),
            snellVersion: scalars["version"].flatMap(Int.init),
            snellObfsHost: obfsOpts["host"] ?? "",
            snellReuse: parseYAMLBool(scalars["reuse"]),
            mieruTransport: scalars["transport"] ?? "",
            mieruMultiplexing: scalars["multiplexing"] ?? "",
            mieruHandshakeMode: scalars["handshake-mode"] ?? "",
            mieruPortRange: portRange,
            plugin: plugin,
            pluginMode: pluginOpts["mode"] ?? "",
            pluginHost: pluginOpts["host"] ?? "",
            pluginPath: pluginOpts["path"] ?? "",
            pluginPassword: pluginOpts["password"] ?? "",
            pluginVersion: pluginOpts["version"].flatMap(Int.init),
            fastOpen: parseYAMLBool(scalars["tfo"])
        )
    }

    private static func parseSpeedMbps(_ raw: String?) -> UInt64? {
        guard let raw else { return nil }
        let digits = raw.prefix(while: { $0.isNumber })
        return UInt64(digits)
    }

    private static func parseYAMLBool(_ raw: String?) -> Bool {
        guard let raw else { return false }
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower == "true" || lower == "1" || lower == "yes"
    }

    private static func stripYAMLComment(_ line: String) -> String {
        var inSingle = false
        var inDouble = false
        var escaped = false
        for (index, ch) in line.enumerated() {
            if escaped {
                escaped = false
                continue
            }
            if ch == "\\" && inDouble {
                escaped = true
                continue
            }
            if ch == "'" && !inDouble {
                inSingle.toggle()
            } else if ch == "\"" && !inSingle {
                inDouble.toggle()
            } else if ch == "#" && !inSingle && !inDouble {
                let prefix = String(line.prefix(index))
                if index == 0 || prefix.last?.isWhitespace == true {
                    return prefix
                }
            }
        }
        return line
    }

    private static func splitKeyValue(_ text: String) -> (String, String)? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let key = text[..<colon].trimmingCharacters(in: .whitespaces)
        let value = String(text[text.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty else { return nil }
        return (key, value)
    }

    private static func splitTopLevelFlow(_ body: String) -> [String] {
        var result: [String] = []
        var current = ""
        var braceDepth = 0
        var bracketDepth = 0
        var inSingle = false
        var inDouble = false
        var escaped = false
        for ch in body {
            if escaped {
                current.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" && inDouble {
                current.append(ch)
                escaped = true
                continue
            }
            if ch == "'" && !inDouble {
                inSingle.toggle()
            } else if ch == "\"" && !inSingle {
                inDouble.toggle()
            } else if !inSingle && !inDouble {
                switch ch {
                case "{": braceDepth += 1
                case "}": braceDepth = max(0, braceDepth - 1)
                case "[": bracketDepth += 1
                case "]": bracketDepth = max(0, bracketDepth - 1)
                case "," where braceDepth == 0 && bracketDepth == 0:
                    let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { result.append(trimmed) }
                    current.removeAll(keepingCapacity: true)
                    continue
                default: break
                }
            }
            current.append(ch)
        }
        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { result.append(tail) }
        return result
    }

    private static func unquoteYAML(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return trimmed }
        if (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\""))
            || (trimmed.hasPrefix("'") && trimmed.hasSuffix("'")) {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }
}

private struct BatchCreateCustomGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var tunnel: TunnelManager

    let members: [String]
    let defaultParent: String?
    let onSaved: (String?) -> Void

    @State private var name = ""
    @State private var mode: ProxySelectionMode = .fastest
    @State private var parentGroup: String
    @State private var isSaving = false
    @State private var saveErrorMessage: String?

    private static let noParent = ""

    @State private var favoriteNodes: Set<String> = ProxyNodeFavoritesStore().allFavorites
    @State private var favoritesOnly = false
    @State private var selectedRegionCode: String? = nil
    @State private var selectedProtocolFilter: String? = nil
    @State private var showsLatencySettingsPopover = false
    @State private var inspectedNodeDetail: ProxyNodeDetail? = nil
    private let favoritesStore = ProxyNodeFavoritesStore()

    init(
        members: [String],
        defaultParent: String?,
        onSaved: @escaping (String?) -> Void
    ) {
        self.members = members
        self.defaultParent = defaultParent
        self.onSaved = onSaved
        _parentGroup = State(initialValue: defaultParent ?? Self.noParent)
    }

    private var parentOptions: [String] {
        let custom = Set(tunnel.activeProfileOverrides.groups.map(\.name))
        return (tunnel.activeProfileSummary?.proxyGroups ?? [])
            .filter { $0.strategy.caseInsensitiveCompare("select") == .orderedSame && !custom.contains($0.name) }
            .map(\.name)
    }

    private var proposed: Result<ProfileOverride, Error> {
        Result {
            var overrides = tunnel.activeProfileOverrides
            let group = try CustomProxyGroup(
                name: name,
                manualNodes: members,
                mode: mode,
                groupKind: .select,
                parentGroup: parentGroup == Self.noParent ? nil : parentGroup,
                position: .top
            ).validated()
            overrides.groups.append(group)
            return try overrides.validated()
        }
    }

    private var hasNameConflict: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              case let .success(overrides) = proposed,
              let result = tunnel.activeOverrideResult(overrides) else {
            return false
        }
        return result.diagnostics.contains(.nameConflict(group: trimmed))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "rectangle.stack.badge.plus",
                title: AppLocalization.string("Create group from selection"),
                subtitle: AppLocalization.format("%lld nodes selected", Int64(members.count)),
                tint: AppSection.proxies.tileColor
            )

            VStack(spacing: 0) {
                HStack(spacing: AetherVisual.s3) {
                    Text(AppLocalization.string("Group name"))
                        .frame(width: 120, alignment: .leading)
                    TextField(AppLocalization.string("e.g. Hong Kong Auto"), text: $name)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel(AppLocalization.string("Group name"))
                        .accessibilityIdentifier("batch-create-group-name")
                }
                .padding(.horizontal, AetherVisual.s4)
                .padding(.vertical, AetherVisual.s3)
                Divider().padding(.leading, AetherVisual.s4)
                HStack(spacing: AetherVisual.s3) {
                    Text(AppLocalization.string("Node selection"))
                        .frame(width: 120, alignment: .leading)
                    Spacer(minLength: AetherVisual.s2)
                    AetherSegmentedPicker(
                        selection: $mode,
                        options: ProxySelectionMode.allCases.map { .init(value: $0, title: $0.localizedTitle) },
                        accessibilityLabel: AppLocalization.string("Node selection"),
                        accessibilityIdentifier: "batch-create-group-mode",
                        equalSegmentWidths: false
                    )
                }
                .padding(.horizontal, AetherVisual.s4)
                .padding(.vertical, AetherVisual.s3)
                Divider().padding(.leading, AetherVisual.s4)
                HStack(spacing: AetherVisual.s3) {
                    Text(AppLocalization.string("Show in"))
                        .frame(width: 120, alignment: .leading)
                    Spacer(minLength: AetherVisual.s2)
                    Picker(AppLocalization.string("Show in"), selection: $parentGroup) {
                        Text(AppLocalization.string("No other group")).tag(Self.noParent)
                        ForEach(parentOptions, id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 260, alignment: .trailing)
                    .accessibilityIdentifier("batch-create-group-parent")
                }
                .padding(.horizontal, AetherVisual.s4)
                .padding(.vertical, AetherVisual.s3)
            }
            .aetherPanel()

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                AetherSectionHeader(title: AppLocalization.string("Members"), count: members.count)
                ScrollView {
                    VStack(alignment: .leading, spacing: AetherVisual.s1) {
                        ForEach(members, id: \.self) { member in
                            Text(verbatim: member)
                                .font(.callout)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(AetherVisual.s3)
                }
                .frame(
                    minHeight: min(CGFloat(max(1, members.count)) * 28 + 24, 96),
                    idealHeight: min(CGFloat(max(1, members.count)) * 28 + 24, 160),
                    maxHeight: 160
                )
                .aetherPanel()
            }

            if hasNameConflict {
                AetherInlineMessage(
                    text: AppLocalization.string("A node or group in this profile already has this name."),
                    kind: .warning,
                    isCompact: true
                )
            } else if case let .failure(error) = proposed,
                      !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                AetherInlineMessage(
                    text: error.overrideMessage,
                    kind: .warning,
                    isCompact: true
                )
            } else if let saveErrorMessage {
                AetherInlineMessage(text: saveErrorMessage, kind: .failure, isCompact: true)
            }

            HStack(spacing: AetherVisual.s2) {
                Spacer(minLength: AetherVisual.s2)
                Button(AppLocalization.string("Cancel"), role: .cancel) {
                    dismiss()
                }
                .aetherButton()
                .keyboardShortcut(.cancelAction)
                .disabled(isSaving)

                Button {
                    save()
                } label: {
                    AetherProgressButtonLabel(AppLocalization.string("Save"), isWorking: isSaving)
                }
                .aetherButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave || isSaving)
                .accessibilityIdentifier("batch-create-group-save")
            }
            .controlSize(.large)
        }
        .padding(AetherVisual.dialogPadding)
        .aetherSheetFrame()
        .disabled(isSaving)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("batch-create-group-sheet")
    }

    private var canSave: Bool {
        guard case .success = proposed else { return false }
        return !hasNameConflict
    }

    private func save() {
        saveErrorMessage = nil
        guard case let .success(overrides) = proposed else { return }
        let savedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        isSaving = true
        Task {
            let saved = await tunnel.setProfileOverrides(overrides)
            isSaving = false
            if saved {
                onSaved(savedName.isEmpty ? nil : savedName)
                dismiss()
            } else {
                saveErrorMessage = (tunnel.profileMessageIsError ? tunnel.profileMessage : nil)
                    ?? AppLocalization.string("Could not save overrides. Check the active profile and try again.")
            }
        }
    }
}

private struct ProxyNodeDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let detail: ProxyNodeDetail

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "info.circle",
                title: detail.name,
                subtitle: detail.protocolType.uppercased(),
                tint: AppSection.proxies.tileColor
            )

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                detailRow(AppLocalization.string("Protocol"), value: detail.protocolType.uppercased())
                detailRow(AppLocalization.string("Server"), value: detail.server.isEmpty ? "—" : detail.server)
                if let port = detail.port {
                    detailRow(AppLocalization.string("Port"), value: String(port))
                }
                if let sni = detail.sni, !sni.isEmpty {
                    detailRow("SNI", value: sni)
                }
                if let tls = detail.tls {
                    detailRow("TLS", value: tls ? AppLocalization.string("Enabled") : AppLocalization.string("Disabled"))
                }
                if let fp = detail.fingerprint, !fp.isEmpty {
                    detailRow(AppLocalization.string("Fingerprint"), value: fp)
                }
                if let network = detail.network, !network.isEmpty {
                    detailRow(AppLocalization.string("Transport"), value: network)
                }
                if let udp = detail.udp {
                    detailRow("UDP", value: udp ? AppLocalization.string("Enabled") : AppLocalization.string("Disabled"))
                }
                if let skipVerify = detail.skipCertVerify {
                    detailRow(
                        AppLocalization.string("Skip Cert Verify"),
                        value: skipVerify ? AppLocalization.string("Yes") : AppLocalization.string("No")
                    )
                }
                if let dialer = detail.dialerProxy, !dialer.isEmpty {
                    detailRow(AppLocalization.string("Dialer Proxy"), value: dialer)
                }
            }
            .padding(AetherVisual.s3)
            .background(
                AetherVisual.subtleFill,
                in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
            )

            HStack {
                Spacer()
                Button(AppLocalization.string("Done")) {
                    dismiss()
                }
                .aetherButton(prominent: true)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(AetherVisual.dialogPadding)
        .aetherSheetFrame()
    }

    private func detailRow(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s3) {
            Text(verbatim: label)
                .font(.callout)
                .foregroundStyle(AetherVisual.secondaryText)
                .fixedSize()
            Spacer(minLength: AetherVisual.s2)
            Text(verbatim: value)
                .font(.system(.callout, design: .monospaced))
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}

private extension View {
    @ViewBuilder
    func aetherHorizontalSoftScrollEdgeEffect() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            scrollEdgeEffectStyle(.soft, for: .horizontal)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
