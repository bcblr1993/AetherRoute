import AetherRouteKit
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Extracted from `ProfilesPageView.swift` to reduce single-file coupling.
/// Houses onboarding, external subscription review, cross-client ecosystem
/// modules (`.sgmodule` / `.stoverride`), and the structured migration report sheet.
struct EmptyProfileOnboardingCard: View {
    @EnvironmentObject private var tunnel: TunnelManager
    let onAddSubscription: () -> Void
    let onImportProfile: () -> Void
    var onCloudSync: (() -> Void)? = nil

    private var importLockReason: String? {
        guard !tunnel.canImportOrAddProfile else { return nil }
        return tunnel.profileEditLockReason
            ?? AppLocalization.string("Wait for current profile operations to finish before importing.")
    }

    private var isCloudSyncBusy: Bool {
        tunnel.isImportingProfile || tunnel.isUpdatingProfiles || tunnel.isTransferringProfiles
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            HStack(spacing: AetherVisual.s4) {
                AetherSubtleRowIcon(symbol: "sparkles", color: AppSection.profiles.tileColor, size: AetherVisual.sheetIconSize)

                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    Text(AppLocalization.string("Welcome to AetherRoute"))
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text(AppLocalization.string("Import a subscription URL or configuration file to get started with high-speed, secure routing."))
                        .font(.subheadline)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()
            }

            onboardingActions

            Divider()

            HStack(spacing: AetherVisual.s2) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.caption)
                    .foregroundStyle(AetherReadableTint(color: AetherVisual.dynamicThemeAccent))
                Text(AppLocalization.string("Supports Clash YAML/Meta, sing-box JSON, Surge .conf/.sgmodule, Stash .stoverride, and share links with automatic latency testing."))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
        }
        .padding(AetherVisual.heroCardPadding)
        .aetherPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("empty-profile-onboarding-card")
    }

    @ViewBuilder
    private var onboardingActions: some View {
        let buttons = AetherFlowLayout(spacing: AetherVisual.s3) {
            Button {
                onAddSubscription()
            } label: {
                HStack(spacing: AetherVisual.sCompact) {
                    Image(systemName: "link.badge.plus")
                        .font(.subheadline.weight(.semibold))
                    Text(AppLocalization.string("Add Subscription…"))
                        .font(.subheadline.weight(.semibold))
                }
            }
            .buttonStyle(.aetherGlassProminent(tier: .compact))
            .disabled(!tunnel.canImportOrAddProfile)
            .help(importLockReason ?? "")
            .accessibilityIdentifier("onboarding-add-subscription-button")

            Button {
                onImportProfile()
            } label: {
                HStack(spacing: AetherVisual.sCompact) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.subheadline.weight(.medium))
                    Text(AppLocalization.string("Import Profile…"))
                        .font(.subheadline.weight(.medium))
                }
            }
            .buttonStyle(.aetherGlassCapsule(tier: .compact))
            .disabled(!tunnel.canImportOrAddProfile)
            .help(importLockReason ?? "")
            .accessibilityIdentifier("onboarding-import-profile-button")

            if let onCloudSync {
                Button {
                    onCloudSync()
                } label: {
                    HStack(spacing: AetherVisual.sCompact) {
                        Image(systemName: "icloud")
                            .font(.subheadline.weight(.medium))
                        Text(AppLocalization.string("iCloud Sync…"))
                            .font(.subheadline.weight(.medium))
                    }
                }
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .disabled(isCloudSyncBusy)
                .help(isCloudSyncBusy ? (importLockReason ?? "") : "")
                .accessibilityIdentifier("onboarding-icloud-sync-button")
            }
        }

        buttons
    }
}

