import AetherRouteKit
import AppKit
import SwiftUI

/// Second and third first-run pages, after the privacy disclosure: grants
/// both network engines' system permissions up front, then confirms that
/// everything is ready. The main window opens only after that, so connecting
/// or switching engines later never stops for a system prompt. Also shown as
/// a sheet from Overview when a permission was later withdrawn
/// (`isOnboarding == false`), without the dots or the final page.
struct NetworkSetupView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    var isOnboarding = true
    var onClose: (() -> Void)?
    /// Page 3: everything is granted and the first run is about to end.
    @State private var showsCompletion = false
    @State private var isFinishing = false
    @State private var activeProbeTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            if showsCompletion {
                completionPage
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            } else {
                permissionsPage
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            }
        }
        .aetherAnimation(AetherVisual.gentleSpring, value: tunnel.networkSetupStates)
        .aetherAnimation(AetherVisual.panelSpring, value: showsCompletion)
        .task { scheduleConsolidatedRefresh(skipIfCoordinatorActive: false) }
        // Switching the extension on happens in System Settings; coming back
        // re-reads what was granted. When `runNetworkSetup` is active, its
        // SystemExtensionActivationCoordinator already listens to didBecomeActive.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            scheduleConsolidatedRefresh(skipIfCoordinatorActive: true)
        }
        .onDisappear {
            activeProbeTask?.cancel()
            activeProbeTask = nil
        }
        .onChange(of: tunnel.networkSetupStates) { _, _ in
            if showsCompletion && !NetworkSetupProgress.canFinish(states) {
                showsCompletion = false
            }
        }
    }

    private func scheduleConsolidatedRefresh(skipIfCoordinatorActive: Bool) {
        if skipIfCoordinatorActive && tunnel.isRunningNetworkSetup {
            return
        }
        activeProbeTask?.cancel()
        activeProbeTask = Task {
            await tunnel.refreshNetworkSetupStatus()
        }
    }

    private var states: [NetworkSetupStepState] { tunnel.orderedNetworkSetupStates }

    private var primaryAction: NetworkSetupProgress.PrimaryAction {
        NetworkSetupProgress.primaryAction(for: states, isRunning: tunnel.isRunningNetworkSetup)
    }

    // MARK: Page 2 — permissions

    private var permissionsPage: some View {
        OnboardingPage(
            page: isOnboarding ? 1 : nil,
            title: AppLocalization.string("Allow AetherRoute to route your traffic?"),
            lead: AppLocalization.string("Grant this once, and connecting or switching engines later never stops for a prompt."),
            footnote: footnote,
            accessibilityIdentifier: "network-setup"
        ) {
            OnboardingNetworkIllustration()
        } content: {
            OnboardingCard(rows: tunnel.networkSetupEngines.map(engineRow))
                .disabled(isFinishing)
        } actions: {
            HStack(spacing: AetherVisual.s3) {
                if !isOnboarding, let onClose {
                    OnboardingSecondaryButton(
                        title: AppLocalization.string("Later"),
                        isEnabled: !isFinishing,
                        action: onClose
                    )
                    .keyboardShortcut(.cancelAction)
                } else {
                    OnboardingSecondaryButton(
                        title: AppLocalization.string("Use System Proxy Only"),
                        isEnabled: !isFinishing && !tunnel.isRunningNetworkSetup,
                        action: {
                            isFinishing = true
                            Task {
                                defer { isFinishing = false }
                                await tunnel.useSystemProxyModeWithoutSetup()
                                onClose?()
                            }
                        }
                    )
                }
                permissionsPrimaryButton
            }
        }
    }

    private var isAwaitingSystemSettingsApprovalPrimary: Bool {
        primaryAction == .waiting
            && states.contains(.awaitingApproval)
            && !states.contains(.checking)
            && !states.contains(.installingExtension)
    }

    @ViewBuilder
    private var permissionsPrimaryButton: some View {
        if isAwaitingSystemSettingsApprovalPrimary {
            OnboardingPrimaryButton(
                title: AppLocalization.string("Open System Settings"),
                isWorking: false,
                isEnabled: !isFinishing,
                identifier: "network-setup-primary",
                action: { tunnel.openNetworkExtensionSettings() }
            )
        } else {
            let button = OnboardingPrimaryButton(
                title: primaryTitle,
                isWorking: primaryAction == .waiting || isFinishing,
                isEnabled: !isFinishing && primaryAction != .waiting && primaryAction != .restartRequired,
                identifier: "network-setup-primary",
                action: performPrimaryAction
            )
            if primaryAction == .finish {
                button
            } else {
                button.disabled(tunnel.isRunningNetworkSetup)
            }
        }
    }

    private func engineRow(_ mode: NetworkEngineMode) -> OnboardingCardRow {
        let state = tunnel.networkSetupStates[mode] ?? .checking
        let runSetup = { Task { await tunnel.runNetworkSetup() } }
        let detail: String
        var isError = false
        let accessory: OnboardingCardRow.Accessory
        var isAccessoryEnabled = true
        switch state {
        case .checking, .installingExtension:
            detail = mode.localizedDetail
            accessory = .waiting
        case .pending:
            detail = mode.localizedDetail
            isAccessoryEnabled = !tunnel.isRunningNetworkSetup
            accessory = .action(
                title: AppLocalization.string("Allow"),
                identifier: "network-setup-allow-\(mode.rawValue)",
                perform: { _ = runSetup() }
            )
        case .awaitingApproval:
            detail = AppLocalization.string("In System Settings › General › Login Items & Extensions › Network Extensions, switch on AetherRoute.")
            accessory = .action(
                title: AppLocalization.string("Open System Settings"),
                identifier: "network-setup-open-settings-\(mode.rawValue)",
                perform: { tunnel.openNetworkExtensionSettings() }
            )
        case .awaitingConfigurationConsent:
            detail = AppLocalization.string("Choose Allow when macOS asks to add the AetherRoute configuration.")
            isAccessoryEnabled = !tunnel.isRunningNetworkSetup
            accessory = .retry(
                title: AppLocalization.string("Retry"),
                identifier: "network-setup-retry-\(mode.rawValue)",
                perform: { _ = runSetup() }
            )
        case .ready:
            detail = mode.localizedDetail
            accessory = .granted
        case .rebootRequired:
            detail = AppLocalization.string("Available after this Mac restarts.")
            accessory = .restartNeeded
        case let .failed(reason, isRetryable):
            detail = reason
            isError = true
            isAccessoryEnabled = !tunnel.isRunningNetworkSetup
            accessory = isRetryable
                ? .retry(
                    title: AppLocalization.string("Retry"),
                    identifier: "network-setup-retry-\(mode.rawValue)",
                    perform: { _ = runSetup() }
                )
                : .unavailable
        }
        return OnboardingCardRow(
            id: "network-setup-\(mode.rawValue)",
            symbol: mode == .tun ? "bolt.shield" : "network",
            title: mode.localizedTitle,
            detail: detail,
            detailIsError: isError,
            accessory: accessory,
            isAccessoryEnabled: isAccessoryEnabled
        )
    }

    private func performPrimaryAction() {
        guard !isFinishing else { return }
        switch primaryAction {
        case .start, .retry:
            Task { await tunnel.runNetworkSetup() }
        case .finish:
            if isOnboarding {
                showsCompletion = true
            } else {
                finishSetup()
            }
        case .waiting, .restartRequired:
            break
        }
    }

    private func finishSetup() {
        guard !isFinishing, NetworkSetupProgress.canFinish(states) else { return }
        isFinishing = true
        Task {
            defer { isFinishing = false }
            await tunnel.finishNetworkSetup()
            onClose?()
        }
    }

    private var primaryTitle: String {
        switch primaryAction {
        case .start: AppLocalization.string("Start Setup")
        case .waiting: AppLocalization.string("Waiting for Permission…")
        case .retry: AppLocalization.string("Retry")
        case .finish: isOnboarding
            ? AppLocalization.string("Continue")
            : AppLocalization.string("Done")
        case .restartRequired: AppLocalization.string("Restart to Continue")
        }
    }

    private var footnote: String? {
        switch primaryAction {
        case .start:
            return AppLocalization.string("Nothing connects during setup. AetherRoute only asks macOS for permission.")
        case .restartRequired:
            return AppLocalization.string("macOS finishes installing the extension after a restart. Open AetherRoute again afterwards to continue.")
        case .finish:
            return unavailableEngineNote
        case .waiting, .retry:
            return nil
        }
    }

    private var unavailableEngineNote: String? {
        let unavailable = tunnel.networkSetupEngines.filter {
            let state = tunnel.networkSetupStates[$0]
            return (state?.isBlockedPermanently ?? false) || state == .rebootRequired
        }
        guard let blocked = unavailable.first else { return nil }
        if tunnel.networkSetupStates[blocked] == .rebootRequired {
            return AppLocalization.string("macOS finishes installing the extension after a restart. Open AetherRoute again afterwards to continue.")
        }
        return AppLocalization.format(
            "%@ is not available on this Mac. You can still use the other engine.",
            blocked.localizedTitle
        )
    }

    // MARK: Page 3 — all set

    private var completionPage: some View {
        OnboardingPage(
            page: 2,
            title: AppLocalization.string("You're all set"),
            lead: AppLocalization.string("AetherRoute has every permission it needs. Turn on the switch to start routing your traffic."),
            footnote: unavailableEngineNote,
            accessibilityIdentifier: "onboarding-complete"
        ) {
            OnboardingDoneIllustration()
        } content: {
            OnboardingCard(rows: completionRows)
        } actions: {
            HStack(spacing: AetherVisual.s3) {
                OnboardingSecondaryButton(
                    title: AppLocalization.string("Back"),
                    isEnabled: !isFinishing,
                    identifier: "onboarding-back"
                ) {
                    showsCompletion = false
                }

                OnboardingPrimaryButton(
                    title: AppLocalization.string("Start Using AetherRoute"),
                    isWorking: isFinishing,
                    isEnabled: !isFinishing && NetworkSetupProgress.canFinish(states),
                    identifier: "onboarding-start-using",
                    action: finishSetup
                )
            }
        }
    }

    private var completionRows: [OnboardingCardRow] {
        var rows = [
            OnboardingCardRow(
                id: "completion-privacy",
                symbol: "hand.raised",
                title: AppLocalization.string("Privacy commitments"),
                detail: AppLocalization.string("Accepted"),
                accessory: .granted
            ),
        ]
        rows += tunnel.networkSetupEngines.map { mode in
            let isReady = tunnel.networkSetupStates[mode]?.isReady ?? false
            return OnboardingCardRow(
                id: "completion-\(mode.rawValue)",
                symbol: mode == .tun ? "bolt.shield" : "network",
                title: mode.localizedTitle,
                detail: isReady ? mode.localizedDetail : AppLocalization.string("Unavailable"),
                accessory: isReady ? .granted : .unavailable
            )
        }
        return rows
    }
}
