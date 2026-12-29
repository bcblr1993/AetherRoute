import AppKit
import AetherRouteKit
import Carbon.HIToolbox
import Combine
import CoreLocation
import CoreWLAN
import Foundation
import Network
import UserNotifications

enum LocationPermissionState: Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

enum NotificationPermissionState: Equatable {
    case notRequested
    case authorized
    case denied
    case unavailable
}

enum GlobalShortcutRegistrationState: Equatable {
    case disabled
    case active
    case conflict(String)
}

@MainActor
final class AppAutomationController: ObservableObject {
    @Published private(set) var shortcutPreferences: GlobalShortcutPreferences
    @Published private(set) var shortcutState: GlobalShortcutRegistrationState = .disabled
    @Published private(set) var shortcutConflicts: [GlobalShortcutAction: String] = [:]
    @Published private(set) var shortcutMessage: String?
    @Published private(set) var networkAutomationPreferences: NetworkAutomationPreferences
    @Published private(set) var currentNetworkEnvironment: NetworkEnvironmentSnapshot?
    @Published private(set) var networkAutomationMessage: String?
    @Published private(set) var locationPermission: LocationPermissionState = .notDetermined
    @Published private(set) var notificationsEnabled: Bool
    @Published private(set) var notificationPermission: NotificationPermissionState
    @Published private(set) var subscriptionNotificationsEnabled: Bool
    @Published private(set) var proxySwitchNotificationsEnabled: Bool

    private static let notificationsPreferenceKey =
        "AetherRoute.ConnectionNotificationsEnabled"
    private static let subscriptionNotificationsPreferenceKey =
        "AetherRoute.SubscriptionNotificationsEnabled"
    private static let proxySwitchNotificationsPreferenceKey =
        "AetherRoute.ProxySwitchNotificationsEnabled"
    private static let proxySwitchNotificationIdentifier =
        "AetherRoute.ProxySwitch"
    private static let subscriptionAlertHistoryKey =
        "AetherRoute.SubscriptionAlertLastSent"
    private static let subscriptionNotificationIdentifier =
        "AetherRoute.SubscriptionAttention"
    /// The same alert for the same profile is repeated at most once a day.
    private static let subscriptionAlertInterval: TimeInterval = 24 * 60 * 60
    private static let notificationIdentifier =
        "AetherRoute.ConnectionAttention"

    private let tunnel: TunnelManager
    private let distribution: IndependentDistributionController
    private let shortcutStore: AppAutomationPreferenceStore
    private let networkAutomationStore: NetworkAutomationPreferenceStore
    private let userDefaults: UserDefaults
    private let notificationCenter: UNUserNotificationCenter?
    private let isUIReviewMode: Bool
    private var hotKeyRegistrar: GlobalHotKeyRegistrar?
    private var stateObservation: AnyCancellable?
    private var licenseAccessObservation: AnyCancellable?
    private var privacyObservation: AnyCancellable?
    private var subscriptionObservation: AnyCancellable?
    private var proxySwitchObservation: AnyCancellable?
    nonisolated(unsafe) private var appBecomeActiveObserver: (any NSObjectProtocol)?
    private var licenseRefreshTask: Task<Void, Never>?
    private var pathMonitorBox: NetworkPathMonitorBox?
    private var pathDebounceTask: Task<Void, Never>?
    private var locationManagerBox: WiFiLocationAuthorizationBox?
    private(set) var lastEvaluatedEnvironment: NetworkEnvironmentSnapshot?
    private var previousTunnelState: TunnelManager.State

    private static func defaultNotificationCenter() -> UNUserNotificationCenter? {
        Bundle.main.bundleURL.pathExtension == "app" ? .current() : nil
    }

