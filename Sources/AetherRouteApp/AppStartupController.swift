import AppKit
import AetherRouteKit
import Combine
import Foundation
import OSLog
import ServiceManagement

@MainActor
final class AppStartupController: ObservableObject {
    static let shared = AppStartupController()
    private static let logger = AppLog.logger(category: AppLog.Category.appLifecycle)

    @Published private(set) var isLaunchAtLoginEnabled: Bool = false
    @Published private(set) var serviceStatus: SMAppService.Status = .notRegistered
    @Published private(set) var launchSilentlyInMenuBar: Bool = false
    @Published private(set) var autoConnectOnLaunch: Bool = false
    @Published private(set) var errorMessage: String?

    private let isUIReviewMode: Bool
    private let userDefaults: UserDefaults
    nonisolated(unsafe) private var appBecomeActiveObserver: (any NSObjectProtocol)?

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        userDefaults: UserDefaults = .standard
    ) {
        self.userDefaults = userDefaults
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        self.isUIReviewMode = environment["AETHERROUTE_UI_REVIEW"] != nil
#else
        self.isUIReviewMode = false
#endif
        self.launchSilentlyInMenuBar = StartupBehaviorPreferences.launchSilentlyInMenuBar(in: userDefaults)
        self.autoConnectOnLaunch = StartupBehaviorPreferences.autoConnectOnLaunch(in: userDefaults)
        refreshStatus()
        guard !isUIReviewMode else { return }
        appBecomeActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshStatus()
            }
        }
    }

    deinit {
        if let appBecomeActiveObserver {
            NotificationCenter.default.removeObserver(appBecomeActiveObserver)
        }
    }

    func refreshStatus() {
        if isUIReviewMode {
            serviceStatus = .notRegistered
            isLaunchAtLoginEnabled = false
            return
        }
        serviceStatus = SMAppService.mainApp.status
        isLaunchAtLoginEnabled = (serviceStatus == .enabled)
    }

    func setLaunchAtLoginEnabled(_ enabled: Bool) {
        errorMessage = nil
        if isUIReviewMode {
            isLaunchAtLoginEnabled = enabled
            serviceStatus = enabled ? .enabled : .notRegistered
            return
        }
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status != .notRegistered {
                    try SMAppService.mainApp.unregister()
                }
            }
            refreshStatus()
            Self.logger.info(
                "stage=startup launchAtLogin updated enabled=\(enabled, privacy: .public) status=\(self.serviceStatus.rawValue, privacy: .public)"
            )
        } catch {
            errorMessage = error.localizedDescription
            refreshStatus()
            Self.logger.error(
                "stage=startup launchAtLogin updateFailed error=\(error.localizedDescription, privacy: .public)"
            )
        }
    }

    func setLaunchSilentlyInMenuBar(_ enabled: Bool) {
        launchSilentlyInMenuBar = enabled
        guard !isUIReviewMode else { return }
        StartupBehaviorPreferences.setLaunchSilentlyInMenuBar(enabled, in: userDefaults)
    }

    func setAutoConnectOnLaunch(_ enabled: Bool) {
        autoConnectOnLaunch = enabled
        guard !isUIReviewMode else { return }
        StartupBehaviorPreferences.setAutoConnectOnLaunch(enabled, in: userDefaults)
    }
}
