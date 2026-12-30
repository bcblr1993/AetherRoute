import AppKit
import AetherRouteKit
import Combine
import Darwin
import OSLog
import SwiftUI
@preconcurrency import UserNotifications

@MainActor
final class AetherRouteApplicationDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation, NSUserInterfaceValidations, UNUserNotificationCenterDelegate {
    private static let lifecycleLogger = AppLog.logger(category: AppLog.Category.appLifecycle)

    var tunnel: TunnelManager?
    private var terminationReplyPending = false
    private var signalTerminationPending = false
    private var terminationSignalSource: (any DispatchSourceSignal)?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        AppDockVisibilityController.shared.apply()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Cap shared URLCache so long-running background refreshes and Sparkle
        // checks never accumulate multi-megabyte SQLite WAL or heap buffers.
        URLCache.shared.memoryCapacity = 4 * 1024 * 1024
        URLCache.shared.diskCapacity = 16 * 1024 * 1024
        AppDockVisibilityController.shared.apply(force: true)
        DispatchQueue.main.async {
            AppDockVisibilityController.shared.apply(force: true)
            if StartupBehaviorPreferences.launchSilentlyInMenuBar() {
                for window in NSApplication.shared.windows where window.canBecomeMain {
                    window.orderOut(nil)
                }
            }
        }
        installTerminationSignalSource()
        installQuitAppleEventHandler()
        UNUserNotificationCenter.current().delegate = self
        Task { @MainActor [weak self] in
            await self?.tunnel?.prepare()
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.notification.request.identifier
        defer { completionHandler() }
        DispatchQueue.main.async {
            if identifier.hasPrefix("com.aetherroute.update.") {
                NSApplication.shared.activate(ignoringOtherApps: true)
                #if !AETHERROUTE_APP_STORE
                SparkleUpdaterController.shared.checkForUpdates()
                #endif
            } else {
                AppWindowManager.shared.showMainWindow()
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            tunnel?.handleIncomingExternalURL(url)
        }
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        AppDockVisibilityController.shared.apply(force: true)
        let mainWindowIsVisible = AppWindowManager.shared.mainWindow?.isVisible == true
        if !flag || !mainWindowIsVisible {
            AppWindowManager.shared.showMainWindow()
        } else {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        return true
    }

    func applicationShouldTerminate(
        _ sender: NSApplication
    ) -> NSApplication.TerminateReply {
        AppWindowManager.shared.isTerminating = true
        Self.lifecycleLogger.info(
            "stage=applicationTermination source=AppKit requested pending=\(self.terminationReplyPending, privacy: .public)"
        )
        guard !terminationReplyPending, let tunnel else {
            return terminationReplyPending ? .terminateLater : .terminateNow
        }
        guard tunnel.requiresDisconnectBeforeApplicationTermination else {
            return .terminateNow
        }

        terminationReplyPending = true
        tunnel.prepareForApplicationTermination()
        Task { @MainActor [weak self, weak sender] in
            guard let self else { return }
            let disconnected = await tunnel
                .disconnectForApplicationTermination()
            self.terminationReplyPending = false
            if !disconnected {
                tunnel.isApplicationTerminating = false
                tunnel.resumeAfterCancelledApplicationTermination()
                AppWindowManager.shared.isTerminating = false
            }
            (sender ?? NSApplication.shared).reply(toApplicationShouldTerminate: disconnected)
        }
        return .terminateLater
    }

    @objc func terminate(_ sender: Any?) {
        guard !terminationReplyPending && !signalTerminationPending else {
            Self.lifecycleLogger.info(
                "stage=applicationTermination terminateAction ignored reason=pending"
            )
            return
        }
        NSApplication.shared.terminate(sender)
    }

    func applicationWillTerminate(_ notification: Notification) {
        Self.lifecycleLogger.info("stage=applicationTermination willTerminate")
        terminationSignalSource?.cancel()
        terminationSignalSource = nil
        tunnel?.prepareForApplicationTermination()
        tunnel = nil
    }

    @objc func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        true
    }

    @objc func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        true
    }

    private func installQuitAppleEventHandler() {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleQuitAppleEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kCoreEventClass),
            andEventID: AEEventID(kAEQuitApplication)
        )
        Self.lifecycleLogger.info(
            "stage=applicationTermination quitAppleEventHandler armed"
        )
    }

    @objc func handleQuitAppleEvent(
        _ event: NSAppleEventDescriptor,
        withReplyEvent replyEvent: NSAppleEventDescriptor
    ) {
        guard !terminationReplyPending && !signalTerminationPending else {
            Self.lifecycleLogger.info(
                "stage=applicationTermination quitAppleEvent ignored reason=pending"
            )
            return
        }
        Self.lifecycleLogger.info(
            "stage=applicationTermination quitAppleEvent received"
        )
        tunnel?.prepareForApplicationTermination()
        NSApplication.shared.terminate(nil)
    }

    private func installTerminationSignalSource() {
        guard terminationSignalSource == nil else { return }

        // applicationShouldTerminate(_:) is invoked for AppKit termination,
        // not for the default Unix SIGTERM disposition. Keep the signal
        // handler async-signal-safe by asking Dispatch to monitor SIGTERM,
        // then re-enter the existing AppKit termination path on the main
        // queue so NetworkExtension can restore routes and DNS before exit.
        Darwin.signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(
            signal: SIGTERM,
            queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                await self?.handleTerminationSignal()
            }
        }
        source.resume()
        terminationSignalSource = source
        Self.lifecycleLogger.info(
            "stage=applicationTermination signal=SIGTERM armed"
        )
    }

    private func handleTerminationSignal() async {
        guard !signalTerminationPending else {
            Self.lifecycleLogger.info(
                "stage=applicationTermination signal=SIGTERM ignored reason=pending"
            )
            return
        }
        signalTerminationPending = true
        AppWindowManager.shared.isTerminating = true
        Self.lifecycleLogger.info(
            "stage=applicationTermination signal=SIGTERM received"
        )
        tunnel?.prepareForApplicationTermination()

        let disconnected = if let tunnel {
            await tunnel.disconnectForApplicationTermination()
        } else {
            true
        }
        guard disconnected else {
            signalTerminationPending = false
            tunnel?.isApplicationTerminating = false
            tunnel?.resumeAfterCancelledApplicationTermination()
            AppWindowManager.shared.isTerminating = false
            Self.lifecycleLogger.fault(
                "stage=applicationTermination signal=SIGTERM cancelled reason=networkRecoveryFailed"
            )
            return
        }

        Self.lifecycleLogger.info(
            "stage=applicationTermination signal=SIGTERM exit"
        )
        Darwin.exit(EXIT_SUCCESS)
    }
}

/// Quit requested from a SwiftUI control. Never call `terminate` from a
/// main-queue block or a main-actor task: while connected,
/// `applicationShouldTerminate` answers `.terminateLater` and AppKit waits in
/// a nested run loop for the disconnect to reply, but that reply is itself
/// main-actor work queued behind the block that is still running, so the app
/// never quits. A run-loop perform leaves the main queue free.
@MainActor
enum AppTermination {
    static func request() {
        NSApp.perform(
            #selector(NSApplication.terminate(_:)),
            with: nil,
            afterDelay: 0
        )
    }
}

struct WindowChromeSynchronizer: NSViewRepresentable {
    let title: String
    let showsTitle: Bool
    var isMainWindow: Bool = false
    /// The main window keeps SwiftUI's own toolbar: the page title, page
    /// actions, search and the sidebar button sit in the Liquid Glass
    /// toolbar (1.5.2). Settings keeps the compact title bar, as System
    /// Settings does.
    var usesNativeToolbar: Bool = false

    func makeNSView(context: Context) -> WindowChromeView {
        let view = WindowChromeView()
        view.update(title: title, showsTitle: showsTitle, isMainWindow: isMainWindow, usesNativeToolbar: usesNativeToolbar)
        return view
    }

    func updateNSView(_ nsView: WindowChromeView, context: Context) {
        nsView.update(title: title, showsTitle: showsTitle, isMainWindow: isMainWindow, usesNativeToolbar: usesNativeToolbar)
    }
}

final class WindowChromeView: NSView {
    private static let automaticSidebarToggleIdentifier =
        "com.apple.SwiftUI.navigationSplitView.toggleSidebar"

    private static func isAutomaticSidebarToggleItem(
        _ identifier: NSToolbarItem.Identifier
    ) -> Bool {
        identifier == .toggleSidebar
            || identifier.rawValue == automaticSidebarToggleIdentifier
            || identifier.rawValue.localizedCaseInsensitiveContains("toggleSidebar")
    }

    private var expectedTitle = ""
    private var showsWindowTitle = true
    private var isMainWindow = false
    private var usesNativeToolbar = false
    private var chromeUpdateScheduled = false
    nonisolated(unsafe) private weak var observedWindow: NSWindow?
    nonisolated(unsafe) private weak var observedToolbar: NSToolbar?
    nonisolated(unsafe) private var titleObservation: NSKeyValueObservation?
    nonisolated(unsafe) private var toolbarObservation: NSKeyValueObservation?
    nonisolated(unsafe) private var toolbarVisibilityObservation: NSKeyValueObservation?
    nonisolated(unsafe) private var transparencyCancellable: AnyCancellable?
    nonisolated(unsafe) private var atmosphereCancellable: AnyCancellable?
    private let visibilityCoordinator = WindowVisibilityCoordinator()

    func update(title: String, showsTitle: Bool, isMainWindow: Bool = false, usesNativeToolbar: Bool = false) {
        expectedTitle = title
        showsWindowTitle = showsTitle
        self.isMainWindow = isMainWindow
        let toolbarModeChanged = self.usesNativeToolbar != usesNativeToolbar
        self.usesNativeToolbar = usesNativeToolbar
        if toolbarModeChanged || observedToolbar !== (observedWindow ?? window)?.toolbar {
            syncToolbarObservers(for: (observedWindow ?? window)?.toolbar)
        }
        scheduleApplyWindowChrome()
        scheduleRegisterMainWindowIfNeeded()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopObservingWindow()
        visibilityCoordinator.stopObserving()
        observedWindow = window
        if let window {
            // Prevent AppKit's 5-minute NSPersistentUIManager window-state
            // snapshots (which allocate ~15–24 MiB of transient dirty backing
            // buffers) and disable automatic window tabbing / CoreSpotlight
            // WindowTab indexing on page switches.
            if window.isRestorable {
                window.isRestorable = false
            }
            if window.tabbingMode != .disallowed {
                window.tabbingMode = .disallowed
            }
        }
        visibilityCoordinator.observe(window)
        scheduleRegisterMainWindowIfNeeded()
        if !usesNativeToolbar, let window {
            titleObservation = window.observe(\.title, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    self?.scheduleApplyWindowChrome()
                }
            }
            toolbarObservation = window.observe(\.toolbar, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.syncToolbarObservers(for: (self.observedWindow ?? self.window)?.toolbar)
                    self.scheduleApplyWindowChrome()
                }
            }
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(windowDidBecomeKey(_:)),
                name: NSWindow.didBecomeKeyNotification,
                object: window
            )
        }
        syncToolbarObservers(for: window?.toolbar)
        transparencyCancellable = AppWindowTransparencyController.shared.$transparency
            .map { $0 <= 0.001 }
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.applyWindowChrome()
                }
            }
        atmosphereCancellable = AppAtmosphereController.shared.objectWillChange
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    await Task.yield()
                    self?.applyWindowChrome()
                }
            }
        scheduleApplyWindowChrome()
        Task { @MainActor [weak self] in
            await Task.yield()
            self?.applyWindowChrome()
            self?.visibilityCoordinator.recoverIfNeeded()
        }
    }

    private func syncToolbarObservers(for toolbar: NSToolbar?) {
        if let previous = observedToolbar {
            NotificationCenter.default.removeObserver(
                self,
                name: NSToolbar.willAddItemNotification,
                object: previous
            )
        }
        toolbarVisibilityObservation?.invalidate()
        toolbarVisibilityObservation = nil
        observedToolbar = toolbar
        guard let toolbar else { return }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(toolbarWillAddItem(_:)),
            name: NSToolbar.willAddItemNotification,
            object: toolbar
        )
        if !usesNativeToolbar {
            toolbarVisibilityObservation = toolbar.observe(\.isVisible, options: [.new]) { [weak self] _, change in
                guard change.newValue == true else { return }
                Task { @MainActor [weak self] in
                    self?.scheduleApplyWindowChrome()
                }
            }
        }
    }

    @objc
    private func windowDidBecomeKey(_ notification: Notification) {
        syncToolbarObservers(for: (observedWindow ?? window)?.toolbar)
        scheduleApplyWindowChrome()
    }

    private func scheduleRegisterMainWindowIfNeeded() {
        guard isMainWindow, let targetWindow = window else { return }
        guard AppWindowManager.shared.mainWindow !== targetWindow else { return }
        DispatchQueue.main.async { [weak self, weak targetWindow] in
            guard let self,
                  self.isMainWindow,
                  let window = self.window,
                  let targetWindow,
                  window === targetWindow else { return }
            AppWindowManager.shared.registerMainWindow(window)
        }
    }

    private func scheduleApplyWindowChrome() {
        guard !chromeUpdateScheduled else { return }
        chromeUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.chromeUpdateScheduled = false
            self.applyWindowChrome()
        }
    }

    @objc
    private func toolbarWillAddItem(_ notification: Notification) {
        guard let item = notification.userInfo?["item"] as? NSToolbarItem,
              Self.isAutomaticSidebarToggleItem(item.itemIdentifier) else { return }
        scheduleApplyWindowChrome()
    }

    // On macOS 27 a visible NSToolbar retains a dependency context per
    // column on every NSTableView update. Keep the native split view and
    // move its only toolbar action into the title bar.
    private final class SidebarAccessory: NSTitlebarAccessoryViewController {}

    @objc private func togglePageSidebar() {
        NotificationCenter.default.post(name: .togglePageSidebar, object: nil)
    }

    private func installSidebarToggle(in window: NSWindow, toolbar: NSToolbar) {
        if toolbar.isVisible { toolbar.isVisible = false }
        let label = AppLocalization.string("Toggle Sidebar")
        if let existing = window.titlebarAccessoryViewControllers.first(where: { $0 is SidebarAccessory }),
           let button = existing.view as? NSButton {
            button.target = self
            button.toolTip = label
            button.setAccessibilityLabel(label)
            return
        }
        guard let image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: label) else {
            toolbar.isVisible = true
            return
        }
        let accessory = SidebarAccessory()
        accessory.layoutAttribute = .left
        let button = NSButton(image: image, target: self, action: #selector(togglePageSidebar))
        button.bezelStyle = .accessoryBarAction
        button.isBordered = false
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.setAccessibilityIdentifier("toggle-page-sidebar")
        button.frame = NSRect(x: 0, y: 0, width: AetherVisual.controlHeightCompact, height: AetherVisual.controlHeightInline)
        accessory.view = button
        window.addTitlebarAccessoryViewController(accessory)
    }

    private func applyWindowChrome() {
        guard let window = observedWindow ?? window else { return }
        if window.isRestorable {
            window.isRestorable = false
        }
        if window.tabbingMode != .disallowed {
            window.tabbingMode = .disallowed
        }
        if AppWindowTransparencyController.shared.effectiveTransparency <= 0.001 {
            let wasOpaque = window.isOpaque
            if !wasOpaque {
                window.isOpaque = true
            }
            if window.backgroundColor != AetherVisual.stageCanvasNSColor {
                window.backgroundColor = AetherVisual.stageCanvasNSColor
            }
            if !wasOpaque {
                window.invalidateShadow()
            }
        } else {
            AppWindowTransparencyController.shared.applyWindowBacking(
                to: window,
                opaqueBackgroundColor: AetherVisual.stageCanvasNSColor
            )
        }
        AppWindowTransparencyController.shared.syncSidebarBackdrop(in: window)
        if #available(macOS 27, *), isMainWindow, usesNativeToolbar, let toolbar = window.toolbar {
            installSidebarToggle(in: window, toolbar: toolbar)
        }
        // SwiftUI owns the title and toolbar of a window that uses them.
        guard !usesNativeToolbar else { return }
        if window.title != expectedTitle {
            window.title = expectedTitle
        }
        if !window.titlebarAppearsTransparent {
            window.titlebarAppearsTransparent = true
        }
        let targetVisibility: NSWindow.TitleVisibility = showsWindowTitle ? .visible : .hidden
        if window.titleVisibility != targetVisibility {
            window.titleVisibility = targetVisibility
        }
        lockSidebarCollapse(in: window.contentViewController)
        if observedToolbar !== window.toolbar {
            syncToolbarObservers(for: window.toolbar)
        }

        guard let toolbar = window.toolbar else { return }
        if toolbar.isVisible {
            toolbar.isVisible = false
        }
        while let index = toolbar.items.firstIndex(where: {
            Self.isAutomaticSidebarToggleItem($0.itemIdentifier)
        }) {
            toolbar.removeItem(at: index)
        }
    }

    private func lockSidebarCollapse(in controller: NSViewController?) {
        guard let controller else { return }
        if let splitController = controller as? NSSplitViewController {
            for item in splitController.splitViewItems where item.behavior == .sidebar {
                if item.isCollapsed {
                    item.isCollapsed = false
                }
                if item.canCollapse {
                    item.canCollapse = false
                }
            }
        }
        for child in controller.children {
            lockSidebarCollapse(in: child)
        }
    }

    nonisolated private func stopObservingWindow() {
        NotificationCenter.default.removeObserver(self)
        titleObservation?.invalidate()
        titleObservation = nil
        toolbarObservation?.invalidate()
        toolbarObservation = nil
        toolbarVisibilityObservation?.invalidate()
        toolbarVisibilityObservation = nil
        transparencyCancellable?.cancel()
        transparencyCancellable = nil
        atmosphereCancellable?.cancel()
        atmosphereCancellable = nil
        observedToolbar = nil
        observedWindow = nil
    }

    deinit {
        stopObservingWindow()
    }
}

@MainActor
private enum NavigationShortcutMonitor {
    private static var monitor: Any?
    private static weak var tunnel: TunnelManager?

    static func install(tunnel: TunnelManager) {
        self.tunnel = tunnel
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
            event in
            let modifiers = event.modifierFlags.intersection(
                .deviceIndependentFlagsMask
            )
            if event.keyCode == 48, let window = NSApp.keyWindow,
               AppWindowManager.isMainWindowCandidate(window), window.attachedSheet == nil {
                NotificationCenter.default.post(name: .pageKeyboardNavigation, object: nil)
            }
            guard modifiers == .command,
                  let tunnel = self.tunnel,
                  tunnel.hasAcceptedPrivacyDisclosure,
                  !tunnel.isNetworkSetupRequired,
                  let keyWindow = NSApp.keyWindow,
                  AppWindowManager.isMainWindowCandidate(keyWindow),
                  keyWindow.attachedSheet == nil,
                  let key = event.charactersIgnoringModifiers,
                  let section = section(for: key)
            else { return event }
            NotificationCenter.default.post(
                name: .aetherRouteNavigateToSection,
                object: section.rawValue
            )
            return nil
        }
    }

    private static func section(for key: String) -> AppSection? {
        switch key {
        case "1": return .overview
        case "2": return .proxies
        case "3": return .profiles
        case "4": return .connections
        case "5": return .rules
        case "6": return .dns
        case "7": return .logs
        default: return nil
        }
    }
}

@main
struct AetherRouteApp: App {
    @NSApplicationDelegateAdaptor(AetherRouteApplicationDelegate.self)
    private var applicationDelegate
    @StateObject private var language: AppLanguageController
    @StateObject private var appearance: AppAppearanceController
    private let dockVisibility: AppDockVisibilityController
    private let menuBarIconController: AppMenuBarIconController
    private let menuBarTrafficController: MenuBarTrafficController
    private let startup: AppStartupController
    // Owned for the singleton lifetime of the App without subscribing `App.body`
    // to TunnelManager's 40+ @Published properties (avoids global scene fan-out
    // to Settings/MenuBarExtra on background telemetry & subscription refreshes).
    private let tunnel: TunnelManager
    private let automation: AppAutomationController
    private let distribution: IndependentDistributionController
    private let runtimeEnvironment: AppRuntimeEnvironmentController
    private let updater = SparkleUpdaterController.shared

    init() {
        _appearance = StateObject(wrappedValue: AppAppearanceController.shared)
        let dockVisibility = AppDockVisibilityController.shared
        self.dockVisibility = dockVisibility
        menuBarIconController = AppMenuBarIconController.shared
        menuBarTrafficController = MenuBarTrafficController.shared
        startup = AppStartupController.shared
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        if ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW"] != nil {
            // MenuBarExtra can cause XCTest to observe a newly launched app as
            // background-only before SwiftUI has restored the main window.
            // UI review builds must be an ordinary foreground app so the test
            // runner can attach without relying on Dock or Finder activation.
            NSApplication.shared.setActivationPolicy(.regular)
            NSApplication.shared.activate()
        }
        switch ProcessInfo.processInfo.environment[
            "AETHERROUTE_UI_REVIEW_APPEARANCE"
        ] {
        case "dark":
            NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        case "light":
            NSApplication.shared.appearance = NSAppearance(named: .aqua)
        default:
            break
        }
#endif
        let language = AppLanguageController()
        let tunnel = TunnelManager()
        tunnel.registerAppleScriptBridge()
        let distribution = IndependentDistributionController()
        distribution.loadLocalReceipt()
        _language = StateObject(wrappedValue: language)
        self.tunnel = tunnel
        self.distribution = distribution
        self.automation = AppAutomationController(
            tunnel: tunnel,
            distribution: distribution
        )
        self.runtimeEnvironment = AppRuntimeEnvironmentController(tunnel: tunnel)
        applicationDelegate.tunnel = tunnel
        NavigationShortcutMonitor.install(tunnel: tunnel)
    }

    var body: some Scene {
        mainWindow

        MenuBarExtra {
            MenuBarContent(telemetry: tunnel.telemetryViewModel)
                .environmentObject(tunnel)
                .environmentObject(language)
                .environmentObject(appearance)
                .aetherWindowTransparencyRoot()
                .environment(\.locale, language.locale)
                .preferredColorScheme(appearance.preference.colorScheme)
                .id(language.preference)
        } label: {
            MenuBarExtraLabelHost(
                tunnel: tunnel,
                updater: updater,
                iconController: menuBarIconController,
                trafficController: menuBarTrafficController,
                productDisplayName: productDisplayName
            )
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(appearance)
                .environmentObject(dockVisibility)
                .environmentObject(menuBarIconController)
                .environmentObject(menuBarTrafficController)
                .environmentObject(startup)
                .environmentObject(tunnel)
                .environmentObject(automation)
                .environmentObject(distribution)
                .environmentObject(language)
                .aetherWindowTransparencyRoot()
                .environment(\.locale, language.locale)
        }
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
    }

    private var isMenuPanelReview: Bool {
#if DEBUG
        ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_PANEL"] == "1"
            && ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW"] != nil
#else
        false
#endif
    }

    private var mainWindow: some Scene {
        Window(productDisplayName, id: "main") {
            MainWindowRootHost {
                Group {
#if DEBUG
                    if isMenuPanelReview {
                        // Render the actual popover in an isolated review window so
                        // UI tools can exercise it without touching the host tunnel.
                        MenuBarContent(telemetry: tunnel.telemetryViewModel)
                            .preferredColorScheme(
                                ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_APPEARANCE"].map {
                                    $0 == "dark" ? .dark : .light
                                } ?? appearance.preference.colorScheme
                            )
                            .fixedSize(horizontal: true, vertical: true)
                    } else {
                        ContentView()
                    }
#else
                    ContentView()
#endif
                }
            }
            .environmentObject(tunnel)
            .environmentObject(runtimeEnvironment)
            .environmentObject(language)
            .environmentObject(appearance)
            .aetherWindowTransparencyRoot()
            .environment(\.locale, language.locale)
        }
        .defaultSize(
            width: isMenuPanelReview ? AetherVisual.menuBarPopoverWidth : AetherVisual.windowWidth,
            height: isMenuPanelReview ? 440 : AetherVisual.windowHeight
        )
        .windowResizability(isMenuPanelReview ? .contentSize : .contentMinSize)
        // A compact glass toolbar holding only the sidebar button (1.5.2);
        // each page draws its title and actions in its own header, aligned
        // with its content, and scrolls beneath the glass.
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .commands {
            AetherRouteAppCommands(tunnel: tunnel, language: language)
        }
    }

    private var productDisplayName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? "AetherRoute"
    }

}

private struct AetherRouteAppCommands: Commands {
    @ObservedObject var tunnel: TunnelManager
    @ObservedObject var language: AppLanguageController