    init(
        tunnel: TunnelManager,
        distribution: IndependentDistributionController,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        userDefaults: UserDefaults = .standard,
        notificationCenter: UNUserNotificationCenter? = AppAutomationController.defaultNotificationCenter()
    ) {
        self.tunnel = tunnel
        self.distribution = distribution
        self.userDefaults = userDefaults
        self.notificationCenter = notificationCenter
        shortcutStore = AppAutomationPreferenceStore(defaults: userDefaults)
        networkAutomationStore = NetworkAutomationPreferenceStore(defaults: userDefaults)
#if AETHERROUTE_PERFORMANCE_MEASUREMENT
        isUIReviewMode = environment["AETHERROUTE_UI_REVIEW"] != nil
            || environment["AETHERROUTE_PERFORMANCE_MEASUREMENT"] != nil
#elseif DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        isUIReviewMode = environment["AETHERROUTE_UI_REVIEW"] != nil
#else
        isUIReviewMode = false
#endif
        previousTunnelState = tunnel.state

        if isUIReviewMode,
           environment["AETHERROUTE_UI_REVIEW_AUTOMATION"] == "1" {
            shortcutPreferences = GlobalShortcutPreferences(isEnabled: true)
            networkAutomationPreferences = NetworkAutomationPreferences()
            notificationsEnabled = true
            notificationPermission = .authorized
            shortcutState = .active
            subscriptionNotificationsEnabled = false
            proxySwitchNotificationsEnabled = false
        } else {
            shortcutPreferences = shortcutStore.load()
            networkAutomationPreferences = networkAutomationStore.load()
            notificationsEnabled = userDefaults.bool(
                forKey: Self.notificationsPreferenceKey
            )
            notificationPermission = .notRequested
            subscriptionNotificationsEnabled = userDefaults.bool(
                forKey: Self.subscriptionNotificationsPreferenceKey
            )
            proxySwitchNotificationsEnabled = userDefaults.bool(
                forKey: Self.proxySwitchNotificationsPreferenceKey
            )
        }

        // Every subscription refresh replaces the active profile, so its usage
        // is re-checked whenever the provider reports new numbers.
        subscriptionObservation = tunnel.$activeProfile
            .combineLatest(tunnel.$activeProfileSummary)
            .map { profile, summary -> SubscriptionUsage? in
                if let usage = profile?.subscription?.usage {
                    return usage
                }
                guard let profile, let summary else { return nil }
                let reportedAt = profile.subscription?.lastUpdatedAt
                    ?? profile.subscription?.lastCheckedAt
                    ?? profile.importedAt
                return SubscriptionUsage.fallback(from: summary, reportedAt: reportedAt)
            }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] usage in
                self?.notifyIfSubscriptionNeedsAttention(usage)
            }
        proxySwitchObservation = tunnel.proxySwitchEvents
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                self?.notifyProxySwitch(event)
            }
        stateObservation = tunnel.$state
            .dropFirst()
            .sink { [weak self] state in
                self?.handleTunnelStateChange(state)
            }
        licenseAccessObservation = distribution.$connectionAccess
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak tunnel] access in
                tunnel?.setDistributionConnectionAccess(access)
            }
        privacyObservation = tunnel.$hasAcceptedPrivacyDisclosure
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isAccepted in
                if isAccepted {
                    self?.startLicenseRefreshLoopIfNeeded()
                } else {
                    self?.licenseRefreshTask?.cancel()
                    self?.licenseRefreshTask = nil
                }
            }

        guard !isUIReviewMode else { return }
        setupLocationAuthorizationMonitor()
        applyGlobalShortcuts()
        refreshCurrentNetworkEnvironment()
        updateNetworkEnvironmentMonitoring()
        appBecomeActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refreshNotificationAuthorization()
            }
        }
        Task { await refreshNotificationAuthorization() }
    }

    deinit {
        if let appBecomeActiveObserver {
            NotificationCenter.default.removeObserver(appBecomeActiveObserver)
        }
        licenseRefreshTask?.cancel()
        pathMonitorBox?.cancel()
        pathDebounceTask?.cancel()
        locationManagerBox?.stop()
    }

    private func hasEnabledWiFiSSIDRule(in preferences: NetworkAutomationPreferences) -> Bool {
        preferences.isEnabled && preferences.rules.contains { $0.isEnabled && $0.triggerKind == .wifiSSID }
    }

    private func setupLocationAuthorizationMonitor() {
        // Lazily initialize CLLocationManager only when Wi-Fi SSID automation rules
        // are actually enabled so startup never triggers unnecessary locationd XPC calls.
        guard hasEnabledWiFiSSIDRule(in: networkAutomationPreferences) else {
            return
        }
        ensureLocationAuthorizationMonitor()
    }

    private func ensureLocationAuthorizationMonitor() {
        guard locationManagerBox == nil else { return }
        let box = WiFiLocationAuthorizationBox { [weak self] status in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.locationPermission = Self.mapLocationAuthorization(status)
                self.refreshCurrentNetworkEnvironment()
                if self.networkAutomationPreferences.isEnabled {
                    self.evaluateNetworkAutomationIfNeeded(force: true)
                }
            }
        }
        locationManagerBox = box
        locationPermission = Self.mapLocationAuthorization(box.currentAuthorizationStatus())
    }

    func requestLocationAuthorizationForWiFiSSID() {
        guard !isUIReviewMode else { return }
        ensureLocationAuthorizationMonitor()
        locationManagerBox?.requestAuthorizationIfNeeded()
        if let status = locationManagerBox?.currentAuthorizationStatus() {
            locationPermission = Self.mapLocationAuthorization(status)
        }
    }

    private static func mapLocationAuthorization(_ status: CLAuthorizationStatus) -> LocationPermissionState {
        switch status {
        case .authorizedAlways:
            return .authorized
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .notDetermined
        }
    }

    private func ensureWiFiLocationAuthorizationIfNeeded(for preferences: NetworkAutomationPreferences) {
        guard !isUIReviewMode, preferences.isEnabled else { return }
        let hasWiFiRule = preferences.rules.contains { $0.isEnabled && $0.triggerKind == .wifiSSID }
        guard hasWiFiRule else { return }
        requestLocationAuthorizationForWiFiSSID()
    }

    func setGlobalShortcutsEnabled(_ isEnabled: Bool) {
        var updated = shortcutPreferences
        updated.isEnabled = isEnabled
        persistAndApply(updated)
    }

    func assignShortcut(
        _ key: GlobalShortcutKey,
        to action: GlobalShortcutAction
    ) {
        var updated = shortcutPreferences
        updated.assign(key, to: action)
        persistAndApply(updated)
    }

    func assignCustomShortcut(
        _ binding: GlobalShortcutCustomBinding,
        to action: GlobalShortcutAction
    ) {
        var updated = shortcutPreferences
        updated.setCustomBinding(binding, for: action)
        persistAndApply(updated)
    }

    func clearCustomShortcut(for action: GlobalShortcutAction) {
        var updated = shortcutPreferences
        updated.clearCustomBinding(for: action)
        persistAndApply(updated)
    }

    func refreshCurrentNetworkEnvironment() {
        guard !isUIReviewMode else { return }
        Task { [weak self] in
            let snapshot = await Task.detached(priority: .utility) {
                PhysicalUplinkDetector.currentNetworkEnvironment(
                    wifiSSIDProvider: { CWWiFiClient.shared().interface()?.ssid() }
                )
            }.value
            self?.currentNetworkEnvironment = snapshot
        }
    }

    func setNetworkAutomationEnabled(_ isEnabled: Bool) {
        var updated = networkAutomationPreferences
        updated.isEnabled = isEnabled
        persistAndApplyNetworkAutomation(updated, evaluateImmediately: isEnabled)
    }

    @discardableResult
    func addOrUpdateNetworkRule(_ rule: NetworkAutomationRule) -> Bool {
        do {
            let validatedRule = try rule.validated()
            var updated = networkAutomationPreferences
            if let existingIndex = updated.rules.firstIndex(where: { $0.id == validatedRule.id }) {
                updated.rules[existingIndex] = validatedRule
            } else {
                updated.rules.append(validatedRule)
            }
            return persistAndApplyNetworkAutomation(updated, evaluateImmediately: true)
        } catch {
            networkAutomationMessage = localizedAutomationError(error)
            return false
        }
    }

    func removeNetworkRule(id: UUID) {
        var updated = networkAutomationPreferences
        updated.rules.removeAll { $0.id == id }
        persistAndApplyNetworkAutomation(updated, evaluateImmediately: false)
    }

    func setNetworkRuleEnabled(id: UUID, isEnabled: Bool) {
        var updated = networkAutomationPreferences
        guard let index = updated.rules.firstIndex(where: { $0.id == id }) else { return }
        updated.rules[index].isEnabled = isEnabled
        persistAndApplyNetworkAutomation(updated, evaluateImmediately: isEnabled)
    }

    func moveNetworkRule(id: UUID, offset: Int) {
        var updated = networkAutomationPreferences
        updated.moveRule(id: id, offset: offset)
        guard updated.rules != networkAutomationPreferences.rules else { return }
        persistAndApplyNetworkAutomation(updated, evaluateImmediately: updated.isEnabled)
    }

    func moveNetworkRule(fromOffsets source: IndexSet, toOffset destination: Int) {
        var updated = networkAutomationPreferences
        updated.moveRules(fromOffsets: source, toOffset: destination)
        guard updated.rules != networkAutomationPreferences.rules else { return }
        persistAndApplyNetworkAutomation(updated, evaluateImmediately: updated.isEnabled)
    }

    @discardableResult
    private func persistAndApplyNetworkAutomation(
        _ preferences: NetworkAutomationPreferences,
        evaluateImmediately: Bool
    ) -> Bool {
        do {
            let validated = try preferences.validated()
            try networkAutomationStore.save(validated)
            networkAutomationPreferences = validated
            networkAutomationMessage = nil
            ensureWiFiLocationAuthorizationIfNeeded(for: validated)
            updateNetworkEnvironmentMonitoring()
            if evaluateImmediately {
                evaluateNetworkAutomationIfNeeded(force: true)
            }
            return true
        } catch {
            networkAutomationMessage = localizedAutomationError(error)
            return false
        }
    }

    private func localizedAutomationError(_ error: Error) -> String {
        guard let prefError = error as? AppAutomationPreferencesError else {
            return error.localizedDescription
        }
        switch prefError {
        case .unsupportedVersion:
            return AppLocalization.string("This automation preferences version is not supported.")
        case .duplicateShortcut:
            return AppLocalization.string("Each global shortcut must use a unique key combination.")
        case .invalidNetworkRule:
            return AppLocalization.string("The network automation rule is invalid.")
        case .tooManyNetworkRules:
            return AppLocalization.string("Too many network automation rules are configured.")
        }
    }

    private func updateNetworkEnvironmentMonitoring() {
        pathMonitorBox?.cancel()
        pathMonitorBox = nil
        pathDebounceTask?.cancel()
        pathDebounceTask = nil
        guard !isUIReviewMode, networkAutomationPreferences.isEnabled else { return }

        evaluateNetworkAutomationIfNeeded(force: false)
        let monitorBox = NetworkPathMonitorBox()
        pathMonitorBox = monitorBox
        monitorBox.start { [weak self] in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedNetworkAutomationEvaluation()
            }
        }
    }

    private func scheduleDebouncedNetworkAutomationEvaluation() {
        pathDebounceTask?.cancel()
        guard !isUIReviewMode, networkAutomationPreferences.isEnabled else { return }
        pathDebounceTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            self.evaluateNetworkAutomationIfNeeded(force: false)
        }
    }

    func evaluateNetworkAutomationIfNeeded(
        force: Bool,
        environmentOverride: NetworkEnvironmentSnapshot? = nil
    ) {
        guard !isUIReviewMode || environmentOverride != nil else { return }
        if let environmentOverride {
            applyNetworkAutomationEvaluation(force: force, snapshot: environmentOverride)
            return
        }
        Task { [weak self] in
            let snapshot = await Task.detached(priority: .utility) {
                PhysicalUplinkDetector.currentNetworkEnvironment(
                    wifiSSIDProvider: { CWWiFiClient.shared().interface()?.ssid() }
                )
            }.value
            self?.applyNetworkAutomationEvaluation(force: force, snapshot: snapshot)
        }
    }

    private func applyNetworkAutomationEvaluation(
        force: Bool,
        snapshot: NetworkEnvironmentSnapshot?
    ) {
        currentNetworkEnvironment = snapshot
        guard networkAutomationPreferences.isEnabled, let snapshot else { return }
        if !force, lastEvaluatedEnvironment == snapshot {
            return
        }
        guard let action = networkAutomationPreferences.matchedAction(for: snapshot) else {
            lastEvaluatedEnvironment = snapshot
            return
        }
        switch action {
        case let .setRoutingMode(mode):
            if tunnel.routingMode != mode {
                guard tunnel.canChangeRoutingMode else { return }
                Task { await tunnel.setRoutingMode(mode) }
            }
            lastEvaluatedEnvironment = snapshot
        case .connect:
            if !tunnel.isEnabled {
                guard tunnel.canPerformPrimaryAction else { return }
                Task { await tunnel.setEnabled(true) }
            }
            lastEvaluatedEnvironment = snapshot
        case .disconnect:
            if tunnel.isEnabled {
                guard tunnel.canPerformPrimaryAction else { return }
                Task { await tunnel.setEnabled(false) }
            }
            lastEvaluatedEnvironment = snapshot
        case let .switchProfile(profileID):
            if tunnel.activeProfileID != profileID,
               tunnel.profiles.contains(where: { $0.id == profileID }) {
                guard tunnel.canActivateProfile else { return }
                Task { await tunnel.activateProfile(id: profileID) }
            }
            lastEvaluatedEnvironment = snapshot
        case let .setEngineMode(mode):
            if tunnel.networkEngineMode != mode {
                guard tunnel.canChangeNetworkEngine else { return }
                Task { await tunnel.setNetworkEngineMode(mode) }
            }
            lastEvaluatedEnvironment = snapshot
        }
    }

    /// Optional, off by default: permission is only requested when the
    /// person turns this on.
    func setSubscriptionNotificationsEnabled(_ isEnabled: Bool) async {
        guard !isUIReviewMode else {
            subscriptionNotificationsEnabled = isEnabled
            return
        }
        if !isEnabled {
            subscriptionNotificationsEnabled = false
            userDefaults.set(false, forKey: Self.subscriptionNotificationsPreferenceKey)
            notificationCenter?.removePendingNotificationRequests(
                withIdentifiers: [Self.subscriptionNotificationIdentifier]
            )
            return
        }
        guard let notificationCenter else {
            subscriptionNotificationsEnabled = false
            notificationPermission = .unavailable
            return
        }
        let granted: Bool
        do {
            granted = try await notificationCenter.requestAuthorization(
                options: [.alert, .sound]
            )
            if granted {
                notificationPermission = .authorized
            } else {
                disableAllNotificationTogglesForDeniedPermission()
            }
        } catch {
            granted = false
            notificationPermission = .unavailable
        }
        subscriptionNotificationsEnabled = granted
        userDefaults.set(granted, forKey: Self.subscriptionNotificationsPreferenceKey)
        if granted {
            notifyIfSubscriptionNeedsAttention(tunnel.effectiveActiveSubscriptionUsage)
        }
    }

    /// Optional, off by default, like subscription alerts.
    func setProxySwitchNotificationsEnabled(_ isEnabled: Bool) async {
        guard !isUIReviewMode else {
            proxySwitchNotificationsEnabled = isEnabled
            return
        }
        if !isEnabled {
            proxySwitchNotificationsEnabled = false
            userDefaults.set(false, forKey: Self.proxySwitchNotificationsPreferenceKey)
            notificationCenter?.removeDeliveredNotifications(
                withIdentifiers: [Self.proxySwitchNotificationIdentifier]
            )
            return
        }
        guard let notificationCenter else {
            proxySwitchNotificationsEnabled = false
            notificationPermission = .unavailable
            return
        }
        let granted: Bool
        do {
            granted = try await notificationCenter.requestAuthorization(
                options: [.alert, .sound]
            )
            if granted {
                notificationPermission = .authorized
            } else {
                disableAllNotificationTogglesForDeniedPermission()
            }
        } catch {
            granted = false
            notificationPermission = .unavailable
        }
        proxySwitchNotificationsEnabled = granted
        userDefaults.set(granted, forKey: Self.proxySwitchNotificationsPreferenceKey)
    }

    /// No node, group or profile names, as with every other alert: the
    /// Proxies page shows the details. Skipped while the app is in front,
    /// where the page already says what happened.
    private func notifyProxySwitch(_ event: ProxySwitchEvent) {
        guard proxySwitchNotificationsEnabled, !isUIReviewMode,
              notificationPermission == .authorized,
              !NSApplication.shared.isActive else { return }
        let content = UNMutableNotificationContent()
        switch event.reason {
        case .unresponsive:
            content.title = AppLocalization.string("Switched to a working node")
            content.body = AppLocalization.string("The node in use stopped answering. Open AetherRoute to see which node took over.")
        case .preferredRecovered:
            content.title = AppLocalization.string("Back on your preferred node")
            content.body = AppLocalization.string("Your preferred node answers again and carries traffic once more.")
        }
        // One entry in Notification Center, replaced by the next switch.
        notificationCenter?.add(UNNotificationRequest(
            identifier: Self.proxySwitchNotificationIdentifier,
            content: content,
            trigger: nil
        ))
    }

    private func notifyIfSubscriptionNeedsAttention(_ usage: SubscriptionUsage?) {
        guard subscriptionNotificationsEnabled, !isUIReviewMode,
              notificationPermission == .authorized,
              let profileID = tunnel.activeProfileID else { return }
        let alert = SubscriptionUsageAlert.evaluate(usage, now: .now)
        let kind: String
        let title: String
        switch alert {
        case .none: return
        case .low:
            kind = "low"
            title = AppLocalization.string("Subscription traffic is running low")
        case .expiring:
            kind = "expiring"
            title = AppLocalization.string("Subscription expires soon")
        case .exhausted:
            kind = "exhausted"
            title = AppLocalization.string("Subscription traffic is used up")
        case .expired:
            kind = "expired"
            title = AppLocalization.string("Subscription has expired")
        }
        var history = userDefaults.dictionary(forKey: Self.subscriptionAlertHistoryKey)
            as? [String: Double] ?? [:]
        let key = "\(profileID.uuidString)|\(kind)"
        let now = Date.now.timeIntervalSince1970
        if let last = history[key], now - last < Self.subscriptionAlertInterval { return }
        history[key] = now
        // Keep the record small: drop entries older than a week.
        history = history.filter { now - $0.value < 7 * 24 * 60 * 60 }
        userDefaults.set(history, forKey: Self.subscriptionAlertHistoryKey)

        // Like connection alerts, no profile name or traffic figures.
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = AppLocalization.string("Open AetherRoute to see your subscription details.")
        content.sound = .default
        notificationCenter?.add(UNNotificationRequest(
            identifier: Self.subscriptionNotificationIdentifier,
            content: content,
            trigger: nil
        ))
    }

    func setNotificationsEnabled(_ isEnabled: Bool) async {
        guard !isUIReviewMode else {
            notificationsEnabled = isEnabled
            notificationPermission = isEnabled ? .authorized : .notRequested
            return
        }

        if !isEnabled {
            notificationsEnabled = false
            userDefaults.set(false, forKey: Self.notificationsPreferenceKey)
            notificationCenter?.removePendingNotificationRequests(
                withIdentifiers: [Self.notificationIdentifier]
            )
            await refreshNotificationAuthorization()
            return
        }

        guard let notificationCenter else {
            notificationsEnabled = false
            notificationPermission = .unavailable
            return
        }

        do {
            let granted = try await notificationCenter.requestAuthorization(
                options: [.alert, .sound]
            )
            notificationsEnabled = granted
            if granted {
                notificationPermission = .authorized
            } else {
                disableAllNotificationTogglesForDeniedPermission()
            }
            userDefaults.set(granted, forKey: Self.notificationsPreferenceKey)
        } catch {
            notificationsEnabled = false
            notificationPermission = .unavailable
            userDefaults.set(false, forKey: Self.notificationsPreferenceKey)
        }
    }

    private func persistAndApply(_ preferences: GlobalShortcutPreferences) {
        do {
            try shortcutStore.save(preferences)
            shortcutPreferences = preferences
            shortcutMessage = nil
            applyGlobalShortcuts()
        } catch {
            shortcutMessage = AppLocalization.string(
                "The shortcut settings could not be saved."
            )
        }
    }

    private func applyGlobalShortcuts() {
        hotKeyRegistrar?.unregisterAll()
        hotKeyRegistrar = nil
        shortcutConflicts = [:]

        guard shortcutPreferences.isEnabled else {
            shortcutState = .disabled
            return
        }

        let registrar = GlobalHotKeyRegistrar { [weak self] action in
            self?.performShortcut(action)
        }
        let conflicts = registrar.register(shortcutPreferences)
        hotKeyRegistrar = registrar
        shortcutConflicts = conflicts
        if conflicts.isEmpty {
            shortcutState = .active
        } else {
            let summary = GlobalShortcutAction.allCases
                .compactMap { conflicts[$0] }
                .joined(separator: ", ")
            shortcutState = .conflict(summary)
        }
    }

    private func performShortcut(_ action: GlobalShortcutAction) {
        shortcutMessage = nil
        switch action {
        case .toggleConnection:
            guard tunnel.canPerformPrimaryAction else {
                shortcutMessage = AppLocalization.string(
                    "The connection is busy or not ready."
                )
                return
            }
            Task { await tunnel.setEnabled(!tunnel.isEnabled) }
        case .routingRule:
            selectRoutingMode(.rule)
        case .routingGlobal:
            selectRoutingMode(.global)
        case .routingDirect:
            selectRoutingMode(.direct)
        }
    }

    private func selectRoutingMode(_ mode: RoutingMode) {
        guard tunnel.canChangeRoutingMode else {
            shortcutMessage = AppLocalization.string(
                "The routing mode is temporarily unavailable."
            )
            return
        }
        Task { await tunnel.setRoutingMode(mode) }
    }

    private func refreshNotificationAuthorization() async {
        guard let notificationCenter else {
            notificationPermission = .unavailable
            return
        }
        let settings = await notificationCenter.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            let wasAuthorized = (notificationPermission == .authorized)
            notificationPermission = .authorized
            if !wasAuthorized, subscriptionNotificationsEnabled {
                notifyIfSubscriptionNeedsAttention(tunnel.effectiveActiveSubscriptionUsage)
            }
        case .denied:
            disableAllNotificationTogglesForDeniedPermission()
        case .notDetermined:
            notificationPermission = .notRequested
        @unknown default:
            notificationPermission = .unavailable
        }
    }

    private func disableAllNotificationTogglesForDeniedPermission() {
        notificationPermission = .denied
        if notificationsEnabled {
            notificationsEnabled = false
            userDefaults.set(false, forKey: Self.notificationsPreferenceKey)
        }
        if subscriptionNotificationsEnabled {
            subscriptionNotificationsEnabled = false
            userDefaults.set(false, forKey: Self.subscriptionNotificationsPreferenceKey)
        }
        if proxySwitchNotificationsEnabled {
            proxySwitchNotificationsEnabled = false
            userDefaults.set(false, forKey: Self.proxySwitchNotificationsPreferenceKey)
        }
    }

    private func startLicenseRefreshLoopIfNeeded() {
        guard distribution.isConfigured, licenseRefreshTask == nil else {
            return
        }
        licenseRefreshTask = Task { [weak self] in
            guard let self else { return }
            await self.distribution.refreshLicense()
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(86_400))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                await self.distribution.refreshLicense()
            }
        }
    }

    private func handleTunnelStateChange(_ state: TunnelManager.State) {
        defer { previousTunnelState = state }
        guard notificationsEnabled,
              notificationPermission == .authorized,
              !NSApplication.shared.isActive else {
            return
        }

        switch state {
        case .failed:
            deliverNotification(
                title: AppLocalization.string("AetherRoute needs attention"),
                body: AppLocalization.string(
                    "The connection could not continue. Open AetherRoute to review the recovery steps."
                )
            )
        case .disconnected where previousTunnelState == .connected || previousTunnelState == .recovering:
            deliverNotification(
                title: AppLocalization.string("AetherRoute disconnected"),
                body: AppLocalization.string(
                    "Traffic has returned to the normal network path."
                )
            )
        default:
            break
        }
    }

    private func deliverNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: Self.notificationIdentifier,
            content: content,
            trigger: nil
        )
        notificationCenter?.add(request)
    }
}

