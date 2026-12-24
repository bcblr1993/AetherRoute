import AetherRouteKit
import AppKit
import SwiftUI

extension Notification.Name {
    /// Posted by the Navigate menu (⌘K) to toggle the command palette.
    static let aetherRouteToggleCommandPalette = Notification.Name(
        "com.aetherroute.desktop.toggle-command-palette"
    )
    /// Posted by the Command Palette to open the MITM HTTP Capture Workbench.
    static let aetherRouteOpenMITMWorkbench = Notification.Name(
        "com.aetherroute.desktop.open-mitm-workbench"
    )
    /// Posted from Connections context menu to run Rule Tester with full context.
    static let aetherRouteTestRuleWithContext = Notification.Name(
        "com.aetherroute.desktop.test-rule-with-context"
    )
}

/// One runnable entry in the command palette.
struct CommandPaletteItem: Identifiable {
    enum Kind: Int {
        case action
        case profile
        case node
        case page
    }

    let id: String
    let kind: Kind
    let title: String
    let subtitle: String
    let symbol: String
    var isCurrent = false
    var isEnabled = true
    let perform: () -> Void

    /// Every query word must appear in the title or subtitle. Titles that
    /// start with the query rank first, so typing "sing" puts "Singapore
    /// Edge" above a node that merely mentions it.
    func rank(for query: String) -> Int? {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return 0 }
        let haystack = (title + " " + subtitle).lowercased()
        guard words.allSatisfy(haystack.contains) else { return nil }
        return title.lowercased().hasPrefix(words[0]) ? 0 : 1
    }
}