    var body: some Commands {
        let _ = language.preference
        CommandGroup(after: .appInfo) {
            CheckForUpdatesCommandButton()
#if AETHERROUTE_INDEPENDENT
            UninstallCommandButton()
#endif
        }
        CommandMenu(AppLocalization.string("Tunnel")) {
            Button(tunnel.primaryActionTitle) {
                Task {
                    await tunnel.setEnabled(!tunnel.isEnabled)
                }
            }
            .disabled(!tunnel.canPerformPrimaryAction)
            .keyboardShortcut("k", modifiers: [.command, .shift])

            Button(AppLocalization.string("Reconnect")) {
                Task {
                    await tunnel.reconnect()
                }
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(!tunnel.isConnected)

            Divider()

            Menu(AppLocalization.string("Routing Mode")) {
                Button(AppLocalization.string("Rule")) {
                    Task { await tunnel.setRoutingMode(.rule) }
                }
                .keyboardShortcut("1", modifiers: [.command, .option])

                Button(AppLocalization.string("Global")) {
                    Task { await tunnel.setRoutingMode(.global) }
                }
                .keyboardShortcut("2", modifiers: [.command, .option])

                Button(AppLocalization.string("Direct")) {
                    Task { await tunnel.setRoutingMode(.direct) }
                }
                .keyboardShortcut("3", modifiers: [.command, .option])
            }
            .disabled(!tunnel.canChangeRoutingMode)

#if !AETHERROUTE_APP_STORE
            Divider()

            Button(AppLocalization.string("Check for Updates…")) {
                SparkleUpdaterController.shared.checkForUpdates()
            }
            .keyboardShortcut("u", modifiers: [.command, .shift])
#endif
        }
        CommandMenu(AppLocalization.string("Navigate")) {
            Button(AppLocalization.string("Command Palette…")) {
                AppWindowManager.shared.showMainWindow()
                NotificationCenter.default.post(name: .aetherRouteToggleCommandPalette, object: nil)
            }
            .keyboardShortcut("k", modifiers: .command)
            .disabled(!tunnel.hasAcceptedPrivacyDisclosure || tunnel.isNetworkSetupRequired)
            Divider()
            ForEach(AppSection.allCases) { section in
                Button(section.title) {
                    AppWindowManager.shared.showMainWindow()
                    NotificationCenter.default.post(
                        name: .aetherRouteNavigateToSection,
                        object: section.rawValue
                    )
                }
                .keyboardShortcut(
                    section.keyboardShortcut,
                    modifiers: .command
                )
                .disabled(!tunnel.hasAcceptedPrivacyDisclosure || tunnel.isNetworkSetupRequired)
            }
            Divider()
            Button(AppLocalization.string("Previous proxy node")) {
                Task {
                    await tunnel.cycleManualProxySelection(.previous)
                }
            }
            .keyboardShortcut(
                .leftArrow,
                modifiers: [.command, .option]
            )
            .disabled(!tunnel.canCycleManualProxySelection)

            Button(AppLocalization.string("Next proxy node")) {
                Task {
                    await tunnel.cycleManualProxySelection(.next)
                }
            }
            .keyboardShortcut(
                .rightArrow,
                modifiers: [.command, .option]
            )
            .disabled(!tunnel.canCycleManualProxySelection)
        }

        CommandMenu(AppLocalization.string("Proxy")) {
            Button(AppLocalization.string("Copy Terminal Export Command")) {
                guard let command = try? tunnel.localProxySettings
                    .shellEnvironmentCommand() else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
            }
            .keyboardShortcut("c", modifiers: [.command, .control])
            .disabled(!tunnel.canCopyTerminalProxyCommand)

            Button(AppLocalization.string("Copy Terminal Unset Command")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(
                    LocalProxySettings.clearShellEnvironmentCommand,
                    forType: .string
                )
            }
            .keyboardShortcut("u", modifiers: [.command, .control])
        }
    }
}

private struct MenuBarExtraLabelHost: View {
    @ObservedObject var tunnel: TunnelManager
    @ObservedObject var updater: SparkleUpdaterController
    let iconController: AppMenuBarIconController
    let trafficController: MenuBarTrafficController
    let productDisplayName: String

    private var menuBarAccessibilityLabel: String {
        let base = "\(productDisplayName) · \(tunnel.statusTitle)"
        guard updater.availability.availableVersion != nil else { return base }
        return "\(base) · \(AppLocalization.string("Update available"))"
    }

    var body: some View {
        MenuBarStatusItemView(
            iconController: iconController,
            trafficController: trafficController,
            isConnected: tunnel.isConnected,
            hasUpdate: updater.availability.availableVersion != nil
        )
        .equatable()
        .accessibilityLabel(menuBarAccessibilityLabel)
    }
}

private struct MenuBarVisibilitySynchronizer: NSViewRepresentable {
    let onVisibilityChanged: (Bool) -> Void

    func makeNSView(context: Context) -> MenuBarVisibilityTrackerView {
        let view = MenuBarVisibilityTrackerView()
        view.onVisibilityChanged = onVisibilityChanged
        return view
    }

    func updateNSView(_ nsView: MenuBarVisibilityTrackerView, context: Context) {
        nsView.onVisibilityChanged = onVisibilityChanged
    }
}

private final class MenuBarVisibilityTrackerView: NSView {
    var onVisibilityChanged: ((Bool) -> Void)?
    private weak var observedWindow: NSWindow?
    private var lastNotifiedVisibility: Bool?
    nonisolated(unsafe) private var transparencyCancellable: AnyCancellable?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopObserving()
        guard let window else {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window == nil else { return }
                self.notifyVisibility(false)
            }
            return
        }
        observedWindow = window
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(checkVisibility),
            name: NSWindow.didChangeOcclusionStateNotification,
            object: window
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(checkVisibility),
            name: NSWindow.didBecomeKeyNotification,
            object: window
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(checkVisibility),
            name: NSWindow.didResignKeyNotification,
            object: window
        )
        transparencyCancellable = AppWindowTransparencyController.shared.$transparency
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, let window = self.observedWindow ?? self.window else { return }
                    AppWindowTransparencyController.shared.syncMenuBarPopoverBackdrop(in: window)
                }
            }
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, self.window === window else { return }
            self.checkVisibility()
        }
    }

    @objc private func checkVisibility() {
        guard let window = observedWindow ?? window else {
            notifyVisibility(false)
            return
        }
        let isVisible = window.isVisible && window.occlusionState.contains(.visible)
        if isVisible {
            AppWindowTransparencyController.shared.syncMenuBarPopoverBackdrop(in: window)
        }
        notifyVisibility(isVisible)
    }

    private func notifyVisibility(_ isVisible: Bool) {
        guard lastNotifiedVisibility != isVisible else { return }
        lastNotifiedVisibility = isVisible
        onVisibilityChanged?(isVisible)
    }

    private func stopObserving() {
        NotificationCenter.default.removeObserver(self)
        transparencyCancellable?.cancel()
        transparencyCancellable = nil
        observedWindow = nil
    }

    deinit {
        transparencyCancellable?.cancel()
        NotificationCenter.default.removeObserver(self)
    }
}

