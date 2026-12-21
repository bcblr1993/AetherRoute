import AetherRouteKit
import AppKit
import SwiftUI
import UniformTypeIdentifiers

private struct DiagnosticLogTextDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }

    var text: String

    init(text: String = "") {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let decoded = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.text = decoded
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

/// Reads back what AetherRoute recorded on this Mac: the app's own log and,
/// while connected, the network extension's. It never uploads anything; the
/// person copies or exports what they choose to share.
struct DiagnosticLogViewer: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var lines: [DiagnosticLogLine] = []
    @State private var isLoading = false
    @State private var searchText = ""
    @State private var showsErrorsOnly = false
    @State private var process: ProcessFilter = .all
    @State private var level: DiagnosticLogLevel = .off
    @State private var usesLocalTime = true
    @State private var scrollToLatestTrigger = 0
    @State private var clearedCutoffTimestamp: String?
    @State private var clearedAtCutoffRaw: Set<String> = []
    @State private var didClearView = false
    @State private var exportDocument: DiagnosticLogTextDocument?
    @State private var isExporterPresented = false
    @State private var exportStatusMessage: String?
    @State private var exportStatusIsError = false

    private enum ProcessFilter: Hashable, CaseIterable {
        case all
        case app
        case networkExtension
    }

    private static let displayedLineLimit = 2_000

    var body: some View {
        // Filtered once per render; the list, overlay, summary and Copy button share it.
        let filtered = filteredLines
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "doc.text.magnifyingglass",
                title: AppLocalization.string("Logs"),
                subtitle: AppLocalization.string("Stays on this Mac. Copy only what you want to share."),
                tint: .indigo
            )

            controls

            if level == .off, !lines.isEmpty {
                AetherInlineMessage(
                    text: AppLocalization.string("Recording is currently off. Showing previously recorded entries; choose Standard or Verbose to capture new events."),
                    kind: .info,
                    isCompact: true
                )
                .accessibilityIdentifier("logs-off-banner")
            }

            logList(filtered)

            if let exportStatusMessage {
                Label(
                    exportStatusMessage,
                    systemImage: exportStatusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                )
                .font(.caption)
                .foregroundStyle(AetherReadableTint(color: exportStatusIsError ? .red : .green))
                .accessibilityIdentifier("logs-export-status")
            }

            HStack(spacing: AetherVisual.s2) {
                Text(summary(filtered))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                timeZoneButton
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: AetherVisual.s2)
                Menu {
                    Button {
                        scrollToLatestTrigger &+= 1
                    } label: {
                        Label(AppLocalization.string("Jump to Latest"), systemImage: "arrow.down.to.line")
                    }
                    .disabled(filtered.isEmpty)
                    .accessibilityIdentifier("logs-jump-latest")

                    Button {
                        prepareExport(filtered)
                    } label: {
                        Label(AppLocalization.string("Export .log…"), systemImage: "square.and.arrow.up")
                    }
                    .disabled(filtered.isEmpty)
                    .accessibilityIdentifier("logs-export")

                    Divider()

                    Button(role: .destructive) {
                        clearVisible()
                    } label: {
                        Label(AppLocalization.string("Clear"), systemImage: "trash")
                    }
                    .disabled(lines.isEmpty)
                    .accessibilityIdentifier("logs-clear")
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuIndicator(.hidden)
                .aetherButton()
                .fixedSize()
                .help(AppLocalization.string("More actions"))
                .accessibilityLabel(AppLocalization.string("More actions"))
                .accessibilityIdentifier("logs-more-actions")

                AetherCopyButton(
                    title: Text(AppLocalization.string("Copy")),
                    copiedTitle: Text(AppLocalization.string("Copied"))
                ) {
                    copyVisible()
                }
                .aetherButton()
                .lineLimit(1)
                .fixedSize()
                .disabled(filtered.isEmpty)
                .accessibilityIdentifier("logs-copy")
                Button(AppLocalization.string("Done")) { dismiss() }
                    .aetherButton(prominent: true)
                    .lineLimit(1)
                    .fixedSize()
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("logs-done")
            }
            .controlSize(.large)
        }
        .padding(AetherVisual.dialogPadding)
        .aetherLargeSheetFrame(minWidth: AetherVisual.splitSheetMinWidth)
        .onExitCommand {
            if !isExporterPresented {
                dismiss()
            }
        }
        .fileExporter(
            isPresented: $isExporterPresented,
            document: exportDocument,
            contentType: .plainText,
            defaultFilename: defaultExportFilename
        ) { result in
            switch result {
            case .success:
                exportStatusMessage = AppLocalization.string("Logs exported.")
                exportStatusIsError = false
            case .failure:
                exportStatusMessage = AppLocalization.string("Could not export logs.")
                exportStatusIsError = true
            }
            exportDocument = nil
        }
        .task {
            level = tunnel.diagnosticLogLevel
            await reload()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("log-viewer")
    }

    private var controls: some View {
        DiagnosticControlsLayout {
            filterControls
            searchAndRefreshControls
        }
    }

    private var filterControls: some View {
        HStack(spacing: AetherVisual.s3) {
            Picker(AppLocalization.string("Recording"), selection: Binding(
                get: { level },
                set: { newLevel in
                    level = newLevel
                    tunnel.setDiagnosticLogLevel(newLevel)
                }
            )) {
                Text(AppLocalization.string("Off")).tag(DiagnosticLogLevel.off)
                Text(AppLocalization.string("Standard")).tag(DiagnosticLogLevel.standard)
                Text(AppLocalization.string("Verbose")).tag(DiagnosticLogLevel.verbose)
            }
            .pickerStyle(.menu)
            .fixedSize()
            .help(AppLocalization.string("Applies at once, also to the running network extension."))
            .accessibilityIdentifier("logs-level-picker")

            Picker(AppLocalization.string("Source"), selection: $process) {
                Text(AppLocalization.string("All")).tag(ProcessFilter.all)
                Text(AppLocalization.string("App")).tag(ProcessFilter.app)
                Text(AppLocalization.string("Network extension")).tag(ProcessFilter.networkExtension)
            }
            .pickerStyle(.menu)
            .fixedSize()
            .accessibilityIdentifier("logs-source-picker")

            Toggle(AppLocalization.string("Errors only"), isOn: $showsErrorsOnly)
                .toggleStyle(.checkbox)
                .fixedSize()
                .accessibilityIdentifier("logs-errors-only")
        }
    }

    private var searchAndRefreshControls: some View {
        HStack(spacing: AetherVisual.s3) {
            searchField
            refreshButton
        }
    }

    private var searchField: some View {
        AetherSearchField(
            text: $searchText,
            prompt: AppLocalization.string("Search logs"),
            accessibilityIdentifier: "logs-search-field"
        )
        .onSubmit {}
        .frame(minWidth: 140, idealWidth: 180, maxWidth: AetherVisual.searchFieldWidth)
    }

    private var refreshButton: some View {
        Button {
            Task { await reload() }
        } label: {
            AetherProgressButtonLabel(
                AppLocalization.string("Refresh"),
                systemImage: "arrow.clockwise",
                isWorking: isLoading
            )
        }
        .aetherButton()
        .fixedSize()
        .disabled(isLoading)
        .accessibilityIdentifier("logs-refresh")
    }

    private var timeZoneButton: some View {
        let localLabel = TimeZone.current.abbreviation() ?? AppLocalization.string("Local")
        let badge = usesLocalTime ? localLabel : "UTC"
        return Button {
            usesLocalTime.toggle()
        } label: {
            Label(badge, systemImage: "clock")
                .font(.caption.monospacedDigit())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(AetherVisual.secondaryText)
        .help(
            usesLocalTime
                ? AppLocalization.format("Showing timestamps in local time (%@). Click to switch to UTC.", localLabel)
                : AppLocalization.string("Showing timestamps in UTC. Click to switch to local time.")
        )
        .accessibilityIdentifier("logs-timezone-toggle")
    }

    @ViewBuilder
    private func logList(_ filtered: [DiagnosticLogLine]) -> some View {
        if lines.isEmpty, !isLoading {
            ContentUnavailableView {
                Label(AppLocalization.string("No log entries"), systemImage: "doc.text")
            } description: {
                Text(emptyDescription)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let visibleLines = displayedLines(filtered)
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        ForEach(visibleLines) { line in
                            LogLineRow(line: line, usesLocalTime: usesLocalTime)
                                .id(line.id)
                        }
                    }
                    .padding(AetherVisual.s3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: scrollToLatestTrigger) { _, _ in
                    guard let lastID = visibleLines.last?.id else { return }
                    withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                        scrollProxy.scrollTo(lastID, anchor: .bottom)
                    }
                }
            }
            .background(
                AetherVisual.subtleFill,
                in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
            )
            .clipShape(RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous))
            .overlay {
                if filtered.isEmpty, !lines.isEmpty {
                    let trimmed = searchText.trimmingCharacters(in: .whitespaces)
                    if trimmed.isEmpty {
                        ContentUnavailableView {
                            Label(AppLocalization.string("No matching log entries"), systemImage: "line.3.horizontal.decrease.circle")
                        } description: {
                            Text(AppLocalization.string("Try turning off Errors only or switching the log source filter."))
                        }
                    } else {
                        ContentUnavailableView.search(text: trimmed)
                    }
                }
            }
            .accessibilityIdentifier("logs-list")
        }
    }

    private var emptyDescription: String {
        if didClearView {
            return AppLocalization.string("Log view cleared. Click Refresh to load new entries.")
        }
        return level == .off
            ? AppLocalization.string("Recording is off. Choose Standard, use AetherRoute for a while, then refresh.")
            : AppLocalization.string("Nothing has been recorded yet. Use AetherRoute for a while, then refresh.")
    }

    private var filteredLines: [DiagnosticLogLine] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        return lines.filter { line in
            switch process {
            case .all: break
            case .app: guard line.process == "app" else { return false }
            case .networkExtension: guard line.process != "app" else { return false }
            }
            if showsErrorsOnly, line.kind != .error { return false }
            guard !query.isEmpty else { return true }
            return line.message.localizedCaseInsensitiveContains(query)
                || line.category.localizedCaseInsensitiveContains(query)
        }
    }

    /// The newest lines, so a long session stays responsive.
    private func displayedLines(_ filtered: [DiagnosticLogLine]) -> [DiagnosticLogLine] {
        Array(filtered.suffix(Self.displayedLineLimit))
    }

    private func summary(_ filtered: [DiagnosticLogLine]) -> String {
        let shown = filtered.count
        if shown > Self.displayedLineLimit {
            return AppLocalization.format(
                "Showing the newest %lld of %lld entries",
                Int64(Self.displayedLineLimit),
                Int64(shown)
            )
        }
        return AppLocalization.format("%lld entries", Int64(shown))
    }

    private func reload() async {
        isLoading = true
        let loaded = await tunnel.loadDiagnosticLogLines()
        if let cutoff = clearedCutoffTimestamp {
            lines = loaded.filter { line in
                if line.timestamp.isEmpty {
                    return !clearedAtCutoffRaw.contains("\(line.process):\(line.rawText)")
                }
                if line.timestamp > cutoff {
                    return true
                }
                if line.timestamp == cutoff {
                    return !clearedAtCutoffRaw.contains("\(line.process):\(line.rawText)")
                }
                return false
            }
        } else {
            lines = loaded
        }
        if !lines.isEmpty {
            didClearView = false
        }
        isLoading = false
    }

    private func clearVisible() {
        let latestTimestamp = lines.last(where: { !$0.timestamp.isEmpty })?.timestamp
        clearedCutoffTimestamp = latestTimestamp
        clearedAtCutoffRaw = Set(
            lines
                .filter { $0.timestamp == latestTimestamp || $0.timestamp.isEmpty }
                .map { "\($0.process):\($0.rawText)" }
        )
        lines = []
        didClearView = true
        exportStatusMessage = nil
    }

    private func prepareExport(_ filtered: [DiagnosticLogLine]) {
        let visible = displayedLines(filtered)
        guard !visible.isEmpty else { return }
        let text = visible.map { line in
            "\(line.process): \(line.rawText)"
        }.joined(separator: "\n")
        exportDocument = DiagnosticLogTextDocument(text: text)
        isExporterPresented = true
    }

    private var defaultExportFilename: String {
        let day = Date.now.formatted(
            .iso8601.year().month().day().dateSeparator(.dash)
        )
        return "AetherRoute-Logs-\(day).log"
    }

    @discardableResult
    private func copyVisible() -> Bool {
        let visible = displayedLines(filteredLines)
        guard !visible.isEmpty else { return false }
        let text = visible.map { line in
            "\(line.process): \(line.rawText)"
        }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setString(text, forType: .string)
    }
}

