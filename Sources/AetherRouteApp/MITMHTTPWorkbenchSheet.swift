import AetherRouteKit
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MITMHTTPWorkbenchSheet: View {
    private enum DetailTab: Hashable, CaseIterable {
        case request
        case response
        case replay
        case breakpoints

        var title: String {
            switch self {
            case .request:
                AppLocalization.string("Request")
            case .response:
                AppLocalization.string("Response")
            case .replay:
                AppLocalization.string("Replay")
            case .breakpoints:
                AppLocalization.string("Watchpoints")
            }
        }
    }

    private enum BodyDisplayMode: Hashable, CaseIterable {
        case pretty
        case tree
        case raw

        var title: String {
            switch self {
            case .pretty: AppLocalization.string("Pretty JSON")
            case .tree: AppLocalization.string("JSON Tree")
            case .raw: AppLocalization.string("Raw")
            }
        }
    }

    private struct PollingKey: Equatable {
        let isConnected: Bool
        let isMITMEnabled: Bool
        let isPaused: Bool
    }

    private struct ReplayHeader: Equatable, Sendable {
        let name: String
        let value: String
    }

    private struct ReplayResponse: Equatable, Sendable {
        let statusCode: Int
        let elapsedMs: Int
        let usedLocalProxyPort: UInt16?
        let headers: [ReplayHeader]
        let bodyPreview: String
        let byteCount: Int
        let wasTruncatedAtLimit: Bool
    }

    nonisolated private static let maxReplayPreviewBytes = 2 * 1024 * 1024
    private static let pollIntervalMilliseconds = 1_500
    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .medium
        return formatter
    }()

    @EnvironmentObject private var tunnel: TunnelManager
    @StateObject private var controller = MITMWorkbenchController()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedCaptureID: UInt64?
    @State private var searchText = ""
    @State private var isPaused = false
    @State private var isRefreshing = false
    @State private var includeSensitiveHeadersInExport = false
    @State private var detailTab: DetailTab = .request
    @State private var bodyDisplayMode: BodyDisplayMode = .pretty

    @State private var editingBreakpointID: UUID?
    @State private var breakpointStatusText = "200"
    @State private var breakpointHeadersText = ""
    @State private var breakpointBodyText = ""

    @State private var statusMessage: String?
    @State private var statusIsWarningOrError = false

    @State private var replayMethod = "GET"
    @State private var replayURL = ""
    @State private var replayHeadersText = ""
    @State private var replayBodyText = ""
    @State private var isReplaying = false
    @State private var replayError: String?
    @State private var replayResponse: ReplayResponse?
    @State private var replayTask: Task<Void, Never>?

    private var captures: [MITMHTTPCaptureEntry] {
        controller.captures
    }

    private var filteredCaptures: [MITMHTTPCaptureEntry] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return captures }
        return captures.filter { entry in
            entry.host.localizedCaseInsensitiveContains(trimmed)
                || entry.url.localizedCaseInsensitiveContains(trimmed)
                || entry.method.localizedCaseInsensitiveContains(trimmed)
                || String(entry.statusCode).localizedCaseInsensitiveContains(trimmed)
                || entry.appliedRules.contains(where: { $0.localizedCaseInsensitiveContains(trimmed) })
        }
    }

    private var selectedCapture: MITMHTTPCaptureEntry? {
        guard let selectedCaptureID else { return filteredCaptures.first }
        return captures.first(where: { $0.id == selectedCaptureID }) ?? filteredCaptures.first
    }

    private var pollingKey: PollingKey {
        PollingKey(
            isConnected: tunnel.isConnected,
            isMITMEnabled: tunnel.mitmConfiguration.isEnabled,
            isPaused: isPaused
        )
    }

    private var activeLocalHTTPProxyPort: UInt16? {
        guard tunnel.isConnected else { return nil }
        let settings = tunnel.localProxySettings
        guard (settings.isEnabled || settings.allowLAN || settings.setAsSystemProxy),
              settings.httpPort > 0 else {
            return nil
        }
        return UInt16(exactly: settings.httpPort)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            AetherSheetHeader(
                symbol: "doc.text.magnifyingglass",
                title: AppLocalization.string("HTTP Capture Workbench"),
                subtitle: AppLocalization.string("Inspect decrypted MITM HTTP captures, replay requests, and export HAR 1.2 logs."),
                tint: AppSection.connections.tileColor
            ) {
                headerActionStrip
            }

            AetherWrapPairLayout(horizontalGap: AetherVisual.s3, verticalGap: AetherVisual.s2) {
                AetherSearchField(
                    text: $searchText,
                    prompt: AppLocalization.string("Filter by host, path, method, or status"),
                    accessibilityIdentifier: "mitm-workbench-search"
                )
                .frame(
                    minWidth: AetherVisual.searchFieldMinWidth,
                    idealWidth: AetherVisual.searchFieldWidth + AetherVisual.s6,
                    maxWidth: AetherVisual.searchFieldWidth + AetherVisual.s6 * 3
                )

                AetherFlowLayout(spacing: AetherVisual.s3) {
                    Toggle(
                        AppLocalization.string("Include sensitive headers in export"),
                        isOn: $includeSensitiveHeadersInExport
                    )
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .accessibilityIdentifier("mitm-workbench-include-sensitive-headers")

                    Text(
                        AppLocalization.format(
                            "%lld captures",
                            Int64(filteredCaptures.count)
                        )
                    )
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AetherVisual.secondaryText)
                    .fixedSize()

                    pollingStatusBadge
                }
            }

            if let statusMessage {
                if statusIsWarningOrError {
                    AetherInlineMessage(text: statusMessage, kind: .warning, isCompact: true)
                } else {
                    Label(statusMessage, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(AetherReadableTint(color: .green))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !tunnel.mitmConfiguration.isEnabled {
                FeatureEmptyState(
                    symbol: "lock.shield",
                    title: AppLocalization.string("HTTPS Decryption (MITM) is Off"),
                    detail: AppLocalization.string("Enable HTTPS Decryption (MITM) in Settings → Network and add target hostname patterns to capture decrypted HTTP traffic.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if captures.isEmpty {
                FeatureEmptyState(
                    symbol: "doc.text.magnifyingglass",
                    title: tunnel.isConnected
                        ? AppLocalization.string("No HTTP Captures Yet")
                        : AppLocalization.string("Tunnel Disconnected"),
                    detail: tunnel.isConnected
                        ? AppLocalization.string("Requests matching your MITM host patterns appear here automatically every 1.5 seconds.")
                        : AppLocalization.string("Connect the tunnel to stream decrypted MITM HTTP captures.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredCaptures.isEmpty {
                ContentUnavailableView {
                    Label(AppLocalization.string("No Matching Captures"), systemImage: "magnifyingglass")
                } description: {
                    Text(AppLocalization.string("Try a different host, path, method, or status filter."))
                } actions: {
                    Button(AppLocalization.string("Clear Filters")) {
                        searchText = ""
                    }
                    .buttonStyle(.aetherGlassCapsule(tier: .compact))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(alignment: .top, spacing: AetherVisual.s3) {
                    captureListPane
                        .frame(width: 280)
                    detailPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(AetherVisual.dialogPadding)
        .aetherLargeSheetFrame(minWidth: AetherVisual.windowMinWidth)
        .aetherStageBackground()
        .task(id: pollingKey) {
            await runPollLoop()
        }
        .onDisappear {
            replayTask?.cancel()
            replayTask = nil
        }
        .onExitCommand {
            dismiss()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mitm-http-workbench-sheet")
    }

    private var headerActionStrip: some View {
        HStack(spacing: AetherVisual.glassMinimumSpacing) {
            Button {
                isPaused.toggle()
            } label: {
                Label(
                    AppLocalization.string(isPaused ? "Resume" : "Pause"),
                    systemImage: isPaused ? "play.fill" : "pause.fill"
                )
            }
            .buttonStyle(.aetherGlassCapsule(tier: .compact))
            .lineLimit(1)
            .fixedSize()
            .disabled(!tunnel.isConnected || !tunnel.mitmConfiguration.isEnabled)
            .accessibilityIdentifier("mitm-workbench-pause")

            Button {
                Task { await refreshOnce() }
            } label: {
                Label(AppLocalization.string("Refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(.aetherGlassCapsule(tier: .compact))
            .lineLimit(1)
            .fixedSize()
            .disabled(isRefreshing || !tunnel.isConnected || !tunnel.mitmConfiguration.isEnabled)
            .accessibilityIdentifier("mitm-workbench-refresh")

            Menu {
                Button {
                    Task { await exportHAR() }
                } label: {
                    Label(AppLocalization.string("Export HAR…"), systemImage: "square.and.arrow.up")
                }
                .disabled(filteredCaptures.isEmpty)
                .accessibilityIdentifier("mitm-workbench-export-har")

                Divider()

                Button(role: .destructive) {
                    controller.clearCaptures()
                    selectedCaptureID = nil
                    statusMessage = AppLocalization.string("Cleared captured HTTP traffic.")
                    statusIsWarningOrError = false
                } label: {
                    Label(AppLocalization.string("Clear"), systemImage: "trash")
                }
                .disabled(captures.isEmpty)
                .accessibilityIdentifier("mitm-workbench-clear")
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.aetherGlassCapsule(tier: .compact))
            .fixedSize()
            .help(AppLocalization.string("More actions"))
            .accessibilityLabel(AppLocalization.string("More actions"))
            .accessibilityIdentifier("mitm-workbench-more")

            Button(AppLocalization.string("Done")) {
                dismiss()
            }
            .buttonStyle(.aetherGlassProminent(tier: .compact))
            .lineLimit(1)
            .fixedSize()
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("mitm-workbench-done")
        }
    }

    private var pollingStatusBadge: some View {
        let label: String
        let tint: Color
        if !tunnel.isConnected || !tunnel.mitmConfiguration.isEnabled {
            label = AppLocalization.string("Idle")
            tint = .secondary
        } else if isPaused {
            label = AppLocalization.string("Paused")
            tint = .orange
        } else {
            label = AppLocalization.string("Live · 1.5s")
            tint = .green
        }
        return HStack(spacing: AetherVisual.s1) {
            Circle()
                .fill(tint == .secondary ? AnyShapeStyle(AetherVisual.secondaryText) : AnyShapeStyle(AetherReadableTint(color: tint)))
                .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
            Text(label)
                .font(.caption2.weight(.semibold))
        }
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(tint == .secondary ? AnyShapeStyle(AetherVisual.secondaryText) : AnyShapeStyle(AetherReadableTint(color: tint)))
        .padding(.horizontal, AetherVisual.pillHorizontalPadding)
        .padding(.vertical, AetherVisual.pillVerticalPadding)
        .background(
            tint == .secondary ? AetherVisual.neutralFill : AetherVisual.tintFill(tint),
            in: Capsule()
        )
    }

    private var captureListPane: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(filteredCaptures) { entry in
                    let isSelected = selectedCapture?.id == entry.id
                    VStack(alignment: .leading, spacing: AetherVisual.s1) {
                        HStack(spacing: AetherVisual.s2) {
                            statusBadge(for: entry.statusCode)
                            Text(verbatim: entry.method)
                                .font(.caption.monospaced().weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer(minLength: AetherVisual.s1)
                            Text(verbatim: Self.formatTimestamp(entry.timestampUnixMs))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(AetherVisual.secondaryText)
                        }

                        Text(verbatim: entry.host)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)

                        HStack(spacing: AetherVisual.s2) {
                            Text(verbatim: Self.pathAndQuery(from: entry.url))
                                .font(.caption.monospaced())
                                .foregroundStyle(AetherVisual.secondaryText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: AetherVisual.s1)
                            Text(AppLocalization.format("%@ ms", String(entry.durationMs)))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(AetherVisual.tertiaryText)
                        }
                    }
                    .padding(.horizontal, AetherVisual.s3)
                    .padding(.vertical, AetherVisual.s2)
                    .frame(minHeight: AetherVisual.twoLineRowHeight, alignment: .leading)
                    .background(isSelected ? AetherVisual.selectionFill : Color.clear)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                            selectCapture(entry)
                        }
                    }

                    if entry.id != filteredCaptures.last?.id {
                        Divider().padding(.leading, AetherVisual.s3)
                    }
                }
            }
        }
        .aetherPanel()
    }

    @ViewBuilder
    private var detailPane: some View {
        if let entry = selectedCapture {
            VStack(alignment: .leading, spacing: AetherVisual.s3) {
                AetherWrapPairLayout(
                    horizontalGap: AetherVisual.s2,
                    verticalGap: AetherVisual.s2,
                    trailingWhenStacked: true
                ) {
                    AetherSegmentedPicker(
                        selection: $detailTab,
                        options: DetailTab.allCases.map { .init(value: $0, title: $0.title) },
                        accessibilityLabel: AppLocalization.string("Capture Detail Tab"),
                        accessibilityIdentifier: "mitm-workbench-detail-tabs",
                        equalSegmentWidths: false
                    )

                    Button {
                        copyAsCURL(entry)
                    } label: {
                        Label(AppLocalization.string("Copy as cURL"), systemImage: "terminal")
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .lineLimit(1)
                    .accessibilityIdentifier("mitm-workbench-copy-curl")
                }

                Group {
                    switch detailTab {
                    case .request:
                        requestDetailView(entry)
                    case .response:
                        responseDetailView(entry)
                    case .replay:
                        replayView(entry)
                    case .breakpoints:
                        breakpointsView
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(AetherVisual.cardPadding)
            .aetherPanel()
        } else {
            FeatureEmptyState(
                symbol: "cursorarrow.click",
                title: AppLocalization.string("Select a Capture"),
                detail: AppLocalization.string("Choose an HTTP capture from the list to inspect headers, bodies, or replay the request.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aetherPanel()
        }
    }

    private func requestDetailView(_ entry: MITMHTTPCaptureEntry) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AetherVisual.s3) {
                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    Text(AppLocalization.string("URL"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AetherVisual.secondaryText)
                    Text(verbatim: "\(entry.method) \(entry.url)")
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                }

                if !entry.appliedRules.isEmpty {
                    VStack(alignment: .leading, spacing: AetherVisual.s1) {
                        Text(AppLocalization.string("Applied Rules"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AetherVisual.secondaryText)
                        Text(verbatim: entry.appliedRules.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(AetherReadableTint(color: .accentColor))
                    }
                }

                if entry.hasTruncatedRequestBody {
                    AetherInlineMessage(
                        text: AppLocalization.string("Request body preview is truncated at 4,096 bytes. Copied cURL commands include only the preview."),
                        kind: .warning,
                        isCompact: true
                    )
                }

                headersBlock(
                    title: AppLocalization.string("Request Headers"),
                    headers: entry.requestHeaders
                )

                bodyBlock(
                    captureID: entry.id,
                    isRequest: true,
                    title: AppLocalization.string("Request Body"),
                    bodyText: entry.requestBodyPreview
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func responseDetailView(_ entry: MITMHTTPCaptureEntry) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AetherVisual.s3) {
                HStack(spacing: AetherVisual.s2) {
                    statusBadge(for: entry.statusCode)
                    Text(AppLocalization.format("Duration: %@ ms", String(entry.durationMs)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AetherVisual.secondaryText)
                }

                if entry.hasTruncatedResponseBody {
                    AetherInlineMessage(
                        text: AppLocalization.string("Response body preview is truncated at 4,096 bytes."),
                        kind: .warning,
                        isCompact: true
                    )
                }

                headersBlock(
                    title: AppLocalization.string("Response Headers"),
                    headers: entry.responseHeaders
                )

                bodyBlock(
                    captureID: entry.id,
                    isRequest: false,
                    title: AppLocalization.string("Response Body"),
                    bodyText: entry.responseBodyPreview
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func replayView(_ entry: MITMHTTPCaptureEntry) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s2) {
                    TextField(AppLocalization.string("Method"), text: $replayMethod)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.callout, design: .monospaced))
                        .frame(width: 90)

                    TextField(AppLocalization.string("Request URL"), text: $replayURL)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.callout, design: .monospaced))

                    Button(AppLocalization.string("Load Selected")) {
                        populateReplayFields(from: entry)
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .lineLimit(1)
                    .fixedSize()
                }

                HStack(spacing: AetherVisual.s2) {
                    if let port = activeLocalHTTPProxyPort {
                        Text(AppLocalization.format("Route: Local HTTP Proxy (127.0.0.1:%@)", String(port)))
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                    } else {
                        Text(AppLocalization.string("Route: System URLSession (Local HTTP Proxy inactive)"))
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                    }
                    Spacer(minLength: AetherVisual.s2)
                    if isReplaying {
                        Button(AppLocalization.string("Cancel")) {
                            replayTask?.cancel()
                            isReplaying = false
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .lineLimit(1)
                        .fixedSize()
                    }
                    Button {
                        startReplay()
                    } label: {
                        AetherProgressButtonLabel(
                            AppLocalization.string("Replay Request"),
                            systemImage: "paperplane.fill",
                            isWorking: isReplaying
                        )
                    }
                    .aetherButton(prominent: true)
                    .controlSize(.small)
                    .lineLimit(1)
                    .fixedSize()
                    .disabled(isReplaying || replayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("mitm-workbench-replay-send")
                }

                if entry.hasTruncatedRequestBody {
                    AetherInlineMessage(
                        text: AppLocalization.string("Original captured request body was truncated at 4,096 bytes. Edit the body below before replaying if needed."),
                        kind: .warning,
                        isCompact: true
                    )
                }

                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    Text(AppLocalization.string("Headers (Key: Value)"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AetherVisual.secondaryText)
                    TextEditor(text: $replayHeadersText)
                        .font(.system(.caption, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(AetherVisual.s2)
                        .frame(height: 88)
                        .background(
                            AetherVisual.cardFill,
                            in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                        )
                }

                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    Text(AppLocalization.string("Request Body"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AetherVisual.secondaryText)
                    TextEditor(text: $replayBodyText)
                        .font(.system(.caption, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(AetherVisual.s2)
                        .frame(height: 88)
                        .background(
                            AetherVisual.cardFill,
                            in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                        )
                }

                if let replayError {
                    AetherInlineMessage(text: replayError, kind: .failure, isCompact: true)
                }

                if let replayResponse {
                    Divider()
                    VStack(alignment: .leading, spacing: AetherVisual.s2) {
                        HStack(spacing: AetherVisual.s2) {
                            statusBadge(for: UInt16(clamping: replayResponse.statusCode))
                            Text(AppLocalization.format("%@ ms", String(replayResponse.elapsedMs)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AetherVisual.secondaryText)
                            Text(
                                replayResponse.usedLocalProxyPort.map {
                                    AppLocalization.format("Via proxy :%@", String($0))
                                } ?? AppLocalization.string("Via URLSession")
                            )
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            Spacer(minLength: AetherVisual.s1)
                            Text(verbatim: formattedBytes(UInt64(replayResponse.byteCount)))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(AetherVisual.tertiaryText)
                        }

                        if replayResponse.wasTruncatedAtLimit {
                            AetherInlineMessage(
                                text: AppLocalization.string("Replay response preview capped at 2 MiB."),
                                kind: .warning,
                                isCompact: true
                            )
                        }

                        if !replayResponse.headers.isEmpty {
                            Text(
                                replayResponse.headers.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
                            )
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(AetherVisual.secondaryText)
                            .textSelection(.enabled)
                        }

                        if !replayResponse.bodyPreview.isEmpty {
                            Text(replayResponse.bodyPreview)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func headersBlock(title: String, headers: [String: String]) -> some View {
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
            if headers.isEmpty {
                Text(AppLocalization.string("None"))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.tertiaryText)
            } else {
                Text(Self.formattedHeaders(headers))
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(AetherVisual.s2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        AetherVisual.subtleFill,
                        in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                    )
            }
        }
    }

    @ViewBuilder
    private func bodyBlock(captureID: UInt64, isRequest: Bool, title: String, bodyText: String) -> some View {
        let jsonPretty = controller.cachedPrettyJSON(captureID: captureID, isRequest: isRequest, bodyText: bodyText)
        let isJSON = jsonPretty != nil
        let jsonTree: [MITMJSONTreeNode]? = (isJSON && bodyDisplayMode == .tree)
            ? controller.cachedJSONTree(captureID: captureID, isRequest: isRequest, bodyText: bodyText)
            : nil

        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            HStack(spacing: AetherVisual.s2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AetherVisual.secondaryText)
                Spacer(minLength: AetherVisual.s2)
                if isJSON {
                    AetherSegmentedPicker(
                        selection: $bodyDisplayMode,
                        options: BodyDisplayMode.allCases.map { .init(value: $0, title: $0.title) },
                        accessibilityLabel: AppLocalization.string("Body Format"),
                        accessibilityIdentifier: "mitm-workbench-body-format"
                    )
                    .controlSize(.small)
                    .fixedSize()
                }
            }
            if bodyText.isEmpty {
                Text(AppLocalization.string("Empty"))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.tertiaryText)
            } else if isJSON, bodyDisplayMode == .tree, let nodes = jsonTree {
                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    ForEach(nodes) { node in
                        MITMJSONTreeRowView(node: node)
                    }
                }
                .padding(AetherVisual.s2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    AetherVisual.subtleFill,
                    in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                )
            } else {
                Text(verbatim: (isJSON && bodyDisplayMode == .pretty) ? (jsonPretty ?? bodyText) : bodyText)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(AetherVisual.s2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        AetherVisual.subtleFill,
                        in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                    )
            }
        }
    }

    private var breakpointsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AetherVisual.s3) {
                if controller.pendingBreakpoints.isEmpty {
                    FeatureEmptyState(
                        symbol: "eye.circle",
                        title: AppLocalization.string("No Flagged Watchpoints"),
                        detail: AppLocalization.string("Configure Watchpoint rules in Settings → Network → HTTPS Decryption (MITM) to flag completed captures here for post-capture inspection, local edits, replay, and HAR export.")
                    )
                    .frame(maxWidth: .infinity, minHeight: AetherVisual.placeholderMinHeight)
                } else {
                    ForEach(controller.pendingBreakpoints) { hit in
                        let isEditing = editingBreakpointID == hit.id
                        VStack(alignment: .leading, spacing: AetherVisual.s2) {
                            AetherWrapPairLayout(horizontalGap: AetherVisual.s2, verticalGap: AetherVisual.s2, trailingWhenStacked: true) {
                                HStack(spacing: AetherVisual.s2) {
                                    Text(verbatim: hit.ruleName)
                                        .font(.callout.weight(.semibold))
                                        .lineLimit(1)
                                    Text(verbatim: "\(hit.method) \(hit.url)")
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(AetherVisual.secondaryText)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                AetherFlowLayout(spacing: AetherVisual.s2) {
                                    if !isEditing {
                                        Button(AppLocalization.string("Inspect & Edit")) {
                                            editingBreakpointID = hit.id
                                            breakpointStatusText = String(hit.statusCode)
                                            breakpointHeadersText = Self.formattedHeaders(hit.headers)
                                            breakpointBodyText = hit.body
                                        }
                                        .aetherButton()
                                        .controlSize(.small)
                                        .lineLimit(1)
                                    }
                                    Button(AppLocalization.string("Save Local Edit")) {
                                        let status = isEditing ? (UInt16(breakpointStatusText) ?? hit.statusCode) : hit.statusCode
                                        let headers = isEditing ? Self.parseHeaders(breakpointHeadersText) : hit.headers
                                        let body = isEditing ? breakpointBodyText : hit.body
                                        controller.resumeBreakpoint(id: hit.id, statusCode: status, headers: headers, body: body)
                                        if isEditing { editingBreakpointID = nil }
                                        statusMessage = AppLocalization.format(
                                            "Saved local edit for watchpoint %@ (applies to local replay & export).",
                                            hit.ruleName
                                        )
                                        statusIsWarningOrError = false
                                    }
                                    .aetherButton(prominent: true)
                                    .controlSize(.small)
                                    .lineLimit(1)
                                    .accessibilityIdentifier("mitm-breakpoint-continue")

                                    Button(AppLocalization.string("Dismiss"), role: .destructive) {
                                        controller.dropBreakpoint(id: hit.id)
                                        if isEditing { editingBreakpointID = nil }
                                    }
                                    .aetherButton()
                                    .controlSize(.small)
                                    .lineLimit(1)
                                }
                            }

                            if isEditing {
                                if hit.phase != .request {
                                    HStack(spacing: AetherVisual.s2) {
                                        Text(AppLocalization.string("Status Code"))
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(AetherVisual.secondaryText)
                                        TextField(AppLocalization.string("Status Code"), text: $breakpointStatusText)
                                            .textFieldStyle(.roundedBorder)
                                            .monospacedDigit()
                                            .frame(width: 84)
                                    }
                                }
                                Text(AppLocalization.string("Headers (Key: Value)"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AetherVisual.secondaryText)
                                TextEditor(text: $breakpointHeadersText)
                                    .font(.system(.caption, design: .monospaced))
                                    .scrollContentBackground(.hidden)
                                    .padding(AetherVisual.s2)
                                    .frame(height: 80)
                                    .background(AetherVisual.cardFill, in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                                            .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                                    }
                                Text(AppLocalization.string("Body"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AetherVisual.secondaryText)
                                TextEditor(text: $breakpointBodyText)
                                    .font(.system(.caption, design: .monospaced))
                                    .scrollContentBackground(.hidden)
                                    .padding(AetherVisual.s2)
                                    .frame(height: 100)
                                    .background(AetherVisual.cardFill, in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                                            .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                                    }
                            }
                        }
                        .padding(AetherVisual.s3)
                        .background(
                            AetherVisual.subtleFill,
                            in: RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func statusBadge(for code: UInt16) -> some View {
        let tint: Color
        switch code {
        case 200..<300: tint = .green
        case 300..<400: tint = .indigo
        case 400..<500: tint = .orange
        default: tint = .red
        }
        return Text(verbatim: "\(code)")
            .font(.caption2.monospacedDigit().weight(.semibold))
            .foregroundStyle(AetherReadableTint(color: tint))
            .padding(.horizontal, AetherVisual.pillHorizontalPadding)
            .padding(.vertical, AetherVisual.sMicro)
            .background(AetherVisual.tintFill(tint), in: Capsule())
    }

    private func selectCapture(_ entry: MITMHTTPCaptureEntry) {
        selectedCaptureID = entry.id
        populateReplayFields(from: entry)
    }

    private func populateReplayFields(from entry: MITMHTTPCaptureEntry) {
        replayMethod = entry.method
        replayURL = entry.url
        replayHeadersText = Self.formattedHeaders(entry.requestHeaders)
        replayBodyText = entry.requestBodyPreview
        replayError = nil
        replayResponse = nil
    }

    private func runPollLoop() async {
        guard tunnel.isConnected, tunnel.mitmConfiguration.isEnabled else {
            return
        }
        while !Task.isCancelled {
            await refreshOnce()
            guard !Task.isCancelled, !isPaused else { break }
            do {
                try await Task.sleep(for: .milliseconds(Self.pollIntervalMilliseconds))
            } catch {
                break
            }
        }
    }

    private func refreshOnce() async {
        guard tunnel.isConnected, tunnel.mitmConfiguration.isEnabled else { return }
        isRefreshing = true
        let fetched = await tunnel.refreshHTTPCaptures()
        isRefreshing = false
        controller.ingestPolledCaptures(fetched, breakpoints: tunnel.mitmConfiguration.breakpoints)
        if selectedCaptureID == nil || !captures.contains(where: { $0.id == selectedCaptureID }) {
            if let first = filteredCaptures.first {
                selectCapture(first)
            }
        }
    }

    private func copyAsCURL(_ entry: MITMHTTPCaptureEntry) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(
            entry.cURLCommand(redactSensitiveHeaders: !includeSensitiveHeadersInExport),
            forType: .string
        )
        if entry.hasTruncatedRequestBody {
            statusMessage = AppLocalization.string(
                "Copied cURL command. Note: request body preview was truncated at 4,096 bytes."
            )
            statusIsWarningOrError = true
        } else {
            statusMessage = AppLocalization.string("Copied cURL command to clipboard.")
            statusIsWarningOrError = false
        }
    }

    private func exportHAR() async {
        let entriesToExport = filteredCaptures
        guard !entriesToExport.isEmpty else { return }

        let panel = NSSavePanel()
        panel.title = AppLocalization.string("Export HTTP Archive (HAR 1.2)")
        panel.nameFieldStringValue = "AetherRoute-Captures.har"
        if let harType = UTType(filenameExtension: "har") {
            panel.allowedContentTypes = [harType, .json]
        } else {
            panel.allowedContentTypes = [.json]
        }

        let response = await panel.begin()
        guard response == .OK, let destinationURL = panel.url else { return }

        do {
            let harData = try MITMHAREncoder.encode(
                entries: entriesToExport,
                redactSensitiveHeaders: !includeSensitiveHeadersInExport
            )
            try harData.write(to: destinationURL, options: .atomic)
            statusMessage = AppLocalization.format(
                "Exported %lld captures to HAR 1.2.",
                Int64(entriesToExport.count)
            )
            statusIsWarningOrError = false
        } catch {
            statusMessage = AppLocalization.format(
                "Failed to export HAR: %@",
                error.localizedDescription
            )
            statusIsWarningOrError = true
        }
    }

    private func startReplay() {
        let trimmedURL = replayURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmedURL),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            replayError = AppLocalization.string("Enter a valid http:// or https:// URL to replay.")
            return
        }

        replayTask?.cancel()
        replayError = nil
        replayResponse = nil
        isReplaying = true

        let method = replayMethod.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let effectiveMethod = method.isEmpty ? "GET" : method
        let headerLines = replayHeadersText
        let bodyString = replayBodyText
        let proxyPort = activeLocalHTTPProxyPort

        replayTask = Task {
            do {
                let response = try await Self.performReplay(
                    url: url,
                    method: effectiveMethod,
                    headerLines: headerLines,
                    bodyString: bodyString,
                    proxyPort: proxyPort
                )
                guard !Task.isCancelled else { return }
                self.replayResponse = response
                self.isReplaying = false
            } catch is CancellationError {
                self.isReplaying = false
            } catch {
                self.replayError = error.localizedDescription
                self.isReplaying = false
            }
        }
    }

    private nonisolated static func performReplay(
        url: URL,
        method: String,
        headerLines: String,
        bodyString: String,
        proxyPort: UInt16?
    ) async throws -> ReplayResponse {
        let started = ContinuousClock.now
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        if let proxyPort {
            config.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: true,
                kCFNetworkProxiesHTTPProxy as String: "127.0.0.1",
                kCFNetworkProxiesHTTPPort as String: Int(proxyPort),
                kCFNetworkProxiesHTTPSEnable as String: true,
                kCFNetworkProxiesHTTPSProxy as String: "127.0.0.1",
                kCFNetworkProxiesHTTPSPort as String: Int(proxyPort),
            ]
        }

        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: url)
        request.httpMethod = method
        for line in headerLines.split(whereSeparator: \.isNewline) {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespacesAndNewlines)
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = name.lowercased()
            guard !name.isEmpty,
                  lower != "host",
                  lower != "content-length",
                  lower != "connection",
                  lower != "transfer-encoding" else { continue }
            request.setValue(value, forHTTPHeaderField: name)
        }
        if !bodyString.isEmpty && method != "GET" && method != "HEAD" {
            request.httpBody = Data(bodyString.utf8)
        }

        let (bytes, urlResponse) = try await session.bytes(for: request)
        var collected = Data()
        var truncated = false
        for try await byte in bytes {
            try Task.checkCancellation()
            if collected.count >= Self.maxReplayPreviewBytes {
                truncated = true
                break
            }
            collected.append(byte)
        }

        let duration = started.duration(to: .now)
        let elapsedMs = Int(
            (Double(duration.components.seconds) * 1_000)
                + (Double(duration.components.attoseconds) / 1_000_000_000_000_000)
        )

        let httpResp = urlResponse as? HTTPURLResponse
        let statusCode = httpResp?.statusCode ?? 0
        let headers: [ReplayHeader] = (httpResp?.allHeaderFields ?? [:])
            .compactMap { key, value in
                ReplayHeader(name: String(describing: key), value: String(describing: value))
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let preview = String(decoding: collected, as: UTF8.self)

        return ReplayResponse(
            statusCode: statusCode,
            elapsedMs: max(0, elapsedMs),
            usedLocalProxyPort: proxyPort,
            headers: headers,
            bodyPreview: preview,
            byteCount: collected.count,
            wasTruncatedAtLimit: truncated
        )
    }

    private static func formattedHeaders(_ headers: [String: String]) -> String {
        headers.keys.sorted().compactMap { key in
            guard let value = headers[key] else { return nil }
            return "\(key): \(value)"
        }.joined(separator: "\n")
    }

    private static func parseHeaders(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines)
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty {
                result[key] = value
            }
        }
        return result
    }

    private static func formatTimestamp(_ unixMs: UInt64) -> String {
        let date = Date(timeIntervalSince1970: Double(unixMs) / 1_000.0)
        return Self.timestampFormatter.string(from: date)
    }

    private static func pathAndQuery(from rawURL: String) -> String {
        guard let components = URLComponents(string: rawURL) else { return rawURL }
        let path = components.path.isEmpty ? "/" : components.path
        if let query = components.query, !query.isEmpty {
            return "\(path)?\(query)"
        }
        return path
    }
}

private struct MITMJSONTreeRowView: View {
    let node: MITMJSONTreeNode
    @State private var isExpanded = true

    var body: some View {
        if let children = node.children, !children.isEmpty {
            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    ForEach(children) { child in
                        MITMJSONTreeRowView(node: child)
                            .padding(.leading, AetherVisual.s3)
                    }
                }
            } label: {
                HStack(spacing: AetherVisual.s1) {
                    Text(verbatim: node.key)
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(verbatim: node.valuePreview)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(AetherVisual.secondaryText)
                }
            }
        } else {
            HStack(alignment: .top, spacing: AetherVisual.s1) {
                Text(verbatim: "\(node.key):")
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.primary)
                Text(verbatim: node.valuePreview)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(valueColor(for: node.kind))
                    .textSelection(.enabled)
            }
        }
    }

    private func valueColor(for kind: MITMJSONTreeNode.ValueKind) -> AnyShapeStyle {
        switch kind {
        case .string:
            return AnyShapeStyle(AetherReadableTint(color: .green))
        case .number:
            return AnyShapeStyle(AetherReadableTint(color: .indigo))
        case .bool:
            return AnyShapeStyle(AetherReadableTint(color: .orange))
        case .null:
            return AnyShapeStyle(AetherVisual.tertiaryText)
        case .object, .array:
            return AnyShapeStyle(AetherVisual.secondaryText)
        }
    }
}
