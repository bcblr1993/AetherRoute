import AetherRouteKit
import SwiftUI

// Profile overrides (1.7.0): editors for custom groups, groups by region and
// hidden nodes. Each one previews its effect on the active profile before it
// is saved, and none changes the profile itself.

// MARK: - Custom group

struct CustomProxyGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var tunnel: TunnelManager

    let initial: CustomProxyGroup?
    let onSaved: ((String?) -> Void)?

    private enum GroupKindOption: String, CaseIterable, Identifiable {
        case select
        case urlTest
        case fallback
        case loadBalance
        case smart

        var id: String { rawValue }

        var title: String {
            switch self {
            case .select:
                AppLocalization.string("Manual Select")
            case .urlTest:
                AppLocalization.string("Auto Latency (url-test)")
            case .fallback:
                AppLocalization.string("Fallback (failover)")
            case .loadBalance:
                AppLocalization.string("Load Balance")
            case .smart:
                AppLocalization.string("Smart")
            }
        }
    }

    @State private var draftID: UUID
    @State private var name: String
    @State private var regions: Set<String>
    @State private var includeText: String
    @State private var excludeText: String
    @State private var manualNodes: [String]
    @State private var mode: ProxySelectionMode
    @State private var groupKindOption: GroupKindOption
    @State private var testURLText: String
    @State private var probeInterval: Int
    @State private var probeIntervalText: String
    @State private var urlTestTolerance: Int
    @State private var urlTestToleranceText: String
    @State private var loadBalanceStrategy: LoadBalanceStrategy
    @State private var parentGroup: String
    @State private var position: CustomProxyGroup.Position
    @State private var cachedNodes: [String] = []
    @State private var cachedRegions: [ProfileOverrideSuggestions.Region] = []
    @State private var cachedPreview: (members: [String], conflict: Bool)?
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var saveErrorMessage: String?
    @State private var requestsCancel = false
    @State private var confirmsDelete = false
    @State private var showsNodePicker = false

    /// "" means the group is not listed anywhere.
    private static let noParent = ""
    private static let presetIntervals = [120, 300, 600, 1_800]
    private static let presetTolerances = [20, 50, 100, 150]
    private static let presetTestURLs = [
        CustomProxyGroupKind.defaultProbeURL,
        "https://cp.cloudflare.com/generate_204",
        "https://www.google.com/generate_204",
    ]

    init(
        initial: CustomProxyGroup? = nil,
        defaultParent: String? = nil,
        onSaved: ((String?) -> Void)? = nil
    ) {
        self.initial = initial
        self.onSaved = onSaved
        _draftID = State(initialValue: initial?.id ?? UUID())
        _name = State(initialValue: initial?.name ?? "")
        _regions = State(initialValue: Set(initial?.regions ?? []))
        _includeText = State(initialValue: (initial?.includeKeywords ?? []).joined(separator: ", "))
        _excludeText = State(initialValue: (initial?.excludeKeywords ?? []).joined(separator: ", "))
        _manualNodes = State(initialValue: initial?.manualNodes ?? [])
        _mode = State(initialValue: initial?.mode ?? .fastest)

        let initialKind = initial?.groupKind ?? .select
        let kindOption: GroupKindOption
        var initialInterval = CustomProxyGroupKind.defaultIntervalSeconds
        var initialTolerance = CustomProxyGroupKind.defaultToleranceMilliseconds
        var initialLBStrategy = LoadBalanceStrategy.roundRobin
        switch initialKind {
        case .select:
            kindOption = .select
        case let .urlTest(interval, tolerance):
            kindOption = .urlTest
            initialInterval = interval
            initialTolerance = tolerance
        case let .fallback(interval):
            kindOption = .fallback
            initialInterval = interval
        case let .loadBalance(strategy):
            kindOption = .loadBalance
            initialLBStrategy = strategy
        case .smart:
            kindOption = .smart
        }
        _groupKindOption = State(initialValue: kindOption)
        _testURLText = State(initialValue: initial?.testURL ?? "")
        _probeInterval = State(initialValue: initialInterval)
        _probeIntervalText = State(initialValue: String(initialInterval))
        _urlTestTolerance = State(initialValue: initialTolerance)
        _urlTestToleranceText = State(initialValue: String(initialTolerance))
        _loadBalanceStrategy = State(initialValue: initialLBStrategy)

        _parentGroup = State(initialValue: initial.map { $0.parentGroup ?? Self.noParent } ?? defaultParent ?? Self.noParent)
        _position = State(initialValue: initial?.position ?? .top)
    }

    private var effectiveProbeInterval: Int {
        if let parsed = Int(probeIntervalText.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return min(max(parsed, 30), 86_400)
        }
        return probeInterval
    }

    private var effectiveTolerance: Int {
        if let parsed = Int(urlTestToleranceText.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return min(max(parsed, 0), 5_000)
        }
        return urlTestTolerance
    }

    private var resolvedGroupKind: CustomProxyGroupKind {
        switch groupKindOption {
        case .select:
            .select
        case .urlTest:
            .urlTest(interval: effectiveProbeInterval, tolerance: effectiveTolerance)
        case .fallback:
            .fallback(interval: effectiveProbeInterval)
        case .loadBalance:
            .loadBalance(strategy: loadBalanceStrategy)
        case .smart:
            .smart
        }
    }

    private var resolvedTestURL: String? {
        guard groupKindOption != .select else { return nil }
        let trimmed = testURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var candidate: CustomProxyGroup {
        CustomProxyGroup(
            id: draftID,
            name: name,
            regions: regions.sorted(),
            includeKeywords: Self.keywords(includeText),
            excludeKeywords: Self.keywords(excludeText),
            manualNodes: manualNodes,
            mode: mode,
            groupKind: resolvedGroupKind,
            testURL: resolvedTestURL,
            parentGroup: parentGroup == Self.noParent ? nil : parentGroup,
            position: position
        )
    }

    private static func normalized(_ group: CustomProxyGroup) -> CustomProxyGroup {
        CustomProxyGroup(
            id: group.id,
            name: group.name,
            regions: group.regions.sorted(),
            includeKeywords: group.includeKeywords,
            excludeKeywords: group.excludeKeywords,
            manualNodes: group.manualNodes,
            mode: group.mode,
            groupKind: group.groupKind,
            testURL: group.testURL,
            parentGroup: group.parentGroup,
            position: group.position
        )
    }

    /// The override as it would be saved, or the reason it cannot be.
    private var proposed: Result<ProfileOverride, Error> {
        Result {
            var overrides = tunnel.activeProfileOverrides
            let group = try candidate.validated()
            if let initial, let index = overrides.groups.firstIndex(where: { $0.id == initial.id }) {
                overrides.groups[index] = group
            } else {
                overrides.groups.append(group)
            }
            return try overrides.validated()
        }
    }

    private var preview: (members: [String], conflict: Bool)? {
        cachedPreview
    }

    private var nodes: [String] {
        cachedNodes
    }

    private var regionOptions: [ProfileOverrideSuggestions.Region] {
        cachedRegions
    }

    private func refreshNodeInventoryCache() {
        let resolvedNodes = ProfileOverrideCompiler.availableProxyNames(
            in: tunnel.activeProfile?.yaml ?? "",
            proxyOverride: tunnel.activeProfileOverrides,
            globalOverride: tunnel.loadGlobalProfileOverride(),
            additionalProviderNodes: (tunnel.activeProfileSummary?.proxies ?? []).map(\.name)
        )
        cachedNodes = resolvedNodes
        cachedRegions = ProfileOverrideSuggestions.regions(in: resolvedNodes)
    }

    private func recomputePreviewNow() {
        guard case let .success(overrides) = proposed,
              let result = tunnel.activeOverrideResult(overrides) else {
            cachedPreview = nil
            return
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let conflict = result.diagnostics.contains(.nameConflict(group: trimmed))
        cachedPreview = (result.customGroupMembers[trimmed] ?? [], conflict)
    }

    /// Groups this one can be listed in: the profile's own select groups.
    private var parentOptions: [String] {
        let custom = Set(tunnel.activeProfileOverrides.groups.map(\.name))
        return (tunnel.activeProfileSummary?.proxyGroups ?? [])
            .filter { $0.strategy.caseInsensitiveCompare("select") == .orderedSame && !custom.contains($0.name) }
            .map(\.name)
    }

    private var hasChanges: Bool {
        guard let initial else {
            return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !regions.isEmpty
                || !includeText.isEmpty
                || !excludeText.isEmpty
                || !manualNodes.isEmpty
        }
        return candidate != Self.normalized(initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "rectangle.stack.badge.plus",
                title: initial == nil
                    ? AppLocalization.string("New group")
                    : AppLocalization.string("Edit group"),
                subtitle: AppLocalization.string("Members follow the rules below, so nodes the subscription adds or removes join or leave on their own."),
                tint: AppSection.proxies.tileColor
            )

            ScrollView {
                VStack(alignment: .leading, spacing: AetherVisual.s4) {
                    settingsCard
                    sourcesSection
                    previewSection
                }
            }
            .frame(minHeight: AetherVisual.sheetFormMinHeight, idealHeight: AetherVisual.sheetFormIdealHeight, maxHeight: AetherVisual.sheetFormMaxHeight)

            if saveFailed {
                AetherInlineMessage(text: resolvedSaveErrorMessage)
            }

            footer
        }
        .padding(AetherVisual.dialogPadding)
        .aetherLargeSheetFrame()
        .animation(AetherVisual.animation(AetherVisual.gentleSpring), value: parentGroup)
        .animation(AetherVisual.animation(AetherVisual.quickFade), value: preview?.members)
        .disabled(isSaving)
        .modifier(DiscardChangesModifier(isDirty: hasChanges, isSaving: isSaving, requested: $requestsCancel))
        // A container's identifier would otherwise replace every child's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("custom-group-sheet")
        .onAppear {
            refreshNodeInventoryCache()
            recomputePreviewNow()
        }
        .onChange(of: tunnel.activeProfile?.yaml) { _, _ in
            refreshNodeInventoryCache()
            recomputePreviewNow()
        }
        .task(id: candidate) {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            recomputePreviewNow()
        }
    }

    private var resolvedSaveErrorMessage: String {
        if let saveErrorMessage, !saveErrorMessage.isEmpty {
            return saveErrorMessage
        }
        if tunnel.profileMessageIsError, let message = tunnel.profileMessage, !message.isEmpty {
            return message
        }
        return AppLocalization.string("Could not save overrides. Check the active profile and try again.")
    }

    private var settingsCard: some View {
        VStack(spacing: 0) {
            OverrideFormRow(AppLocalization.string("Name")) {
                TextField(AppLocalization.string("e.g. Hong Kong Auto"), text: $name)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Name"))
                    .accessibilityIdentifier("custom-group-name-field")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Group type")) {
                Picker(AppLocalization.string("Group type"), selection: $groupKindOption) {
                    ForEach(GroupKindOption.allCases) { option in
                        Text(verbatim: option.title).tag(option)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier("custom-group-kind-picker")
            }
            if groupKindOption != .select {
                Divider().padding(.leading, AetherVisual.s4)
                OverrideFormRow(AppLocalization.string("Health-check URL")) {
                    HStack(spacing: AetherVisual.s1) {
                        TextField(AppLocalization.string("Default health-check URL"), text: $testURLText)
                            .overrideInputField()
                            .accessibilityLabel(AppLocalization.string("Health-check URL"))
                            .accessibilityIdentifier("custom-group-test-url-field")
                        Menu {
                            Button(AppLocalization.string("Default")) {
                                testURLText = ""
                            }
                            Divider()
                            ForEach(Self.presetTestURLs, id: \.self) { preset in
                                Button {
                                    testURLText = preset
                                } label: {
                                    Text(verbatim: preset)
                                }
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .menuIndicator(.hidden)
                        .aetherButton()
                        .controlSize(.small)
                        .fixedSize()
                        .help(AppLocalization.string("Preset health-check URLs"))
                        .accessibilityLabel(AppLocalization.string("Preset health-check URLs"))
                    }
                }
            }
            if groupKindOption == .urlTest || groupKindOption == .fallback {
                Divider().padding(.leading, AetherVisual.s4)
                OverrideFormRow(AppLocalization.string("Probe interval")) {
                    HStack(spacing: AetherVisual.s2) {
                        TextField(AppLocalization.string("Seconds (30–86400)"), text: $probeIntervalText)
                            .textFieldStyle(.roundedBorder)
                            .monospacedDigit()
                            .frame(maxWidth: 110)
                            .onChange(of: probeIntervalText) { _, newValue in
                                if let parsed = Int(newValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
                                    probeInterval = min(max(parsed, 30), 86_400)
                                }
                            }
                            .accessibilityLabel(AppLocalization.string("Probe interval"))
                            .accessibilityIdentifier("custom-group-interval-field")
                        Picker(
                            AppLocalization.string("Probe interval"),
                            selection: Binding(
                                get: { Self.presetIntervals.contains(probeInterval) ? probeInterval : -1 },
                                set: { selected in
                                    guard selected > 0 else { return }
                                    probeInterval = selected
                                    probeIntervalText = String(selected)
                                }
                            )
                        ) {
                            Text(AppLocalization.string("120s")).tag(120)
                            Text(AppLocalization.string("300s")).tag(300)
                            Text(AppLocalization.string("600s")).tag(600)
                            Text(AppLocalization.string("1800s")).tag(1_800)
                            if !Self.presetIntervals.contains(probeInterval) {
                                Text(AppLocalization.string("Custom")).tag(-1)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityIdentifier("custom-group-interval-picker")
                    }
                }
            }
            if groupKindOption == .urlTest {
                Divider().padding(.leading, AetherVisual.s4)
                OverrideFormRow(AppLocalization.string("Tolerance")) {
                    HStack(spacing: AetherVisual.s2) {
                        TextField(AppLocalization.string("ms (0–5000)"), text: $urlTestToleranceText)
                            .textFieldStyle(.roundedBorder)
                            .monospacedDigit()
                            .frame(maxWidth: 110)
                            .onChange(of: urlTestToleranceText) { _, newValue in
                                if let parsed = Int(newValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
                                    urlTestTolerance = min(max(parsed, 0), 5_000)
                                }
                            }
                            .accessibilityLabel(AppLocalization.string("Tolerance"))
                            .accessibilityIdentifier("custom-group-tolerance-field")
                        Picker(
                            AppLocalization.string("Tolerance"),
                            selection: Binding(
                                get: { Self.presetTolerances.contains(urlTestTolerance) ? urlTestTolerance : -1 },
                                set: { selected in
                                    guard selected >= 0 else { return }
                                    urlTestTolerance = selected
                                    urlTestToleranceText = String(selected)
                                }
                            )
                        ) {
                            Text(AppLocalization.string("20 ms")).tag(20)
                            Text(AppLocalization.string("50 ms")).tag(50)
                            Text(AppLocalization.string("100 ms")).tag(100)
                            Text(AppLocalization.string("150 ms")).tag(150)
                            if !Self.presetTolerances.contains(urlTestTolerance) {
                                Text(AppLocalization.string("Custom")).tag(-1)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityIdentifier("custom-group-tolerance-picker")
                    }
                }
            }
            if groupKindOption == .loadBalance {
                Divider().padding(.leading, AetherVisual.s4)
                OverrideFormRow(AppLocalization.string("Balance strategy")) {
                    Picker(AppLocalization.string("Balance strategy"), selection: $loadBalanceStrategy) {
                        Text(AppLocalization.string("Round Robin")).tag(LoadBalanceStrategy.roundRobin)
                        Text(AppLocalization.string("Consistent Hashing")).tag(LoadBalanceStrategy.consistentHashing)
                        Text(AppLocalization.string("Sticky Session")).tag(LoadBalanceStrategy.stickySession)
                    }
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("custom-group-lb-strategy-picker")
                }
            }
            if groupKindOption == .select {
                Divider().padding(.leading, AetherVisual.s4)
                OverrideFormRow(AppLocalization.string("Node selection")) {
                    AetherSegmentedPicker(
                        selection: $mode,
                        options: ProxySelectionMode.allCases.map { .init(value: $0, title: $0.localizedTitle) },
                        accessibilityLabel: AppLocalization.string("Node selection"),
                        accessibilityIdentifier: "custom-group-mode"
                    )
                    .fixedSize()
                }
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Show in")) {
                Picker(AppLocalization.string("Show in"), selection: $parentGroup) {
                    Text(AppLocalization.string("No other group")).tag(Self.noParent)
                    ForEach(parentOptions, id: \.self) { Text(verbatim: $0).tag($0) }
                    if parentGroup != Self.noParent, !parentOptions.contains(parentGroup) {
                        Text(AppLocalization.format("%@ (not in this profile)", parentGroup)).tag(parentGroup)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 280, alignment: .trailing)
                .accessibilityIdentifier("custom-group-parent")
            }
            if parentGroup != Self.noParent {
                Divider().padding(.leading, AetherVisual.s4)
                OverrideFormRow(AppLocalization.string("Position")) {
                    AetherSegmentedPicker(
                        selection: $position,
                        options: [
                            .init(value: .top, title: AppLocalization.string("First")),
                            .init(value: .bottom, title: AppLocalization.string("Last")),
                        ],
                        accessibilityLabel: AppLocalization.string("Position")
                    )
                    .fixedSize()
                }
                .transition(.opacity)
            }
        }
        .aetherPanel()
    }

    private var sourcesSection: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSectionHeader(title: AppLocalization.string("Nodes to include"))
            VStack(alignment: .leading, spacing: 0) {
                if !regionOptions.isEmpty {
                    VStack(alignment: .leading, spacing: AetherVisual.s2) {
                        Text(AppLocalization.string("Regions"))
                        AetherFlowLayout(spacing: AetherVisual.s1) {
                            ForEach(regionOptions) { region in
                                RegionChip(region: region, isSelected: regions.contains(region.code)) {
                                    if regions.contains(region.code) {
                                        regions.remove(region.code)
                                    } else {
                                        regions.insert(region.code)
                                    }
                                }
                            }
                        }
                    }
                    .padding(AetherVisual.s4)
                    Divider().padding(.leading, AetherVisual.s4)
                }
                OverrideFormRow(AppLocalization.string("Name contains")) {
                    TextField(AppLocalization.string("Keywords, separated by commas"), text: $includeText)
                        .overrideInputField()
                        .accessibilityLabel(AppLocalization.string("Name contains"))
                        .accessibilityIdentifier("custom-group-include-field")
                }
                Divider().padding(.leading, AetherVisual.s4)
                OverrideFormRow(AppLocalization.string("Leave out names containing")) {
                    TextField(AppLocalization.string("e.g. game, 0.1x"), text: $excludeText)
                        .overrideInputField()
                        .accessibilityLabel(AppLocalization.string("Leave out names containing"))
                        .accessibilityIdentifier("custom-group-exclude-field")
                }
                Divider().padding(.leading, AetherVisual.s4)
                OverrideFormRow(AppLocalization.string("Picked nodes")) {
                    Button {
                        showsNodePicker = true
                    } label: {
                        Text(manualNodes.isEmpty
                             ? AppLocalization.string("Choose…")
                             : AppLocalization.format("%lld chosen", Int64(manualNodes.count)))
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .accessibilityIdentifier("custom-group-pick-nodes")
                    .popover(isPresented: $showsNodePicker, arrowEdge: .trailing) {
                        NodeChecklist(nodes: nodes, selection: $manualNodes)
                    }
                }
            }
            .aetherPanel()
        }
    }

    @ViewBuilder
    private var previewSection: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSectionHeader(title: AppLocalization.string("Preview"))
            switch proposed {
            case let .failure(error) where hasChanges:
                AetherInlineMessage(text: error.overrideMessage, kind: .warning, isCompact: true)
                    .padding(.horizontal, AetherVisual.sectionHeaderInset)
            case .failure:
                Text(AppLocalization.string("Choose regions, keywords or nodes for the group."))
                    .font(.callout)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .padding(.horizontal, AetherVisual.sectionHeaderInset)
            case .success:
                if let preview {
                    if preview.conflict {
                        AetherInlineMessage(
                            text: AppLocalization.string("A node or group in this profile already has this name."),
                            kind: .warning,
                            isCompact: true
                        )
                        .padding(.horizontal, AetherVisual.sectionHeaderInset)
                    } else if preview.members.isEmpty {
                        AetherInlineMessage(
                            text: AppLocalization.string("No node matches yet. The group is kept and uses a direct connection until one does."),
                            kind: .warning,
                            isCompact: true
                        )
                        .padding(.horizontal, AetherVisual.sectionHeaderInset)
                    } else {
                        MemberPreviewList(
                            caption: AppLocalization.format("%lld nodes match", Int64(preview.members.count)),
                            members: preview.members
                        )
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: AetherVisual.s2) {
            if initial != nil {
                Button(AppLocalization.string("Delete Group"), role: .destructive) { confirmsDelete = true }
                    .aetherButton()
                    .accessibilityIdentifier("custom-group-delete")
                    .confirmationDialog(
                        AppLocalization.format("Delete the group %@?", initial?.name ?? ""),
                        isPresented: $confirmsDelete
                    ) {
                        Button(AppLocalization.string("Delete Group"), role: .destructive) { delete() }
                            .accessibilityIdentifier("custom-group-confirm-delete")
                    } message: {
                        Text(AppLocalization.string("Groups that list it no longer do. The subscription itself is not changed."))
                    }
            }
            Spacer()
            Button(AppLocalization.string("Cancel"), role: .cancel) { requestsCancel = true }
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
            .accessibilityIdentifier("custom-group-save")
        }
        .controlSize(.large)
    }

    private var canSave: Bool {
        guard case .success = proposed, hasChanges else { return false }
        return !(preview?.conflict ?? false)
    }

    private func save() {
        saveFailed = false
        saveErrorMessage = nil
        recomputePreviewNow()
        if preview?.conflict == true {
            saveErrorMessage = AppLocalization.string("A node or group in this profile already has this name.")
            saveFailed = true
            return
        }
        guard case let .success(overrides) = proposed else { return }
        let savedGroupName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        isSaving = true
        Task {
            let saved = await tunnel.setProfileOverrides(overrides)
            isSaving = false
            if saved {
                onSaved?(savedGroupName.isEmpty ? nil : savedGroupName)
                dismiss()
            } else {
                saveFailed = true
            }
        }
    }

    private func delete() {
        guard let initial else { return }
        var overrides = tunnel.activeProfileOverrides
        overrides.groups.removeAll { $0.id == initial.id }
        saveFailed = false
        saveErrorMessage = nil
        isSaving = true
        Task {
            let saved = await tunnel.setProfileOverrides(overrides)
            isSaving = false
            if saved {
                onSaved?(nil)
                dismiss()
            } else {
                saveFailed = true
            }
        }
    }

    /// Commas (either width), semicolons and new lines separate keywords.
    static func keywords(_ text: String) -> [String] {
        text.split(whereSeparator: { ",，;；\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

// MARK: - Groups by region

struct RegionGroupsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var tunnel: TunnelManager

    private let initialParentGroup: String
    @State private var chosen: Set<String> = []
    @State private var parentGroup: String
    @State private var mode: ProxySelectionMode = .fastest
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var requestsCancel = false

    init(defaultParent: String?) {
        let resolvedParent = defaultParent ?? ""
        self.initialParentGroup = resolvedParent
        _parentGroup = State(initialValue: resolvedParent)
    }

    private var defaultChosenCodes: Set<String> {
        Set(regions.filter { !takenNames.contains(Self.groupName(for: $0)) }.map(\.code))
    }

    private var hasChanges: Bool {
        chosen != defaultChosenCodes || parentGroup != initialParentGroup || mode != .fastest
    }

    /// Regions with at least two nodes: one node needs no group.
    private var regions: [ProfileOverrideSuggestions.Region] {
        ProfileOverrideSuggestions.regions(in: tunnel.activeProfileNodeNames, minimumNodes: 2)
    }

    private var takenNames: Set<String> {
        Set(tunnel.activeProfileNodeNames)
            .union(tunnel.activeProfileSummary?.proxyGroups.map(\.name) ?? [])
    }

    private var parentOptions: [String] {
        let custom = Set(tunnel.activeProfileOverrides.groups.map(\.name))
        return (tunnel.activeProfileSummary?.proxyGroups ?? [])
            .filter { $0.strategy.caseInsensitiveCompare("select") == .orderedSame && !custom.contains($0.name) }
            .map(\.name)
    }

    static func groupName(for region: ProfileOverrideSuggestions.Region) -> String {
        let flag = region.displayFlag
        return flag.isEmpty
            ? AppLocalization.regionName(region.code)
            : "\(flag) \(AppLocalization.regionName(region.code))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "globe.asia.australia",
                title: AppLocalization.string("Groups by region"),
                subtitle: AppLocalization.string("One group for each region, kept up to date as the subscription changes."),
                tint: AppSection.proxies.tileColor
            )

            if regions.isEmpty {
                ContentUnavailableView(
                    AppLocalization.string("No regions found"),
                    systemImage: "globe",
                    description: Text(AppLocalization.string("No two nodes in this profile name the same region. Use New Group with keywords instead."))
                )
                .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(regions) { region in
                            let name = Self.groupName(for: region)
                            let exists = takenNames.contains(name)
                            Toggle(isOn: Binding(
                                get: { chosen.contains(region.code) && !exists },
                                set: { isOn in
                                    if isOn { chosen.insert(region.code) } else { chosen.remove(region.code) }
                                }
                            )) {
                                HStack {
                                    Text(verbatim: name)
                                    Spacer()
                                    Text(exists
                                         ? AppLocalization.string("Already exists")
                                         : AppLocalization.format("%lld nodes", Int64(region.nodeCount)))
                                        .foregroundStyle(AetherVisual.secondaryText)
                                        .monospacedDigit()
                                }
                            }
                            .toggleStyle(.checkbox)
                            .disabled(exists)
                            .padding(.horizontal, AetherVisual.s4)
                            .frame(minHeight: AetherVisual.compactRowHeight)
                            .accessibilityIdentifier("region-group-\(region.code)")
                            if region.id != regions.last?.id {
                                Divider().padding(.leading, AetherVisual.s4)
                            }
                        }
                    }
                    .aetherPanel()
                }
                .frame(maxHeight: 300)

                VStack(spacing: 0) {
                    OverrideFormRow(AppLocalization.string("Node selection")) {
                        AetherSegmentedPicker(
                            selection: $mode,
                            options: ProxySelectionMode.allCases.map { .init(value: $0, title: $0.localizedTitle) },
                            accessibilityLabel: AppLocalization.string("Node selection"),
                            equalSegmentWidths: false
                        )
                    }
                    Divider().padding(.leading, AetherVisual.s4)
                    OverrideFormRow(AppLocalization.string("Show in")) {
                        Picker(AppLocalization.string("Show in"), selection: $parentGroup) {
                            Text(AppLocalization.string("No other group")).tag("")
                            ForEach(parentOptions, id: \.self) { Text(verbatim: $0).tag($0) }
                            if !parentGroup.isEmpty, !parentOptions.contains(parentGroup) {
                                Text(AppLocalization.format("%@ (not in this profile)", parentGroup)).tag(parentGroup)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 280, alignment: .trailing)
                        .accessibilityIdentifier("region-groups-parent")
                    }
                }
                .aetherPanel()
            }

            if allRegionsAlreadyExist {
                AetherInlineMessage(
                    text: AppLocalization.string("All detected region groups already exist in this profile."),
                    kind: .warning,
                    systemImage: "info.circle.fill",
                    isCompact: true
                )
                .accessibilityIdentifier("region-groups-all-exist-hint")
            }

            if saveFailed {
                AetherInlineMessage(text: resolvedSaveErrorMessage)
            }

            HStack(spacing: AetherVisual.s2) {
                Spacer()
                Button(AppLocalization.string("Cancel"), role: .cancel) { requestsCancel = true }
                    .aetherButton()
                    .keyboardShortcut(.cancelAction)
                    .disabled(isSaving)
                Button {
                    create()
                } label: {
                    AetherProgressButtonLabel(
                        selectedRegions.isEmpty
                            ? AppLocalization.string("Create Groups")
                            : AppLocalization.format("Create %lld groups", Int64(selectedRegions.count)),
                        isWorking: isSaving
                    )
                }
                .aetherButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(selectedRegions.isEmpty || isSaving)
                .help(createDisabledReason ?? "")
                .accessibilityIdentifier("region-groups-create")
            }
            .controlSize(.large)
        }
        .padding(AetherVisual.dialogPadding)
        .aetherSheetFrame()
        .disabled(isSaving)
        .modifier(DiscardChangesModifier(isDirty: hasChanges, isSaving: isSaving, requested: $requestsCancel))
        .onAppear {
            // Every region with a free name starts chosen.
            chosen = defaultChosenCodes
        }
        // A container's identifier would otherwise replace every child's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("region-groups-sheet")
    }

    private var resolvedSaveErrorMessage: String {
        if tunnel.profileMessageIsError, let message = tunnel.profileMessage, !message.isEmpty {
            return message
        }
        return AppLocalization.string("Could not save overrides. Check the active profile and try again.")
    }

    private var selectedRegions: [ProfileOverrideSuggestions.Region] {
        regions.filter { chosen.contains($0.code) && !takenNames.contains(Self.groupName(for: $0)) }
    }

    private var allRegionsAlreadyExist: Bool {
        !regions.isEmpty && regions.allSatisfy { takenNames.contains(Self.groupName(for: $0)) }
    }

    private var createDisabledReason: String? {
        if allRegionsAlreadyExist {
            return AppLocalization.string("All detected region groups already exist in this profile.")
        }
        if selectedRegions.isEmpty {
            return AppLocalization.string("Select at least one region to create.")
        }
        return nil
    }

    private func create() {
        var overrides = tunnel.activeProfileOverrides
        // Listed in the parent in region order, after any earlier groups.
        for region in selectedRegions {
            overrides.groups.append(CustomProxyGroup(
                name: Self.groupName(for: region),
                regions: [region.code],
                mode: mode,
                parentGroup: parentGroup.isEmpty ? nil : parentGroup,
                position: .bottom
            ))
        }
        isSaving = true
        saveFailed = false
        Task {
            let saved = await tunnel.setProfileOverrides(overrides)
            isSaving = false
            if saved { dismiss() } else { saveFailed = true }
        }
    }
}

// MARK: - Hidden nodes

struct HiddenNodesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var tunnel: TunnelManager

    @State private var keywords: [String] = []
    @State private var draft = ""
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var requestsCancel = false

    private var effectiveKeywords: [String] {
        var merged = keywords
        for word in CustomProxyGroupSheet.keywords(draft)
            where !merged.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) {
            merged.append(word)
        }
        return merged
    }

    private var hasChanges: Bool {
        effectiveKeywords != tunnel.activeProfileOverrides.hiddenNodeKeywords
    }

    private var nodes: [String] { tunnel.activeProfileNodeNames }

    private var hidden: [String] {
        let lowered = effectiveKeywords.map { $0.lowercased() }
        return nodes.filter { node in lowered.contains { node.lowercased().contains($0) } }
    }

    private var suggestions: [String] {
        ProfileOverrideSuggestions.noticeKeywords(in: nodes).filter { candidate in
            !effectiveKeywords.contains { $0.caseInsensitiveCompare(candidate) == .orderedSame }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "eye.slash",
                title: AppLocalization.string("Hide nodes"),
                subtitle: AppLocalization.string("Nodes whose names contain these words leave every group. The subscription itself is not changed."),
                tint: AppSection.proxies.tileColor
            )

            ScrollView {
                VStack(alignment: .leading, spacing: AetherVisual.s4) {
                    VStack(alignment: .leading, spacing: AetherVisual.s3) {
                        HStack(spacing: AetherVisual.s2) {
                            TextField(AppLocalization.string("Add a word, e.g. Expire"), text: $draft)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit(addDraft)
                                .accessibilityLabel(AppLocalization.string("Hide nodes"))
                                .accessibilityIdentifier("hidden-nodes-field")
                            Button(AppLocalization.string("Add"), action: addDraft)
                                .aetherButton()
                                .disabled(CustomProxyGroupSheet.keywords(draft).isEmpty)
                        }
                        if !keywords.isEmpty {
                            AetherFlowLayout(spacing: AetherVisual.s1) {
                                ForEach(keywords, id: \.self) { keyword in
                                    KeywordChip(title: keyword, systemImage: "xmark") {
                                        keywords.removeAll { $0 == keyword }
                                    }
                                }
                            }
                        }
                        if !suggestions.isEmpty {
                            HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s2) {
                                Text(AppLocalization.string("Found in this profile:"))
                                    .font(.caption)
                                    .foregroundStyle(AetherVisual.secondaryText)
                                AetherFlowLayout(spacing: AetherVisual.s1) {
                                    ForEach(suggestions, id: \.self) { suggestion in
                                        KeywordChip(title: suggestion, systemImage: "plus") {
                                            if !keywords.contains(where: { $0.caseInsensitiveCompare(suggestion) == .orderedSame }) {
                                                keywords.append(suggestion)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(AetherVisual.s4)
                    .aetherPanel()

                    if hidden.isEmpty {
                        Text(effectiveKeywords.isEmpty
                             ? AppLocalization.string("No node is hidden.")
                             : AppLocalization.string("No node name contains these words."))
                            .font(.callout)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .padding(.horizontal, AetherVisual.sectionHeaderInset)
                    } else {
                        MemberPreviewList(
                            caption: AppLocalization.format("%lld nodes hidden", Int64(hidden.count)),
                            members: hidden
                        )
                    }
                }
            }
            .frame(
                minHeight: AetherVisual.sheetFormMinHeight,
                idealHeight: AetherVisual.sheetFormMinHeight + AetherVisual.s6 * 2,
                maxHeight: 360
            )

            if saveFailed {
                AetherInlineMessage(text: resolvedSaveErrorMessage)
            }

            HStack(spacing: AetherVisual.s2) {
                Spacer()
                Button(AppLocalization.string("Cancel"), role: .cancel) { requestsCancel = true }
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
                .disabled(isSaving || !hasChanges)
                .accessibilityIdentifier("hidden-nodes-save")
            }
            .controlSize(.large)
        }
        .padding(AetherVisual.dialogPadding)
        .aetherSheetFrame()
        .disabled(isSaving)
        .modifier(DiscardChangesModifier(isDirty: hasChanges, isSaving: isSaving, requested: $requestsCancel))
        .animation(AetherVisual.animation(AetherVisual.gentleSpring), value: keywords)
        .onAppear { keywords = tunnel.activeProfileOverrides.hiddenNodeKeywords }
        // A container's identifier would otherwise replace every child's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hidden-nodes-sheet")
    }

    private var resolvedSaveErrorMessage: String {
        if tunnel.profileMessageIsError, let message = tunnel.profileMessage, !message.isEmpty {
            return message
        }
        return AppLocalization.string("Could not save overrides. Check the active profile and try again.")
    }

    private func addDraft() {
        for word in CustomProxyGroupSheet.keywords(draft)
            where !keywords.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) {
            keywords.append(word)
        }
        draft = ""
    }

    private func save() {
        addDraft()
        var overrides = tunnel.activeProfileOverrides
        overrides.hiddenNodeKeywords = keywords
        isSaving = true
        saveFailed = false
        Task {
            let saved = await tunnel.setProfileOverrides(overrides)
            isSaving = false
            if saved { dismiss() } else { saveFailed = true }
        }
    }
}

// MARK: - Chained proxy

struct ChainedProxySheet: View {
    enum LandingMode: String, CaseIterable, Hashable {
        case customNode
        case existingNode
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var tunnel: TunnelManager

    let initial: ChainedProxyOverride?

    @State private var draftID: UUID
    @State private var name: String
    @State private var dialerProxy: String
    @State private var landingMode: LandingMode
    @State private var existingNodeName: String
    @State private var customNode: AetherNode
    @State private var portText: String
    @State private var allowedIPsText: String
    @State private var parentGroup: String
    @State private var position: CustomProxyGroup.Position
    @State private var cachedProfileNodes: [String] = []
    @State private var cachedDiagnostics: [ProfileOverrideDiagnostic] = []
    @State private var showsFullNodeEditor = false
    @State private var pasteFeedback: (message: String, isError: Bool)?
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var saveErrorMessage: String?
    @State private var requestsCancel = false
    @State private var confirmsDelete = false

    private static let noParent = ""

    init(initial: ChainedProxyOverride? = nil, defaultParent: String? = nil) {
        self.initial = initial
        _draftID = State(initialValue: initial?.id ?? UUID())
        _name = State(initialValue: initial?.name ?? "")
        _dialerProxy = State(initialValue: initial?.dialerProxy ?? "")
        _parentGroup = State(
            initialValue: initial.map { $0.parentGroup ?? Self.noParent } ?? defaultParent ?? Self.noParent
        )
        _position = State(initialValue: initial?.position ?? .top)

        switch initial?.target {
        case let .existingNode(targetName):
            _landingMode = State(initialValue: .existingNode)
            _existingNodeName = State(initialValue: targetName)
            let seed = Self.defaultCustomNode()
            _customNode = State(initialValue: seed)
            _portText = State(initialValue: String(seed.port))
            _allowedIPsText = State(initialValue: "0.0.0.0/0, ::/0")
        case let .customNode(node):
            _landingMode = State(initialValue: .customNode)
            _existingNodeName = State(initialValue: "")
            _customNode = State(initialValue: node)
            _portText = State(initialValue: String(node.port))
            _allowedIPsText = State(
                initialValue: node.allowedIPs.isEmpty
                    ? "0.0.0.0/0, ::/0"
                    : node.allowedIPs.joined(separator: ", ")
            )
        case nil:
            _landingMode = State(initialValue: .customNode)
            _existingNodeName = State(initialValue: "")
            let seed = Self.defaultCustomNode()
            _customNode = State(initialValue: seed)
            _portText = State(initialValue: String(seed.port))
            _allowedIPsText = State(initialValue: "0.0.0.0/0, ::/0")
        }
    }

    private static func defaultCustomNode() -> AetherNode {
        AetherNode(
            name: "Landing Node",
            protocolID: .socks5,
            server: "",
            port: 1080,
            tls: .init(enabled: false)
        )
    }

    private var syncedCustomNode: AetherNode {
        var copy = customNode
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.name = trimmedName.isEmpty ? "Landing Node" : trimmedName
        copy.server = copy.server.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsedPort = UInt16(portText.trimmingCharacters(in: .whitespacesAndNewlines)), parsedPort > 0 {
            copy.port = parsedPort
        } else {
            copy.port = 0
        }
        if copy.protocolID == .wireGuard {
            copy.privateKey = copy.privateKey.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.publicKey = copy.publicKey.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.localAddress = copy.localAddress.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.allowedIPs = allowedIPsText
                .split(whereSeparator: { $0 == "," || $0.isNewline })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        return copy
    }

    private var candidate: ChainedProxyOverride {
        let target: ChainedProxyOverride.Target = switch landingMode {
        case .customNode:
            .customNode(syncedCustomNode)
        case .existingNode:
            .existingNode(name: existingNodeName)
        }
        return ChainedProxyOverride(
            id: draftID,
            name: name,
            dialerProxy: dialerProxy,
            target: target,
            parentGroup: parentGroup == Self.noParent ? nil : parentGroup,
            position: position
        )
    }

    private var proposed: Result<ProfileOverride, Error> {
        Result {
            if landingMode == .customNode {
                guard let parsedPort = UInt16(portText.trimmingCharacters(in: .whitespacesAndNewlines)), parsedPort > 0 else {
                    throw AetherNodeValidationError.invalidField("Port")
                }
                _ = parsedPort
                var nodeToValidate = syncedCustomNode
                nodeToValidate.dialerProxy = nil
                _ = try nodeToValidate.validated()
            }
            var overrides = tunnel.activeProfileOverrides
            let item = try candidate.validated()
            if let initial, let index = overrides.chainedProxies.firstIndex(where: { $0.id == initial.id }) {
                overrides.chainedProxies[index] = item
            } else {
                overrides.chainedProxies.append(item)
            }
            return try overrides.validated()
        }
    }

    private var diagnosticsForCandidate: [ProfileOverrideDiagnostic] {
        cachedDiagnostics
    }

    private var profileGroups: [String] {
        let standalone = tunnel.standaloneChainedProxyGroupName
        let grandParent = tunnel.customProxyGroup(named: parentGroup)?.parentGroup
        return (tunnel.activeProfileSummary?.proxyGroups ?? [])
            .map(\.name)
            .filter { $0 != parentGroup && $0 != standalone && $0 != grandParent }
    }

    private var profileNodes: [String] {
        cachedProfileNodes
    }

    private func refreshChainedNodeInventory() {
        let editingName = initial?.name
        cachedProfileNodes = ProfileOverrideCompiler.availableProxyNames(
            in: tunnel.activeProfile?.yaml ?? "",
            proxyOverride: tunnel.activeProfileOverrides,
            globalOverride: tunnel.loadGlobalProfileOverride(),
            additionalProviderNodes: (tunnel.activeProfileSummary?.proxies ?? []).map(\.name)
        )
        .filter { $0 != editingName }
    }

    private func recomputeChainedDiagnosticsNow() {
        guard case let .success(overrides) = proposed,
              let result = tunnel.activeOverrideResult(overrides) else {
            cachedDiagnostics = []
            return
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        cachedDiagnostics = result.diagnostics.filter { diagnostic in
            switch diagnostic {
            case let .nameConflict(group):
                return group == trimmed
            case let .dialerProxyMissing(chainedProxy, _),
                 let .targetNodeMissing(chainedProxy, _):
                return chainedProxy == trimmed
            case .parentGroupMissing, .noMatchingNodes, .groupNotEditable, .unsupportedProfileLayout,
                 .invalidYAMLMixin, .jsScriptFailed, .jsScriptTimedOut, .overrideOutputRejected:
                return false
            }
        }
    }

    private var parentOptions: [String] {
        let standalone = tunnel.standaloneChainedProxyGroupName
        return (tunnel.activeProfileSummary?.proxyGroups ?? [])
            .filter {
                $0.strategy.caseInsensitiveCompare("select") == .orderedSame
                    && $0.name != standalone
            }
            .map(\.name)
    }

    private var hasChanges: Bool {
        guard let initial else {
            return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !customNode.server.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return candidate != initial
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "link.badge.plus",
                title: initial == nil
                    ? AppLocalization.string("New chained proxy")
                    : AppLocalization.string("Edit chained proxy"),
                subtitle: AppLocalization.string("Route traffic through a first-hop proxy or group before reaching the landing node, while keeping your subscription untouched."),
                tint: AppSection.proxies.tileColor
            )

            ScrollView {
                VStack(alignment: .leading, spacing: AetherVisual.s4) {
                    chainDiagramCard
                    firstHopSection
                    secondHopSection
                    placementSection
                    statusSection
                }
            }
            .frame(
                minHeight: AetherVisual.sheetFormMinHeight,
                idealHeight: AetherVisual.sheetFormIdealHeight,
                maxHeight: AetherVisual.sheetFormMaxHeight
            )

            if saveFailed {
                AetherInlineMessage(text: resolvedSaveErrorMessage)
            }

            footer
        }
        .padding(AetherVisual.dialogPadding)
        .aetherLargeSheetFrame()
        .animation(AetherVisual.animation(AetherVisual.gentleSpring), value: landingMode)
        .animation(AetherVisual.animation(AetherVisual.gentleSpring), value: parentGroup)
        .disabled(isSaving)
        .modifier(DiscardChangesModifier(isDirty: hasChanges, isSaving: isSaving, requested: $requestsCancel))
        .onAppear {
            refreshChainedNodeInventory()
            seedDefaultSelectionsIfNeeded()
            recomputeChainedDiagnosticsNow()
        }
        .onChange(of: tunnel.activeProfile?.yaml) { _, _ in
            refreshChainedNodeInventory()
            recomputeChainedDiagnosticsNow()
        }
        .task(id: candidate) {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            recomputeChainedDiagnosticsNow()
        }
        .onChange(of: parentGroup) { _, newParent in
            if !newParent.isEmpty, dialerProxy == newParent {
                dialerProxy = defaultDialerProxy(forParent: newParent)
            }
        }
        .sheet(isPresented: $showsFullNodeEditor) {
            let previousSyncedName = syncedCustomNode.name
            ManualNodeEditorSheet(
                initialNode: syncedCustomNode,
                save: { updated in
                    customNode = updated
                    portText = String(updated.port)
                    allowedIPsText = updated.allowedIPs.isEmpty
                        ? "0.0.0.0/0, ::/0"
                        : updated.allowedIPs.joined(separator: ", ")
                    if updated.name != previousSyncedName, updated.name != "Landing Node" {
                        name = updated.name
                    } else if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                              updated.name != "Landing Node" {
                        name = updated.name
                    }
                    return true
                }
            )
            .environmentObject(tunnel)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chained-proxy-sheet")
    }

    private var resolvedSaveErrorMessage: String {
        if let saveErrorMessage, !saveErrorMessage.isEmpty {
            return saveErrorMessage
        }
        if tunnel.profileMessageIsError, let message = tunnel.profileMessage, !message.isEmpty {
            return message
        }
        return AppLocalization.string("Could not save overrides. Check the active profile and try again.")
    }

    private var chainDiagramCard: some View {
        HStack(alignment: .center, spacing: AetherVisual.s2) {
            chainHopStep(
                symbol: "laptopcomputer",
                tint: .gray,
                label: AppLocalization.string("This Mac"),
                value: AppLocalization.string("Local apps")
            )
            chainDiagramArrow(systemImage: "arrow.right")
            chainHopStep(
                symbol: "bolt.horizontal.fill",
                tint: AppSection.proxies.tileColor,
                label: AppLocalization.string("First hop (entry)"),
                value: dialerProxy.isEmpty ? "—" : dialerProxy
            )
            chainDiagramArrow(systemImage: "arrow.right")
            chainHopStep(
                symbol: "globe",
                tint: AetherVisual.manualNodesTint,
                label: AppLocalization.string("Second hop (landing)"),
                value: secondHopSummary
            )
        }
        .padding(AetherVisual.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aetherPanel()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chained-proxy-flow-diagram")
    }

    private func chainDiagramArrow(systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.caption.weight(.bold))
            .foregroundStyle(AetherVisual.tertiaryText)
            .accessibilityHidden(true)
    }

    private func chainHopStep(
        symbol: String,
        tint: Color,
        label: String,
        value: String
    ) -> some View {
        HStack(spacing: AetherVisual.s2) {
            AetherIconTile(symbol: symbol, color: tint, size: AetherVisual.rowTileSize)
            VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                Text(verbatim: label)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                Text(verbatim: value)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var secondHopSummary: String {
        switch landingMode {
        case .customNode:
            let host = customNode.server.trimmingCharacters(in: .whitespacesAndNewlines)
            if host.isEmpty {
                return customNode.protocolID.displayName
            }
            return "\(customNode.protocolID.displayName) · \(host)"
        case .existingNode:
            return existingNodeName.isEmpty ? "—" : existingNodeName
        }
    }

    private var firstHopSection: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSectionHeader(title: AppLocalization.string("Step 1 · First hop (entry proxy)"))
            VStack(spacing: 0) {
                OverrideFormRow(AppLocalization.string("Dial through")) {
                    Picker(AppLocalization.string("Dial through"), selection: $dialerProxy) {
                        if !dialerProxy.isEmpty,
                           !profileGroups.contains(dialerProxy),
                           !profileNodes.contains(dialerProxy) {
                            Text(AppLocalization.format("%@ (not in this profile)", dialerProxy)).tag(dialerProxy)
                        }
                        if !profileGroups.isEmpty {
                            Section(AppLocalization.string("Proxy groups")) {
                                ForEach(profileGroups, id: \.self) { groupName in
                                    Text(verbatim: groupName).tag(groupName)
                                }
                            }
                        }
                        if !profileNodes.isEmpty {
                            Section(AppLocalization.string("Nodes")) {
                                ForEach(profileNodes, id: \.self) { nodeName in
                                    Text(verbatim: nodeName).tag(nodeName)
                                }
                            }
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 280, alignment: .trailing)
                    .accessibilityIdentifier("chained-proxy-dialer-picker")
                }
            }
            .aetherPanel()
        }
    }

    private var secondHopSection: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSectionHeader(title: AppLocalization.string("Step 2 · Second hop (landing node)"))
            VStack(spacing: 0) {
                OverrideFormRow(AppLocalization.string("Landing source")) {
                    AetherSegmentedPicker(
                        selection: $landingMode,
                        options: [
                            .init(value: .customNode, title: AppLocalization.string("External node")),
                            .init(value: .existingNode, title: AppLocalization.string("Node in profile")),
                        ],
                        accessibilityLabel: AppLocalization.string("Landing source"),
                        accessibilityIdentifier: "chained-proxy-landing-mode"
                    )
                    .fixedSize()
                }
                Divider().padding(.leading, AetherVisual.s4)

                switch landingMode {
                case .customNode:
                    customLandingFields
                case .existingNode:
                    OverrideFormRow(AppLocalization.string("Target node")) {
                        Picker(AppLocalization.string("Target node"), selection: $existingNodeName) {
                            if !existingNodeName.isEmpty, !profileNodes.contains(existingNodeName) {
                                Text(AppLocalization.format("%@ (not in this profile)", existingNodeName)).tag(existingNodeName)
                            }
                            ForEach(profileNodes, id: \.self) { nodeName in
                                Text(verbatim: nodeName).tag(nodeName)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 280, alignment: .trailing)
                        .accessibilityIdentifier("chained-proxy-existing-node-picker")
                    }
                }
            }
            .aetherPanel()

            if let pasteFeedback {
                if pasteFeedback.isError {
                    AetherInlineMessage(
                        text: pasteFeedback.message,
                        kind: .warning,
                        isCompact: true
                    )
                    .padding(.horizontal, AetherVisual.sectionHeaderInset)
                } else {
                    Label(pasteFeedback.message, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(AetherReadableTint(color: .green))
                        .padding(.horizontal, AetherVisual.sectionHeaderInset)
                }
            }
        }
    }

    @ViewBuilder
    private var customLandingFields: some View {
        OverrideFormRow(AppLocalization.string("Protocol")) {
            Picker(
                AppLocalization.string("Protocol"),
                selection: Binding(
                    get: { customNode.protocolID },
                    set: { newProtocol in
                        guard customNode.protocolID != newProtocol else { return }
                        customNode.protocolID = newProtocol
                        applyProtocolDefaults(for: newProtocol)
                    }
                )
            ) {
                ForEach(AetherNodeProtocol.allCases, id: \.self) { protocolID in
                    Text(verbatim: protocolID.displayName).tag(protocolID)
                }
            }
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("chained-proxy-protocol-picker")
        }
        Divider().padding(.leading, AetherVisual.s4)
        OverrideFormRow(AppLocalization.string("Server")) {
            TextField(AppLocalization.string("Host or IP address"), text: $customNode.server)
                .overrideInputField()
                .accessibilityLabel(AppLocalization.string("Server"))
                .accessibilityIdentifier("chained-proxy-server-field")
        }
        Divider().padding(.leading, AetherVisual.s4)
        OverrideFormRow(AppLocalization.string("Port")) {
            TextField(AppLocalization.string("Port"), text: $portText)
                .overrideInputField()
                .monospacedDigit()
                .accessibilityLabel(AppLocalization.string("Port"))
                .accessibilityIdentifier("chained-proxy-port-field")
        }
        Divider().padding(.leading, AetherVisual.s4)
        quickCredentialsRows
        Divider().padding(.leading, AetherVisual.s4)
        HStack(spacing: AetherVisual.s2) {
            Button {
                pasteShareLinkFromClipboard()
            } label: {
                Label(AppLocalization.string("Paste Node Link"), systemImage: "doc.on.clipboard")
            }
            .aetherButton()
            .controlSize(.small)
            .accessibilityIdentifier("chained-proxy-paste-link")

            Spacer(minLength: AetherVisual.s2)

            Button {
                showsFullNodeEditor = true
            } label: {
                Label(AppLocalization.string("TLS & Transport…"), systemImage: "slider.horizontal.3")
            }
            .aetherButton()
            .controlSize(.small)
            .accessibilityIdentifier("chained-proxy-advanced-editor")
        }
        .padding(.horizontal, AetherVisual.s4)
        .frame(minHeight: AetherVisual.compactRowHeight)
    }

    @ViewBuilder
    private var quickCredentialsRows: some View {
        switch customNode.protocolID {
        case .http, .socks5, .naive:
            OverrideFormRow(AppLocalization.string("Username (optional)")) {
                TextField(AppLocalization.string("Username (optional)"), text: $customNode.username)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Username (optional)"))
                    .accessibilityIdentifier("chained-proxy-username-field")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Password (optional)")) {
                SecureField(AppLocalization.string("Password (optional)"), text: $customNode.password)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Password (optional)"))
                    .accessibilityIdentifier("chained-proxy-password-field")
            }
        case .vmess, .vless:
            OverrideFormRow(AppLocalization.string("UUID")) {
                SecureField(AppLocalization.string("UUID"), text: $customNode.uuid)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("UUID"))
                    .accessibilityIdentifier("chained-proxy-uuid-field")
            }
        case .shadowsocks, .shadowsocksR:
            OverrideFormRow(AppLocalization.string("Cipher")) {
                TextField(AppLocalization.string("Cipher"), text: $customNode.cipher)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Cipher"))
                    .accessibilityIdentifier("chained-proxy-cipher")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Password")) {
                SecureField(AppLocalization.string("Password"), text: $customNode.password)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Password"))
                    .accessibilityIdentifier("chained-proxy-password-field")
            }
        case .trojan, .hysteria, .hysteria2, .anyTLS, .snell:
            OverrideFormRow(AppLocalization.string("Password")) {
                SecureField(AppLocalization.string("Password"), text: $customNode.password)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Password"))
                    .accessibilityIdentifier("chained-proxy-password-field")
            }
        case .tuic, .juicity:
            OverrideFormRow(AppLocalization.string("UUID")) {
                SecureField(AppLocalization.string("UUID"), text: $customNode.uuid)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("UUID"))
                    .accessibilityIdentifier("chained-proxy-uuid-field")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Password")) {
                SecureField(AppLocalization.string("Password"), text: $customNode.password)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Password"))
                    .accessibilityIdentifier("chained-proxy-password-field")
            }
        case .mieru, .ssh:
            OverrideFormRow(AppLocalization.string("Username")) {
                TextField(AppLocalization.string("Username"), text: $customNode.username)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Username"))
                    .accessibilityIdentifier("chained-proxy-username-field")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Password")) {
                SecureField(AppLocalization.string("Password"), text: $customNode.password)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Password"))
                    .accessibilityIdentifier("chained-proxy-password-field")
            }
        case .wireGuard:
            OverrideFormRow(AppLocalization.string("Private key")) {
                SecureField(AppLocalization.string("Private key"), text: $customNode.privateKey)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Private key"))
                    .accessibilityIdentifier("chained-proxy-wireguard-private-key")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Peer public key")) {
                TextField(AppLocalization.string("Peer public key"), text: $customNode.publicKey)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Peer public key"))
                    .accessibilityIdentifier("chained-proxy-wireguard-public-key")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Local IPv4 CIDR")) {
                TextField(AppLocalization.string("Local IPv4 CIDR"), text: $customNode.localAddress)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Local IPv4 CIDR"))
                    .accessibilityIdentifier("chained-proxy-wireguard-local-address")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Allowed IPs")) {
                TextField(AppLocalization.string("Allowed IPs"), text: $allowedIPsText)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Allowed IPs"))
                    .accessibilityIdentifier("chained-proxy-wireguard-allowed-ips")
            }
        case .shadowQUIC:
            OverrideFormRow(AppLocalization.string("Username")) {
                TextField(AppLocalization.string("Username"), text: $customNode.username)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Username"))
                    .accessibilityIdentifier("chained-proxy-username-field")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Password")) {
                SecureField(AppLocalization.string("Password"), text: $customNode.password)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Password"))
                    .accessibilityIdentifier("chained-proxy-password-field")
            }
            Divider().padding(.leading, AetherVisual.s4)
            OverrideFormRow(AppLocalization.string("Server name (SNI)")) {
                TextField(AppLocalization.string("Server name (SNI)"), text: $customNode.tls.serverName)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Server name (SNI)"))
                    .accessibilityIdentifier("chained-proxy-sni-field")
            }
        case .masque:
            OverrideFormRow(AppLocalization.string("Server name (SNI)")) {
                TextField(AppLocalization.string("Server name (SNI)"), text: $customNode.tls.serverName)
                    .overrideInputField()
                    .accessibilityLabel(AppLocalization.string("Server name (SNI)"))
                    .accessibilityIdentifier("chained-proxy-sni-field")
            }
        }
    }

    private var placementSection: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSectionHeader(title: AppLocalization.string("Name & group placement"))
            VStack(spacing: 0) {
                OverrideFormRow(AppLocalization.string("Name")) {
                    TextField(AppLocalization.string("e.g. 🇺🇸 US Static Residential"), text: $name)
                        .overrideInputField()
                        .accessibilityLabel(AppLocalization.string("Name"))
                        .accessibilityIdentifier("chained-proxy-name-field")
                }
                Divider().padding(.leading, AetherVisual.s4)
                OverrideFormRow(AppLocalization.string("Show in")) {
                    Picker(AppLocalization.string("Show in"), selection: $parentGroup) {
                        ForEach(parentOptions, id: \.self) { Text(verbatim: $0).tag($0) }
                        if parentGroup != Self.noParent, !parentOptions.contains(parentGroup) {
                            Text(AppLocalization.format("%@ (not in this profile)", parentGroup)).tag(parentGroup)
                        }
                        Text(AppLocalization.string("Standalone \"Chained Proxies\" group")).tag(Self.noParent)
                    }
                    .labelsHidden()
                    .frame(maxWidth: 280, alignment: .trailing)
                    .accessibilityIdentifier("chained-proxy-parent")
                }
                if parentGroup != Self.noParent {
                    Divider().padding(.leading, AetherVisual.s4)
                    OverrideFormRow(AppLocalization.string("Position")) {
                        AetherSegmentedPicker(
                            selection: $position,
                            options: [
                                .init(value: .top, title: AppLocalization.string("First")),
                                .init(value: .bottom, title: AppLocalization.string("Last")),
                            ],
                            accessibilityLabel: AppLocalization.string("Position")
                        )
                        .fixedSize()
                    }
                    .transition(.opacity)
                }
            }
            .aetherPanel()
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        switch proposed {
        case let .failure(error) where hasChanges:
            AetherInlineMessage(text: error.overrideMessage, kind: .warning, isCompact: true)
                .padding(.horizontal, AetherVisual.sectionHeaderInset)
        case .failure:
            EmptyView()
        case .success:
            if diagnosticsForCandidate.contains(where: {
                if case .nameConflict = $0 { return true }
                return false
            }) {
                AetherInlineMessage(
                    text: AppLocalization.string("A node or group in this profile already has this name."),
                    kind: .warning,
                    isCompact: true
                )
                .padding(.horizontal, AetherVisual.sectionHeaderInset)
            } else if diagnosticsForCandidate.contains(where: {
                if case .dialerProxyMissing = $0 { return true }
                if case .targetNodeMissing = $0 { return true }
                return false
            }) {
                AetherInlineMessage(
                    text: AppLocalization.string("The chosen first-hop or target node is not in the current profile."),
                    kind: .warning,
                    isCompact: true
                )
                .padding(.horizontal, AetherVisual.sectionHeaderInset)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: AetherVisual.s2) {
            if initial != nil {
                Button(AppLocalization.string("Delete Chained Proxy"), role: .destructive) {
                    confirmsDelete = true
                }
                .aetherButton()
                .accessibilityIdentifier("chained-proxy-delete")
                .confirmationDialog(
                    AppLocalization.format("Delete the chained proxy %@?", initial?.name ?? ""),
                    isPresented: $confirmsDelete
                ) {
                    Button(AppLocalization.string("Delete Chained Proxy"), role: .destructive) { delete() }
                        .accessibilityIdentifier("chained-proxy-confirm-delete")
                } message: {
                    Text(AppLocalization.string("Groups that list it no longer do. The subscription itself is not changed."))
                }
            }
            Spacer()
            Button(AppLocalization.string("Cancel"), role: .cancel) { requestsCancel = true }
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
            .accessibilityIdentifier("chained-proxy-save")
        }
        .controlSize(.large)
    }

    private var canSave: Bool {
        guard case .success = proposed else { return false }
        let hasConflict = diagnosticsForCandidate.contains {
            if case .nameConflict = $0 { return true }
            return false
        }
        return !hasConflict && hasChanges
    }

    private func defaultDialerProxy(forParent parent: String) -> String {
        let standalone = tunnel.standaloneChainedProxyGroupName
        let grandParent = tunnel.customProxyGroup(named: parent)?.parentGroup
        let groups = (tunnel.activeProfileSummary?.proxyGroups ?? [])
            .map(\.name)
            .filter { $0 != parent && $0 != standalone && $0 != grandParent }
        if let firstGroup = groups.first {
            return firstGroup
        }
        if !parent.isEmpty,
           let selected = tunnel.proxySelections[parent]?.selectedMember,
           profileNodes.contains(selected),
           InitialProxySelectionPolicy.isRouteCandidate(selected) {
            return selected
        }
        return profileNodes.first(where: InitialProxySelectionPolicy.isRouteCandidate)
            ?? profileNodes.first
            ?? ""
    }

    private func seedDefaultSelectionsIfNeeded() {
        if initial == nil, parentGroup == Self.noParent, let firstParent = parentOptions.first {
            parentGroup = firstParent
        }
        if initial == nil, dialerProxy.isEmpty {
            dialerProxy = defaultDialerProxy(forParent: parentGroup)
        }
        if initial == nil, existingNodeName.isEmpty {
            existingNodeName = profileNodes.first {
                $0 != dialerProxy && InitialProxySelectionPolicy.isRouteCandidate($0)
            } ?? profileNodes.first { $0 != dialerProxy } ?? profileNodes.first ?? ""
        }
    }

    private func applyProtocolDefaults(for protocolID: AetherNodeProtocol) {
        customNode.transport.kind = .tcp
        switch protocolID {
        case .http:
            customNode.tls.enabled = false
            portText = "8080"
        case .socks5:
            customNode.tls.enabled = false
            portText = "1080"
        case .shadowsocks:
            customNode.tls.enabled = false
            customNode.cipher = customNode.cipher.isEmpty ? "aes-128-gcm" : customNode.cipher
            portText = "8388"
        case .shadowsocksR:
            customNode.tls.enabled = false
            customNode.cipher = customNode.cipher.isEmpty ? "aes-256-cfb" : customNode.cipher
            customNode.ssrProtocol = customNode.ssrProtocol.isEmpty ? "origin" : customNode.ssrProtocol
            customNode.ssrObfs = customNode.ssrObfs.isEmpty ? "plain" : customNode.ssrObfs
            portText = "8388"
        case .snell:
            customNode.tls.enabled = false
            customNode.snellVersion = customNode.snellVersion ?? 4
            portText = "6160"
        case .mieru:
            customNode.tls.enabled = false
            customNode.mieruTransport = customNode.mieruTransport.isEmpty ? "TCP" : customNode.mieruTransport
            portText = "8443"
        case .ssh:
            customNode.tls.enabled = false
            portText = "22"
        case .wireGuard:
            customNode.tls.enabled = false
            if allowedIPsText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                allowedIPsText = "0.0.0.0/0, ::/0"
            }
            if customNode.allowedIPs.isEmpty {
                customNode.allowedIPs = ["0.0.0.0/0", "::/0"]
            }
            portText = "51820"
        default:
            customNode.tls.enabled = [
                .vmess, .vless, .trojan, .hysteria, .hysteria2, .tuic, .anyTLS, .shadowQUIC,
                .naive, .juicity, .masque,
            ].contains(protocolID)
            portText = "443"
        }
    }

    private func pasteShareLinkFromClipboard() {
        guard let raw = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            pasteFeedback = (
                AppLocalization.string("Clipboard is empty. Copy a vless://, ss://, hy2:// or socks5:// link first."),
                true
            )
            return
        }
        do {
            let parsed = try SubscriptionPayloadNormalizer.nodes(fromShareText: raw)
            guard let first = parsed.nodes.first else {
                pasteFeedback = (
                    AppLocalization.string("No valid node link was found in the clipboard."),
                    true
                )
                return
            }
            var imported = first
            imported.dialerProxy = nil
            customNode = imported
            portText = String(imported.port)
            allowedIPsText = imported.allowedIPs.isEmpty
                ? "0.0.0.0/0, ::/0"
                : imported.allowedIPs.joined(separator: ", ")
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                name = imported.name
            }
            pasteFeedback = (
                AppLocalization.format(
                    "Filled %@ (%@:%lld) from clipboard.",
                    imported.protocolID.displayName,
                    imported.server,
                    Int64(imported.port)
                ),
                false
            )
        } catch {
            pasteFeedback = (
                AppLocalization.string("No valid node link was found in the clipboard."),
                true
            )
        }
    }

    private func save() {
        saveFailed = false
        saveErrorMessage = nil
        recomputeChainedDiagnosticsNow()
        if diagnosticsForCandidate.contains(where: {
            if case .nameConflict = $0 { return true }
            return false
        }) {
            saveErrorMessage = AppLocalization.string("A node or group in this profile already has this name.")
            saveFailed = true
            return
        }
        guard case let .success(overrides) = proposed else { return }
        isSaving = true
        Task {
            let saved = await tunnel.setProfileOverrides(overrides)
            isSaving = false
            if saved { dismiss() } else { saveFailed = true }
        }
    }

    private func delete() {
        guard let initial else { return }
        var overrides = tunnel.activeProfileOverrides
        overrides.chainedProxies.removeAll { $0.id == initial.id }
        saveFailed = false
        saveErrorMessage = nil
        isSaving = true
        Task {
            let saved = await tunnel.setProfileOverrides(overrides)
            isSaving = false
            if saved { dismiss() } else { saveFailed = true }
        }
    }
}

// MARK: - Shared pieces

/// A grouped-card row: the name leading, the control trailing.
private struct OverrideFormRow<Control: View>: View {
    let title: String
    let control: Control

    init(_ title: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.control = control()
    }

    var body: some View {
        HStack(spacing: AetherVisual.s3) {
            Text(verbatim: title)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: AetherVisual.s3)
            control
        }
        .padding(.horizontal, AetherVisual.s4)
        .frame(minHeight: AetherVisual.compactRowHeight)
    }
}

private extension View {
    func overrideInputField() -> some View {
        textFieldStyle(.roundedBorder)
            .frame(maxWidth: 280)
    }
}

private struct RegionChip: View {
    let region: ProfileOverrideSuggestions.Region
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AetherVisual.sMicro) {
                if !region.displayFlag.isEmpty {
                    Text(verbatim: region.displayFlag)
                }
                Text(AppLocalization.regionName(region.code))
                Text(verbatim: "\(region.nodeCount)")
                    .foregroundStyle(AetherVisual.secondaryText)
                    .monospacedDigit()
            }
            .font(.callout)
            .padding(.horizontal, AetherVisual.pillHorizontalPadding)
            .padding(.vertical, AetherVisual.pillVerticalPadding)
            .background(
                isSelected ? AetherVisual.instrumentChipSelected : AetherVisual.instrumentChipTrack,
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(isSelected ? AetherVisual.instrumentChipSelectedStroke : .clear, lineWidth: 0.5)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.aetherPressable)
        .accessibilityLabel(AppLocalization.regionName(region.code))
        .accessibilityValue(isSelected ? AppLocalization.string("On") : AppLocalization.string("Off"))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("region-chip-\(region.code)")
    }
}

private struct KeywordChip: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    private var actionAccessibilityLabel: String {
        if systemImage == "xmark" {
            return AppLocalization.format("Remove %@", title)
        }
        if systemImage == "plus" {
            return AppLocalization.format("Add %@", title)
        }
        return title
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: AetherVisual.sMicro) {
                Text(verbatim: title)
                Image(systemName: systemImage)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AetherVisual.secondaryText)
            }
            .font(.callout)
            .padding(.horizontal, AetherVisual.pillHorizontalPadding)
            .padding(.vertical, AetherVisual.pillVerticalPadding)
            .background(AetherVisual.neutralFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.aetherPressable)
        .accessibilityLabel(actionAccessibilityLabel)
    }
}

/// Up to a screenful of names with a count above them.
private struct MemberPreviewList: View {
    let caption: String
    let members: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            Text(verbatim: caption)
                .font(.callout.weight(.semibold))
                .padding(.horizontal, AetherVisual.sectionHeaderInset)
                .accessibilityIdentifier("override-preview-count")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(members.enumerated()), id: \.offset) { _, member in
                        HStack(spacing: AetherVisual.s2) {
                            AetherRegionCode(name: member)
                            Text(verbatim: member)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, AetherVisual.s3)
                        .frame(minHeight: AetherVisual.tableRowHeight)
                    }
                }
            }
            .frame(height: min(max(AetherVisual.tableRowHeight, CGFloat(members.count) * AetherVisual.tableRowHeight), 180))
            .padding(AetherVisual.listCardInset)
            .aetherPanel()
        }
    }
}