struct ExternalSubscriptionConfirmationSheet: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.dismiss) private var dismiss
    let request: ExternalSubscriptionImportRequest
    @State private var isConfirming = false
    @State private var errorMessage: String?
    @State private var downloadTask: Task<Void, Never>?

    private var isBusy: Bool {
        isConfirming || tunnel.isRefreshingSubscription
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s5) {
            AetherSheetHeader(
                symbol: "link.badge.plus",
                title: AppLocalization.string("Review Subscription Link"),
                subtitle: AppLocalization.string("AetherRoute has not downloaded or changed anything yet."),
                tint: AetherVisual.subscriptionTint
            )

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                Text(AppLocalization.string("Address"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AetherVisual.secondaryText)
                Label(request.providerHost, systemImage: "lock.fill")
                    .font(.body.weight(.medium))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("external-subscription-host")
                Text(AppLocalization.string("AetherRoute will not access this address until you confirm."))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
            }
            .padding(AetherVisual.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .aetherPanel()

            Label(
                AppLocalization.string("If you continue, AetherRoute will make one HTTPS request, validate the size and contents, store the subscription in encrypted profile storage, and activate it."),
                systemImage: "checkmark.shield"
            )
            .font(.callout)
            .foregroundStyle(AetherVisual.secondaryText)
            .fixedSize(horizontal: false, vertical: true)

            if !tunnel.canImportOrAddProfileRegardlessOfPrivacy {
                AetherInlineMessage(
                    text: AppLocalization.string("Wait for current profile operations to finish before importing."),
                    kind: .warning,
                    systemImage: "hourglass"
                )
            } else if tunnel.isEnabled {
                Label(
                    AppLocalization.string("The subscription will be downloaded and safely added to your profile library without interrupting your connection."),
                    systemImage: "checkmark.circle"
                )
                .font(.callout)
                .foregroundStyle(AetherVisual.secondaryText)
            } else if !tunnel.hasAcceptedPrivacyDisclosure {
                Label(
                    AppLocalization.string("Confirming will accept the network privacy review and activate this subscription."),
                    systemImage: "checkmark.shield"
                )
                .font(.callout)
                .foregroundStyle(AetherVisual.secondaryText)
            }

            if let errorMessage {
                AetherInlineMessage(text: errorMessage)
            }

            HStack(spacing: AetherVisual.glassMinimumSpacing) {
                Spacer()
                Button(AppLocalization.string("Cancel"), role: .cancel) {
                    downloadTask?.cancel()
                    downloadTask = nil
                    isConfirming = false
                    tunnel.cancelExternalSubscriptionImport()
                    dismiss()
                }
                .buttonStyle(.aetherGlassCapsule(tier: .compact))
                .keyboardShortcut(.cancelAction)
                Button {
                    guard !isBusy else { return }
                    errorMessage = nil
                    tunnel.clearProfileMessage()
                    isConfirming = true
                    downloadTask?.cancel()
                    downloadTask = Task {
                        let didImport = await tunnel.confirmExternalSubscriptionImport(
                            id: request.id
                        )
                        guard !Task.isCancelled else { return }
                        downloadTask = nil
                        if didImport {
                            dismiss()
                        } else {
                            isConfirming = false
                            errorMessage = tunnel.profileMessage
                                ?? AppLocalization.string("The profile operation could not be completed.")
                        }
                    }
                } label: {
                    AetherProgressButtonLabel(
                        AppLocalization.string(tunnel.isEnabled ? "Download and Save" : "Download and Activate"),
                        isWorking: isBusy
                    )
                }
                .buttonStyle(.aetherGlassProminent(tier: .compact))
                .keyboardShortcut(.defaultAction)
                .disabled(
                    !tunnel.canImportOrAddProfileRegardlessOfPrivacy
                        || isBusy
                )
                .accessibilityIdentifier("confirm-external-subscription")
            }
        }
        .padding(AetherVisual.dialogPadding)
        .aetherSheetFrame()
        .aetherStageBackground()
        .interactiveDismissDisabled(isBusy)
        .onAppear {
            errorMessage = nil
            tunnel.clearProfileMessage()
        }
        .onDisappear {
            downloadTask?.cancel()
            downloadTask = nil
        }
    }
}

