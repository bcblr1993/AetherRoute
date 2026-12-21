import AetherRouteKit
import AppKit
import SwiftUI

/// Extracted from `MITMSettingsView.swift` to reduce single-file coupling.
/// Provides full CRUD for Decrypted/Bypassed Hosts, URL Rewrites (302/307/Reject),
/// Header & Body Rewrites, Static Mock, Map Local, Breakpoints, and QuickJS Scripts.
struct MITMRulesSheet: View {
    private enum RulesTab: Hashable, CaseIterable {
        case rules
        case mockAndMap
        case breakpoints
        case scripts

        var title: String {
            switch self {
            case .rules:
                AppLocalization.string("Hosts & Rewrites")
            case .mockAndMap:
                AppLocalization.string("Mock & Map Local")
            case .breakpoints:
                AppLocalization.string("Watchpoints")
            case .scripts:
                AppLocalization.string("JS Scripts")
            }
        }
    }

    private static let defaultScriptBody = """
    // Mutate $request or $response, then return $done({ ... })
    """

    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: RulesTab = .rules

    @State private var newHostPattern = ""
    @State private var newBypassHost = ""

    @State private var editingURLRewriteID: UUID?
    @State private var urlMode: MITMURLRewriteMode = .redirect302
    @State private var urlPattern = ""
    @State private var urlReplacement = ""

    @State private var editingHeaderRewriteID: UUID?
    @State private var headerScope: MITMRewriteScope = .responseHeader
    @State private var headerURLPattern = ""
    @State private var headerName = ""
    @State private var headerPattern = ""
    @State private var headerReplacement = ""

    @State private var mockName = ""
    @State private var mockURLPattern = ""
    @State private var mockMethod = "*"
    @State private var mockStatusCodeText = "200"
    @State private var mockContentType = "application/json"
    @State private var mockBody = "{\"mock\":true}"

    @State private var mapLocalName = ""
    @State private var mapLocalURLPattern = ""
    @State private var mapLocalFilePath = ""
    @State private var mapLocalContentType = ""
    @State private var mapLocalStatusCodeText = "200"

    @State private var breakpointName = ""
    @State private var breakpointURLPattern = ""
    @State private var breakpointMethod = "*"
    @State private var breakpointPhase: MITMBreakpointPhase = .both

