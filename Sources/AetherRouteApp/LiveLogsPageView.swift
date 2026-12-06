import AetherRouteKit
import AppKit
import SwiftUI

struct LiveLogsPageView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @StateObject private var store = LiveLogStore()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            toolbarHeader
            logStreamPanel
            footerBar
        }
        .padding(AetherVisual.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            store.activate(tunnel: tunnel)
        }
        .onDisappear {
            store.deactivate()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live-logs-page")
    }

    private var toolbarHeader: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                levelFilterChip(title: AppLocalization.string("All"), level: nil)
                ForEach(LiveLogSeverity.allCases, id: \.self) { level in
                    levelFilterChip(title: level.rawValue, level: level)
                }

                Spacer(minLength: AetherVisual.s2)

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

                AetherSearchField(
                    text: $store.searchText,
                    prompt: AppLocalization.string("Search module or keyword"),
                    accessibilityIdentifier: "live-logs-search"
                )
                .frame(maxWidth: 240)
            }

            HStack(spacing: AetherVisual.s2) {
                Button {
                    store.isPaused.toggle()
                } label: {
                    Label(
                        store.isPaused
                            ? AppLocalization.string("Resume")
                            : AppLocalization.string("Pause"),
                        systemImage: store.isPaused ? "play.fill" : "pause.fill"
                    )
                }
                .aetherButton()
                .controlSize(.small)
                .accessibilityIdentifier("live-logs-pause-button")

                Toggle(isOn: $store.autoScroll) {
                    Text(AppLocalization.string("Auto-scroll"))
                        .font(.caption)
                }
                .toggleStyle(.checkbox)

                Spacer()

                Button {
                    let text = LiveLogRingBuffer.exportText(entries: store.filteredEntries)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                } label: {
                    Label(AppLocalization.string("Copy"), systemImage: "doc.on.doc")
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(store.filteredEntries.isEmpty)

                Button {
                    store.exportFilteredLogs()
                } label: {
                    Label(AppLocalization.string("Export…"), systemImage: "square.and.arrow.up")
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(store.filteredEntries.isEmpty)
                .accessibilityIdentifier("live-logs-export-button")

                Button(role: .destructive) {
                    store.clear()
                } label: {
                    Label(AppLocalization.string("Clear"), systemImage: "trash")
                }
                .aetherButton()
                .controlSize(.small)
                .disabled(store.entries.isEmpty)
                .accessibilityIdentifier("live-logs-clear-button")
            }
        }
    }

    private func levelFilterChip(title: String, level: LiveLogSeverity?) -> some View {
        let isSelected = store.selectedLevel == level
        return Button {
            store.selectedLevel = level
        } label: {
            Text(verbatim: title)
                .font(.caption.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .white : levelColor(level))
                .padding(.horizontal, AetherVisual.sRow)
                .padding(.vertical, AetherVisual.s1)
                .background(
                    isSelected ? levelColor(level) : AetherVisual.neutralFill,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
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
                    ScrollView([.vertical, .horizontal]) {
                        LazyVStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                            ForEach(displayed) { entry in
                                logRow(entry)
                                    .id(entry.id)
                            }
                        }
                        .padding(AetherVisual.s3)
                    }
                    .onChange(of: displayed.last?.id) { _, lastID in
                        guard store.autoScroll, !store.isPaused, let lastID else { return }
                        proxy.scrollTo(lastID, anchor: .bottom)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            AetherVisual.subtleFill,
            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
        }
    }

    private func logRow(_ entry: LiveLogEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s2) {
            Text(verbatim: Self.timeFormatter.string(from: entry.timestamp))
                .font(.system(.caption2, design: .monospaced).monospacedDigit())
                .foregroundStyle(AetherVisual.tertiaryText)

            Text(verbatim: entry.level.rawValue)
                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                .foregroundStyle(levelColor(entry.level))
                .frame(width: 44, alignment: .leading)

            Text(verbatim: "[\(entry.module)]")
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(AetherVisual.secondaryText)

            Text(verbatim: entry.message)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
        }
        .padding(.vertical, AetherVisual.sMicro)
    }

    private var footerBar: some View {
        HStack {
            Text(
                AppLocalization.format(
                    "Showing %lld of %lld buffered entries",
                    Int64(store.filteredEntries.count),
                    Int64(store.entries.count)
                )
            )
            .font(.caption.monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)

            Spacer()

            if store.isPaused {
                Text(AppLocalization.string("Stream Paused"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherReadableTint(color: .orange))
            } else {
                Text(AppLocalization.string("Live Streaming"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherReadableTint(color: .green))
            }
        }
    }

    private func levelColor(_ level: LiveLogSeverity?) -> Color {
        switch level {
        case .none: return .accentColor
        case .debug: return .secondary
        case .info: return .blue
        case .warn: return .orange
        case .error: return .red
        }
    }
}