/// A keyboard-first launcher over the whole app: connect, switch modes,
/// jump to a page, or pick a node, without reaching for the pointer.
struct CommandPaletteView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let navigate: (AppSection) -> Void
    let dismiss: () -> Void

    @State private var query = ""
    @State private var didExecuteAction = false

    var body: some View {
        let results = filteredItems
        CommandPaletteContentView(
            results: results,
            query: $query,
            reduceTransparency: reduceTransparency,
            runItem: { item in
                run(item)
            },
            dismiss: dismiss
        )
        .onAppear {
            didExecuteAction = false
            if tunnel.effectiveRoutingMode == .global {
                tunnel.seedGlobalSelectionIfNeeded()
            }
        }
    }

    private func run(_ item: CommandPaletteItem) {
        guard !didExecuteAction, item.isEnabled else { return }
        didExecuteAction = true
        dismiss()
        item.perform()
    }

    private var filteredItems: [CommandPaletteItem] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        return allItems
            .compactMap { item in item.rank(for: trimmed).map { (item, $0) } }
            .sorted { lhs, rhs in
                if lhs.0.kind != rhs.0.kind { return lhs.0.kind.rawValue < rhs.0.kind.rawValue }
                return lhs.1 < rhs.1
            }
            .map(\.0)
            // An empty query lists actions, profiles, and pages, not every
            // node of a large subscription.
            .filter { trimmed.isEmpty ? $0.kind != .node || $0.isCurrent : true }
    }

    private var allItems: [CommandPaletteItem] {
        var items: [CommandPaletteItem] = []

        items.append(CommandPaletteItem(
            id: "action.power",
            kind: .action,
            title: tunnel.primaryActionTitle,
            subtitle: tunnel.compactStatusTitle,
            symbol: "power",
            isEnabled: tunnel.canPerformPrimaryAction,
            perform: { Task { await tunnel.setEnabled(!tunnel.isEnabled) } }
        ))
        if tunnel.isConnected {
            items.append(CommandPaletteItem(
                id: "action.reconnect",
                kind: .action,
                title: AppLocalization.string("Reconnect"),
                subtitle: "",
                symbol: "arrow.clockwise",
                isEnabled: !tunnel.isTransitioning && !tunnel.isSwitchingNetworkEngine,
                perform: { Task { await tunnel.reconnect() } }
            ))
        }
        for mode in RoutingMode.allCases {
            items.append(CommandPaletteItem(
                id: "action.routing.\(mode.rawValue)",
                kind: .action,
                title: routingTitle(mode),
                subtitle: AppLocalization.string("Routing mode"),
                symbol: mode.symbol,
                isCurrent: tunnel.effectiveRoutingMode == mode,
                isEnabled: tunnel.canChangeRoutingMode,
                perform: { Task { await tunnel.setRoutingMode(mode) } }
            ))
        }
#if AETHERROUTE_INDEPENDENT
        for mode in NetworkEngineMode.allCases {
            items.append(CommandPaletteItem(
                id: "action.engine.\(mode.rawValue)",
                kind: .action,
                title: mode.localizedTitle,
                subtitle: AppLocalization.string("Network engine"),
                symbol: mode == .tun ? "bolt.shield" : "network",
                isCurrent: tunnel.networkEngineMode == mode,
                isEnabled: tunnel.canChangeNetworkEngine,
                perform: { Task { await tunnel.setNetworkEngineMode(mode) } }
            ))
        }
#endif
        if let targetGroup = latencyTargetGroup {
            let latencyMembers = ProxyPageNodeOrder.uniqueMembersPreservingOrder(
                tunnel.proxySelections[targetGroup.name]?.members ?? targetGroup.members
            ).filter { !InitialProxySelectionPolicy.isSubscriptionMetadata($0) }
            items.append(CommandPaletteItem(
                id: "action.latency",
                kind: .action,
                title: AppLocalization.string("Test latency"),
                subtitle: proxyGroupDisplayName(targetGroup.name),
                symbol: "bolt",
                isEnabled: !latencyMembers.isEmpty && !tunnel.latencyStore.proxyLatencyRequests.contains(targetGroup.name),
                perform: { Task { await tunnel.testProxyLatency(group: targetGroup.name) } }
            ))
        }
        if let activeID = tunnel.activeProfileID, tunnel.activeProfile?.subscription != nil {
            items.append(CommandPaletteItem(
                id: "action.refresh-subscription",
                kind: .action,
                title: AppLocalization.string("Refresh subscription"),
                subtitle: tunnel.activeProfile?.name ?? "",
                symbol: "arrow.triangle.2.circlepath",
                isEnabled: tunnel.canRefreshSubscription(id: activeID),
                perform: { Task { await tunnel.refreshSubscription(id: activeID) } }
            ))
        }
        items.append(CommandPaletteItem(
            id: "action.copy-terminal-proxy",
            kind: .action,
            title: AppLocalization.string("Copy terminal proxy command"),
            subtitle: "HTTP_PROXY / ALL_PROXY",
            symbol: "terminal",
            isEnabled: true,
            perform: {
                var settings = tunnel.localProxySettings
                if !settings.isEnabled && !settings.allowLAN && !settings.setAsSystemProxy {
                    settings.isEnabled = true
                }
                if let command = try? settings.shellEnvironmentCommand() {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(command, forType: .string)
                }
            }
        ))
        if tunnel.isConnected {
            items.append(CommandPaletteItem(
                id: "action.close-all-connections",
                kind: .action,
                title: AppLocalization.string("Close all connections"),
                subtitle: AppLocalization.string("Active session"),
                symbol: "xmark.circle",
                isEnabled: true,
                perform: { NotificationCenter.default.post(name: .requestCloseAllConnections, object: nil) }
            ))
        }
        items.append(CommandPaletteItem(
            id: "action.toggle-allow-lan",
            kind: .action,
            title: tunnel.localProxySettings.allowLAN
                ? AppLocalization.string("Disable Allow LAN")
                : AppLocalization.string("Enable Allow LAN"),
            subtitle: AppLocalization.string("LAN shared proxy"),
            symbol: "network",
            isCurrent: tunnel.localProxySettings.allowLAN,
            isEnabled: !tunnel.isTransitioning && !tunnel.isSwitchingNetworkEngine,
            perform: {
                let next = !tunnel.localProxySettings.allowLAN
                Task { await tunnel.setAllowLAN(next, reconnectTUNIfNeeded: true) }
            }
        ))
        items.append(CommandPaletteItem(
            id: "action.toggle-mitm",
            kind: .action,
            title: tunnel.mitmConfiguration.isEnabled
                ? AppLocalization.string("Disable MITM Inspection")
                : AppLocalization.string("Enable MITM Inspection"),
            subtitle: AppLocalization.string("HTTPS traffic inspection"),
            symbol: "waveform.path.ecg.rectangle",
            isCurrent: tunnel.mitmConfiguration.isEnabled,
            isEnabled: !tunnel.isTransitioning && !tunnel.isSwitchingNetworkEngine,
            perform: { tunnel.setMITMEnabled(!tunnel.mitmConfiguration.isEnabled) }
        ))
        items.append(CommandPaletteItem(
            id: "action.open-live-logs",
            kind: .action,
            title: AppLocalization.string("Open Live Logs"),
            subtitle: AppLocalization.string("Real-time engine and app logs"),
            symbol: "text.alignleft",
            isEnabled: true,
            perform: { navigate(.logs) }
        ))
        items.append(CommandPaletteItem(
            id: "action.open-http-workbench",
            kind: .action,
            title: AppLocalization.string("Open HTTP Capture Workbench"),
            subtitle: AppLocalization.string("Inspect MITM HTTP/HTTPS requests"),
            symbol: "doc.text.magnifyingglass",
            isEnabled: true,
            perform: {
                navigate(.connections)
                NotificationCenter.default.post(name: .aetherRouteOpenMITMWorkbench, object: nil)
            }
        ))
        items.append(CommandPaletteItem(
            id: "action.egress-probe",
            kind: .action,
            title: AppLocalization.string("Run Egress Check"),
            subtitle: AppLocalization.string("Test outbound IP and connectivity"),
            symbol: "antenna.radiowaves.left.and.right",
            isEnabled: tunnel.isConnected,
            perform: { Task { await tunnel.runEgressAvailabilityProbe() } }
        ))

        for managed in tunnel.profiles {
            let subtitle: String
            let symbol: String
            if managed.profile.subscription != nil {
                subtitle = AppLocalization.string("HTTPS subscription")
                symbol = "link"
            } else if managed.profile.nativeNodes != nil {
                subtitle = AppLocalization.string("Manual nodes")
                symbol = "point.3.connected.trianglepath.dotted"
            } else {
                subtitle = AppLocalization.string("Local profile")
                symbol = "doc.text.fill"
            }
            items.append(CommandPaletteItem(
                id: "profile.\(managed.id.uuidString)",
                kind: .profile,
                title: managed.profile.name,
                subtitle: subtitle,
                symbol: symbol,
                isCurrent: managed.id == tunnel.activeProfileID,
                isEnabled: tunnel.canActivateProfile && tunnel.activatingProfileID == nil,
                perform: {
                    guard managed.id != tunnel.activeProfileID else { return }
                    Task { await tunnel.activateProfile(id: managed.id) }
                }
            ))
        }

        let selectableByName = Dictionary(
            (tunnel.activeProfileSummary?.proxies ?? []).map { ($0.name, $0.recognition.isSelectable) },
            uniquingKeysWith: { first, _ in first }
        )
        for group in indexedProxyGroups {
            let selected = tunnel.proxySelections[group.name]?.selectedMember
            let members = ProxyPageNodeOrder.uniqueMembersPreservingOrder(
                tunnel.proxySelections[group.name]?.members ?? group.members
            ).filter { !InitialProxySelectionPolicy.isSubscriptionMetadata($0) }
            let isGroupSelectable = group.strategy.caseInsensitiveCompare("select") == .orderedSame
            let isGroupLocked = tunnel.proxySelectionMode(for: group.name) == .fastest
                || tunnel.proxySelectionRequests.contains(group.name)
                || tunnel.isTransitioning
                || tunnel.isSwitchingNetworkEngine
            for member in members {
                let isNodeSelectable = selectableByName[member] ?? true
                items.append(CommandPaletteItem(
                    id: "node.\(group.name).\(member)",
                    kind: .node,
                    title: member,
                    subtitle: proxyGroupDisplayName(group.name),
                    symbol: "point.3.connected.trianglepath.dotted",
                    isCurrent: member == selected,
                    // A group picking the fastest node or non-select group
                    // ignores manual picks, as do unsupported or busy rows.
                    isEnabled: isGroupSelectable && !isGroupLocked && isNodeSelectable,
                    perform: {
                        Task {
                            if group.name == "GLOBAL" {
                                await tunnel.selectGlobalOutlet(member)
                            } else {
                                await tunnel.selectProxy(group: group.name, member: member)
                            }
                        }
                    }
                ))
            }
        }
        for section in AppSection.allCases {
            items.append(CommandPaletteItem(
                id: "page.\(section.rawValue)",
                kind: .page,
                title: section.title,
                subtitle: section.subtitle,
                symbol: section.symbol,
                perform: { navigate(section) }
            ))
        }
        items.append(CommandPaletteItem(
            id: "page.settings",
            kind: .page,
            title: AppLocalization.string("Settings"),
            subtitle: "",
            symbol: "gearshape",
            perform: {
                NSApplication.shared.activate(ignoringOtherApps: true)
                openSettings()
            }
        ))
        return items
    }

    private var latencyTargetGroup: ProxyGroupConfigurationSummary? {
        switch tunnel.effectiveRoutingMode {
        case .global:
            return tunnel.globalProxyGroup
        case .rule, .direct:
            return primaryGroup
        }
    }

    private var indexedProxyGroups: [ProxyGroupConfigurationSummary] {
        var result: [ProxyGroupConfigurationSummary] = []
        var seen: Set<String> = []
        if tunnel.effectiveRoutingMode == .global,
           let globalGroup = tunnel.globalProxyGroup,
           seen.insert(globalGroup.name).inserted {
            result.append(globalGroup)
        }
        if let primary = primaryGroup, seen.insert(primary.name).inserted {
            result.append(primary)
        }
        let allSelectGroups = (tunnel.activeProfileSummary?.proxyGroups ?? [])
            .filter {
                $0.name != "GLOBAL"
                    && $0.strategy.caseInsensitiveCompare("select") == .orderedSame
            }
        for group in allSelectGroups where seen.insert(group.name).inserted {
            result.append(group)
        }
        return result
    }

    private var primaryGroup: ProxyGroupConfigurationSummary? {
        switch tunnel.effectiveRoutingMode {
        case .direct, .rule:
            if let resolved = tunnel.resolvedPrimaryNodeSelectionGroup() {
                return resolved
            }
            guard let summary = tunnel.activeProfileSummary else { return nil }
            return primaryProxyGroup(in: summary, tunnel: tunnel)
        case .global:
            return tunnel.globalProxyGroup
        }
    }

    private func routingTitle(_ mode: RoutingMode) -> String {
        switch mode {
        case .rule: AppLocalization.string("Rule mode")
        case .global: AppLocalization.string("Global mode")
        case .direct: AppLocalization.string("Direct mode")
        }
    }
}

