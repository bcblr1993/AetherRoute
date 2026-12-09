import AetherRouteKit
import SwiftUI

struct MITMSettingsSection: View {
    @EnvironmentObject private var tunnel: TunnelManager

    @State private var isRulesSheetPresented = false
    @State private var isCAOnboardingPresented = false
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
                            Text(verbatim: fingerprint)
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

                    VStack(alignment: .trailing, spacing: AetherVisual.glassMinimumSpacing) {
                        caPrimaryActionRow
                        caSecondaryActionRow
                    }

                    if tunnel.mitmCAFingerprint != nil && !isRootCATrusted {
                        HStack(spacing: AetherVisual.s2) {
                            Text(
                                AppLocalization.string(
                                    "Use Install & Trust Guide to add the Root CA to Keychain Access or download it on LAN mobile devices."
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
                    .buttonStyle(.aetherGlassProminent(tier: .compact))
                }

                if !tunnel.mitmConfiguration.hostPatterns.isEmpty {
                    ForEach(tunnel.mitmConfiguration.hostPatterns, id: \.self) { host in
                        HStack(spacing: AetherVisual.s2) {
                            Text(verbatim: host)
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
                            "%@ hosts · %@ URL · %@ mock/map · %@ BP · %@ JS",
                            String(tunnel.mitmConfiguration.hostPatterns.count),
                            String(tunnel.mitmConfiguration.urlRewrites.count),
                            String(tunnel.mitmConfiguration.staticMocks.count + tunnel.mitmConfiguration.mapLocalRules.count),
                            String(tunnel.mitmConfiguration.breakpoints.count),
                            String(tunnel.mitmConfiguration.scripts.count)
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)

                    Button(AppLocalization.string("Configure...")) {
                        isRulesSheetPresented = true
                    }
                    .buttonStyle(.aetherGlassCapsule(tier: .compact))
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
        .sheet(isPresented: $isCAOnboardingPresented) {
            MITMCertificateOnboardingSheet()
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

    @ViewBuilder
    private var caPrimaryActionRow: some View {
        let row = HStack(spacing: AetherVisual.glassMinimumSpacing) {
            if isRootCATrusted {
                Button(AppLocalization.string("Install & Trust Guide…")) {
                    isCAOnboardingPresented = true
                }
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier("mitm-ca-onboarding-button")
            } else {
                Button(AppLocalization.string("Install & Trust Guide…")) {
                    isCAOnboardingPresented = true
                }
                .buttonStyle(.aetherGlassProminent(tier: .compact))
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier("mitm-ca-onboarding-button")
            }

            if tunnel.mitmCAFingerprint != nil {
                AetherCopyButton(
                    title: Text(AppLocalization.string("Copy Fingerprint")),
                    systemImage: "doc.on.doc",
                    copiedTitle: Text(AppLocalization.string("Copied")),
                    action: { tunnel.copyMITMCAFingerprint() }
                )
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .lineLimit(1)
                .fixedSize()
            } else {
                Button(AppLocalization.string("Generate CA")) {
                    Task { await tunnel.ensureMITMCA() }
                }
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .lineLimit(1)
                .fixedSize()
            }

            Button(AppLocalization.string("Export PEM...")) {
                Task { await tunnel.exportMITMCACertificatePEM() }
            }
            .buttonStyle(.aetherGlassCapsule(tier: .compact))
            .lineLimit(1)
            .fixedSize()
            .accessibilityIdentifier("mitm-export-ca-button")
        }

        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: AetherVisual.glassMinimumSpacing) {
                row
            }
        } else {
            row
        }
    }

    @ViewBuilder
    private var caSecondaryActionRow: some View {
        let row = HStack(spacing: AetherVisual.glassMinimumSpacing) {
            if tunnel.mitmCAFingerprint != nil && !isRootCATrusted {
                Button(AppLocalization.string("Open Keychain Access")) {
                    tunnel.openKeychainAccess()
                }
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier("mitm-open-keychain-button")
            }

            Button(AppLocalization.string("Regenerate CA")) {
                isRegenerateConfirmPresented = true
            }
            .buttonStyle(.aetherGlassCapsule(tier: .compact))
            .lineLimit(1)
            .fixedSize()
        }

        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: AetherVisual.glassMinimumSpacing) {
                row
            }
        } else {
            row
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