private struct MenuBarContent: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @EnvironmentObject private var language: AppLanguageController
    @ObservedObject private var appearance = AppAppearanceController.shared
    @ObservedObject private var detachedPanel = DetachedMenuPanelController.shared
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.aetherEffectiveWindowTransparency) private var effectiveTransparency
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingNodes = false
    @State private var selectedGroupName: String?
    @State private var mainPaneHeight: CGFloat = AetherVisual.menuNodePaneDefaultHeight
    @State private var controlCenterHeaderHeight: CGFloat = 0
    @State private var controlCenterFooterHeight: CGFloat = 0
    @State private var controlCenterMiddleHeight: CGFloat = 0
    @State private var isMenuVisible = false
    @State private var copiedMessage: String?
    @State private var isPinHovered = false
    @State private var requestCloseAll = false
    @AppStorage("showMenuDetails") private var showsMenuDetails = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    let telemetry: NetworkTelemetryViewModel
    var telemetrySource: String = "menubar"

    var body: some View {
        VStack(spacing: 0) {
            if tunnel.hasAcceptedPrivacyDisclosure && !tunnel.isNetworkSetupRequired {
                readyContent
                    .task { await tunnel.prepare() }
            } else {
                privacyRequiredContent
            }
        }
        .frame(width: AetherVisual.menuBarPopoverWidth)
        .background {
            MenuBarVisibilitySynchronizer { isVisible in
                isMenuVisible = isVisible
                tunnel.setRealtimeTelemetryPreferred(isVisible, for: telemetrySource)
                if !isVisible {
                    showingNodes = false
                }
            }
        }
        // The menu bar window is already system glass; only Reduce
        // Transparency or Solid (0%) needs an opaque ground (detached panels host their
        // own rounded surface).
        .background {
            if telemetrySource != "detached-panel" {
                Rectangle()
                    .fill(
                        AetherDynamicSurfaceStyle(
                            role: (reduceTransparency || effectiveTransparency <= 0.001)
                                ? .stageCanvas
                                : .windowBackdropTint,
                            colorStudy: colorStudy,
                            transparency: effectiveTransparency
                        )
                    )
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            if telemetrySource == "detached-panel" {
                DetachedMenuPanelController.shared.updatePreferredContentHeight(newHeight)
            }
        }
        .onChange(of: tunnel.activeProfile?.yaml) { _, _ in showingNodes = false }
        .onChange(of: tunnel.activeProfileID) { _, _ in
            showingNodes = false
            selectedGroupName = nil
        }
        .onChange(of: tunnel.activeProfileOverrides) { _, _ in
            // Reset selected group when profileOverrides change.
            showingNodes = false
            selectedGroupName = nil
        }
#if DEBUG
        .task {
            // Isolated screenshot review only: open the node list on launch.
            if ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_PANEL_NODES"] == "1" {
                try? await Task.sleep(for: .milliseconds(500))
                showingNodes = true
            }
        }
#endif
        .onAppear {
            AppWindowManager.shared.openWindowAction = { [openWindow] in
                openWindow(id: "main")
            }
        }
        .onDisappear {
            tunnel.setRealtimeTelemetryPreferred(false, for: telemetrySource)
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
            showingNodes = false
        }
        .preferredColorScheme(menuReviewColorScheme ?? appearance.preference.colorScheme)
    }

    private var menuReviewColorScheme: ColorScheme? {
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        switch ProcessInfo.processInfo.environment[
            "AETHERROUTE_UI_REVIEW_APPEARANCE"
        ] {
        case "light": .light
        case "dark": .dark
        default: nil
        }
#else
        nil
#endif
    }

    private var availableMenuMaxHeight: CGFloat {
        let visibleHeight = (NSApplication.shared.keyWindow?.screen ?? NSScreen.main)?.visibleFrame.height ?? 800
        return max(AetherVisual.menuNodePaneMinHeight, floor(visibleHeight - 80))
    }

    /// Laid out like a Control Center module: state and the switch first,
    /// then live traffic, then one glass group for the exit and the modes;
    /// terminal helpers and app commands live in the overflow menu. Opening
    /// node selection slides into a bounded-height sub-pane so the popover
    /// geometry stays steady without clipping off-screen.
    private var readyContent: some View {
        let maxPanelHeight = availableMenuMaxHeight
        let pinnedHeight = controlCenterHeaderHeight + controlCenterFooterHeight + 2
        let maxMiddleHeight = max(220, maxPanelHeight - pinnedHeight)
        let totalMeasured = controlCenterHeaderHeight + controlCenterMiddleHeight + controlCenterFooterHeight
        return ZStack {
            if showingNodes, !selectableMenuGroups.isEmpty {
                MenuNodeSelectorPane(
                    groups: selectableMenuGroups,
                    selectedGroupName: $selectedGroupName,
                    onClose: {
                        withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                            showingNodes = false
                        }
                    }
                )
                .padding(AetherVisual.s3)
                .frame(height: min(maxPanelHeight, max(AetherVisual.menuNodePaneMinHeight, mainPaneHeight)))
                .transition(nodePaneTransition)
            } else {
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, AetherVisual.s3)
                        .padding(.vertical, AetherVisual.s2)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                            if h > 0 { controlCenterHeaderHeight = h }
                        }

                    AetherInstrumentHairline()

                    ScrollView {
                        mainMiddleContent
                            .onGeometryChange(for: CGFloat.self) { proxy in
                                proxy.size.height
                            } action: { newHeight in
                                if !showingNodes, newHeight > 0 {
                                    controlCenterMiddleHeight = newHeight
                                    let combined = controlCenterHeaderHeight + newHeight + controlCenterFooterHeight
                                    mainPaneHeight = min(maxPanelHeight, combined)
                                }
                            }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(
                        height: controlCenterMiddleHeight > 0
                            ? min(controlCenterMiddleHeight, maxMiddleHeight)
                            : nil
                    )
                    .frame(maxHeight: maxMiddleHeight)

                    AetherInstrumentHairline()

                    footer
                        .padding(.horizontal, AetherVisual.s3)
                        .padding(.vertical, AetherVisual.s2)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                            if h > 0 { controlCenterFooterHeight = h }
                        }
                }
                .onChange(of: totalMeasured) { _, newTotal in
                    if !showingNodes, newTotal > 0 {
                        mainPaneHeight = min(maxPanelHeight, newTotal)
                    }
                }
                .transition(mainPaneTransition)
            }
        }
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: showingNodes)
    }

    private var nodePaneTransition: AnyTransition {
        AetherVisual.isReduceMotionEffective(reduceMotion)
            ? .opacity
            : .asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .trailing).combined(with: .opacity)
            )
    }

    private var mainPaneTransition: AnyTransition {
        AetherVisual.isReduceMotionEffective(reduceMotion)
            ? .opacity
            : .asymmetric(
                insertion: .move(edge: .leading).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)
            )
    }

    private var mainMiddleContent: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            if tunnel.isConnected {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    HStack(alignment: .top, spacing: AetherVisual.s3) {
                        VStack(alignment: .leading, spacing: AetherVisual.sCompact) {
                            HStack(spacing: AetherVisual.s2) {
                                AetherInstrumentRotorBadge(
                                    direction: .down,
                                    size: AetherVisual.rowTileSize,
                                    isActive: true
                                )
                                MenuLiveTrafficMetric(
                                    title: "Download",
                                    dot: nil,
                                    metric: .download,
                                    telemetry: telemetry,
                                    isLive: isMenuVisible,
                                    isHero: true
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VStack(alignment: .trailing, spacing: AetherVisual.sCompact) {
                            HStack(spacing: AetherVisual.s2) {
                                MenuLiveTrafficMetric(
                                    title: "Upload",
                                    dot: nil,
                                    metric: .upload,
                                    telemetry: telemetry,
                                    isLive: isMenuVisible,
                                    isHero: true,
                                    trailingAligned: true
                                )
                                AetherInstrumentRotorBadge(
                                    direction: .up,
                                    size: AetherVisual.rowTileSize,
                                    isActive: true
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    AetherInstrumentHairline()

                    VStack(alignment: .leading, spacing: AetherVisual.s1) {
                        HStack(spacing: AetherVisual.s2) {
                            Text(AppLocalization.string("Live traffic"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                            HStack(spacing: AetherVisual.s1) {
                                Circle()
                                    .fill(AetherVisual.trafficDownloadColor)
                                    .frame(width: AetherVisual.trafficTipCoreSize, height: AetherVisual.trafficTipCoreSize)
                                Text(AppLocalization.string("Download"))
                                    .font(.caption2)
                                    .foregroundStyle(AetherVisual.secondaryText)
                            }
                            HStack(spacing: AetherVisual.s1) {
                                Circle()
                                    .fill(AetherVisual.trafficUploadColor)
                                    .frame(width: AetherVisual.trafficTipCoreSize, height: AetherVisual.trafficTipCoreSize)
                                Text(AppLocalization.string("Upload"))
                                    .font(.caption2)
                                    .foregroundStyle(AetherVisual.secondaryText)
                            }
                            Spacer(minLength: AetherVisual.s1)
                            MenuLiveTrafficMetric(
                                title: "Connections",
                                dot: nil,
                                metric: .connections,
                                telemetry: telemetry,
                                isLive: isMenuVisible,
                                isInlineCompact: true
                            )
                        }
                        MenuTrafficGraph(model: telemetry, isLive: isMenuVisible)
                    }

                    if showsMenuDetails {
                        MenuMemoryFooter(telemetry: telemetry, isLive: isMenuVisible)
                    }
                }
                .padding(AetherVisual.s3)
                .menuPopoverCard(cornerRadius: Self.groupRadius)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // The switch is disabled in these cases; say why and where to go
            // instead of leaving a dead end.
            if tunnel.profiles.isEmpty {
                menuNotice(
                    symbol: "doc.badge.plus",
                    tint: .secondary,
                    title: AppLocalization.string("No profile yet"),
                    detail: AppLocalization.string("Import a profile or add a subscription to connect."),
                    action: AppLocalization.string("Add Profile"),
                    section: .profiles
                )
                .accessibilityIdentifier("menu-no-profile")
            } else if !tunnel.distributionConnectionAccess.permitsNewConnection {
                menuNotice(
                    symbol: "key.fill",
                    tint: .orange,
                    title: AppLocalization.string("License required"),
                    detail: tunnel.statusDetail,
                    action: AppLocalization.string("Open Settings"),
                    settingsTab: "about"
                )
                .accessibilityIdentifier("menu-license-notice")
            } else if isFailed {
                menuNotice(
                    symbol: "exclamationmark.triangle.fill",
                    tint: .red,
                    title: AppLocalization.string("Could not connect"),
                    detail: tunnel.statusDetail,
                    action: AppLocalization.string("Details"),
                    section: .overview
                )
                .accessibilityIdentifier("menu-connection-failure")
            } else if let notice = subscriptionNotice {
                menuNotice(
                    symbol: notice.alert.isSevere
                        ? "exclamationmark.octagon.fill"
                        : "exclamationmark.triangle.fill",
                    tint: notice.alert.isSevere ? .red : .orange,
                    title: notice.title,
                    detail: notice.detail,
                    action: AppLocalization.string("Profiles"),
                    section: .profiles
                )
                .accessibilityIdentifier("menu-subscription-notice")
            }

            AetherInstrumentHairline()

            routeGroup

            if showsMenuDetails && isMenuVisible && tunnel.isConnected {
                AetherMenuInstrumentMatrixView(
                    egressStore: tunnel.egressProbeStore,
                    telemetry: telemetry
                )
                .padding(AetherVisual.s3)
                .menuPopoverCard(cornerRadius: Self.groupRadius)
            }

            if tunnel.effectiveRoutingMode != .direct,
               let group = activeMenuExitGroup,
               let selectionMessage = tunnel.proxySelectionMessages[group.name] {
                Label(selectionMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AetherReadableTint(color: .orange))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("menu-proxy-selection-message")
            }

            if let routingMessage = tunnel.routingModeMessage {
                Label(
                    routingMessage,
                    systemImage: tunnel.routingModeMessageIsError
                        ? "exclamationmark.triangle.fill"
                        : "checkmark.circle.fill"
                )
                .font(.caption)
                .foregroundStyle(
                    tunnel.routingModeMessageIsError
                        ? AnyShapeStyle(AetherReadableTint(color: .orange))
                        : AnyShapeStyle(AetherVisual.secondaryText)
                )
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("menu-routing-mode-message")
            }

            if let engineMessage = tunnel.networkEngineMessage {
                HStack(alignment: .top, spacing: AetherVisual.s2) {
                    Label(
                        engineMessage,
                        systemImage: tunnel.networkEngineMessageIsError
                            ? "exclamationmark.triangle.fill"
                            : "info.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(
                        tunnel.networkEngineMessageIsError
                            ? AnyShapeStyle(AetherReadableTint(color: .orange))
                            : AnyShapeStyle(AetherVisual.secondaryText)
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    if tunnel.networkEngineBlockedNeedsSetup {
                        Spacer(minLength: AetherVisual.s1)
                        Button(AppLocalization.string("Network Setup…")) {
                            AppWindowManager.shared.showMainWindow()
                        }
                        .buttonStyle(.aetherGlassCapsule)
                        .lineLimit(1)
                        .fixedSize()
                    }
                }
                .accessibilityIdentifier("menu-network-engine-message")
            }
        }
        .padding(.horizontal, AetherVisual.s3)
        .padding(.vertical, AetherVisual.s2)
        .animation(AetherVisual.animation(AetherVisual.panelSpring, reduceMotion: reduceMotion), value: tunnel.isConnected)
    }

    /// The active subscription running out or ended, worded for the panel.
    private var subscriptionNotice: (alert: SubscriptionUsageAlert, title: String, detail: String)? {
        guard let usage = tunnel.effectiveActiveSubscriptionUsage else { return nil }
        let alert = SubscriptionUsageAlert.evaluate(usage, now: .now)
        let title: String
        switch alert {
        case .none: return nil
        case .low: title = AppLocalization.string("Subscription traffic is running low")
        case .expiring: title = AppLocalization.string("Subscription expires soon")
        case .exhausted: title = AppLocalization.string("Subscription traffic is used up")
        case .expired: title = AppLocalization.string("Subscription has expired")
        }
        return (alert, title, SubscriptionUsageLine.summary(usage, alert: alert, now: .now))
    }

    private static let groupRadius = AetherVisual.compactPanelRadius
    private static let rowTileSize = AetherVisual.rowTileSize

    /// One line of guidance in the panel's own style: symbol, what is wrong,
    /// and a link to the page that fixes it.
    private func menuNotice(
        symbol: String,
        tint: Color,
        title: String,
        detail: String,
        action: String,
        section: AppSection? = nil,
        settingsTab: String? = nil
    ) -> some View {
        HStack(alignment: .top, spacing: AetherVisual.s2) {
            Image(systemName: symbol)
                .foregroundStyle(
                    tint == .secondary
                        ? AnyShapeStyle(AetherVisual.secondaryText)
                        : AnyShapeStyle(AetherReadableTint(color: tint))
                )
                .frame(width: AetherVisual.s5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: AetherVisual.s2)
            Button(action) {
                if let settingsTab {
                    AppWindowManager.shared.requestSettingsTab(settingsTab)
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openSettings()
                } else if let section {
                    NotificationCenter.default.post(
                        name: .aetherRouteNavigateToSection,
                        object: section.rawValue
                    )
                    AppWindowManager.shared.showMainWindow()
                }
            }
            .buttonStyle(.aetherGlassCapsule)
            .lineLimit(1)
            .fixedSize()
        }
        .padding(AetherVisual.s3)
        .menuPopoverCard(cornerRadius: Self.groupRadius)
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(spacing: AetherVisual.s3) {
            ConnectionMedallion(
                phase: ConnectionMedallion.Phase(tunnel: tunnel),
                size: AetherVisual.menuBarPopoverMedallionSize,
                pausesWhenInactive: false,
                isVisible: isMenuVisible
            )
            .padding(AetherVisual.s1)
            VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                Text(tunnel.compactStatusTitle)
                    .font(.title3.weight(.bold))
                    .tracking(-0.3)
                    .foregroundStyle(isFailed ? AnyShapeStyle(AetherReadableTint(color: .red)) : AnyShapeStyle(Color.primary))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .contentTransition(.opacity)
                    .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: tunnel.compactStatusTitle)
                headerSubtitle
                    .font(.caption)
                    .foregroundStyle(AetherVisual.strongSecondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: AetherVisual.s2)
            Button {
                detachedPanel.toggle(language: language, appearance: appearance) {
                    MenuBarContent(
                        telemetry: tunnel.telemetryViewModel,
                        telemetrySource: "detached-panel"
                    )
                    .environmentObject(tunnel)
                    .environmentObject(language)
                    .environmentObject(appearance)
                }
            } label: {
                Image(systemName: detachedPanel.isPinned ? "pin.fill" : "pin")
                    .font(.callout.weight(detachedPanel.isPinned ? .semibold : .medium))
                    .rotationEffect(.degrees(detachedPanel.isPinned ? 45 : 0))
                    .foregroundStyle(
                        detachedPanel.isPinned
                            ? AnyShapeStyle(AetherVisual.pinLockedForeground)
                            : (isPinHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                    )
                    .frame(width: AetherVisual.controlHeightCompact, height: AetherVisual.controlHeightCompact)
                    .background {
                        if detachedPanel.isPinned {
                            Circle()
                                .fill(AetherVisual.instrumentInkPrimary)
                        } else if isPinHovered {
                            Circle()
                                .fill(AetherVisual.interactiveRowActiveFill)
                        }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.aetherPressable)
            .aetherControlGlass(
                in: Circle(),
                surfaceStyle: AetherVisual.dynamicPopoverControlFill
            )
            .onHover { isPinHovered = $0 }
            .aetherLiquidSpring(isPressed: false, isHovered: isPinHovered)
            .help(
                detachedPanel.isPinned
                    ? AppLocalization.string("Unpin floating panel")
                    : AppLocalization.string("Pin as floating panel")
            )
            .accessibilityLabel(
                detachedPanel.isPinned
                    ? AppLocalization.string("Unpin floating panel")
                    : AppLocalization.string("Pin as floating panel")
            )
            .accessibilityIdentifier("menu-pin-panel-button")

            // Drawn rather than a native Toggle: the panel never activates
            // the app, and AppKit draws a native switch grey there even
            // when it is on.
            ConnectionSwitch(
                identifier: "menu-connection-toggle",
                isCompact: true,
                pausesSpinnerWhenInactive: false
            )
        }
    }

    @ViewBuilder
    private var headerSubtitle: some View {
        if isTransitioningSubtitleState {
            Text(verbatim: tunnel.statusDetail)
        } else if tunnel.isConnected, let since = tunnel.connectedSince {
            let engineTitle = tunnel.effectiveConnectedEngineMode.shortTitle
            if isMenuVisible {
                TimelineView(.periodic(from: since, by: 60)) { context in
                    Text(verbatim: engineTitle + " · " + AppLocalization.duration(context.date.timeIntervalSince(since)))
                    .monospacedDigit()
                }
            } else {
                Text(verbatim: engineTitle + " · " + AppLocalization.duration(Date.now.timeIntervalSince(since)))
                .monospacedDigit()
            }
        } else {
            Text(verbatim: "AetherRoute")
        }
    }

    private var isTransitioningSubtitleState: Bool {
        if tunnel.isSwitchingNetworkEngine { return true }
        switch tunnel.state {
        case .connecting, .recovering, .disconnecting:
            return true
        default:
            return false
        }
    }

    /// The exit and the two modes in one glass group, rows as in System
    /// Settings.
    private var routeGroup: some View {
        VStack(spacing: 0) {
            if tunnel.effectiveRoutingMode == .direct, tunnel.activeProfileSummary != nil {
                directExitRow
                rowDivider
            } else if let group = activeMenuExitGroup {
                exitRow(group)
                rowDivider
            }
            if !tunnel.profiles.isEmpty {
                ProfileSwitcherMenu(
                    style: .menuBarRow,
                    opensMainWindowOnManage: true,
                    accessibilityIdentifier: "menu-profile-switcher"
                )
                rowDivider
            }
            VStack(spacing: AetherVisual.s2) {
                panelRow(
                    symbol: "arrow.triangle.branch",
                    tint: .orange,
                    // "Routing mode" left too little room for the 3-segment control at 344pt in English.
                    title: AppLocalization.string("Routing (menu bar panel row)")
                ) {
                    RoutingModeSegmentedControl(
                        selection: Binding(
                            get: { tunnel.effectiveRoutingMode },
                            set: { mode in Task { await tunnel.setRoutingMode(mode) } }
                        ),
                        isEnabled: tunnel.canChangeRoutingMode,
                        fillsWidth: true
                    )
                    .frame(width: 176)
                }
#if AETHERROUTE_INDEPENDENT
                panelRow(
                    symbol: tunnel.networkEngineMode == .tun ? "bolt.shield.fill" : "shield.fill",
                    tint: .blue,
                    // "Network engine" left no room for the control in English.
                    title: AppLocalization.string("Engine (menu bar panel row)")
                ) {
                    NetworkEngineSegmentedControl(
                        selection: networkEngineBinding,
                        isEnabled: tunnel.canChangeNetworkEngine,
                        usesShortTitles: true,
                        fillsWidth: true
                    )
                    // Exact 176pt width aligns both leading and trailing edges with the Routing control above.
                    .frame(width: 176)
                }
#endif
            }
            .padding(.vertical, AetherVisual.s2)
#if AETHERROUTE_INDEPENDENT
            rowDivider
#endif
            Button {
                showsMenuDetails.toggle()
            } label: {
                HStack {
                    Label(AppLocalization.string("More network controls"), systemImage: "slider.horizontal.3")
                    Spacer()
                    Image(systemName: showsMenuDetails ? "chevron.up" : "chevron.down")
                }
                .font(.callout)
                .padding(.horizontal, AetherVisual.s2)
                .padding(.vertical, AetherVisual.s2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("menu-network-details")
#if AETHERROUTE_INDEPENDENT
            if showsMenuDetails {
                HStack(spacing: AetherVisual.s2) {
                    compactToggleTile(
                        symbol: "network",
                        tint: .teal,
                        title: AppLocalization.string("Allow LAN"),
                        isOn: Binding(
                            get: { tunnel.localProxySettings.allowLAN },
                            set: { enabled in
                                Task {
                                    await tunnel.setAllowLAN(enabled, reconnectTUNIfNeeded: true)
                                }
                            }
                        ),
                        isDisabled: tunnel.isTransitioning || tunnel.isSwitchingNetworkEngine,
                        identifier: "menu-allow-lan-toggle"
                    )
                    compactToggleTile(
                        symbol: "waveform.path.ecg.rectangle",
                        tint: .purple,
                        title: AppLocalization.string("MITM Inspection"),
                        isOn: Binding(
                            get: { tunnel.mitmConfiguration.isEnabled },
                            set: { enabled in
                                tunnel.setMITMEnabled(enabled)
                            }
                        ),
                        isDisabled: tunnel.isTransitioning || tunnel.isSwitchingNetworkEngine,
                        identifier: "menu-mitm-toggle"
                    )
                }
                .padding(.horizontal, AetherVisual.s1)
                .padding(.vertical, AetherVisual.s1)
                if tunnel.activeProfile?.subscription != nil || tunnel.isConnected {
                    rowDivider
                    HStack(spacing: AetherVisual.s2) {
                        if let activeID = tunnel.activeProfileID, tunnel.activeProfile?.subscription != nil {
                            Button {
                                Task { await tunnel.refreshSubscription(id: activeID) }
                            } label: {
                                Label(AppLocalization.string("Refresh Subscription"), systemImage: "arrow.clockwise")
                                    .font(.caption.weight(.medium))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(MenuInlineActionButtonStyle(isDestructive: false))
                            .disabled(!tunnel.canRefreshSubscription(id: activeID))
                            .accessibilityIdentifier("menu-refresh-subscription-button")
                        }
                        if tunnel.isConnected {
                            Button {
                                requestCloseAll = true
                            } label: {
                                Label(AppLocalization.string("Close All"), systemImage: "xmark.circle")
                                    .font(.caption.weight(.medium))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(MenuInlineActionButtonStyle(isDestructive: true))
                            .confirmClosingConnections($requestCloseAll, tunnel: tunnel)
                            .accessibilityIdentifier("menu-close-all-connections-button")
                        }
                    }
                    .padding(.horizontal, AetherVisual.s2)
                    .padding(.vertical, AetherVisual.s1)
                }
            }
            if let proxyMessage = tunnel.localProxySettingsMessage {
                Text(verbatim: proxyMessage)
                    .font(.caption2)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, AetherVisual.s3)
                    .padding(.bottom, AetherVisual.s2)
                    .accessibilityIdentifier("menu-local-proxy-message")
            }
            if tunnel.localProxySettings.allowLAN {
                MenuBarLANAddressBanner(tunnel: tunnel)
            }
#endif
        }
        .animation(AetherVisual.animation(AetherVisual.disclosure, reduceMotion: reduceMotion), value: tunnel.localProxySettings.allowLAN)
        .onChange(of: tunnel.effectiveRoutingMode) { _, mode in
            if mode == .direct {
                showingNodes = false
            }
        }
    }

    private var rowDivider: some View {
        AetherInstrumentHairline(leadingInset: AetherVisual.rowTileSize + AetherVisual.s2)
    }

    private func compactToggleTile(
        symbol: String,
        tint: Color,
        title: String,
        isOn: Binding<Bool>,
        isDisabled: Bool,
        identifier: String
    ) -> some View {
        HStack(spacing: AetherVisual.s1) {
            AetherSubtleRowIcon(symbol: symbol, color: tint, size: AetherVisual.s5)
            Text(title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(title, isOn: isOn)
                .toggleStyle(MenuPopoverSwitchToggleStyle())
                .labelsHidden()
                .disabled(isDisabled)
                .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, AetherVisual.s2)
        .frame(minHeight: AetherVisual.controlHeightCompact)
        .frame(maxWidth: .infinity)
        .background(
            AetherVisual.dynamicControlGlassFill,
            in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                .strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: AetherVisual.glassFallbackHairlineWidth)
        }
    }

    private func panelRow<Trailing: View>(
        symbol: String,
        tint: Color,
        title: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: AetherVisual.s2) {
            AetherSubtleRowIcon(symbol: symbol, color: tint, size: Self.rowTileSize)
            Text(title)
                .font(.callout)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .frame(minHeight: AetherVisual.controlHeightCompact)
        .padding(.horizontal, AetherVisual.s1)
    }

    private var directExitRow: some View {
        HStack(spacing: AetherVisual.s2) {
            AetherSubtleRowIcon(symbol: "bolt.fill", color: .green, size: Self.rowTileSize)
            Text(verbatim: AppLocalization.string("Direct outbound (no proxy)"))
            .font(.body.weight(.medium))
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: AetherVisual.controlHeightCompact)
        .padding(.horizontal, AetherVisual.s1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("menu-direct-outlet-row")
    }

    private func exitRow(_ group: ProxyGroupConfigurationSummary) -> some View {
        let isLoadBalance = group.strategy.lowercased() == "load-balance"
        let member: String? = if isLoadBalance {
            nil
        } else if group.name == "GLOBAL" {
            tunnel.proxySelections["GLOBAL"]?.selectedMember
                ?? tunnel.activeProfileSummary.flatMap { TunnelManager.resolvedGlobalTargetMember(in: $0) }
        } else {
            tunnel.proxySelections[group.name]?.selectedMember
        }
        let resolvedLeaf = member.map { tunnel.resolvedLeafNode(from: $0) }
        let leaf = (resolvedLeaf != member) ? resolvedLeaf : nil
        return Button {
            selectedGroupName = group.name
            withAnimation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion)) {
                showingNodes = true
            }
        } label: {
            HStack(spacing: AetherVisual.s2) {
                AetherSubtleRowIcon(symbol: "globe", color: .indigo, size: Self.rowTileSize)
                MenuSelectedNodeTitle(
                    member: member,
                    leaf: leaf,
                    fallbackTitle: isLoadBalance ? group.name : nil
                )
                if let member {
                    MenuExitRowLatencyLeaf(
                        groupName: group.name,
                        member: member,
                        latencyStore: tunnel.latencyStore,
                        tunnel: tunnel
                    )
                }
                AetherDisclosureChevron(isExpanded: showingNodes)
            }
            .frame(minHeight: AetherVisual.controlHeightCompact)
            .padding(.horizontal, AetherVisual.s1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.aetherInteractiveRow(isActive: showingNodes))
        .help(Text(verbatim: member ?? (isLoadBalance ? group.name : AppLocalization.string("Select Node"))))
        .accessibilityIdentifier("menu-proxy-node-selector")
        .task(id: "\(group.name):\(tunnel.activeProfileID?.uuidString ?? "none"):\(tunnel.isConnected):\(tunnel.effectiveRoutingMode.rawValue):\(isMenuVisible)") {
            guard isMenuVisible else { return }
            if group.name == "GLOBAL" {
                tunnel.seedGlobalSelectionIfNeeded()
            }
            await tunnel.refreshProxySelection(group: group.name)
            await tunnel.refreshProxyLatencyIfNeeded(group: group.name)
        }
    }

    /// Two equal actions and the overflow menu. The version lives in that
    /// menu; an available update gets its own row above the actions.
    private var footer: some View {
        VStack(spacing: AetherVisual.s2) {
#if !AETHERROUTE_APP_STORE
            MenuUpdateStatus(
                updater: SparkleUpdaterController.shared,
                isVisible: isMenuVisible
            )
#endif
            footerActions
                .overlay(alignment: .top) {
                    if let copiedMessage {
                        Label(copiedMessage, systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AetherReadableTint(color: .green))
                            .padding(.horizontal, AetherVisual.s3)
                            .padding(.vertical, AetherVisual.s1)
                            .background {
                                if reduceTransparency || effectiveTransparency <= 0.001 {
                                    Capsule().fill(Color(nsColor: .windowBackgroundColor))
                                } else {
                                    Color.clear
                                        .aetherControlGlass(
                                            in: Capsule(),
                                            surfaceStyle: AetherVisual.dynamicPopoverControlFill
                                        )
                                }
                            }
                            .overlay {
                                Capsule().strokeBorder(AetherVisual.tintBorder(.green), lineWidth: 0.5)
                            }
                            .offset(y: -(AetherVisual.s6 + AetherVisual.s1))
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                }
        }
        .font(.callout)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: copiedMessage)
    }

    @ViewBuilder
    private var footerActions: some View {
        let actionRow = HStack(spacing: AetherVisual.glassMinimumSpacing) {
            Button {
                AppWindowManager.shared.showMainWindow()
            } label: {
                Text(AppLocalization.string("Open AetherRoute"))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.aetherGlassCapsule(surfaceStyle: AetherVisual.dynamicPopoverControlFill))
            if tunnel.effectiveRoutingMode != .direct, let group = activeMenuExitGroup {
                MenuGroupSpeedTestButton(
                    groupName: group.name,
                    latencyStore: tunnel.latencyStore,
                    fillsWidth: false,
                    isDisabled: group.members.isEmpty,
                    surfaceStyle: AetherVisual.dynamicPopoverControlFill,
                    accessibilityIdentifier: "menu-proxy-speedtest-button",
                    action: {
                        Task { await tunnel.testProxyLatency(group: group.name) }
                    },
                    onCancel: {
                        tunnel.cancelProxyLatency(group: group.name)
                    }
                )
                .fixedSize()
            }
            Menu {
                Text(verbatim: "AetherRoute \(SparkleUpdaterController.currentVersion)")
                Divider()
                Button(AppLocalization.string("Copy Proxy Command"), systemImage: "terminal") {
                    copy(terminalProxyCommand, label: AppLocalization.string("Shell export command copied"))
                }
                .disabled(!tunnel.canCopyTerminalProxyCommand)
                .accessibilityIdentifier("copy-terminal-proxy-button")
                Menu {
                    if let curlCmd = TerminalProxyEnvGenerator.curlCommand(
                        httpPort: tunnel.localProxySettings.httpPort,
                        socksPort: tunnel.localProxySettings.socksPort
                    ) {
                        Button(AppLocalization.string("Copy cURL Command")) {
                            copy(curlCmd, label: AppLocalization.string("cURL command copied"))
                        }
                        .accessibilityIdentifier("copy-curl-proxy-button")
                    }
                    if let gitCmd = TerminalProxyEnvGenerator.gitProxyCommand(
                        httpPort: tunnel.localProxySettings.httpPort,
                        socksPort: tunnel.localProxySettings.socksPort
                    ) {
                        Button(AppLocalization.string("Copy Git Proxy Command")) {
                            copy(gitCmd, label: AppLocalization.string("Git proxy command copied"))
                        }
                        .accessibilityIdentifier("copy-git-proxy-button")
                    }
                    if let sshCmd = TerminalProxyEnvGenerator.sshProxyCommand(
                        socksPort: tunnel.localProxySettings.socksPort
                    ) {
                        Button(AppLocalization.string("Copy SSH Proxy Command")) {
                            copy(sshCmd, label: AppLocalization.string("SSH proxy command copied"))
                        }
                        .accessibilityIdentifier("copy-ssh-proxy-button")
                    }
                } label: {
                    Label(AppLocalization.string("Quick Copy Presets"), systemImage: "doc.on.doc")
                }
                .disabled(!tunnel.canCopyTerminalProxyCommand)
                .accessibilityIdentifier("menu-quick-copy-presets")
                Menu {
                    ForEach(TerminalShellDialect.allCases) { dialect in
                        Button(dialect.displayTitle) {
                            copy(
                                terminalProxyCommand(for: dialect),
                                label: AppLocalization.format("%@ command copied", dialect.displayTitle)
                            )
                        }
                    }
                    Divider()
                    Button(AppLocalization.string("Copy PAC Script")) {
                        copy(terminalPACScript, label: AppLocalization.string("PAC script copied"))
                    }
                } label: {
                    Label(AppLocalization.string("Other Shells & PAC"), systemImage: "chevron.left.forwardslash.chevron.right")
                }
                .disabled(!tunnel.canCopyTerminalProxyCommand)
                .accessibilityIdentifier("menu-other-shells-pac")
#if AETHERROUTE_INDEPENDENT
                if !tunnel.canCopyTerminalProxyCommand {
                    Button(AppLocalization.string("Turn on the local proxy in Settings › Network."), systemImage: "gearshape") {
                        AppWindowManager.shared.requestSettingsTab("network")
                        NSApplication.shared.activate(ignoringOtherApps: true)
                        openSettings()
                    }
                    .accessibilityIdentifier("menu-open-network-settings-button")
                }
#endif
                Button(AppLocalization.string("Copy Clear Command"), systemImage: "terminal.fill") {
                    copy(LocalProxySettings.clearShellEnvironmentCommand, label: AppLocalization.string("Clear command copied"))
                }
                .accessibilityIdentifier("clear-terminal-proxy-button")
#if !AETHERROUTE_APP_STORE
                Divider()
                Button(AppLocalization.string("Check for Updates…"), systemImage: "arrow.triangle.2.circlepath") {
                    SparkleUpdaterController.shared.checkForUpdates()
                }
                .disabled(!SparkleUpdaterController.shared.canCheckOrFocusUpdateSession)
#endif
                Divider()
                Button(AppLocalization.string("Quit"), systemImage: "power") {
                    AppTermination.request()
                }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.aetherGlassCapsule(surfaceStyle: AetherVisual.dynamicPopoverControlFill))
            .fixedSize()
            .accessibilityLabel(AppLocalization.string("More"))
        }

        actionRow
    }

    private var terminalProxyCommand: String {
        terminalProxyCommand(for: .zshBash)
    }

    private func terminalProxyCommand(for dialect: TerminalShellDialect) -> String {
        (try? tunnel.localProxySettings.shellEnvironmentCommand(dialect: dialect))
            ?? TerminalProxyEnvGenerator.shellCommand(
                dialect: dialect,
                host: "127.0.0.1",
                httpPort: tunnel.localProxySettings.httpPort,
                socksPort: tunnel.localProxySettings.socksPort
            )
    }

    private var terminalPACScript: String {
        let host = tunnel.localProxySettings.allowLAN
            ? LANProxyServerController.shared.currentLANIP
            : "127.0.0.1"
        return (try? tunnel.localProxySettings.pacScript(host: host))
            ?? TerminalProxyEnvGenerator.pacScript(
                host: host,
                httpPort: tunnel.localProxySettings.httpPort,
                socksPort: tunnel.localProxySettings.socksPort
            )
    }

    private func copy(_ command: String, label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        copiedMessage = label
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedMessage = nil
        }
    }

    private var isFailed: Bool {
        if case .failed = tunnel.state { return true }
        return false
    }

    private var activeMenuExitGroup: ProxyGroupConfigurationSummary? {
        switch tunnel.effectiveRoutingMode {
        case .direct:
            return nil
        case .global:
            return tunnel.menuGlobalProxyGroup
        case .rule:
            return primaryGroup
        }
    }

    private var primaryGroup: ProxyGroupConfigurationSummary? {
        tunnel.resolvedPrimaryNodeSelectionGroup()
    }

    private var selectableMenuGroups: [ProxyGroupConfigurationSummary] {
        switch tunnel.effectiveRoutingMode {
        case .direct:
            return []
        case .global:
            return [tunnel.menuGlobalProxyGroup].compactMap { $0 }
        case .rule:
            let profileGroups = (tunnel.activeProfileSummary?.proxyGroups ?? [])
                .filter { $0.name != "GLOBAL" }
            guard let primary = primaryGroup else { return profileGroups }
            return [primary] + profileGroups.filter { $0.name != primary.name }
        }
    }

#if AETHERROUTE_INDEPENDENT
    private var networkEngineBinding: Binding<NetworkEngineMode> {
        Binding(
            get: { tunnel.networkEngineMode },
            set: { mode in
                Task { await tunnel.setNetworkEngineMode(mode) }
            }
        )
    }
#endif

    private var privacyRequiredContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: AetherVisual.s3) {
                AetherRouteBrandTile(size: AetherVisual.sheetIconSize)

                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    Text(tunnel.hasAcceptedPrivacyDisclosure
                        ? AppLocalization.string("Network setup required")
                        : AppLocalization.string("Privacy review required"))
                        .font(.headline)
                    Text(AppLocalization.string("Connection controls are locked"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                }
                Spacer()
            }
            .padding(AetherVisual.s4)

            Divider()

            VStack(alignment: .leading, spacing: AetherVisual.s3) {
                Text(tunnel.hasAcceptedPrivacyDisclosure
                    ? AppLocalization.string("Finish granting the network permissions in the main window before connecting.")
                    : AppLocalization.string("Review how profiles, network traffic, and DNS requests are handled before AetherRoute creates a network extension configuration."))
                    .font(.subheadline)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    openMainWindow()
                } label: {
                    Label(
                        tunnel.hasAcceptedPrivacyDisclosure
                            ? AppLocalization.string("Continue Setup")
                            : AppLocalization.string("Review Network Privacy"),
                        systemImage: "lock.shield"
                    )
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.aetherGlassProminent(tier: .compact))
                .accessibilityIdentifier("menu-privacy-review-button")
            }
            .padding(AetherVisual.s4)

            Divider()

            HStack {
                Spacer()
                Button(AppLocalization.string("Quit")) {
                    AppTermination.request()
                }
            }
            .buttonStyle(.borderless)
            .padding(AetherVisual.s4)
        }
    }

    private func openMainWindow() {
        AppWindowManager.shared.showMainWindow()
    }
}

private struct MenuPopoverSwitchToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        SwitchBody(configuration: configuration)
    }

    private struct SwitchBody: View {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false
        let configuration: Configuration

        var body: some View {
            Button {
                withAnimation(AetherVisual.animation(AetherVisual.switchToggle, reduceMotion: reduceMotion)) {
                    configuration.isOn.toggle()
                }
            } label: {
                EmptyView()
            }
            .buttonStyle(
                MenuPopoverSwitchButtonStyle(
                    isOn: configuration.isOn,
                    isHovered: isHovered,
                    isEnabled: isEnabled,
                    reduceMotion: reduceMotion
                )
            )
            .onHover { isHovered = $0 }
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) {
                    configuration.label
                }
                .labelsHidden()
            }
        }
    }

    private struct MenuPopoverSwitchButtonStyle: ButtonStyle {
        let isOn: Bool
        let isHovered: Bool
        let isEnabled: Bool
        let reduceMotion: Bool

        func makeBody(configuration: Configuration) -> some View {
            let shouldReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
            let isPressed = isEnabled && configuration.isPressed
            let knobWidth: CGFloat = (isPressed && !shouldReduceMotion) ? 17 : 14
            let knobShape = Capsule()

            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? AetherVisual.liquidConnectedGreen : AetherVisual.switchOffTrack)
                    .frame(width: 32, height: 18)

                if isOn {
                    Capsule()
                        .fill(AetherVisual.switchOnIndicator)
                        .frame(width: 1.5, height: 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, AetherVisual.sCompact)
                        .allowsHitTesting(false)
                }

                knobShape
                    .fill(
                        (isPressed && !shouldReduceMotion)
                            ? AetherVisual.switchPressedLensFill
                            : AetherVisual.sliderThumbRestFill
                    )
                    .aetherControlGlass(in: knobShape, tint: AetherVisual.sliderLensTint)
                    .overlay {
                        knobShape.strokeBorder(
                            AetherVisual.glassSpecularStroke,
                            lineWidth: AetherVisual.glassFallbackHairlineWidth
                        )
                    }
                    .frame(width: knobWidth, height: 14)
                    .padding(AetherVisual.sMicro)
                    .aetherLiquidSpring(isPressed: isPressed, isHovered: isHovered)
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : AetherVisual.disabledControlOpacity)
            .animation(AetherVisual.animation(AetherVisual.switchToggle, reduceMotion: reduceMotion), value: isOn)
            .animation(AetherVisual.animation(AetherVisual.liquidPinchSpring, reduceMotion: reduceMotion), value: isPressed)
        }
    }
}

private struct MenuBarLANAddressBanner: View {
    @ObservedObject var tunnel: TunnelManager
    @ObservedObject private var lanController = LANProxyServerController.shared

    var body: some View {
        let lanIP = lanController.currentLANIP
        let httpPort = tunnel.localProxySettings.httpPort
        let socksPort = tunnel.localProxySettings.socksPort
        let canReachOverLAN = tunnel.isConnected && lanIP != "127.0.0.1"
        let failureMessage = lanController.statusFailure.map {
            tunnel.localizedLANProxyStatusFailure($0)
        } ?? lanController.statusMessage
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            if let errorMessage = failureMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(AetherReadableTint(color: .orange))
                    .fixedSize(horizontal: false, vertical: true)
            } else if canReachOverLAN {
                AetherWrapPairLayout(horizontalGap: AetherVisual.s2, verticalGap: AetherVisual.s1, trailingWhenStacked: true) {
                    HStack(spacing: AetherVisual.s2) {
                        Image(systemName: "iphone.and.arrow.forward")
                            .foregroundStyle(AetherReadableTint(color: .teal))
                            .font(.callout)
                            .accessibilityHidden(true)
                        Text(verbatim: "\(lanIP):\(httpPort) · SOCKS5 :\(socksPort)")
                            .font(.caption.monospaced().weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    LanCopyGuideButton(
                        guideText: tunnel.localProxySettings.localizedLANConfigurationGuide(lanIP: lanIP),
                        isPopover: true
                    )
                    .fixedSize()
                }
                Text(AppLocalization.string("Other devices on this Wi-Fi can connect to this proxy."))
                    .font(.caption2)
                    .foregroundStyle(AetherVisual.secondaryText)
            } else {
                HStack(spacing: AetherVisual.s2) {
                    Image(systemName: "network.slash")
                        .foregroundStyle(AetherVisual.secondaryText)
                        .font(.callout)
                        .accessibilityHidden(true)
                    Text(
                        tunnel.isConnected
                            ? AppLocalization.string("No active Wi-Fi or Ethernet address detected yet.")
                            : AppLocalization.string("LAN sharing is ready and activates when connected.")
                    )
                    .font(.caption2)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AetherVisual.s3)
        .padding(.vertical, AetherVisual.s2)
        .background(AetherVisual.tintWash(.teal), in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous))
        .padding(.horizontal, AetherVisual.s2)
        .padding(.bottom, AetherVisual.s2)
        .transition(AetherVisual.insertion)
        .clipped()
    }
}

private struct LanCopyGuideButton: View {
    let guideText: String
    var isPopover: Bool = false
    var accessibilityIdentifier: String = "menu-copy-lan-guide-button"

    var body: some View {
        let button = AetherCopyButton(
            title: Text(AppLocalization.string("Copy Guide")),
            systemImage: "doc.on.doc",
            copiedTitle: Text(AppLocalization.string("Copied")),
            action: {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(guideText, forType: .string)
                return true
            }
        )
        .font(.caption.weight(.medium))

        Group {
            if isPopover {
                button.buttonStyle(.aetherGlassCapsule)
            } else {
                button
                    .aetherButton()
                    .controlSize(.small)
            }
        }
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

private struct MenuNodeLatency: View {
    let status: ProxyLatencyStatus
    var confidence: ProxyLatencyConfidence = .reachability

    var body: some View {
        let chipShape = RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
        return HStack(spacing: AetherVisual.sMicro) {
            Text(title)
                .font(.caption2.monospacedDigit().weight(.medium))
                .foregroundStyle(foregroundStyle)
                .fixedSize()
        }
        .padding(.horizontal, AetherVisual.sCompact)
        .padding(.vertical, AetherVisual.sMicro)
        .background(pillBackground, in: chipShape)
        .help(status.isMeasured ? confidence.localizedHint : title)
    }

    private var foregroundStyle: AnyShapeStyle {
        switch status.band {
        case .fast:
            return AnyShapeStyle(AetherReadableTint(color: .green))
        case .moderate:
            return AnyShapeStyle(AetherReadableTint(color: .orange))
        case .slow:
            return AnyShapeStyle(AetherReadableTint(color: .red))
        case nil:
            return status == .timedOut
                ? AnyShapeStyle(AetherReadableTint(color: .red))
                : AnyShapeStyle(AetherVisual.secondaryText)
        }
    }

    private var pillBackground: Color {
        switch status.band {
        case .fast:
            return AetherVisual.tintFill(.green)
        case .moderate:
            return AetherVisual.tintFill(.orange)
        case .slow:
            return AetherVisual.tintFill(.red)
        case nil:
            return status == .timedOut
                ? AetherVisual.tintFill(.red)
                : AetherVisual.instrumentChipTrack
        }
    }

    private var title: String {
        status.localizedTitle
    }
}

private struct MenuNodeSelectorPane: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let groups: [ProxyGroupConfigurationSummary]
    @Binding var selectedGroupName: String?
    let onClose: () -> Void
    @State private var orderedMembers: [String] = []
    @State private var selecting = false
    @State private var searchText = ""
    @State private var hoveredMember: String?
    @State private var keyboardHighlightedMember: String?
    @State private var latencyRevision: UInt64 = 0
    @FocusState private var isSearchFocused: Bool
    @FocusState private var isPaneFocused: Bool

    private var activeGroup: ProxyGroupConfigurationSummary {
        if let selectedGroupName,
           let matched = groups.first(where: { $0.name == selectedGroupName }) {
            return matched
        }
        return groups[0]
    }

    private var selectedMember: String? {
        _ = latencyRevision
        if activeGroup.strategy.lowercased() == "load-balance" {
            return nil
        }
        return tunnel.resolvedMenuSelectedMember(for: activeGroup)
    }

    private var proxySummaryByName: [String: ProxyConfigurationSummary] {
        Dictionary(
            (tunnel.activeProfileSummary?.proxies ?? []).map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var unsupported: Set<String> {
        Set((tunnel.activeProfileSummary?.proxies ?? [])
            .filter { !$0.recognition.isSelectable }.map(\.name))
    }

    private var filteredMembers: [String] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return orderedMembers }
        return orderedMembers.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        let group = activeGroup
        let isSelectStrategy = group.strategy.lowercased() == "select"
        let isLoadBalance = group.strategy.lowercased() == "load-balance"
        let selectionMode = tunnel.proxySelectionMode(for: group.name)
        let preferredMember = (group.name != "GLOBAL" && isSelectStrategy && selectionMode == .failover)
            ? tunnel.preferredProxyMembers[group.name]
            : nil
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            let headerBar = HStack(spacing: AetherVisual.glassMinimumSpacing) {
                Button(action: onClose) {
                    HStack(spacing: AetherVisual.s1) {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.semibold))
                        Text(AppLocalization.string("Back"))
                    }
                }
                .buttonStyle(.aetherGlassCapsule)
                .accessibilityIdentifier("menu-node-back-button")

                Text(verbatim: groups.count > 1 ? AppLocalization.string("Select Node") : group.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                MenuGroupSpeedTestButton(
                    groupName: group.name,
                    latencyStore: tunnel.latencyStore,
                    fillsWidth: false,
                    isDisabled: group.members.isEmpty,
                    accessibilityIdentifier: "menu-node-speedtest-button",
                    action: {
                        Task { await tunnel.testProxyLatency(group: group.name) }
                    },
                    onCancel: {
                        tunnel.cancelProxyLatency(group: group.name)
                    }
                )
            }

            headerBar

            if groups.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AetherVisual.sCompact) {
                        ForEach(groups) { candidate in
                            let isSelectedGroup = candidate.name == group.name
                            Button {
                                withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                                    selectedGroupName = candidate.name
                                }
                            } label: {
                                let chipShape = RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous)
                                Text(verbatim: candidate.name)
                                    .font(.caption.weight(isSelectedGroup ? .semibold : .medium))
                                    .foregroundStyle(isSelectedGroup ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                                    .padding(.horizontal, AetherVisual.pillHorizontalPadding)
                                    .padding(.vertical, AetherVisual.pillVerticalPadding)
                                    .background(
                                        isSelectedGroup ? AetherVisual.instrumentChipSelected : AetherVisual.instrumentChipTrack,
                                        in: chipShape
                                    )
                                    .overlay {
                                        chipShape
                                            .strokeBorder(
                                                isSelectedGroup ? AetherVisual.instrumentChipSelectedStroke : AetherVisual.subtleHairlineStroke,
                                                lineWidth: 0.5
                                            )
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("menu-group-chip-\(candidate.name)")
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                if orderedMembers.count > Self.searchThreshold {
                    HStack(spacing: AetherVisual.s1) {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline)
                            .foregroundStyle(AetherVisual.secondaryText)
                        TextField(AppLocalization.string("Search nodes"), text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.subheadline)
                            .focused($isSearchFocused)
                            .onSubmit {
                                activateHighlightedMember(in: group, currentSelected: selectedMember, preferredMember: preferredMember)
                            }
                            .onExitCommand {
                                if searchText.isEmpty {
                                    onClose()
                                } else {
                                    searchText = ""
                                }
                            }
                            .accessibilityLabel(AppLocalization.string("Search nodes"))
                            .accessibilityIdentifier("menu-node-search-field")
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(AetherVisual.secondaryText)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(AppLocalization.string("Clear"))
                        }
                    }
                    .padding(.horizontal, AetherVisual.s2)
                    .padding(.vertical, AetherVisual.sCompact)
                    .background(
                        AetherVisual.stageCanvasBackground,
                        in: RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
                            .strokeBorder(AetherVisual.panelStroke, lineWidth: 0.5)
                    }
                }

                if orderedMembers.isEmpty {
                    Text(AppLocalization.string("No nodes available"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if filteredMembers.isEmpty {
                    Text(AppLocalization.string("No matching nodes"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    let summariesByName = proxySummaryByName
                    let unsupportedSet = unsupported
                    let currentSelected = isLoadBalance ? nil : selectedMember
                    let isRequestPending = tunnel.proxySelectionRequests.contains(group.name)
                    let activeDelegatedLeaf = isSelectStrategy
                        ? currentSelected.flatMap { tunnel.resolvedSubgroupDisplayLeaf(for: $0, in: group) }
                        : nil
                    ScrollViewReader { scrollProxy in
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(filteredMembers, id: \.self) { member in
                                    let proxy = summariesByName[member]
                                    let isMemberUnsupported = unsupportedSet.contains(member)
                                    let subgroupLeaf = tunnel.resolvedSubgroupDisplayLeaf(for: member, in: group)
                                    let isSelectedRow = member == currentSelected
                                    let isDelegatedRow = !isSelectedRow && activeDelegatedLeaf == member
                                    let failoverBadge: MenuFailoverBadge? = if let preferredMember {
                                        if member == preferredMember {
                                            .preferred
                                        } else if isSelectedRow && currentSelected != preferredMember {
                                            .backupInUse
                                        } else {
                                            nil
                                        }
                                    } else {
                                        nil
                                    }
                                    let row = MenuNodeRow(
                                        groupName: group.name,
                                        member: member,
                                        subgroupLeaf: subgroupLeaf,
                                        protocolName: proxy?.protocolName,
                                        transportName: proxy?.transportName,
                                        isSelected: isSelectedRow,
                                        isDelegatedLeaf: isDelegatedRow,
                                        failoverBadge: failoverBadge,
                                        isInteractive: isSelectStrategy,
                                        isHovered: hoveredMember == member || keyboardHighlightedMember == member,
                                        isUnsupported: isMemberUnsupported,
                                        latencyStore: tunnel.latencyStore,
                                        tunnel: tunnel,
                                        onHoverChange: { hovering in
                                            if hovering {
                                                hoveredMember = member
                                                keyboardHighlightedMember = nil
                                            } else if hoveredMember == member {
                                                hoveredMember = nil
                                            }
                                        },
                                        action: {
                                            selectMember(member, in: group, currentSelected: currentSelected, preferredMember: preferredMember)
                                        }
                                    )
                                    Group {
                                        if isSelectStrategy {
                                            row.disabled(selecting || isRequestPending || isMemberUnsupported)
                                        } else {
                                            row
                                        }
                                    }
                                    .id(member)
                                }
                            }
                        }
                        .frame(maxHeight: .infinity)
                        .onChange(of: keyboardHighlightedMember) { _, target in
                            guard let target else { return }
                            withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                                scrollProxy.scrollTo(target)
                            }
                        }
                        .onHover { inside in
                            if !inside {
                                hoveredMember = nil
                            }
                        }
                    }
                }
            }
            .padding(AetherVisual.s2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .menuPopoverCard(cornerRadius: AetherVisual.compactPanelRadius)

            MenuNodeSelectorFooter(
                group: group,
                selectionMode: selectionMode,
                message: tunnel.proxySelectionMessages[group.name]
            )
        }
        .focusable(orderedMembers.count <= Self.searchThreshold)
        .focused($isPaneFocused)
        .focusEffectDisabled()
        .onExitCommand(perform: onClose)
        .onKeyPress(.downArrow) {
            moveKeyboardSelection(step: 1, isSelectStrategy: isSelectStrategy)
            return .handled
        }
        .onKeyPress(.upArrow) {
            moveKeyboardSelection(step: -1, isSelectStrategy: isSelectStrategy)
            return .handled
        }
        .onKeyPress(.return) {
            guard !isSearchFocused else { return .ignored }
            activateHighlightedMember(in: group, currentSelected: selectedMember, preferredMember: preferredMember)
            return .handled
        }
        .onChange(of: selectedGroupName) { _, _ in
            hoveredMember = nil
            keyboardHighlightedMember = nil
            searchText = ""
        }
        .onChange(of: searchText) { _, _ in
            hoveredMember = nil
            keyboardHighlightedMember = nil
        }
        .onDisappear {
            hoveredMember = nil
            keyboardHighlightedMember = nil
        }
        .onReceive(tunnel.latencyStore.$proxyLatencies) { _ in
            guard activeGroup.strategy.lowercased() != "select"
                || orderedMembers.contains(where: { tunnel.resolvedSubgroupDisplayLeaf(for: $0, in: activeGroup) != nil })
            else { return }
            latencyRevision &+= 1
        }
        .task(id: group.name) {
            if group.name == "GLOBAL" {
                tunnel.seedGlobalSelectionIfNeeded()
            }
            updateOrder(for: group)
            isPaneFocused = orderedMembers.count <= Self.searchThreshold
            await tunnel.refreshProxySelection(group: group.name)
            guard !Task.isCancelled else { return }
            updateOrder(for: group)
            isPaneFocused = orderedMembers.count <= Self.searchThreshold
            if tunnel.isConnected {
                if !tunnel.isUIReviewMode && group.strategy.lowercased() != "select" {
                    await tunnel.refreshTelemetry()
                    guard !Task.isCancelled else { return }
                }
                await tunnel.refreshProxyLatencyIfNeeded(group: group.name)
                guard !Task.isCancelled else { return }
                updateOrder(for: group)
            }
        }
    }

    private static let searchThreshold = 6

    private func updateOrder(for group: ProxyGroupConfigurationSummary) {
        let baseMembers = group.name == "GLOBAL"
            ? group.members
            : (tunnel.proxySelections[group.name]?.members ?? group.members)
        orderedMembers = MenuProxyNodeOrder.sorted(members: baseMembers)
    }

    private func moveKeyboardSelection(step: Int, isSelectStrategy: Bool) {
        let candidates = isSelectStrategy
            ? filteredMembers.filter { !unsupported.contains($0) }
            : filteredMembers
        guard !candidates.isEmpty else {
            keyboardHighlightedMember = nil
            return
        }
        let anchor = keyboardHighlightedMember ?? selectedMember
        if let anchor, let index = candidates.firstIndex(of: anchor) {
            let next = (index + step + candidates.count) % candidates.count
            keyboardHighlightedMember = candidates[next]
        } else {
            keyboardHighlightedMember = step >= 0 ? candidates.first : candidates.last
        }
    }

    private func activateHighlightedMember(
        in group: ProxyGroupConfigurationSummary,
        currentSelected: String?,
        preferredMember: String?
    ) {
        guard group.strategy.lowercased() == "select" else { return }
        let target = keyboardHighlightedMember
            ?? filteredMembers.first { !unsupported.contains($0) }
        guard let target, !unsupported.contains(target) else { return }
        selectMember(target, in: group, currentSelected: currentSelected, preferredMember: preferredMember)
    }

    private func selectMember(
        _ member: String,
        in group: ProxyGroupConfigurationSummary,
        currentSelected: String?,
        preferredMember: String?
    ) {
        guard !selecting, !tunnel.proxySelectionRequests.contains(group.name) else { return }
        let selectionMode = tunnel.proxySelectionMode(for: group.name)
        let needsManualSwitch = group.name != "GLOBAL" && selectionMode == .fastest
        let needsFailoverPreferred = group.name != "GLOBAL" && selectionMode == .failover && member != preferredMember
        if member == currentSelected && !needsManualSwitch && !needsFailoverPreferred {
            onClose()
            return
        }
        selecting = true
        Task {
            defer { selecting = false }
            if group.name == "GLOBAL" {
                await tunnel.selectGlobalOutlet(member)
            } else {
                if needsManualSwitch {
                    await tunnel.setProxySelectionMode(.manual, for: group.name)
                }
                await tunnel.selectProxy(group: group.name, member: member)
            }
        }
    }
}

private enum MenuFailoverBadge {
    case preferred
    case backupInUse
}

private struct MenuNodeSelectorFooter: View {
    let group: ProxyGroupConfigurationSummary
    let selectionMode: ProxySelectionMode
    let message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            if group.strategy.lowercased() != "select" {
                Text(strategyNote)
                    .font(.caption2)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            } else if group.name != "GLOBAL", selectionMode == .fastest {
                Text(AppLocalization.string("Auto-fastest active · click any node to switch to manual"))
                    .font(.caption2)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            } else if group.name != "GLOBAL", selectionMode == .failover {
                Text(AppLocalization.string("Failover active · click any node to set preferred node"))
                    .font(.caption2)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let message {
                Text(verbatim: message)
                    .font(.caption2)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(2)
                    .accessibilityIdentifier("menu-node-message")
            }
        }
    }

    private var strategyNote: String {
        switch group.strategy.lowercased() {
        case "load-balance":
            AppLocalization.string("This group spreads connections across its nodes.")
        case "fallback":
            AppLocalization.string("This group uses the first node that responds, in list order.")
        case "smart":
            AppLocalization.string("This group chooses a node automatically based on latency and stability.")
        default:
            AppLocalization.string("This group is automatically managed by latency tests.")
        }
    }
}


/// The current version beside the menu's "···" button. When Sparkle has
/// found a newer release it becomes a tappable "New version" pill that stays
/// until the update is installed or skipped, so "Remind me later" does not
/// lose it.
private struct MenuUpdateStatus: View {
    @ObservedObject var updater: SparkleUpdaterController
    let isVisible: Bool
    @State private var isPulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shouldPulse: Bool {
        isVisible && !AetherVisual.isReduceMotionEffective(reduceMotion)
    }

    private func syncPulse() {
        if shouldPulse {
            isPulsing = true
        } else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isPulsing = false
            }
        }
    }

    var body: some View {
        Group {
            switch updater.availability {
            case let .available(version):
                Button {
                    updater.checkForUpdates()
                } label: {
                    HStack(spacing: AetherVisual.sCompact) {
                        Circle()
                            .fill(AetherVisual.dynamicThemeAccent)
                            .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                            .opacity(shouldPulse ? (isPulsing ? 0.5 : 1) : 1)
                            .animation(
                                shouldPulse
                                    ? AetherVisual.animation(AetherVisual.attentionPulse, reduceMotion: reduceMotion)
                                    : nil,
                                value: isPulsing
                            )
                            .accessibilityHidden(true)
                        Text(AppLocalization.format("New version %@", version))
                            .font(.callout.weight(.semibold))
                            .monospacedDigit()
                        Spacer(minLength: AetherVisual.s2)
                        Image(systemName: "arrow.down.circle.fill")
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(AetherReadableTint(color: AetherVisual.dynamicThemeAccent))
                    .padding(.horizontal, AetherVisual.s3)
                    .padding(.vertical, AetherVisual.s2)
                    .background(AetherVisual.tintFill(AetherVisual.dynamicThemeAccent), in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(AetherVisual.tintBorder(AetherVisual.dynamicThemeAccent), lineWidth: 1)
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(AppLocalization.string("View and install the update"))
                .accessibilityIdentifier("menu-update-available")
                .onAppear {
                    syncPulse()
                }
                .onChange(of: reduceMotion) { _, _ in
                    syncPulse()
                }
                .onChange(of: isVisible) { _, _ in
                    syncPulse()
                }
                .onDisappear {
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isPulsing = false
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            case .checking, .unknown, .upToDate:
                // The version is in the overflow menu; nothing to say here.
                EmptyView()
            }
        }
        .animation(AetherVisual.animation(AetherVisual.gentleSpring), value: updater.availability)
    }
}

/// The selected exit in the menu bar. When the selection is itself a group
/// (for example "Auto"), the node that group is really using leads and the
/// group follows as context, matching the Overview hero.
private struct MenuSelectedNodeTitle: View {
    let member: String?
    let leaf: String?
    var fallbackTitle: String? = nil

    var body: some View {
        let shown = leaf ?? member
        if let shown {
            AetherRegionCode(name: shown)
        }
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.sCompact) {
            Text(verbatim: shown ?? fallbackTitle ?? AppLocalization.string("Select Node"))
                .font(.body.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)
            if leaf != nil, let member {
                Text(verbatim: "· \(member)")
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
            } else if shown == nil, fallbackTitle != nil {
                Text(AppLocalization.string("Spreads traffic across nodes"))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentTransition(.opacity)
    }
}

/// One node in the menu bar list, styled like a Control Center menu row:
/// no fill at rest, a highlight under the pointer, and a check for the
/// current choice.
private struct MenuNodeRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let height: CGFloat = 32

    let groupName: String
    let member: String
    var subgroupLeaf: String? = nil
    var protocolName: String? = nil
    var transportName: String? = nil
    let isSelected: Bool
    var isDelegatedLeaf: Bool = false
    var failoverBadge: MenuFailoverBadge? = nil
    var isInteractive: Bool = true
    let isHovered: Bool
    let isUnsupported: Bool
    let latencyStore: ProxyLatencyStore
    let tunnel: TunnelManager
    let onHoverChange: (Bool) -> Void
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let helpTitle = subgroupLeaf.map { "\(member) → \($0)" } ?? member
        Group {
            if isInteractive {
                Button(action: action) {
                    rowContent
                }
                .buttonStyle(.aetherPressable)
            } else {
                rowContent
            }
        }
        .opacity(isEnabled ? (isUnsupported ? 0.45 : 1) : 0.45)
        .onHover(perform: onHoverChange)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isHovered)
        .help(Text(verbatim: helpTitle))
        .accessibilityIdentifier("menu-node-\(member)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var rowContent: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        let rowFill: Color = if isSelected {
            AetherVisual.selectionFill
        } else if isHovered && isInteractive && isEnabled && !isUnsupported {
            AetherVisual.hoverFill
        } else {
            Color.clear
        }
        return HStack(spacing: AetherVisual.s2) {
            leadingIndicator
                .frame(width: AetherVisual.s3)
                .accessibilityHidden(true)
            AetherRegionCode(name: subgroupLeaf ?? member)
            HStack(alignment: .firstTextBaseline, spacing: AetherVisual.sCompact) {
                Text(verbatim: member)
                    .font(.callout.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .layoutPriority(1)
                if let subgroupLeaf {
                    Text(verbatim: "→ \(subgroupLeaf)")
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let failoverBadge {
                Text(
                    failoverBadge == .preferred
                        ? AppLocalization.string("Preferred")
                        : AppLocalization.string("Backup in use")
                )
                .font(.caption2.weight(.semibold))
                .foregroundStyle(
                    failoverBadge == .preferred
                        ? AnyShapeStyle(AetherVisual.secondaryText)
                        : AnyShapeStyle(AetherReadableTint(color: .orange))
                )
                .padding(.horizontal, AetherVisual.s1)
                .padding(.vertical, AetherVisual.sMicro)
                .background(
                    failoverBadge == .preferred
                        ? AetherVisual.instrumentChipTrack
                        : AetherVisual.tintFill(.orange),
                    in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                )
                .fixedSize()
            }
            if let protocolName {
                AetherProtocolBadge(type: protocolName, transport: transportName)
            }
            MenuNodeRowLatencyLeaf(
                groupName: groupName,
                member: member,
                isUnsupported: isUnsupported,
                latencyStore: latencyStore,
                tunnel: tunnel
            )
        }
        .padding(.horizontal, AetherVisual.s2)
        .frame(height: Self.height)
        .background(rowFill, in: shape)
        .overlay {
            if isSelected {
                shape.strokeBorder(AetherVisual.instrumentChipSelectedStroke, lineWidth: 0.5)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var leadingIndicator: some View {
        if isSelected {
            Circle()
                .fill(AetherVisual.liquidConnectedGreen)
                .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
        } else if isDelegatedLeaf {
            Circle()
                .fill(AetherVisual.secondaryText)
                .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
        }
    }
}

private struct MenuExitRowLatencyLeaf: View {
    let groupName: String
    let member: String
    @ObservedObject var latencyStore: ProxyLatencyStore
    let tunnel: TunnelManager

    var body: some View {
        let _ = latencyStore.proxyLatencies[groupName]
        let _ = latencyStore.proxyLatencyRequests.contains(groupName)
        let _ = latencyStore.memberLatencyRequests
        let resolvedLatency = tunnel.resolvedOutletLatencyStatus(
            groupName: groupName,
            selectedMember: member
        )
        MenuNodeLatency(
            status: resolvedLatency.status,
            confidence: resolvedLatency.confidence
        )
    }
}

private struct MenuNodeRowLatencyLeaf: View {
    let groupName: String
    let member: String
    let isUnsupported: Bool
    @ObservedObject var latencyStore: ProxyLatencyStore
    let tunnel: TunnelManager

    var body: some View {
        let _ = latencyStore.proxyLatencies[groupName]
        let _ = latencyStore.proxyLatencyRequests.contains(groupName)
        let _ = latencyStore.memberLatencyRequests
        let resolved: (status: ProxyLatencyStatus, confidence: ProxyLatencyConfidence) = isUnsupported
            ? (.timedOut, tunnel.latencyConfidence(group: groupName, member: member))
            : tunnel.resolvedOutletLatencyStatus(groupName: groupName, selectedMember: member)
        MenuNodeLatency(
            status: resolved.status,
            confidence: resolved.confidence
        )
    }
}

private struct MenuGroupSpeedTestButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let groupName: String
    @ObservedObject var latencyStore: ProxyLatencyStore
    let fillsWidth: Bool
    var isDisabled: Bool = false
    var surfaceFill: Color? = nil
    var surfaceStyle: AetherDynamicSurfaceStyle? = nil
    let accessibilityIdentifier: String
    let action: () -> Void
    var onCancel: (() -> Void)? = nil

    @State private var didComplete = false
    @State private var completeTask: Task<Void, Never>?

    var body: some View {
        let isTesting = latencyStore.proxyLatencyRequests.contains(groupName)
        let canCancel = isTesting && onCancel != nil
        let shouldReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        Button {
            if canCancel {
                onCancel?()
            } else {
                didComplete = false
                action()
            }
        } label: {
            HStack(spacing: AetherVisual.s1) {
                if isTesting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: didComplete ? "checkmark" : "bolt.fill")
                        .foregroundStyle(didComplete ? AnyShapeStyle(AetherVisual.actionConfirmText) : AnyShapeStyle(Color.primary))
                }
                Text(
                    canCancel
                        ? AppLocalization.string("Cancel")
                        : (isTesting ? AppLocalization.string("Testing") : AppLocalization.string("Test all"))
                )
                .foregroundStyle(didComplete && !isTesting ? AnyShapeStyle(AetherVisual.actionConfirmText) : AnyShapeStyle(Color.primary))
                .lineLimit(1)
            }
            .frame(maxWidth: fillsWidth ? .infinity : nil)
        }
        .scaleEffect(didComplete && !shouldReduceMotion ? 1.03 : 1.0)
        .animation(AetherVisual.animation(AetherVisual.confirmPulseSpring, reduceMotion: reduceMotion), value: didComplete)
        .onChange(of: isTesting) { wasTesting, nowTesting in
            guard wasTesting && !nowTesting else { return }
            didComplete = true
            completeTask?.cancel()
            completeTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.4))
                guard !Task.isCancelled else { return }
                didComplete = false
            }
        }
        .onDisappear {
            completeTask?.cancel()
            completeTask = nil
        }
        .buttonStyle(
            surfaceStyle.map { .aetherGlassCapsule(surfaceStyle: $0) }
                ?? .aetherGlassCapsule(surfaceFill: surfaceFill)
        )
        .disabled((isTesting && !canCancel) || (!isTesting && isDisabled))
        .help(
            canCancel
                ? AppLocalization.string("Cancel latency test")
                : (isTesting ? AppLocalization.string("Testing") : AppLocalization.string("Test all"))
        )
        .accessibilityLabel(
            canCancel
                ? AppLocalization.string("Cancel latency test")
                : (isTesting ? AppLocalization.string("Testing") : AppLocalization.string("Test all"))
        )
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

private struct MenuInlineActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    let isDestructive: Bool
    var isConfirmed: Bool = false
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = isEnabled && configuration.isPressed
        let fill: Color = {
            if isConfirmed {
                return AetherVisual.actionConfirmFill
            }
            guard isEnabled else { return .clear }
            if isHovered || isPressed {
                return isDestructive ? AetherVisual.tintWash(.red) : AetherVisual.interactiveRowHoverFill
            }
            return isDestructive ? AetherVisual.tintFill(.red).opacity(0.65) : AetherVisual.subtleFill
        }()
        let stroke: Color = {
            if isConfirmed {
                return AetherVisual.actionConfirmStroke
            }
            if isEnabled && (isHovered || isPressed) {
                return isDestructive ? AetherVisual.tintBorder(.red) : AetherVisual.interactiveRowHoverStroke
            }
            return .clear
        }()
        let foreground: AnyShapeStyle = {
            if isConfirmed {
                return AnyShapeStyle(AetherVisual.actionConfirmText)
            }
            if isDestructive {
                return AnyShapeStyle(AetherReadableTint(color: .red))
            }
            if isHovered || isPressed {
                return AnyShapeStyle(Color.primary)
            }
            return AnyShapeStyle(AetherVisual.secondaryText)
        }()

        let shape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        configuration.label
            .foregroundStyle(foreground)
            .padding(.horizontal, AetherVisual.s2)
            .frame(minHeight: AetherVisual.controlHeightInline + AetherVisual.sMicro)
            .background(fill, in: shape)
            .overlay {
                shape.strokeBorder(stroke, lineWidth: 0.5)
            }
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .opacity(isEnabled ? (isPressed ? AetherVisual.glassPressedOpacity : 1) : AetherVisual.disabledControlOpacity)
    }
}

private struct MenuPopoverCardModifier: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(AetherVisual.dynamicPopoverCardFill, in: shape)
            .overlay {
                shape.strokeBorder(
                    AetherVisual.panelStroke,
                    lineWidth: contrast == .increased ? 1 : 0.5
                )
            }
    }
}