private struct CommandPaletteRow: View {
    let item: CommandPaletteItem
    let isSelected: Bool

    var body: some View {
        HStack(spacing: AetherVisual.s3) {
            Image(systemName: item.symbol)
                .font(.body)
                .foregroundStyle(isSelected ? AnyShapeStyle(Color.white) : AnyShapeStyle(AetherVisual.secondaryText))
                .frame(width: AetherVisual.s5)
                .accessibilityHidden(true)
            Text(item.title)
                .font(.body)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .lineLimit(1)
                .truncationMode(.middle)
            if item.isCurrent {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isSelected ? Color.white : AetherVisual.dynamicThemeAccent)
                    .accessibilityLabel(AppLocalization.string("Current"))
            }
            Spacer(minLength: AetherVisual.s2)
            Text(item.subtitle)
                .font(.caption)
                .foregroundStyle(isSelected ? AnyShapeStyle(AetherVisual.selectedSecondaryText) : AnyShapeStyle(AetherVisual.secondaryText))
                .lineLimit(1)
        }
        .padding(.horizontal, AetherVisual.s2)
        .padding(.vertical, AetherVisual.sCompact)
        .background(
            isSelected ? AetherVisual.dynamicThemeAccent : Color.clear,
            in: RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
        )
        .opacity(item.isEnabled ? 1 : AetherVisual.disabledControlOpacity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
    }
}

