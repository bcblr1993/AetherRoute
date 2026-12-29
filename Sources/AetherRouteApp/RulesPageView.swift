import AetherRouteKit
import Darwin
import SwiftUI
import UniformTypeIdentifiers

enum RulesPageSectionFilter: String, CaseIterable, Identifiable {
    case all
    case appAndCustom
    case providers
    case profileRules
    case routeTester

    var id: Self { self }

    var title: String {
        switch self {
        case .all: AppLocalization.string("All")
        case .appAndCustom: AppLocalization.string("App & Custom")
        case .providers: AppLocalization.string("Providers")
        case .profileRules: AppLocalization.string("Profile rules")
        case .routeTester: AppLocalization.string("Route Tester")
        }
    }
}

enum RuleActionFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case proxy = "Proxy"
    case direct = "Direct"
    case reject = "Reject"

    var id: String { rawValue }

    /// The segment label, before its count.
    var shortTitle: String {
        switch self {
        case .all: AppLocalization.string("All")
        case .direct: AppLocalization.string("Direct")
        case .proxy: AppLocalization.string("Proxy")
        case .reject: AppLocalization.string("Reject")
        }
    }

    func accepts(_ target: String) -> Bool {
        if self == .all { return true }
        let isDirect = target.caseInsensitiveCompare("DIRECT") == .orderedSame
        let isReject = !isDirect && (
            target.caseInsensitiveCompare("REJECT") == .orderedSame
                || target.caseInsensitiveCompare("REJECT-DROP") == .orderedSame
        )
        switch self {
        case .all: return true
        case .direct: return isDirect
        case .reject: return isReject
        case .proxy: return !isDirect && !isReject
        }
    }
}

enum RuleKindFilter: String, CaseIterable, Identifiable {
    case all
    case domain
    case geoSite
    case ipCIDR
    case process
    case ruleSet

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: AppLocalization.string("All")
        case .domain: AppLocalization.string("Domain")
        case .geoSite: AppLocalization.string("GeoSite")
        case .ipCIDR: AppLocalization.string("IP/CIDR")
        case .process: AppLocalization.string("Process")
        case .ruleSet: AppLocalization.string("Rule Set")
        }
    }

    func accepts(kind rawKind: String) -> Bool {
        if self == .all { return true }
        return Self.classify(kind: rawKind) == self
    }

    static func classify(kind rawKind: String) -> RuleKindFilter {
        let trimmed = rawKind.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed {
        case "DOMAIN", "DOMAIN-SUFFIX", "DOMAIN-KEYWORD", "DOMAIN-WILDCARD", "DOMAIN-REGEX":
            return .domain
        case "GEOSITE":
            return .geoSite
        case "IP-CIDR", "IP-CIDR6", "SRC-IP-CIDR", "GEOIP", "IP-ASN":
            return .ipCIDR
        case "PROCESS-NAME", "PROCESS-PATH", "PROCESS-NAME-REGEX", "PROCESS-PATH-REGEX", "AETHER-APP":
            return .process
        case "RULE-SET", "SUB-RULE":
            return .ruleSet
        default:
            switch trimmed.uppercased() {
            case "DOMAIN", "DOMAIN-SUFFIX", "DOMAIN-KEYWORD", "DOMAIN-WILDCARD", "DOMAIN-REGEX":
                return .domain
            case "GEOSITE":
                return .geoSite
            case "IP-CIDR", "IP-CIDR6", "SRC-IP-CIDR", "GEOIP", "IP-ASN":
                return .ipCIDR
            case "PROCESS-NAME", "PROCESS-PATH", "PROCESS-NAME-REGEX", "PROCESS-PATH-REGEX", "AETHER-APP":
                return .process
            case "RULE-SET", "SUB-RULE":
                return .ruleSet
            default:
                return .all
            }
        }
    }
}

/// Shares of the rule list by target, as one thin bar. It counts rules, not
/// traffic; the numbers are in the filter beside it.
struct RuleDistributionBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let directCount: Int
    let proxyCount: Int
    let rejectCount: Int
    let totalCount: Int
    let routingMode: RoutingMode

    var body: some View {
        Canvas { context, size in
            let total = CGFloat(max(totalCount, 1))
            let counts: [(Int, Color)] = [
                (proxyCount, AetherVisual.liquidAccentBlue),
                (directCount, AetherVisual.instrumentInkMid),
                (rejectCount, AetherVisual.tintBorder(.red)),
            ].filter { $0.0 > 0 }
            var x: CGFloat = 0
            for item in counts {
                let segWidth = min(size.width * CGFloat(item.0) / total, max(0, size.width - x))
                guard segWidth > 0 else { continue }
                let rect = CGRect(x: x, y: 0, width: segWidth, height: size.height)
                context.fill(Path(rect), with: .color(item.1))
                x += segWidth
            }
        }
        .frame(height: AetherVisual.statusDotSize)
        .frame(minWidth: 80)
        .background(AetherVisual.neutralFill, in: Capsule())
        .clipShape(Capsule())
        // Outside Rule mode the list is not consulted, so the shares
        // describe nothing that happens to traffic right now.
        .opacity(routingMode == .rule ? 1 : 0.4)
        .help(summary)
        .accessibilityElement()
        .accessibilityLabel(summary)
        .animation(
            AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion),
            value: [directCount, proxyCount, rejectCount]
        )
    }

    private var summary: String {
        [
            AppLocalization.format("Proxy rules: %lld", Int64(proxyCount)),
            AppLocalization.format("Direct rules: %lld", Int64(directCount)),
            AppLocalization.format("Reject rules: %lld", Int64(rejectCount)),
        ].joined(separator: " · ")
    }
}

private struct RouteTestRequest: Equatable {
    let id = UUID()
    let query: String
    var port: Int? = nil
    var network: RouteTraceNetwork? = nil
    var processPath: String? = nil
}

private struct ProfileRulesSummarySignature: Equatable {
    let activeProfileID: UUID?
    let generation: UInt64
    let ruleCount: Int
    let directRuleCount: Int
    let proxyRuleCount: Int
    let rejectRuleCount: Int
    let displayedCount: Int
    let allRulesCount: Int
    let firstRuleID: Int?
    let firstRuleTarget: String?
    let lastDisplayedRuleID: Int?
    let lastDisplayedRuleTarget: String?
    let lastAllRuleID: Int?
    let lastAllRuleTarget: String?

    init(activeProfileID: UUID?, summary: ProfileConfigurationSummary?, generation: UInt64) {
        self.activeProfileID = activeProfileID
        self.generation = generation
        guard let summary else {
            self.ruleCount = -1
            self.directRuleCount = 0
            self.proxyRuleCount = 0
            self.rejectRuleCount = 0
            self.displayedCount = 0
            self.allRulesCount = 0
            self.firstRuleID = nil
            self.firstRuleTarget = nil
            self.lastDisplayedRuleID = nil
            self.lastDisplayedRuleTarget = nil
            self.lastAllRuleID = nil
            self.lastAllRuleTarget = nil
            return
        }
        self.ruleCount = summary.ruleCount
        self.directRuleCount = summary.directRuleCount
        self.proxyRuleCount = summary.proxyRuleCount
        self.rejectRuleCount = summary.rejectRuleCount
        self.displayedCount = summary.rules.count
        self.allRulesCount = summary.allRules.count
        self.firstRuleID = summary.rules.first?.id
        self.firstRuleTarget = summary.rules.first?.target
        self.lastDisplayedRuleID = summary.rules.last?.id
        self.lastDisplayedRuleTarget = summary.rules.last?.target
        self.lastAllRuleID = summary.allRules.last?.id
        self.lastAllRuleTarget = summary.allRules.last?.target
    }
}

private struct IndexedProfileRule: Equatable {
    let rule: RuleConfigurationSummary
    let kindFilter: RuleKindFilter
    let searchableText: String

    init(rule: RuleConfigurationSummary) {
        self.rule = rule
        self.kindFilter = RuleKindFilter.classify(kind: rule.kind)
        let criteriaLower = rule.criteria?.lowercased() ?? ""
        self.searchableText = "\(rule.kind.lowercased())\n\(criteriaLower)\n\(rule.target.lowercased())\n\(rule.order)"
    }
}

private enum RulesSheet: Identifiable {
    case addOrEditRule(CustomRule?)
    case addOrEditProvider(RuleProviderMetadata?)
    case previewProvider(RuleProviderMetadata)

    var id: String {
        switch self {
        case let .addOrEditRule(rule):
            "rule-\(rule?.id.uuidString ?? "new")"
        case let .addOrEditProvider(provider):
            "provider-\(provider?.id.uuidString ?? "new")"
        case let .previewProvider(provider):
            "preview-\(provider.id.uuidString)"
        }
    }
}

struct RulesView: View {
    @Environment(\.aetherPageActive) private var pageActive
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedSection: RulesPageSectionFilter = .all
    // Profile rules filter state (decoupled from custom rules)
    @State private var searchText = ""
    @State private var debouncedSearchText = ""
    @State private var selectedAction: RuleActionFilter = .all
    @State private var selectedProfileKindFilter: RuleKindFilter = .all
    // Custom rules filter state (decoupled from profile rules)
    @State private var customSearchText = ""
    @State private var debouncedCustomSearchText = ""
    @State private var selectedCustomAction: RuleActionFilter = .all
    @State private var selectedCustomKindFilter: RuleKindFilter = .all
    // Cached pre-lowercased & filtered profile rules (recomputed only on input changes)
    @State private var cachedIndexedFullRules: [IndexedProfileRule] = []
    @State private var cachedIndexedFullSignature: ProfileRulesSummarySignature?
    @State private var cachedIndexedPreviewRules: [IndexedProfileRule] = []
    @State private var cachedIndexedPreviewSignature: ProfileRulesSummarySignature?
    @State private var cachedDisplayedProfileRules: [RuleConfigurationSummary] = []
    // Debounced drag-and-drop & arrow reordering for custom rules
    @State private var pendingDestinationOrder: [CustomRule]?
    @State private var draggingCustomRuleID: UUID?
    @State private var reorderCommitTask: Task<Void, Never>?

    @State private var externalRouteTestRequest: RouteTestRequest? = nil
    @State private var usesCompactSectionFilter = false
    @State private var usesCompactActionFilter = false
    @State private var usesCompactCustomActionFilter = false
    @State private var highlightedRuleID: Int? = nil
    @State private var showsAllProfileRules: Bool = false
    @State private var activeSheet: RulesSheet? = nil
    @State private var providerPendingDeletion: RuleProviderMetadata? = nil
    @State private var routingResourceImportKind: RoutingResourceKind?
    @State private var isResourceImporterPresented = false
    @State private var locateRuleTask: Task<Void, Never>?
    @State private var isProfileRulesMounted = false

    private var isRuleMutationBusy: Bool {
        tunnel.isTransitioning || tunnel.isUpdatingCustomRules
    }

    private var isProfileFiltered: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !debouncedSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedAction != .all
            || selectedProfileKindFilter != .all
    }

    private var isCustomFiltered: Bool {
        !customSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !debouncedCustomSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedCustomAction != .all
            || selectedCustomKindFilter != .all
    }

    private var activeSummarySignature: ProfileRulesSummarySignature {
        ProfileRulesSummarySignature(
            activeProfileID: tunnel.activeProfileID,
            summary: tunnel.activeProfileSummary,
            generation: tunnel.activeProfileSummaryGeneration
        )
    }

    var body: some View {
        let summary = tunnel.activeProfileSummary
        let showsProfileRules = summary != nil && (selectedSection == .all || selectedSection == .profileRules)
        let displayedRules = showsProfileRules ? cachedDisplayedProfileRules : []

        ScrollViewReader { scrollProxy in
            ScrollView {
                // Unmount the glass panel tree when hidden so resident CALayer
                // backing memory stays flat across all pages; keep all @State rule
                // caches on RulesView so remounting on switch does zero recomputation.
                if pageActive {
                    VStack(alignment: .leading, spacing: AetherVisual.sectionSpacing + AetherVisual.s1) {
                        AetherPageHeader(.rules) {
                            blockQUICButton
                            Button {
                                activeSheet = .addOrEditRule(nil)
                            } label: {
                                Label(AppLocalization.string("Add Rule"), systemImage: "plus")
                                    .labelStyle(.titleAndIcon)
                            }
                            .buttonStyle(.aetherGlassProminent(tier: .compact))
                            .disabled(isRuleMutationBusy)
                            .accessibilityIdentifier("add-custom-rule")
                        }

                        if let summary {
                            // Only the rules: the nodes have their own page.
                            ProfileCompatibilityNotice(report: ProfileCompatibilityReport(
                                unsupportedProxies: [],
                                unsupportedRules: summary.compatibility.unsupportedRules,
                                limitedOptions: []
                            ))
                        }

                        if tunnel.effectiveRoutingMode == .direct || tunnel.effectiveRoutingMode == .global {
                            AetherInlineMessage(
                                text: tunnel.effectiveRoutingMode == .direct
                                    ? AppLocalization.string("Direct mode is active. Routing rules are bypassed until you switch back to Rule mode.")
                                    : AppLocalization.string("Global mode is active. Proxy traffic skips routing rules until you switch back to Rule mode."),
                                kind: .warning,
                                systemImage: "arrow.triangle.branch"
                            )
                        }

                        rulesSectionFilterControl

                        if selectedSection == .all || selectedSection == .routeTester {
                            RouteTesterCard(
                                summary: summary,
                                externalRequest: externalRouteTestRequest,
                                effectiveGeoSiteData: { effectiveGeoSiteData(for: summary) },
                                onLocateRule: { matchedRuleID in
                                    locateRule(matchedRuleID, using: scrollProxy)
                                }
                            )
                            .environmentObject(tunnel)
                        }

                        // Only the middle cards are lazy. Keep the outer width proposal
                        // stable and the ordered rule list directly addressable by scrollTo
                        // and XCUITests without nesting LazyVStack inside LazyVStack.
                        if selectedSection == .all || selectedSection == .appAndCustom || selectedSection == .providers {
                            LazyVStack(alignment: .leading, spacing: AetherVisual.sectionSpacing + AetherVisual.s1) {
                                if selectedSection == .all || selectedSection == .appAndCustom {
                                    ScenarioRulePresetsSection()

                                    ApplicationRulesSection()

                                    customRulesSection(
                                        onTestRequest: { request in
                                            scrollToRouteTester(using: scrollProxy, request: request)
                                        }
                                    )
                                }

                                if selectedSection == .all || selectedSection == .providers {
                                    customRuleProvidersSection()

                                    if let summary, !summary.ruleProviders.isEmpty {
                                        section(title: AppLocalization.string("Rule providers"), note: nil) {
                                            VStack(spacing: 0) {
                                                ForEach(summary.ruleProviders) { provider in
                                                    ProviderRow(provider: provider, tint: AppSection.rules.tileColor)
                                                    if provider.id != summary.ruleProviders.last?.id {
                                                        Divider().padding(.leading, AetherVisual.rowDividerInset)
                                                    }
                                                }
                                            }
                                            .aetherPanel()
                                        }
                                    }

                                    if let routingMessage = tunnel.routingResourceMessage {
                                        Group {
                                            if tunnel.routingResourceMessageIsError {
                                                AetherInlineMessage(text: routingMessage, kind: .failure, isCompact: true)
                                            } else {
                                                Label(routingMessage, systemImage: "checkmark.circle.fill")
                                                    .font(.caption)
                                                    .foregroundStyle(AetherReadableTint(color: .green))
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                        }
                                        .padding(.horizontal, AetherVisual.s1)
                                    }

                                    if !tunnel.requiredRoutingResources.isEmpty {
                                        RoutingResourcesCard(
                                            importResource: { kind in
                                                routingResourceImportKind = kind
                                                isResourceImporterPresented = true
                                            }
                                        )
                                        .environmentObject(tunnel)
                                    }

                                    RoutingResourceMirrorSettingsCard(
                                        importResource: { kind in
                                            routingResourceImportKind = kind
                                            isResourceImporterPresented = true
                                        }
                                    )
                                    .environmentObject(tunnel)

                                    if let summary {
                                        TruncationNotice(
                                            visibleCount: summary.ruleProviders.count,
                                            totalCount: summary.ruleProviderCount
                                        )
                                    }
                                }
                            }
                            .accessibilityElement(children: .contain)
                        }

                        if selectedSection == .profileRules
                            || (selectedSection == .all && (isProfileRulesMounted || highlightedRuleID != nil)) {
                            profileRulesBlock(
                                summary: summary,
                                displayedRules: displayedRules,
                                scrollProxy: scrollProxy
                            )
                        }
                    }
                    .aetherPageContent(.wide)
                    .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: selectedSection)
                    .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: tunnel.customRuleMessage)
                    .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: tunnel.ruleProviderMessage)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(AppLocalization.string("Routing rules content"))
                }
            }
            .scrollIndicators(.hidden)
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.size.width > 0 && proxy.size.width < 600
            } action: { isCompact in
                if usesCompactSectionFilter != isCompact {
                    usesCompactSectionFilter = isCompact
                }
            }
            .onAppear {
                rebuildDisplayedProfileRules()
                if let summary {
                    consumePendingRuleTestDestination(summary: summary, scrollProxy: scrollProxy)
                }
            }
            .onChange(of: tunnel.pendingRuleTestDestination) { _, _ in
                if let summary = tunnel.activeProfileSummary {
                    consumePendingRuleTestDestination(summary: summary, scrollProxy: scrollProxy)
                }
            }
            .onChange(of: tunnel.activeProfileID) { _, _ in
                highlightedRuleID = nil
                showsAllProfileRules = false
                searchText = ""
                debouncedSearchText = ""
                selectedAction = .all
                selectedProfileKindFilter = .all
                cachedIndexedFullRules = []
                cachedIndexedFullSignature = nil
                cachedIndexedPreviewRules = []
                cachedIndexedPreviewSignature = nil
                rebuildDisplayedProfileRules()
            }
            .onChange(of: activeSummarySignature) { _, _ in
                rebuildDisplayedProfileRules()
            }
            .onChange(of: tunnel.customRules) { _, _ in
                if reorderCommitTask == nil {
                    pendingDestinationOrder = nil
                }
            }
            .onChange(of: selectedSection) { _, _ in
                rebuildDisplayedProfileRules()
            }
            .onChange(of: debouncedSearchText) { _, _ in
                rebuildDisplayedProfileRules()
            }
            .onChange(of: selectedAction) { _, _ in
                rebuildDisplayedProfileRules()
            }
            .onChange(of: selectedProfileKindFilter) { _, _ in
                rebuildDisplayedProfileRules()
            }
            .onChange(of: showsAllProfileRules) { _, _ in
                rebuildDisplayedProfileRules()
            }
            .onChange(of: highlightedRuleID) { _, _ in
                rebuildDisplayedProfileRules()
            }
            .task(id: searchText) {
                let current = searchText
                if current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    debouncedSearchText = ""
                    return
                }
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                debouncedSearchText = current
            }
            .task(id: customSearchText) {
                let current = customSearchText
                if current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    debouncedCustomSearchText = ""
                    return
                }
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                debouncedCustomSearchText = current
            }
        }
        .onChange(of: pageActive, initial: true) { _, active in
            if active {
                tunnel.sectionTransitionCoalescer.deferAction(key: "rules.mountProfileRules") {
                    guard pageActive else { return }
                    if !isProfileRulesMounted {
                        isProfileRulesMounted = true
                    }
                }
                tunnel.sectionTransitionCoalescer.deferAction(key: "rules.hitCountObserve") {
                    guard pageActive else { return }
                    RuleHitCountStore.shared.setUIObserving(true)
                }
            } else {
                if isProfileRulesMounted {
                    isProfileRulesMounted = false
                }
                RuleHitCountStore.shared.setUIObserving(false)
            }
            if !active { finishRuleEditing() }
        }
        .onDisappear {
            isProfileRulesMounted = false
            RuleHitCountStore.shared.setUIObserving(false)
            finishRuleEditing()
        }
        .accessibilityIdentifier("rules-page")
