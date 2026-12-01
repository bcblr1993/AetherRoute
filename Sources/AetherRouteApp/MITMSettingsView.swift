import AetherRouteKit
import SwiftUI

struct MITMSettingsSection: View {
    @EnvironmentObject private var tunnel: TunnelManager

    @State private var isRulesSheetPresented = false
    @State private var isRegenerateConfirmPresented = false
    @State private var newHostPattern = ""
    @State private var isRootCATrusted = false
    @State private var isCheckingTrust = false

    var body: some View {
        Section {
            Toggle(
                AppLocalization.string("Enable HTTPS Decryption (MITM)"),
                isOn: Binding(
                    get: { tunnel.mitmConfiguration.isEnabled },
                    set: { tunnel.setMITMEnabled($0) }
                )
            )
            .accessibilityIdentifier("mitm-enable-toggle")

            LabeledContent(AppLocalization.string("Root CA certificate")) {
                VStack(alignment: .trailing, spacing: AetherVisual.s2) {
                    if let fingerprint = tunnel.mitmCAFingerprint, !fingerprint.isEmpty {
                        HStack(spacing: AetherVisual.s2) {
                            caTrustBadge
                            Text(fingerprint)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(AetherVisual.secondaryText)
                                .textSelection(.enabled)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: 220, alignment: .trailing)
                        }
                    } else {
                        Text(AppLocalization.string("Not generated yet"))
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                    }

                    VStack(alignment: .trailing, spacing: AetherVisual.s2) {
                        HStack(spacing: AetherVisual.s2) {
                            if tunnel.mitmCAFingerprint != nil {
                                AetherCopyButton(
                                    title: Text(AppLocalization.string("Copy Fingerprint")),
                                    systemImage: "doc.on.doc",
                                    copiedTitle: Text(AppLocalization.string("Copied")),
                                    action: { tunnel.copyMITMCAFingerprint() }
                                )
                                .aetherButton()
                                .controlSize(.small)
                                .lineLimit(1)
                                .fixedSize()
                            } else {
                                Button(AppLocalization.string("Generate CA")) {
                                    Task { await tunnel.ensureMITMCA() }
                                }
                                .aetherButton()
                                .controlSize(.small)
                                .lineLimit(1)
                                .fixedSize()
                            }

                            Button(AppLocalization.string("Export PEM...")) {
                                Task { await tunnel.exportMITMCACertificatePEM() }
                            }
                            .aetherButton()
                            .controlSize(.small)
                            .lineLimit(1)
                            .fixedSize()
                            .accessibilityIdentifier("mitm-export-ca-button")
                        }

                        HStack(spacing: AetherVisual.s2) {
                            if tunnel.mitmCAFingerprint != nil && !isRootCATrusted {
                                Button(AppLocalization.string("Open Keychain Access")) {
                                    tunnel.openKeychainAccess()
                                }
                                .aetherButton()
                                .controlSize(.small)
                                .lineLimit(1)
                                .fixedSize()
                                .accessibilityIdentifier("mitm-open-keychain-button")
                            }

                            Button(AppLocalization.string("Regenerate CA")) {
                                isRegenerateConfirmPresented = true
                            }
                            .aetherButton()
                            .controlSize(.small)
                            .lineLimit(1)
                            .fixedSize()
                        }
                    }

                    if tunnel.mitmCAFingerprint != nil && !isRootCATrusted {
                        HStack(spacing: AetherVisual.s2) {
                            Text(
                                AppLocalization.string(
                                    "Export PEM, double-click it to import into Keychain Access, and set SSL trust to Always Trust."
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.trailing)

                            Button(AppLocalization.string("Recheck")) {
                                Task { await refreshRootCATrust() }
                            }
                            .buttonStyle(.link)
                            .font(.caption)
                            .disabled(isCheckingTrust)
                        }
                    }
                }
            }
            .task(id: tunnel.mitmCAFingerprint) {
                await refreshRootCATrust()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await refreshRootCATrust() }
            }

            if tunnel.mitmConfiguration.isEnabled {
                HStack(spacing: AetherVisual.s2) {
                    TextField(
                        AppLocalization.string("Hostname pattern (e.g. *.api.example.com)"),
                        text: $newHostPattern
                    )
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        submitHostPattern()
                    }

                    Button(AppLocalization.string("Add Host")) {
                        submitHostPattern()
                    }
                    .aetherButton()
                    .controlSize(.small)
                }

                if !tunnel.mitmConfiguration.hostPatterns.isEmpty {
                    ForEach(tunnel.mitmConfiguration.hostPatterns, id: \.self) { host in
                        HStack(spacing: AetherVisual.s2) {
                            Text(host)
                                .font(.system(.callout, design: .monospaced))
                                .lineLimit(1)
                            Spacer(minLength: AetherVisual.s2)
                            Button(role: .destructive) {
                                tunnel.removeMITMHostPattern(host)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help(AppLocalization.string("Remove host pattern"))
                        }
                    }
                } else {
                    Text(
                        AppLocalization.string(
                            "Add at least one hostname pattern (such as httpbin.org or *.example.com) to begin decrypting HTTPS traffic."
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(AetherReadableTint(color: .orange))
                }
            }

            LabeledContent(AppLocalization.string("MITM rules & scripts")) {
                HStack(spacing: AetherVisual.s2) {
                    Text(
                        AppLocalization.format(
                            "%@ hosts · %@ URL · %@ body/header · %@ JS",
                            String(tunnel.mitmConfiguration.hostPatterns.count),
                            String(tunnel.mitmConfiguration.urlRewrites.count),
                            String(tunnel.mitmConfiguration.headerBodyRewrites.count),
                            String(tunnel.mitmConfiguration.scripts.count)
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)

                    Button(AppLocalization.string("Configure...")) {
                        isRulesSheetPresented = true
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .accessibilityIdentifier("mitm-configure-rules-button")
                }
            }

            if let statusMessage = tunnel.mitmMessage {
                Label(
                    statusMessage,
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
        } header: {
            Text(AppLocalization.string("HTTPS Decryption (MITM)"))
        } footer: {
            Text(
                AppLocalization.string(
                    "Decrypts HTTPS traffic only for matched hostnames using a local ECDSA P-256 Root CA stored in your macOS Keychain. Apple and localhost domains are bypassed by default, and JavaScript hooks run inside a memory- and time-limited QuickJS sandbox."
                )
            )
        }
        .sheet(isPresented: $isRulesSheetPresented) {
            MITMRulesSheet()
                .environmentObject(tunnel)
        }
        .alert(
            AppLocalization.string("Regenerate MITM Root CA?"),
            isPresented: $isRegenerateConfirmPresented
        ) {
            Button(AppLocalization.string("Regenerate CA"), role: .destructive) {
                Task { await tunnel.regenerateMITMCA() }
            }
            Button(AppLocalization.string("Cancel"), role: .cancel) {}
        } message: {
            Text(
                AppLocalization.string(
                    "Replacing the Root CA requires exporting and re-trusting the new certificate in Keychain Access before browsers accept MITM HTTPS connections."
                )
            )
        }
    }

    private func submitHostPattern() {
        if tunnel.addMITMHostPattern(newHostPattern) {
            newHostPattern = ""
        }
    }

    @ViewBuilder
    private var caTrustBadge: some View {
        if isRootCATrusted {
            Label(AppLocalization.string("Trusted in Keychain"), systemImage: "checkmark.seal.fill")
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(AetherReadableTint(color: .green))
                .padding(.horizontal, AetherVisual.pillHorizontalPadding)
                .padding(.vertical, AetherVisual.pillVerticalPadding)
                .background(AetherVisual.tintFill(.green), in: Capsule())
                .accessibilityIdentifier("mitm-ca-trusted-badge")
        } else {
            Label(AppLocalization.string("Not Yet Trusted"), systemImage: "exclamationmark.shield.fill")
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(AetherReadableTint(color: .orange))
                .padding(.horizontal, AetherVisual.pillHorizontalPadding)
                .padding(.vertical, AetherVisual.pillVerticalPadding)
                .background(AetherVisual.tintFill(.orange), in: Capsule())
                .accessibilityIdentifier("mitm-ca-untrusted-badge")
        }
    }

    private func refreshRootCATrust() async {
        guard tunnel.mitmCAFingerprint != nil else {
            isRootCATrusted = false
            return
        }
        isCheckingTrust = true
        let trusted = await tunnel.checkMITMRootCATrust()
        isCheckingTrust = false
        isRootCATrusted = trusted
    }
}

private struct MITMRulesSheet: View {
    private enum RulesTab: Hashable, CaseIterable {
        case rules
        case scripts

        var title: String {
            switch self {
            case .rules:
                AppLocalization.string("Hosts & Rewrites")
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

    @State private var editingScriptID: UUID?
    @State private var scriptName = ""
    @State private var scriptHook: MITMScriptHook = .httpRequest
    @State private var scriptURLPattern = ""
    @State private var scriptTimeoutText = "500"
    @State private var scriptBody = MITMRulesSheet.defaultScriptBody

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: AetherVisual.s3) {
                Text(AppLocalization.string("HTTPS MITM Rules & Scripts"))
                    .font(.headline)

                Spacer(minLength: AetherVisual.s2)

                AetherSegmentedPicker(
                    selection: $selectedTab,
                    options: RulesTab.allCases.map { .init(value: $0, title: $0.title) },
                    accessibilityLabel: AppLocalization.string("MITM Configuration Section"),
                    accessibilityIdentifier: "mitm-rules-sheet-tabs"
                )
                .fixedSize()

                Button(AppLocalization.string("Done")) {
                    dismiss()
                }
                .aetherButton(prominent: true)
                .keyboardShortcut(.defaultAction)
            }
            .padding(AetherVisual.s4)

            Divider()

            if selectedTab == .rules {
                Form {
                    if let message = tunnel.mitmMessage {
                        Section {
                            mitmMessageBanner(message)
                        }
                    }

                    hostPatternsSection
                    bypassHostsSection
                    urlRewritesSection
                    headerBodyRewritesSection
                }
                .aetherSettingsForm(isSheet: true)
            } else {
                scriptsDedicatedContainer
            }
        }
        .aetherLargeSheetFrame()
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
                    Text(host)
                        .font(.system(.callout, design: .monospaced))
                    Spacer()
                    Button(role: .destructive) {
                        tunnel.removeMITMHostPattern(host)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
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
                    Text(host)
                        .font(.system(.callout, design: .monospaced))
                    Spacer()
                    Button(role: .destructive) {
                        tunnel.removeMITMBypassHost(host)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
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
                        Text(rule.pattern)
                            .font(.system(.caption, design: .monospaced))
                            .lineLimit(1)
                        if !rule.replacement.isEmpty {
                            Text(rule.replacement)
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

                    Button(role: .destructive) {
                        if editingURLRewriteID == rule.id {
                            resetURLRewriteEditor()
                        }
                        tunnel.removeMITMURLRewriteRule(id: rule.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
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
                    AppLocalization.string("Redirect Replacement (for 302)"),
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
                        Text(rule.urlPattern)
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

                    Button(role: .destructive) {
                        if editingHeaderRewriteID == rule.id {
                            resetHeaderRewriteEditor()
                        }
                        tunnel.removeMITMHeaderBodyRewriteRule(id: rule.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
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

    /// Dedicated non-Form container so outer Form scrolling never fights the
    /// multi-line QuickJS `TextEditor` scroll view.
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
                                .labelsHidden()

                                Text(rule.hook.displayTitle)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                    .fixedSize()
                                    .padding(.horizontal, AetherVisual.sCompact)
                                    .padding(.vertical, AetherVisual.sMicro)
                                    .background(AetherVisual.tintFill(.accentColor), in: Capsule())

                                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                                    Text(rule.name)
                                        .font(.callout)
                                        .lineLimit(1)
                                    Text(
                                        AppLocalization.format(
                                            "%@ · %@ ms",
                                            rule.urlPattern,
                                            String(rule.timeoutMs)
                                        )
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
                                    beginEditingScript(rule)
                                } label: {
                                    Image(systemName: "pencil")
                                }
                                .buttonStyle(.borderless)
                                .help(AppLocalization.string("Edit script"))

                                Button(role: .destructive) {
                                    if editingScriptID == rule.id {
                                        resetScriptEditor()
                                    }
                                    tunnel.removeMITMJSScriptRule(id: rule.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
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
                        Color(nsColor: .textBackgroundColor),
                        in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                            .stroke(AetherVisual.cardStroke, lineWidth: 1)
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

private extension MITMURLRewriteMode {
    var displayTitle: String {
        switch self {
        case .redirect302:
            AppLocalization.string("302 Redirect")
        case .reject:
            AppLocalization.string("Reject")
        case .reject200:
            AppLocalization.string("Reject 200")
        case .rejectDict:
            AppLocalization.string("Reject JSON")
        }
    }
}

private extension MITMRewriteScope {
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

private extension MITMScriptHook {
    var displayTitle: String {
        switch self {
        case .httpRequest:
            AppLocalization.string("HTTP Request")
        case .httpResponse:
            AppLocalization.string("HTTP Response")
        }
    }
}