private extension View {
    /// Translucent card surface inside the menu bar popover and detached
    /// floating panel so behind-window vibrancy flows smoothly across groups
    /// without stacking nested heavy blurs.
    func menuPopoverCard(cornerRadius: CGFloat) -> some View {
        modifier(MenuPopoverCardModifier(cornerRadius: cornerRadius))
    }
}

private enum MenuLiveTrafficMetricKind {
    case download
    case upload
    case connections
    case coreMemory
    case appMemory
}

private struct MenuLiveTrafficMetric: View {
    let title: String.LocalizationValue
    /// The graph's colour for this series, as in Overview's legend.
    let dot: Color?
    let metric: MenuLiveTrafficMetricKind
    let telemetry: NetworkTelemetryViewModel
    var isLive: Bool = true
    var isHero: Bool = false
    var trailingAligned: Bool = false
    var isInlineCompact: Bool = false

    var body: some View {
        Group {
            if isInlineCompact {
                HStack(spacing: AetherVisual.s1) {
                    Text(AppLocalization.string(title))
                        .font(.caption2)
                        .foregroundStyle(AetherVisual.secondaryText)
                    if isLive {
                        MenuLiveTrafficValue(metric: metric, telemetry: telemetry)
                    } else {
                        MenuStaticTrafficValue(metric: metric, snapshot: telemetry.snapshot)
                    }
                }
            } else {
                VStack(alignment: trailingAligned ? .trailing : .leading, spacing: AetherVisual.sMicro) {
                    HStack(spacing: AetherVisual.sCompact) {
                        if let dot {
                            Circle().fill(dot).frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                        }
                        Text(AppLocalization.string(title))
                    }
                    .font(.caption2)
                    .foregroundStyle(AetherVisual.secondaryText)
                    if isLive {
                        MenuLiveTrafficValue(metric: metric, telemetry: telemetry, isHero: isHero)
                    } else {
                        MenuStaticTrafficValue(metric: metric, snapshot: telemetry.snapshot, isHero: isHero)
                    }
                }
                .frame(maxWidth: .infinity, alignment: trailingAligned ? .trailing : .leading)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MenuLiveTrafficValue: View {
    let metric: MenuLiveTrafficMetricKind
    @ObservedObject var telemetry: NetworkTelemetryViewModel
    var isHero: Bool = false

    var body: some View {
        Text(value)
            .font(isHero ? .title3.monospacedDigit().weight(.bold) : .caption.monospacedDigit().weight(.semibold))
            .tracking(isHero ? -0.4 : 0)
            .lineLimit(1)
            .aetherLiveValue()
    }

    private var value: String {
        switch metric {
        case .download:
            return formattedRate(telemetry.snapshot.downloadBytesPerSecond)
        case .upload:
            return formattedRate(telemetry.snapshot.uploadBytesPerSecond)
        case .connections:
            return String(telemetry.snapshot.totalActiveConnections)
        case .coreMemory:
            let bytes = telemetry.snapshot.memoryBytes
            return bytes > 0 ? formattedBytes(bytes) : "—"
        case .appMemory:
            let bytes = telemetry.appMemoryBytes
            return bytes > 0 ? formattedBytes(bytes) : "—"
        }
    }
}

/// Overview's live traffic graph at panel size: the same 30-second window
/// trailing the clock by one sampling period, samples placed by time, and
/// download and upload on one shared scale. Without the shared scale a small
/// upload filled its own sparkline and looked like a spike. It animates only
/// while the panel is open; closed, it rests on the last 30 seconds.
private struct MenuTrafficGraph: View {
    let model: NetworkTelemetryViewModel
    let isLive: Bool

    var body: some View {
        Group {
            if isLive {
                MenuLiveTrafficGraph(model: model, isLive: isLive)
            } else {
                MenuPausedTrafficGraph(history: model.history)
            }
        }
        .accessibilityIdentifier("menu-traffic-graph")
    }
}

private struct MenuLiveTrafficGraph: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Like Overview's graph, the waveform is its own observing leaf, and only
    /// mounts while `isMenuVisible` is true so a closed popover never wakes on ticks.
    @ObservedObject var model: NetworkTelemetryViewModel
    let isLive: Bool

    private static let frameInterval: TimeInterval = 1.0 / 12
    private static let entryLag = TimeInterval(
        TunnelStartupTimingPolicy.activeTelemetryPollingIntervalSeconds
    )

    var body: some View {
        let effectiveReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        let lastSample = model.history.samples.last?.date
        let scaleSamples = model.history.visible(at: windowEnd(at: .now))
        VStack(alignment: .trailing, spacing: AetherVisual.sMicro) {
            Text(MenuPausedTrafficGraph.peakRate(scaleSamples).map {
                AppLocalization.format("Peak %@", $0)
            } ?? " ")
            .font(.caption2.monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)
            .aetherLiveValue()

            TimelineView(
                .animation(
                    minimumInterval: Self.frameInterval,
                    paused: effectiveReduceMotion || !isLive || !model.history.hasActiveTraffic
                )
            ) { context in
                let now = windowEnd(at: context.date, lastSample: lastSample)
                let samples = model.history.visible(at: now)
                MenuTrafficAreaSparkline(
                    downloadSamples: samples.map(\.download),
                    uploadSamples: samples.map(\.upload),
                    samplePositions: samples.map { TrafficHistory.position(of: $0, at: now) }
                )
            }
        }
    }

    private func windowEnd(at date: Date, lastSample _: Date? = nil) -> Date {
        date.addingTimeInterval(-Self.entryLag)
    }
}

private struct MenuPausedTrafficGraph: View {
    let history: TrafficHistory

    var body: some View {
        let anchor = history.samples.last?.date ?? .now
        let samples = history.visible(at: anchor)
        VStack(alignment: .trailing, spacing: AetherVisual.sMicro) {
            Text(Self.peakRate(samples).map {
                AppLocalization.format("Peak %@", $0)
            } ?? " ")
            .font(.caption2.monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)
            .aetherLiveValue()

            MenuTrafficAreaSparkline(
                downloadSamples: samples.map(\.download),
                uploadSamples: samples.map(\.upload),
                samplePositions: samples.map { TrafficHistory.position(of: $0, at: anchor) }
            )
        }
    }

    static func peakRate(_ samples: [TrafficHistory.Sample]) -> String? {
        let peak = samples.map { max($0.download, $0.upload) }.max() ?? 0
        guard samples.count > 1, peak >= 1 else { return nil }
        return formattedRate(UInt64(peak))
    }
}

/// Compact menu bar traffic sparkline rendered with pure SwiftUI `Path`/`Shape`
/// fills and design-token RX/TX vertical area gradients (`trafficDownloadAreaGradient`,
/// `trafficUploadAreaGradient`) so it never allocates a Metal `Canvas` backing texture.
private struct MenuTrafficAreaSparkline: View {
    let downloadSamples: [Double]
    let uploadSamples: [Double]
    let samplePositions: [Double]

    private static let sparklineHeight: CGFloat = AetherVisual.menuCompactTrafficChartHeight

    private struct GridShape: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            guard rect.width > 0, rect.height > 0 else { return path }
            for y in [CGFloat(2), rect.height * 0.5] {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: rect.width, y: y))
            }
            return path
        }
    }

    private struct BaselineShape: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            guard rect.width > 0, rect.height > 0 else { return path }
            path.move(to: CGPoint(x: 0, y: rect.height - 0.5))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height - 0.5))
            return path
        }
    }

    private struct SparklineSeriesShape: Shape {
        let samples: [Double]
        let samplePositions: [Double]
        let maxVal: Double
        let closedArea: Bool

        func path(in rect: CGRect) -> Path {
            guard samples.count > 1, rect.width > 0, rect.height > 0 else {
                return Path()
            }
            let points = MenuTrafficAreaSparkline.waveformPoints(
                samples: samples,
                samplePositions: samplePositions,
                width: rect.width,
                height: rect.height,
                maxVal: maxVal
            )
            return closedArea
                ? MenuTrafficAreaSparkline.closedAreaPath(points: points, height: rect.height)
                : MenuTrafficAreaSparkline.linePath(points: points)
        }
    }

    private struct SparklineTipShape: Shape {
        let samples: [Double]
        let samplePositions: [Double]
        let maxVal: Double

        func path(in rect: CGRect) -> Path {
            guard samples.count > 1, rect.width > 0, rect.height > 0 else {
                return Path()
            }
            let points = MenuTrafficAreaSparkline.waveformPoints(
                samples: samples,
                samplePositions: samplePositions,
                width: rect.width,
                height: rect.height,
                maxVal: maxVal
            )
            guard let tip = points.last else { return Path() }
            let diameter: CGFloat = 4.5
            let tipRect = CGRect(
                x: tip.x - diameter * 0.5,
                y: tip.y - diameter * 0.5,
                width: diameter,
                height: diameter
            )
            return Path(ellipseIn: tipRect)
        }
    }

    var body: some View {
        let maxVal = max(downloadSamples.max() ?? 0, uploadSamples.max() ?? 0, 1024)
        ZStack {
            GridShape()
                .stroke(AetherVisual.trafficGridLine, style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
            BaselineShape()
                .stroke(AetherVisual.cardStroke, lineWidth: 0.5)

            ZStack {
                if downloadSamples.count > 1 {
                    SparklineSeriesShape(
                        samples: downloadSamples,
                        samplePositions: samplePositions,
                        maxVal: maxVal,
                        closedArea: true
                    )
                    .fill(AetherVisual.trafficDownloadAreaGradient)

                    SparklineSeriesShape(
                        samples: downloadSamples,
                        samplePositions: samplePositions,
                        maxVal: maxVal,
                        closedArea: false
                    )
                    .stroke(
                        AetherVisual.trafficDownloadGlowStroke,
                        style: StrokeStyle(lineWidth: 4.0, lineCap: .round, lineJoin: .round)
                    )

                    SparklineSeriesShape(
                        samples: downloadSamples,
                        samplePositions: samplePositions,
                        maxVal: maxVal,
                        closedArea: false
                    )
                    .stroke(
                        AetherVisual.trafficDownloadStrokeGradient,
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                    )
                }

                if uploadSamples.count > 1 {
                    SparklineSeriesShape(
                        samples: uploadSamples,
                        samplePositions: samplePositions,
                        maxVal: maxVal,
                        closedArea: true
                    )
                    .fill(AetherVisual.trafficUploadAreaGradient)

                    SparklineSeriesShape(
                        samples: uploadSamples,
                        samplePositions: samplePositions,
                        maxVal: maxVal,
                        closedArea: false
                    )
                    .stroke(
                        AetherVisual.trafficUploadGlowStroke,
                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
                    )

                    SparklineSeriesShape(
                        samples: uploadSamples,
                        samplePositions: samplePositions,
                        maxVal: maxVal,
                        closedArea: false
                    )
                    .stroke(
                        AetherVisual.trafficUploadStrokeGradient,
                        style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round)
                    )
                }
            }
            .mask(AetherVisual.trafficEdgeFadeMask)

            if downloadSamples.count > 1 {
                SparklineTipShape(
                    samples: downloadSamples,
                    samplePositions: samplePositions,
                    maxVal: maxVal
                )
                .fill(AetherVisual.trafficDownloadTipColor)
            }

            if uploadSamples.count > 1 {
                SparklineTipShape(
                    samples: uploadSamples,
                    samplePositions: samplePositions,
                    maxVal: maxVal
                )
                .fill(AetherVisual.trafficUploadTipColor)
            }
        }
        .frame(height: Self.sparklineHeight)
        .accessibilityHidden(true)
    }

    nonisolated static func waveformPoints(
        samples: [Double],
        samplePositions: [Double],
        width: CGFloat,
        height: CGFloat,
        maxVal: Double
    ) -> [CGPoint] {
        guard !samples.isEmpty else { return [] }
        let count = samples.count
        let plotWidth = max(1, width - AetherVisual.trafficRightInset)
        var rawPoints: [CGPoint] = []
        rawPoints.reserveCapacity(count)
        let hasPositions = samplePositions.count == count
        let step = count > 1 ? plotWidth / CGFloat(count - 1) : plotWidth
        var needsSort = false
        var lastX: CGFloat = -1

        for (index, value) in samples.enumerated() {
            let y = height - CGFloat(min(value / maxVal, 1.0)) * (height - 6) - 3
            let rawX = hasPositions ? CGFloat(samplePositions[index]) * plotWidth : CGFloat(index) * step
            let x = max(0, min(plotWidth, rawX))
            if x < lastX { needsSort = true }
            lastX = x
            rawPoints.append(CGPoint(x: x, y: y))
        }

        if needsSort {
            rawPoints.sort { $0.x < $1.x }
        }
        var result: [CGPoint] = []
        result.reserveCapacity(rawPoints.count + 2)
        for point in rawPoints {
            if result.isEmpty {
                if point.x > 0 {
                    result.append(CGPoint(x: 0, y: point.y))
                }
                result.append(point)
            } else if let last = result.last, point.x - last.x < 1.0 {
                if result.count == 1 && point.x > 0 {
                    result[0] = CGPoint(x: point.x, y: min(last.y, point.y))
                } else {
                    result[result.count - 1] = CGPoint(x: point.x, y: min(last.y, point.y))
                }
            } else {
                result.append(point)
            }
        }
        return result
    }

    nonisolated private static func appendMonotonicCurves(to path: inout Path, points: [CGPoint]) {
        guard points.count > 1 else { return }
        for index in 0..<(points.count - 1) {
            let p1 = points[index]
            let p2 = points[index + 1]
            let dx = p2.x - p1.x
            guard dx > 0.001 else {
                path.addLine(to: p2)
                continue
            }
            let slope = (p2.y - p1.y) / dx
            let prevSlope: CGFloat
            if index > 0 {
                let p0 = points[index - 1]
                prevSlope = (p1.y - p0.y) / max(0.001, p1.x - p0.x)
            } else {
                prevSlope = slope
            }
            let nextSlope: CGFloat
            if index + 2 < points.count {
                let p3 = points[index + 2]
                nextSlope = (p3.y - p2.y) / max(0.001, p3.x - p2.x)
            } else {
                nextSlope = 0
            }
            let m1: CGFloat
            if prevSlope * slope <= 0 {
                m1 = 0
            } else {
                let avg = (prevSlope + slope) * 0.5
                let sign: CGFloat = avg >= 0 ? 1 : -1
                m1 = sign * min(abs(avg), 2 * min(abs(prevSlope), abs(slope)))
            }
            let m2: CGFloat
            if slope * nextSlope <= 0 {
                m2 = 0
            } else {
                let avg = (slope + nextSlope) * 0.5
                let sign: CGFloat = avg >= 0 ? 1 : -1
                m2 = sign * min(abs(avg), 2 * min(abs(slope), abs(nextSlope)))
            }
            let cp1 = CGPoint(x: p1.x + dx / 3.0, y: p1.y + m1 * (dx / 3.0))
            let cp2 = CGPoint(x: p2.x - dx / 3.0, y: p2.y - m2 * (dx / 3.0))
            path.addCurve(to: p2, control1: cp1, control2: cp2)
        }
    }

    nonisolated static func closedAreaPath(points: [CGPoint], height: CGFloat) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }
        path.move(to: CGPoint(x: points[0].x, y: height))
        path.addLine(to: points[0])
        appendMonotonicCurves(to: &path, points: points)
        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: height))
        path.closeSubpath()
        return path
    }

    nonisolated static func linePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }
        path.move(to: points[0])
        appendMonotonicCurves(to: &path, points: points)
        return path
    }
}