private final class NetworkPathMonitorBox: @unchecked Sendable {
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "com.aetherroute.automation.path-monitor", qos: .utility)
    private var monitor: NWPathMonitor?

    func start(onPathChange: @escaping @Sendable () -> Void) {
        let newMonitor = NWPathMonitor()
        newMonitor.pathUpdateHandler = { _ in
            onPathChange()
        }
        lock.lock()
        let previous = monitor
        monitor = newMonitor
        lock.unlock()
        previous?.pathUpdateHandler = nil
        previous?.cancel()
        newMonitor.start(queue: queue)
    }

    func cancel() {
        lock.lock()
        let active = monitor
        monitor = nil
        lock.unlock()
        active?.pathUpdateHandler = nil
        active?.cancel()
    }
}

private final class HotKeyRegistrationBox: @unchecked Sendable {
    private let lock = NSLock()
    private weak var registrar: GlobalHotKeyRegistrar?
    private var hotKeys: [EventHotKeyRef] = []
    private var eventHandler: EventHandlerRef?
    private var retainedContext: Unmanaged<HotKeyRegistrationBox>?

    init(registrar: GlobalHotKeyRegistrar) {
        self.registrar = registrar
    }

    func install(eventHandler: EventHandlerRef, retainedContext: Unmanaged<HotKeyRegistrationBox>) {
        lock.lock()
        self.eventHandler = eventHandler
        self.retainedContext = retainedContext
        lock.unlock()
    }

