import AetherRouteKit
import AppKit
import SwiftUI

/// Read-only sheet inspecting a profile's compiled runtime YAML, original
/// imported text, and applied override summary / line diff, with search,
/// copy, and default-ON credential & address redaction.
struct ProfileYAMLPreviewSheet: View {
    private enum PreviewTab: String, CaseIterable, Hashable {
        case compiledRuntime
        case originalProfile
        case overrideChanges
        case editYAML
        case mixinAndScript
        case snapshots

        var title: String {
            switch self {
            case .compiledRuntime:
                AppLocalization.string("Compiled Runtime")
            case .originalProfile:
                AppLocalization.string("Original Profile")
            case .overrideChanges:
                AppLocalization.string("Override Changes")
            case .editYAML:
                AppLocalization.string("Edit YAML")
            case .mixinAndScript:
                AppLocalization.string("Mixin & Script")
            case .snapshots:
                AppLocalization.string("History")
            }
        }
    }

    private enum LineKind: Hashable {
        case context
        case added
        case removed
        case header
    }

    private struct PreviewLine: Identifiable, Hashable {
        let id: Int
        let number: Int?
        let text: String
        let kind: LineKind
    }

    private struct OverrideSummary {
        let customGroupCount: Int
        let chainedProxyCount: Int
        let hiddenNodeCount: Int
        let customHostCount: Int
        let scenarioPresetCount: Int
        let diagnostics: [String]
        let hasOverrides: Bool
    }

    private struct ComputedDocument {
        let compiledLines: [PreviewLine]
        let originalLines: [PreviewLine]
        let diffLines: [PreviewLine]
        let summary: OverrideSummary
        let compiledLineTotal: Int
        let originalLineTotal: Int
        let wasDiffTruncated: Bool
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var tunnel: TunnelManager

    let managed: ManagedProfile

    @State private var selectedTab: PreviewTab = .compiledRuntime
    @State private var searchText = ""
    @State private var redactSensitiveData = true
    @State private var isLoading = true
    @State private var document: ComputedDocument?
    @State private var loadTask: Task<Void, Never>?

    // Built-in YAML Editor & External Editor state
    @State private var draftYAML = ""
    @State private var showsEditDiff = false
    @State private var isSavingEdit = false
    @State private var editValidationMessage: String?
    @State private var editValidationIsError = false
    @State private var editValidationIsWarning = false
    @State private var editValidationTask: Task<Void, Never>?
    @StateObject private var externalWatcher = ExternalProfileFileWatcher()

    // YAML Mixin & JS Override Script state
    @State private var mixinEnabled = false
    @State private var mixinText = ""
    @State private var jsScriptEnabled = false
    @State private var jsScriptText = ""
    @State private var overrideDryRunMessage: String?
    @State private var overrideDryRunIsError = false
    @State private var isSavingOverrides = false

    // Version Snapshots state
    @State private var snapshots: [ProfileSnapshot] = []
    @State private var isLoadingSnapshots = false
    @State private var rollingBackSnapshotID: UUID?
    @State private var snapshotStatusMessage: String?
    @State private var snapshotStatusIsError = false

    private var currentManagedProfile: ManagedProfile {
        tunnel.profiles.first(where: { $0.id == managed.id }) ?? managed
    }

    private nonisolated static let maxRenderedDiffInputLines = 12_000
    private nonisolated static let maxDisplayedLines = 8_000

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "doc.text.magnifyingglass",
                title: AppLocalization.string("Runtime YAML & Override Diff"),
                subtitle: managed.profile.name,
                tint: AppSection.profiles.tileColor
            )

            controlsBar

            contentArea