private struct MenuStaticTrafficValue: View {
    let metric: MenuLiveTrafficMetricKind
    let snapshot: NetworkTelemetrySnapshot
    var appMemoryBytes: UInt64 = 0
    var isHero: Bool = false

    var body: some View {
        Text(value)
            .font(isHero ? .title3.monospacedDigit().weight(.bold) : .caption.monospacedDigit().weight(.semibold))
            .tracking(isHero ? -0.4 : 0)
            .lineLimit(1)
    }

    private var value: String {
        switch metric {
        case .download:
            return formattedRate(snapshot.downloadBytesPerSecond)
        case .upload:
            return formattedRate(snapshot.uploadBytesPerSecond)
        case .connections:
            return String(snapshot.totalActiveConnections)
        case .coreMemory:
            let bytes = snapshot.memoryBytes
            return bytes > 0 ? formattedBytes(bytes) : "—"
        case .appMemory:
            return appMemoryBytes > 0 ? formattedBytes(appMemoryBytes) : "—"
        }
    }
}

private struct MenuMemoryFooter: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    let telemetry: NetworkTelemetryViewModel
    var isLive: Bool = true

    var body: some View {
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            MenuMemoryProportionBar(model: telemetry, isLive: isLive)
            HStack(spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s1) {
                    Circle()
                        .fill(palette.memoryCore)
                        .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    Text(AppLocalization.string("Core memory"))
                        .layoutPriority(1)
                    if isLive {
                        MenuLiveTrafficValue(metric: .coreMemory, telemetry: telemetry)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: true, vertical: false)
                    } else {
                        MenuStaticTrafficValue(metric: .coreMemory, snapshot: telemetry.snapshot)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Spacer(minLength: AetherVisual.s2)
                HStack(spacing: AetherVisual.s1) {
                    Circle()
                        .fill(palette.memoryApp)
                        .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    Text(AppLocalization.string("App memory"))
                        .layoutPriority(1)
                    if isLive {
                        MenuLiveTrafficValue(metric: .appMemory, telemetry: telemetry)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: true, vertical: false)
                    } else {
                        MenuStaticTrafficValue(
                            metric: .appMemory,
                            snapshot: telemetry.snapshot,
                            appMemoryBytes: telemetry.appMemoryBytes
                        )
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("menu-memory-summary")
    }
}

private struct MenuMemoryProportionBar: View {
    let model: NetworkTelemetryViewModel
    let isLive: Bool

    var body: some View {
        if isLive {
            MenuLiveMemoryProportionBar(model: model)
        } else {
            MenuMemoryProportionCanvas(
                coreBytes: model.snapshot.memoryBytes,
                appBytes: model.appMemoryBytes
            )
        }
    }
}

private struct MenuLiveMemoryProportionBar: View {
    @ObservedObject var model: NetworkTelemetryViewModel

    var body: some View {
        MenuMemoryProportionCanvas(
            coreBytes: model.snapshot.memoryBytes,
            appBytes: model.appMemoryBytes
        )
    }
}

private struct MenuMemoryProportionCanvas: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    let coreBytes: UInt64
    let appBytes: UInt64

    var body: some View {
        let total = coreBytes + appBytes
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        let coreShare: CGFloat = total > 0 ? CGFloat(Double(coreBytes) / Double(total)) : 0
        let appShare: CGFloat = total > 0 ? CGFloat(Double(appBytes) / Double(total)) : 0

        GeometryReader { proxy in
            let width = proxy.size.width
            let hasCore = coreBytes > 0
            let hasApp = appBytes > 0
            let gap: CGFloat = (hasCore && hasApp) ? AetherVisual.sMicro : 0
            let usableWidth = max(0, width - gap)
            let rawCoreWidth = hasCore ? max(AetherVisual.s1, usableWidth * coreShare) : 0
            let coreWidth = min(usableWidth, rawCoreWidth)
            let rawAppWidth = hasApp ? max(AetherVisual.s1, usableWidth * appShare) : 0
            let appWidth = min(max(0, usableWidth - coreWidth), rawAppWidth)

            if total > 0 {
                HStack(spacing: gap) {
                    if coreWidth > 0 {
                        Capsule()
                            .fill(palette.memoryCore)
                            .frame(width: coreWidth)
                    }
                    if appWidth > 0 {
                        Capsule()
                            .fill(palette.memoryApp)
                            .frame(width: appWidth)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .frame(height: AetherVisual.s1)
        .background(AetherVisual.instrumentInkDim, in: Capsule())
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}


/// Four panes, like System Settings. Earlier builds had nine; several held
/// one or two controls, and three of them described the app itself.
private enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case network
    case privacy
    case about

    var id: Self { self }

    /// Old pane names still arrive from in-app links ("Diagnose", "Manage
    /// bypass rules") and review launch arguments; each maps to the pane
    /// that now contains it.
    static func resolve(_ raw: String) -> SettingsTab? {
        switch raw {
        case "general", "automation": .general
        case "network", "bypass", "advanced": .network
        case "privacy", "diagnostics": .privacy
        case "about", "account", "licenses": .about
        default: nil
        }
    }

    var titleString: String {
        switch self {
        case .general: AppLocalization.string("General")
        case .network: AppLocalization.string("Network")
        case .privacy: AppLocalization.string("Privacy & Diagnostics")
        case .about: AppLocalization.string("About")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .network: "network"
        case .privacy: "hand.raised"
        case .about: "info.circle"
        }
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @EnvironmentObject private var automation: AppAutomationController
    @EnvironmentObject private var distribution:
        IndependentDistributionController
    @EnvironmentObject private var language: AppLanguageController
    @EnvironmentObject private var appearance: AppAppearanceController
    @EnvironmentObject private var dockVisibility: AppDockVisibilityController
    @EnvironmentObject private var menuBarTrafficController: MenuBarTrafficController
    @EnvironmentObject private var startup: AppStartupController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var localProxyCopyMessage: String?
    @State private var localProxyCopyResetTask: Task<Void, Never>?
    @State private var localProxyValidationError: String?
    @State private var pendingAllowLANValue: Bool?
    @State private var selectedShellDialect: TerminalShellDialect = .zshBash
    @State private var selectedTab: SettingsTab?
    @State private var hoveredTab: SettingsTab?
    @StateObject private var diagnosticsModalState = SupportDiagnosticsPresentationState()
    @State private var isEngineSetupPresented = false
    @State private var isConfirmingTokenRegeneration = false
    @State private var tokenRotatedFeedback = false
    @State private var tokenRotatedResetTask: Task<Void, Never>?

    init() {
        let pendingTab = AppWindowManager.shared.consumePendingSettingsTab()
            .flatMap(SettingsTab.resolve)
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        let requestedTab = ProcessInfo.processInfo.environment[
            "AETHERROUTE_UI_REVIEW_SETTINGS_TAB"
        ].flatMap(SettingsTab.resolve)
        _selectedTab = State(initialValue: requestedTab ?? pendingTab ?? .general)
#else
        _selectedTab = State(initialValue: pendingTab ?? .general)
#endif
    }

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(selection: $selectedTab) {
                // Same row style as the main window's sidebar: a monochrome
                // symbol, body text, and the system's own selection highlight.
                ForEach(SettingsTab.allCases) { tab in
                    Button {
                        selectedTab = tab
                    } label: {
                        HStack(spacing: AetherVisual.sRow) {
                            AetherSidebarSymbol(symbol: tab.symbol, isSelected: selectedTab == tab)
                            Text(tab.titleString)
                                .font(.body.weight(selectedTab == tab ? .semibold : .medium))
                                .accessibilityIdentifier("settings-tab-\(tab.rawValue)")
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, AetherVisual.sMicro)
                        .padding(.horizontal, AetherVisual.s1)
                        .aetherHoverHighlight(isHovered: hoveredTab == tab && selectedTab != tab)
                        .contentShape(Rectangle())
                    }
                    // A plain button keeps keyboard focus off the list, so the
                    // selection stays the quiet gray the main window uses.
                    .buttonStyle(.plain)
                    .onHover { isHovered in
                        hoveredTab = isHovered ? tab : (hoveredTab == tab ? nil : hoveredTab)
                    }
                    .accessibilityElement(children: .contain)
                    .tag(Optional(tab))
                    // The identifier lives on the title text only: on both
                    // the row and its text, UI automation found two matches
                    // and could not click either.
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            // Rows are buttons; the list never takes focus, so its selection
            // is never drawn in the emphasized accent color.
            .focusable(false)
            .accessibilityElement(children: .contain)
            // Wide enough for "Privacy & Diagnostics" in English.
            .navigationSplitViewColumnWidth(min: 220, ideal: 232, max: 260)
            .accessibilityLabel(AppLocalization.string("Settings navigation"))
            .accessibilityIdentifier("aetherroute-settings-navigation")
        } detail: {
            // No label or identifier of its own: each pane is one scroll view,
            // and wrapper modifiers replaced the pane's identifier.
            ZStack {
                AetherWindowFrostedBackdropView()
                    .ignoresSafeArea()
                selectedSettings
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .task(id: selectedTab) {
                    await Task.yield()
                    guard let selectedTab else { return }
                    UIResponsivenessProbe.rendered(
                        "settings.\(selectedTab.rawValue)"
                    )
                }
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .sidebarToggle)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppLocalization.string("AetherRoute settings"))
        .accessibilityIdentifier("aetherroute-settings-root")
        .frame(minWidth: AetherVisual.windowMinWidth, idealWidth: AetherVisual.windowWidth, minHeight: AetherVisual.windowMinHeight, idealHeight: 640)
        .onReceive(NotificationCenter.default.publisher(for: AppWindowManager.settingsNavigationNotification)) { notification in
            let raw = (notification.object as? String)
                ?? AppWindowManager.shared.consumePendingSettingsTab()
            if let raw, let tab = SettingsTab.resolve(raw) {
                _ = AppWindowManager.shared.consumePendingSettingsTab()
                selectedTab = tab
            }
        }
        .onAppear {
            if let pending = AppWindowManager.shared.consumePendingSettingsTab(),
               let tab = SettingsTab.resolve(pending) {
                selectedTab = tab
            }
        }
        .onDisappear {
            localProxyCopyResetTask?.cancel()
            localProxyCopyResetTask = nil
            tokenRotatedResetTask?.cancel()
            tokenRotatedResetTask = nil
        }
        .onChange(of: selectedTab) { _, tab in
            guard let tab else { return }
            UIResponsivenessProbe.begin("settings.\(tab.rawValue)")
        }
        .id(language.preference)
        .background(alignment: .topLeading) {
            InitialFocusAnchor()
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .topLeading) {
            // The title names the open pane, as System Settings does.
            WindowChromeSynchronizer(
                title: (selectedTab ?? .general).titleString,
                showsTitle: false
            )
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
        .preferredColorScheme(uiReviewColorScheme ?? appearance.preference.colorScheme)
    }

    @ViewBuilder
    private var selectedSettings: some View {
        switch selectedTab ?? .general {
        case .general:
            generalSettings
        case .network:
            networkSettings
        case .privacy:
            // Same grouped form as General and Network: privacy, live
            // diagnostics and the support report are sections, not cards.
            Form {
                PrivacyDisclosureView(isOnboarding: false, isEmbedded: true)
                SupportDiagnosticsView(
                    externalModalState: diagnosticsModalState,
                    isEmbedded: true
                )
            }
            .aetherSettingsForm(title: SettingsTab.privacy.titleString)
            .environmentObject(tunnel)
            .modifier(
                DiagnosticReportExporter(
                    state: diagnosticsModalState,
                    defaultFilename: SupportDiagnosticsView.defaultReportFilename
                )
            )
            .sheet(
                item: Binding(
                    get: { diagnosticsModalState.activeSheet },
                    set: { diagnosticsModalState.activeSheet = $0 }
                )
            ) { sheet in
                switch sheet {
                case .inventory:
                    ProxyInventorySheet()
                        .environmentObject(tunnel)
                case .logs:
                    DiagnosticLogViewer()
                        .environmentObject(tunnel)
                }
            }
        case .about:
            AboutAetherRouteView()
                .environmentObject(distribution)
                .environmentObject(tunnel)
        }
    }

    private var uiReviewColorScheme: ColorScheme? {
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        switch ProcessInfo.processInfo.environment[
            "AETHERROUTE_UI_REVIEW_APPEARANCE"
        ] {
        case "light": .light
        case "dark": .dark
        default: nil
        }
#else
        nil
#endif
    }

    private var generalSettings: some View {
        Form {
            appearanceSettings
            languageSettings
            dockSettings
            menuBarSettings
            startupSettings
            automationSettings


            if !tunnel.hasAcceptedPrivacyDisclosure {
                Section {
                    Label(
                        AppLocalization.string("Network settings remain locked until the privacy disclosure is accepted."),
                        systemImage: "lock.fill"
                    )
                    .foregroundStyle(AetherVisual.secondaryText)
                }
            }
        }
        .aetherSettingsForm(title: SettingsTab.general.titleString)
        .onAppear {
            startup.refreshStatus()
        }
    }

    @AppStorage("confirmClosingAllConnections") private var confirmClosingAllConnections = true

    private var networkSettings: some View {
        Form {
            if !tunnel.hasAcceptedPrivacyDisclosure {
                Section {
                    Label(
                        AppLocalization.string("Network settings remain locked until the privacy disclosure is accepted."),
                        systemImage: "lock.fill"
                    )
                    .foregroundStyle(AetherVisual.secondaryText)
                }
            }

#if AETHERROUTE_INDEPENDENT
            Section {
                HStack(spacing: AetherVisual.s3) {
                    Text(AppLocalization.string("Traffic capture"))
                        .foregroundStyle(.primary)
                    AetherHelpButton(topic: .networkEngine)

                    Spacer(minLength: AetherVisual.s3)

                    AetherSegmentedPicker(
                        selection: networkEngineBinding,
                        options: NetworkEngineMode.allCases.map {
                            .init(value: $0, title: $0.localizedTitle)
                        },
                        accessibilityLabel: AppLocalization.string("Traffic capture"),
                        accessibilityIdentifier: "settings-network-engine-picker"
                    )
                    .disabled(!tunnel.canChangeNetworkEngine)
                }

                if let engineMessage = tunnel.networkEngineMessage {
                    HStack(spacing: AetherVisual.s2) {
                        Label(
                            engineMessage,
                            systemImage: tunnel.networkEngineMessageIsError
                                ? "exclamationmark.triangle.fill"
                                : "info.circle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(
                            tunnel.networkEngineMessageIsError
                                ? AnyShapeStyle(AetherReadableTint(color: .orange))
                                : AnyShapeStyle(AetherVisual.secondaryText)
                        )
                        .fixedSize(horizontal: false, vertical: true)
                        if tunnel.networkEngineBlockedNeedsSetup {
                            Spacer(minLength: AetherVisual.s2)
                            Button(AppLocalization.string("Open Network Setup…")) {
                                isEngineSetupPresented = true
                            }
                            .aetherButton()
                            .controlSize(.small)
                        }
                    }
                    .accessibilityIdentifier("settings-network-engine-message")
                }
            } header: {
                Text(AppLocalization.string("Network engine"))
            } footer: {
                Text(tunnel.networkEngineMode.localizedDetail)
            }
#endif

            Section {
                HStack(spacing: AetherVisual.s3) {
                    Text(AppLocalization.string("Routing mode"))
                        .foregroundStyle(.primary)
                    AetherHelpButton(topic: .routingMode)

                    Spacer(minLength: AetherVisual.s3)

                    AetherSegmentedPicker(
                        selection: Binding(
                            get: { tunnel.effectiveRoutingMode },
                            set: { mode in
                                Task { await tunnel.setRoutingMode(mode) }
                            }
                        ),
                        options: RoutingMode.allCases.map {
                            .init(value: $0, title: $0.localizedTitle)
                        },
                        accessibilityLabel: AppLocalization.string("Routing mode"),
                        accessibilityIdentifier: "settings-routing-mode-picker"
                    )
                    .disabled(!tunnel.canChangeRoutingMode)
                }

                if let routingMessage = tunnel.routingModeMessage {
                    Label(
                        routingMessage,
                        systemImage: tunnel.routingModeMessageIsError
                            ? "exclamationmark.triangle.fill"
                            : "checkmark.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(
                        tunnel.routingModeMessageIsError
                            ? AnyShapeStyle(AetherReadableTint(color: .orange))
                            : AnyShapeStyle(AetherVisual.secondaryText)
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-routing-mode-message")
                }

                Toggle(
                    AppLocalization.string("Accelerate domestic network & Apple services"),
                    isOn: Binding(
                        get: { tunnel.isDomesticOptimizationEnabled },
                        set: { tunnel.setDomesticOptimizationEnabled($0) }
                    )
                )
                .accessibilityIdentifier("domestic-optimization-toggle")
            } header: {
                Text(AppLocalization.string("Routing"))
            } footer: {
                Text(
                    AppLocalization.string(
                        "Injects high-speed direct routing and domestic DNS policy for Apple CDN, updates, and domestic websites."
                    )
                )
                Text(AppLocalization.string("Routing mode changes apply immediately when connected. Switching engines reconnects automatically. Network optimization applies on the next connection or profile reload."))
            }

            Section {
                Toggle(AppLocalization.string("Confirm before closing all connections"), isOn: $confirmClosingAllConnections)
                Toggle(
                    AppLocalization.string("Close connections when switching nodes"),
                    isOn: Binding(
                        get: { tunnel.closesConnectionsOnProxySwitch },
                        set: { tunnel.setClosesConnectionsOnProxySwitch($0) }
                    )
                )
                .accessibilityIdentifier("close-connections-on-switch-toggle")
                Toggle(
                    AppLocalization.string("Test latency when opening Proxies"),
                    isOn: Binding(
                        get: { tunnel.testsLatencyWhenProxiesOpen },
                        set: { tunnel.setTestsLatencyWhenProxiesOpen($0) }
                    )
                )
                .accessibilityIdentifier("latency-on-open-toggle")
            } header: {
                Text(AppLocalization.string("Proxies"))
            } footer: {
                Text(AppLocalization.string("Closing connections makes a new node take effect at once; apps reconnect on their own. The latency test runs at most once a minute, only while connected."))
            }

            Section {
                Toggle(
                    isOn: Binding(
                        get: { tunnel.isUnifiedDelayEnabled },
                        set: { tunnel.setUnifiedDelayEnabled($0) }
                    )
                ) {
                    Text(verbatim: AppLocalization.string("Unified delay (exclude handshake)"))
                }
                .accessibilityIdentifier("unified-delay-toggle")

                LatencyTestSettingsControls()
            } header: {
                Text(AppLocalization.string("Advanced"))
            } footer: {
                Text(verbatim: AppLocalization.string("Sends two probes over the same connection and records the second round-trip, removing TLS/QUIC handshake overhead for fairer cross-protocol comparison."))
            }

            Section {
                Toggle(
                    AppLocalization.string("Record traffic statistics"),
                    isOn: Binding(
                        get: { tunnel.isTrafficStatisticsEnabled },
                        set: { tunnel.setTrafficStatisticsEnabled($0) }
                    )
                )
                .accessibilityIdentifier("traffic-statistics-toggle")
            } header: {
                Text(AppLocalization.string("Statistics"))
            } footer: {
                Text(AppLocalization.string("Daily totals by app and by node for the last 30 days, encrypted on this Mac and never uploaded. Off until you turn it on. Open them from Overview › Statistics."))
            }

#if AETHERROUTE_INDEPENDENT
            localProxySection
#endif

            ExternalControllerSettingsSection()
                .environmentObject(tunnel)

            MITMSettingsSection()
                .environmentObject(tunnel)

            BypassRulesSection()
                .environmentObject(tunnel)
        }
        .aetherSettingsForm(title: SettingsTab.network.titleString)
        .sheet(isPresented: $isEngineSetupPresented) {
            NetworkSetupView(isOnboarding: false) {
                isEngineSetupPresented = false
            }
            .environmentObject(tunnel)
            .aetherLargeSheetFrame()
        }
    }

    private var appearanceSettings: some View {
        Section {
            LabeledContent(AppLocalization.string("Application theme")) {
                AetherSegmentedPicker(
                    selection: Binding(
                        get: { appearance.preference },
                        set: { appearance.select($0) }
                    ),
                    options: [
                        .init(value: .system, title: AppLocalization.string("Follow System")),
                        .init(value: .light, title: AppLocalization.string("Light")),
                        .init(value: .dark, title: AppLocalization.string("Dark")),
                    ],
                    accessibilityLabel: AppLocalization.string("Application theme"),
                    accessibilityIdentifier: "app-appearance-picker"
                )
            }

            ColorStudySettingsSection()

            WindowTransparencySettingsSection()

        } header: {
            Text(AppLocalization.string("Appearance"))
        } footer: {
            Text(AppLocalization.string("Theme and window transparency changes apply immediately and respect Reduce Motion and Reduce Transparency."))
        }
    }

    private var dockSettings: some View {
        Section {
            Toggle(
                AppLocalization.string("Hide Dock icon"),
                isOn: Binding(
                    get: { dockVisibility.isDockIconHidden },
                    set: { dockVisibility.setDockIconHidden($0) }
                )
            )
            .accessibilityIdentifier("hide-dock-icon-toggle")
        } header: {
            Text(AppLocalization.string("Dock"))
        } footer: {
            Text(
                AppLocalization.string(
                    "Keep AetherRoute in the menu bar only without a Dock icon. The main window can be reopened from the menu bar or by clicking the app icon."
                )
            )
        }
    }

    private var menuBarSettings: some View {
        Section {
            Toggle(
                AppLocalization.string("Show real-time traffic in menu bar"),
                isOn: Binding(
                    get: { menuBarTrafficController.isEnabled },
                    set: { menuBarTrafficController.setEnabled($0) }
                )
            )
            .accessibilityIdentifier("show-menubar-traffic-toggle")

            MenuBarIconPickerView(
                controller: AppMenuBarIconController.shared,
                isConnected: tunnel.isConnected
            )

            MenuBarIconSyncToggleRow(menuBarIconController: AppMenuBarIconController.shared) { controller in
                Toggle(
                    isOn: Binding(
                        get: { controller.syncInAppIcons },
                        set: { controller.setSyncInAppIcons($0) }
                    )
                ) {
                    VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        Text(AppLocalization.string("Sync In-App Icons with Menu Bar Icon"))
                        Text(
                            AppLocalization.string(
                                "Also apply your custom menu bar icon to the sidebar header, overview status badge, and menu bar popover."
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("sync-in-app-icons-toggle")
            }
        } header: {
            Text(AppLocalization.string("Menu Bar"))
        } footer: {
            Text(
                AppLocalization.string(
                    "Display upload and download speeds next to the menu bar icon. Select an icon below."
                )
            )
        }
    }

    private var startupSettings: some View {
        Section {
            Toggle(
                AppLocalization.string("Launch at login"),
                isOn: Binding(
                    get: { startup.isLaunchAtLoginEnabled },
                    set: { startup.setLaunchAtLoginEnabled($0) }
                )
            )
            .accessibilityIdentifier("launch-at-login-toggle")

            Toggle(
                AppLocalization.string("Start silently in menu bar"),
                isOn: Binding(
                    get: { startup.launchSilentlyInMenuBar },
                    set: { startup.setLaunchSilentlyInMenuBar($0) }
                )
            )
            .accessibilityIdentifier("launch-silently-toggle")

            Toggle(
                AppLocalization.string("Automatically connect on launch"),
                isOn: Binding(
                    get: { startup.autoConnectOnLaunch },
                    set: { startup.setAutoConnectOnLaunch($0) }
                )
            )
            .accessibilityIdentifier("auto-connect-on-launch-toggle")

            if startup.serviceStatus == .requiresApproval {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    AetherInlineMessage(
                        text: AppLocalization.string(
                            "AetherRoute requires approval in System Settings > General > Login Items & Extensions."
                        ),
                        kind: .warning,
                        isCompact: true
                    )
                    Button(AppLocalization.string("Open System Settings")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .aetherButton()
                    .controlSize(.small)
                }
            } else if let error = startup.errorMessage {
                AetherInlineMessage(text: error, isCompact: true)
            }
        } header: {
            Text(AppLocalization.string("Startup"))
        } footer: {
            Text(
                AppLocalization.string(
                    "Automatically start AetherRoute when logging into macOS. If connected before quitting, it will automatically reconnect upon launch."
                )
            )
        }
    }

    private var languageSettings: some View {
        Section {
            LabeledContent(AppLocalization.string("Application language")) {
                AetherSegmentedPicker(
                    selection: languageBinding,
                    options: [
                        .init(value: .system, title: AppLocalization.string("Follow System")),
                        // Each language names itself, so it stays findable
                        // whatever language the app is showing.
                        .init(value: .simplifiedChinese, title: "简体中文"),
                        .init(value: .english, title: "English"),
                    ],
                    accessibilityLabel: AppLocalization.string("Application language"),
                    accessibilityIdentifier: "app-language-picker"
                )
            }

        } header: {
            Text(AppLocalization.string("Language"))
        } footer: {
            Text(AppLocalization.string("Language changes apply immediately throughout AetherRoute."))
        }
    }

    private var languageBinding: Binding<AppLanguagePreference> {
        Binding(
            get: { language.preference },
            set: { preference in
                UIResponsivenessProbe.begin(
                    "language.\(preference.rawValue)"
                )
                language.select(preference)
                UIResponsivenessProbe.selectLanguage(preference.rawValue)
                Task { @MainActor in
                    await Task.yield()
                    UIResponsivenessProbe.rendered(
                        "language.\(preference.rawValue)"
                    )
                }
            }
        )
    }

#if AETHERROUTE_INDEPENDENT
    private var localProxySection: some View {
        Section {
            Toggle(
                AppLocalization.string("Loopback HTTP and SOCKS5 proxy"),
                isOn: Binding(
                    get: { tunnel.localProxySettings.isEnabled },
                    set: { tunnel.setLocalProxyEnabled($0) }
                )
            )
            .disabled(!tunnel.canModifyLocalProxySettings)
            .accessibilityIdentifier("local-proxy-toggle")

            HStack(spacing: AetherVisual.s2) {
                Text(AppLocalization.string("Allow LAN connections"))
                AetherHelpButton(topic: .allowLAN)
                Spacer(minLength: AetherVisual.s2)
                Toggle(
                    AppLocalization.string("Allow LAN connections"),
                    isOn: Binding(
                        get: { tunnel.localProxySettings.allowLAN },
                        set: { enabled in
                            if tunnel.isConnected && tunnel.networkEngineMode == .tun {
                                pendingAllowLANValue = enabled
                            } else {
                                Task {
                                    await tunnel.setAllowLAN(enabled, reconnectTUNIfNeeded: false)
                                }
                            }
                        }
                    )
                )
                .labelsHidden()
                .toggleStyle(AetherCompactLiquidSwitchToggleStyle())
                .disabled(!tunnel.canModifySystemProxySettings)
                .accessibilityIdentifier("local-proxy-allow-lan-toggle")
            }
            .confirmationDialog(
                AppLocalization.string("Reconnect TUN to Apply"),
                isPresented: Binding(
                    get: { pendingAllowLANValue != nil },
                    set: { if !$0 { pendingAllowLANValue = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button(AppLocalization.string("Reconnect TUN to Apply")) {
                    guard let targetValue = pendingAllowLANValue else { return }
                    pendingAllowLANValue = nil
                    Task { await tunnel.setAllowLAN(targetValue, reconnectTUNIfNeeded: true) }
                }
                Button(AppLocalization.string("Cancel"), role: .cancel) {
                    pendingAllowLANValue = nil
                }
            } message: {
                Text(AppLocalization.string("Changing Allow LAN while TUN mode is connected requires reconnecting the tunnel so the updated listener takes effect."))
            }

            if tunnel.isConnected && tunnel.networkEngineMode == .tun {
                Text(AppLocalization.string("Changing Allow LAN while TUN mode is connected requires reconnecting the tunnel so the updated listener takes effect."))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
            }

            if tunnel.localProxySettings.allowLAN {
                SettingsLANAddressRow(tunnel: tunnel)
                SettingsLANSecuritySection(tunnel: tunnel)
            }

            LabeledContent(AppLocalization.string("Mixed proxy (HTTP and SOCKS5)")) {
                LocalProxyPortField(
                    title: "HTTP proxy port",
                    port: tunnel.localProxySettings.httpPort,
                    identifier: "local-proxy-http-port",
                    commit: { tunnel.setLocalProxyHTTPPort($0) },
                    onValidationError: { error in
                        localProxyValidationError = error
                        localProxyCopyMessage = nil
                    },
                    onValidationCleared: {
                        localProxyValidationError = nil
                    }
                )
            }
            .disabled(!canEditLocalProxyPorts)

            LabeledContent(AppLocalization.string("Additional SOCKS5-only port")) {
                LocalProxyPortField(
                    title: "SOCKS5 proxy port",
                    port: tunnel.localProxySettings.socksPort,
                    identifier: "local-proxy-socks-port",
                    commit: { tunnel.setLocalProxySOCKSPort($0) },
                    onValidationError: { error in
                        localProxyValidationError = error
                        localProxyCopyMessage = nil
                    },
                    onValidationCleared: {
                        localProxyValidationError = nil
                    }
                )
            }
            .disabled(!canEditLocalProxyPorts)

            if !canEditLocalProxyPorts {
                Text(
                    !tunnel.canModifyLocalProxySettings
                        ? AppLocalization.string("Disconnect before changing local proxy ports.")
                        : AppLocalization.string("Enable loopback proxy or Allow LAN above to customize ports.")
                )
                .font(.caption)
                .foregroundStyle(AetherVisual.secondaryText)
            }

            LabeledContent(AppLocalization.string("Terminal shell")) {
                AetherSegmentedPicker(
                    selection: $selectedShellDialect,
                    options: TerminalShellDialect.allCases.map {
                        .init(value: $0, title: $0.displayTitle)
                    },
                    accessibilityLabel: AppLocalization.string("Terminal shell"),
                    accessibilityIdentifier: "local-proxy-shell-dialect-picker"
                )
            }

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                let copyButtons = AetherFlowLayout(spacing: AetherVisual.glassMinimumSpacing) {
                    AetherCopyButton(
                        title: Text(AppLocalization.string("Copy Shell Environment")),
                        systemImage: "terminal",
                        action: copyLocalProxyShellEnvironment
                    )
                    .buttonStyle(.aetherGlassCapsule(tier: .compact))
                    .disabled(!canCopyLocalProxyEnvironment)
                    .accessibilityIdentifier("copy-shell-proxy-button")

                    AetherCopyButton(
                        title: Text(AppLocalization.string("Copy Clear Command")),
                        systemImage: "xmark.circle"
                    ) {
                        copyToPasteboard(
                            TerminalProxyEnvGenerator.unsetCommand(
                                dialect: selectedShellDialect
                            )
                        )
                        showLocalProxyCopyMessage(
                            AppLocalization.string("Clear command copied.")
                        )
                        return true
                    }
                    .buttonStyle(.aetherGlassCapsule(tier: .compact))
                    .accessibilityIdentifier("copy-clear-proxy-button")

                    AetherCopyButton(
                        title: Text(AppLocalization.string("Copy PAC Script")),
                        systemImage: "doc.text",
                        action: copyLocalProxyPACScript
                    )
                    .buttonStyle(.aetherGlassCapsule(tier: .compact))
                    .disabled(!canCopyLocalProxyEnvironment)
                    .accessibilityIdentifier("copy-pac-script-button")
                }

                copyButtons

                if let validationError = localProxyValidationError {
                    Label(validationError, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(AetherReadableTint(color: .orange))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("local-proxy-status")
                } else if let message = localProxyCopyMessage
                    ?? tunnel.localProxySettingsMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("local-proxy-status")
                }
            }
            .onChange(of: tunnel.localProxySettings) { _, _ in
                localProxyValidationError = nil
            }

        } header: {
            Text(AppLocalization.string("Local proxy"))
        } footer: {
            Text(localProxyDetail)
        }
    }

    private var canEditLocalProxyPorts: Bool {
        (tunnel.localProxySettings.isEnabled
            || tunnel.localProxySettings.allowLAN)
            && tunnel.canModifyLocalProxySettings
    }

    private var canCopyLocalProxyEnvironment: Bool {
        tunnel.localProxySettings.isEnabled
            || tunnel.localProxySettings.allowLAN
    }

    private var localProxyDetail: String {
        if tunnel.networkEngineMode != .tun {
            return AppLocalization.string("Runs a standalone local HTTP & SOCKS5 proxy on 127.0.0.1 for local tools and LAN devices.")
        }
        // TUN already carries Terminal traffic, so the copied environment is
        // rarely needed; say when it still helps instead of implying a step.
        return AppLocalization.string(
            "AetherRoute binds only 127.0.0.1 and never changes the macOS system proxy. Shell commands affect only the terminal where you paste them."
        ) + " " + AppLocalization.string(
            "TUN already routes Terminal traffic, so this is usually unnecessary. Use it when domain lookups misbehave, while troubleshooting, or for a tool that bypasses TUN."
        )
    }

    private func copyLocalProxyShellEnvironment() -> Bool {
        do {
            copyToPasteboard(
                try tunnel.localProxySettings.shellEnvironmentCommand(
                    dialect: selectedShellDialect
                )
            )
            localProxyValidationError = nil
            showLocalProxyCopyMessage(
                AppLocalization.string("Shell environment copied.")
            )
            return true
        } catch {
            showLocalProxyCopyMessage(tunnel.localizedLocalProxyError(error))
            return false
        }
    }

    private func showLocalProxyCopyMessage(_ message: String) {
        localProxyCopyMessage = message
        localProxyCopyResetTask?.cancel()
        localProxyCopyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            localProxyCopyMessage = nil
        }
    }

    private func copyLocalProxyPACScript() -> Bool {
        do {
            let host = tunnel.localProxySettings.allowLAN
                ? LANProxyServerController.shared.currentLANIP
                : "127.0.0.1"
            copyToPasteboard(
                try tunnel.localProxySettings.pacScript(host: host)
            )
            localProxyCopyMessage = AppLocalization.string(
                "PAC script copied."
            )
            return true
        } catch {
            localProxyCopyMessage = error.localizedDescription
            return false
        }
    }

    private func copyToPasteboard(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
#endif

    private var automationSettings: some View {
        Section {
            Toggle(
                AppLocalization.string("Global shortcuts"),
                isOn: Binding(
                    get: { automation.shortcutPreferences.isEnabled },
                    set: { enabled in
                        automation.setGlobalShortcutsEnabled(enabled)
                    }
                )
            )
            .accessibilityIdentifier("global-shortcuts-toggle")
            .accessibilityValue(
                automation.shortcutPreferences.isEnabled
                    ? AppLocalization.string("On")
                    : AppLocalization.string("Off")
            )
            .accessibilityHint(
                Text(AppLocalization.string("Shortcuts work while AetherRoute is running and do not require Accessibility access. Notifications are optional and never include profile names, addresses, or traffic details."))
            )

            if automation.shortcutPreferences.isEnabled {
                shortcutPicker("Connect or disconnect", action: .toggleConnection)
                shortcutPicker("Rule mode", action: .routingRule)
                shortcutPicker("Global mode", action: .routingGlobal)
                shortcutPicker("Direct mode", action: .routingDirect)

                Label {
                    Text(shortcutStatusText)
                        .foregroundStyle(AetherVisual.secondaryText)
                } icon: {
                    Image(systemName: shortcutStatusSymbol)
                        .foregroundStyle(shortcutStatusStyle)
                }
                .font(.caption)
                .accessibilityIdentifier("global-shortcut-status")

                if let shortcutMessage = automation.shortcutMessage {
                    Label(shortcutMessage, systemImage: "info.circle.fill")
                        .font(.caption)
                        .foregroundStyle(AetherReadableTint(color: .orange))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("global-shortcut-message")
                }
            }

            Toggle(
                AppLocalization.string("Connection notifications"),
                isOn: Binding(
                    get: { automation.notificationsEnabled },
                    set: { enabled in
                        Task { await automation.setNotificationsEnabled(enabled) }
                    }
                )
            )
            .accessibilityIdentifier("connection-notifications-toggle")
            .accessibilityValue(
                automation.notificationsEnabled
                    ? AppLocalization.string("On")
                    : AppLocalization.string("Off")
            )
            .accessibilityHint(
                Text(AppLocalization.string("Shortcuts work while AetherRoute is running and do not require Accessibility access. Notifications are optional and never include profile names, addresses, or traffic details."))
            )

            Toggle(
                AppLocalization.string("Subscription alerts"),
                isOn: Binding(
                    get: { automation.subscriptionNotificationsEnabled },
                    set: { enabled in
                        Task { await automation.setSubscriptionNotificationsEnabled(enabled) }
                    }
                )
            )
            .accessibilityIdentifier("subscription-notifications-toggle")
            .help(AppLocalization.string("Notify me when the subscription in use is about to expire or has little traffic left."))

            Toggle(
                AppLocalization.string("Node switch alerts"),
                isOn: Binding(
                    get: { automation.proxySwitchNotificationsEnabled },
                    set: { enabled in
                        Task { await automation.setProxySwitchNotificationsEnabled(enabled) }
                    }
                )
            )
            .accessibilityIdentifier("proxy-switch-notifications-toggle")
            .help(AppLocalization.string("Notify me when a group in Fastest or Failover mode moves to another node because the one in use stopped answering, or returns to the preferred node."))

            HStack(spacing: AetherVisual.s2) {
                Label(notificationStatusText, systemImage: notificationStatusSymbol)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                if automation.notificationPermission == .denied {
                    Spacer(minLength: AetherVisual.s2)
                    Button(AppLocalization.string("Open System Settings")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .aetherButton()
                    .controlSize(.small)
                }
            }

            Toggle(
                AppLocalization.string("Network environment rules"),
                isOn: Binding(
                    get: { automation.networkAutomationPreferences.isEnabled },
                    set: { enabled in
                        automation.setNetworkAutomationEnabled(enabled)
                    }
                )
            )
            .accessibilityIdentifier("network-automation-toggle")
            .help(AppLocalization.string("Automatically switch routing mode or connect/disconnect when joining a specific router gateway, wired Ethernet, or Wi-Fi network."))

            if automation.networkAutomationPreferences.isEnabled {
                NetworkAutomationRulesEditor()
                    .environmentObject(automation)
                    .environmentObject(tunnel)
            }

            Toggle(
                AppLocalization.string("Allow control URL scheme (aetherroute://)"),
                isOn: Binding(
                    get: { tunnel.controlURLSchemePreferences.allowControlURLScheme },
                    set: { tunnel.setControlURLSchemeEnabled($0) }
                )
            )
            .accessibilityIdentifier("control-url-scheme-toggle")

            if tunnel.controlURLSchemePreferences.allowControlURLScheme {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    Text(
                        AppLocalization.string("Supported actions: aetherroute://connect, disconnect, toggle, set-mode?mode=rule|global|direct|tun|transparent, switch-profile?name=... (append ?token=<secret> for silent script execution; links without a token require confirmation).")
                    )
                    .font(.caption.monospaced())
                    .foregroundStyle(AetherVisual.secondaryText)

                    HStack(spacing: AetherVisual.glassMinimumSpacing) {
                        AetherCopyButton(
                            title: Text(AppLocalization.string("Copy Token")),
                            systemImage: "key.fill"
                        ) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(tunnel.controlURLSchemeToken, forType: .string)
                            return true
                        }
                        .buttonStyle(.aetherGlassCapsule(tier: .compact))
                        Button(role: .destructive) {
                            isConfirmingTokenRegeneration = true
                        } label: {
                            Text(AppLocalization.string("Regenerate Token"))
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .confirmationDialog(
                            AppLocalization.string("Regenerate control URL token?"),
                            isPresented: $isConfirmingTokenRegeneration,
                            titleVisibility: .visible
                        ) {
                            Button(AppLocalization.string("Regenerate Token"), role: .destructive) {
                                _ = tunnel.regenerateControlURLSchemeToken()
                                tokenRotatedFeedback = true
                                tokenRotatedResetTask?.cancel()
                                tokenRotatedResetTask = Task { @MainActor in
                                    try? await Task.sleep(for: .seconds(2))
                                    guard !Task.isCancelled else { return }
                                    tokenRotatedFeedback = false
                                }
                            }
                        } message: {
                            Text(AppLocalization.string("Existing scripts using the previous token will stop working until you update them."))
                        }

                        if tokenRotatedFeedback {
                            Label(
                                AppLocalization.string("New token generated"),
                                systemImage: "checkmark.circle.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(AetherReadableTint(color: .green))
                        }
                    }
                }
            }

        } header: {
            Text(AppLocalization.string("Automation"))
        } footer: {
            Text(AppLocalization.string("Shortcuts work while AetherRoute is running and do not require Accessibility access. Notifications are optional and never include profile names, addresses, or traffic details."))
        }
    }

    private func shortcutPicker(
        _ title: String.LocalizationValue,
        action: GlobalShortcutAction
    ) -> some View {
        ShortcutAssignmentRow(title: title, action: action)
            .environmentObject(automation)
    }

    private var shortcutStatusText: String {
        switch automation.shortcutState {
        case .disabled:
            AppLocalization.string("Global shortcuts are off")
        case .active:
            AppLocalization.string("Global shortcuts are active")
        case let .conflict(key):
            AppLocalization.format(
                "%@ is already used by another app — all global shortcuts are paused",
                key
            )
        }
    }

    private var shortcutStatusSymbol: String {
        switch automation.shortcutState {
        case .disabled: "keyboard"
        case .active: "checkmark.circle.fill"
        case .conflict: "exclamationmark.triangle.fill"
        }
    }

    private var shortcutStatusStyle: AnyShapeStyle {
        switch automation.shortcutState {
        case .disabled: AnyShapeStyle(AetherVisual.secondaryText)
        case .active: AnyShapeStyle(AetherReadableTint(color: .green))
        case .conflict: AnyShapeStyle(AetherReadableTint(color: .orange))
        }
    }

    private var hasAnyNotificationEnabled: Bool {
        automation.notificationsEnabled
            || automation.subscriptionNotificationsEnabled
            || automation.proxySwitchNotificationsEnabled
    }

    private var notificationStatusText: String {
        switch automation.notificationPermission {
        case .notRequested:
            AppLocalization.string("macOS will ask only when you turn notifications on")
        case .authorized:
            hasAnyNotificationEnabled
                ? AppLocalization.string("Notification alerts are active")
                : AppLocalization.string("Notification permission is available")
        case .denied:
            AppLocalization.string("Notifications are disabled in System Settings")
        case .unavailable:
            AppLocalization.string("Notification status is unavailable")
        }
    }

    private var notificationStatusSymbol: String {
        switch automation.notificationPermission {
        case .authorized where hasAnyNotificationEnabled: "bell.badge.fill"
        case .denied, .unavailable: "bell.slash.fill"
        default: "bell"
        }
    }

#if AETHERROUTE_INDEPENDENT
    private var networkEngineBinding: Binding<NetworkEngineMode> {
        Binding(
            get: { tunnel.networkEngineMode },
            set: { mode in
                Task { await tunnel.setNetworkEngineMode(mode) }
            }
        )
    }
#endif
}

struct LatencyTestSettingsControls: View {
    private static let timeoutRange: ClosedRange<Double> = 1_000...10_000
    private static let timeoutStep: Double = 500
    private static let timeoutPresets: [Int] = [2_000, 3_000, 5_000, 8_000, 10_000]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var probeURLText: String = LatencyTestPreferences.probeURL
    @State private var timeoutMs: Int = Int(LatencyTestPreferences.timeoutMilliseconds)
    @State private var validationError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            LabeledContent(AppLocalization.string("Latency test URL")) {
                HStack(spacing: AetherVisual.s2) {
                    TextField(LatencyTestPreferences.defaultProbeURL, text: $probeURLText)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 220)
                        .onSubmit { saveURL() }
                        .onChange(of: probeURLText) { _, newValue in
                            if LatencyTestPreferences.setProbeURL(newValue, in: .standard) {
                                validationError = nil
                            }
                        }
                    Menu {
                        ForEach(LatencyTestPreferences.presetProbeURLs, id: \.self) { preset in
                            Button(preset) {
                                probeURLText = preset
                                _ = LatencyTestPreferences.setProbeURL(preset, in: .standard)
                                validationError = nil
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.down.circle")
                    }
                    .aetherButton()
                    .fixedSize()
                    .help(AppLocalization.string("Choose preset latency test URL"))
                    .accessibilityLabel(AppLocalization.string("Choose preset latency test URL"))
                }
            }

            if let validationError {
                Text(verbatim: validationError)
                    .font(.caption)
                    .foregroundStyle(AetherReadableTint(color: .red))
            }

            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s2) {
                    Text(AppLocalization.string("Latency test timeout"))
                    Spacer(minLength: AetherVisual.s2)
                    Text(verbatim: Self.formattedTimeout(timeoutMs))
                        .font(.callout.monospacedDigit().weight(.medium))
                        .foregroundStyle(AetherVisual.secondaryText)
                        .padding(.horizontal, AetherVisual.pillHorizontalPadding)
                        .padding(.vertical, AetherVisual.sMicro)
                        .background(AetherVisual.neutralFill, in: Capsule())
                        .aetherNumericValue(timeoutMs)
                        .accessibilityIdentifier("latency-timeout-value")
                }

                AetherLensSlider(
                    value: timeoutSliderBinding,
                    in: Self.timeoutRange,
                    step: Self.timeoutStep,
                    accessibilityLabel: AppLocalization.string("Latency test timeout"),
                    accessibilityIdentifier: "latency-timeout-slider"
                )

                HStack(spacing: AetherVisual.sCompact) {
                    ForEach(Self.timeoutPresets, id: \.self) { preset in
                        let isSelected = timeoutMs == preset
                        Button {
                            withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                                timeoutMs = preset
                            }
                            LatencyTestPreferences.setTimeoutMilliseconds(UInt32(preset), in: .standard)
                        } label: {
                            Text(verbatim: Self.formattedTimeoutShort(preset))
                                .font(.caption2.monospacedDigit().weight(isSelected ? .semibold : .medium))
                                .foregroundStyle(
                                    isSelected
                                        ? AnyShapeStyle(Color.primary)
                                        : AnyShapeStyle(AetherVisual.secondaryText)
                                )
                                .padding(.horizontal, AetherVisual.pillHorizontalPadding)
                                .padding(.vertical, AetherVisual.sMicro)
                                .background(
                                    isSelected ? AetherVisual.instrumentChipSelected : AetherVisual.instrumentChipTrack,
                                    in: Capsule()
                                )
                                .overlay {
                                    if isSelected {
                                        Capsule().strokeBorder(AetherVisual.instrumentChipSelectedStroke, lineWidth: 0.5)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: Self.formattedTimeout(preset)))
                        .accessibilityIdentifier("latency-timeout-preset-\(preset)")
                    }
                }
            }
        }
    }

    private var timeoutSliderBinding: Binding<Double> {
        Binding(
            get: {
                min(max(Double(timeoutMs), Self.timeoutRange.lowerBound), Self.timeoutRange.upperBound)
            },
            set: { newValue in
                let snapped = Self.snapTimeout(newValue)
                if timeoutMs != snapped {
                    timeoutMs = snapped
                }
                LatencyTestPreferences.setTimeoutMilliseconds(UInt32(snapped), in: .standard)
            }
        )
    }

    private static func snapTimeout(_ rawValue: Double) -> Int {
        let clamped = min(max(rawValue, timeoutRange.lowerBound), timeoutRange.upperBound)
        let steps = ((clamped - timeoutRange.lowerBound) / timeoutStep).rounded()
        let snapped = timeoutRange.lowerBound + steps * timeoutStep
        return Int(min(max(snapped, timeoutRange.lowerBound), timeoutRange.upperBound).rounded())
    }

    private static func formattedTimeout(_ milliseconds: Int) -> String {
        let formatted = milliseconds.formatted(.number.locale(Locale(identifier: "en_US_POSIX")))
        return "\(formatted) ms"
    }

    private static func formattedTimeoutShort(_ milliseconds: Int) -> String {
        "\(milliseconds / 1_000) s"
    }

    private func saveURL() {
        if LatencyTestPreferences.setProbeURL(probeURLText, in: .standard) {
            validationError = nil
        } else {
            validationError = AppLocalization.string("Enter a valid http:// or https:// test URL.")
        }
    }
}

private struct ShortcutAssignmentRow: View {
    @EnvironmentObject private var automation: AppAutomationController
    @State private var isPresentingChoices = false

    let title: String.LocalizationValue
    let action: GlobalShortcutAction

    private var localizedTitle: String { AppLocalization.string(title) }

    @State private var isRecordingCustomKey = false
    @State private var keyMonitor: Any?

    private var isConflictingSelection: Bool {
        automation.shortcutConflicts[action] != nil
    }

    private var selection: GlobalShortcutKey {
        automation.shortcutPreferences[action]
    }

    private var displayedKeyTitle: String {
        isRecordingCustomKey
            ? AppLocalization.string("Press shortcut…")
            : automation.shortcutPreferences.effectiveDisplayTitle(for: action)
    }

    private func startRecordingShortcut() {
        stopRecordingShortcut()
        isRecordingCustomKey = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Esc cancels recording
            if event.keyCode == 53 {
                stopRecordingShortcut()
                return nil
            }
            // Delete/Backspace clears custom binding back to preset
            if event.keyCode == 51 || event.keyCode == 117 {
                automation.clearCustomShortcut(for: action)
                stopRecordingShortcut()
                return nil
            }
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            // Require at least one primary modifier (Command, Option, or Control)
            guard !flags.intersection([.command, .option, .control]).isEmpty else {
                return nil
            }
            let carbonMods = Self.carbonModifiers(from: flags)
            let title = Self.formatShortcutTitle(flags: flags, keyCode: event.keyCode, characters: event.charactersIgnoringModifiers)
            let binding = GlobalShortcutCustomBinding(
                keyCode: UInt32(event.keyCode),
                carbonModifiers: carbonMods,
                displayTitle: title
            )
            automation.assignCustomShortcut(binding, to: action)
            stopRecordingShortcut()
            return nil
        }
    }

    private func stopRecordingShortcut() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        isRecordingCustomKey = false
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= 0x0100 }
        if flags.contains(.shift) { result |= 0x0200 }
        if flags.contains(.option) { result |= 0x0800 }
        if flags.contains(.control) { result |= 0x1000 }
        return result
    }

    private static func formatShortcutTitle(
        flags: NSEvent.ModifierFlags,
        keyCode: UInt16,
        characters: String?
    ) -> String {
        var prefix = ""
        if flags.contains(.control) { prefix += "⌃" }
        if flags.contains(.option) { prefix += "⌥" }
        if flags.contains(.shift) { prefix += "⇧" }
        if flags.contains(.command) { prefix += "⌘" }
        let keyLabel: String
        switch keyCode {
        case 49: keyLabel = "Space"
        case 36: keyLabel = "↩"
        case 48: keyLabel = "⇥"
        default:
            let cleaned = (characters ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            keyLabel = cleaned.isEmpty ? "#\(keyCode)" : cleaned
        }
        return prefix + keyLabel
    }

    private var shortcutChoices: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            Text(localizedTitle)
                .font(.headline)
                .padding(.horizontal, AetherVisual.s3)
                .padding(.top, AetherVisual.s2)

            Divider()

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(GlobalShortcutKey.allCases, id: \.self) { key in
                        Button {
                            automation.assignShortcut(key, to: action)
                            isPresentingChoices = false
                        } label: {
                            HStack {
                                Text(key.displayTitle)
                                    .monospaced()
                                Spacer()
                                if key == selection && automation.shortcutPreferences.customBindings[action] == nil {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(AetherReadableTint(color: AetherVisual.dynamicThemeAccent))
                                }
                            }
                            .padding(.horizontal, AetherVisual.s3)
                            .frame(height: 28)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .frame(
                minHeight: AetherVisual.shortcutPopoverListMinHeight,
                idealHeight: AetherVisual.shortcutPopoverListIdealHeight,
                maxHeight: AetherVisual.shortcutPopoverListMaxHeight
            )
        }
        .padding(AetherVisual.s2)
        .frame(width: 230)
        .aetherPopoverSurface()
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: AetherVisual.s2) {
                Button {
                    if isRecordingCustomKey {
                        stopRecordingShortcut()
                    } else {
                        startRecordingShortcut()
                    }
                } label: {
                    Text(displayedKeyTitle)
                        .monospaced()
                        .foregroundStyle(
                            isRecordingCustomKey
                                ? AnyShapeStyle(AetherReadableTint(color: AetherVisual.dynamicThemeAccent))
                                : (isConflictingSelection
                                    ? AnyShapeStyle(AetherReadableTint(color: .orange))
                                    : AnyShapeStyle(.primary))
                        )
                }
                .aetherButton()
                .help(AppLocalization.string("Click and press any key combination (Esc to cancel, Delete to reset)."))
                .accessibilityLabel(localizedTitle)
                .accessibilityValue(displayedKeyTitle)

                Button {
                    stopRecordingShortcut()
                    isPresentingChoices = true
                } label: {
                    Image(systemName: isConflictingSelection ? "exclamationmark.triangle.fill" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(
                            isConflictingSelection
                                ? AnyShapeStyle(AetherReadableTint(color: .orange))
                                : AnyShapeStyle(AetherVisual.secondaryText)
                        )
                }
                .aetherButton()
                .help(AppLocalization.string("Choose preset shortcut"))
                .accessibilityLabel(AppLocalization.string("Choose preset shortcut"))
                .popover(isPresented: $isPresentingChoices, arrowEdge: .trailing) {
                    shortcutChoices
                }
            }
            .onDisappear {
                stopRecordingShortcut()
            }
        } label: {
            Text(localizedTitle)
        }
    }
}

private struct NetworkAutomationRulesEditor: View {
    @EnvironmentObject private var automation: AppAutomationController
    @EnvironmentObject private var tunnel: TunnelManager
    @State private var triggerKind: NetworkTriggerKind = .gatewayAddress
    @State private var triggerValue = ""
    @State private var selectedAction: NetworkAutomationAction = .setRoutingMode(.direct)

    private var availableActions: [NetworkAutomationAction] {
        var actions: [NetworkAutomationAction] = [
            .setRoutingMode(.rule),
            .setRoutingMode(.global),
            .setRoutingMode(.direct),
            .connect,
            .disconnect,
            .setEngineMode(.transparent),
            .setEngineMode(.tun),
        ]
        for profile in tunnel.profiles {
            actions.append(.switchProfile(profile.id))
        }
        return actions
    }

    private var canAddRule: Bool {
        triggerKind == .ethernet
            || !triggerValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s2) {
                    Picker(AppLocalization.string("Condition"), selection: $triggerKind) {
                        Text(AppLocalization.string("Router gateway")).tag(NetworkTriggerKind.gatewayAddress)
                        Text(AppLocalization.string("Subnet CIDR")).tag(NetworkTriggerKind.gatewaySubnetCIDR)
                        Text(AppLocalization.string("Wired Ethernet")).tag(NetworkTriggerKind.ethernet)
                        Text(AppLocalization.string("Wi-Fi SSID")).tag(NetworkTriggerKind.wifiSSID)
                    }
                    .labelsHidden()
                    .frame(width: 156)
                    .accessibilityIdentifier("network-automation-trigger-picker")

                    if triggerKind != .ethernet {
                        TextField(
                            triggerPlaceholder,
                            text: $triggerValue
                        )
                        .textFieldStyle(.roundedBorder)
                        .font(.callout.monospaced())
                        .onSubmit {
                            if canAddRule { addRule() }
                        }
                        .accessibilityIdentifier("network-automation-value-field")

                        if triggerKind == .gatewayAddress,
                           let currentGateway = automation.currentNetworkEnvironment?.gatewayAddress,
                           !currentGateway.isEmpty {
                            Button(AppLocalization.string("Use current")) {
                                triggerValue = currentGateway
                            }
                            .aetherButton()
                            .controlSize(.small)
                        } else if triggerKind == .gatewaySubnetCIDR,
                                  let currentSubnet = automation.currentNetworkEnvironment?.suggestedIPv4SubnetCIDR,
                                  !currentSubnet.isEmpty {
                            Button(AppLocalization.string("Use current subnet")) {
                                triggerValue = currentSubnet
                            }
                            .aetherButton()
                            .controlSize(.small)
                            .accessibilityIdentifier("network-automation-use-subnet-button")
                        }
                    }
                }

                if triggerKind == .wifiSSID {
                    Text(AppLocalization.string("macOS 15 may hide the Wi-Fi SSID unless Location Services permission is granted, or you can match by router gateway or subnet CIDR instead."))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: AetherVisual.s2) {
                    Picker(AppLocalization.string("Action"), selection: $selectedAction) {
                        ForEach(availableActions, id: \.self) { action in
                            Text(actionTitle(action)).tag(action)
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 160, maxWidth: 240, alignment: .leading)
                    .accessibilityIdentifier("network-automation-action-picker")

                    Spacer(minLength: AetherVisual.s2)

                    Button(AppLocalization.string("Add")) {
                        addRule()
                    }
                    .buttonStyle(.aetherGlassProminent(tier: .compact))
                    .disabled(!canAddRule)
                    .accessibilityIdentifier("network-automation-add-button")
                }
            }
            .onChange(of: tunnel.profiles) { _, _ in
                if !availableActions.contains(selectedAction) {
                    selectedAction = availableActions.first ?? .setRoutingMode(.direct)
                }
            }

            if let message = automation.networkAutomationMessage {
                AetherInlineMessage(text: message, isCompact: true)
            }

            let rules = automation.networkAutomationPreferences.rules
            ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
                HStack(spacing: AetherVisual.s3) {
                    Toggle(
                        isOn: Binding(
                            get: { rule.isEnabled },
                            set: { isOn in
                                automation.setNetworkRuleEnabled(id: rule.id, isEnabled: isOn)
                            }
                        )
                    ) { EmptyView() }
                    .toggleStyle(AetherCompactLiquidSwitchToggleStyle())
                    .labelsHidden()
                    .accessibilityLabel(Text(verbatim: triggerSummary(rule)))

                    HStack(spacing: AetherVisual.s2) {
                        Text(verbatim: triggerSummary(rule))
                            .font(.callout.monospaced())
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: "arrow.right")
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .accessibilityHidden(true)
                        Text(actionTitle(rule.action))
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: AetherVisual.s2)
                    Button {
                        automation.moveNetworkRule(id: rule.id, offset: -1)
                    } label: {
                        Image(systemName: "chevron.up")
                            .foregroundStyle(AetherVisual.secondaryText)
                    }
                    .buttonStyle(.borderless)
                    .disabled(index == 0)
                    .help(AppLocalization.string("Move up"))
                    .accessibilityLabel(AppLocalization.string("Move up"))
                    .accessibilityIdentifier("network-automation-move-up-\(index)")

                    Button {
                        automation.moveNetworkRule(id: rule.id, offset: 1)
                    } label: {
                        Image(systemName: "chevron.down")
                            .foregroundStyle(AetherVisual.secondaryText)
                    }
                    .buttonStyle(.borderless)
                    .disabled(index == rules.count - 1)
                    .help(AppLocalization.string("Move down"))
                    .accessibilityLabel(AppLocalization.string("Move down"))
                    .accessibilityIdentifier("network-automation-move-down-\(index)")

                    Button(role: .destructive) {
                        automation.removeNetworkRule(id: rule.id)
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(AetherVisual.secondaryText)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(AppLocalization.string("Delete"))
                }
            }
        }
        .onAppear {
            automation.refreshCurrentNetworkEnvironment()
        }
    }

    private var triggerPlaceholder: String {
        switch triggerKind {
        case .gatewayAddress:
            AppLocalization.string("e.g. 192.168.50.1")
        case .gatewaySubnetCIDR:
            AppLocalization.string("e.g. 192.168.50.0/24")
        case .wifiSSID:
            AppLocalization.string("e.g. Office-5G")
        case .ethernet:
            ""
        }
    }

    private func addRule() {
        let rule = NetworkAutomationRule(
            isEnabled: true,
            triggerKind: triggerKind,
            matchValue: triggerKind == .ethernet ? "" : triggerValue,
            action: selectedAction
        )
        if automation.addOrUpdateNetworkRule(rule) {
            triggerValue = ""
        }
    }

    private func triggerSummary(_ rule: NetworkAutomationRule) -> String {
        switch rule.triggerKind {
        case .ethernet:
            AppLocalization.string("Wired Ethernet")
        case .gatewayAddress:
            "\(AppLocalization.string("Gateway")) \(rule.matchValue)"
        case .gatewaySubnetCIDR:
            "\(AppLocalization.string("Subnet")) \(rule.matchValue)"
        case .wifiSSID:
            "Wi-Fi \(rule.matchValue)"
        }
    }

    private func actionTitle(_ action: NetworkAutomationAction) -> String {
        switch action {
        case .setRoutingMode(.rule):
            AppLocalization.string("Rule mode")
        case .setRoutingMode(.global):
            AppLocalization.string("Global mode")
        case .setRoutingMode(.direct):
            AppLocalization.string("Direct mode")
        case .connect:
            AppLocalization.string("Connect")
        case .disconnect:
            AppLocalization.string("Disconnect")
        case .setEngineMode(.transparent):
            AppLocalization.string("Engine: Transparent")
        case .setEngineMode(.tun):
            AppLocalization.string("Engine: TUN")
        case let .switchProfile(profileID):
            if let managed = tunnel.profiles.first(where: { $0.id == profileID }) {
                AppLocalization.format("Profile: %@", managed.profile.name)
            } else {
                AppLocalization.string("Switch profile")
            }
        }
    }
}

/// A loopback port typed in full. A stepper needed thousands of clicks to
/// move between common ports such as 7890 and 1080. The value is committed on
/// Return or when focus leaves; TunnelManager validates it and reports a bad
/// port, and the field then shows the port actually in effect.
struct LocalProxyPortField: View {
    let title: String.LocalizationValue
    let port: Int
    let identifier: String
    let commit: (Int) -> Void
    var onValidationError: ((String) -> Void)? = nil
    var onValidationCleared: (() -> Void)? = nil

    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: AetherVisual.s1) {
            Text(verbatim: "127.0.0.1:")
                .monospacedDigit()
                .foregroundStyle(AetherVisual.secondaryText)
            TextField(AppLocalization.string(title), text: $text)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(width: 64)
                .focused($isFocused)
                .onSubmit(apply)
                .accessibilityIdentifier(identifier)
        }
        .onAppear { text = String(port) }
        .onChange(of: port) { _, newPort in text = String(newPort) }
        .onChange(of: isFocused) { _, focused in
            if !focused { apply() }
        }
    }

    private func apply() {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let value = Int(trimmed) else {
            onValidationError?(
                AppLocalization.format(
                    "Port must be a number between %lld and %lld.",
                    Int64(LocalProxySettings.permittedPorts.lowerBound),
                    Int64(LocalProxySettings.permittedPorts.upperBound)
                )
            )
            text = String(port)
            return
        }
        onValidationCleared?()
        guard value != port else {
            text = String(port)
            return
        }
        commit(value)
        // A rejected port leaves `port` unchanged, so onChange never fires;
        // restore it here. An accepted one arrives through onChange.
        text = String(port)
    }
}

/// Holds a window's first focus so that no text field takes it on open.
/// Settings otherwise focused the bypass-rule field whenever Network opened,
/// and the form scrolled down to it past the engine and routing sections.
private struct InitialFocusAnchor: NSViewRepresentable {
    final class AnchorView: NSView {
        override var acceptsFirstResponder: Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.initialFirstResponder = self
            if window.firstResponder is NSText || window.firstResponder === window {
                window.makeFirstResponder(self)
            }
        }
    }

    func makeNSView(context: Context) -> AnchorView { AnchorView() }
    func updateNSView(_ view: AnchorView, context: Context) {}
}

private struct MainWindowRootHost<Content: View>: View {
    @Environment(\.openWindow) private var openWindow
    @ViewBuilder let content: Content

    var body: some View {
        content
            .onAppear {
                AppWindowManager.shared.openWindowAction = { [openWindow] in
                    openWindow(id: "main")
                }
            }
    }
}

private struct MenuBarStatusItemView: View, Equatable {
    let iconController: AppMenuBarIconController
    let trafficController: MenuBarTrafficController
    let isConnected: Bool
    let hasUpdate: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isConnected == rhs.isConnected
            && lhs.hasUpdate == rhs.hasUpdate
            && lhs.iconController === rhs.iconController
            && lhs.trafficController === rhs.trafficController
    }

    var body: some View {
        MenuBarStatusItemImage(
            iconController: iconController,
            trafficController: trafficController,
            isConnected: isConnected,
            hasUpdate: hasUpdate
        )
    }
}