    func appendHotKey(_ hotKey: EventHotKeyRef) {
        lock.lock()
        hotKeys.append(hotKey)
        lock.unlock()
    }

    func dispatch(identifier: UInt32) {
        let target: GlobalHotKeyRegistrar? = lock.lockAndRun { registrar }
        Task { @MainActor [weak target] in
            target?.receive(identifier: identifier)
        }
    }

    func unregisterAll() {
        let (keys, handler, context): ([EventHotKeyRef], EventHandlerRef?, Unmanaged<HotKeyRegistrationBox>?) = lock.lockAndRun {
            let k = hotKeys
            let h = eventHandler
            let c = retainedContext
            hotKeys.removeAll(keepingCapacity: false)
            eventHandler = nil
            retainedContext = nil
            return (k, h, c)
        }
        if Thread.isMainThread {
            keys.forEach { UnregisterEventHotKey($0) }
            if let handler {
                RemoveEventHandler(handler)
            }
            context?.release()
        } else {
            nonisolated(unsafe) let mainKeys = keys
            nonisolated(unsafe) let mainHandler = handler
            DispatchQueue.main.async {
                mainKeys.forEach { UnregisterEventHotKey($0) }
                if let mainHandler {
                    RemoveEventHandler(mainHandler)
                }
                context?.release()
            }
        }
    }
}