#if DEBUG
        .task {
            // Isolated screenshot review only: open one sheet on launch.
            switch ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_SHEET"] {
            case "custom-rule": activeSheet = .addOrEditRule(nil)
            default: break
            }
        }
#endif
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case let .addOrEditRule(rule):
                CustomRuleEditorSheet(
                    initialRule: rule,
                    effectiveGeoSiteData: { effectiveGeoSiteData(for: tunnel.activeProfileSummary) },
                    onSave: { updatedRule in
                        if rule != nil {
                            return await tunnel.updateCustomRule(updatedRule)
                        }
                        return await tunnel.addCustomRule(updatedRule)
                    }
                )
                .environmentObject(tunnel)
            case let .addOrEditProvider(provider):
                RuleProviderEditorSheet(
                    initialProvider: provider,
                    onSave: { updatedProvider in
                        if provider != nil {
                            return await tunnel.updateCustomRuleProvider(updatedProvider)
                        }
                        return await tunnel.addCustomRuleProvider(updatedProvider)
                    },
                    onDelete: provider.map { existing in
                        {
                            Task { await tunnel.deleteCustomRuleProvider(id: existing.id) }
                        }
                    }
                )
                .environmentObject(tunnel)
            case let .previewProvider(provider):
                RuleProviderPreviewSheet(provider: provider) { sample in
                    if selectedSection != .all && selectedSection != .routeTester {
                        selectedSection = .all
                    }
                    externalRouteTestRequest = RouteTestRequest(query: sample)
                }
                .environmentObject(tunnel)
            }
        }
        .confirmationDialog(
            AppLocalization.string("Delete this custom rule set?"),
            isPresented: Binding(
                get: { providerPendingDeletion != nil },
                set: { if !$0 { providerPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(AppLocalization.string("Delete"), role: .destructive) {
                guard let target = providerPendingDeletion else { return }
                providerPendingDeletion = nil
                Task { await tunnel.deleteCustomRuleProvider(id: target.id) }
            }
            Button(AppLocalization.string("Cancel"), role: .cancel) {
                providerPendingDeletion = nil
            }
        } message: {
            if let providerPendingDeletion {
                Text(providerPendingDeletion.name)
            }
        }
        .onChange(of: isResourceImporterPresented) { _, isPresented in
            if !isPresented {
                routingResourceImportKind = nil
            }
        }
        .fileImporter(
            isPresented: $isResourceImporterPresented,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false
        ) { result in
            guard let kind = routingResourceImportKind else { return }
            routingResourceImportKind = nil
            switch result {
            case let .success(urls):
                guard let url = urls.first else { return }
                Task { await tunnel.importRoutingResource(kind, from: url) }
            case let .failure(error):
                tunnel.routingResourceMessage = tunnel.localizedRoutingResourceOperationError(error)
                tunnel.routingResourceMessageIsError = true
            }
        }
    }

    /// A heading above a group, with an optional quieter note beside it, as
    /// in System Settings.
    private func section<Content: View>(
        title: String,
        note: String?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSectionHeader(title: title, note: note)
            content()
        }
    }

    @ViewBuilder
    private var rulesSectionFilterControl: some View {
        if usesCompactSectionFilter {
            HStack(spacing: AetherVisual.s2) {
                Text(AppLocalization.string("Rule sections"))
                    .font(.subheadline)
                    .foregroundStyle(AetherVisual.secondaryText)
                Spacer(minLength: AetherVisual.s2)
                Picker(AppLocalization.string("Rule sections"), selection: $selectedSection) {
                    ForEach(RulesPageSectionFilter.allCases) { sectionFilter in
                        Text(sectionFilter.title).tag(sectionFilter)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
                .accessibilityIdentifier("rules-section-filter")
            }
        } else {
            PageSegmentPicker(
                selection: $selectedSection,
                options: RulesPageSectionFilter.allCases.map {
                    .init(value: $0, title: $0.title)
                },
                accessibilityLabel: AppLocalization.string("Rule sections"),
                accessibilityIdentifier: "rules-section-filter",
                fillsWidth: true
            )
        }
    }

    // MARK: Custom rules

    private func customRulesSection(
        onTestRequest: @escaping (RouteTestRequest) -> Void
    ) -> some View {
        let allRulesList = pendingDestinationOrder ?? destinationRules
        return section(
            title: AppLocalization.string("Custom rules"),
            note: AppLocalization.string("Checked after application rules")
        ) {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let msg = tunnel.customRuleMessage {
                    Label(msg, systemImage: tunnel.customRuleMessageIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(tunnel.customRuleMessageIsError ? AnyShapeStyle(AetherReadableTint(color: .red)) : AnyShapeStyle(AetherVisual.secondaryText))
                        .padding(.horizontal, AetherVisual.s4)
                        .padding(.top, AetherVisual.s3)
                        .transition(AetherVisual.insertion)
                }
                if allRulesList.isEmpty {
                    HStack(spacing: AetherVisual.s3) {
                        Text(AppLocalization.string("No custom rules yet. To always send a site direct or through the proxy, add a rule here."))
                            .font(.subheadline)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: AetherVisual.s2)
                        Button(AppLocalization.string("Add")) {
                            activeSheet = .addOrEditRule(nil)
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .disabled(isRuleMutationBusy)
                    }
                    .padding(AetherVisual.s4)
                } else {
                    let visibleRules = filteredDestinationRules(from: allRulesList)
                    let reorderingDisabled = isCustomFiltered
                    let indexByID = Dictionary(
                        allRulesList.enumerated().map { ($1.id, $0) },
                        uniquingKeysWith: { first, _ in first }
                    )
                    customRulesFilterBar(rules: allRulesList)
                    if reorderingDisabled {
                        HStack(spacing: AetherVisual.s2) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .font(.caption)
                                .foregroundStyle(AetherVisual.secondaryText)
                                .accessibilityHidden(true)
                            Text(AppLocalization.string("Clear search and filters to reorder custom rules."))
                                .font(.caption)
                                .foregroundStyle(AetherVisual.secondaryText)
                            Spacer(minLength: 0)
                            Button(AppLocalization.string("Clear Filters")) {
                                customSearchText = ""
                                debouncedCustomSearchText = ""
                                selectedCustomAction = .all
                                selectedCustomKindFilter = .all
                            }
                            .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                            .font(.caption)
                            .accessibilityIdentifier("custom-rules-clear-filters")
                        }
                        .padding(.horizontal, AetherVisual.s4)
                        .padding(.vertical, AetherVisual.s2)
                        if visibleRules.isEmpty {
                            Divider().padding(.horizontal, AetherVisual.s4)
                        }
                    }
                    if visibleRules.isEmpty {
                        Text(AppLocalization.string("No rules match. Try another filter or clear the search."))
                            .font(.subheadline)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(AetherVisual.s4)
                    } else {
                        ForEach(visibleRules) { rule in
                            let fullIndex = indexByID[rule.id] ?? 0
                            let rowView = CustomRuleRow(
                                rule: rule,
                                isBusy: isRuleMutationBusy,
                                canMoveUp: !reorderingDisabled && fullIndex > 0,
                                canMoveDown: !reorderingDisabled && fullIndex + 1 < allRulesList.count,
                                isReorderingDisabledByFilter: reorderingDisabled,
                                isDragging: draggingCustomRuleID == rule.id,
                                onMoveUp: {
                                    scheduleCustomRuleMove(id: rule.id, direction: .up)
                                },
                                onMoveDown: {
                                    scheduleCustomRuleMove(id: rule.id, direction: .down)
                                },
                                onMoveToTop: {
                                    scheduleCustomRuleMove(id: rule.id, direction: .top)
                                },
                                onMoveToBottom: {
                                    scheduleCustomRuleMove(id: rule.id, direction: .bottom)
                                },
                                onToggle: {
                                    Task { await tunnel.toggleCustomRule(id: rule.id) }
                                },
                                onEdit: {
                                    activeSheet = .addOrEditRule(rule)
                                },
                                onDelete: {
                                    Task { await deleteCustomRuleWithCompanion(rule) }
                                },
                                onTest: {
                                    onTestRequest(routeTestRequest(for: rule))
                                }
                            )
                            .padding(.horizontal, AetherVisual.listCardInset)
                            .padding(.vertical, AetherVisual.sMicro)
                            .transition(AetherVisual.insertion)

                            if !reorderingDisabled && !isRuleMutationBusy {
                                rowView
                                    .onDrag {
                                        draggingCustomRuleID = rule.id
                                        return NSItemProvider(object: rule.id.uuidString as NSString)
                                    }
                                    .onDrop(
                                        of: [.text],
                                        delegate: CustomRuleDropDelegate(
                                            targetRuleID: rule.id,
                                            reduceMotion: reduceMotion,
                                            draggingRuleID: $draggingCustomRuleID,
                                            currentRules: { pendingDestinationOrder ?? destinationRules },
                                            onReorder: { reordered in
                                                scheduleCustomRuleReorder(reordered)
                                            }
                                        )
                                    )
                            } else {
                                rowView
                            }
                        }
                        Spacer(minLength: AetherVisual.listCardInset)
                    }
                }
            }
            .aetherPanel()
            .accessibilityElement(children: .contain)
            .accessibilityLabel(AppLocalization.string("Custom rules"))
            .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: allRulesList.map(\.id))
        }
    }

    private func customRulesFilterBar(rules: [CustomRule]) -> some View {
        let directCount = rules.filter { RuleActionFilter.direct.accepts($0.target.rawString) }.count
        let rejectCount = rules.filter { RuleActionFilter.reject.accepts($0.target.rawString) }.count
        let proxyCount = rules.filter { RuleActionFilter.proxy.accepts($0.target.rawString) }.count
        let totalCount = rules.count
        return VStack(alignment: .leading, spacing: 0) {
            AetherRulesFilterBarLayout {
                customActionFilterMenuOrSegments(
                    totalCount: totalCount,
                    proxyCount: proxyCount,
                    directCount: directCount,
                    rejectCount: rejectCount
                )
                RuleDistributionBar(
                    directCount: directCount,
                    proxyCount: proxyCount,
                    rejectCount: rejectCount,
                    totalCount: totalCount,
                    routingMode: tunnel.effectiveRoutingMode
                )
                .accessibilityHidden(true)
                customRulesSearchField
            }
            .padding(.horizontal, AetherVisual.s3)
            .padding(.top, AetherVisual.s3)
            .padding(.bottom, AetherVisual.s2)
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.size.width > 0 && proxy.size.width < 520
            } action: { isCompact in
                if usesCompactCustomActionFilter != isCompact {
                    usesCompactCustomActionFilter = isCompact
                }
            }

            RuleKindFilterStrip(
                selection: $selectedCustomKindFilter,
                accessibilityIdentifierPrefix: "custom-rules-kind-filter"
            )
            .padding(.horizontal, AetherVisual.s3)
            .padding(.bottom, AetherVisual.s3)

            Divider().padding(.horizontal, AetherVisual.s4)
        }
    }

    private func routeTestRequest(for rule: CustomRule) -> RouteTestRequest {
        switch rule.kind {
        case .dstPort:
            let port = Int(rule.value.trimmingCharacters(in: .whitespacesAndNewlines))
            return RouteTestRequest(query: "example.com", port: port)
        case .network:
            let net: RouteTraceNetwork = rule.value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "UDP"
                ? .udp
                : .tcp
            return RouteTestRequest(query: "example.com", network: net)
        case .processPath:
            return RouteTestRequest(query: "example.com", processPath: rule.value)
        case .processName:
            return RouteTestRequest(query: "example.com", processPath: "/usr/bin/\(rule.value)")
        default:
            return RouteTestRequest(query: rule.value)
        }
    }

    private func deleteCustomRuleWithCompanion(_ rule: CustomRule) async {
        let companionID: UUID? = {
            guard rule.kind == .processPath else { return nil }
            let basename = URL(fileURLWithPath: rule.value).lastPathComponent
            guard !basename.isEmpty else { return nil }
            let hasOtherProcessPathWithSameBasename = tunnel.customRules.contains {
                $0.id != rule.id
                    && $0.kind == .processPath
                    && URL(fileURLWithPath: $0.value).lastPathComponent == basename
            }
            guard !hasOtherProcessPathWithSameBasename else { return nil }
            let localizedComment = AppLocalization.format("%@ (process name)", basename)
            let legacyComment = "\(basename) (basename fallback)"
            return tunnel.customRules.first { candidate in
                candidate.kind == .processName
                    && candidate.value == basename
                    && (candidate.comment == localizedComment || candidate.comment == legacyComment)
            }?.id
        }()
        guard await tunnel.deleteCustomRule(id: rule.id) else { return }
        if let companionID {
            _ = await tunnel.deleteCustomRule(id: companionID)
        }
    }

    private func scheduleCustomRuleMove(id: UUID, direction: CustomRuleMoveDirection) {
        var working = pendingDestinationOrder ?? destinationRules
        guard let pos = working.firstIndex(where: { $0.id == id }) else { return }
        switch direction {
        case .up:
            guard pos > 0 else { return }
            working.swapAt(pos, pos - 1)
        case .down:
            guard pos + 1 < working.count else { return }
            working.swapAt(pos, pos + 1)
        case .top:
            guard pos > 0 else { return }
            let moved = working.remove(at: pos)
            working.insert(moved, at: 0)
        case .bottom:
            guard pos + 1 < working.count else { return }
            let moved = working.remove(at: pos)
            working.append(moved)
        }
        withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
            scheduleCustomRuleReorder(working)
        }
    }

    private func scheduleCustomRuleReorder(_ orderedDestinationRules: [CustomRule]) {
        pendingDestinationOrder = orderedDestinationRules
        reorderCommitTask?.cancel()
        reorderCommitTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await commitPendingCustomRuleOrder(orderedDestinationRules)
        }
    }

    private func finishRuleEditing() {
        locateRuleTask?.cancel()
        locateRuleTask = nil
        flushPendingCustomRuleOrderOnDisappear()
    }

    private func flushPendingCustomRuleOrderOnDisappear() {
        guard reorderCommitTask != nil, let pending = pendingDestinationOrder else { return }
        reorderCommitTask?.cancel()
        reorderCommitTask = nil
        Task { @MainActor in
            await commitPendingCustomRuleOrder(pending)
        }
    }

    private func commitPendingCustomRuleOrder(_ orderedDestinationRules: [CustomRule]) async {
        defer {
            if pendingDestinationOrder == orderedDestinationRules {
                reorderCommitTask = nil
            }
        }
        while tunnel.isTransitioning || tunnel.isUpdatingCustomRules {
            try? await Task.sleep(for: .milliseconds(100))
            if Task.isCancelled { return }
        }
        let currentAll = tunnel.customRules
        let orderedByID = Dictionary(uniqueKeysWithValues: orderedDestinationRules.map { ($0.id, $0) })
        let nonAppCurrent = currentAll.filter { $0.kind != .application }
        guard nonAppCurrent.count == orderedDestinationRules.count,
              nonAppCurrent.allSatisfy({ orderedByID[$0.id] != nil }) else {
            if pendingDestinationOrder == orderedDestinationRules {
                pendingDestinationOrder = nil
            }
            return
        }

        var merged: [CustomRule] = []
        merged.reserveCapacity(currentAll.count)
        var destCursor = orderedDestinationRules.makeIterator()
        for existing in currentAll {
            if existing.kind == .application {
                merged.append(existing)
            } else if let nextDest = destCursor.next() {
                merged.append(nextDest)
            }
        }

        tunnel.isUpdatingCustomRules = true
        defer { tunnel.isUpdatingCustomRules = false }
        do {
            if !tunnel.isUIReviewMode {
                let toSave = merged
                try await Task.detached(priority: .userInitiated) {
                    try CustomRuleStore.applicationGroup().save(toSave)
                }.value
            }
            tunnel.customRules = merged
            tunnel.customRuleMessage = nil
            tunnel.customRuleMessageIsError = false
            await tunnel.refreshActiveProfileSummaryOffMainActor()
            await tunnel.reloadCustomRulesLive()
            if pendingDestinationOrder == orderedDestinationRules {
                pendingDestinationOrder = nil
            }
        } catch {
            tunnel.customRuleMessage = tunnel.localizedCustomRuleError(error)
            tunnel.customRuleMessageIsError = true
            pendingDestinationOrder = nil
        }
    }

    /// Custom rules other than application rules, which have their own
    /// section above.
    private var destinationRules: [CustomRule] {
        tunnel.customRules.filter { $0.kind != .application }
    }

    @ViewBuilder
    private var blockQUICButton: some View {
        let existing = existingBlockQUICRule
        Button {
            Task {
                if let existing {
                    if !existing.isEnabled {
                        await tunnel.toggleCustomRule(id: existing.id)
                    }
                } else {
                    _ = await tunnel.addCustomRule(CustomRule.blockQUICPreset())
                }
            }
        } label: {
            Label(
                existing?.isEnabled == true
                    ? AppLocalization.string("QUIC Blocked (UDP 443)")
                    : AppLocalization.string("Block QUIC (UDP 443)"),
                systemImage: existing?.isEnabled == true ? "checkmark.shield.fill" : "bolt.slash.fill"
            )
            .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.aetherGlassCapsule(tier: .compact))
        .disabled(existing?.isEnabled == true || tunnel.isTransitioning || tunnel.isUpdatingCustomRules)
        .accessibilityIdentifier("block-quic-preset-button")
    }

    private static let blockQUICSignature = CustomRule.blockQUICPreset().toClashRuleString().uppercased()

    private var existingBlockQUICRule: CustomRule? {
        guard !tunnel.customRules.isEmpty else { return nil }
        return tunnel.customRules.first {
            $0.kind == .and && $0.toClashRuleString().uppercased() == Self.blockQUICSignature
        }
    }

    private func filteredDestinationRules(from rules: [CustomRule]) -> [CustomRule] {
        let trimmedQuery = debouncedCustomSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = trimmedQuery.lowercased()
        return rules.filter { rule in
            guard selectedCustomAction.accepts(rule.target.rawString) else { return false }
            guard selectedCustomKindFilter.accepts(kind: rule.kind.rawValue) else { return false }
            guard !query.isEmpty else { return true }
            return rule.kind.rawValue.lowercased().contains(query)
                || rule.value.lowercased().contains(query)
                || rule.target.rawString.lowercased().contains(query)
                || (rule.comment?.lowercased().contains(query) ?? false)
        }
    }

    private func effectiveGeoSiteData(for summary: ProfileConfigurationSummary?) -> Data? {
        if let downloaded = try? tunnel.routingResourceStoreFactory()
            .launchResourceSnapshot(for: "rules:\n  - GEOSITE,cn,DIRECT\n")[.geoSite] {
            return downloaded
        }
        return tunnel.slicedGeoSiteData(for: summary)
    }

    private func scrollToRouteTester(using scrollProxy: ScrollViewProxy, query: String) {
        scrollToRouteTester(using: scrollProxy, request: RouteTestRequest(query: query))
    }

    private func scrollToRouteTester(using scrollProxy: ScrollViewProxy, request: RouteTestRequest) {
        if selectedSection != .all && selectedSection != .routeTester {
            selectedSection = .all
        }
        externalRouteTestRequest = request
        Task { @MainActor in
            await Task.yield()
            withAnimation(AetherVisual.animation(AetherVisual.panelSpring)) {
                scrollProxy.scrollTo("route-tester-card", anchor: .top)
            }
        }
    }

    private func consumePendingRuleTestDestination(
        summary: ProfileConfigurationSummary,
        scrollProxy: ScrollViewProxy
    ) {
        guard let pending = tunnel.pendingRuleTestDestination?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !pending.isEmpty
        else { return }
        tunnel.pendingRuleTestDestination = nil
        if selectedSection != .all {
            selectedSection = .all
        }
        externalRouteTestRequest = RouteTestRequest(query: pending)
        let customHosts = Dictionary(
            tunnel.effectiveCustomHosts
                .filter(\.isEnabled)
                .map { ($0.domain.lowercased(), $0.ip) },
            uniquingKeysWith: { _, last in last }
        )
        if case let .matched(result) = RouteTesterCard.evaluateMatch(
            query: pending,
            rules: summary.allRules,
            totalRuleCount: summary.ruleCount,
            customHosts: customHosts,
            geoSiteData: effectiveGeoSiteData(for: summary)
        ) {
            locateRule(result.matchedRule.id, using: scrollProxy)
        }
    }

    private func locateRule(_ ruleID: Int, using scrollProxy: ScrollViewProxy) {
        if selectedSection == .routeTester || (selectedSection != .all && selectedSection != .profileRules) {
            selectedSection = .all
        }
        if let summary = tunnel.activeProfileSummary, ruleID >= summary.rules.count {
            showsAllProfileRules = true
        }
        searchText = ""
        debouncedSearchText = ""
        selectedAction = .all
        selectedProfileKindFilter = .all
        highlightedRuleID = ruleID
        rebuildDisplayedProfileRules()
        locateRuleTask?.cancel()
        locateRuleTask = Task { @MainActor in
            for attempt in 0..<4 {
                await Task.yield()
                guard !Task.isCancelled else { return }
                if attempt == 0 {
                    try? await Task.sleep(for: .milliseconds(35))
                    guard !Task.isCancelled else { return }
                    continue
                }
                if attempt == 1 {
                    withAnimation(AetherVisual.animation(AetherVisual.panelSpring)) {
                        scrollProxy.scrollTo(ruleID, anchor: .center)
                    }
                } else {
                    try? await Task.sleep(for: .milliseconds(45))
                    guard !Task.isCancelled else { return }
                    scrollProxy.scrollTo(ruleID, anchor: .center)
                }
            }
            locateRuleTask = nil
        }
    }

    // MARK: Custom rule providers

    private func customRuleProvidersSection() -> some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSectionHeader(
                title: AppLocalization.string("Custom rule providers"),
                note: AppLocalization.string("HTTPS rule lists compiled after custom rules")
            ) {
                HStack(spacing: AetherVisual.s2) {
                    if !tunnel.customRuleProviders.isEmpty {
                        Button {
                            Task { await tunnel.refreshAllCustomRuleProviders() }
                        } label: {
                            AetherProgressButtonLabel(
                                AppLocalization.string("Update All"),
                                systemImage: "arrow.clockwise",
                                isWorking: tunnel.isRefreshingAllRuleProviders
                            )
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .lineLimit(1)
                        .fixedSize()
                        .disabled(tunnel.isRefreshingAllRuleProviders || isRuleMutationBusy)
                        .accessibilityIdentifier("refresh-all-rule-providers")
                    }
                    Button {
                        activeSheet = .addOrEditProvider(nil)
                    } label: {
                        Label(AppLocalization.string("Add Rule Set"), systemImage: "plus")
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .lineLimit(1)
                    .fixedSize()
                    .disabled(isRuleMutationBusy)
                    .accessibilityIdentifier("add-custom-rule-provider")
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                if let msg = tunnel.ruleProviderMessage {
                    Label(
                        msg,
                        systemImage: tunnel.ruleProviderMessageIsError
                            ? "exclamationmark.triangle.fill"
                            : "checkmark.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(
                        tunnel.ruleProviderMessageIsError
                            ? AnyShapeStyle(AetherReadableTint(color: .red))
                            : AnyShapeStyle(AetherVisual.secondaryText)
                    )
                    .padding(.horizontal, AetherVisual.s4)
                    .padding(.top, AetherVisual.s3)
                    .transition(AetherVisual.insertion)
                }

                if tunnel.customRuleProviders.isEmpty {
                    HStack(spacing: AetherVisual.s3) {
                        Text(AppLocalization.string("No custom rule sets yet. Subscribe to an HTTPS domain, IP-CIDR, or classical rule list to apply rules across profiles."))
                            .font(.subheadline)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: AetherVisual.s2)
                        Button(AppLocalization.string("Add")) {
                            activeSheet = .addOrEditProvider(nil)
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .disabled(isRuleMutationBusy)
                    }
                    .padding(AetherVisual.s4)
                } else {
                    LazyVStack(spacing: AetherVisual.sCompact) {
                        ForEach(tunnel.customRuleProviders) { provider in
                            CustomRuleProviderRow(
                                provider: provider,
                                isBusy: isRuleMutationBusy,
                                isRefreshing: tunnel.refreshingRuleProviderIDs.contains(provider.id),
                                onToggle: {
                                    Task { await tunnel.toggleCustomRuleProvider(id: provider.id) }
                                },
                                onRefresh: {
                                    Task { await tunnel.refreshCustomRuleProvider(id: provider.id) }
                                },
                                onPreview: {
                                    activeSheet = .previewProvider(provider)
                                },
                                onEdit: {
                                    activeSheet = .addOrEditProvider(provider)
                                },
                                onDelete: {
                                    providerPendingDeletion = provider
                                }
                            )
                            .transition(AetherVisual.insertion)
                        }
                    }
                    .padding(AetherVisual.listCardInset)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(AppLocalization.string("Custom rule providers"))
                }
            }
            .aetherPanel()
            .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: tunnel.customRuleProviders.map(\.id))
        }
    }

    // MARK: Profile rules

    private func ruleOverrideTargets(summary: ProfileConfigurationSummary) -> [CustomRuleTarget] {
        let groups = summary.proxyGroups.map { CustomRuleTarget.proxy($0.name) }
        return [.direct] + groups + [.reject]
    }

    @ViewBuilder
    private func profileRulesBlock(
        summary: ProfileConfigurationSummary?,
        displayedRules: [RuleConfigurationSummary],
        scrollProxy: ScrollViewProxy
    ) -> some View {
        if let summary {
            profileRulesSection(
                summary: summary,
                displayedRules: displayedRules,
                onTestDestination: { destination in
                    scrollToRouteTester(using: scrollProxy, query: destination)
                }
            )

            if !isProfileFiltered {
                TruncationNotice(
                    visibleCount: displayedRules.count,
                    totalCount: summary.ruleCount
                )
            }
        } else {
            FeatureEmptyState(
                symbol: "list.bullet.rectangle.portrait",
                title: AppLocalization.string("No rule set loaded"),
                detail: AppLocalization.string("Import a validated profile to inspect profile routing order and targets.")
            )
        }
    }

    private func profileRulesSection(
        summary: ProfileConfigurationSummary,
        displayedRules: [RuleConfigurationSummary],
        onTestDestination: @escaping (String) -> Void
    ) -> some View {
        let directCount = summary.directRuleCount
        let rejectCount = summary.rejectRuleCount
        let proxyCount = summary.proxyRuleCount
        let totalCount = summary.ruleCount
        let overrideTargets = ruleOverrideTargets(summary: summary)
        let hasActiveProfileFilter = isProfileFiltered
        let destinationRuleTargets: [String: CustomRuleTarget] = tunnel.customRules.isEmpty
            ? [:]
            : Dictionary(
                tunnel.customRules
                    .filter(\.isEnabled)
                    .map { ("\($0.kind.rawValue)|\($0.value.lowercased())", $0.target) },
                uniquingKeysWith: { first, _ in first }
            )
        return section(
            title: AppLocalization.string("Profile rules"),
            note: AppLocalization.string("Matched top to bottom; the first match wins")
        ) {
            // Single LazyVStack directly inside .aetherPanel() (no redundant outer VStack)
            // so 10k-rule profiles stay lazy without nested stack measurement overhead.
            LazyVStack(alignment: .leading, spacing: 0) {
                if summary.rules.isEmpty {
                    FeatureEmptyState(
                        symbol: "list.bullet.rectangle.portrait",
                        title: AppLocalization.string("No explicit rules"),
                        detail: AppLocalization.string("The active profile contains no ordered rule entries. Its effective fallback is determined only after the protocol core validates and starts the profile.")
                    )
                    .padding(AetherVisual.s4)
                } else {
                    AetherRulesFilterBarLayout {
                        actionFilter(summary: summary)
                        RuleDistributionBar(
                            directCount: directCount, proxyCount: proxyCount,
                            rejectCount: rejectCount, totalCount: totalCount,
                            routingMode: tunnel.effectiveRoutingMode
                        )
                        // Decorative: the filter's segments carry the counts.
                        .accessibilityHidden(true)
                        rulesSearchField
                    }
                    .padding(.horizontal, AetherVisual.s3)
                    .padding(.top, AetherVisual.s3)
                    .padding(.bottom, AetherVisual.s2)
                    .onGeometryChange(for: Bool.self) { proxy in
                        proxy.size.width > 0 && proxy.size.width < 520
                    } action: { isCompact in
                        if usesCompactActionFilter != isCompact {
                            usesCompactActionFilter = isCompact
                        }
                    }

                    RuleKindFilterStrip(
                        selection: $selectedProfileKindFilter,
                        accessibilityIdentifierPrefix: "rules-kind-filter"
                    )
                    .padding(.horizontal, AetherVisual.s3)
                    .padding(.bottom, AetherVisual.s3)

                    if let modeNote {
                        Label(modeNote, systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, AetherVisual.s4)
                            .padding(.bottom, AetherVisual.s2)
                            .accessibilityIdentifier("rule-distribution-mode-note")
                            .transition(AetherVisual.insertion)
                    }

                    if displayedRules.isEmpty {
                        Text(AppLocalization.string("No rules match. Try another filter or clear the search."))
                            .font(.subheadline)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(AetherVisual.s5)
                    } else {
                        ForEach(displayedRules) { rule in
                            Divider().padding(.leading, AetherVisual.s4)
                            let existingOverrideTarget = rule.overrideCustomRuleKind.flatMap { kind -> CustomRuleTarget? in
                                guard let criteria = rule.criteria?.trimmingCharacters(in: .whitespacesAndNewlines) else {
                                    return nil
                                }
                                return destinationRuleTargets["\(kind.rawValue)|\(criteria.lowercased())"]
                            }
                            RuleRow(
                                rule: rule,
                                isHighlighted: highlightedRuleID == rule.id,
                                overrideTargets: rule.overrideCustomRuleKind == nil ? [] : overrideTargets,
                                existingOverrideTarget: existingOverrideTarget,
                                onTest: { destination in
                                    onTestDestination(destination)
                                },
                                onOverride: { target in
                                    guard let customRule = rule.makeCustomRuleOverride(target: target) else { return }
                                    Task {
                                        await tunnel.setDestinationRule(
                                            kind: customRule.kind,
                                            value: customRule.value,
                                            noResolve: customRule.noResolve,
                                            target: customRule.target
                                        )
                                    }
                                }
                            )
                            .id(rule.id)
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(AppLocalization.string("Ordered routing rules"))

                        if summary.allRules.count > summary.rules.count, !hasActiveProfileFilter {
                            Divider().padding(.leading, AetherVisual.s4)
                            HStack {
                                Spacer()
                                Button {
                                    withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                                        showsAllProfileRules.toggle()
                                    }
                                } label: {
                                    Text(
                                        showsAllProfileRules
                                            ? AppLocalization.format("Show first %lld rules", Int64(summary.rules.count))
                                            : AppLocalization.format("Show all %lld rules", Int64(summary.allRules.count))
                                    )
                                    .font(.caption.weight(.medium))
                                }
                                .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                                .accessibilityIdentifier("rules-toggle-show-all")
                                Spacer()
                            }
                            .padding(.vertical, AetherVisual.s2)
                        } else {
                            Spacer(minLength: AetherVisual.s1)
                        }
                    }
                }
            }
            .aetherPanel()
            .accessibilityElement(children: .contain)
            .accessibilityLabel(AppLocalization.string("Profile rules"))
            .animation(
                displayedRules.count <= 60
                    ? AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)
                    : nil,
                value: displayedRules.count
            )

            AetherFlowLayout(spacing: AetherVisual.s1) {
                Text(AppLocalization.string("This is a summary of the profile; bypass rules and runtime optimization can also affect traffic."))
                Button(AppLocalization.string("Manage bypass rules")) {
                    AppWindowManager.shared.requestSettingsTab("bypass")
                    openSettings()
                }
                .buttonStyle(.plain).foregroundStyle(Color.accentColor)
            }
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
            .padding(.horizontal, AetherVisual.s2)
            .padding(.top, AetherVisual.s1)
        }
    }

    private var modeNote: String? {
        switch tunnel.effectiveRoutingMode {
        case .rule: nil
        case .global: AppLocalization.string("Global mode does not match rules; all traffic goes through the proxy.")
        case .direct: AppLocalization.string("Direct mode does not match rules; all traffic connects directly.")
        }
    }

    @ViewBuilder
    private func actionFilter(summary: ProfileConfigurationSummary) -> some View {
        actionFilterMenuOrSegments(
            totalCount: summary.ruleCount,
            proxyCount: summary.proxyRuleCount,
            directCount: summary.directRuleCount,
            rejectCount: summary.rejectRuleCount
        )
    }

    @ViewBuilder
    private func actionFilterMenuOrSegments(
        totalCount: Int,
        proxyCount: Int,
        directCount: Int,
        rejectCount: Int
    ) -> some View {
        let items: [(filter: RuleActionFilter, title: String)] = RuleActionFilter.allCases.map { action in
            let count: Int = switch action {
            case .all: totalCount
            case .direct: directCount
            case .proxy: proxyCount
            case .reject: rejectCount
            }
            return (action, "\(action.shortTitle) \(count)")
        }
        if usesCompactActionFilter {
            Picker(AppLocalization.string("Filter by target"), selection: $selectedAction) {
                ForEach(items, id: \.filter.id) { entry in
                    Text(verbatim: entry.title).tag(entry.filter)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .accessibilityLabel(AppLocalization.string("Filter by target"))
            .accessibilityIdentifier("rules-action-filter")
        } else {
            PageSegmentPicker(
                selection: $selectedAction,
                options: items.map { .init(value: $0.filter, title: $0.title) },
                accessibilityLabel: AppLocalization.string("Filter by target"),
                accessibilityIdentifier: "rules-action-filter",
                equalSegmentWidths: false
            )
        }
    }

    @ViewBuilder
    private func customActionFilterMenuOrSegments(
        totalCount: Int,
        proxyCount: Int,
        directCount: Int,
        rejectCount: Int
    ) -> some View {
        let items: [(filter: RuleActionFilter, title: String)] = RuleActionFilter.allCases.map { action in
            let count: Int = switch action {
            case .all: totalCount
            case .direct: directCount
            case .proxy: proxyCount
            case .reject: rejectCount
            }
            return (action, "\(action.shortTitle) \(count)")
        }
        if usesCompactCustomActionFilter {
            Picker(AppLocalization.string("Filter custom rules by target"), selection: $selectedCustomAction) {
                ForEach(items, id: \.filter.id) { entry in
                    Text(verbatim: entry.title).tag(entry.filter)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .accessibilityLabel(AppLocalization.string("Filter custom rules by target"))
            .accessibilityIdentifier("custom-rules-action-filter")
        } else {
            PageSegmentPicker(
                selection: $selectedCustomAction,
                options: items.map { .init(value: $0.filter, title: $0.title) },
                accessibilityLabel: AppLocalization.string("Filter custom rules by target"),
                accessibilityIdentifier: "custom-rules-action-filter",
                equalSegmentWidths: false
            )
        }
    }

    private var rulesSearchField: some View {
        AetherSearchField(
            text: $searchText,
            prompt: AppLocalization.string("Search rules"),
            accessibilityIdentifier: "rules-search-field"
        )
    }

    private var customRulesSearchField: some View {
        AetherSearchField(
            text: $customSearchText,
            prompt: AppLocalization.string("Search custom rules"),
            accessibilityIdentifier: "custom-rules-search-field"
        )
    }

    private func rebuildDisplayedProfileRules() {
        let summary = tunnel.activeProfileSummary
        let showsProfileRules = summary != nil && (selectedSection == .all || selectedSection == .profileRules)
        guard let summary, showsProfileRules else {
            cachedDisplayedProfileRules = []
            return
        }
        let useFullRules = isProfileFiltered
            || showsAllProfileRules
            || (highlightedRuleID.map { $0 >= summary.rules.count } ?? false)
        let trimmed = debouncedSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if selectedAction == .all, selectedProfileKindFilter == .all, trimmed.isEmpty {
            cachedDisplayedProfileRules = useFullRules ? summary.allRules : summary.rules
            return
        }
        if trimmed.isEmpty {
            let sourceRules = useFullRules ? summary.allRules : summary.rules
            var filtered: [RuleConfigurationSummary] = []
            filtered.reserveCapacity(min(sourceRules.count, 512))
            for rule in sourceRules {
                guard selectedAction.accepts(rule.target) else { continue }
                if selectedProfileKindFilter != .all,
                   RuleKindFilter.classify(kind: rule.kind) != selectedProfileKindFilter {
                    continue
                }
                filtered.append(rule)
            }
            cachedDisplayedProfileRules = filtered
            return
        }

        let signature = activeSummarySignature
        let indexed: [IndexedProfileRule]
        if useFullRules {
            if cachedIndexedFullSignature != signature {
                cachedIndexedFullRules = summary.allRules.map(IndexedProfileRule.init(rule:))
                cachedIndexedFullSignature = signature
            }
            indexed = cachedIndexedFullRules
        } else {
            if cachedIndexedPreviewSignature != signature {
                cachedIndexedPreviewRules = summary.rules.map(IndexedProfileRule.init(rule:))
                cachedIndexedPreviewSignature = signature
            }
            indexed = cachedIndexedPreviewRules
        }

        let query = trimmed.lowercased()
        var matched: [RuleConfigurationSummary] = []
        matched.reserveCapacity(min(indexed.count, 256))
        for entry in indexed {
            guard selectedAction.accepts(entry.rule.target) else { continue }
            if selectedProfileKindFilter != .all, entry.kindFilter != selectedProfileKindFilter {
                continue
            }
            if entry.searchableText.contains(query) {
                matched.append(entry.rule)
            }
        }
        cachedDisplayedProfileRules = matched
    }
}

private struct RuleKindFilterStrip: View {
    @Binding var selection: RuleKindFilter
    let accessibilityIdentifierPrefix: String

    var body: some View {
        AetherFlowLayout(spacing: AetherVisual.s1) {
            ForEach(RuleKindFilter.allCases) { kind in
                let isSelected = selection == kind
                Button {
                    selection = kind
                } label: {
                    Text(kind.title)
                        .font(.caption.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(
                            isSelected
                                ? AnyShapeStyle(Color.primary)
                                : AnyShapeStyle(AetherVisual.secondaryText)
                        )
                        .padding(.horizontal, AetherVisual.pillHorizontalPadding)
                        .padding(.vertical, AetherVisual.pillVerticalPadding)
                        .background(
                            isSelected ? AetherVisual.instrumentChipSelected : AetherVisual.instrumentChipTrack,
                            in: Capsule()
                        )
                        .overlay {
                            if isSelected {
                                Capsule()
                                    .strokeBorder(AetherVisual.instrumentChipSelectedStroke, lineWidth: 0.5)
                            }
                        }
                }
                .buttonStyle(.aetherPressable)
                .accessibilityIdentifier("\(accessibilityIdentifierPrefix)-\(kind.rawValue)")
            }
        }
    }
}

private struct CustomRuleDropDelegate: DropDelegate {
    let targetRuleID: UUID
    let reduceMotion: Bool
    @Binding var draggingRuleID: UUID?
    let currentRules: () -> [CustomRule]
    let onReorder: ([CustomRule]) -> Void

    func dropEntered(info: DropInfo) {
        guard let draggedID = draggingRuleID, draggedID != targetRuleID else { return }
        var rules = currentRules()
        guard let fromIndex = rules.firstIndex(where: { $0.id == draggedID }),
              let toIndex = rules.firstIndex(where: { $0.id == targetRuleID }),
              fromIndex != toIndex else {
            return
        }
        withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
            rules.move(
                fromOffsets: IndexSet(integer: fromIndex),
                toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex
            )
            onReorder(rules)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingRuleID = nil
        return true
    }
}

private struct RouteTesterCard: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let summary: ProfileConfigurationSummary?
    let externalRequest: RouteTestRequest?
    let effectiveGeoSiteData: () -> Data?
    let onLocateRule: (Int) -> Void

    @State private var testQuery: String = ""
    @State private var portInput: String = "443"
    @State private var selectedNetwork: RouteTraceNetwork = .tcp
    @State private var ipOverrideInput: String = ""
    @State private var processPathInput: String = ""
    @State private var traceResult: RouteTraceResult? = nil
    @State private var validationError: String? = nil
    @State private var hasAttemptedMatch: Bool = false
    @State private var isSimulating: Bool = false
    @State private var simulationTask: Task<Void, Never>? = nil
    @State private var lastConsumedRequestID: UUID? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            HStack(spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s2) {
                    Image(systemName: "globe")
                        .foregroundStyle(AetherVisual.secondaryText)
                        .accessibilityHidden(true)
                    PageEntryField(
                        AppLocalization.string("Enter a website or IP to see which route it takes"),
                        text: $testQuery, bordered: false
                    )
                    .textFieldStyle(.plain)
                    .font(.body)
                    .onSubmit { performMatch() }
                    .accessibilityIdentifier("rule-test-field")
                    if !testQuery.isEmpty {
                        Button {
                            clearTester()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(AetherVisual.secondaryText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AppLocalization.string("Clear"))
                    }
                }
                .padding(.horizontal, AetherVisual.s3 + AetherVisual.sMicro)
                .frame(minHeight: AetherVisual.tableRowHeight)
                .background(AetherVisual.neutralFill, in: Capsule())

                PageEntryField(
                    AppLocalization.string("Port"),
                    text: $portInput
                )
                .textFieldStyle(.roundedBorder)
                .font(.callout.monospacedDigit())
                .frame(width: 72)
                .onSubmit { performMatch() }
                .accessibilityIdentifier("rule-test-port-field")

                PageSegmentPicker(
                    selection: $selectedNetwork,
                    options: [
                        .init(value: .tcp, title: "TCP"),
                        .init(value: .udp, title: "UDP"),
                    ],
                    accessibilityLabel: AppLocalization.string("Protocol"),
                    accessibilityIdentifier: "rule-test-network-picker",
                    fillsWidth: false
                )
                .fixedSize()

                Button {
                    performMatch()
                } label: {
                    AetherProgressButtonLabel(
                        AppLocalization.string("Test"),
                        isWorking: isSimulating
                    )
                }
                .aetherButton(prominent: true)
                .controlSize(.large)
                .disabled(
                    isSimulating
                        || (testQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            && ipOverrideInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                )
                .accessibilityIdentifier("rule-test-button")
            }

            HStack(spacing: AetherVisual.s2) {
                PageEntryField(
                    AppLocalization.string("Optional IP override (for IP-ASN / IP-CIDR)"),
                    text: $ipOverrideInput
                )
                .textFieldStyle(.roundedBorder)
                .font(.caption.monospaced())
                .onSubmit { performMatch() }
                .accessibilityIdentifier("rule-test-ip-field")

                PageEntryField(
                    AppLocalization.string("Optional process path (e.g. /usr/bin/curl)"),
                    text: $processPathInput
                )
                .textFieldStyle(.roundedBorder)
                .font(.caption.monospaced())
                .onSubmit { performMatch() }
                .accessibilityIdentifier("rule-test-process-field")

                if traceResult != nil
                    || !testQuery.isEmpty
                    || !ipOverrideInput.isEmpty
                    || !processPathInput.isEmpty
                    || portInput != "443" {
                    Button(AppLocalization.string("Clear")) {
                        clearTester()
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .disabled(isSimulating)
                    .accessibilityIdentifier("rule-test-clear-button")
                }
            }

            if let validationError {
                AetherInlineMessage(text: validationError, kind: .failure, isCompact: true)
                    .accessibilityIdentifier("rule-test-explanation")
            }

            if let result = traceResult {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    AetherFlowLayout(spacing: AetherVisual.s2) {
                        Text(
                            result.source == .liveProvider
                                ? AppLocalization.string("Live Engine")
                                : AppLocalization.string("Static Fallback")
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(
                            result.source == .liveProvider
                                ? AnyShapeStyle(AetherReadableTint(color: .green))
                                : AnyShapeStyle(AetherVisual.secondaryText)
                        )
                        .padding(.horizontal, AetherVisual.pillHorizontalPadding)
                        .padding(.vertical, AetherVisual.pillVerticalPadding)
                        .background(
                            result.source == .liveProvider
                                ? AetherVisual.tintFill(.green)
                                : AetherVisual.neutralFill,
                            in: Capsule()
                        )

                        if let order = result.matchedRuleOrder {
                            Text(AppLocalization.format("Matched Rule #%lld", Int64(order)))
                                .font(.callout.weight(.semibold))
                        }

                        RuleKindTag(kind: result.matchedRuleKind)

                        if let criteria = result.matchedRuleCriteria, !criteria.isEmpty {
                            Text(verbatim: criteria)
                                .font(.callout.monospaced())
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Image(systemName: "arrow.right")
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .accessibilityHidden(true)

                        RuleTargetLabel(target: result.targetOutbound)

                        if let matchedOrder = result.matchedRuleOrder,
                           let summaryMatch = summary?.allRules.first(where: { $0.order == matchedOrder && !$0.isCustom })
                            ?? summary?.allRules.first(where: { $0.order == matchedOrder }) {
                            Button {
                                onLocateRule(summaryMatch.id)
                            } label: {
                                Label(AppLocalization.string("Locate"), systemImage: "scope")
                            }
                            .aetherButton()
                            .controlSize(.small)
                        }
                    }

                    if !result.outboundChain.isEmpty {
                        HStack(spacing: AetherVisual.s1) {
                            Text(AppLocalization.string("Outbound:"))
                                .font(.caption)
                                .foregroundStyle(AetherVisual.secondaryText)
                            Text(verbatim: result.outboundChain.map(localizedPolicyOrOutbound).joined(separator: " → "))
                                .font(.callout.weight(.medium))
                                .textSelection(.enabled)
                        }
                    }

                    if result.resolvedHostAlias != nil || !result.dnsAddresses.isEmpty || result.isFakeIP || result.dnsLatencyMilliseconds != nil {
                        AetherFlowLayout(spacing: AetherVisual.s2) {
                            if let alias = result.resolvedHostAlias {
                                Text(AppLocalization.format("Hosts: %@", alias))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(AetherVisual.secondaryText)
                            }
                            ForEach(result.dnsAddresses, id: \.self) { address in
                                Text(verbatim: address)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(AetherVisual.secondaryText)
                                    .padding(.horizontal, AetherVisual.s1)
                                    .padding(.vertical, AetherVisual.sMicro)
                                    .background(AetherVisual.neutralFill, in: Capsule())
                                    .textSelection(.enabled)
                            }
                            if result.isFakeIP {
                                Text(AppLocalization.string("Fake-IP"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AetherReadableTint(color: .accentColor))
                            }
                            if let ms = result.dnsLatencyMilliseconds {
                                Text(AppLocalization.format("DNS %lld ms", Int64(ms)))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AetherVisual.secondaryText)
                            }
                        }
                    }
                }
                .padding(AetherVisual.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    AetherVisual.cardFill,
                    in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                        .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                )
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("rule-test-result")
                .transition(AetherVisual.insertion)
            } else if !hasAttemptedMatch || testQuery.isEmpty {
                AetherFlowLayout(spacing: AetherVisual.s1) {
                    Text(AppLocalization.string("Try:"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                    ForEach(["google.com", "apple.com", "github.com", "bilibili.com"], id: \.self) { domain in
                        Button(domain) {
                            testQuery = domain
                            performMatch()
                        }
                        .buttonStyle(.aetherPressable)
                        .font(.caption)
                        .padding(.horizontal, AetherVisual.s2)
                        .padding(.vertical, AetherVisual.sMicro)
                        .background(AetherVisual.neutralFill, in: Capsule())
                        // A bare domain read as an unclear label; say the action.
                        .accessibilityLabel(AppLocalization.format("Test %@", domain))
                        .accessibilityIdentifier("rule-quick-test-\(domain)")
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(AetherVisual.cardPadding)
        .aetherPanel()
        .id("route-tester-card")
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: traceResult)
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: hasAttemptedMatch)
        .onChange(of: testQuery) { _, _ in
            traceResult = nil
            hasAttemptedMatch = false
            validationError = nil
        }
        .onChange(of: summary?.ruleCount ?? 0) { _, _ in
            traceResult = nil
            hasAttemptedMatch = false
            validationError = nil
        }
        .onDisappear {
            simulationTask?.cancel()
            simulationTask = nil
            isSimulating = false
        }
        .onAppear { consumeExternalRequest() }
        .onChange(of: externalRequest) { _, _ in consumeExternalRequest() }
    }

    private func clearTester() {
        simulationTask?.cancel()
        simulationTask = nil
        isSimulating = false
        testQuery = ""
        portInput = "443"
        selectedNetwork = .tcp
        ipOverrideInput = ""
        processPathInput = ""
        traceResult = nil
        validationError = nil
        hasAttemptedMatch = false
    }

    private func consumeExternalRequest() {
        guard let request = externalRequest, request.id != lastConsumedRequestID else { return }
        lastConsumedRequestID = request.id
        let (parsedHost, parsedPort) = Self.splitHostAndPort(request.query)
        testQuery = parsedHost
        if let port = request.port ?? parsedPort {
            portInput = String(port)
        }
        if let network = request.network {
            selectedNetwork = network
        }
        if let processPath = request.processPath {
            processPathInput = processPath
        }
        performMatch()
    }

    private func localizedPolicyOrOutbound(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "DIRECT": AppLocalization.string("Direct")
        case "REJECT", "REJECT-DROP": AppLocalization.string("Reject")
        default: raw
        }
    }

    private static func isValidIPAddress(_ raw: String) -> Bool {
        var v4 = in_addr()
        var v6 = in6_addr()
        return raw.withCString { cstr in
            inet_pton(AF_INET, cstr, &v4) == 1 || inet_pton(AF_INET6, cstr, &v6) == 1
        }
    }

    private static func splitHostAndPort(_ raw: String) -> (host: String, port: Int?) {
        let normalized = normalizedQuery(raw)
        guard !normalized.isEmpty else { return ("", nil) }
        if !normalized.contains("://"),
           normalized.filter({ $0 == ":" }).count == 1,
           let colonIdx = normalized.lastIndex(of: ":") {
            let portText = String(normalized[normalized.index(after: colonIdx)...])
            if let port = Int(portText), (1...65_535).contains(port) {
                return (String(normalized[..<colonIdx]), port)
            }
        }
        return (normalized, nil)
    }

    private func performMatch() {
        let (parsedHost, embeddedPort) = Self.splitHostAndPort(testQuery)
        let ip = ipOverrideInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !parsedHost.isEmpty || !ip.isEmpty else { return }

        let trimmedPort = portInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let port: Int
        if let embeddedPort, trimmedPort.isEmpty || trimmedPort == "443" {
            port = embeddedPort
            portInput = String(embeddedPort)
        } else if trimmedPort.isEmpty {
            port = 443
        } else if let parsedPort = Int(trimmedPort), (1...65_535).contains(parsedPort) {
            port = parsedPort
        } else {
            validationError = AppLocalization.string("Enter a valid port between 1 and 65535.")
            traceResult = nil
            return
        }

        if !ip.isEmpty, !Self.isValidIPAddress(ip) {
            validationError = AppLocalization.string("Enter a valid IPv4 or IPv6 address.")
            traceResult = nil
            return
        }

        let effectiveHost = parsedHost.isEmpty ? ip : parsedHost
        if !parsedHost.isEmpty,
           DNSLookupInspector.normalizeHost(effectiveHost) == nil,
           !Self.isValidIPAddress(effectiveHost) {
            validationError = AppLocalization.string("Enter a valid domain, IP address, or URL.")
            traceResult = nil
            return
        }

        validationError = nil
        hasAttemptedMatch = true
        let processPath = processPathInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = RouteTraceRequest(
            host: effectiveHost,
            ip: ip.isEmpty ? nil : ip,
            port: port,
            network: selectedNetwork,
            processPath: processPath.isEmpty ? nil : processPath
        )

        simulationTask?.cancel()
        isSimulating = true
        let targetProfileID = tunnel.activeProfileID
        simulationTask = Task {
            let result = await tunnel.traceRoute(request)
            guard !Task.isCancelled, tunnel.activeProfileID == targetProfileID else {
                isSimulating = false
                return
            }
            traceResult = result
            isSimulating = false
        }
    }

    static func normalizedQuery(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("["), let closeIdx = trimmed.firstIndex(of: "]") {
            let inner = String(trimmed[trimmed.index(after: trimmed.startIndex)..<closeIdx])
            let after = trimmed[trimmed.index(after: closeIdx)...]
            if after.isEmpty || after.hasPrefix(":") {
                trimmed = inner + (after.isEmpty ? "" : String(after))
            }
        }
        return trimmed
    }

    static func evaluateMatch(
        query: String,
        rules: [RuleConfigurationSummary],
        totalRuleCount: Int,
        customHosts: [String: String],
        geoSiteData: Data?
    ) -> RouteMatchAssessment {
        let normalized = normalizedQuery(query)
        var assessment = RouteMatchEngine.assess(
            destination: normalized,
            against: rules,
            totalRuleCount: totalRuleCount,
            geoSiteData: geoSiteData
        )
        if !customHosts.isEmpty {
            let trimmedQuery = normalized.lowercased()
            let resolvedHost = ProfileHostsInspector.resolveAlias(trimmedQuery, in: customHosts)
            if resolvedHost != trimmedQuery {
                let aliasAssessment = RouteMatchEngine.assess(
                    destination: resolvedHost,
                    against: rules,
                    totalRuleCount: totalRuleCount,
                    geoSiteData: geoSiteData
                )
                if case let .matched(aliasMatch) = aliasAssessment {
                    switch assessment {
                    case let .matched(directMatch) where aliasMatch.order < directMatch.order:
                        assessment = aliasAssessment
                    case .indeterminate, .noMatch:
                        assessment = aliasAssessment
                    default:
                        break
                    }
                }
            }
        }
        return assessment
    }
}

/// A rule's kind as a small monospaced tag.
struct RuleKindTag: View {
    let kind: String

    var body: some View {
        Text(verbatim: kind.uppercased())
            .font(.caption2.monospaced().weight(.semibold))
            .foregroundStyle(AetherVisual.strongSecondaryText)
            .padding(.horizontal, AetherVisual.sCompact)
            .padding(.vertical, AetherVisual.sMicro)
            .background(AetherVisual.neutralFill, in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
            .fixedSize()
    }
}

/// Marks a rule the person wrote, in the rule list and in the custom rule
/// editor alike. Teal names the source; it does not carry state.
private struct CustomRuleBadge: View {
    var body: some View {
        Text(AppLocalization.string("Custom"))
            .textCase(.uppercase)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(AetherReadableTint(color: .teal))
            .padding(.horizontal, AetherVisual.s1)
            .padding(.vertical, AetherVisual.sMicro)
            .background(AetherVisual.tintFill(.teal), in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
            .fixedSize()
    }
}

/// Where a rule sends traffic, coloured by kind of target: direct green,
/// reject red, a proxy or group indigo.
struct RuleTargetLabel: View {
    let target: String

    var body: some View {
        Label {
            Text(title)
                .lineLimit(1)
                .truncationMode(.middle)
        } icon: {
            Image(systemName: symbol)
        }
        .font(.callout.weight(.semibold))
        .foregroundStyle(AetherReadableTint(color: tint))
        .help(target)
    }

    private var upper: String { target.uppercased() }

    private var title: String {
        switch upper {
        case "DIRECT": AppLocalization.string("Direct")
        case "REJECT", "REJECT-DROP": AppLocalization.string("Reject")
        default: target
        }
    }

    private var symbol: String {
        switch upper {
        case "DIRECT": "arrow.right"
        case "REJECT", "REJECT-DROP": "hand.raised.fill"
        default: "arrow.triangle.branch"
        }
    }

    private var tint: Color {
        switch upper {
        case "DIRECT": .green
        case "REJECT", "REJECT-DROP": .red
        default: .indigo
        }
    }
}

private struct RuleHitCountBadge: View {
    @ObservedObject private var store = RuleHitCountStore.shared
    let normalizedKey: String

    init(rule: RuleConfigurationSummary) {
        self.normalizedKey = RuleHitCountStore.normalizedKey(kind: rule.kind, criteria: rule.criteria)
    }

    var body: some View {
        RuleHitCountBadgeLabel(stat: store.stat(normalizedKey: normalizedKey))
            .equatable()
    }
}

private struct RuleHitCountBadgeLabel: View, Equatable {
    let stat: RuleHitStat?

    var body: some View {
        if let stat, stat.hitCount > 0 {
            Text(verbatim: "\(stat.hitCount)")
                .font(.caption2.monospacedDigit().weight(.medium))
                .foregroundStyle(AetherReadableTint(color: .purple))
                .padding(.horizontal, AetherVisual.sCompact)
                .padding(.vertical, AetherVisual.sMicro)
                .background(AetherVisual.tintFill(.purple), in: Capsule())
                .help(
                    AppLocalization.format(
                        "Hits: %lld · Last hit: %@",
                        Int64(stat.hitCount),
                        stat.lastHitAt.formatted(date: .omitted, time: .shortened)
                    )
                )
        }
    }
}

private struct RuleRow: View {
    let rule: RuleConfigurationSummary
    let isHighlighted: Bool
    var overrideTargets: [CustomRuleTarget] = []
    var existingOverrideTarget: CustomRuleTarget? = nil
    let onTest: (String) -> Void
    var onOverride: ((CustomRuleTarget) -> Void)? = nil

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: AetherVisual.s3) {
            Text(verbatim: "\(rule.order)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(AetherVisual.secondaryText)
                .frame(minWidth: 42, alignment: .trailing)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            if rule.isCustom {
                CustomRuleBadge()
            }

            RuleKindTag(kind: rule.kind)
                .frame(minWidth: 110, alignment: .leading)

            if let criteria = rule.criteria {
                Text(criteria)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(criteria)
            } else {
                Text(AppLocalization.string("Any remaining traffic (Fallback)"))
                    .font(.callout)
                    .foregroundStyle(.primary)
            }

            Spacer(minLength: AetherVisual.s3)

            // Reserve the copy-button slot so hovering across rows never shifts criteria/target horizontally.
            AetherCopyButton(title: Text(AppLocalization.string("Copy Criteria"))) {
                copyText(rule.criteria ?? rule.kind)
            }
            .labelStyle(.iconOnly)
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
            .frame(width: AetherVisual.iconButtonSize, height: AetherVisual.iconButtonSize)
            .buttonStyle(.aetherPressable)
            .help(AppLocalization.string("Copy Criteria"))
            .opacity(isHovered ? 1 : 0.35)

            RuleHitCountBadge(rule: rule)

            RuleTargetLabel(target: rule.target)
                .frame(maxWidth: 190, alignment: .trailing)
        }
        .padding(.horizontal, AetherVisual.s4)
        .frame(minHeight: AetherVisual.listRowHeight)
        .background(
            isHighlighted
                ? AetherVisual.selectionFill
                : (isHovered ? AetherVisual.hoverFill : Color.clear)
        )
        .onHover { hovering in
            withAnimation(AetherVisual.animation(AetherVisual.quickFade)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            if let criteria = rule.criteria {
                Button {
                    copyText(criteria)
                } label: {
                    Label(AppLocalization.string("Copy Criteria"), systemImage: "doc.on.doc")
                }

                Button {
                    onTest(testSample(for: criteria))
                } label: {
                    Label(AppLocalization.string("Test This Destination"), systemImage: "bolt.badge.clock")
                }
            }

            Button {
                copyText(fullRuleLine)
            } label: {
                Label(AppLocalization.string("Copy Full Rule"), systemImage: "list.clipboard")
            }

            Button {
                copyText(rule.target)
            } label: {
                Label(AppLocalization.string("Copy Target Name"), systemImage: "arrow.right.circle")
            }

            if !overrideTargets.isEmpty, onOverride != nil {
                Divider()
                Menu {
                    Picker(
                        AppLocalization.string("Override with Custom Rule"),
                        selection: Binding<CustomRuleTarget?>(
                            get: { existingOverrideTarget },
                            set: { target in
                                guard let target else { return }
                                onOverride?(target)
                            }
                        )
                    ) {
                        ForEach(overrideTargets, id: \.rawString) { target in
                            Text(overrideTargetTitle(target))
                                .tag(Optional(target))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: {
                    Label(AppLocalization.string("Override with Custom Rule"), systemImage: "arrow.triangle.branch")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: AppLocalization.string("Copy Criteria")) {
            copyText(rule.criteria ?? rule.kind)
        }
        .accessibilityAction(named: AppLocalization.string("Copy Full Rule")) {
            copyText(fullRuleLine)
        }
        .accessibilityAction(named: AppLocalization.string("Copy Target Name")) {
            copyText(rule.target)
        }
        .accessibilityAction(named: AppLocalization.string("Test This Destination")) {
            if let criteria = rule.criteria {
                onTest(testSample(for: criteria))
            }
        }
        .accessibilityAction(named: AppLocalization.string("Override with Custom Rule")) {
            guard let onOverride, !overrideTargets.isEmpty else { return }
            let preferred = overrideTargets.first { $0 != existingOverrideTarget } ?? overrideTargets[0]
            onOverride(preferred)
        }
    }

    private var fullRuleLine: String {
        let noResolveSuffix = rule.noResolve ? ",no-resolve" : ""
        return "\(rule.kind),\(rule.criteria.map { $0 + "," } ?? "")\(rule.target)\(noResolveSuffix)"
    }

    private func testSample(for criteria: String) -> String {
        var sample = criteria.trimmingCharacters(in: .whitespacesAndNewlines)
        if sample.hasPrefix("+.") {
            sample = "sub." + String(sample.dropFirst(2))
        } else if sample.hasPrefix("*.") {
            sample = "sub." + String(sample.dropFirst(2))
        } else if sample.hasPrefix(".") {
            sample = "sub" + sample
        }
        if let cidrHost = sample.split(separator: "/").first, sample.contains("/") {
            sample = String(cidrHost)
        }
        return sample
    }

    private func overrideTargetTitle(_ target: CustomRuleTarget) -> String {
        switch target {
        case .direct: AppLocalization.string("Always connect directly")
        case .reject: AppLocalization.string("Always block")
        case let .proxy(group): AppLocalization.format("Always use %@", group)
        }
    }

    @discardableResult
    private func copyText(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}

struct CustomRuleRow: View {
    let rule: CustomRule
    var isBusy: Bool = false
    var canMoveUp: Bool = false
    var canMoveDown: Bool = false
    var isReorderingDisabledByFilter: Bool = false
    var isDragging: Bool = false
    var onMoveUp: (() -> Void)? = nil
    var onMoveDown: (() -> Void)? = nil
    var onMoveToTop: (() -> Void)? = nil
    var onMoveToBottom: (() -> Void)? = nil
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onTest: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: AetherVisual.s2) {
            Image(systemName: "line.3.horizontal")
                .font(.caption)
                .foregroundStyle(
                    isReorderingDisabledByFilter || isBusy
                        ? AetherVisual.tertiaryText
                        : AetherVisual.secondaryText
                )
                .help(
                    isReorderingDisabledByFilter
                        ? AppLocalization.string("Clear search and filters to reorder custom rules.")
                        : AppLocalization.string("Drag to reorder priority")
                )
                .accessibilityHidden(true)

            Toggle(isOn: Binding(
                get: { rule.isEnabled },
                set: { _ in onToggle() }
            )) { EmptyView() }
            .toggleStyle(AetherCompactLiquidSwitchToggleStyle())
            .labelsHidden()
            .disabled(isBusy)
            .accessibilityLabel(AppLocalization.format("Enable rule %@", rule.value))

            // The same neutral tag as the rule list: a rule kind names
            // what is matched, it is not a state, so it carries no colour.
            RuleKindTag(kind: rule.kind.rawValue)
                .opacity(rule.isEnabled ? 1.0 : 0.65)

            VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                HStack(spacing: AetherVisual.s1) {
                    // Middle truncation keeps the registrable end of a long
                    // domain readable, as in the profile rules table.
                    Text(rule.value)
                        .font(.system(.callout, design: .monospaced, weight: .semibold))
                        .foregroundStyle(rule.isEnabled ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(rule.value)

                    if rule.noResolve {
                        Text(verbatim: "no-resolve")
                            .font(.system(.caption2, design: .monospaced, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, AetherVisual.sMicro)
                            .background(AetherVisual.neutralFill, in: Capsule())
                    }
                }

                if let comment = rule.comment, !comment.isEmpty {
                    Text(comment)
                        .font(.caption2)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .lineLimit(1)
                }
            }
            // The value is what the row is about; the target label and the
            // five buttons gave it up first, leaving "signup…" beside a gap.
            // The minimum keeps a fragment visible in the narrowest window.
            .frame(minWidth: 72, alignment: .leading)
            .opacity(rule.isEnabled ? 1.0 : 0.65)
            .layoutPriority(1)

            Spacer(minLength: AetherVisual.s2)

            RuleTargetLabel(target: rule.target.rawString)
                .frame(minWidth: 64, maxWidth: 150, alignment: .trailing)
                .opacity(rule.isEnabled ? 1.0 : 0.65)
                .layoutPriority(1)

            HStack(spacing: AetherVisual.sMicro) {
                if let onMoveUp {
                    Button {
                        onMoveUp()
                    } label: {
                        AetherRowIconLabel(symbol: "chevron.up")
                    }
                    .buttonStyle(.aetherPressable)
                    .disabled(!canMoveUp || isBusy)
                    .help(
                        isReorderingDisabledByFilter
                            ? AppLocalization.string("Clear search and filters to reorder custom rules.")
                            : AppLocalization.string("Move rule up")
                    )
                    .accessibilityLabel(AppLocalization.string("Move rule up"))
                }

                if let onMoveDown {
                    Button {
                        onMoveDown()
                    } label: {
                        AetherRowIconLabel(symbol: "chevron.down")
                    }
                    .buttonStyle(.aetherPressable)
                    .disabled(!canMoveDown || isBusy)
                    .help(
                        isReorderingDisabledByFilter
                            ? AppLocalization.string("Clear search and filters to reorder custom rules.")
                            : AppLocalization.string("Move rule down")
                    )
                    .accessibilityLabel(AppLocalization.string("Move rule down"))
                }

                Button {
                    onTest()
                } label: {
                    AetherRowIconLabel(symbol: "bolt.badge.clock", tint: AetherVisual.dynamicThemeAccent)
                }
                .buttonStyle(.aetherPressable)
                .help(AppLocalization.string("Verify rule"))
                .accessibilityLabel(AppLocalization.string("Verify rule"))

                Button {
                    onEdit()
                } label: {
                    AetherRowIconLabel(symbol: "pencil")
                }
                .buttonStyle(.aetherPressable)
                .disabled(isBusy)
                .help(AppLocalization.string("Edit rule"))
                .accessibilityLabel(AppLocalization.string("Edit rule"))

                Button {
                    onDelete()
                } label: {
                    AetherRowIconLabel(symbol: "trash", tint: .red)
                }
                .buttonStyle(.aetherPressable)
                .disabled(isBusy)
                .help(AppLocalization.string("Delete rule"))
                .accessibilityLabel(AppLocalization.string("Delete rule"))
            }
            .padding(.horizontal, AetherVisual.s1)
            .padding(.vertical, AetherVisual.sMicro)
            .background(AetherVisual.cardFill, in: Capsule())
            .overlay {
                Capsule().strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
            }
        }
        .padding(.horizontal, AetherVisual.sRow)
        .padding(.vertical, AetherVisual.sCompact)
        .background(
            isDragging
                ? AetherVisual.selectionFill
                : (isHovered ? AetherVisual.hoverFill : Color.clear),
            in: RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
        )
        .onHover { hovering in
            withAnimation(AetherVisual.animation(AetherVisual.quickFade)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            if let onMoveToTop, canMoveUp {
                Button {
                    onMoveToTop()
                } label: {
                    Label(AppLocalization.string("Move to Top"), systemImage: "arrow.up.to.line")
                }
                .disabled(isBusy)
            }
            if let onMoveUp, canMoveUp {
                Button {
                    onMoveUp()
                } label: {
                    Label(AppLocalization.string("Move rule up"), systemImage: "arrow.up")
                }
                .disabled(isBusy)
            }
            if let onMoveDown, canMoveDown {
                Button {
                    onMoveDown()
                } label: {
                    Label(AppLocalization.string("Move rule down"), systemImage: "arrow.down")
                }
                .disabled(isBusy)
            }
            if let onMoveToBottom, canMoveDown {
                Button {
                    onMoveToBottom()
                } label: {
                    Label(AppLocalization.string("Move to Bottom"), systemImage: "arrow.down.to.line")
                }
                .disabled(isBusy)
            }
            Button {
                onTest()
            } label: {
                Label(AppLocalization.string("Verify rule"), systemImage: "bolt.badge.clock")
            }
            Button {
                onEdit()
            } label: {
                Label(AppLocalization.string("Edit rule"), systemImage: "pencil")
            }
            .disabled(isBusy)
            Divider()
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label(AppLocalization.string("Delete rule"), systemImage: "trash")
            }
            .disabled(isBusy)
        }
        .accessibilityAction(named: AppLocalization.string("Verify rule")) {
            onTest()
        }
        .accessibilityAction(named: AppLocalization.string("Edit rule")) {
            if !isBusy { onEdit() }
        }
        .accessibilityAction(named: AppLocalization.string("Delete rule")) {
            if !isBusy { onDelete() }
        }
        .accessibilityAction(named: AppLocalization.string("Move rule up")) {
            if canMoveUp, !isBusy { onMoveUp?() }
        }
        .accessibilityAction(named: AppLocalization.string("Move rule down")) {
            if canMoveDown, !isBusy { onMoveDown?() }
        }
        .accessibilityAction(named: AppLocalization.string("Move to Top")) {
            if canMoveUp, !isBusy { onMoveToTop?() }
        }
        .accessibilityAction(named: AppLocalization.string("Move to Bottom")) {
            if canMoveDown, !isBusy { onMoveToBottom?() }
        }
    }
}

struct CustomRuleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var tunnel: TunnelManager

    var initialRule: CustomRule?
    var effectiveGeoSiteData: () -> Data? = { nil }
    var onSave: (CustomRule) async -> Bool

    @State private var requestsCancel = false
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var mode: InputMode = .form
    @State private var rawClashString: String = ""
    @State private var selectedKind: CustomRuleKind = .domainSuffix
    @State private var ruleValue: String = ""
    @State private var selectedTargetKind: TargetKind = .direct
    @State private var customTargetName: String = ""
    @State private var noResolve: Bool = false
    @State private var comment: String = ""

    @State private var testResult: RouteMatchResult? = nil
    @State private var hasTested: Bool = false
    @State private var testExplanation: String = ""

    init(
        initialRule: CustomRule? = nil,
        effectiveGeoSiteData: @escaping () -> Data? = { nil },
        onSave: @escaping (CustomRule) async -> Bool
    ) {
        self.initialRule = initialRule
        self.effectiveGeoSiteData = effectiveGeoSiteData
        self.onSave = onSave
        _rawClashString = State(initialValue: initialRule?.toClashRuleString() ?? "")
        _selectedKind = State(initialValue: initialRule?.kind ?? .domainSuffix)
        _ruleValue = State(initialValue: initialRule?.value ?? "")
        _noResolve = State(initialValue: initialRule?.noResolve ?? false)
        _comment = State(initialValue: initialRule?.comment ?? "")
        if let initial = initialRule {
            switch initial.target {
            case .direct:
                _selectedTargetKind = State(initialValue: .direct)
            case .reject:
                _selectedTargetKind = State(initialValue: .reject)
            case let .proxy(name):
                _selectedTargetKind = State(initialValue: .proxy)
                _customTargetName = State(initialValue: name)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "arrow.triangle.branch",
                title: initialRule == nil
                    ? AppLocalization.string("Add Custom Routing Rule")
                    : AppLocalization.string("Edit Custom Routing Rule"),
                subtitle: AppLocalization.string("Custom rules take top priority in traffic matching."),
                tint: AppSection.rules.tileColor
            )

            // A compact switch between the two ways to write a rule; a
            // full-width bar outweighed the fields it switches (1.5.2).
            HStack {
                Spacer(minLength: 0)
                AetherSegmentedPicker(
                    selection: $mode,
                    options: InputMode.allCases.map { .init(value: $0, title: $0.title) },
                    accessibilityLabel: AppLocalization.string("Input mode"),
                    accessibilityIdentifier: "custom-rule-input-mode"
                )
                .fixedSize()
                .onChange(of: mode) { _, newMode in
                    syncInputModeChange(to: newMode)
                }
                Spacer(minLength: 0)
            }

            editorRowsPanel

            // One quiet line under the fields, once there is something to
            // judge: an empty form is not an error yet.
            if hasEnteredRule {
                validationLine
                    .padding(.horizontal, AetherVisual.sectionHeaderInset)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                batchSummary
                    .padding(.horizontal, AetherVisual.sectionHeaderInset)
            }

            // 规则验证结果 (Dry-run Result)
            if hasTested {
                dryRunResultView
            }

            if saveFailed, let message = tunnel.customRuleMessage {
                AetherInlineMessage(text: message)
            }

            editorFooterButtons
        }
        .padding(AetherVisual.dialogPadding)
        .aetherSheetFrame()
        .onChange(of: selectedKind) { _, _ in
            if !kindSupportsNoResolve {
                noResolve = false
            }
            hasTested = false
            testResult = nil
            testExplanation = ""
        }
        .onChange(of: selectedTargetKind) { _, newTarget in
            if newTarget == .proxy,
               customTargetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let firstGroup = availableProxyGroups.first {
                customTargetName = firstGroup
            }
            hasTested = false
            testResult = nil
            testExplanation = ""
        }
        .aetherAnimation(AetherVisual.gentleSpring, value: mode)
        .aetherAnimation(AetherVisual.gentleSpring, value: selectedTargetKind)
        .aetherAnimation(AetherVisual.gentleSpring, value: selectedKind)
        .aetherAnimation(AetherVisual.quickFade, value: hasEnteredRule)
        .aetherAnimation(AetherVisual.gentleSpring, value: hasTested)
        .disabled(isSaving)
        .modifier(DiscardChangesModifier(isDirty: hasChanges, isSaving: isSaving, requested: $requestsCancel))
    }

    enum InputMode: String, CaseIterable, Identifiable {
        case form
        case raw
        var id: String { rawValue }

        var title: String {
            switch self {
            case .form: AppLocalization.string("Form")
            case .raw: AppLocalization.string("Clash Rule Text")
            }
        }
    }

    enum TargetKind: String, CaseIterable, Identifiable {
        case direct = "DIRECT"
        case reject = "REJECT"
        case proxy = "PROXY"
        var id: String { rawValue }

        var title: String {
            switch self {
            case .direct: AppLocalization.string("Direct (DIRECT)")
            case .reject: AppLocalization.string("Reject (REJECT)")
            case .proxy: AppLocalization.string("Proxy node or group")
            }
        }
    }

    private func syncInputModeChange(to newMode: InputMode) {
        hasTested = false
        testResult = nil
        testExplanation = ""
        switch newMode {
        case .raw:
            let trimmed = ruleValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let rule = CustomRule(
                    id: initialRule?.id ?? UUID(),
                    kind: selectedKind,
                    value: ruleValue,
                    target: currentRuleTarget,
                    noResolve: kindSupportsNoResolve ? noResolve : false,
                    isEnabled: initialRule?.isEnabled ?? true,
                    comment: comment.isEmpty ? nil : comment
                )
                rawClashString = rule.toClashRuleString()
            }
        case .form:
            let rawTrimmed = rawClashString.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTrimmed.contains("\n"),
                  let parsed = try? CustomRule.parse(rawTrimmed) else { return }
            selectedKind = parsed.kind
            ruleValue = parsed.value
            noResolve = parsed.noResolve
            switch parsed.target {
            case .direct:
                selectedTargetKind = .direct
            case .reject:
                selectedTargetKind = .reject
            case let .proxy(group):
                selectedTargetKind = .proxy
                customTargetName = group
            }
        }
    }

    private var availableProxyGroups: [String] {
        (tunnel.activeProfileSummary?.proxyGroups ?? []).map(\.name)
    }

    private var currentRuleTarget: CustomRuleTarget {
        switch selectedTargetKind {
        case .direct: return .direct
        case .reject: return .reject
        case .proxy:
            let trimmed = customTargetName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return .proxy(trimmed)
            }
            return .proxy(availableProxyGroups.first ?? "")
        }
    }

    private var kindSupportsNoResolve: Bool {
        selectedKind == .ipCIDR
            || selectedKind == .ipCIDR6
            || selectedKind == .geoIP
            || selectedKind == .ipASN
    }

    private var resolvedGeoSiteData: Data? {
        if let provided = effectiveGeoSiteData() {
            return provided
        }
        return tunnel.slicedGeoSiteData(for: nil)
    }

    private var effectiveGeoSiteIndex: GeoSiteCategoryIndex? {
        if let data = resolvedGeoSiteData, let parsed = try? GeoSiteCategoryIndex(data: data) {
            return parsed
        }
        return tunnel.bundledGeoSiteCategories
    }

    private var validationResult: RuleValidationResult {
        if mode == .raw {
            do {
                if let report = batchReport {
                    // Valid as soon as one line imports; skipped lines are
                    // listed by `batchSummary`, not treated as a failure.
                    guard let first = report.rules.first else {
                        let reason = report.skipped.first.map {
                            tunnel.localizedCustomRuleValidationReason($0.reason)
                        } ?? tunnel.localizedCustomRuleError(CustomRuleParseError.emptyValue)
                        return .invalid(reason: reason)
                    }
                    return checkingGeoSiteCategory(localizedValidation(for: first), of: first)
                }
                let parsed = try CustomRule.parse(rawClashString)
                return checkingGeoSiteCategory(localizedValidation(for: parsed), of: parsed)
            } catch {
                return .invalid(reason: tunnel.localizedCustomRuleError(error))
            }
        } else {
            if selectedTargetKind == .proxy,
               customTargetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return .invalid(reason: AppLocalization.string("Enter or choose a proxy group name."))
            }
            let candidate = CustomRule(kind: selectedKind, value: ruleValue, target: currentRuleTarget)
            return checkingGeoSiteCategory(localizedValidation(for: candidate), of: candidate)
        }
    }

    private func localizedValidation(for rule: CustomRule) -> RuleValidationResult {
        if let issue = CustomRuleValidator.validateIssue(rule) {
            return .invalid(reason: tunnel.localizedCustomRuleValidationIssue(issue))
        }
        return .valid
    }

    /// A GEOSITE category missing from the routing database makes the core
    /// refuse every rule, so a typo is caught here rather than at connect.
    private func checkingGeoSiteCategory(
        _ result: RuleValidationResult,
        of rule: CustomRule
    ) -> RuleValidationResult {
        guard result.isValid, rule.kind == .geoSite,
              let index = effectiveGeoSiteIndex,
              !index.contains(ruleValue: rule.value) else { return result }
        return .invalid(reason: AppLocalization.format(
            "GEOSITE category %@ is not in the routing database. Check the spelling, for example cn, apple or openai.",
            GeoSiteCategoryIndex.categoryCode(of: rule.value)
        ))
    }

    /// The pasted text read line by line; nil unless adding in raw mode.
    private var batchReport: CustomRuleBatchReport? {
        guard mode == .raw, initialRule == nil else { return nil }
        // One unknown GEOSITE category would stop the core from loading any
        // rule; skip it with the other unsupported lines.
        return CustomRule.parseBatchReport(
            rawClashString,
            defaultTarget: currentRuleTarget,
            rejection: { rule in
                guard case let .invalid(reason) = checkingGeoSiteCategory(.valid, of: rule) else {
                    return nil
                }
                return reason
            }
        )
    }

    private var candidateBatchRules: [CustomRule]? {
        guard let parsed = batchReport?.rules, !parsed.isEmpty else {
            return nil
        }
        let fallbackComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fallbackComment.isEmpty else { return parsed }
        return parsed.map { rule in
            var copy = rule
            if copy.comment == nil || copy.comment?.isEmpty == true {
                copy.comment = fallbackComment
            }
            return copy
        }
    }

    private var candidateRule: CustomRule? {
        let preservedEnabled = initialRule?.isEnabled ?? true
        if mode == .raw {
            if initialRule == nil {
                return candidateBatchRules?.first
            }
            guard let parsed = try? CustomRule.parse(
                rawClashString,
                id: initialRule?.id ?? UUID(),
                comment: comment.isEmpty ? nil : comment
            ) else {
                return nil
            }
            return CustomRule(
                id: parsed.id,
                kind: parsed.kind,
                value: parsed.value,
                target: parsed.target,
                noResolve: parsed.noResolve,
                isEnabled: preservedEnabled,
                comment: parsed.comment
            )
        } else {
            guard validationResult.isValid else { return nil }
            return CustomRule(
                id: initialRule?.id ?? UUID(),
                kind: selectedKind,
                value: ruleValue,
                target: currentRuleTarget,
                noResolve: kindSupportsNoResolve ? noResolve : false,
                isEnabled: preservedEnabled,
                comment: comment.isEmpty ? nil : comment
            )
        }
    }

    private var editorRowsPanel: some View {
        // Grouped rows as in Settings: the name leading, the control
        // trailing, every row on one grid.
        VStack(spacing: 0) {
            if mode == .form {
                ruleRow(AppLocalization.string("Rule kind")) {
                    Picker(AppLocalization.string("Rule kind"), selection: $selectedKind) {
                        ForEach(CustomRuleKind.editableKinds, id: \.self) { kind in
                            Text(kind.displayName).tag(kind)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                ruleDivider
                ruleRow(AppLocalization.string("Match")) {
                    if selectedKind == .network {
                        AetherSegmentedPicker(
                            selection: Binding(
                                get: {
                                    let upper = ruleValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                                    return upper == "TCP" ? "TCP" : "UDP"
                                },
                                set: { ruleValue = $0 }
                            ),
                            options: [
                                .init(value: "UDP", title: "UDP"),
                                .init(value: "TCP", title: "TCP"),
                            ],
                            accessibilityLabel: AppLocalization.string("Transport protocol"),
                            accessibilityIdentifier: "custom-rule-network-picker"
                        )
                        .fixedSize()
                        .onAppear {
                            let upper = ruleValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                            if upper != "TCP" && upper != "UDP" {
                                ruleValue = "UDP"
                            }
                        }
                    } else {
                        TextField(placeholderForKind(selectedKind), text: $ruleValue)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 280)
                            .accessibilityIdentifier("custom-rule-value-field")
                    }
                }
                if kindSupportsNoResolve {
                    ruleDivider
                    Toggle(AppLocalization.string("Match by IP without DNS lookup (no-resolve)"), isOn: $noResolve)
                        .toggleStyle(AetherRowToggleStyle())
                        .padding(.horizontal, AetherVisual.s4)
                        .frame(minHeight: AetherVisual.compactRowHeight)
                        .transition(.opacity)
                }
                ruleDivider
                ruleRow(AppLocalization.string("Action")) {
                    Picker(AppLocalization.string("Action"), selection: $selectedTargetKind) {
                        ForEach(TargetKind.allCases) { t in
                            Text(t.title).tag(t)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                if selectedTargetKind == .proxy {
                    ruleDivider
                    ruleRow(AppLocalization.string("Node or group")) {
                        HStack(spacing: AetherVisual.s2) {
                            if !availableProxyGroups.isEmpty {
                                Menu {
                                    ForEach(availableProxyGroups, id: \.self) { group in
                                        Button(group) { customTargetName = group }
                                    }
                                } label: {
                                    Image(systemName: "chevron.down.circle")
                                        .foregroundStyle(AetherVisual.secondaryText)
                                }
                                .menuStyle(.button)
                                .menuIndicator(.hidden)
                                .buttonStyle(.aetherLiquidChip)
                                .fixedSize()
                                .help(AppLocalization.string("Choose from profile groups"))
                                .accessibilityLabel(AppLocalization.string("Choose from profile groups"))
                            }
                            TextField(
                                availableProxyGroups.first ?? AppLocalization.string("Node or group name"),
                                text: $customTargetName
                            )
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 260)
                        }
                    }
                    .transition(.opacity)
                }
                ruleDivider
                ruleRow(AppLocalization.string("Note")) {
                    TextField(AppLocalization.string("Optional, e.g. Tailscale node / local service"), text: $comment)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 280)
                }
            } else {
                ruleRow(AppLocalization.string("Rule")) {
                    TextField(
                        AppLocalization.string("e.g. DOMAIN-SUFFIX,example.com,DIRECT or IP-CIDR,100.64.0.0/10,DIRECT,no-resolve"),
                        text: $rawClashString,
                        axis: initialRule == nil ? .vertical : .horizontal
                    )
                    .lineLimit(initialRule == nil ? 1...5 : 1...1)
                    .textFieldStyle(.roundedBorder)
                    .font(.body.monospaced())
                    .frame(maxWidth: 300)
                    .padding(.vertical, AetherVisual.s2)
                    .accessibilityIdentifier("custom-rule-raw-field")
                }
                ruleDivider
                ruleRow(AppLocalization.string("Note")) {
                    TextField(AppLocalization.string("Optional, e.g. Direct private subnet"), text: $comment)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 280)
                }
            }
        }
        .aetherPanel()
    }

    private var dryRunResultView: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            if let res = testResult {
                Label {
                    Text(AppLocalization.format("Simulated match: %@ -> %@", res.matchedRule.kind, res.target))
                        .font(.callout.weight(.semibold))
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AetherReadableTint(color: .green))
                }
            } else if !testExplanation.isEmpty {
                Label {
                    Text(testExplanation)
                        .font(.callout)
                } icon: {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(AetherVisual.secondaryText)
                }
            }
        }
        .padding(.horizontal, AetherVisual.s3)
        .padding(.vertical, AetherVisual.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aetherCallout(tint: testResult == nil ? .gray : .green)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private var editorFooterButtons: some View {
        // Verify is a secondary step and leads; Cancel and Save share
        // the trailing edge, as in every macOS sheet.
        HStack(spacing: AetherVisual.s2) {
            Button {
                verifyRule()
            } label: {
                Label(AppLocalization.string("Verify rule"), systemImage: "checkmark.shield")
            }
            .aetherButton()
            .disabled(!validationResult.isValid || isSaving)
            Spacer()
            Button(AppLocalization.string("Cancel"), role: .cancel) { requestsCancel = true }
                .aetherButton()
                .disabled(isSaving)
                .keyboardShortcut(.cancelAction)
            Button {
                if let batch = candidateBatchRules, batch.count > 1 {
                    isSaving = true
                    saveFailed = false
                    Task {
                        let saved = await tunnel.importCustomRulesBatch(batch)
                        isSaving = false
                        if saved { dismiss() } else { saveFailed = true }
                    }
                } else if let rule = candidateRule {
                    isSaving = true
                    saveFailed = false
                    Task {
                        let saved = await onSave(rule)
                        isSaving = false
                        if saved { dismiss() } else { saveFailed = true }
                    }
                }
            } label: {
                AetherProgressButtonLabel(AppLocalization.string("Save rule"), isWorking: isSaving)
            }
            .aetherButton(prominent: true)
            .keyboardShortcut(.defaultAction)
            .disabled(!validationResult.isValid || isSaving)
        }
        .controlSize(.large)
    }

    private var hasChanges: Bool {
        if let initialRule {
            return rawClashString != initialRule.toClashRuleString()
                || selectedKind != initialRule.kind || ruleValue != initialRule.value
                || currentRuleTarget != initialRule.target || noResolve != initialRule.noResolve
                || comment != (initialRule.comment ?? "")
        }
        return !rawClashString.isEmpty || !ruleValue.isEmpty || !comment.isEmpty
            || !customTargetName.isEmpty || noResolve || selectedKind != .domainSuffix || selectedTargetKind != .direct
    }

    /// Whether there is anything to validate yet.
    private var hasEnteredRule: Bool {
        mode == .raw
            ? !rawClashString.trimmingCharacters(in: .whitespaces).isEmpty
            : !ruleValue.trimmingCharacters(in: .whitespaces).isEmpty
    }

    @ViewBuilder
    private var validationLine: some View {
        switch validationResult {
        case .valid:
            Label {
                Text(AppLocalization.string("Rule syntax is valid and active"))
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(AetherReadableTint(color: .green))
            }
            .font(.callout)
            .foregroundStyle(AetherVisual.secondaryText)
        case let .invalid(reason):
            AetherInlineMessage(text: reason, kind: .warning)
        }
    }

    /// Says what a pasted list will actually import before Save, so lines
    /// this app cannot import are never dropped without a word.
    @ViewBuilder
    private var batchSummary: some View {
        if let report = batchReport, !report.rules.isEmpty,
           !report.skipped.isEmpty || report.wasTruncated {
            VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                Text(AppLocalization.format(
                    "%lld rules will be imported.",
                    Int64(report.rules.count)
                ))
                if !report.skipped.isEmpty {
                    let lines = report.skipped.prefix(8).map { String($0.lineNumber) }
                        .joined(separator: ", ")
                    Text(AppLocalization.format(
                        "%lld unsupported lines will be skipped (line %@).",
                        Int64(report.skipped.count),
                        report.skipped.count > 8 ? lines + ", …" : lines
                    ))
                    .help(report.skipped.prefix(20)
                        .map { "\($0.lineNumber): \($0.line) — \(tunnel.localizedCustomRuleValidationReason($0.reason))" }
                        .joined(separator: "\n"))
                }
                if report.wasTruncated {
                    Text(AppLocalization.format(
                        "Only the first %lld rules are read from one paste.",
                        Int64(CustomRule.maximumBatchRules)
                    ))
                }
            }
            .font(.callout)
            .foregroundStyle(AetherVisual.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("custom-rule-batch-summary")
        }
    }

    private func ruleRow<Control: View>(
        _ title: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: AetherVisual.s3) {
            Text(title)
                .foregroundStyle(.primary)
                .fixedSize()
            Spacer(minLength: AetherVisual.s3)
            control()
        }
        .padding(.horizontal, AetherVisual.s4)
        .frame(minHeight: AetherVisual.compactRowHeight)
    }

    private var ruleDivider: some View {
        Divider().padding(.leading, AetherVisual.s4)
    }

    private func placeholderForKind(_ kind: CustomRuleKind) -> String {
        switch kind {
        case .domainSuffix: AppLocalization.string("e.g. example.com")
        case .domain: AppLocalization.string("e.g. my.server.com")
        case .domainKeyword: AppLocalization.string("e.g. tailscale or internal")
        case .domainWildcard: AppLocalization.string("e.g. *.dev.local or api-?.example.com")
        case .domainRegex: AppLocalization.string("e.g. ^api-\\d{1,3}\\.example\\.com$")
        case .ipCIDR: AppLocalization.string("e.g. 100.64.0.0/10 or 192.168.1.0/24")
        case .ipCIDR6: AppLocalization.string("e.g. fd7a:115c:a1e0::/48")
        case .geoIP: AppLocalization.string("e.g. CN or US")
        case .geoSite: AppLocalization.string("e.g. openai, apple, cn or netflix")
        case .ipASN: AppLocalization.string("e.g. 13335 or AS15169")
        case .dstPort: AppLocalization.string("e.g. 443, 80 or 853")
        case .network: AppLocalization.string("TCP or UDP")
        case .processName: AppLocalization.string("e.g. curl, ssh or node")
        case .processPath: AppLocalization.string("e.g. /usr/bin/curl")
        case .and: AppLocalization.string("e.g. ((NETWORK,UDP),(DST-PORT,443))")
        case .application: ""
        }
    }

    private func verifyRule() {
        hasTested = true
        testResult = nil
        testExplanation = ""
        guard let rule = candidateRule else {
            testExplanation = AppLocalization.string("Rule validation failed")
            return
        }

        let ruleSummary = RuleConfigurationSummary(
            id: -1,
            order: 1,
            kind: rule.kind.rawValue,
            criteria: rule.value,
            target: rule.target.rawString,
            isCustom: true,
            noResolve: rule.noResolve
        )

        let existingRules = tunnel.activeProfileSummary?.allRules ?? []
        let simulatedList = [ruleSummary] + existingRules

        let destination: String
        switch rule.kind {
        case .domain, .domainSuffix:
            destination = rule.value
        case .domainKeyword:
            destination = "service.\(rule.value).com"
        case .domainWildcard:
            let sample = rule.value
                .replacingOccurrences(of: "*.", with: "sub.")
                .replacingOccurrences(of: "*", with: "demo")
                .replacingOccurrences(of: "?", with: "1")
            destination = sample
        case .domainRegex:
            testExplanation = AppLocalization.string("Regex syntax verified; evaluated against each requested hostname at connection time.")
            return
        case .ipCIDR:
            let ipPart = rule.value.split(separator: "/").first.map(String.init) ?? rule.value
            destination = ipPart
        case .ipCIDR6:
            let ipPart = rule.value.split(separator: "/").first.map(String.init) ?? rule.value
            destination = ipPart
        case .geoIP:
            destination = rule.value.lowercased() == "private" ? "192.168.1.1" : "223.5.5.5"
        case .geoSite:
            let code = GeoSiteCategoryIndex.categoryCode(of: rule.value).lowercased()
            let probes = [
                "openai.com",
                "chatgpt.com",
                "google.com",
                "youtube.com",
                "github.com",
                "apple.com",
                "baidu.com",
                "bilibili.com",
                "netflix.com",
                "\(code).com",
            ]
            if let data = resolvedGeoSiteData,
               let matchedDomain = probes.first(where: {
                   GeoSiteCategoryIndex.matches(domain: $0, ruleValue: rule.value, in: data) == true
               }) {
                destination = matchedDomain
            } else {
                destination = "\(code).com"
            }
        case .ipASN:
            testExplanation = AppLocalization.string("ASN rule syntax verified; evaluated at runtime against ASN.mmdb.")
            return
        case .dstPort:
            destination = "example.com:\(rule.value)"
        case .network, .and:
            testExplanation = AppLocalization.string("Transport/composite rule syntax verified; evaluated by the core router on live connections.")
            return
        case .processName, .processPath:
            testExplanation = AppLocalization.string("Process rules match the originating local binary or process name at connection time.")
            return
        case .application:
            // Matched by the connecting app, not a destination.
            testExplanation = AppLocalization.string("Application rules match the app that opens a connection, so they cannot be tested by destination.")
            return
        }

        switch RouteMatchEngine.assess(
            destination: destination,
            against: simulatedList,
            totalRuleCount: simulatedList.count,
            geoSiteData: resolvedGeoSiteData
        ) {
        case let .matched(res):
            testResult = res
        case .indeterminate:
            testExplanation = AppLocalization.string("Rule created; IP/GEO rules are evaluated at runtime by core DNS resolution.")
        case .noMatch:
            testExplanation = AppLocalization.string("No match found for simulated destination; please verify rule.")
        case .invalidDestination:
            testExplanation = AppLocalization.string("Invalid simulated destination address.")
        }
    }
}

private struct CustomRuleProviderRow: View {
    let provider: RuleProviderMetadata
    let isBusy: Bool
    let isRefreshing: Bool
    let onToggle: () -> Void
    let onRefresh: () -> Void
    let onPreview: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: AetherVisual.s3) {
            Toggle(
                AppLocalization.string("Enabled"),
                isOn: Binding(
                    get: { provider.isEnabled },
                    set: { _ in onToggle() }
                )
            )
            .labelsHidden()
            .toggleStyle(AetherCompactLiquidSwitchToggleStyle())
            .disabled(isBusy || isRefreshing)
            .accessibilityLabel(AppLocalization.format("Enable rule set %@", provider.name))

            VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                HStack(spacing: AetherVisual.s2) {
                    Text(provider.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(
                            provider.isEnabled
                                ? AnyShapeStyle(.primary)
                                : AnyShapeStyle(AetherVisual.secondaryText)
                        )
                    RuleKindTag(kind: provider.behavior.rawValue)
                    RuleKindTag(kind: provider.format.rawValue)
                }
                Text(subtitle)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                if let lastError = provider.lastError, !lastError.isEmpty {
                    Text(lastError)
                        .font(.caption2)
                        .foregroundStyle(AetherReadableTint(color: .red))
                        .lineLimit(2)
                }
            }

            Spacer(minLength: AetherVisual.s2)

            RuleTargetLabel(target: provider.defaultTarget)
                .opacity(provider.isEnabled ? 1.0 : 0.65)

            HStack(spacing: AetherVisual.s1) {
                Button(action: onPreview) {
                    Image(systemName: "magnifyingglass")
                }
                .aetherButton()
                .controlSize(.small)
                .help(AppLocalization.string("Preview rules"))
                .accessibilityLabel(AppLocalization.string("Preview rules"))

                Button(action: onRefresh) {
                    if isRefreshing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(isRefreshing || isBusy)
                .help(AppLocalization.string("Update rule set"))
                .accessibilityLabel(AppLocalization.string("Update rule set"))

                Button(action: onEdit) {
                    Image(systemName: "pencil")
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(isBusy)
                .help(AppLocalization.string("Edit"))
                .accessibilityLabel(AppLocalization.string("Edit"))

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(isBusy || isRefreshing)
                .help(AppLocalization.string("Delete"))
                .accessibilityLabel(AppLocalization.string("Delete"))
            }
        }
        .padding(.horizontal, AetherVisual.s3)
        .padding(.vertical, AetherVisual.s2)
        .background(
            AetherVisual.cardFill,
            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        )
        .contextMenu {
            Button(AppLocalization.string("Preview rules"), action: onPreview)
            Button(AppLocalization.string("Update rule set"), action: onRefresh)
                .disabled(isRefreshing || isBusy)
            Button(AppLocalization.string("Edit"), action: onEdit)
                .disabled(isBusy)
            Divider()
            Button(AppLocalization.string("Delete"), role: .destructive, action: onDelete)
                .disabled(isBusy || isRefreshing)
        }
    }

    private var subtitle: String {
        var parts = [
            AppLocalization.format("%lld rules", Int64(provider.ruleCount)),
        ]
        if let updatedAt = provider.lastUpdatedAt {
            parts.append(
                AppLocalization.format(
                    "Updated %@",
                    AppLocalization.date(updatedAt, date: .abbreviated, time: .shortened)
                )
            )
        } else {
            parts.append(AppLocalization.string("Not updated yet"))
        }
        if let host = provider.url.host, !host.isEmpty {
            parts.append(host)
        }
        return parts.joined(separator: " · ")
    }
}

private struct RuleProviderEditorSheet: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.dismiss) private var dismiss

    let initialProvider: RuleProviderMetadata?
    let onSave: (RuleProviderMetadata) async -> Bool
    var onDelete: (() -> Void)? = nil

    @State private var name: String = ""
    @State private var urlString: String = ""
    @State private var behavior: RuleProviderBehavior = .domain
    @State private var format: RuleProviderFormat = .text
    @State private var defaultTarget: String = ""
    @State private var intervalHours: Int = 24
    @State private var isSaving: Bool = false
    @State private var requestsCancel: Bool = false
    @State private var showingDeleteConfirmation: Bool = false
    @State private var errorMessage: String?

    init(
        initialProvider: RuleProviderMetadata?,
        onSave: @escaping (RuleProviderMetadata) async -> Bool,
        onDelete: (() -> Void)? = nil
    ) {
        self.initialProvider = initialProvider
        self.onSave = onSave
        self.onDelete = onDelete
        if let initialProvider {
            _name = State(initialValue: initialProvider.name)
            _urlString = State(initialValue: initialProvider.url.absoluteString)
            _behavior = State(initialValue: initialProvider.behavior)
            _format = State(initialValue: initialProvider.format)
            _defaultTarget = State(initialValue: initialProvider.defaultTarget)
            _intervalHours = State(initialValue: max(1, Int(initialProvider.intervalSeconds / 3_600)))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AetherSheetHeader(
                symbol: "shippingbox.fill",
                title: initialProvider == nil
                    ? AppLocalization.string("Add Rule Set")
                    : AppLocalization.string("Edit Rule Set"),
                subtitle: AppLocalization.string("Subscribe to an HTTPS rule provider list."),
                tint: AppSection.rules.tileColor
            )
            .padding(AetherVisual.dialogPadding)

            Divider()

            formContent

            Divider()

            footerControls
        }
        .aetherSheetFrame()
        .onAppear {
            if defaultTarget.isEmpty {
                defaultTarget = preferredDefaultTarget
            }
        }
        .confirmationDialog(
            AppLocalization.string("Delete this custom rule set?"),
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button(AppLocalization.string("Delete"), role: .destructive) {
                onDelete?()
                dismiss()
            }
            Button(AppLocalization.string("Cancel"), role: .cancel) {}
        } message: {
            if let initialProvider {
                Text(initialProvider.name)
            }
        }
        .modifier(DiscardChangesModifier(isDirty: hasChanges, isSaving: isSaving, requested: $requestsCancel))
    }

    private var formContent: some View {
        Form {
            Section {
                TextField(AppLocalization.string("Name"), text: $name)
                    .accessibilityIdentifier("rule-provider-name-field")
                TextField(AppLocalization.string("HTTPS URL"), text: $urlString)
                    .font(.body.monospaced())
                    .accessibilityIdentifier("rule-provider-url-field")
                Picker(AppLocalization.string("Behavior"), selection: $behavior) {
                    Text(AppLocalization.string("Domain")).tag(RuleProviderBehavior.domain)
                    Text(AppLocalization.string("IP-CIDR")).tag(RuleProviderBehavior.ipcidr)
                    Text(AppLocalization.string("Classical")).tag(RuleProviderBehavior.classical)
                }
                Picker(AppLocalization.string("Format"), selection: $format) {
                    Text(verbatim: "Text").tag(RuleProviderFormat.text)
                    Text(verbatim: "YAML").tag(RuleProviderFormat.yaml)
                    Text(verbatim: "MRS").tag(RuleProviderFormat.mrs)
                }
                Picker(AppLocalization.string("Target"), selection: $defaultTarget) {
                    ForEach(availableTargets, id: \.self) { target in
                        Text(verbatim: target).tag(target)
                    }
                }
                Picker(AppLocalization.string("Update interval"), selection: $intervalHours) {
                    ForEach(intervalHourOptions, id: \.self) { hours in
                        Text(AppLocalization.format("%lld hours", Int64(hours))).tag(hours)
                    }
                }
            }
        }
        .aetherSettingsForm(isSheet: true)
        .frame(
            minHeight: AetherVisual.sheetFormMinHeight,
            idealHeight: AetherVisual.sheetFormIdealHeight,
            maxHeight: AetherVisual.sheetFormMaxHeight
        )
    }

    private var footerControls: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            if let errorMessage {
                AetherInlineMessage(text: errorMessage, kind: .warning)
            }

            HStack(spacing: AetherVisual.s2) {
                if initialProvider != nil, onDelete != nil {
                    Button(AppLocalization.string("Delete"), role: .destructive) {
                        showingDeleteConfirmation = true
                    }
                    .aetherButton()
                    .controlSize(.large)
                    .disabled(isSaving)
                }
                Spacer()
                Button(AppLocalization.string("Cancel"), role: .cancel) {
                    requestsCancel = true
                }
                .aetherButton()
                .controlSize(.large)
                .disabled(isSaving)
                .keyboardShortcut(.cancelAction)

                Button {
                    save()
                } label: {
                    AetherProgressButtonLabel(AppLocalization.string("Save"), isWorking: isSaving)
                }
                .aetherButton(prominent: true)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid || isSaving)
                .accessibilityIdentifier("save-rule-provider-button")
            }
        }
        .padding(AetherVisual.dialogPadding)
    }

    private var preferredDefaultTarget: String {
        tunnel.activeProfileSummary?.proxyGroups.first?.name ?? "DIRECT"
    }

    private var intervalHourOptions: [Int] {
        var options = [6, 12, 24, 72]
        if !options.contains(intervalHours) {
            options.append(intervalHours)
            options.sort()
        }
        return options
    }

    private var hasChanges: Bool {
        if let initialProvider {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
            let initialHours = max(1, Int(initialProvider.intervalSeconds / 3_600))
            return trimmedName != initialProvider.name
                || trimmedURL != initialProvider.url.absoluteString
                || behavior != initialProvider.behavior
                || format != initialProvider.format
                || defaultTarget != initialProvider.defaultTarget
                || intervalHours != initialHours
        }
        return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || behavior != .domain
            || format != .text
            || (!defaultTarget.isEmpty && defaultTarget != preferredDefaultTarget)
            || intervalHours != 24
    }

    private var availableTargets: [String] {
        let groups = (tunnel.activeProfileSummary?.proxyGroups ?? []).map(\.name)
        var list: [String] = []
        for group in groups where !list.contains(group) {
            list.append(group)
        }
        for fallback in ["DIRECT", "REJECT"] where !list.contains(fallback) {
            list.append(fallback)
        }
        if !defaultTarget.isEmpty, !list.contains(defaultTarget) {
            list.append(defaultTarget)
        }
        return list
    }

    private var isValid: Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty,
              !defaultTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let url = URL(string: trimmedURL),
              url.scheme?.lowercased() == "https",
              url.host != nil
        else { return false }
        return true
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if tunnel.customRuleProviders.contains(where: {
            $0.id != initialProvider?.id && $0.name.caseInsensitiveCompare(trimmedName) == .orderedSame
        }) {
            errorMessage = AppLocalization.string("A rule set with this name already exists.")
            return
        }
        guard let url = URL(string: trimmedURL), url.scheme?.lowercased() == "https" else {
            errorMessage = tunnel.localizedRuleProviderError(RuleProviderError.insecureScheme)
            return
        }
        isSaving = true
        errorMessage = nil
        let clampedHours = max(1, intervalHours)
        let (rawIntervalSeconds, overflow) = clampedHours.multipliedReportingOverflow(by: 3_600)
        let safeIntervalSeconds: UInt32 = overflow
            ? UInt32.max
            : RuleProviderEngine.sanitizedIntervalSeconds(rawIntervalSeconds)
        let provider = RuleProviderMetadata(
            id: initialProvider?.id ?? UUID(),
            name: trimmedName,
            url: url,
            behavior: behavior,
            format: format,
            defaultTarget: defaultTarget,
            isEnabled: initialProvider?.isEnabled ?? true,
            intervalSeconds: safeIntervalSeconds,
            lastUpdatedAt: initialProvider?.lastUpdatedAt,
            ruleCount: initialProvider?.ruleCount ?? 0,
            etag: initialProvider?.etag,
            sha256: initialProvider?.sha256
        )
        Task {
            let ok = await onSave(provider)
            isSaving = false
            if ok {
                dismiss()
            } else {
                errorMessage = tunnel.ruleProviderMessage
            }
        }
    }
}

private struct RuleProviderPreviewSheet: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.dismiss) private var dismiss
    let provider: RuleProviderMetadata
    let onTestSample: (String) -> Void

    @State private var query: String = ""
    @State private var allItems: [RemoteRuleItem] = []
    @State private var items: [RemoteRuleItem] = []
    @State private var isLoading: Bool = false
    @State private var loadError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            AetherSheetHeader(
                symbol: "list.bullet.rectangle",
                title: provider.name,
                subtitle: AppLocalization.format(
                    "%lld cached rules · showing up to 200 matches",
                    Int64(provider.ruleCount)
                ),
                tint: AppSection.rules.tileColor
            )

            AetherSearchField(
                text: $query,
                prompt: AppLocalization.string("Search rules in this set"),
                accessibilityIdentifier: "rule-provider-preview-search"
            )
            .onSubmit {}

            if let loadError {
                AetherInlineMessage(text: loadError, kind: .failure)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(AetherVisual.s4)
                    .aetherPanel()
            } else if provider.format == .mrs {
                ContentUnavailableView(
                    AppLocalization.string("Binary MRS rule sets cannot be previewed as text"),
                    systemImage: "doc.zipper",
                    description: Text(AppLocalization.string("MRS rule lists are compiled directly by the routing core when connected."))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .aetherPanel()
            } else if isLoading && allItems.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .aetherPanel()
            } else if items.isEmpty {
                ContentUnavailableView(
                    AppLocalization.string("No matching rules"),
                    systemImage: "magnifyingglass",
                    description: Text(AppLocalization.string("Update the rule set or try another search keyword."))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .aetherPanel()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            HStack(spacing: AetherVisual.s2) {
                                RuleKindTag(kind: item.type)
                                Text(verbatim: item.payload)
                                    .font(.body.monospaced())
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer(minLength: AetherVisual.s2)
                                RuleTargetLabel(
                                    target: item.target.isEmpty ? provider.defaultTarget : item.target
                                )
                                Button(AppLocalization.string("Test")) {
                                    onTestSample(Self.sampleDestination(from: item.payload))
                                    dismiss()
                                }
                                .aetherButton()
                                .controlSize(.small)
                            }
                            .padding(.horizontal, AetherVisual.s3)
                            .padding(.vertical, AetherVisual.s2)
                            if index < items.count - 1 {
                                Divider().padding(.leading, AetherVisual.s3)
                            }
                        }
                    }
                }
                .frame(
                    minHeight: AetherVisual.sheetFormMinHeight,
                    idealHeight: AetherVisual.sheetFormIdealHeight,
                    maxHeight: AetherVisual.sheetFormMaxHeight
                )
                .clipShape(RoundedRectangle(cornerRadius: AetherVisual.panelRadius, style: .continuous))
                .aetherPanel()
            }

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
        .aetherLargeSheetFrame()
        .onExitCommand { dismiss() }
        .task(id: provider.id) {
            isLoading = true
            loadError = nil
            let engine = tunnel.ruleProviderEngine
            let providerID = provider.id
            do {
                let loaded = try await engine.loadRules(for: providerID)
                guard !Task.isCancelled else { return }
                allItems = loaded
                items = Array(loaded.prefix(200))
            } catch {
                guard !Task.isCancelled else { return }
                allItems = []
                items = []
                loadError = tunnel.localizedRuleProviderError(error)
            }
            isLoading = false
        }
        .task(id: query) {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmed.isEmpty {
                items = Array(allItems.prefix(200))
                return
            }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let snapshot = allItems
            let matched = await Task.detached(priority: .userInitiated) {
                var results: [RemoteRuleItem] = []
                results.reserveCapacity(min(200, snapshot.count))
                for item in snapshot {
                    if item.payload.lowercased().contains(trimmed)
                        || item.type.lowercased().contains(trimmed)
                        || item.target.lowercased().contains(trimmed) {
                        results.append(item)
                        if results.count >= 200 { break }
                    }
                }
                return results
            }.value
            guard !Task.isCancelled else { return }
            items = matched
        }
    }

    private static func sampleDestination(from payload: String) -> String {
        var sample = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        if sample.hasPrefix("+.") {
            sample = "sub." + String(sample.dropFirst(2))
        } else if sample.hasPrefix("*.") {
            sample = "sub." + String(sample.dropFirst(2))
        } else if sample.hasPrefix(".") {
            sample = "sub" + sample
        }
        if let host = sample.split(separator: "/").first, sample.contains("/") {
            sample = String(host)
        }
        return sample
    }
}