private struct MenuBarStatusItemImage: View {
    @ObservedObject var iconController: AppMenuBarIconController
    @ObservedObject var trafficController: MenuBarTrafficController
    let isConnected: Bool
    let hasUpdate: Bool

    var body: some View {
        Image(nsImage: trafficController.menuBarImage(
            symbol: iconController.currentSymbol(isConnected: isConnected),
            isConnected: isConnected,
            hasUpdate: hasUpdate
        ))
    }
}

private struct SettingsLANAddressRow: View {
    @ObservedObject var tunnel: TunnelManager
    @ObservedObject private var lanController = LANProxyServerController.shared

    var body: some View {
        let lanIP = lanController.currentLANIP
        let canReachOverLAN = tunnel.isConnected && lanIP != "127.0.0.1"
        let failureMessage = lanController.statusFailure.map {
            tunnel.localizedLANProxyStatusFailure($0)
        } ?? lanController.statusMessage
        LabeledContent(AppLocalization.string("LAN proxy")) {
            if let errorMessage = failureMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AetherReadableTint(color: .orange))
            } else if canReachOverLAN {
                AetherWrapPairLayout(horizontalGap: AetherVisual.s2, verticalGap: AetherVisual.s1, trailingWhenStacked: true) {
                    Text(verbatim: "\(lanIP):\(tunnel.localProxySettings.httpPort) · SOCKS5 :\(tunnel.localProxySettings.socksPort)")
                        .font(.callout.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                    LanCopyGuideButton(
                        guideText: tunnel.localProxySettings.localizedLANConfigurationGuide(lanIP: lanIP),
                        accessibilityIdentifier: "copy-lan-guide-button"
                    )
                    .fixedSize()
                }
            } else {
                Text(
                    tunnel.isConnected
                        ? AppLocalization.string("No active Wi-Fi or Ethernet address detected yet.")
                        : AppLocalization.string("LAN sharing is ready and activates when connected.")
                )
                .font(.caption)
                .foregroundStyle(AetherVisual.secondaryText)
            }
        }
    }
}