private struct CommandPaletteContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.aetherEffectiveWindowTransparency) private var effectiveTransparency
    @Environment(\.aetherColorStudy) private var colorStudy
    let results: [CommandPaletteItem]
    @Binding var query: String
    let reduceTransparency: Bool
    let runItem: (CommandPaletteItem) -> Void
    let dismiss: () -> Void

    @State private var selection: Int? = nil
    @State private var lastKeyboardNavigationAt = Date.distantPast
    @FocusState private var isSearchFocused: Bool
    @State private var isClearHovered = false

    private static let hoverSuppressionWindow: TimeInterval = 0.45

    private func firstEnabledIndex(in results: [CommandPaletteItem]) -> Int? {
        results.firstIndex(where: \.isEnabled)
    }

    private func clampAndSkipDisabledSelection(in results: [CommandPaletteItem]) {
        guard !results.isEmpty else {
            selection = nil
            return
        }
        if let current = selection, results.indices.contains(current), results[current].isEnabled {
            return
        }
        selection = firstEnabledIndex(in: results)
    }

    private func runSelected() {
        guard let selection, results.indices.contains(selection) else { return }
        let item = results[selection]
        guard item.isEnabled else { return }
        runItem(item)
    }

    private var resultsSignature: [String] {
        results.map { "\($0.id):\($0.isEnabled)" }
    }

    var body: some View {
        paletteStack
            .frame(maxWidth: 560)
        .focusSection()
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isSearchFocused)
        .animation(AetherVisual.animation(AetherVisual.liquidPinchSpring, reduceMotion: reduceMotion), value: query.isEmpty)
        .onAppear {
            isSearchFocused = true
            clampAndSkipDisabledSelection(in: results)
        }
        .onChange(of: query) { _, _ in
            lastKeyboardNavigationAt = Date()
            selection = firstEnabledIndex(in: results)
        }
        .onChange(of: resultsSignature) { _, _ in
            clampAndSkipDisabledSelection(in: results)
        }
        .onKeyPress(.downArrow) {
            moveSelection(step: 1)
            return .handled
        }
        .onKeyPress(.upArrow) {
            moveSelection(step: -1)
            return .handled
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("command-palette")
    }

    private var paletteStack: some View {
        VStack(spacing: AetherVisual.glassMinimumSpacing) {
            searchCapsuleRow
            resultsShell
        }
    }

    private var searchCapsuleRow: some View {
        let shouldReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        let pinchTransition: AnyTransition = shouldReduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .scale(scale: 0.35, anchor: .leading)
                    .combined(with: .move(edge: .leading))
                    .combined(with: .opacity),
                removal: .scale(scale: 0.35, anchor: .leading)
                    .combined(with: .move(edge: .leading))
                    .combined(with: .opacity)
            )
        return HStack(spacing: AetherVisual.glassMinimumSpacing) {
            searchCapsule
            if !query.isEmpty {
                clearSearchButton
                    .transition(pinchTransition)
            }
        }
    }

    private var searchCapsule: some View {
        let base = HStack(spacing: AetherVisual.s3) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(AetherVisual.secondaryText)
                .accessibilityHidden(true)
            TextField(AppLocalization.string("Search actions, profiles, pages and nodes"), text: $query)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($isSearchFocused)
                .onSubmit(runSelected)
                .onExitCommand(perform: dismiss)
                .accessibilityIdentifier("command-palette-field")
        }
        .padding(.horizontal, AetherVisual.s4)
        .frame(minHeight: AetherVisual.controlHeightProminent)
        .contentShape(Capsule())
        .background {
            if reduceTransparency || effectiveTransparency <= 0.001 {
                Capsule().fill(
                    AetherDynamicSurfaceStyle(
                        role: .panel,
                        colorStudy: colorStudy,
                        transparency: 0.0
                    )
                )
            } else {
                ZStack {
                    Capsule().fill(effectiveTransparency >= 0.65 ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial))
                    Capsule().fill(
                        AetherDynamicSurfaceStyle(
                            role: .panel,
                            colorStudy: colorStudy,
                            transparency: effectiveTransparency
                        )
                    )
                }
            }
        }
        .overlay {
            Capsule()
                .strokeBorder(
                    isSearchFocused
                        ? AetherVisual.dynamicThemeAccent.opacity(AetherVisual.focusRingOpacity)
                        : AetherVisual.cardStroke,
                    lineWidth: isSearchFocused ? AetherVisual.focusRingWidth : AetherVisual.glassFallbackHairlineWidth
                )
        }
        return base
    }

    private var clearSearchButton: some View {
        Button {
            query = ""
        } label: {
            Image(systemName: "xmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
                .frame(width: AetherVisual.controlHeightCompact, height: AetherVisual.controlHeightCompact)
                .contentShape(Circle())
        }
        .buttonStyle(CommandPaletteClearButtonStyle(reduceTransparency: reduceTransparency, isHovered: isClearHovered))
        .onHover { isClearHovered = $0 }
        .help(AppLocalization.string("Clear"))
        .accessibilityLabel(AppLocalization.string("Clear"))
    }

    private var resultsShell: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.panelRadius, style: .continuous)
        let listWellShape = RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)

        return VStack(spacing: 0) {
            Group {
                if results.isEmpty {
                    Text(AppLocalization.string("No matching commands"))
                        .font(.callout)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(AetherVisual.s6)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                                ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                                    if index == 0 || results[index - 1].kind != item.kind {
                                        sectionTitle(item.kind)
                                            .padding(.top, sectionGap(before: index))
                                    }
                                    Button {
                                        selection = index
                                        runItem(item)
                                    } label: {
                                        CommandPaletteRow(
                                            item: item,
                                            isSelected: selection == index && item.isEnabled
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!item.isEnabled)
                                    .id(item.id)
                                    .onHover { hovering in
                                        guard hovering,
                                              item.isEnabled,
                                              Date().timeIntervalSince(lastKeyboardNavigationAt) > Self.hoverSuppressionWindow
                                        else {
                                            return
                                        }
                                        selection = index
                                    }
                                }
                            }
                            .padding(AetherVisual.s2)
                        }
                        .frame(maxHeight: 320)
                        .onChange(of: selection) { _, newValue in
                            guard let newValue, results.indices.contains(newValue) else { return }
                            withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                                proxy.scrollTo(results[newValue].id)
                            }
                        }
                    }
                }
            }
            .background(AetherVisual.dynamicPopoverCardFill, in: listWellShape)
            .padding(AetherVisual.s2)

            Divider()

            HStack(spacing: AetherVisual.s4) {
                shortcutHint("↑↓", AppLocalization.string("Select"))
                shortcutHint("↩", AppLocalization.string("Run"))
                shortcutHint("esc", AppLocalization.string("Close"))
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
            .padding(.horizontal, AetherVisual.s4)
            .padding(.vertical, AetherVisual.s2)
        }
        .background {
            if reduceTransparency || effectiveTransparency <= 0.001 {
                shape.fill(
                    AetherDynamicSurfaceStyle(
                        role: .panel,
                        colorStudy: colorStudy,
                        transparency: 0.0
                    )
                )
            } else {
                ZStack {
                    shape.fill(effectiveTransparency >= 0.65 ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial))
                    shape.fill(
                        AetherDynamicSurfaceStyle(
                            role: .panel,
                            colorStudy: colorStudy,
                            transparency: effectiveTransparency
                        )
                    )
                }
            }
        }
        .overlay {
            shape.strokeBorder(AetherVisual.panelStroke, lineWidth: 1)
        }
    }

    private func moveSelection(step: Int) {
        guard !results.isEmpty else {
            selection = nil
            return
        }
        let enabledIndices = results.indices.filter { results[$0].isEnabled }
        guard !enabledIndices.isEmpty else {
            selection = nil
            return
        }
        lastKeyboardNavigationAt = Date()
        guard let current = selection,
              let pos = enabledIndices.firstIndex(of: current) else {
            selection = step >= 0 ? enabledIndices.first : enabledIndices.last
            return
        }
        let nextPos = (pos + step + enabledIndices.count) % enabledIndices.count
        selection = enabledIndices[nextPos]
    }

    private func sectionTitle(_ kind: CommandPaletteItem.Kind) -> some View {
        let title: String = switch kind {
        case .action: AppLocalization.string("Actions")
        case .profile: AppLocalization.string("Profiles")
        case .node: AppLocalization.string("Nodes")
        case .page: AppLocalization.string("Pages")
        }
        return Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(AetherVisual.secondaryText)
            .padding(.horizontal, AetherVisual.s2)
            .padding(.vertical, AetherVisual.s1)
    }

    private func sectionGap(before index: Int) -> CGFloat {
        index == 0 ? .zero : AetherVisual.s2
    }

    private func shortcutHint(_ key: String, _ title: String) -> some View {
        HStack(spacing: AetherVisual.s1) {
            Text(verbatim: key)
                .font(.caption.monospaced())
                .padding(.horizontal, AetherVisual.s1)
                .background(
                    AetherVisual.neutralFill,
                    in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                )
            Text(title)
        }
    }
}