private struct LogLineRow: View {
    let line: DiagnosticLogLine
    let usesLocalTime: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s2) {
            Text(verbatim: time)
                .foregroundStyle(AetherVisual.tertiaryText)
            Text(verbatim: processLabel)
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
                .frame(width: AetherVisual.s6 * 2, alignment: .leading)
            Text(verbatim: line.category.isEmpty ? line.message : "[\(line.category)] \(line.message)")
                .foregroundStyle(messageStyle)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(.caption, design: .monospaced))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var time: String {
        if usesLocalTime, let formatted = Self.localTimeString(from: line.timestamp) {
            return formatted
        }
        guard line.timestamp.count >= 23 else { return line.timestamp }
        let start = line.timestamp.index(line.timestamp.startIndex, offsetBy: 11)
        let end = line.timestamp.index(start, offsetBy: 12)
        return String(line.timestamp[start..<end])
    }

    private static let isoWithFractionFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoBasicFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let localDisplayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    private static func localTimeString(from timestamp: String) -> String? {
        guard !timestamp.isEmpty else { return nil }
        if let date = isoWithFractionFormatter.date(from: timestamp)
            ?? isoBasicFormatter.date(from: timestamp) {
            return localDisplayFormatter.string(from: date)
        }
        return nil
    }

    private var processLabel: String {
        switch line.process {
        case "app": AppLocalization.string("App")
        case "tunnel": "TUN"
        default: AppLocalization.string("Proxy")
        }
    }

    private var messageStyle: AnyShapeStyle {
        line.kind == .error
            ? AnyShapeStyle(AetherReadableTint(color: .red))
            : AnyShapeStyle(Color.primary)
    }
}