private extension NSLock {
    func lockAndRun<T>(_ body: () -> T) -> T {
        lock()
        defer { unlock() }
        return body()
    }
}

@MainActor
private final class GlobalHotKeyRegistrar {
    private static let signature: OSType = 0x4145_5448 // AETH

    private let actionHandler: (GlobalShortcutAction) -> Void
    private var box: HotKeyRegistrationBox?
    private var actionsByIdentifier: [UInt32: GlobalShortcutAction] = [:]

    init(actionHandler: @escaping (GlobalShortcutAction) -> Void) {
        self.actionHandler = actionHandler
    }

    deinit {
        box?.unregisterAll()
    }

    /// Registers each shortcut independently so a conflict on one key never
    /// tears down the other working global shortcuts. Returns conflicted keys
    /// mapped by action.
    func register(
        _ preferences: GlobalShortcutPreferences
    ) -> [GlobalShortcutAction: String] {
        unregisterAll()

        let registrationBox = HotKeyRegistrationBox(registrar: self)
        let retained = Unmanaged.passRetained(registrationBox)
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var installedHandler: EventHandlerRef?
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            aetherRouteGlobalHotKeyHandler,
            1,
            &eventType,
            retained.toOpaque(),
            &installedHandler
        )
        guard installStatus == noErr, let installedHandler else {
            retained.release()
            return Dictionary(
                uniqueKeysWithValues: GlobalShortcutAction.allCases.map {
                    ($0, preferences.effectiveDisplayTitle(for: $0))
                }
            )
        }
        registrationBox.install(eventHandler: installedHandler, retainedContext: retained)
        box = registrationBox