private struct SettingsLANSecuritySection: View {
    @ObservedObject var tunnel: TunnelManager
    @State private var authEnabled = false
    @State private var username = ""
    @State private var password = ""
    @State private var allowedCIDRsText = ""
    @State private var blockPrivateTargets = true

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            Toggle(
                AppLocalization.string("Require LAN proxy authentication (HTTP Basic / SOCKS5)"),
                isOn: $authEnabled
            )
            .toggleStyle(AetherCompactLiquidSwitchToggleStyle())
            .accessibilityIdentifier("lan-proxy-auth-toggle")

            if authEnabled {
                HStack(spacing: AetherVisual.s2) {
                    TextField(
                        AppLocalization.string("Username"),
                        text: $username
                    )
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("lan-proxy-auth-username")

                    SecureField(
                        AppLocalization.string("Password"),
                        text: $password
                    )
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("lan-proxy-auth-password")
                }
            }

            Toggle(
                AppLocalization.string("Block lateral access to private LAN / CGNAT / ULA targets"),
                isOn: $blockPrivateTargets
            )
            .toggleStyle(AetherCompactLiquidSwitchToggleStyle())
            .accessibilityIdentifier("lan-proxy-block-private-targets-toggle")

            VStack(alignment: .leading, spacing: AetherVisual.s1) {
                Text(AppLocalization.string("Allowed client IP / CIDR whitelist (comma-separated; empty allows private LAN)"))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                HStack(spacing: AetherVisual.s2) {
                    TextField(
                        AppLocalization.string("192.168.1.0/24, 10.0.0.5"),
                        text: $allowedCIDRsText
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
                    .accessibilityIdentifier("lan-proxy-allowed-cidrs-field")

                    Button(AppLocalization.string("Apply LAN Security")) {
                        let cidrs = allowedCIDRsText
                            .split(whereSeparator: { $0 == "," || $0 == "\n" })
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        tunnel.setLANProxySecuritySettings(
                            authenticationEnabled: authEnabled,
                            username: username,
                            password: password,
                            allowedClientCIDRs: cidrs,
                            blockPrivateTargets: blockPrivateTargets
                        )
                    }
                    .buttonStyle(.aetherGlassProminent(tier: .compact))
                    .accessibilityIdentifier("lan-proxy-security-apply-button")
                }
            }
        }
        .padding(.top, AetherVisual.s1)
        .onAppear {
            syncFromTunnel()
        }
        .onChange(of: tunnel.localProxySettings) { _, _ in
            syncFromTunnel()
        }
    }

    private func syncFromTunnel() {
        authEnabled = tunnel.localProxySettings.lanAuthenticationEnabled
        username = tunnel.localProxySettings.lanAuthenticationUsername
        password = tunnel.lanProxyPassword
        allowedCIDRsText = tunnel.localProxySettings.lanAllowedClientCIDRs.joined(separator: ", ")
        blockPrivateTargets = tunnel.localProxySettings.blockLANPrivateTargets
    }
}