/// Every node with a checkbox and a search field.
private struct NodeChecklist: View {
    let nodes: [String]
    @Binding var selection: [String]
    @State private var search = ""

    private var missingSelected: [String] {
        let missing = selection.filter { !nodes.contains($0) }
        return search.isEmpty
            ? missing
            : missing.filter { $0.localizedCaseInsensitiveContains(search) }
    }

    private var filtered: [String] {
        search.isEmpty ? nodes : nodes.filter { $0.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSearchField(text: $search, prompt: AppLocalization.string("Search nodes"), accessibilityIdentifier: "node-checklist-search")
            if !filtered.isEmpty || !selection.isEmpty {
                HStack(spacing: AetherVisual.s2) {
                    Button(AppLocalization.string("Select All")) {
                        for node in filtered where !selection.contains(node) {
                            selection.append(node)
                        }
                    }
                    .aetherButton()
                    .controlSize(.mini)
                    .disabled(filtered.allSatisfy { selection.contains($0) })

                    Button(AppLocalization.string("Clear")) {
                        let visibleSet = Set(filtered).union(missingSelected)
                        selection.removeAll { visibleSet.contains($0) }
                    }
                    .aetherButton()
                    .controlSize(.mini)
                    .disabled(selection.isEmpty)

                    Spacer(minLength: 0)
                }
            }
            if nodes.isEmpty && missingSelected.isEmpty {
                ContentUnavailableView(
                    AppLocalization.string("No Nodes"),
                    systemImage: "point.3.connected.trianglepath.dotted"
                )
                .frame(height: 260)
                .frame(maxWidth: .infinity)
            } else if filtered.isEmpty && missingSelected.isEmpty {
                ContentUnavailableView.search(text: search)
                    .frame(height: 260)
                    .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(missingSelected, id: \.self) { missingNode in
                            Toggle(isOn: Binding(
                                get: { selection.contains(missingNode) },
                                set: { isOn in
                                    if isOn {
                                        if !selection.contains(missingNode) {
                                            selection.append(missingNode)
                                        }
                                    } else {
                                        selection.removeAll { $0 == missingNode }
                                    }
                                }
                            )) {
                                Text(AppLocalization.format("%@ (not in this profile)", missingNode))
                                    .foregroundStyle(AetherReadableTint(color: .orange))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            .toggleStyle(.checkbox)
                            .frame(minHeight: AetherVisual.tableRowHeight)
                        }
                        ForEach(filtered, id: \.self) { node in
                            Toggle(isOn: Binding(
                                get: { selection.contains(node) },
                                set: { isOn in
                                    if isOn {
                                        if !selection.contains(node) {
                                            selection.append(node)
                                        }
                                    } else {
                                        selection.removeAll { $0 == node }
                                    }
                                }
                            )) {
                                Text(verbatim: node).lineLimit(1).truncationMode(.middle)
                            }
                            .toggleStyle(.checkbox)
                            .frame(minHeight: AetherVisual.tableRowHeight)
                        }
                    }
                }
                .frame(height: 260)
            }
        }
        .padding(AetherVisual.s3)
        .frame(width: AetherVisual.overviewPopoverWidth)
        .aetherPopoverSurface()
        // A container's identifier would otherwise replace every child's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("node-checklist")
    }
}