/// Single-pass adaptive toolbar layout for `DiagnosticLogViewer`: places filters
/// leading and search/refresh trailing on one row when they fit, or stacks
/// them cleanly without duplicate view construction.
private struct DiagnosticControlsLayout: Layout {
    private static let horizontalGap = AetherVisual.s3
    private static let verticalGap = AetherVisual.s2

    private func fitsOnOneLine(width: CGFloat, subviews: Subviews) -> Bool {
        let leading = subviews[0].sizeThatFits(.unspecified).width
        let trailing = subviews[1].sizeThatFits(.unspecified).width
        return leading + Self.horizontalGap + trailing <= width
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s0 = subviews[0].sizeThatFits(.unspecified)
        let s1 = subviews[1].sizeThatFits(.unspecified)
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: max(s0.height, s1.height))
        }
        if fitsOnOneLine(width: width, subviews: subviews) {
            return CGSize(width: width, height: max(s0.height, s1.height))
        }
        return CGSize(width: width, height: s0.height + Self.verticalGap + s1.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if fitsOnOneLine(width: bounds.width, subviews: subviews) {
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.midY),
                anchor: .leading,
                proposal: .unspecified
            )
            subviews[1].place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY),
                anchor: .trailing,
                proposal: .unspecified
            )
        } else {
            let s0 = subviews[0].sizeThatFits(.unspecified)
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY),
                anchor: .topLeading,
                proposal: .unspecified
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + s0.height + Self.verticalGap),
                anchor: .topLeading,
                proposal: .unspecified
            )
        }
    }
}