private struct MenuBarIconSyncToggleRow<Content: View>: View {
    @ObservedObject private var menuBarIconController: AppMenuBarIconController
    @ViewBuilder let content: (AppMenuBarIconController) -> Content

    init(
        menuBarIconController: AppMenuBarIconController = .shared,
        @ViewBuilder content: @escaping (AppMenuBarIconController) -> Content
    ) {
        self.menuBarIconController = menuBarIconController
        self.content = content
    }

    var body: some View {
        content(menuBarIconController)
    }
}

private struct MenuBarIconPickerView: View {
    @ObservedObject var controller: AppMenuBarIconController
    let isConnected: Bool

    private let columns = [
        GridItem(.adaptive(minimum: 40, maximum: 44), spacing: AetherVisual.sCompact)
    ]

    var body: some View {
        HStack(alignment: .top, spacing: AetherVisual.s4) {
            VStack(spacing: AetherVisual.s2) {
                ZStack {
                    RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
                        .fill(AetherVisual.cardFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
                                .strokeBorder(AetherVisual.tintBorder(Color.secondary), lineWidth: 1)
                        )

                    Image(systemName: controller.currentSymbol(isConnected: isConnected))
                        .font(.largeTitle.weight(.medium))
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 44, height: 44)
                        .foregroundStyle(.primary)
                }
                .frame(width: 84, height: 84)

                Text(controller.currentIcon.localizedTitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(isConnected ? AppLocalization.string("Connected") : AppLocalization.string("Disconnected"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(isConnected ? AnyShapeStyle(AetherReadableTint(color: .green)) : AnyShapeStyle(AetherVisual.secondaryText))
                    .padding(.horizontal, AetherVisual.sCompact)
                    .padding(.vertical, AetherVisual.sMicro)
                    .background(isConnected ? AetherVisual.tintFill(.green) : AetherVisual.neutralFill, in: Capsule())
            }
            .frame(width: 96)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(currentAccessibilityLabel)

            LazyVGrid(columns: columns, spacing: AetherVisual.sCompact) {
                ForEach(AppMenuBarIconOption.allCases) { option in
                    MenuBarIconCell(
                        option: option,
                        isSelected: controller.currentIcon == option,
                        isConnected: isConnected,
                        action: {
                            withAnimation(AetherVisual.animation(AetherVisual.quickFade)) {
                                controller.select(option)
                            }
                        }
                    )
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(AppLocalization.string("Menu Bar"))
        }
        .padding(.vertical, AetherVisual.s1)
    }

    private var currentAccessibilityLabel: String {
        let prefix = AppLocalization.string("Current")
        return "\(prefix): \(controller.currentIcon.localizedTitle)"
    }
}

private struct MenuBarIconCell: View {
    let option: AppMenuBarIconOption
    let isSelected: Bool
    let isConnected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            cellContent
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(option.localizedTitle)
        .accessibilityLabel(option.localizedTitle)
        .accessibilityIdentifier("menu-bar-icon-\(option.rawValue)")
    }

    private var cellContent: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        return ZStack {
            shape
                .fill(backgroundFill)
                .overlay(shape.strokeBorder(isSelected ? AetherVisual.dynamicThemeAccent : Color.clear, lineWidth: 1.5))
            Image(systemName: option.symbol(isConnected: isConnected))
                .font(.body.weight(.medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(isSelected ? AetherReadableTint(color: AetherVisual.dynamicThemeAccent) : AetherReadableTint(color: .primary))
                .frame(width: 22, height: 22)
        }
        .frame(height: 38)
        .contentShape(Rectangle())
    }

    private var backgroundFill: Color {
        if isSelected {
            return AetherVisual.instrumentChipSelected
        }
        if isHovered {
            return AetherVisual.hoverFill
        }
        return AetherVisual.subtleFill
    }
}

private struct WindowTransparencySettingsSection: View {
    @ObservedObject private var controller: AppWindowTransparencyController
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var draftTransparency: Double
    @State private var isDraggingSlider = false
    @State private var lastLiveSyncTime: CFTimeInterval = 0

    init(controller: AppWindowTransparencyController = .shared) {
        self._controller = ObservedObject(wrappedValue: controller)
        self._draftTransparency = State(initialValue: controller.transparency)
    }

    private var displayedTransparency: Double {
        reduceTransparency ? 0.0 : (isDraggingSlider ? draftTransparency : controller.transparency)
    }

    private var activePercent: Int {
        Int((displayedTransparency * 100).rounded())
    }

    private var activeTier: AppWindowTransparencyTier {
        AppWindowTransparencyTier.tier(for: displayedTransparency)
    }

    private var isDisplayedDefault: Bool {
        abs(displayedTransparency - AppWindowTransparencyController.defaultTransparency) < 0.005
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                Text(AppLocalization.string("Window transparency"))
                Spacer(minLength: AetherVisual.s2)
                if !reduceTransparency && !isDisplayedDefault {
                    Button(AppLocalization.string("Reset")) {
                        draftTransparency = AppWindowTransparencyController.defaultTransparency
                        controller.resetToDefault()
                    }
                    .buttonStyle(.aetherGlassCapsule(tier: .inline))
                    .accessibilityIdentifier("window-transparency-reset-button")
                }
                Text(verbatim: "\(activeTier.localizedTitle) · \(activePercent)%")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(AetherVisual.secondaryText)
                    .aetherLiveValue()
                    .accessibilityIdentifier("window-transparency-value")
            }

            HStack(spacing: AetherVisual.s3) {
                Button {
                    draftTransparency = AppWindowTransparencyTier.solid.presetValue
                    controller.selectTier(.solid)
                } label: {
                    Image(systemName: "square.2.layers.3d.top.filled")
                        .font(.callout)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .frame(width: AetherVisual.s5, height: AetherVisual.s5)
                }
                .buttonStyle(.aetherInteractiveRow)
                .disabled(reduceTransparency)
                .help(AppWindowTransparencyTier.solid.localizedTitle)
                .accessibilityLabel(AppWindowTransparencyTier.solid.localizedTitle)

                AetherLensSlider(
                    value: Binding(
                        get: { reduceTransparency ? 0.0 : draftTransparency },
                        set: { newValue in
                            let clamped = AppWindowTransparencyController.clamped(newValue)
                            draftTransparency = clamped
                            let now = CACurrentMediaTime()
                            let atEdge = clamped <= 0.001 || clamped >= 0.999
                            if !isDraggingSlider || atEdge || now - lastLiveSyncTime >= 0.03 {
                                lastLiveSyncTime = now
                                controller.setTransparencyInteractive(clamped)
                            }
                        }
                    ),
                    in: AppWindowTransparencyController.range,
                    step: 0.01,
                    usesMonochromeTrack: true,
                    accessibilityLabel: AppLocalization.string("Window transparency"),
                    accessibilityIdentifier: "window-transparency-slider",
                    onEditingChanged: { editing in
                        isDraggingSlider = editing
                        if !editing {
                            controller.setTransparencyInteractive(draftTransparency)
                            controller.commitTransparency()
                        }
                    }
                )
                .disabled(reduceTransparency)

                Button {
                    draftTransparency = AppWindowTransparencyTier.ultraClear.presetValue
                    controller.selectTier(.ultraClear)
                } label: {
                    Image(systemName: "square.on.square")
                        .font(.callout)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .frame(width: AetherVisual.s5, height: AetherVisual.s5)
                }
                .buttonStyle(.aetherInteractiveRow)
                .disabled(reduceTransparency)
                .help(AppWindowTransparencyTier.ultraClear.localizedTitle)
                .accessibilityLabel(AppWindowTransparencyTier.ultraClear.localizedTitle)
            }

            HStack(spacing: AetherVisual.s2) {
                ForEach(AppWindowTransparencyTier.allCases) { tier in
                    let isSelected = !reduceTransparency && activeTier == tier
                    WindowTransparencyTierChipButton(
                        title: tier.localizedTitle,
                        isSelected: isSelected,
                        isDisabled: reduceTransparency,
                        identifier: "window-transparency-tier-\(tier.rawValue)"
                    ) {
                        draftTransparency = tier.presetValue
                        controller.selectTier(tier)
                    }
                }
            }

            Text(
                reduceTransparency
                    ? AppLocalization.string("System Reduce Transparency is enabled; windows stay solid.")
                    : AppLocalization.string("Adjusts glass translucency across windows and panels independently of window atmosphere.")
            )
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, AetherVisual.s1)
        .onChange(of: controller.transparency) { _, newValue in
            guard !isDraggingSlider else { return }
            if abs(draftTransparency - newValue) > 0.0005 {
                draftTransparency = newValue
            }
        }
    }
}

private struct WindowTransparencyTierChipButton: View {
    let title: String
    let isSelected: Bool
    let isDisabled: Bool
    let identifier: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        Button(action: action) {
            Text(verbatim: title)
                .font(.caption.weight(isSelected ? .semibold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .foregroundStyle(
                    isSelected
                        ? AnyShapeStyle(Color.primary)
                        : (isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, AetherVisual.s1)
                .background(
                    isSelected
                        ? AetherVisual.instrumentChipSelected
                        : (isHovered ? AetherVisual.interactiveRowHoverFill : AetherVisual.instrumentChipTrack),
                    in: shape
                )
                .overlay {
                    shape.strokeBorder(
                        isSelected
                            ? AetherVisual.instrumentChipSelectedStroke
                            : (isHovered ? AetherVisual.interactiveRowHoverStroke : Color.clear),
                        lineWidth: 0.5
                    )
                }
                .contentShape(shape)
        }
        .buttonStyle(.aetherPressable)
        .disabled(isDisabled)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

private struct ColorStudySettingsSection: View {
    @ObservedObject private var controller: AppAtmosphereController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(controller: AppAtmosphereController = .shared) {
        self._controller = ObservedObject(wrappedValue: controller)
    }

    private var activePercent: Int {
        Int((controller.intensity * 100.0).rounded())
    }

    private var statusSummaryText: String {
        if controller.style == .classic {
            return controller.style.localizedTitle
        }
        return "\(controller.style.localizedTitle) · \(activePercent)%"
    }

    private static let swatchColumns: [GridItem] = Array(
        repeating: GridItem(.flexible(minimum: 0), spacing: AetherVisual.s2),
        count: 5
    )

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                Text(AppLocalization.string("Color study"))
                Spacer(minLength: AetherVisual.s2)
                if !controller.isDefault {
                    Button(AppLocalization.string("Reset")) {
                        controller.resetToDefault()
                    }
                    .buttonStyle(.aetherGlassCapsule(tier: .inline))
                    .accessibilityIdentifier("color-study-reset-button")
                }
                Text(verbatim: statusSummaryText)
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(AetherVisual.secondaryText)
                    .aetherLiveValue()
                    .accessibilityIdentifier("color-study-active-value")
            }

            AetherColorStudyPreviewCard(
                style: controller.style,
                position: controller.intensity,
                isMotionEnabled: controller.isMotionEnabled
            ) { scrubbed in
                controller.setIntensity(scrubbed)
            }

            ClassicDefaultThemeRowButton(
                isSelected: controller.style == .classic
            ) {
                controller.select(.classic)
            }

            LazyVGrid(columns: Self.swatchColumns, spacing: AetherVisual.s2) {
                ForEach(AppAtmosphereStyle.spectrumStudies) { item in
                    ColorStudySwatchTile(
                        style: item,
                        isSelected: controller.style == item
                    ) {
                        controller.select(item)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(AppLocalization.string("Color study"))

            if controller.style.isSpectrumTheme {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    HStack(spacing: AetherVisual.s3) {
                        Button {
                            controller.selectPhase(.obsidian)
                        } label: {
                            Image(systemName: "circle.lefthalf.filled")
                                .font(.callout)
                                .foregroundStyle(AetherVisual.secondaryText)
                                .frame(width: AetherVisual.s5, height: AetherVisual.s5)
                        }
                        .buttonStyle(.aetherInteractiveRow)
                        .help(AppColorStudySpectrumPhase.obsidian.localizedTitle)
                        .accessibilityLabel(AppColorStudySpectrumPhase.obsidian.localizedTitle)

                        AetherLensSlider(
                            value: Binding(
                                get: { controller.intensity },
                                set: { controller.setIntensity($0) }
                            ),
                            in: AppAtmosphereController.intensityRange,
                            step: 0.01,
                            usesMonochromeTrack: true,
                            accessibilityLabel: AppLocalization.string("Color spectrum position"),
                            accessibilityIdentifier: "color-study-spectrum-slider"
                        )

                        Button {
                            controller.selectPhase(.silk)
                        } label: {
                            Image(systemName: "rays")
                                .font(.callout)
                                .foregroundStyle(AetherVisual.secondaryText)
                                .frame(width: AetherVisual.s5, height: AetherVisual.s5)
                        }
                        .buttonStyle(.aetherInteractiveRow)
                        .help(AppColorStudySpectrumPhase.silk.localizedTitle)
                        .accessibilityLabel(AppColorStudySpectrumPhase.silk.localizedTitle)
                    }

                    HStack(spacing: AetherVisual.s2) {
                        ForEach(AppColorStudySpectrumPhase.allCases) { phase in
                            let pct = Int((phase.presetPosition * 100.0).rounded())
                            WindowTransparencyTierChipButton(
                                title: "\(pct)% \(phase.localizedTitle)",
                                isSelected: controller.phase == phase,
                                isDisabled: false,
                                identifier: "color-study-phase-\(phase.rawValue)"
                            ) {
                                controller.selectPhase(phase)
                            }
                            .help(phase.localizedDetail)
                        }
                    }

                    Toggle(
                        AppLocalization.string("Living spectrum light motion"),
                        isOn: Binding(
                            get: { !reduceMotion && controller.isMotionEnabled },
                            set: { controller.setMotionEnabled($0) }
                        )
                    )
                    .disabled(reduceMotion)
                    .padding(.top, AetherVisual.s1)
                    .accessibilityIdentifier("color-study-living-motion-toggle")
                }
            }

            Text(
                controller.style == .classic
                    ? AppLocalization.string(
                        "Keeps the original pure gallery white and obsidian black theme. Select any Color Study above to enable living fluted light and 0%–100% spectrum shifting."
                    )
                    : AppLocalization.string(
                        "Drag across the preview card or slider to shift each four-tier palette from deep mineral obsidian through core pigment to luminous silk mist."
                    )
            )
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, AetherVisual.s1)
    }
}

private struct ClassicDefaultThemeRowButton: View {
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        let barShape = RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
        let classic = AppAtmosphereStyle.classic

        Button(action: action) {
            HStack(spacing: AetherVisual.s3) {
                HStack(spacing: 0) {
                    ForEach(Array(classic.tierList.enumerated()), id: \.offset) { _, tierRGB in
                        Rectangle()
                            .fill(tierRGB.color())
                    }
                }
                .frame(width: AetherVisual.s6 * 2, height: AetherVisual.colorStudySwatchBarHeight)
                .clipShape(barShape)
                .overlay {
                    barShape.strokeBorder(
                        AetherSRGB(r: 0, g: 0, b: 0).color(opacity: 0.14),
                        lineWidth: 0.5
                    )
                }

                VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                    Text(verbatim: classic.localizedTitle)
                        .font(.callout.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(verbatim: classic.localizedSubtitle)
                        .font(.caption2)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: AetherVisual.s2)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(AetherVisual.instrumentInkPrimary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, AetherVisual.s3)
            .padding(.vertical, AetherVisual.s2)
            .background(
                isSelected
                    ? AetherVisual.instrumentChipSelected
                    : (isHovered ? AetherVisual.interactiveRowHoverFill : AetherVisual.instrumentChipTrack),
                in: shape
            )
            .overlay {
                shape.strokeBorder(
                    isSelected
                        ? AetherVisual.instrumentInkPrimary
                        : (isHovered ? AetherVisual.interactiveRowHoverStroke : AetherVisual.subtleHairlineStroke),
                    lineWidth: isSelected ? 1.25 : 0.5
                )
            }
            .contentShape(shape)
        }
        .buttonStyle(.aetherPressable)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("color-study-tile-classic")
    }
}

private struct ColorStudySwatchTile: View {
    let style: AppAtmosphereStyle
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let tileShape = RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        let barShape = RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)

        Button(action: action) {
            VStack(alignment: .leading, spacing: AetherVisual.sCompact) {
                HStack(spacing: 0) {
                    ForEach(Array(style.tierList.enumerated()), id: \.offset) { _, tierRGB in
                        Rectangle()
                            .fill(tierRGB.color())
                    }
                }
                .frame(height: AetherVisual.colorStudySwatchBarHeight)
                .clipShape(barShape)
                .overlay {
                    barShape.strokeBorder(
                        AetherSRGB(r: 0, g: 0, b: 0).color(opacity: 0.12),
                        lineWidth: 0.5
                    )
                }

                HStack(spacing: AetherVisual.s1) {
                    Text(verbatim: style.studyNumber)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AetherVisual.tertiaryText)
                    Spacer(minLength: 0)
                    if isSelected {
                        Circle()
                            .fill(AetherVisual.instrumentInkPrimary)
                            .frame(width: AetherVisual.sCompact, height: AetherVisual.sCompact)
                    }
                }

                Text(verbatim: style.localizedTitle)
                    .font(.caption2.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                    .lineLimit(1)
                    .minimumScaleFactor(0.70)
            }
            .padding(.horizontal, AetherVisual.sCompact)
            .padding(.vertical, AetherVisual.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected
                    ? AetherVisual.instrumentChipSelected
                    : (isHovered ? AetherVisual.interactiveRowHoverFill : AetherVisual.instrumentChipTrack),
                in: tileShape
            )
            .overlay {
                tileShape.strokeBorder(
                    isSelected
                        ? AetherVisual.instrumentInkPrimary
                        : (isHovered ? AetherVisual.interactiveRowHoverStroke : AetherVisual.subtleHairlineStroke),
                    lineWidth: isSelected ? 1.25 : 0.5
                )
            }
            .contentShape(tileShape)
        }
        .buttonStyle(.aetherPressable)
        .onHover { isHovered = $0 }
        .help(Text(verbatim: "\(style.localizedTitle) — \(style.localizedSubtitle)"))
        .accessibilityLabel(Text(verbatim: style.localizedTitle))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("color-study-tile-\(style.rawValue)")
    }
}