extension ProfileOverrideError {
    /// The message in the app's language (the kit's own text is English).
    var localizedMessage: String {
        switch self {
        case .unsupportedFormat:
            AppLocalization.string("These customizations were saved by a newer version of AetherRoute.")
        case .tooManyGroups:
            AppLocalization.format("A profile can have at most %lld custom groups.", Int64(ProfileOverride.maximumGroupCount))
        case .tooManyKeywords:
            AppLocalization.format("Use at most %lld keywords.", Int64(ProfileOverride.maximumKeywordCount))
        case .tooManyNodes:
            AppLocalization.format("Pick at most %lld nodes.", Int64(ProfileOverride.maximumManualNodeCount))
        case .invalidKeyword:
            AppLocalization.string("A keyword is too long or contains control characters.")
        case .invalidGroupName:
            AppLocalization.string("Enter a name without quotes or backslashes that is not DIRECT, REJECT or GLOBAL.")
        case let .duplicateGroupName(name):
            AppLocalization.format("Another custom group is already named %@.", name)
        case .groupHasNoSource:
            AppLocalization.string("Choose regions, keywords or nodes for the group.")
        case .invalidTestURL:
            AppLocalization.string("Enter a valid http:// or https:// health-check URL.")
        case .tooManyChainedProxies:
            AppLocalization.format(
                "A profile can have at most %lld chained proxies.",
                Int64(ProfileOverride.maximumChainedProxyCount)
            )
        case .invalidChainedProxy:
            AppLocalization.string("Choose a valid first-hop dialer proxy and landing node.")
        case .chainedProxyCycle:
            AppLocalization.string("The first-hop and second-hop proxies cannot form a loop.")
        case .tooManyCustomHosts:
            AppLocalization.format(
                "A profile can have at most %lld custom host mappings.",
                Int64(ProfileOverride.maximumCustomHostCount)
            )
        case .invalidCustomHost:
            AppLocalization.string("Enter a valid domain pattern (e.g. nas.local, *.dev.internal, +.corp.example) and IPv4 or IPv6 address.")
        case let .duplicateCustomHost(domain):
            AppLocalization.format(
                "Another custom host mapping already uses %@.",
                domain
            )
        }
    }
}

extension Error {
    /// Override errors in the app's language, anything else as it reports.
    var overrideMessage: String {
        if let overrideError = self as? ProfileOverrideError {
            return overrideError.localizedMessage
        }
        if let nodeError = self as? AetherNodeValidationError {
            return nodeError.appLocalizedMessage
        }
        return localizedDescription
    }
}

extension ProfileOverrideSuggestions.Region {
    /// The flag to draw, or empty when the current system font renders a
    /// monochrome tofu placeholder instead of a full-color flag glyph.
    var displayFlag: String {
        AetherRegionFlag.displayableFlag(code: code, flag: flag) ?? ""
    }
}
