import AetherRouteKit
import AppKit
import SwiftUI

struct LiveLogsPageView: View {
    @Environment(\.aetherPageActive) private var pageActive
    let tunnel: TunnelManager
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    @AppStorage("showRawLiveLogs") private var raw = false
    @AppStorage("wrapLiveLogs") private var wrap = true
    @State private var jumpToLatest = false
    @StateObject private var store = LiveLogStore()

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            if pageActive {
                AetherPageHeader(.logs) {
                    streamActions
                }
                toolbarHeader
                AetherFlowLayout(spacing: AetherVisual.s3) {
                    PageSegmentPicker(
                        selection: $raw,
                        options: [
                            .init(value: false, title: AppLocalization.string("Summary")),
                            .init(value: true, title: AppLocalization.string("Raw logs"))
                        ],
                        accessibilityLabel: AppLocalization.string("Log format"),
                        accessibilityIdentifier: "log-format",
                        equalSegmentWidths: false
                    )
                    Picker(AppLocalization.string("Time range"), selection: $store.timeWindow) {
                        Text(AppLocalization.string("All times")).tag(0)
                        Text(AppLocalization.string("Last 5 minutes")).tag(300)
                        Text(AppLocalization.string("Last hour")).tag(3600)
                    }
                    .labelsHidden()
                    .fixedSize()
                    Toggle(AppLocalization.string("Wrap lines"), isOn: $wrap)
                        .toggleStyle(.checkbox)
                    Button(AppLocalization.string("Latest"), systemImage: "arrow.down.to.line") {
                        jumpToLatest.toggle()
                    }
                    .disabled(store.isFiltering || store.filteredEntries.isEmpty)
                }
                .controlSize(.small)
                if let exportError = store.exportErrorMessage {
                    AetherInlineMessage(text: exportError, kind: .failure, isCompact: true)
                }
                logStreamPanel
                footerBar
            }
        }
        .padding(.horizontal, AetherVisual.pageHorizontalPadding)
        .padding(.top, AetherVisual.pageTopPadding)
        .padding(.bottom, AetherVisual.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            store.activate(tunnel: tunnel, isWindowVisible: isMainWindowVisible && pageActive)
        }
        .onChange(of: isMainWindowVisible && pageActive) { _, isVisible in
            store.setWindowVisible(isVisible)
        }
        .onDisappear {
            store.deactivate()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live-logs-page")
    }

    @ViewBuilder
    private var streamActions: some View {
        let pauseButton = Button {
            store.isPaused.toggle()
        } label: {
            Label(
                store.isPaused
                    ? AppLocalization.string("Resume")
                    : AppLocalization.string("Pause"),
                systemImage: store.isPaused ? "play.fill" : "pause.fill"
            )
        }
        Group {
            if store.isPaused {
                pauseButton.buttonStyle(.aetherGlassProminent(tier: .compact, tint: .orange))
            } else {
                pauseButton.buttonStyle(.aetherGlassCapsule(tier: .compact))
            }
        }
        .fixedSize()
        .accessibilityIdentifier("live-logs-pause-button")

        AetherCopyButton(
            title: Text(AppLocalization.string("Copy")),
            systemImage: "doc.on.doc",
            copiedTitle: Text(AppLocalization.string("Copied")),
            action: {
                let text = LiveLogRingBuffer.exportText(entries: store.filteredEntries)
                NSPasteboard.general.clearContents()
                return NSPasteboard.general.setString(text, forType: .string)
            }
        )
        .buttonStyle(.aetherGlassCapsule(tier: .compact))
        .fixedSize()
        .disabled(store.isFiltering || store.filteredEntries.isEmpty)

        Button {
            Task { await store.exportFilteredLogs() }
        } label: {
            Label(AppLocalization.string("Export…"), systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.aetherGlassCapsule(tier: .compact))
        .fixedSize()
        .disabled(store.isFiltering || store.filteredEntries.isEmpty)
        .accessibilityIdentifier("live-logs-export-button")

        Button(role: .destructive) {
            store.clear()
        } label: {
            Label(AppLocalization.string("Clear"), systemImage: "trash")
        }
        .buttonStyle(.aetherGlassCapsule(tier: .compact))
        .fixedSize()
        .disabled(store.entries.isEmpty)
        .accessibilityIdentifier("live-logs-clear-button")
    }

    private var toolbarHeader: some View {
        AetherWrapPairLayout(
            horizontalGap: AetherVisual.glassMinimumSpacing,
            verticalGap: AetherVisual.s2
        ) {
            severityFilterContainer {
                AetherFlowLayout(spacing: AetherVisual.glassMinimumSpacing) {
                    levelFilterChip(title: AppLocalization.string("All"), level: nil)
                    ForEach(LiveLogSeverity.allCases, id: \.self) { level in
                        levelFilterChip(title: severityTitle(level), level: level)
                    }
                }
            }

            HStack(spacing: AetherVisual.glassMinimumSpacing) {
                if !store.availableModules.isEmpty {
                    Picker(AppLocalization.string("Module"), selection: $store.selectedModule) {
                        Text(AppLocalization.string("All Modules")).tag("")
                        ForEach(store.availableModules, id: \.self) { module in
                            Text(verbatim: module).tag(module)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 180)
                }

                // Only mount the native search field while active so inactive logs
                // stay out of the accessibility/key-view tree without tearing down
                // the retained log stream panel on every switch.
                Group {
                    if pageActive {
                        AetherSearchField(
                            text: $store.searchText,
                            prompt: AppLocalization.string("Search module or keyword"),
                            accessibilityIdentifier: "live-logs-search"
                        )
                    } else {
                        Color.clear
                            .frame(height: AetherVisual.controlHeightCompact)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .frame(
                    minWidth: AetherVisual.searchFieldMinWidth,
                    idealWidth: AetherVisual.searchFieldWidth,
                    maxWidth: AetherVisual.searchFieldWidth + AetherVisual.controlHeightCompact + AetherVisual.glassMinimumSpacing
                )
            }
        }
    }

    @ViewBuilder
    private func severityFilterContainer<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
    }

    private func levelFilterChip(title: String, level: LiveLogSeverity?) -> some View {
        let isSelected = store.selectedLevel == level
        let isNeutralChip = level == nil || level == .debug
        let tint = levelColor(level)
        return Button {
            store.selectedLevel = level
        } label: {
            Text(verbatim: title)
                .font(.caption.weight(isSelected ? .semibold : .medium))
                .lineLimit(1)
                .foregroundStyle(
                    isSelected
                        ? (isNeutralChip ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Color.white))
                        : unselectedLevelTextStyle(level)
                )
                .padding(.horizontal, AetherVisual.s3)
                .frame(minHeight: AetherVisual.controlHeightCompact)
                .contentShape(Capsule())
                .modifier(LiveLogFilterChipSurfaceModifier(isSelected: isSelected, isNeutral: isNeutralChip, tint: tint))
        }
        .buttonStyle(.aetherLiquidChip)
        .fixedSize()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func severityTitle(_ level: LiveLogSeverity) -> String {
        switch level {
        case .error: "ERROR \(store.errorCount)"
        case .warn: "WARN \(store.warningCount)"
        default: level.rawValue
        }
    }

    private var logStreamPanel: some View {
        let displayed = store.filteredEntries
        return Group {
            if displayed.isEmpty {
                ContentUnavailableView {
                    Label(
                        store.entries.isEmpty
                            ? AppLocalization.string("No Live Logs Yet")
                            : AppLocalization.string("No Matching Log Entries"),
                        systemImage: store.entries.isEmpty ? "text.alignleft" : "magnifyingglass"
                    )
                } description: {
                    Text(
                        store.entries.isEmpty
                            ? AppLocalization.string("Logs from the app and active proxy engine will stream here automatically.")
                            : AppLocalization.string("Try adjusting the severity filter, module, or search keyword.")
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(wrap ? .vertical : [.vertical, .horizontal]) {
                        LazyVStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                            ForEach(displayed) { entry in
                                logRow(entry)
                                    .id(entry.id)
                            }
                        }
                        .padding(AetherVisual.s4)
                    }
                    .defaultScrollAnchor(.bottom)
                    .scrollIndicators(.automatic)
                    .onChange(of: displayed.last?.id) { oldID, newID in
                        // Initial mount is already bottom-anchored via .defaultScrollAnchor(.bottom),
                        // avoiding a 2,000-row LazyVStack measurement pass on every page switch.
                        guard oldID != nil,
                              let lastID = newID,
                              lastID != oldID,
                              store.autoScroll,
                              !store.isPaused else { return }
                        DispatchQueue.main.async {
                            proxy.scrollTo(lastID, anchor: .bottomLeading)
                        }
                    }
                    .onChange(of: jumpToLatest) { _, _ in
                        if let id = displayed.last?.id { proxy.scrollTo(id, anchor: .bottomLeading) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .aetherPanel()
    }

    private func logRow(_ entry: LiveLogEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s2) {
            Text(verbatim: store.formattedTimestamp(for: entry))
                .font(.system(.caption2, design: .monospaced).monospacedDigit())
                .foregroundStyle(AetherVisual.tertiaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Text(verbatim: entry.level.rawValue)
                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                .foregroundStyle(unselectedLevelTextStyle(entry.level))
                .frame(minWidth: 44, alignment: .leading)
                .fixedSize()

            if raw {
                Text(verbatim: "[\(entry.module)]")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            Text(verbatim: raw ? entry.message : store.summaryText(for: entry))
                .font(.system(.caption, design: raw ? .monospaced : .default))
                .foregroundStyle(.primary)
                .lineLimit(wrap ? nil : 1)
                .fixedSize(horizontal: !wrap, vertical: wrap)
                .textSelection(.enabled)
        }
        .padding(.vertical, AetherVisual.sMicro)
    }

    private var footerBar: some View {
        HStack(spacing: AetherVisual.s3) {
            Text(
                AppLocalization.format(
                    "Showing %lld of %lld buffered entries",
                    Int64(store.filteredEntries.count),
                    Int64(store.entries.count)
                )
            )
            .font(.caption.monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)
            .aetherLiveValue()

            Spacer(minLength: AetherVisual.s2)

            Toggle(isOn: $store.autoScroll) {
                Text(AppLocalization.string("Auto-scroll"))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
            }
            .toggleStyle(.checkbox)

            Divider()
                .frame(height: AetherVisual.inlineSeparatorHeight)

            if store.isPaused {
                Text(AppLocalization.string("Stream Paused"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherReadableTint(color: .orange))
            } else if store.source != .live {
                Text(store.source == .cached ? AppLocalization.string("Cached engine logs") : AppLocalization.string("App logs only"))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
            } else {
                Text(AppLocalization.string("Live Streaming"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherReadableTint(color: .green))
            }
        }
    }

    private func levelColor(_ level: LiveLogSeverity?) -> Color {
        switch level {
        case .none: return AetherVisual.dynamicThemeAccent
        case .debug: return .secondary
        case .info: return AetherVisual.dynamicThemeAccent
        case .warn: return .orange
        case .error: return .red
        }
    }

    private func unselectedLevelTextStyle(_ level: LiveLogSeverity?) -> AnyShapeStyle {
        switch level {
        case .none, .debug:
            return AnyShapeStyle(AetherVisual.secondaryText)
        case .info, .warn, .error:
            return AnyShapeStyle(AetherReadableTint(color: levelColor(level)))
        }
    }
}

private struct LiveLogFilterChipSurfaceModifier: ViewModifier {
    let isSelected: Bool
    let isNeutral: Bool
    let tint: Color

    func body(content: Content) -> some View {
        if isSelected && isNeutral {
            content
                .background(AetherVisual.instrumentChipSelected, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(AetherVisual.instrumentChipSelectedStroke, lineWidth: 0.5)
                }
        } else {
            content.aetherControlGlass(
                in: Capsule(),
                tint: isSelected ? tint : nil,
                prominent: isSelected
            )
        }
    }
}