    @State private var editingScriptID: UUID?
    @State private var scriptName = ""
    @State private var scriptHook: MITMScriptHook = .httpRequest
    @State private var scriptURLPattern = ""
    @State private var scriptTimeoutText = "500"
    @State private var scriptBody = MITMRulesSheet.defaultScriptBody

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: AetherVisual.s3) {
                AetherSheetHeader(
                    symbol: "slider.horizontal.3",
                    title: AppLocalization.string("HTTPS MITM Rules & Scripts"),
                    subtitle: AppLocalization.string("Manage decrypted hosts, rewrites, mocks, watchpoints, and QuickJS scripts."),
                    tint: AppSection.connections.tileColor
                ) {
                    Button(AppLocalization.string("Done")) {
                        dismiss()
                    }
                    .buttonStyle(.aetherGlassProminent(tier: .compact))
                    .keyboardShortcut(.defaultAction)
                }

                AetherSegmentedPicker(
                    selection: $selectedTab,
                    options: RulesTab.allCases.map { .init(value: $0, title: $0.title) },
                    accessibilityLabel: AppLocalization.string("MITM Configuration Section"),
                    accessibilityIdentifier: "mitm-rules-sheet-tabs",
                    equalSegmentWidths: false
                )
            }
            .padding(AetherVisual.s4)

            Divider()

            switch selectedTab {
            case .rules:
                Form {
                    if let message = tunnel.mitmMessage {
                        Section { mitmMessageBanner(message) }
                    }
                    hostPatternsSection
                    bypassHostsSection
                    urlRewritesSection
                    headerBodyRewritesSection
                }
                .aetherSettingsForm(isSheet: true)

            case .mockAndMap:
                Form {
                    if let message = tunnel.mitmMessage {
                        Section { mitmMessageBanner(message) }
                    }
                    staticMocksSection
                    mapLocalSection
                }
                .aetherSettingsForm(isSheet: true)

            case .breakpoints:
                Form {
                    if let message = tunnel.mitmMessage {
                        Section { mitmMessageBanner(message) }
                    }
                    breakpointsSection
                }
                .aetherSettingsForm(isSheet: true)

            case .scripts:
                ScrollView {
                    scriptsDedicatedContainer
                }
            }
        }
        .aetherLargeSheetFrame()
        .onExitCommand { dismiss() }
    }

    private func mitmMessageBanner(_ message: String) -> some View {
        Label(
            message,
            systemImage: tunnel.mitmMessageIsError
                ? "exclamationmark.triangle.fill"
                : "checkmark.circle.fill"
        )
        .font(.caption)
        .foregroundStyle(
            tunnel.mitmMessageIsError
                ? AnyShapeStyle(AetherReadableTint(color: .orange))
                : AnyShapeStyle(AetherVisual.secondaryText)
        )
        .fixedSize(horizontal: false, vertical: true)
    }

    private var hostPatternsSection: some View {
        Section {
            ForEach(tunnel.mitmConfiguration.hostPatterns, id: \.self) { host in
                HStack {
                    Text(verbatim: host)
                        .font(.system(.callout, design: .monospaced))
                    Spacer()
                    Button(role: .destructive) {
                        tunnel.removeMITMHostPattern(host)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help(AppLocalization.string("Remove decrypted host"))
                    .accessibilityLabel(AppLocalization.string("Remove decrypted host"))
                }
            }

            HStack(spacing: AetherVisual.s2) {
                TextField(
                    AppLocalization.string("Hostname pattern (e.g. *.api.example.com)"),
                    text: $newHostPattern
                )
                .textFieldStyle(.roundedBorder)
                Button(AppLocalization.string("Add")) {
                    if tunnel.addMITMHostPattern(newHostPattern) {
                        newHostPattern = ""
                    }
                }
                .aetherButton()
                .controlSize(.small)
            }
        } header: {
            Text(AppLocalization.string("Decrypted Hosts"))
        } footer: {
            Text(
                AppLocalization.string(
                    "Supports exact hostnames and wildcard prefixes (*.example.com). Unmatched domains pass through untouched."
                )
            )
        }
    }

    private var bypassHostsSection: some View {
        Section {
            ForEach(tunnel.mitmConfiguration.bypassHosts, id: \.self) { host in
                HStack {
                    Text(verbatim: host)
                        .font(.system(.callout, design: .monospaced))
                    Spacer()
                    Button(role: .destructive) {
                        tunnel.removeMITMBypassHost(host)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help(AppLocalization.string("Remove bypassed host"))
                    .accessibilityLabel(AppLocalization.string("Remove bypassed host"))
                }
            }

            HStack(spacing: AetherVisual.s2) {
                TextField(
                    AppLocalization.string("Bypass host (e.g. *.bank.com)"),
                    text: $newBypassHost
                )
                .textFieldStyle(.roundedBorder)
                Button(AppLocalization.string("Add")) {
                    if tunnel.addMITMBypassHost(newBypassHost) {
                        newBypassHost = ""
                    }
                }
                .aetherButton()
                .controlSize(.small)

                Button(AppLocalization.string("Reset Defaults")) {
                    tunnel.resetMITMBypassHostsToDefault()
                }
                .aetherButton()
                .controlSize(.small)
            }
        } header: {
            Text(AppLocalization.string("Bypassed Hosts (Never Decrypted)"))
        }
    }

    private var urlRewritesSection: some View {
        Section {
            ForEach(tunnel.mitmConfiguration.urlRewrites) { rule in
                let isEditing = editingURLRewriteID == rule.id
                HStack(spacing: AetherVisual.s2) {
                    Toggle(
                        isOn: Binding(
                            get: { rule.isEnabled },
                            set: { _ in tunnel.toggleMITMURLRewriteRule(id: rule.id) }
                        )
                    ) {
                        Text(verbatim: rule.pattern)
                    }
                    .labelsHidden()

                    Text(rule.mode.displayTitle)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, AetherVisual.sCompact)
                        .padding(.vertical, AetherVisual.sMicro)
                        .background(AetherVisual.tintFill(.accentColor), in: Capsule())

                    VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        Text(verbatim: rule.pattern)
                            .font(.system(.caption, design: .monospaced))
                            .lineLimit(1)
                        if !rule.replacement.isEmpty {
                            Text(verbatim: rule.replacement)
                                .font(.caption2)
                                .foregroundStyle(AetherVisual.secondaryText)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    if isEditing {
                        Text(AppLocalization.string("Editing"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AetherReadableTint(color: .accentColor))
                    }

                    Button {
                        beginEditingURLRewrite(rule)
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .buttonStyle(.borderless)
                    .help(AppLocalization.string("Edit rule"))
                    .accessibilityLabel(AppLocalization.string("Edit URL rewrite rule"))

                    Button(role: .destructive) {
                        if editingURLRewriteID == rule.id {
                            resetURLRewriteEditor()
                        }
                        tunnel.removeMITMURLRewriteRule(id: rule.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help(AppLocalization.string("Remove URL rewrite rule"))
                    .accessibilityLabel(AppLocalization.string("Remove URL rewrite rule"))
                }
                .padding(.horizontal, AetherVisual.s2)
                .padding(.vertical, AetherVisual.sMicro)
                .background(
                    isEditing ? AetherVisual.selectionFill : Color.clear,
                    in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    beginEditingURLRewrite(rule)
                }
            }

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                Picker(AppLocalization.string("Action"), selection: $urlMode) {
                    ForEach(MITMURLRewriteMode.allCases, id: \.self) { mode in
                        Text(mode.displayTitle).tag(mode)
                    }
                }
                .frame(maxWidth: 240)

                TextField(AppLocalization.string("URL Regex Pattern"), text: $urlPattern)
                    .textFieldStyle(.roundedBorder)
                TextField(
                    AppLocalization.string("Redirect Replacement (for 302 / 307)"),
                    text: $urlReplacement
                )
                .textFieldStyle(.roundedBorder)

                HStack(spacing: AetherVisual.s2) {
                    Spacer()
                    if editingURLRewriteID != nil {
                        Button(AppLocalization.string("Cancel")) {
                            resetURLRewriteEditor()
                        }
                        .aetherButton()
                        .controlSize(.small)
                    }
                    Button(
                        editingURLRewriteID == nil
                            ? AppLocalization.string("Add URL Rewrite")
                            : AppLocalization.string("Save URL Rewrite")
                    ) {
                        if let editingID = editingURLRewriteID {
                            if tunnel.updateMITMURLRewriteRule(
                                id: editingID,
                                pattern: urlPattern,
                                replacement: urlReplacement,
                                mode: urlMode
                            ) {
                                resetURLRewriteEditor()
                            }
                        } else if tunnel.addMITMURLRewriteRule(
                            pattern: urlPattern,
                            replacement: urlReplacement,
                            mode: urlMode
                        ) {
                            resetURLRewriteEditor()
                        }
                    }
                    .aetherButton()
                    .controlSize(.small)
                }
            }
        } header: {
            Text(AppLocalization.string("URL Rewrites"))
        }
    }

    private var headerBodyRewritesSection: some View {
        Section {
            ForEach(tunnel.mitmConfiguration.headerBodyRewrites) { rule in
                let isEditing = editingHeaderRewriteID == rule.id
                HStack(spacing: AetherVisual.s2) {
                    Toggle(
                        isOn: Binding(
                            get: { rule.isEnabled },
                            set: { _ in tunnel.toggleMITMHeaderBodyRewriteRule(id: rule.id) }
                        )
                    ) {
                        Text(verbatim: rule.urlPattern)
                    }
                    .labelsHidden()

                    Text(rule.scope.displayTitle)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, AetherVisual.sCompact)
                        .padding(.vertical, AetherVisual.sMicro)
                        .background(AetherVisual.tintFill(.accentColor), in: Capsule())

                    VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        Text(verbatim: rule.urlPattern)
                            .font(.system(.caption, design: .monospaced))
                            .lineLimit(1)
                        Text(
                            verbatim: "\(rule.headerName.map { "\($0): " } ?? "")\(rule.pattern) → \(rule.replacement)"
                        )
                        .font(.caption2)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .lineLimit(1)
                    }

                    Spacer()

                    if isEditing {
                        Text(AppLocalization.string("Editing"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AetherReadableTint(color: .accentColor))
                    }

                    Button {
                        beginEditingHeaderRewrite(rule)
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .buttonStyle(.borderless)
                    .help(AppLocalization.string("Edit rule"))
                    .accessibilityLabel(AppLocalization.string("Edit header or body rewrite rule"))

                    Button(role: .destructive) {
                        if editingHeaderRewriteID == rule.id {
                            resetHeaderRewriteEditor()
                        }
                        tunnel.removeMITMHeaderBodyRewriteRule(id: rule.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help(AppLocalization.string("Remove header or body rewrite rule"))
                    .accessibilityLabel(AppLocalization.string("Remove header or body rewrite rule"))
                }
                .padding(.horizontal, AetherVisual.s2)
                .padding(.vertical, AetherVisual.sMicro)
                .background(
                    isEditing ? AetherVisual.selectionFill : Color.clear,
                    in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    beginEditingHeaderRewrite(rule)
                }
            }

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                Picker(AppLocalization.string("Scope"), selection: $headerScope) {
                    ForEach(MITMRewriteScope.allCases, id: \.self) { scope in
                        Text(scope.displayTitle).tag(scope)
                    }
                }
                .frame(maxWidth: 240)

                TextField(AppLocalization.string("URL Regex Pattern"), text: $headerURLPattern)
                    .textFieldStyle(.roundedBorder)

                if headerScope == .requestHeader || headerScope == .responseHeader {
                    TextField(AppLocalization.string("Header Name (e.g. User-Agent)"), text: $headerName)
                        .textFieldStyle(.roundedBorder)
                }

                TextField(AppLocalization.string("Match Regex"), text: $headerPattern)
                    .textFieldStyle(.roundedBorder)
                TextField(AppLocalization.string("Replacement Value"), text: $headerReplacement)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: AetherVisual.s2) {
                    Spacer()
                    if editingHeaderRewriteID != nil {
                        Button(AppLocalization.string("Cancel")) {
                            resetHeaderRewriteEditor()
                        }
                        .aetherButton()
                        .controlSize(.small)
                    }
                    Button(
                        editingHeaderRewriteID == nil
                            ? AppLocalization.string("Add Rewrite Rule")
                            : AppLocalization.string("Save Rewrite Rule")
                    ) {
                        if let editingID = editingHeaderRewriteID {
                            if tunnel.updateMITMHeaderBodyRewriteRule(
                                id: editingID,
                                scope: headerScope,
                                urlPattern: headerURLPattern,
                                headerName: headerName,
                                pattern: headerPattern,
                                replacement: headerReplacement
                            ) {
                                resetHeaderRewriteEditor()
                            }
                        } else if tunnel.addMITMHeaderBodyRewriteRule(
                            scope: headerScope,
                            urlPattern: headerURLPattern,
                            headerName: headerName,
                            pattern: headerPattern,
                            replacement: headerReplacement
                        ) {
                            resetHeaderRewriteEditor()
                        }
                    }
                    .aetherButton()
                    .controlSize(.small)
                }
            }
        } header: {
            Text(AppLocalization.string("Header & Body Rewrites"))
        }
    }

    private var staticMocksSection: some View {
        Section {
            ForEach(tunnel.mitmConfiguration.staticMocks) { rule in
                HStack(spacing: AetherVisual.s2) {
                    Toggle(
                        isOn: Binding(
                            get: { rule.isEnabled },
                            set: { _ in tunnel.toggleMITMStaticMockRule(id: rule.id) }
                        )
                    ) {
                        Text(verbatim: rule.name)
                    }
                    .labelsHidden()

                    Text(verbatim: "\(rule.statusCode)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, AetherVisual.sCompact)
                        .padding(.vertical, AetherVisual.sMicro)
                        .background(AetherVisual.tintFill(.green), in: Capsule())

                    VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        Text(verbatim: rule.name)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        Text(verbatim: rule.urlPattern)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer()

                    Button(role: .destructive) {
                        tunnel.removeMITMStaticMockRule(id: rule.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help(AppLocalization.string("Remove static mock rule"))
                    .accessibilityLabel(AppLocalization.string("Remove static mock rule"))
                }
            }

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s2) {
                    TextField(AppLocalization.string("Mock Rule Name"), text: $mockName)
                        .textFieldStyle(.roundedBorder)
                    TextField(AppLocalization.string("Method"), text: $mockMethod)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                    TextField(AppLocalization.string("Status Code"), text: $mockStatusCodeText)
                        .textFieldStyle(.roundedBorder)
                        .monospacedDigit()
                        .frame(width: 80)
                }
                TextField(AppLocalization.string("URL Regex Pattern"), text: $mockURLPattern)
                    .textFieldStyle(.roundedBorder)
                TextField(AppLocalization.string("Content-Type"), text: $mockContentType)
                    .textFieldStyle(.roundedBorder)
                TextField(AppLocalization.string("Static Response Body"), text: $mockBody)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.caption, design: .monospaced))

                HStack {
                    Spacer()
                    Button(AppLocalization.string("Add Static Mock")) {
                        let status = Int(mockStatusCodeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 200
                        var headers: [String: String] = [:]
                        let ct = mockContentType.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !ct.isEmpty { headers["Content-Type"] = ct }
                        if tunnel.addMITMStaticMockRule(
                            name: mockName,
                            urlPattern: mockURLPattern,
                            method: mockMethod == "*" ? nil : mockMethod,
                            statusCode: status,
                            responseHeaders: headers,
                            responseBody: mockBody
                        ) {
                            mockName = ""
                            mockURLPattern = ""
                        }
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .accessibilityIdentifier("mitm-add-static-mock-button")
                }
            }
        } header: {
            Text(AppLocalization.string("Static Mock Responses"))
        }
    }

    private var mapLocalSection: some View {
        Section {
            ForEach(tunnel.mitmConfiguration.mapLocalRules) { rule in
                HStack(spacing: AetherVisual.s2) {
                    Toggle(
                        isOn: Binding(
                            get: { rule.isEnabled },
                            set: { _ in tunnel.toggleMITMMapLocalRule(id: rule.id) }
                        )
                    ) {
                        Text(verbatim: rule.name)
                    }
                    .labelsHidden()

                    VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        Text(verbatim: rule.name)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        Text(verbatim: "\(rule.urlPattern) → \(rule.localFilePath)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer()

                    Button(role: .destructive) {
                        tunnel.removeMITMMapLocalRule(id: rule.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help(AppLocalization.string("Remove map local rule"))
                    .accessibilityLabel(AppLocalization.string("Remove map local rule"))
                }
            }

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s2) {
                    TextField(AppLocalization.string("Map Local Name"), text: $mapLocalName)
                        .textFieldStyle(.roundedBorder)
                    TextField(AppLocalization.string("Status Code"), text: $mapLocalStatusCodeText)
                        .textFieldStyle(.roundedBorder)
                        .monospacedDigit()
                        .frame(width: 80)
                }
                TextField(AppLocalization.string("URL Regex Pattern"), text: $mapLocalURLPattern)
                    .textFieldStyle(.roundedBorder)
                HStack(spacing: AetherVisual.s2) {
                    TextField(AppLocalization.string("Local File Path"), text: $mapLocalFilePath)
                        .textFieldStyle(.roundedBorder)
                    Button(AppLocalization.string("Choose File…")) {
                        chooseMapLocalFile()
                    }
                    .aetherButton()
                    .controlSize(.small)
                }
                TextField(AppLocalization.string("Content-Type (optional)"), text: $mapLocalContentType)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Spacer()
                    Button(AppLocalization.string("Add Map Local")) {
                        let status = Int(mapLocalStatusCodeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 200
                        if tunnel.addMITMMapLocalRule(
                            name: mapLocalName,
                            urlPattern: mapLocalURLPattern,
                            localFilePath: mapLocalFilePath,
                            contentType: mapLocalContentType,
                            statusCode: status
                        ) {
                            mapLocalName = ""
                            mapLocalURLPattern = ""
                            mapLocalFilePath = ""
                            mapLocalContentType = ""
                        }
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .accessibilityIdentifier("mitm-add-map-local-button")
                }
            }
        } header: {
            Text(AppLocalization.string("Map Local Files"))
        }
    }

    private var breakpointsSection: some View {
        Section {
            ForEach(tunnel.mitmConfiguration.breakpoints) { rule in
                HStack(spacing: AetherVisual.s2) {
                    Toggle(
                        isOn: Binding(
                            get: { rule.isEnabled },
                            set: { _ in tunnel.toggleMITMBreakpointRule(id: rule.id) }
                        )
                    ) {
                        Text(verbatim: rule.name)
                    }
                    .labelsHidden()

                    Text(rule.phase.displayTitle)
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, AetherVisual.sCompact)
                        .padding(.vertical, AetherVisual.sMicro)
                        .background(AetherVisual.tintFill(.orange), in: Capsule())

                    VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        Text(verbatim: rule.name)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        Text(verbatim: rule.urlPattern)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer()

                    Button(role: .destructive) {
                        tunnel.removeMITMBreakpointRule(id: rule.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help(AppLocalization.string("Remove watchpoint rule"))
                    .accessibilityLabel(AppLocalization.string("Remove watchpoint rule"))
                }
            }

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s2) {
                    TextField(AppLocalization.string("Watchpoint Name"), text: $breakpointName)
                        .textFieldStyle(.roundedBorder)
                    TextField(AppLocalization.string("Method"), text: $breakpointMethod)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                    Picker(AppLocalization.string("Phase"), selection: $breakpointPhase) {
                        ForEach(MITMBreakpointPhase.allCases, id: \.self) { phase in
                            Text(phase.displayTitle).tag(phase)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                TextField(AppLocalization.string("URL Regex Pattern"), text: $breakpointURLPattern)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Spacer()
                    Button(AppLocalization.string("Add Watchpoint")) {
                        if tunnel.addMITMBreakpointRule(
                            name: breakpointName,
                            urlPattern: breakpointURLPattern,
                            method: breakpointMethod == "*" ? nil : breakpointMethod,
                            phase: breakpointPhase
                        ) {
                            breakpointName = ""
                            breakpointURLPattern = ""
                        }
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .accessibilityIdentifier("mitm-add-breakpoint-button")
                }
            }
        } header: {
            Text(AppLocalization.string("Capture Watchpoints"))
        } footer: {
            Text(AppLocalization.string("Matching HTTP captures are flagged after completion in the HTTP Capture Workbench for post-capture inspection, local edits, replay, and HAR export."))
        }
    }

    private var scriptsDedicatedContainer: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            if let message = tunnel.mitmMessage {
                mitmMessageBanner(message)
            }

            AetherSectionHeader(
                title: AppLocalization.string("Sandboxed HTTP JS Scripts"),
                count: tunnel.mitmConfiguration.scripts.isEmpty ? nil : tunnel.mitmConfiguration.scripts.count
            )

            if tunnel.mitmConfiguration.scripts.isEmpty {
                Text(AppLocalization.string("No scripts configured yet. Add a script below to mutate decrypted requests or responses."))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AetherVisual.cardPadding)
                    .aetherPanel()
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(tunnel.mitmConfiguration.scripts) { rule in
                            let isEditing = editingScriptID == rule.id
                            HStack(spacing: AetherVisual.s2) {
                                Toggle(
                                    isOn: Binding(
                                        get: { rule.isEnabled },
                                        set: { _ in tunnel.toggleMITMJSScriptRule(id: rule.id) }
                                    )
                                ) {
                                    Text(verbatim: rule.name)
                                }
                                .toggleStyle(AetherCompactLiquidSwitchToggleStyle())
                                .labelsHidden()

                                Text(rule.hook.displayTitle)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                    .fixedSize()
                                    .padding(.horizontal, AetherVisual.sCompact)
                                    .padding(.vertical, AetherVisual.sMicro)
                                    .background(AetherVisual.tintFill(AetherVisual.dynamicThemeAccent), in: Capsule())

                                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                                    Text(verbatim: rule.name)
                                        .font(.callout)
                                        .lineLimit(1)
                                    Text(
                                        AppLocalization.format(
                                            "%@ · %@ ms",
                                            rule.urlPattern,
                                            String(rule.timeoutMs)
                                        )
                                    )
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(AetherVisual.secondaryText)
                                    .lineLimit(1)
                                }

                                Spacer()

                                if isEditing {
                                    Text(AppLocalization.string("Editing"))
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(AetherReadableTint(color: .accentColor))
                                }

                                Button {
                                    beginEditingScript(rule)
                                } label: {
                                    Image(systemName: "pencil")
                                }
                                .buttonStyle(.borderless)
                                .help(AppLocalization.string("Edit script"))
                                .accessibilityLabel(AppLocalization.string("Edit script"))

                                Button(role: .destructive) {
                                    if editingScriptID == rule.id {
                                        resetScriptEditor()
                                    }
                                    tunnel.removeMITMJSScriptRule(id: rule.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help(AppLocalization.string("Remove script"))
                                .accessibilityLabel(AppLocalization.string("Remove script"))
                            }
                            .padding(.horizontal, AetherVisual.s3)
                            .padding(.vertical, AetherVisual.s2)
                            .frame(minHeight: AetherVisual.listRowHeight)
                            .background(isEditing ? AetherVisual.selectionFill : Color.clear)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                beginEditingScript(rule)
                            }

                            if rule.id != tunnel.mitmConfiguration.scripts.last?.id {
                                Divider().padding(.leading, AetherVisual.s3)
                            }
                        }
                    }
                }
                .frame(maxHeight: 170)
                .aetherPanel()
            }

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s2) {
                    TextField(AppLocalization.string("Script Name"), text: $scriptName)
                        .textFieldStyle(.roundedBorder)

                    Picker(AppLocalization.string("Hook"), selection: $scriptHook) {
                        ForEach(MITMScriptHook.allCases, id: \.self) { hook in
                            Text(hook.displayTitle).tag(hook)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 170)

                    TextField(AppLocalization.string("Timeout ms"), text: $scriptTimeoutText)
                        .textFieldStyle(.roundedBorder)
                        .monospacedDigit()
                        .frame(width: 84)
                }

                TextField(AppLocalization.string("URL Regex Pattern"), text: $scriptURLPattern)
                    .textFieldStyle(.roundedBorder)

                TextEditor(text: $scriptBody)
                    .font(.system(.caption, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(AetherVisual.s2)
                    .frame(minHeight: AetherVisual.placeholderMinHeight, maxHeight: .infinity)
                    .background(
                        AetherVisual.cardFill,
                        in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                            .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                    )

                HStack(spacing: AetherVisual.s2) {
                    Text(
                        AppLocalization.string(
                            "Each script runs inside an isolated QuickJS runtime capped at 16 MiB memory and 1–2000 ms execution time."
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: AetherVisual.s2)

                    if editingScriptID != nil {
                        Button(AppLocalization.string("Cancel")) {
                            resetScriptEditor()
                        }
                        .aetherButton()
                        .controlSize(.small)
                    }

                    Button(
                        editingScriptID == nil
                            ? AppLocalization.string("Add Script")
                            : AppLocalization.string("Save Script")
                    ) {
                        let timeout = Int(scriptTimeoutText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 500
                        if let editingID = editingScriptID {
                            if tunnel.updateMITMJSScriptRule(
                                id: editingID,
                                name: scriptName,
                                hook: scriptHook,
                                urlPattern: scriptURLPattern,
                                scriptBody: scriptBody,
                                timeoutMs: timeout
                            ) {
                                resetScriptEditor()
                            }
                        } else if tunnel.addMITMJSScriptRule(
                            name: scriptName,
                            hook: scriptHook,
                            urlPattern: scriptURLPattern,
                            scriptBody: scriptBody,
                            timeoutMs: timeout
                        ) {
                            resetScriptEditor()
                        }
                    }
                    .aetherButton(prominent: editingScriptID != nil)
                    .controlSize(.small)
                }
            }
            .padding(AetherVisual.cardPadding)
            .aetherPanel()
        }
        .padding(AetherVisual.s4)
    }

    private func chooseMapLocalFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            mapLocalFilePath = url.path
            if mapLocalName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                mapLocalName = url.lastPathComponent
            }
        }
    }

    private func beginEditingURLRewrite(_ rule: MITMURLRewriteRule) {
        editingURLRewriteID = rule.id
        urlMode = rule.mode
        urlPattern = rule.pattern
        urlReplacement = rule.replacement
    }

    private func resetURLRewriteEditor() {
        editingURLRewriteID = nil
        urlMode = .redirect302
        urlPattern = ""
        urlReplacement = ""
    }

    private func beginEditingHeaderRewrite(_ rule: MITMHeaderBodyRewriteRule) {
        editingHeaderRewriteID = rule.id
        headerScope = rule.scope
        headerURLPattern = rule.urlPattern
        headerName = rule.headerName ?? ""
        headerPattern = rule.pattern
        headerReplacement = rule.replacement
    }

    private func resetHeaderRewriteEditor() {
        editingHeaderRewriteID = nil
        headerScope = .responseHeader
        headerURLPattern = ""
        headerName = ""
        headerPattern = ""
        headerReplacement = ""
    }

    private func beginEditingScript(_ rule: MITMJSScriptRule) {
        editingScriptID = rule.id
        scriptName = rule.name
        scriptHook = rule.hook
        scriptURLPattern = rule.urlPattern
        scriptTimeoutText = String(rule.timeoutMs)
        scriptBody = rule.scriptBody
    }

    private func resetScriptEditor() {
        editingScriptID = nil
        scriptName = ""
        scriptHook = .httpRequest
        scriptURLPattern = ""
        scriptTimeoutText = "500"
        scriptBody = Self.defaultScriptBody
    }
}

extension MITMURLRewriteMode {
    var displayTitle: String {
        switch self {
        case .redirect302:
            AppLocalization.string("302 Redirect")
        case .redirect307:
            AppLocalization.string("307 Redirect")
        case .reject:
            AppLocalization.string("Reject")
        case .reject200:
            AppLocalization.string("Reject 200")
        case .rejectDict:
            AppLocalization.string("Reject JSON")
        }
    }
}

extension MITMRewriteScope {
    var displayTitle: String {
        switch self {
        case .requestHeader:
            AppLocalization.string("Request Header")
        case .responseHeader:
            AppLocalization.string("Response Header")
        case .requestBody:
            AppLocalization.string("Request Body")
        case .responseBody:
            AppLocalization.string("Response Body")
        }
    }
}

extension MITMScriptHook {
    var displayTitle: String {
        switch self {
        case .httpRequest:
            AppLocalization.string("HTTP Request")
        case .httpResponse:
            AppLocalization.string("HTTP Response")
        }
    }
}

extension MITMBreakpointPhase {
    var displayTitle: String {
        switch self {
        case .request:
            AppLocalization.string("Request")
        case .response:
            AppLocalization.string("Response")
        case .both:
            AppLocalization.string("Request & Response")
        }
    }
}