struct ExternalEcosystemModulesSheet: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @ObservedObject private var ecosystem = ExternalEcosystemCoordinator.shared
    @Environment(\.dismiss) private var dismiss
    @State private var isFileImporterPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "puzzlepiece.extension.fill",
                title: AppLocalization.string("Modules & Overrides"),
                subtitle: AppLocalization.string("Import Surge (.sgmodule) and Stash (.stoverride) modules to apply rules, hosts, MITM hostnames, and rewrites."),
                tint: AppSection.profiles.tileColor
            ) {
                headerActions
            }

            if let message = ecosystem.statusMessage {
                AetherInlineMessage(
                    text: message,
                    kind: ecosystem.statusIsError ? .warning : .info,
                    isCompact: true
                )
            }

            if ecosystem.modules.isEmpty {
                FeatureEmptyState(
                    symbol: "puzzlepiece.extension",
                    title: AppLocalization.string("No Imported Modules Yet"),
                    detail: AppLocalization.string("Import a Surge .sgmodule or Stash .stoverride file to extract rules, MITM domains, URL rewrites, and sandboxed scripts.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: AetherVisual.s2) {
                        ForEach(ecosystem.modules) { module in
                            HStack(spacing: AetherVisual.s3) {
                                Toggle(
                                    isOn: Binding(
                                        get: { module.isEnabled },
                                        set: { _ in ecosystem.toggleModule(id: module.id) }
                                    )
                                ) {
                                    Text(verbatim: module.name)
                                }
                                .toggleStyle(AetherCompactLiquidSwitchToggleStyle())
                                .labelsHidden()

                                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                                    Text(verbatim: module.name)
                                        .font(.callout.weight(.semibold))
                                    if !module.description.isEmpty {
                                        Text(verbatim: module.description)
                                            .font(.caption)
                                            .foregroundStyle(AetherVisual.secondaryText)
                                            .lineLimit(2)
                                    }
                                    Text(
                                        AppLocalization.format(
                                            "%@ rules · %@ hosts · %@ MITM · %@ rewrites",
                                            String(module.rules.count),
                                            String(module.hosts.count),
                                            String(module.mitmHostnames.count),
                                            String(module.urlRewrites.count + module.headerRewrites.count)
                                        )
                                    )
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(AetherVisual.tertiaryText)
                                }

                                Spacer(minLength: AetherVisual.s2)

                                if !module.mitmHostnames.isEmpty || !module.urlRewrites.isEmpty || !module.headerRewrites.isEmpty || !module.scripts.isEmpty {
                                    Button(AppLocalization.string("Apply to MITM")) {
                                        if tunnel.applyImportedEcosystemModuleToMITM(module) {
                                            ecosystem.statusMessage = AppLocalization.format("Applied %@ rules to MITM.", module.name)
                                            ecosystem.statusIsError = false
                                        }
                                    }
                                    .aetherButton()
                                    .controlSize(.small)
                                }

                                Button(AppLocalization.string("Report")) {
                                    ecosystem.presentMigrationReport(module.report)
                                }
                                .aetherButton()
                                .controlSize(.small)

                                Button(role: .destructive) {
                                    ecosystem.removeModule(id: module.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help(AppLocalization.string("Remove module"))
                                .accessibilityLabel(AppLocalization.string("Remove module"))
                            }
                            .padding(AetherVisual.s3)
                            .aetherPanel()
                        }
                    }
                }
            }
        }
        .padding(AetherVisual.dialogPadding)
        .aetherLargeSheetFrame()
        .aetherStageBackground()
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: [.plainText, .data],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let url = urls.first {
                ecosystem.importModuleFileAsync(from: url)
            }
        }
    }

    @ViewBuilder
    private var headerActions: some View {
        let buttons = HStack(spacing: AetherVisual.glassMinimumSpacing) {
            Button {
                isFileImporterPresented = true
            } label: {
                Label(AppLocalization.string("Import Module…"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.aetherGlassProminent(tier: .compact))
            .accessibilityIdentifier("ecosystem-import-module-button")

            Button(AppLocalization.string("Done")) {
                dismiss()
            }
            .buttonStyle(.aetherGlassCapsule(tier: .compact))
            .keyboardShortcut(.defaultAction)
        }

        buttons
    }
}

struct ImportMigrationReportSheet: View {
    let report: ImportMigrationReport
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "doc.badge.gearshape",
                title: AppLocalization.string("Configuration Migration Report"),
                subtitle: AppLocalization.format(
                    "Converted from %@ format.",
                    report.sourceFormat.rawValue
                ),
                tint: AppSection.profiles.tileColor
            ) {
                Button(AppLocalization.string("Done")) {
                    onDismiss()
                }
                .buttonStyle(.aetherGlassProminent(tier: .compact))
                .keyboardShortcut(.defaultAction)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: AetherVisual.s3) {
                    VStack(alignment: .leading, spacing: AetherVisual.s2) {
                        Text(AppLocalization.string("Converted Summary"))
                            .font(.headline)
                        Text(
                            AppLocalization.format(
                                "Nodes: %@ · Groups: %@ · Rules: %@ · Hosts: %@",
                                String(report.convertedNodeCount),
                                String(report.convertedGroupCount),
                                String(report.convertedRuleCount),
                                String(report.convertedHostCount)
                            )
                        )
                        .font(.callout.monospacedDigit())
                        Text(
                            AppLocalization.format(
                                "MITM Hosts: %@ · URL Rewrites: %@ · Header Rewrites: %@ · Scripts: %@ · Skipped: %@",
                                String(report.convertedMITMHostCount),
                                String(report.convertedURLRewriteCount),
                                String(report.convertedHeaderRewriteCount),
                                String(report.convertedScriptCount),
                                String(report.skippedCount)
                            )
                        )
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AetherVisual.secondaryText)
                    }
                    .padding(AetherVisual.cardPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .aetherPanel()

                    if !report.warnings.isEmpty {
                        VStack(alignment: .leading, spacing: AetherVisual.s2) {
                            Text(AppLocalization.string("Migration Notices"))
                                .font(.headline)
                            ForEach(Array(report.warnings.enumerated()), id: \.offset) { _, warning in
                                AetherInlineMessage(text: warning, kind: .warning, isCompact: true)
                            }
                        }
                        .padding(AetherVisual.cardPadding)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .aetherPanel()
                    }
                }
            }
            .frame(
                minHeight: AetherVisual.sheetFormMinHeight,
                idealHeight: AetherVisual.sheetFormMinHeight + AetherVisual.s6 * 3,
                maxHeight: AetherVisual.sheetFormMaxHeight
            )
        }
        .padding(AetherVisual.dialogPadding)
        .aetherSheetFrame()
        .aetherStageBackground()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("import-migration-report-sheet")
    }
}