private struct CommandPaletteClearButtonStyle: ButtonStyle {
    let reduceTransparency: Bool
    let isHovered: Bool

    func makeBody(configuration: Configuration) -> some View {
        CommandPaletteClearButtonLabel(
            configuration: configuration,
            reduceTransparency: reduceTransparency,
            isHovered: isHovered
        )
    }
}

private struct CommandPaletteClearButtonLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.aetherEffectiveWindowTransparency) private var effectiveTransparency
    @Environment(\.aetherColorStudy) private var colorStudy
    let configuration: ButtonStyleConfiguration
    let reduceTransparency: Bool
    let isHovered: Bool

    var body: some View {
        let isPressed = isEnabled && configuration.isPressed
        let isSolid = reduceTransparency || effectiveTransparency <= 0.001
        configuration.label
            .background {
                if isSolid {
                    Circle().fill(
                        AetherDynamicSurfaceStyle(
                            role: .panel,
                            colorStudy: colorStudy,
                            transparency: 0.0
                        )
                    )
                } else {
                    ZStack {
                        Circle().fill(effectiveTransparency >= 0.65 ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial))
                        Circle().fill(
                            AetherDynamicSurfaceStyle(
                                role: .panel,
                                colorStudy: colorStudy,
                                transparency: effectiveTransparency
                            )
                        )
                    }
                }
            }
            .overlay {
                Circle().stroke(AetherVisual.cardStroke, lineWidth: AetherVisual.glassFallbackHairlineWidth)
            }
            .aetherLiquidSpring(isPressed: isPressed, isHovered: isHovered, tracksHover: true)
            .opacity(isEnabled ? (isPressed ? AetherVisual.glassPressedOpacity : 1) : AetherVisual.disabledControlOpacity)
    }
}