        var conflicts: [GlobalShortcutAction: String] = [:]
        for (offset, action) in GlobalShortcutAction.allCases.enumerated() {
            let identifier = UInt32(offset + 1)
            let custom = preferences.customBindings[action]
            let keyCode = custom?.keyCode ?? preferences[action].carbonKeyCode
            let modifiers = custom?.carbonModifiers ?? preferences[action].carbonModifiers
            let title = preferences.effectiveDisplayTitle(for: action)
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                keyCode,
                modifiers,
                EventHotKeyID(
                    signature: Self.signature,
                    id: identifier
                ),
                GetApplicationEventTarget(),
                0,
                &reference
            )
            if status == noErr, let reference {
                registrationBox.appendHotKey(reference)
                actionsByIdentifier[identifier] = action
            } else {
                conflicts[action] = title
            }
        }
        if actionsByIdentifier.isEmpty {
            unregisterAll()
        }
        return conflicts
    }

    func unregisterAll() {
        box?.unregisterAll()
        box = nil
        actionsByIdentifier.removeAll(keepingCapacity: false)
    }

    func receive(identifier: UInt32) {
        guard let action = actionsByIdentifier[identifier] else { return }
        actionHandler(action)
    }
}

private func aetherRouteGlobalHotKeyHandler(
    _: EventHandlerCallRef?,
    event: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var identifier = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &identifier
    )
    guard status == noErr else { return status }

    let registrationBox = Unmanaged<HotKeyRegistrationBox>
        .fromOpaque(userData)
        .takeUnretainedValue()
    registrationBox.dispatch(identifier: identifier.id)
    return noErr
}