            footerBar
        }
        .padding(AetherVisual.dialogPadding)
        .aetherLargeSheetFrame(minWidth: AetherVisual.splitSheetMinWidth)
        .onExitCommand {
            dismiss()
        }
        .onAppear {
            seedEditorsFromCurrentProfile()
            startLoading()
            loadSnapshots()
        }
        .onChange(of: redactSensitiveData) { _, _ in
            startLoading()
        }
        .onChange(of: draftYAML) { _, newValue in
            scheduleDraftValidation(newValue)
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab == .snapshots {
                loadSnapshots()
            }
        }
        .onDisappear {
            loadTask?.cancel()
            loadTask = nil
            editValidationTask?.cancel()
            editValidationTask = nil
            externalWatcher.stop()
            document = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile-yaml-preview-sheet")
    }

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            AetherSegmentedPicker(
                selection: $selectedTab,
                options: PreviewTab.allCases.map { .init(value: $0, title: $0.title) },
                accessibilityLabel: AppLocalization.string("Preview mode"),
                accessibilityIdentifier: "yaml-preview-tab-picker",
                equalSegmentWidths: false
            )

            if selectedTab == .compiledRuntime || selectedTab == .originalProfile || selectedTab == .overrideChanges {
                AetherWrapPairLayout(horizontalGap: AetherVisual.s3, verticalGap: AetherVisual.s2) {
                    Toggle(isOn: $redactSensitiveData) {
                        Text(AppLocalization.string("Redact server addresses & credentials"))
                            .font(.callout)
                    }
                    .toggleStyle(AetherRowToggleStyle())
                    .accessibilityIdentifier("yaml-preview-redact-toggle")

                    AetherSearchField(
                        text: $searchText,
                        prompt: AppLocalization.string("Filter lines"),
                        accessibilityIdentifier: "yaml-preview-search"
                    )
                    .frame(
                        minWidth: AetherVisual.searchFieldMinWidth,
                        idealWidth: AetherVisual.searchFieldWidth,
                        maxWidth: AetherVisual.searchFieldWidth
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var contentArea: some View {
        switch selectedTab {
        case .editYAML:
            editYAMLContent
        case .mixinAndScript:
            mixinAndScriptContent
        case .snapshots:
            snapshotsContent
        case .compiledRuntime, .originalProfile, .overrideChanges:
            readOnlyPreviewContent
        }
    }

    @ViewBuilder
    private var editYAMLContent: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            AetherWrapPairLayout(
                horizontalGap: AetherVisual.s2,
                verticalGap: AetherVisual.s2,
                trailingWhenStacked: true
            ) {
                AetherFlowLayout(spacing: AetherVisual.s2) {
                    if externalWatcher.isWatching {
                        Label(
                            externalWatcher.reloadCount > 0
                                ? AppLocalization.format("External editor active (%lld reloads)", Int64(externalWatcher.reloadCount))
                                : AppLocalization.string("Watching external editor…"),
                            systemImage: "arrow.triangle.2.circlepath.circle.fill"
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AetherReadableTint(color: .green))

                        Button(AppLocalization.string("Stop Watching")) {
                            externalWatcher.stop()
                        }
                        .aetherButton()
                        .controlSize(.small)
                    } else {
                        Button {
                            openInExternalEditor()
                        } label: {
                            Label(AppLocalization.string("Open in External Editor"), systemImage: "square.and.pencil")
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .accessibilityIdentifier("yaml-open-external-editor")
                    }

                    Toggle(isOn: $showsEditDiff) {
                        Text(AppLocalization.string("Diff Preview"))
                            .font(.caption)
                    }
                    .toggleStyle(.checkbox)
                }

                Button(AppLocalization.string("Save & Apply")) {
                    Task { await saveEditedYAML() }
                }
                .aetherButton(prominent: true)
                .controlSize(.small)
                .disabled(isSavingEdit || editValidationIsError || draftYAML == currentManagedProfile.profile.yaml)
                .accessibilityIdentifier("yaml-save-edited")
            }

            if let externalMsg = externalWatcher.lastStatusMessage, externalWatcher.isWatching {
                AetherInlineMessage(
                    text: externalMsg,
                    kind: externalWatcher.lastStatusIsError ? .failure : .success,
                    systemImage: externalWatcher.lastStatusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                    isCompact: true
                )
            }

            if let msg = editValidationMessage {
                AetherInlineMessage(
                    text: msg,
                    kind: editValidationIsError ? .failure : (editValidationIsWarning ? .warning : .success),
                    systemImage: editValidationIsError ? "xmark.octagon.fill" : (editValidationIsWarning ? "exclamationmark.triangle.fill" : "checkmark.seal.fill"),
                    isCompact: true
                )
            }

            if showsEditDiff {
                let diff = Self.computeDiffLines(
                    before: currentManagedProfile.profile.yaml.split(separator: "\n", omittingEmptySubsequences: false).map(String.init),
                    after: draftYAML.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
                )
                ScrollView([.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if diff.lines.isEmpty {
                            Text(AppLocalization.string("No unsaved YAML changes."))
                                .font(.callout)
                                .foregroundStyle(AetherVisual.secondaryText)
                                .padding(AetherVisual.s3)
                        } else {
                            ForEach(diff.lines) { line in
                                lineRow(line)
                            }
                        }
                    }
                    .padding(AetherVisual.s2)
                }
                .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight, maxHeight: .infinity)
                .background(
                    AetherVisual.subtleFill,
                    in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                )
            } else {
                TextEditor(text: $draftYAML)
                    .font(.system(.caption, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(AetherVisual.s2)
                    .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight, maxHeight: .infinity)
                    .background(
                        AetherVisual.subtleFill,
                        in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                            .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                    }
                    .accessibilityIdentifier("yaml-inline-editor")
            }
        }
    }

    @ViewBuilder
    private var mixinAndScriptContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AetherVisual.s4) {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    Toggle(isOn: $mixinEnabled) {
                        Text(AppLocalization.string("Enable YAML Mixin (deep merge)"))
                            .font(.callout.weight(.medium))
                    }
                    .toggleStyle(AetherRowToggleStyle())

                    Text(AppLocalization.string("Supports nested keys (dns, hosts, sniffer) and prepend-rules / append-rules."))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)

                    TextEditor(text: $mixinText)
                        .font(.system(.caption, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(AetherVisual.s2)
                        .frame(minHeight: AetherVisual.codeEditorMinHeight)
                        .background(
                            AetherVisual.subtleFill,
                            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                        }
                }

                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    Toggle(isOn: $jsScriptEnabled) {
                        Text(AppLocalization.string("Enable JavaScript Override Script"))
                            .font(.callout.weight(.medium))
                    }
                    .toggleStyle(AetherRowToggleStyle())

                    Text(AppLocalization.string("Runs main(config) in an isolated JavaScriptCore sandbox with timeout protection."))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)

                    TextEditor(text: $jsScriptText)
                        .font(.system(.caption, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(AetherVisual.s2)
                        .frame(minHeight: AetherVisual.codeEditorMinHeight)
                        .background(
                            AetherVisual.subtleFill,
                            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                        }
                }

                if let msg = overrideDryRunMessage {
                    AetherInlineMessage(
                        text: msg,
                        kind: overrideDryRunIsError ? .failure : .success,
                        systemImage: overrideDryRunIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                        isCompact: true
                    )
                }

                HStack(spacing: AetherVisual.s2) {
                    Button(AppLocalization.string("Test Run")) {
                        runMixinAndScriptDryRun()
                    }
                    .aetherButton()

                    Spacer()

                    Button(AppLocalization.string("Save Overrides")) {
                        Task { await saveMixinAndScriptOverrides() }
                    }
                    .aetherButton(prominent: true)
                    .disabled(isSavingOverrides)
                }
            }
            .padding(AetherVisual.s2)
        }
        .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight, maxHeight: .infinity)
    }

    @ViewBuilder
    private var snapshotsContent: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            if let msg = snapshotStatusMessage {
                AetherInlineMessage(
                    text: msg,
                    kind: snapshotStatusIsError ? .failure : .info,
                    systemImage: snapshotStatusIsError ? "exclamationmark.triangle.fill" : "clock.arrow.circlepath",
                    isCompact: true
                )
            }

            if isLoadingSnapshots {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight, maxHeight: .infinity)
            } else if snapshots.isEmpty {
                ContentUnavailableView {
                    Label(AppLocalization.string("No Version Snapshots Yet"), systemImage: "clock.arrow.circlepath")
                } description: {
                    Text(AppLocalization.string("AetherRoute automatically keeps the latest 5 encrypted snapshots whenever you edit YAML or refresh a subscription."))
                }
                .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight, maxHeight: .infinity)
                .background(
                    AetherVisual.subtleFill,
                    in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: AetherVisual.s2) {
                        ForEach(snapshots) { snapshot in
                            HStack(spacing: AetherVisual.s3) {
                                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                                    Text(snapshotReasonTitle(snapshot.reason))
                                        .font(.callout.weight(.medium))
                                    Text(
                                        verbatim: "\(snapshot.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(ByteCountFormatter.string(fromByteCount: Int64(snapshot.yamlByteCount), countStyle: .file))"
                                    )
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AetherVisual.secondaryText)
                                }
                                Spacer()
                                Button(AppLocalization.string("Rollback")) {
                                    Task { await performSnapshotRollback(snapshot) }
                                }
                                .aetherButton()
                                .controlSize(.small)
                                .disabled(rollingBackSnapshotID != nil)
                            }
                            .padding(AetherVisual.s3)
                            .background(
                                AetherVisual.subtleFill,
                                in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                            )
                        }
                    }
                    .padding(AetherVisual.s1)
                }
                .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private var readOnlyPreviewContent: some View {
        if isLoading || document == nil {
            VStack(spacing: AetherVisual.s3) {
                ProgressView()
                    .controlSize(.regular)
                Text(AppLocalization.string("Preparing YAML preview…"))
                    .font(.callout)
                    .foregroundStyle(AetherVisual.secondaryText)
            }
            .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight, maxHeight: .infinity)
            .background(
                AetherVisual.subtleFill,
                in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
            )
        } else if let document {
            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                if selectedTab == .overrideChanges {
                    overrideSummaryStrip(document.summary)
                    if document.wasDiffTruncated {
                        AetherInlineMessage(
                            text: AppLocalization.string("This profile is very large; line diff preview is skipped to keep the editor responsive."),
                            kind: .warning,
                            systemImage: "info.circle.fill",
                            isCompact: true
                        )
                    }
                }

                let displayed = filteredLines(in: document)
                if displayed.isEmpty {
                    ContentUnavailableView {
                        Label(
                            selectedTab == .overrideChanges && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? AppLocalization.string("No Override Differences")
                                : AppLocalization.string("No Matching Lines"),
                            systemImage: selectedTab == .overrideChanges && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? "checkmark.circle"
                                : "magnifyingglass"
                        )
                    } description: {
                        Text(
                            selectedTab == .overrideChanges && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? AppLocalization.string("The compiled runtime configuration matches the original profile.")
                                : AppLocalization.string("Try a different filter keyword or clear the search field.")
                        )
                    }
                    .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight, maxHeight: .infinity)
                    .background(
                        AetherVisual.subtleFill,
                        in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                    )
                } else {
                    ScrollView([.vertical, .horizontal]) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(displayed) { line in
                                lineRow(line)
                            }
                        }
                        .padding(AetherVisual.s3)
                    }
                    .frame(maxWidth: .infinity, minHeight: AetherVisual.sheetFormMinHeight, maxHeight: .infinity)
                    .background(
                        AetherVisual.subtleFill,
                        in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                            .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                    }
                }
            }
        }
    }

    private func overrideSummaryStrip(_ summary: OverrideSummary) -> some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherFlowLayout(spacing: AetherVisual.s2) {
                summaryChip(AppLocalization.format("%lld custom groups", Int64(summary.customGroupCount)))
                summaryChip(AppLocalization.format("%lld chained proxies", Int64(summary.chainedProxyCount)))
                summaryChip(AppLocalization.format("%lld hidden nodes", Int64(summary.hiddenNodeCount)))
                summaryChip(AppLocalization.format("%lld custom hosts", Int64(summary.customHostCount)))
                summaryChip(AppLocalization.format("%lld rule presets", Int64(summary.scenarioPresetCount)))
            }
            if !summary.diagnostics.isEmpty {
                AetherInlineMessage(
                    text: summary.diagnostics.joined(separator: " · "),
                    kind: .warning,
                    isCompact: true
                )
            }
        }
    }

    private func summaryChip(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.caption.monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)
            .padding(.horizontal, AetherVisual.pillHorizontalPadding)
            .padding(.vertical, AetherVisual.pillVerticalPadding)
            .background(AetherVisual.neutralFill, in: Capsule())
    }

    private func lineRow(_ line: PreviewLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s2) {
            if let number = line.number {
                Text(verbatim: String(number))
                    .font(.system(.caption2, design: .monospaced).monospacedDigit())
                    .foregroundStyle(AetherVisual.tertiaryText)
                    .frame(minWidth: 36, alignment: .trailing)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityHidden(true)
            }
            Text(verbatim: line.text)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(foregroundStyle(for: line.kind))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .textSelection(.enabled)
        }
        .padding(.horizontal, AetherVisual.s1)
        .padding(.vertical, AetherVisual.sMicro)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(backgroundStyle(for: line.kind))
    }

    private func foregroundStyle(for kind: LineKind) -> AnyShapeStyle {
        switch kind {
        case .context:
            AnyShapeStyle(.primary)
        case .added:
            AnyShapeStyle(AetherReadableTint(color: .green))
        case .removed:
            AnyShapeStyle(AetherReadableTint(color: .red))
        case .header:
            AnyShapeStyle(AetherReadableTint(color: .blue))
        }
    }

    private func backgroundStyle(for kind: LineKind) -> Color {
        switch kind {
        case .context:
            .clear
        case .added:
            AetherVisual.tintWash(.green)
        case .removed:
            AetherVisual.tintWash(.red)
        case .header:
            AetherVisual.tintWash(.blue)
        }
    }

    private var footerBar: some View {
        HStack(spacing: AetherVisual.s2) {
            if let document {
                let displayed = filteredLines(in: document)
                Text(lineCountStatus(displayedCount: displayed.count, document: document))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AetherVisual.secondaryText)
            }

            Spacer(minLength: AetherVisual.s2)

            AetherCopyButton(
                title: Text(AppLocalization.string("Copy")),
                copiedTitle: Text(AppLocalization.string("Copied"))
            ) {
                let text = copyableText()
                NSPasteboard.general.clearContents()
                return NSPasteboard.general.setString(text, forType: .string)
            }
            .aetherButton()
            .disabled(document == nil || isLoading)
            .accessibilityIdentifier("yaml-preview-copy")

            Button(AppLocalization.string("Done")) {
                dismiss()
            }
            .aetherButton(prominent: true)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("yaml-preview-done")
        }
        .controlSize(.large)
    }

    private func lineCountStatus(displayedCount: Int, document: ComputedDocument) -> String {
        let totalForTab: Int = switch selectedTab {
        case .compiledRuntime: document.compiledLineTotal
        case .originalProfile: document.originalLineTotal
        case .overrideChanges: document.diffLines.count
        case .editYAML: draftYAML.split(separator: "\n", omittingEmptySubsequences: false).count
        case .mixinAndScript: 0
        case .snapshots: snapshots.count
        }
        if selectedTab == .snapshots {
            return AppLocalization.format("%lld snapshots", Int64(snapshots.count))
        }
        if selectedTab == .mixinAndScript {
            return AppLocalization.string("Mixin & Script")
        }
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if totalForTab > Self.maxDisplayedLines && selectedTab != .overrideChanges {
                return AppLocalization.format("Showing %lld of %lld lines", Int64(displayedCount), Int64(totalForTab))
            }
            return AppLocalization.format("%lld lines", Int64(displayedCount))
        }
        return AppLocalization.format("%lld matching lines", Int64(displayedCount))
    }

    private func filteredLines(in document: ComputedDocument) -> [PreviewLine] {
        let source: [PreviewLine] = switch selectedTab {
        case .compiledRuntime: document.compiledLines
        case .originalProfile: document.originalLines
        case .overrideChanges: document.diffLines
        case .editYAML, .mixinAndScript, .snapshots: document.compiledLines
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return source }
        return source.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    private func seedEditorsFromCurrentProfile() {
        let current = currentManagedProfile.profile
        draftYAML = current.yaml
        mixinEnabled = current.overrides?.isYAMLMixinEnabled ?? false
        mixinText = current.overrides?.yamlMixin ?? """
        # Example YAML Mixin
        # prepend-rules:
        #   - DOMAIN-SUFFIX,example.com,DIRECT
        """
        jsScriptEnabled = current.overrides?.isJSOverrideScriptEnabled ?? false
        jsScriptText = current.overrides?.jsOverrideScript ?? """
        function main(config) {
          return config;
        }
        """
    }

    private func scheduleDraftValidation(_ yaml: String) {
        editValidationTask?.cancel()
        editValidationTask = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let outcome = await Task.detached(priority: .userInitiated) { () -> (String?, Bool, Bool) in
                do {
                    let result = try ProfileImportValidator.validateAndSanitize(data: Data(yaml.utf8))
                    if result.warnings.isEmpty {
                        return (nil, false, false)
                    }
                    let skipped = result.skippedProxyNames.joined(separator: ", ")
                    return (
                        AppLocalization.format("Valid with warnings: unsupported plugin nodes will be skipped (%@).", skipped),
                        false,
                        true
                    )
                } catch {
                    return (error.localizedDescription, true, false)
                }
            }.value
            guard !Task.isCancelled else { return }
            editValidationMessage = outcome.0
            editValidationIsError = outcome.1
            editValidationIsWarning = outcome.2
        }
    }

    private func saveEditedYAML() async {
        isSavingEdit = true
        defer { isSavingEdit = false }
        let outcome = await tunnel.saveEditedProfileYAML(
            id: managed.id,
            yaml: draftYAML,
            reason: .manualEdit
        )
        if outcome.succeeded {
            draftYAML = currentManagedProfile.profile.yaml
            editValidationMessage = AppLocalization.string("Profile YAML saved and applied.")
            editValidationIsError = false
            editValidationIsWarning = !outcome.warnings.isEmpty
            startLoading()
            loadSnapshots()
        } else if let errorMessage = outcome.errorMessage {
            editValidationMessage = errorMessage
            editValidationIsError = true
            editValidationIsWarning = false
        }
    }

    private func openInExternalEditor() {
        do {
            try externalWatcher.openAndWatch(
                profileName: currentManagedProfile.profile.name,
                initialYAML: currentManagedProfile.profile.yaml
            ) { updatedYAML in
                let outcome = await tunnel.saveEditedProfileYAML(
                    id: managed.id,
                    yaml: updatedYAML,
                    reason: .externalEditorReload
                )
                if outcome.succeeded {
                    draftYAML = currentManagedProfile.profile.yaml
                    startLoading()
                    loadSnapshots()
                    return (true, AppLocalization.string("Reloaded from external editor."))
                }
                return (false, outcome.errorMessage ?? AppLocalization.string("External edit failed validation."))
            }
        } catch {
            editValidationMessage = error.localizedDescription
            editValidationIsError = true
        }
    }

    private func runMixinAndScriptDryRun() {
        var candidate = currentManagedProfile.profile.overrides ?? ProfileOverride()
        candidate.isYAMLMixinEnabled = mixinEnabled
        candidate.yamlMixin = mixinText
        candidate.isJSOverrideScriptEnabled = jsScriptEnabled
        candidate.jsOverrideScript = jsScriptText
        let frozenCandidate = candidate
        let globalOverride = tunnel.loadGlobalProfileOverride()
        let rawYAML = currentManagedProfile.profile.yaml
        overrideDryRunMessage = AppLocalization.string("Running dry run…")
        overrideDryRunIsError = false
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                ProfileOverrideCompiler.apply(
                    frozenCandidate,
                    globalOverride: globalOverride,
                    to: ProfileRuntimeYAML.canonicalize(rawYAML)
                )
            }.value
            if result.diagnostics.isEmpty {
                let lineCount = result.yaml.split(separator: "\n").count
                overrideDryRunMessage = AppLocalization.format("Dry run succeeded (%lld lines compiled).", Int64(lineCount))
                overrideDryRunIsError = false
            } else {
                overrideDryRunMessage = result.diagnostics.map(Self.diagnosticSummary).joined(separator: " · ")
                overrideDryRunIsError = true
            }
        }
    }

    private func saveMixinAndScriptOverrides() async {
        isSavingOverrides = true
        defer { isSavingOverrides = false }
        var updated = currentManagedProfile.profile.overrides ?? ProfileOverride()
        updated.isYAMLMixinEnabled = mixinEnabled
        updated.yamlMixin = mixinText
        updated.isJSOverrideScriptEnabled = jsScriptEnabled
        updated.jsOverrideScript = jsScriptText
        let saved = await tunnel.setProfileOverrides(updated, profileID: managed.id)
        if saved {
            overrideDryRunMessage = AppLocalization.string("Overrides saved and applied.")
            overrideDryRunIsError = false
            startLoading()
        } else {
            overrideDryRunMessage = tunnel.profileMessage ?? AppLocalization.string("Could not save overrides.")
            overrideDryRunIsError = true
        }
    }

    private func loadSnapshots() {
        isLoadingSnapshots = true
        Task {
            let loaded = await tunnel.profileSnapshots(for: managed.id)
            snapshots = loaded
            isLoadingSnapshots = false
        }
    }

    private func performSnapshotRollback(_ snapshot: ProfileSnapshot) async {
        rollingBackSnapshotID = snapshot.id
        defer { rollingBackSnapshotID = nil }
        let ok = await tunnel.rollbackProfile(id: managed.id, toSnapshotID: snapshot.id)
        if ok {
            draftYAML = currentManagedProfile.profile.yaml
            snapshotStatusMessage = AppLocalization.string("Profile restored to selected snapshot.")
            snapshotStatusIsError = false
            startLoading()
            loadSnapshots()
        } else {
            snapshotStatusMessage = tunnel.profileMessage ?? AppLocalization.string("Rollback failed.")
            snapshotStatusIsError = true
        }
    }

    private func snapshotReasonTitle(_ reason: ProfileSnapshotReason) -> String {
        switch reason {
        case .manualEdit: AppLocalization.string("Before Manual YAML Edit")
        case .externalEditorReload: AppLocalization.string("Before External Editor Reload")
        case .subscriptionRefresh: AppLocalization.string("Before Subscription Refresh")
        case .overrideChange: AppLocalization.string("Before Override Change")
        case .rollbackBackup: AppLocalization.string("Before Rollback")
        }
    }

    private func copyableText() -> String {
        guard let document else { return "" }
        return filteredLines(in: document).map(\.text).joined(separator: "\n")
    }

    private func startLoading() {
        loadTask?.cancel()
        isLoading = true

        let rawYAML = currentManagedProfile.profile.yaml
        let perProfileOverride = currentManagedProfile.profile.overrides
        let globalOverride = tunnel.loadGlobalProfileOverride()
        let activeRuleProviders = tunnel.isUIReviewMode ? [] : tunnel.customRuleProviders.filter(\.isEnabled)
        let shouldRedact = redactSensitiveData

        loadTask = Task {
            let computed = await Task.detached(priority: .userInitiated) {
                Self.buildDocument(
                    rawYAML: rawYAML,
                    perProfileOverride: perProfileOverride,
                    globalOverride: globalOverride,
                    activeRuleProviders: activeRuleProviders,
                    redact: shouldRedact
                )
            }.value
            guard !Task.isCancelled else { return }
            document = computed
            isLoading = false
        }
    }

    private nonisolated static func buildDocument(
        rawYAML: String,
        perProfileOverride: ProfileOverride?,
        globalOverride: ProfileOverride,
        activeRuleProviders: [RuleProviderMetadata],
        redact: Bool
    ) -> ComputedDocument {
        let canonicalYAML = ProfileRuntimeYAML.canonicalize(rawYAML)
        let compiled = ProfileOverrideCompiler.apply(
            perProfileOverride,
            globalOverride: globalOverride,
            externalRuleProviders: activeRuleProviders,
            to: canonicalYAML
        )

        let effectiveCompiledText = redact ? redactYAMLText(compiled.yaml) : compiled.yaml
        let effectiveOriginalText = redact ? redactYAMLText(rawYAML) : rawYAML
        let effectiveCanonicalText = redact ? redactYAMLText(canonicalYAML) : canonicalYAML

        let compiledRawLines = effectiveCompiledText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let originalRawLines = effectiveOriginalText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let canonicalRawLines = effectiveCanonicalText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        let compiledPreview = compiledRawLines.prefix(maxDisplayedLines).enumerated().map {
            PreviewLine(id: $0.offset, number: $0.offset + 1, text: $0.element, kind: .context)
        }
        let originalPreview = originalRawLines.prefix(maxDisplayedLines).enumerated().map {
            PreviewLine(id: $0.offset, number: $0.offset + 1, text: $0.element, kind: .context)
        }

        let (diffPreview, wasTruncated) = computeDiffLines(
            before: canonicalRawLines,
            after: compiledRawLines
        )

        let totalGroups = globalOverride.groups.count + (perProfileOverride?.groups.count ?? 0)
        let totalChains = globalOverride.chainedProxies.count + (perProfileOverride?.chainedProxies.count ?? 0)
        let totalHosts = globalOverride.customHosts.count + (perProfileOverride?.customHosts.count ?? 0)
        let mergedPresets = ScenarioRulePresetCompiler.mergeStates([
            globalOverride.scenarioPresets,
            perProfileOverride?.scenarioPresets ?? [],
        ]).filter(\.isEnabled).count

        let diagnostics = compiled.diagnostics.map(diagnosticSummary)
        let summary = OverrideSummary(
            customGroupCount: totalGroups,
            chainedProxyCount: totalChains,
            hiddenNodeCount: compiled.hiddenNodes.count,
            customHostCount: totalHosts,
            scenarioPresetCount: mergedPresets,
            diagnostics: diagnostics,
            hasOverrides: !globalOverride.isEmpty || !(perProfileOverride?.isEmpty ?? true) || !activeRuleProviders.isEmpty
        )

        return ComputedDocument(
            compiledLines: compiledPreview,
            originalLines: originalPreview,
            diffLines: diffPreview,
            summary: summary,
            compiledLineTotal: compiledRawLines.count,
            originalLineTotal: originalRawLines.count,
            wasDiffTruncated: wasTruncated
        )
    }

    private nonisolated static func diagnosticSummary(_ diagnostic: ProfileOverrideDiagnostic) -> String {
        switch diagnostic {
        case let .noMatchingNodes(group):
            return "\(group): no matching nodes"
        case let .nameConflict(group):
            return "\(group): name conflict"
        case let .parentGroupMissing(group, parent):
            return "\(group): missing parent \(parent)"
        case let .dialerProxyMissing(chain, dialer):
            return "\(chain): missing dialer \(dialer)"
        case let .targetNodeMissing(chain, target):
            return "\(chain): missing target \(target)"
        case let .groupNotEditable(group):
            return "\(group): group not editable"
        case .unsupportedProfileLayout:
            return "Unsupported profile layout"
        case let .invalidYAMLMixin(reason):
            return "YAML Mixin error: \(reason)"
        case let .jsScriptFailed(reason):
            return "JS Override error: \(reason)"
        case .jsScriptTimedOut:
            return "JS Override script timed out"
        case let .overrideOutputRejected(reason):
            return "Override output rejected: \(reason)"
        }
    }

    private nonisolated static func computeDiffLines(
        before: [String],
        after: [String]
    ) -> (lines: [PreviewLine], truncated: Bool) {
        guard before != after else { return ([], false) }
        guard before.count <= maxRenderedDiffInputLines, after.count <= maxRenderedDiffInputLines else {
            return ([], true)
        }

        // Trim identical prefix & suffix so CollectionDifference only runs on the changed core.
        var prefixCount = 0
        let minCount = min(before.count, after.count)
        while prefixCount < minCount && before[prefixCount] == after[prefixCount] {
            prefixCount += 1
        }
        var suffixCount = 0
        while suffixCount < (minCount - prefixCount)
            && before[before.count - 1 - suffixCount] == after[after.count - 1 - suffixCount] {
            suffixCount += 1
        }

        let beforeCore = Array(before[prefixCount..<(before.count - suffixCount)])
        let afterCore = Array(after[prefixCount..<(after.count - suffixCount)])

        let diff = afterCore.difference(from: beforeCore)
        var removedOffsets = Set<Int>()
        var insertedOffsets = Set<Int>()
        for change in diff {
            switch change {
            case let .remove(offset, _, _):
                removedOffsets.insert(offset)
            case let .insert(offset, _, _):
                insertedOffsets.insert(offset)
            }
        }

        var entries: [(number: Int?, text: String, kind: LineKind)] = []
        if prefixCount > 0 {
            let contextStart = max(0, prefixCount - 2)
            if contextStart > 0 {
                entries.append((nil, "… (\(contextStart) unchanged lines) …", .header))
            }
            for idx in contextStart..<prefixCount {
                entries.append((idx + 1, "  \(before[idx])", .context))
            }
        }

        var bIdx = 0
        var aIdx = 0
        while bIdx < beforeCore.count || aIdx < afterCore.count {
            if bIdx < beforeCore.count, removedOffsets.contains(bIdx) {
                entries.append((prefixCount + bIdx + 1, "- \(beforeCore[bIdx])", .removed))
                bIdx += 1
            } else if aIdx < afterCore.count, insertedOffsets.contains(aIdx) {
                entries.append((prefixCount + aIdx + 1, "+ \(afterCore[aIdx])", .added))
                aIdx += 1
            } else if bIdx < beforeCore.count && aIdx < afterCore.count {
                // Only include up to 2 surrounding unchanged lines inside the changed core.
                let nearChange = (1...2).contains { offset in
                    removedOffsets.contains(bIdx + offset)
                        || insertedOffsets.contains(aIdx + offset)
                        || (bIdx >= offset && removedOffsets.contains(bIdx - offset))
                        || (aIdx >= offset && insertedOffsets.contains(aIdx - offset))
                }
                if nearChange {
                    entries.append((prefixCount + aIdx + 1, "  \(afterCore[aIdx])", .context))
                }
                bIdx += 1
                aIdx += 1
            } else if bIdx < beforeCore.count {
                entries.append((prefixCount + bIdx + 1, "- \(beforeCore[bIdx])", .removed))
                bIdx += 1
            } else if aIdx < afterCore.count {
                entries.append((prefixCount + aIdx + 1, "+ \(afterCore[aIdx])", .added))
                aIdx += 1
            }
            if entries.count >= maxDisplayedLines {
                break
            }
        }

        if suffixCount > 0 && entries.count < maxDisplayedLines {
            let tailStart = after.count - suffixCount
            let shown = min(2, suffixCount)
            for idx in tailStart..<(tailStart + shown) {
                entries.append((idx + 1, "  \(after[idx])", .context))
            }
            if suffixCount > shown {
                entries.append((nil, "… (\(suffixCount - shown) unchanged lines) …", .header))
            }
        }

        let lines = entries.enumerated().map {
            PreviewLine(id: $0.offset, number: $0.element.number, text: $0.element.text, kind: $0.element.kind)
        }
        return (lines, false)
    }

    private nonisolated static let sensitiveKeys: Set<String> = [
        "server", "password", "uuid", "token", "psk",
        "private-key", "public-key", "pre-shared-key",
        "private-key-passphrase", "obfs-password", "auth",
        "auth-str", "auth-base64", "username", "secret",
    ]

    private nonisolated static let sensitiveKeyRegex = try? NSRegularExpression(
        pattern: #"(?i)(["']?)(server|password|uuid|token|psk|private-key-passphrase|private-key|public-key|pre-shared-key|obfs-password|auth-base64|auth-str|auth|username|secret)\1\s*:\s*("[^"]*"|'[^']*'|[^,\}\]\n#]+)"#
    )

    private nonisolated static let urlRegex = try? NSRegularExpression(
        pattern: #"https?://[^\s"'<>,\]\}]+"#,
        options: [.caseInsensitive]
    )

    private nonisolated static func redactYAMLText(_ text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        var result: [String] = []
        result.reserveCapacity(lines.count)

        var blockScalarIndent: Int? = nil

        for rawLine in lines {
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count

            if let activeIndent = blockScalarIndent {
                if trimmed.isEmpty {
                    result.append(line)
                    continue
                }
                if indent > activeIndent {
                    let padding = String(line.prefix(indent))
                    result.append("\(padding)[REDACTED]")
                    continue
                } else {
                    blockScalarIndent = nil
                }
            }

            // Detect multi-line block scalar for private-key: | or >
            if let colonRange = trimmed.range(of: ":") {
                let rawKey = trimmed[..<colonRange.lowerBound]
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'- "))
                    .lowercased()
                let afterColon = trimmed[colonRange.upperBound...].trimmingCharacters(in: .whitespaces)
                if sensitiveKeys.contains(rawKey), afterColon.hasPrefix("|") || afterColon.hasPrefix(">") {
                    blockScalarIndent = indent
                    result.append(line)
                    continue
                }
            }

            var processed = line
            if let regex = sensitiveKeyRegex {
                let nsRange = NSRange(processed.startIndex..<processed.endIndex, in: processed)
                let matches = regex.matches(in: processed, range: nsRange)
                for match in matches.reversed() {
                    guard match.numberOfRanges >= 4,
                          let valueRange = Range(match.range(at: 3), in: processed) else { continue }
                    let rawValue = String(processed[valueRange]).trimmingCharacters(in: .whitespaces)
                    if rawValue == "|" || rawValue == ">" || rawValue.isEmpty {
                        continue
                    }
                    let replacement: String
                    if rawValue.hasPrefix("\"") && rawValue.hasSuffix("\"") {
                        replacement = "\"[REDACTED]\""
                    } else if rawValue.hasPrefix("'") && rawValue.hasSuffix("'") {
                        replacement = "'[REDACTED]'"
                    } else {
                        replacement = "[REDACTED]"
                    }
                    processed.replaceSubrange(valueRange, with: replacement)
                }
            }

            if let urlRegex {
                let nsRange = NSRange(processed.startIndex..<processed.endIndex, in: processed)
                let matches = urlRegex.matches(in: processed, range: nsRange)
                for match in matches.reversed() {
                    guard let range = Range(match.range, in: processed) else { continue }
                    let rawURL = String(processed[range])
                    if let url = URL(string: rawURL),
                       (url.user != nil || url.password != nil || url.query != nil) {
                        processed.replaceSubrange(range, with: url.sanitizedForLogging)
                    }
                }
            }

            result.append(processed)
        }

        return result.joined(separator: "\n")
    }
}