private struct RoutingResourceMirrorSettingsCard: View {
    @EnvironmentObject private var tunnel: TunnelManager
    let importResource: (RoutingResourceKind) -> Void

    @State private var isExpanded = false
    @State private var resourceURLStrings: [RoutingResourceKind: String] = [:]
    @State private var checksumURLStrings: [RoutingResourceKind: String] = [:]
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var busyKinds: Set<RoutingResourceKind> = []

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSectionHeader(
                title: AppLocalization.string("Database Mirrors & ASN.mmdb"),
                note: AppLocalization.string("Customize HTTPS mirror URLs for Country.mmdb, GeoSite.dat, and ASN.mmdb")
            ) {
                Button {
                    withAnimation(AetherVisual.animation(AetherVisual.gentleSpring)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Label(
                        isExpanded
                            ? AppLocalization.string("Hide")
                            : AppLocalization.string("Configure"),
                        systemImage: isExpanded ? "chevron.up" : "slider.horizontal.3"
                    )
                }
                .aetherButton()
                .controlSize(.small)
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier("routing-resource-mirrors-toggle")
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: AetherVisual.s3) {
                    if let statusMessage {
                        Label(
                            statusMessage,
                            systemImage: statusIsError
                                ? "exclamationmark.triangle.fill"
                                : "checkmark.circle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(
                            statusIsError
                                ? AnyShapeStyle(AetherReadableTint(color: .red))
                                : AnyShapeStyle(AetherVisual.secondaryText)
                        )
                    }

                    ForEach(RoutingResourceKind.allCases, id: \.self) { kind in
                        mirrorRow(for: kind)
                        if kind != RoutingResourceKind.allCases.last {
                            Divider()
                        }
                    }
                }
                .padding(AetherVisual.s4)
                .aetherPanel()
                .transition(.opacity)
            }
        }
        .onAppear {
            if isExpanded { loadCurrentMirrors() }
        }
        .onChange(of: isExpanded) { _, expanded in
            if expanded { loadCurrentMirrors() }
        }
        .onChange(of: tunnel.activeProfileID) { _, _ in
            if isExpanded { loadCurrentMirrors() }
        }
        .accessibilityIdentifier("routing-resource-mirrors-card")
    }

    private var isSharedResourceBusy: Bool {
        tunnel.isUpdatingRoutingResources || tunnel.isRefreshingRoutingResources
    }

    @ViewBuilder
    private func mirrorRow(for kind: RoutingResourceKind) -> some View {
        let isBusy = busyKinds.contains(kind) || isSharedResourceBusy
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                Text(verbatim: kind.fileName)
                    .font(.callout.weight(.semibold))
                Spacer(minLength: AetherVisual.s2)
                Button(AppLocalization.string("Import…")) {
                    importResource(kind)
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(!tunnel.canModifyProfiles || isBusy)
                .help(tunnel.profileEditLockReason ?? AppLocalization.string("Import a local database file."))

                Button(AppLocalization.string("Reset")) {
                    resetMirror(for: kind)
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(isBusy)

                Button {
                    saveAndDownloadMirror(for: kind)
                } label: {
                    AetherProgressButtonLabel(
                        AppLocalization.string("Save & Download"),
                        isWorking: busyKinds.contains(kind)
                    )
                }
                .aetherButton(prominent: true)
                .controlSize(.small)
                .disabled(isBusy)
            }

            TextField(
                AppLocalization.string("HTTPS database URL"),
                text: Binding(
                    get: { resourceURLStrings[kind] ?? defaultResourceURLString(for: kind) },
                    set: { resourceURLStrings[kind] = $0 }
                )
            )
            .textFieldStyle(.roundedBorder)
            .font(.caption.monospaced())

            TextField(
                AppLocalization.string("Optional HTTPS .sha256sum URL (defaults to <URL>.sha256sum)"),
                text: Binding(
                    get: { checksumURLStrings[kind] ?? "" },
                    set: { checksumURLStrings[kind] = $0 }
                )
            )
            .textFieldStyle(.roundedBorder)
            .font(.caption.monospaced())
        }
    }

    private func defaultResourceURLString(for kind: RoutingResourceKind) -> String {
        (try? RoutingResourceRemoteDescriptor.maintainedDefault(for: kind).resourceURL.absoluteString) ?? ""
    }

    private func loadCurrentMirrors() {
        guard let store = try? tunnel.routingResourceStoreFactory() else { return }
        for kind in RoutingResourceKind.allCases {
            if let custom = store.customMirrorDescriptor(for: kind) {
                resourceURLStrings[kind] = custom.resourceURL.absoluteString
                checksumURLStrings[kind] = custom.checksumURL.absoluteString
            } else {
                resourceURLStrings[kind] = defaultResourceURLString(for: kind)
                checksumURLStrings[kind] = ""
            }
        }
    }

    private func resetMirror(for kind: RoutingResourceKind) {
        statusMessage = nil
        do {
            let store = try tunnel.routingResourceStoreFactory()
            try store.clearCustomMirrorURLs(for: kind)
            resourceURLStrings[kind] = defaultResourceURLString(for: kind)
            checksumURLStrings[kind] = ""
            statusMessage = AppLocalization.format(
                "Reset %@ to the maintained default URL.",
                kind.fileName
            )
            statusIsError = false
        } catch {
            statusMessage = tunnel.localizedRoutingResourceOperationError(error)
            statusIsError = true
        }
    }

    private func saveAndDownloadMirror(for kind: RoutingResourceKind) {
        let rawResource = (resourceURLStrings[kind] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let resourceURL = URL(string: rawResource) else {
            statusMessage = tunnel.localizedRoutingResourceOperationError(RoutingResourceError.invalidRemoteURL)
            statusIsError = true
            return
        }
        let rawChecksum = (checksumURLStrings[kind] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let checksumURL: URL? = rawChecksum.isEmpty ? nil : URL(string: rawChecksum)
        if !rawChecksum.isEmpty && checksumURL == nil {
            statusMessage = tunnel.localizedRoutingResourceOperationError(RoutingResourceError.invalidRemoteURL)
            statusIsError = true
            return
        }
        let resolvedChecksumURL: URL
        if let checksumURL {
            resolvedChecksumURL = checksumURL
        } else if let derived = URL(string: resourceURL.absoluteString + ".sha256sum") {
            resolvedChecksumURL = derived
        } else {
            statusMessage = tunnel.localizedRoutingResourceOperationError(RoutingResourceError.invalidRemoteURL)
            statusIsError = true
            return
        }

        busyKinds.insert(kind)
        statusMessage = nil
        let storeFactory = tunnel.routingResourceStoreFactory
        let downloadClient = tunnel.routingResourceDownloadClient
        Task {
            defer { busyKinds.remove(kind) }
            do {
                try await Task.detached(priority: .userInitiated) {
                    let store = try storeFactory()
                    let descriptor = try RoutingResourceRemoteDescriptor(
                        kind: kind,
                        resourceURL: resourceURL,
                        checksumURL: resolvedChecksumURL
                    )
                    _ = try await downloadClient.downloadAndInstall(descriptor, into: store)
                    try store.setCustomMirrorURLs(
                        for: kind,
                        resourceURL: resourceURL,
                        checksumURL: resolvedChecksumURL
                    )
                }.value
                tunnel.refreshRoutingResourceStatuses()
                statusMessage = tunnel.state == .connected
                    ? AppLocalization.format(
                        "Updated %@ from the configured mirror. Reconnect to apply it to the active session.",
                        kind.fileName
                    )
                    : AppLocalization.format(
                        "Updated %@ from the configured mirror.",
                        kind.fileName
                    )
                statusIsError = false
            } catch {
                statusMessage = tunnel.localizedRoutingResourceOperationError(error)
                statusIsError = true
            }
        }
    }
}