private extension GlobalShortcutKey {
    var carbonKeyCode: UInt32 {
        let code: Int = switch self {
        case .controlOptionC, .controlShiftC: kVK_ANSI_C
        case .controlOptionP, .controlShiftP: kVK_ANSI_P
        case .controlOptionSpace, .controlShiftSpace: kVK_Space
        case .controlOptionR: kVK_ANSI_R
        case .controlOptionG: kVK_ANSI_G
        case .controlOptionD: kVK_ANSI_D
        case .controlOption1: kVK_ANSI_1
        case .controlOption2: kVK_ANSI_2
        case .controlOption3: kVK_ANSI_3
        }
        return UInt32(code)
    }

    var carbonModifiers: UInt32 {
        switch self {
        case .controlShiftC, .controlShiftP, .controlShiftSpace:
            UInt32(controlKey | shiftKey)
        default:
            UInt32(controlKey | optionKey)
        }
    }
}

private final class WiFiLocationAuthorizationBox: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    private let manager: CLLocationManager
    private let onAuthorizationChange: @Sendable (CLAuthorizationStatus) -> Void

    init(onAuthorizationChange: @escaping @Sendable (CLAuthorizationStatus) -> Void) {
        self.manager = CLLocationManager()
        self.onAuthorizationChange = onAuthorizationChange
        super.init()
        self.manager.delegate = self
    }

    func currentAuthorizationStatus() -> CLAuthorizationStatus {
        manager.authorizationStatus
    }

    func requestAuthorizationIfNeeded() {
        let status = manager.authorizationStatus
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    func stop() {
        manager.delegate = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        onAuthorizationChange(manager.authorizationStatus)
    }
}
