import AppKit
import AetherRouteKit
import SwiftUI
import UniformTypeIdentifiers

enum AppSection: String, CaseIterable, Identifiable {
    case overview
    case proxies
    case profiles
    case connections
    case rules
    case dns
    case logs

    var id: Self { self }

    var title: String {
        switch self {
        case .overview: AppLocalization.string("Overview")
        case .proxies: AppLocalization.string("Proxies")
        case .profiles: AppLocalization.string("Profiles")
        case .connections: AppLocalization.string("Connections")
        case .rules: AppLocalization.string("Rules")
        case .dns: AppLocalization.string("DNS")
        case .logs: AppLocalization.string("Logs")
        }
    }

    var subtitle: String {
        switch self {
        case .overview: AppLocalization.string("Connection health and the active route.")
        case .proxies: AppLocalization.string("Choose an exit node and see which one is fastest.")
        case .profiles: AppLocalization.string("Manage local and subscribed configurations.")
        case .connections: AppLocalization.string("Review the current session and available telemetry.")
        case .rules: AppLocalization.string("Inspect ordered routing decisions and targets.")
        case .dns: AppLocalization.string("How domain names are turned into addresses.")
        case .logs: AppLocalization.string("Stream live application and proxy engine logs.")
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.67percent"
        case .proxies: "globe"
        case .profiles: "doc.text"
        case .connections: "arrow.left.arrow.right"
        case .rules: "list.bullet"
        case .dns: "server.rack"
        case .logs: "text.alignleft"
        }
    }

    /// The sidebar tile colour, one per page as in System Settings.
    var tileColor: Color {
        switch self {
        case .overview: .blue
        case .proxies: .indigo
        case .profiles: .orange
        case .connections: .green
        case .rules: .purple
        case .dns: .teal
        case .logs: .cyan
        }
    }

    var keyboardShortcut: KeyEquivalent {
        switch self {
        case .overview: "1"
        case .proxies: "2"
        case .profiles: "3"
        case .connections: "4"
        case .rules: "5"
        case .dns: "6"
        case .logs: "7"
        }
    }
}

extension Notification.Name {
    static let aetherRouteNavigateToSettings = Notification.Name("com.aetherroute.desktop.navigate-to-settings")
    static let togglePageSidebar = Notification.Name("AetherRoute.togglePageSidebar")
    static let pageKeyboardNavigation = Notification.Name("AetherRoute.pageKeyboardNavigation")
    static let aetherRouteNavigateToSection = Notification.Name(
        "com.aetherroute.desktop.navigate-to-section"
    )
}

extension RoutingMode {
    var localizedTitle: String {
        switch self {
        case .rule: AppLocalization.string("Rule")
        case .global: AppLocalization.string("Global")
        case .direct: AppLocalization.string("Direct")
        }
    }

    /// What the mode does, short enough to sit beside its heading.
    var shortHint: String {
        switch self {
        case .rule: AppLocalization.string("Split by rules")
        case .global: AppLocalization.string("Everything through the proxy")
        case .direct: AppLocalization.string("Everything connects directly")
        }
    }

    var symbol: String {
        switch self {
        case .rule: "arrow.triangle.branch"
        case .global: "globe.americas.fill"
        case .direct: "bolt.fill"
        }
    }
}

extension NetworkEngineMode {
    /// What the engine does, short enough to sit beside its heading.
    var shortHint: String {
        switch self {
        case .transparent: AppLocalization.string("Forwards each app's connections")
#if AETHERROUTE_INDEPENDENT
        case .tun: AppLocalization.string("Virtual interface takes all traffic")
#endif
        }
    }
}


@MainActor
final class DNSPageDraftState: ObservableObject {
    @Published var showsAdvancedDNS = false
    @Published var newHostDomain = ""
    @Published var newHostIP = ""
    @Published var hostOverrideErrorMessage: String?
    @Published var editingHostID: UUID?
    @Published var editingHostDomain = ""
    @Published var editingHostIP = ""
    @Published var lookupQuery = ""
    @Published var lookupReport: DNSLookupReport?
    @Published var fakeIPReverseLookup: FakeIPReverseLookupState?
    @Published var hasAttemptedLookup = false
    @Published var diagnosticReport: NetworkDiagnosticReport?
    @Published var simHostInput = ""
    @Published var simIPInput = ""
    @Published var simPortInput = "443"
    @Published var simNetwork: RouteTraceNetwork = .tcp
    @Published var simProcessPathInput = ""
    @Published var simTraceResult: RouteTraceResult?
    @Published var simValidationError: String?
    @Published var recentQueryFilter: DNSRecentQueryFilter = .all
    @Published var pendingRuleTesterContextNonce: UUID? = nil

    func resetForProfileChange() {
        lookupReport = nil
        fakeIPReverseLookup = nil
        hasAttemptedLookup = false
        diagnosticReport = nil
        editingHostID = nil
        editingHostDomain = ""
        editingHostIP = ""
        hostOverrideErrorMessage = nil
        simHostInput = ""
        simIPInput = ""
        simPortInput = "443"
        simProcessPathInput = ""
        simValidationError = nil
        simTraceResult = nil
    }
}

@MainActor
final class ConnectionsPageDraftState: ObservableObject {
    @Published var filter: ConnectionOutletFilter = .all
    @Published var sort: ConnectionSort = .traffic
    @Published var searchText = ""
    @Published var pausedConnections: [ConnectionTelemetry]?
    @Published var pausedAt: Date?
    @Published var recentlyClosedFrozenAt: Date?
    @Published var groupsByApp = false
    @Published var groupingDimension: ConnectionTrafficDimension?
    @Published var showsRecentlyClosed = false
    @Published var appFilter: ConnectionsAppFilter?
    @Published var dimensionFilter: ConnectionsDimensionFilter?
    @Published var transportFilter: NetworkTelemetryTransport? = nil
    @Published var ruleFilter: String? = nil
    @Published var selectedConnectionID: ConnectionTableItem.ID?
    @Published var selectedConnectionIDs: Set<ConnectionTableItem.ID> = []
    @Published var selectedAppKey: ConnectionAppRow.ID?
    @Published var selectedDimensionKey: ConnectionTrafficEntry.ID?

    func resetForDisconnect() {
        pausedConnections = nil
        pausedAt = nil
        selectedConnectionIDs.removeAll()
        ruleFilter = nil
        showsRecentlyClosed = false
        recentlyClosedFrozenAt = nil
        groupsByApp = false
        appFilter = nil
        dimensionFilter = nil
        groupingDimension = nil
    }
}

@MainActor
final class PageSessionDraftStore {
    let dns = DNSPageDraftState()
    let connections = ConnectionsPageDraftState()

    func resetForProfileChange() {
        dns.resetForProfileChange()
    }

    func resetForDisconnect() {
        connections.resetForDisconnect()
    }
}

private struct PageSessionDraftStoreKey: EnvironmentKey {
    static let defaultValue: PageSessionDraftStore? = nil
}

private struct PageActiveKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var aetherPageActive: Bool {
        get { self[PageActiveKey.self] }
        set { self[PageActiveKey.self] = newValue }
    }

    var pageSessionDrafts: PageSessionDraftStore? {
        get { self[PageSessionDraftStoreKey.self] }
        set { self[PageSessionDraftStoreKey.self] = newValue }
    }
}

struct ContentView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @EnvironmentObject private var language: AppLanguageController
    @ObservedObject private var appearance = AppAppearanceController.shared
    @ObservedObject private var windowManager = AppWindowManager.shared
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.accessibilityEnabled) private var accessibilityEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var keyboardNavigation = false
    @State private var visitedSections: Set<AppSection> = [.overview]
    @State private var selectedSection: AppSection? = .overview
    @State private var isCommandPalettePresented = false
    @State private var requestCloseAll = false
    @State private var pageDrafts = PageSessionDraftStore()
    @AppStorage(SparkleUpdaterController.dismissedUpdateVersionKey)
    private var dismissedUpdateVersion: String = ""
    @ObservedObject private var updater = SparkleUpdaterController.shared

    private enum RootAlert: Identifiable {
        case controlURL(TunnelManager.PendingControlURLRequest)
        case externalFileImport(URL)
        case subscriptionLinkError(String)

        var id: String {
            switch self {
            case .controlURL(let request): "control:\(request.id.uuidString)"
            case .externalFileImport(let url): "file:\(url.path)"
            case .subscriptionLinkError(let message): "error:\(message)"
            }
        }

        var title: String {
            switch self {
            case .controlURL: AppLocalization.string("Confirm External URL Command")
            case .externalFileImport: AppLocalization.string("Confirm Profile Import")
            case .subscriptionLinkError: AppLocalization.string("Cannot Open Subscription Link")
            }
        }
    }

    private var activeRootAlert: RootAlert? {
        if let message = tunnel.externalSubscriptionLinkError {
            return .subscriptionLinkError(message)
        }
        if let request = tunnel.pendingControlURLRequest {
            return .controlURL(request)
        }
        if let fileURL = tunnel.pendingExternalFileImportURL {
            return .externalFileImport(fileURL)
        }
        return nil
    }

    @ViewBuilder
    private var externalArchiveImportSheet: some View {
        if let archiveURL = tunnel.pendingExternalArchiveURL {
            ProfileArchivePasswordSheet(
                mode: .import,
                failureMessage: { tunnel.profileMessageIsError ? tunnel.profileMessage : nil }
            ) { password in
                let ok = await tunnel.importPortableArchive(
                    from: archiveURL,
                    password: password
                )
                if ok {
                    tunnel.cancelPendingExternalArchiveImport()
                }
                return ok
            }
        }
    }

    private func dismissActiveRootAlert() {
        switch activeRootAlert {
        case .controlURL:
            tunnel.cancelPendingControlURLAction()
        case .externalFileImport:
            tunnel.cancelPendingExternalFileImport()
        case .subscriptionLinkError:
            tunnel.dismissExternalSubscriptionLinkError()
        case nil:
            break
        }
    }

    var body: some View {
        let _ = colorStudy
        Group {
            if tunnel.hasAcceptedPrivacyDisclosure && tunnel.isNetworkSetupRequired {
                ZStack {
                    AetherWindowFrostedBackdropView()
                        .ignoresSafeArea()
                    NetworkSetupView(isOnboarding: true)
                        .environmentObject(tunnel)
                }
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            } else if tunnel.hasAcceptedPrivacyDisclosure {
                applicationContent
                    // Any visible page keeps a 10 s traffic history, so the
                    // Overview waveform is already drawn when you switch back
                    // instead of "collecting samples" for several seconds.
                    .backgroundTelemetryDemand(source: "main-window")
                    .task { await tunnel.prepare() }
                    .disabled(isCommandPalettePresented)
                    .accessibilityHidden(isCommandPalettePresented)
                    .transition(.opacity)
            } else {
                ZStack {
                    AetherWindowFrostedBackdropView()
                        .ignoresSafeArea()
                    PrivacyDisclosureView(isOnboarding: true)
                        .environmentObject(tunnel)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppLocalization.string("AetherRoute application content"))
        .accessibilityIdentifier("aetherroute-semantic-root")
        .frame(minWidth: AetherVisual.windowMinWidth, minHeight: AetherVisual.windowMinHeight)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The content layer stays opaque, as Apple's guidelines ask: glass
        // belongs to the sidebar, cards and controls floating above it, and
        // secondary text then keeps its contrast whatever the desktop shows.
        .animation(AetherVisual.animation(AetherVisual.panelSpring, reduceMotion: reduceMotion), value: tunnel.isNetworkSetupRequired)
        .animation(AetherVisual.animation(AetherVisual.panelSpring, reduceMotion: reduceMotion), value: tunnel.hasAcceptedPrivacyDisclosure)
        .environment(\.locale, language.locale)
        .environment(\.aetherMainWindowVisible, windowManager.isMainWindowVisible)
        .preferredColorScheme(uiReviewColorScheme ?? appearance.preference.colorScheme)
        .environment(\.dynamicTypeSize, effectiveDynamicTypeSize)
        .overlay(alignment: .topLeading) {
            WindowChromeSynchronizer(
                title: "AetherRoute",
                showsTitle: false,
                isMainWindow: true,
                usesNativeToolbar: true
            )
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: .aetherRouteNavigateToSection
            )
        ) { notification in
            guard tunnel.hasAcceptedPrivacyDisclosure,
                  !tunnel.isNetworkSetupRequired,
                  let rawValue = notification.object as? String,
                  let section = AppSection(rawValue: rawValue)
            else { return }
            if isCommandPalettePresented {
                isCommandPalettePresented = false
            }
            selectSection(section)
        }
        .sheet(
            item: Binding(
                get: { tunnel.pendingExternalSubscription },
                set: { request in
                    if request == nil, tunnel.pendingExternalSubscription != nil {
                        tunnel.cancelExternalSubscriptionImport()
                    }
                }
            )
        ) { request in
            ExternalSubscriptionConfirmationSheet(request: request)
                .environmentObject(tunnel)
        }
        .sheet(
            isPresented: Binding(
                get: { tunnel.pendingExternalArchiveURL != nil },
                set: { isPresented in
                    if !isPresented {
                        tunnel.cancelPendingExternalArchiveImport()
                    }
                }
            )
        ) {
            externalArchiveImportSheet
        }
        .overlay(alignment: .top) {
            if isCommandPalettePresented && tunnel.hasAcceptedPrivacyDisclosure && !tunnel.isNetworkSetupRequired {
                ZStack(alignment: .top) {
                    AetherVisual.scrimFill
                        .ignoresSafeArea()
                        .onTapGesture { isCommandPalettePresented = false }
                        .transition(.opacity)
                    CommandPaletteView(
                        navigate: { selectSection($0) },
                        dismiss: { isCommandPalettePresented = false }
                    )
                    .environmentObject(tunnel)
                    .padding(.top, AetherVisual.overlayTopInset)
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                }
            }
        }
        .animation(AetherVisual.animation(AetherVisual.panelSpring, reduceMotion: reduceMotion), value: isCommandPalettePresented)
        .confirmClosingConnections($requestCloseAll, tunnel: tunnel)
        .onReceive(NotificationCenter.default.publisher(for: .requestCloseAllConnections)) { _ in
            requestCloseAll = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .aetherRouteToggleCommandPalette)) { _ in
            guard tunnel.hasAcceptedPrivacyDisclosure, !tunnel.isNetworkSetupRequired else { return }
            isCommandPalettePresented.toggle()
        }
        .onChange(of: tunnel.isNetworkSetupRequired) { _, required in
            if required {
                isCommandPalettePresented = false
            }
        }
        .alert(
            activeRootAlert?.title ?? "",
            isPresented: Binding(
                get: { activeRootAlert != nil },
                set: { isPresented in
                    if !isPresented {
                        dismissActiveRootAlert()
                    }
                }
            ),
            presenting: activeRootAlert
        ) { alert in
            switch alert {
            case .controlURL:
                Button(AppLocalization.string("Allow")) {
                    tunnel.confirmPendingControlURLAction()
                }
                Button(AppLocalization.string("Cancel"), role: .cancel) {
                    tunnel.cancelPendingControlURLAction()
                }
            case .externalFileImport:
                Button(AppLocalization.string("Import")) {
                    tunnel.confirmPendingExternalFileImport()
                }
                Button(AppLocalization.string("Cancel"), role: .cancel) {
                    tunnel.cancelPendingExternalFileImport()
                }
            case .subscriptionLinkError:
                Button(AppLocalization.string("OK"), role: .cancel) {
                    tunnel.dismissExternalSubscriptionLinkError()
                }
            }
        } message: { alert in
            switch alert {
            case let .controlURL(pending):
                Text(
                    AppLocalization.format(
                        "An external link (%@) requested changing your connection state without an automation token. Allow this action?",
                        pending.url.host ?? "aetherroute"
                    )
                )
            case let .externalFileImport(fileURL):
                Text(
                    AppLocalization.format(
                        "Import \"%@\" into your profile library? Existing active profiles will not be replaced automatically.",
                        fileURL.lastPathComponent
                    )
                )
            case let .subscriptionLinkError(message):
                Text(message)
            }
        }
        .task {
#if AETHERROUTE_PERFORMANCE_MEASUREMENT
            if ProcessInfo.processInfo.environment[
                "AETHERROUTE_PERFORMANCE_MEASUREMENT_SURFACE"
            ] == "menu-bar" {
                await Task.yield()
                NSApplication.shared.windows.forEach { window in
                    window.close()
                }
            }
#endif
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
            if let requestedSection = ProcessInfo.processInfo.environment[
                "AETHERROUTE_UI_REVIEW_SECTION"
            ].flatMap(AppSection.init(rawValue:)) {
                selectSection(requestedSection)
            }
            if ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_PALETTE"] == "1",
               tunnel.hasAcceptedPrivacyDisclosure,
               !tunnel.isNetworkSetupRequired {
                isCommandPalettePresented = true
            }
            if let link = ProcessInfo.processInfo.environment[
                "AETHERROUTE_UI_REVIEW_EXTERNAL_SUBSCRIPTION"
            ].flatMap(URL.init(string:)) {
                tunnel.handleExternalURL(link)
            }
            await configureUIReviewWindowIfRequested()
            if let settingsTab = ProcessInfo.processInfo.environment[
                "AETHERROUTE_UI_REVIEW_SETTINGS_TAB"
            ], settingsTab != "-" {
                openSettings()
            }
#endif
#if AETHERROUTE_UI_RESPONSIVENESS
            if let seconds = ProcessInfo.processInfo.environment[
                "AETHERROUTE_UI_RESPONSIVENESS_AUTOCYCLE_SECONDS"
            ].flatMap(Double.init), seconds > 0 {
                await cycleSectionsForResponsiveness(seconds: seconds)
            }
#endif
        }
    }

#if AETHERROUTE_UI_RESPONSIVENESS
    /// Measurement builds only: switches pages on a fixed beat so the
    /// probe can time navigation on a Mac where the XCUITest runner cannot
    /// run the gate (its sandbox cannot write evidence there), then quits.
    private func cycleSectionsForResponsiveness(seconds: Double) async {
        // AETHERROUTE_UI_RESPONSIVENESS_AUTOCYCLE_SECTIONS=overview,dns
        // narrows the cycle to the pages being profiled.
        let requested = ProcessInfo.processInfo.environment[
            "AETHERROUTE_UI_RESPONSIVENESS_AUTOCYCLE_SECTIONS"
        ]?.split(separator: ",").compactMap { AppSection(rawValue: String($0)) } ?? []
        let sections = requested.isEmpty ? Array(AppSection.allCases.reversed()) : requested
        UIResponsivenessProbe.setWarmup(true)
        try? await Task.sleep(for: .seconds(1))
        for _ in 0..<2 {
            for section in sections {
                selectSection(section)
                try? await Task.sleep(for: .milliseconds(350))
            }
        }
        UIResponsivenessProbe.setWarmup(false)
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            for section in sections {
                selectSection(section)
                try? await Task.sleep(for: .milliseconds(700))
            }
        }
        try? await Task.sleep(for: .seconds(1))
        NSApplication.shared.terminate(nil)
    }
#endif

    private var applicationContent: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebar
                .accessibilityElement(children: .contain)
                .accessibilityLabel(AppLocalization.string("Primary navigation"))
                .accessibilityIdentifier("aetherroute-primary-navigation")
                // Resizable within reason, as in Mail and Finder.
                .navigationSplitViewColumnWidth(
                    min: AetherVisual.sidebarMinWidth,
                    ideal: AetherVisual.sidebarWidth,
                    max: AetherVisual.sidebarMaxWidth
                )
        } detail: {
            // No label or identifier of its own: every page's root is a scroll
            // view, and wrapper modifiers landed on it and replaced the page's
            // identifier ("overview-page", "rules-page", …).
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .onReceive(NotificationCenter.default.publisher(for: .togglePageSidebar)) { _ in
            columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
        }
        // The toolbar holds only the sidebar button; without its own
        // background the pages run to the top edge and the button floats
        // in glass above them, instead of an empty bar across the window.
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppLocalization.string("Primary navigation and content"))
        .accessibilityIdentifier("aetherroute-navigation-split")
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


    private var effectiveDynamicTypeSize: DynamicTypeSize {
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        ProcessInfo.processInfo.environment[
            "AETHERROUTE_UI_REVIEW_TEXT_SIZE"
        ] == "expanded" ? .xxxLarge : dynamicTypeSize
#else
        dynamicTypeSize
#endif
    }

#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
    @MainActor
    private func configureUIReviewWindowIfRequested() async {
        guard let requestedSize = ProcessInfo.processInfo.environment[
            "AETHERROUTE_UI_REVIEW_WINDOW"
        ] else { return }
        let dimensions = requestedSize.split(separator: "x", maxSplits: 1)
        guard dimensions.count == 2,
              let width = Double(dimensions[0]),
              let height = Double(dimensions[1]),
              width >= Double(AetherVisual.windowMinWidth),
              height >= Double(AetherVisual.windowMinHeight) else { return }

        await Task.yield()
        guard let window = NSApplication.shared.windows.first(where: { $0.isVisible })
        else { return }
        window.setContentSize(NSSize(width: width, height: height))
        if ProcessInfo.processInfo.environment[
            "AETHERROUTE_UI_REVIEW_WINDOW_POSITION"
        ] == "top-left",
           let visibleFrame = window.screen?.visibleFrame
                ?? NSScreen.main?.visibleFrame {
            window.setFrameTopLeftPoint(
                NSPoint(
                    x: visibleFrame.minX + 20,
                    y: visibleFrame.maxY - 20
                )
            )
        } else {
            window.center()
        }
    }

#endif

    @State private var isBrandHeaderHovered: Bool = false
    @State private var hoveredSection: AppSection?
    @State private var isSettingsHovered: Bool = false
    @State private var isVersionHovered: Bool = false

    private var sidebar: some View {
        let _ = language.preference
        return VStack(alignment: .leading, spacing: 0) {
            // 1. 顶部品牌与状态指示栏（点击返回概览）
            Button {
                selectSection(.overview)
            } label: {
                HStack(spacing: AetherVisual.sRow) {
                    SidebarBrandBadge(size: AetherVisual.sidebarBrandBadgeSize)

                    VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
                        Text(verbatim: "AetherRoute")
                            .font(.headline.weight(.bold))
                            .tracking(-0.3)
                            .foregroundStyle(.primary)

                        HStack(spacing: AetherVisual.s1) {
                            AetherStatusBeacon(
                                isConnected: tunnel.isConnected,
                                isConnecting: tunnel.state == .connecting || tunnel.state == .recovering || tunnel.isSwitchingNetworkEngine,
                                isFailed: tunnel.isFailed,
                                size: AetherVisual.statusDotSize
                            )
                            Text(tunnel.compactStatusTitle)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AetherVisual.secondaryText)
                                .lineLimit(1)
                                .contentTransition(.opacity)
                                .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: tunnel.compactStatusTitle)
                        }
                    }

                    Spacer()
                }
                .padding(.horizontal, AetherVisual.s3)
                .padding(.vertical, AetherVisual.s2)
                .aetherHoverHighlight(isHovered: isBrandHeaderHovered, cornerRadius: AetherVisual.cardRadius)
                .contentShape(RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous))
            }
            .buttonStyle(.aetherPressable)
            .onHover { isBrandHeaderHovered = $0 }
            .padding(.horizontal, AetherVisual.s1)
            .padding(.top, AetherVisual.s1)
            .padding(.bottom, AetherVisual.s1)
            .help(AppLocalization.string("Overview"))
            .accessibilityLabel(AppLocalization.string("Overview"))
            .accessibilityIdentifier("sidebar-brand-overview-button")

            AetherInstrumentHairline()
                .padding(.horizontal, AetherVisual.s3)
                .padding(.bottom, AetherVisual.s1)

            // 2. 核心导航列表（v4.0 单色线框 SF Symbols + 7pt 磨砂芯片选中态）
            ScrollView {
                VStack(spacing: AetherVisual.sMicro) {
                    ForEach(AppSection.allCases) { section in
                        let isSelected = selectedSection == section
                        let isRowHovered = hoveredSection == section && !isSelected
                        Button {
                            selectSection(section)
                        } label: {
                            HStack(spacing: AetherVisual.s2) {
                                AetherSidebarSymbol(symbol: section.symbol, isSelected: isSelected || isRowHovered)

                                Text(section.title)
                                    .font(.callout.weight(isSelected ? .semibold : .medium))
                                    .foregroundStyle((isSelected || isRowHovered) ? AnyShapeStyle(.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                                    .lineLimit(1)

                                Spacer(minLength: AetherVisual.s1)

                                navigationBadge(for: section)
                            }
                            .padding(.vertical, AetherVisual.s2)
                            .padding(.horizontal, AetherVisual.sRow)
                            .background(
                                isSelected
                                    ? AetherVisual.instrumentChipSelected
                                    : (isRowHovered ? AetherVisual.interactiveRowHoverFill : Color.clear),
                                in: RoundedRectangle(cornerRadius: AetherVisual.sidebarSelectionRadius, style: .continuous)
                            )
                            .overlay {
                                if isSelected || isRowHovered {
                                    RoundedRectangle(cornerRadius: AetherVisual.sidebarSelectionRadius, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? AetherVisual.instrumentChipSelectedStroke : AetherVisual.interactiveRowHoverStroke,
                                            lineWidth: 0.5
                                        )
                                }
                            }
                            .contentShape(RoundedRectangle(cornerRadius: AetherVisual.sidebarSelectionRadius, style: .continuous))
                        }
                        .buttonStyle(.aetherPressable)
                        .onHover { isHovered in
                            hoveredSection = isHovered ? section : (hoveredSection == section ? nil : hoveredSection)
                        }
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityIdentifier("primary-navigation-\(section.rawValue)")
                    }
                }
                .padding(.horizontal, AetherVisual.s2)
                .padding(.vertical, AetherVisual.s1)
            }
            .scrollIndicators(.hidden)

            // 3. 底部设置入口
            VStack(spacing: 0) {
                AetherInstrumentHairline()
                    .padding(.horizontal, AetherVisual.s3)

                AetherWrapPairLayout {
                    sidebarSettingsButton
                    sidebarVersionLabel
                }
                .padding(.horizontal, AetherVisual.s3)
                .padding(.vertical, AetherVisual.s1)
            }
            .padding(.bottom, AetherVisual.s2)
        }
        .padding(.horizontal, AetherVisual.s1)
        // No pane of our own: the system sidebar is already the floating
        // Liquid Glass pane of macOS 26 and follows the Liquid Glass and
        // Reduce Transparency settings. A second glass pane on top of it
        // read as a box inside a box.
    }

    private var sidebarVersionLabel: some View {
#if !AETHERROUTE_APP_STORE
        let canCheckForUpdates = updater.canCheckOrFocusUpdateSession
        return Button {
            updater.checkForUpdates()
        } label: {
            HStack(spacing: AetherVisual.s1) {
                Text(verbatim: currentAppVersion)
                    .font(.system(.subheadline, design: .monospaced, weight: .medium))
                    .foregroundStyle(isVersionHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if updater.availability.availableVersion != nil {
                    Circle()
                        .fill(AetherVisual.liquidConnectedGreen)
                        .frame(width: AetherVisual.sCompact, height: AetherVisual.sCompact)
                }
            }
            .padding(.horizontal, AetherVisual.s2)
            .padding(.vertical, AetherVisual.s1)
            .contentShape(RoundedRectangle(cornerRadius: AetherVisual.sidebarSelectionRadius, style: .continuous))
        }
        .buttonStyle(.aetherInteractiveRow(isActive: false, cornerRadius: AetherVisual.sidebarSelectionRadius))
        .onHover { isVersionHovered = $0 }
        .disabled(!canCheckForUpdates)
        .opacity(canCheckForUpdates ? 1 : 0.6)
        .help(
            updater.availability.availableVersion != nil
                ? AppLocalization.string("New version available. Click to update.")
                : AppLocalization.string("Check for Updates")
        )
        .accessibilityLabel(
            updater.availability.availableVersion != nil
                ? AppLocalization.string("New version available. Click to update.")
                : AppLocalization.format("Version %@", currentAppVersion)
        )
        .accessibilityIdentifier("sidebar-version-button")
#else
        Text(verbatim: currentAppVersion)
            .font(.system(.subheadline, design: .monospaced, weight: .medium))
            .foregroundStyle(AetherVisual.secondaryText)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.trailing, AetherVisual.s2)
            .help(AppLocalization.string("Version"))
            .accessibilityLabel(Text(verbatim: currentAppVersion))
            .accessibilityIdentifier("sidebar-version-label")
#endif
    }

    private var sidebarStatusPillFill: Color {
        if tunnel.isConnected {
            return AetherVisual.tintWash(AetherVisual.liquidConnectedGreen)
        }
        if tunnel.state == .connecting || tunnel.state == .recovering || tunnel.isSwitchingNetworkEngine {
            return AetherVisual.tintWash(.orange)
        }
        if tunnel.isFailed {
            return AetherVisual.tintWash(.red)
        }
        return AetherVisual.subtleFill
    }

    private var sidebarSettingsButton: some View {
        Button {
            openSettings()
        } label: {
            HStack(spacing: AetherVisual.s2) {
                AetherSidebarSymbol(symbol: "gearshape", isSelected: isSettingsHovered)
                Text(AppLocalization.string("Settings"))
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(.primary)
            .padding(.vertical, AetherVisual.sCompact)
            .padding(.horizontal, AetherVisual.s2)
            .contentShape(RoundedRectangle(cornerRadius: AetherVisual.sidebarSelectionRadius, style: .continuous))
        }
        .buttonStyle(.aetherInteractiveRow(isActive: false, cornerRadius: AetherVisual.sidebarSelectionRadius))
        .onHover { isSettingsHovered = $0 }
        .accessibilityIdentifier("sidebar-settings-button")
    }

    @ViewBuilder
    private func navigationBadge(for section: AppSection) -> some View {
        switch section {
        case .proxies:
            if let summary = tunnel.activeProfileSummary, summary.proxyCount > 0 {
                AetherCountBadge(count: summary.proxyCount)
            }
        case .connections:
            ConnectionCountBadge(telemetry: tunnel.telemetryViewModel)
        case .rules:
            if let summary = tunnel.activeProfileSummary, summary.ruleCount > 0 {
                AetherCountBadge(count: summary.ruleCount)
            }
        default:
            EmptyView()
        }
    }

    private var currentAppVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.1"
        return "v\(version)"
    }

    private func selectSection(_ section: AppSection?) {
        guard section != selectedSection else { return }
        // Start before the state mutation: onChange runs after SwiftUI has
        // already begun updating the hierarchy and misses part of the work.
        if let section {
            UIResponsivenessProbe.begin("main.\(section.rawValue)")
        }
        tunnel.beginSectionTransition()
        visitedSections.insert(section ?? .overview)
        selectedSection = section
    }

    private var detail: some View {
        let section = selectedSection ?? .overview
        let nativeControls = accessibilityEnabled || voiceOver || switchControl || NSApp.isFullKeyboardAccessEnabled
        return ZStack {
            AetherWindowFrostedBackdropView()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                if let availableVersion = updater.availability.availableVersion,
                   availableVersion != dismissedUpdateVersion {
                    UpdateAvailableBannerView(
                        version: availableVersion,
                        onUpdate: {
                            updater.checkForUpdates()
                        },
                        onDismiss: {
                            dismissedUpdateVersion = availableVersion
                        }
                    )
                    .transition(AetherVisual.toastArrive(reduceMotion: reduceMotion))
                }

                // Keep one identity per visited section. AppKit otherwise accumulates
                // dependency observers as scroll views are rebuilt on every switch.
                ZStack {
                    ForEach(AppSection.allCases) { page in
                        if visitedSections.contains(page) {
                            let active = section == page
                            sectionPage(page)
                                .environment(\.aetherPageActive, active)
                                .environment(\.deferPageControls, !nativeControls)
                                .focusEffectDisabled(!nativeControls && !keyboardNavigation)
                                .environment(\.aetherMainWindowVisible, active && windowManager.isMainWindowVisible)
                                .allowsHitTesting(active)
                                .accessibilityHidden(!active)
                                .disabled(!active)
                                .transaction { if !active { $0.disablesAnimations = true } }
                                .offset(x: active ? 0 : 16384)
                        }
                    }
                }
                .clipped()
                .onReceive(NotificationCenter.default.publisher(for: .pageKeyboardNavigation)) { _ in
                    keyboardNavigation = true
                }
                .environment(\.pageSessionDrafts, pageDrafts)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: tunnel.activeProfileID) { _, _ in
            pageDrafts.resetForProfileChange()
        }
        .onChange(of: tunnel.isConnected) { _, connected in
            if !connected {
                pageDrafts.resetForDisconnect()
            }
        }
        .animation(AetherVisual.animation(AetherVisual.toastArriveSpring, reduceMotion: reduceMotion), value: updater.availability.availableVersion)
        .animation(AetherVisual.animation(AetherVisual.toastArriveSpring, reduceMotion: reduceMotion), value: dismissedUpdateVersion)
        .navigationTitle(Text(verbatim: "AetherRoute"))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(section.subtitle)
        .task(id: section) {
            await Task.yield()
            UIResponsivenessProbe.rendered("main.\(section.rawValue)")
#if DEBUG
            ReviewPerformanceTour.rendered(section)
#endif
        }
#if DEBUG
        .task { await runReviewPerformanceTour() }
#endif
    }

    @ViewBuilder
    private func sectionPage(_ section: AppSection) -> some View {
        switch section {
        case .overview:
            OverviewView {
                selectSection(.profiles)
            }
        case .proxies:
            ProxiesView()
                .id(language.preference)
        case .connections:
            ConnectionsView(telemetry: tunnel.telemetryViewModel)
                .id(language.preference)
        case .profiles:
            ProfilesView()
                .id(language.preference)
        case .rules:
            RulesView()
                .id(language.preference)
        case .dns:
            DNSView()
                .id(language.preference)
        case .logs:
            LiveLogsPageView(tunnel: tunnel)
                .id(language.preference)
        }
    }

#if DEBUG
    /// Isolated review only: switches through every page three times,
    /// timing selection to first rendered frame, then times the heavy pure
    /// work behind the lists, writes the results and quits.
    private func runReviewPerformanceTour() async {
        guard let path = ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_PERF_TOUR"] else { return }
        try? await Task.sleep(for: .seconds(3))
        var lines: [String] = []
        var order: [AppSection] = [.proxies, .connections, .profiles, .rules, .dns, .overview]
        var rounds = 3
        // A focused page alternates with DNS (the lightest page) many times,
        // so a profiler can sample just that page's appearance.
        if let focus = ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_PERF_FOCUS"]
            .flatMap(AppSection.init(rawValue:)) {
            order = [focus, .dns]
            rounds = 12
        }
        for round in 1...rounds {
            for section in order {
                let started = DispatchTime.now().uptimeNanoseconds
                async let rendered: Void = ReviewPerformanceTour.waitForRender(section)
                selectSection(section)
                await rendered
                let milliseconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
                lines.append(String(format: "page round=%d %@ %.1f ms", round, section.rawValue, milliseconds))
                try? await Task.sleep(for: .milliseconds(700))
            }
        }
        lines.append(contentsOf: await ReviewPerformanceTour.computeBenchmarks(tunnel: tunnel))
        try? (lines.joined(separator: "\n") + "\n").write(toFile: path, atomically: true, encoding: .utf8)
        AppTermination.request()
    }
#endif
}

#if DEBUG
/// Timing support for `runReviewPerformanceTour`; review builds only.
@MainActor
enum ReviewPerformanceTour {
    private static var waiting: [AppSection: CheckedContinuation<Void, Never>] = [:]

    static func waitForRender(_ section: AppSection) async {
        await withCheckedContinuation { continuation in
            waiting[section] = continuation
        }
    }

    static func rendered(_ section: AppSection) {
        waiting.removeValue(forKey: section)?.resume()
    }

    /// The pure work behind the large lists, timed off the main thread.
    static func computeBenchmarks(tunnel: TunnelManager) async -> [String] {
        let yaml = tunnel.activeProfile?.yaml ?? ""
        let connections = tunnel.telemetryViewModel.snapshot.connections
        return await Task.detached(priority: .userInitiated) {
            var lines: [String] = []
            func time(_ label: String, _ work: () -> Int) {
                let start = DispatchTime.now().uptimeNanoseconds
                let count = work()
                let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
                lines.append(String(format: "compute %@ %.1f ms (n=%d)", label, ms, count))
            }
            var summary: ProfileConfigurationSummary?
            time("parse-profile") {
                summary = ProfileConfigurationInspector.inspect(yaml: yaml)
                return summary?.ruleCount ?? 0
            }
            let rules = summary?.rules ?? []
            time("filter-rules-search") {
                rules.filter { ($0.criteria ?? "").lowercased().contains("site9") }.count
            }
            time("route-test-assess") {
                switch RouteMatchEngine.assess(destination: "site9996.example", against: rules, totalRuleCount: summary?.ruleCount) {
                case .matched: 1
                default: 0
                }
            }
            time("filter-connections-search") {
                connections.filter { $0.destination.localizedCaseInsensitiveContains("host19") }.count
            }
            time("sort-connections-traffic") {
                connections.sorted { $0.downloadTotal + $0.uploadTotal > $1.downloadTotal + $1.uploadTotal }.count
            }
            return lines
        }.value
    }
}
#endif

/// Leaf-level brand identity badge in the sidebar header. Observes
/// `AppMenuBarIconController` directly so changing the custom menu icon never
/// redraws `ContentView` or heavy list pages. Brand color stays identity-only;
/// connection state is carried by the adjacent `AetherStatusBeacon`.
struct SidebarBrandBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var menuBarIconController: AppMenuBarIconController
    var size: CGFloat = AetherVisual.sidebarBrandBadgeSize
    @State private var iconChangeNonce = 0

    init(
        size: CGFloat = AetherVisual.sidebarBrandBadgeSize,
        menuBarIconController: AppMenuBarIconController = .shared
    ) {
        self.size = size
        self._menuBarIconController = ObservedObject(wrappedValue: menuBarIconController)
    }

    var body: some View {
        let effectiveReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        let option = menuBarIconController.currentIcon
        let usesCustomGlyph = menuBarIconController.syncInAppIcons && option != .paperplane

        Group {
            if usesCustomGlyph {
                let squircleCornerRadius = size * 0.27
                let squircle = RoundedRectangle(cornerRadius: squircleCornerRadius, style: .continuous)
                let pointSize = size * 0.50 * option.opticalScale
                let symbolWeight = option.inAppSymbolWeight(isConnected: true, containerSize: size)

                ZStack {
                    squircle
                        .fill(AetherVisual.dynamicPanelFill)
                        .overlay {
                            squircle
                                .strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.75)
                        }
                    Image(systemName: option.inAppSymbol(isConnected: true))
                        .font(.system(size: pointSize, weight: symbolWeight))
                        .symbolRenderingMode(.monochrome)
                        .foregroundStyle(AetherVisual.brandIconColor(for: colorStudy, colorScheme: colorScheme))
                        .offset(
                            x: size * option.opticalOffset.width,
                            y: size * option.opticalOffset.height
                        )
                        .aetherSymbolReplaceTransition(reduceMotion: effectiveReduceMotion)
                        .symbolEffect(
                            .bounce.up.byLayer,
                            value: effectiveReduceMotion ? 0 : iconChangeNonce
                        )
                }
                .frame(width: size, height: size)
                .accessibilityLabel(Text(verbatim: "AetherRoute"))
            } else {
                AetherRouteBrandTile(size: size)
            }
        }
        .animation(
            AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion),
            value: usesCustomGlyph
        )
        .onChange(of: menuBarIconController.currentIcon) { _, _ in
            guard !AetherVisual.isReduceMotionEffective(reduceMotion) else { return }
            iconChangeNonce &+= 1
        }
        .onChange(of: menuBarIconController.syncInAppIcons) { _, enabled in
            guard enabled, !AetherVisual.isReduceMotionEffective(reduceMotion) else { return }
            iconChangeNonce &+= 1
        }
    }
}

/// The connection switch, styled as an Apple Liquid Glass flip switch. It is
/// still a button named after its action ("Connect", "Disconnect", "Retry",
/// "Cancel"), so VoiceOver reads the verb and automation finds it as before.
struct ConnectionSwitch: View {
    @EnvironmentObject private var tunnel: TunnelManager
    var identifier = "primary-connection-button"
    var isCompact = false
    var pausesSpinnerWhenInactive = true

    var body: some View {
        Button {
            Task { await tunnel.setEnabled(!tunnel.isEnabled) }
        } label: {
            EmptyView()
        }
        .buttonStyle(
            ConnectionSwitchButtonStyle(
                isOn: tunnel.isEnabled,
                isWorking: isWorking,
                isCompact: isCompact,
                pausesSpinnerWhenInactive: pausesSpinnerWhenInactive
            )
        )
        .disabled(!tunnel.canPerformPrimaryAction)
        .accessibilityLabel(tunnel.primaryActionTitle)
        .accessibilityIdentifier(identifier)
        .accessibilityHint(primaryActionHint)
        .help(primaryActionHint)
    }

    private var isWorking: Bool {
        if tunnel.isSwitchingNetworkEngine { return true }
        switch tunnel.state {
        case .connecting, .recovering, .disconnecting: return true
        default: return false
        }
    }

    private var primaryActionHint: String {
        if tunnel.systemExtensionApprovalRequired {
            return AppLocalization.string(
                "Approve the AetherRoute network extension to continue."
            )
        }
        if tunnel.isConnectionPreviewOnly {
            return AppLocalization.string(
                "This preview can import and inspect profiles, but it cannot enable system routing."
            )
        }
        return switch tunnel.state {
        case .connecting: AppLocalization.string("Cancels the connection attempt")
        case .connected, .recovering: AppLocalization.string("Disconnects the secure connection")
        case .failed: AppLocalization.string("Retries the secure connection")
        default: AppLocalization.string("Starts the secure connection")
        }
    }
}

private struct ConnectionSwitchButtonStyle: ButtonStyle {
    let isOn: Bool
    let isWorking: Bool
    let isCompact: Bool
    let pausesSpinnerWhenInactive: Bool

    func makeBody(configuration: Configuration) -> some View {
        ConnectionSwitchBody(
            isOn: isOn,
            isWorking: isWorking,
            isCompact: isCompact,
            pausesSpinnerWhenInactive: pausesSpinnerWhenInactive,
            isPressed: configuration.isPressed
        )
    }
}

private struct ConnectionSwitchBody: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var isEnabled
    let isOn: Bool
    let isWorking: Bool
    let isCompact: Bool
    let pausesSpinnerWhenInactive: Bool
    let isPressed: Bool
    @State private var isHovered = false

    var body: some View {
        let shouldReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        let activePressed = isEnabled && isPressed
        let activeLensKnob = activePressed && !shouldReduceMotion
        let trackWidth: CGFloat = isCompact ? 46 : 54
        let trackHeight: CGFloat = isCompact ? 28 : AetherVisual.controlHeightCompact
        let knobDiameter = trackHeight - AetherVisual.switchKnobInset * 2
        let knobWidth = activeLensKnob ? knobDiameter * 1.28 : knobDiameter
        let borderWidth: CGFloat = contrast == .increased ? 1.0 : 0.75

        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? AnyShapeStyle(AetherVisual.liquidConnectedGreen) : AnyShapeStyle(AetherVisual.instrumentChipTrack))
                .overlay {
                    Capsule()
                        .strokeBorder(
                            isOn ? AnyShapeStyle(AetherVisual.glassSpecularStroke) : AnyShapeStyle(AetherVisual.cardStroke),
                            lineWidth: borderWidth
                        )
                }

            if isOn {
                Capsule()
                    .fill(AetherVisual.switchOnIndicator)
                    .frame(width: 1.5, height: trackHeight * 0.34)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, isCompact ? AetherVisual.s2 + AetherVisual.sMicro : AetherVisual.sRow + AetherVisual.sMicro)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            Capsule()
                .fill(activeLensKnob ? AetherVisual.switchPressedLensFill : AetherVisual.sliderThumbRestFill)
                .overlay {
                    Capsule()
                        .strokeBorder(
                            activeLensKnob ? AnyShapeStyle(AetherVisual.glassSpecularStroke) : AnyShapeStyle(AetherVisual.switchKnobEdge),
                            lineWidth: activeLensKnob ? 0.75 : 0.5
                        )
                }
                .frame(width: knobWidth, height: knobDiameter)
                .padding(AetherVisual.switchKnobInset)
                .overlay {
                    if isWorking {
                        // Hidden: as an element of its own it turned the
                        // switch into a group that automation could not
                        // find as a button. The action title says it.
                        AetherMiniSpinner(
                            tint: .gray,
                            pausesWhenInactive: pausesSpinnerWhenInactive
                        )
                        .transition(.opacity)
                    }
                }
        }
        .frame(width: trackWidth, height: trackHeight)
        .contentShape(Capsule())
        .onHover { isHovered = $0 }
        .aetherLiquidSpring(isPressed: activePressed, isHovered: isHovered)
        .opacity(isEnabled ? 1 : AetherVisual.disabledControlOpacity)
        .animation(AetherVisual.animation(AetherVisual.switchToggle, reduceMotion: reduceMotion), value: isOn)
        .animation(AetherVisual.animation(AetherVisual.pressFeedback, reduceMotion: reduceMotion), value: activePressed)
    }
}

extension NetworkSetupView {
    init(
        tunnel _: TunnelManager,
        isOnboarding: Bool = false,
        onClose: (() -> Void)? = nil
    ) {
        self.init(isOnboarding: isOnboarding, onClose: onClose)
    }
}

private enum OverviewSheet: String, Identifiable {
    case subscriptionEditor
    case cloudSync
    case networkSetup
    case trafficStatistics

    var id: String { rawValue }
}

private struct OverviewView: View {
    @Environment(\.aetherPageActive) private var pageActive
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    let openProfiles: () -> Void
    @State private var activeSheet: OverviewSheet?
    @State private var subscriptionURL = ""
    @AppStorage("overviewNetworkDetails") private var showsNetworkDetails = false
    @State private var overviewWindowDemand: TunnelManager.TelemetryDemand = .none

    var body: some View {
        let _ = locale
        ScrollView {
            VStack(spacing: AetherVisual.sectionSpacing) {
                if pageActive {
                    if needsOnboarding {
                        AetherPageHeader(.overview)
                        onboardingCard
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    ConnectionHero(
                        isActive: pageActive && isMainWindowVisible,
                        openProfiles: openProfiles,
                        openNetworkSetup: { activeSheet = .networkSetup }
                    )
                }
                if !needsOnboarding {
                    controlsSection

                    if pageActive {
                        if showsTraffic {
                            VStack(alignment: .leading, spacing: AetherVisual.s3) {
                                TrafficHeroReadoutsBar(
                                    isConnected: tunnel.isConnected,
                                    isActive: pageActive,
                                    telemetry: tunnel.telemetryViewModel
                                )

                                AetherInstrumentHairline()

                                TrafficCard(
                                    isConnected: tunnel.isConnected,
                                    isActive: pageActive,
                                    isRealtime: pageActive && overviewWindowDemand == .realtime,
                                    isBackground: pageActive && overviewWindowDemand == .background,
                                    subscriptionUsage: tunnel.effectiveActiveSubscriptionUsage,
                                    telemetry: tunnel.telemetryViewModel,
                                    openStatistics: { activeSheet = .trafficStatistics }
                                )
                            }
                            .padding(AetherVisual.cardPadding)
                            .aetherPanel()
                            .transition(.opacity)
                        }

                        VStack(alignment: .leading, spacing: AetherVisual.s3) {
                            Button {
                                showsNetworkDetails.toggle()
                            } label: {
                                HStack(spacing: AetherVisual.s2) {
                                    Label(AppLocalization.string("Network details"), systemImage: "chart.bar")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Spacer(minLength: AetherVisual.s2)
                                    Image(systemName: showsNetworkDetails ? "chevron.up" : "chevron.down")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AetherVisual.secondaryText)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("overview-network-details")

                            if showsNetworkDetails {
                                AetherInstrumentHairline()

                                AetherOverviewInstrumentMatrixView(
                                    egressStore: tunnel.egressProbeStore,
                                    telemetry: tunnel.telemetryViewModel,
                                    openProxies: {
                                        NotificationCenter.default.post(
                                            name: .aetherRouteNavigateToSection,
                                            object: AppSection.proxies.rawValue
                                        )
                                    },
                                    openConnections: {
                                        NotificationCenter.default.post(
                                            name: .aetherRouteNavigateToSection,
                                            object: AppSection.connections.rawValue
                                        )
                                    },
                                    openRules: {
                                        NotificationCenter.default.post(
                                            name: .aetherRouteNavigateToSection,
                                            object: AppSection.rules.rawValue
                                        )
                                    },
                                    expandEgress: {
                                        NotificationCenter.default.post(
                                            name: .aetherRouteExpandOverviewEgress,
                                            object: nil
                                        )
                                    }
                                )

                                AetherInstrumentHairline()

                                OverviewEgressRow()
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                                    .transition(.opacity)

                                AetherInstrumentHairline()

                                OverviewQuickDiagnosticsCard(telemetry: tunnel.telemetryViewModel)
                            }
                        }
                        .padding(AetherVisual.cardPadding)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .aetherPanel()
                    }
                }
            }
            .aetherPageContent(.wide)
            .animation(AetherVisual.animation(AetherVisual.panelSpring, reduceMotion: reduceMotion), value: needsOnboarding)
            .animation(AetherVisual.animation(AetherVisual.panelSpring, reduceMotion: reduceMotion), value: showsTraffic)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .subscriptionEditor:
                SubscriptionEditorSheet(urlText: $subscriptionURL)
                    .environmentObject(tunnel)
            case .cloudSync:
                ProfileCloudSyncSheet()
                    .environmentObject(tunnel)
            case .networkSetup:
                NetworkSetupView(tunnel: tunnel, isOnboarding: false) {
                    activeSheet = nil
                }
                .environmentObject(tunnel)
                .aetherLargeSheetFrame()
            case .trafficStatistics:
                TrafficStatisticsSheet(statistics: tunnel.trafficStatistics)
                    .environmentObject(tunnel)
            }
        }
        .telemetryDemand(source: "overview") { demand in
            if overviewWindowDemand != demand {
                overviewWindowDemand = demand
            }
        }
        .accessibilityIdentifier("overview-page")
    }

    private var needsOnboarding: Bool {
        tunnel.activeProfile == nil
            && !tunnel.isConnected
            && !tunnel.systemExtensionApprovalRequired
            && tunnel.state != .privacyConsentRequired
    }

    /// A failed connection explains itself in the hero; an empty traffic
    /// card under it would only repeat "nothing is flowing".
    private var showsTraffic: Bool {
        guard !needsOnboarding else { return false }
        if case .failed = tunnel.state { return false }
        return true
    }

    private var onboardingCard: some View {
        EmptyProfileOnboardingCard(
            onAddSubscription: {
                tunnel.clearProfileMessage()
                subscriptionURL = ""
                activeSheet = .subscriptionEditor
            },
            onImportProfile: {
                openProfiles()
            },
            onCloudSync: {
                tunnel.clearProfileMessage()
                activeSheet = .cloudSync
            }
        )
    }

    /// Plan A · Apple System Settings 2×2 symmetric control deck:
    /// Row 1: Routing Mode | Network Engine (compact native segmented controls).
    /// Row 2: Active Exit (Profile / Node) | Local Proxy (HTTP/SOCKS + Copy).
    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            OverviewModeRows(
                networkEngineMode: tunnel.networkEngineMode,
                routingMode: tunnel.effectiveRoutingMode,
                canChangeNetworkEngine: tunnel.canChangeNetworkEngine,
                canChangeRoutingMode: tunnel.canChangeRoutingMode,
                locale: locale,
                selectNetworkEngine: { mode in
                    Task { await tunnel.setNetworkEngineMode(mode) }
                },
                selectRoutingMode: { mode in
                    Task { await tunnel.setRoutingMode(mode) }
                }
            )

            AetherInstrumentHairline()

            OverviewBentoTwoColumnLayout(
                minWidth: AetherVisual.overviewBentoMinWidth,
                leadingFraction: 0.50,
                spacing: 0
            ) {
                HStack(spacing: AetherVisual.s2) {
                    HStack(spacing: AetherVisual.sCompact) {
                        Image(systemName: "globe")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AetherVisual.secondaryText)
                            .accessibilityHidden(true)
                        Text(AppLocalization.string("Active Exit"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: AetherVisual.s2)
                    HStack(spacing: AetherVisual.s1) {
                        ProfileSwitcherMenu(
                            style: .toolbarPill,
                            accessibilityIdentifier: "overview-profile-switcher"
                        )
                        Text(verbatim: "/")
                            .font(.caption)
                            .foregroundStyle(AetherVisual.tertiaryText)
                            .accessibilityHidden(true)
                        OverviewExitRow()
                    }
                }
                .padding(.horizontal, AetherVisual.s4)
                .padding(.vertical, AetherVisual.s3)
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: AetherVisual.s2) {
                    HStack(spacing: AetherVisual.sCompact) {
                        Image(systemName: "terminal")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AetherVisual.secondaryText)
                            .accessibilityHidden(true)
                        Text(AppLocalization.string("Local Proxy"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: AetherVisual.s2)
                    OverviewLocalProxyFooterRow(
                        httpPort: tunnel.localProxySettings.httpPort,
                        socksPort: tunnel.localProxySettings.socksPort
                    )
                }
                .padding(.horizontal, AetherVisual.s4)
                .padding(.vertical, AetherVisual.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(AetherVisual.subtleHairlineStroke)
                        .frame(width: 0.5)
                }
            }

            if let message = tunnel.networkEngineMessage, tunnel.networkEngineMessageIsError {
                AetherInstrumentHairline()
                HStack(spacing: AetherVisual.s2) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AetherReadableTint(color: .orange))
                        .accessibilityHidden(true)
                    Text(verbatim: message)
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("overview-network-engine-message")
                    if tunnel.networkEngineBlockedNeedsSetup {
                        Button {
                            activeSheet = .networkSetup
                        } label: {
                            Text(
                                AppLocalization.string("Open Network Setup…")
                            )
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityIdentifier("overview-engine-message-open-setup")
                    }
                }
                .padding(.horizontal, AetherVisual.s3)
                .padding(.vertical, AetherVisual.s2)
                .aetherCallout(tint: .orange)
                .padding(.horizontal, AetherVisual.s4)
                .padding(.vertical, AetherVisual.s3)
            }
            if let message = tunnel.routingModeMessage {
                AetherInstrumentHairline()
                routingModeFeedbackRow(message)
                    .padding(.horizontal, AetherVisual.s4)
                    .padding(.vertical, AetherVisual.s3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .aetherPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview-controls-panel")
        .transition(.opacity)
    }

    private func routingModeFeedbackRow(_ message: String) -> some View {
        HStack(spacing: AetherVisual.s2) {
            AetherInlineMessage(
                text: message,
                kind: tunnel.routingModeMessageIsError ? .failure : .success,
                isCompact: true
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            if !tunnel.routingModeMessageIsError {
                Button {
                    tunnel.routingModeMessage = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AetherVisual.tertiaryText)
                }
                .buttonStyle(.plain)
                .help(AppLocalization.string("Dismiss"))
                .accessibilityLabel(AppLocalization.string("Dismiss"))
            }
        }
        .padding(.horizontal, AetherVisual.s4)
        .padding(.vertical, AetherVisual.s2)
        .accessibilityIdentifier("overview-routing-mode-message")
        .task(id: message) {
            guard !tunnel.routingModeMessageIsError else { return }
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled,
                  tunnel.routingModeMessage == message,
                  !tunnel.routingModeMessageIsError else { return }
            tunnel.routingModeMessage = nil
        }
    }
}

/// Responsive two-column Bento layout: places two panels side-by-side with
/// equal row height once available detail width meets `minWidth`
/// (`AetherVisual.overviewBentoMinWidth`), and stacks vertically on narrow
/// windows or single-child states without `GeometryReader` height collapse.
private struct OverviewBentoTwoColumnLayout: Layout {
    var minWidth: CGFloat = AetherVisual.overviewBentoMinWidth
    var leadingFraction: CGFloat = 0.42
    var spacing: CGFloat = AetherVisual.sectionSpacing

    struct Cache {
        var measuredWidth: CGFloat?
        var twoColumns: Bool = false
        var leadingWidth: CGFloat = 0
        var trailingWidth: CGFloat = 0
        var leftHeight: CGFloat = 0
        var rightHeight: CGFloat = 0
        var rowHeight: CGFloat = 0
        var stackedHeights: [CGFloat] = []
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache()
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache.measuredWidth = nil
    }

    private func usesTwoColumns(for contentWidth: CGFloat, subviewCount: Int) -> Bool {
        subviewCount >= 2 && (contentWidth + AetherVisual.pageHorizontalPadding * 2) >= minWidth
    }

    private func columnWidths(for contentWidth: CGFloat) -> (leading: CGFloat, trailing: CGFloat) {
        let usable = max(0, contentWidth - spacing)
        let leading = floor(usable * leadingFraction)
        let trailing = max(0, usable - leading)
        return (leading, trailing)
    }

    private func ensureMeasured(width: CGFloat, subviews: Subviews, cache: inout Cache) {
        if let cached = cache.measuredWidth, abs(cached - width) < 0.25 {
            return
        }
        let twoCols = usesTwoColumns(for: width, subviewCount: subviews.count)
        cache.measuredWidth = width
        cache.twoColumns = twoCols
        if twoCols {
            let cols = columnWidths(for: width)
            let leftSize = subviews[0].sizeThatFits(ProposedViewSize(width: cols.leading, height: nil))
            let rightSize = subviews[1].sizeThatFits(ProposedViewSize(width: cols.trailing, height: nil))
            cache.leadingWidth = cols.leading
            cache.trailingWidth = cols.trailing
            cache.leftHeight = leftSize.height
            cache.rightHeight = rightSize.height
            cache.rowHeight = max(leftSize.height, rightSize.height)
            cache.stackedHeights = []
        } else {
            var heights: [CGFloat] = []
            heights.reserveCapacity(subviews.count)
            for subview in subviews {
                heights.append(subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
            }
            cache.stackedHeights = heights
            cache.leftHeight = 0
            cache.rightHeight = 0
            cache.rowHeight = 0
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        guard let width = proposal.width, width >= 1, width.isFinite else {
            let height = subviews.reduce(CGFloat.zero) { acc, view in
                max(acc, view.sizeThatFits(.unspecified).height)
            }
            return CGSize(width: 0, height: height)
        }
        ensureMeasured(width: width, subviews: subviews, cache: &cache)
        if cache.twoColumns {
            return CGSize(width: width, height: cache.rowHeight)
        }
        let totalHeight = cache.stackedHeights.reduce(0, +)
            + CGFloat(max(0, cache.stackedHeights.count - 1)) * spacing
        return CGSize(width: width, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        guard !subviews.isEmpty else { return }
        ensureMeasured(width: bounds.width, subviews: subviews, cache: &cache)
        if cache.twoColumns {
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: cache.leadingWidth, height: cache.rowHeight)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX + cache.leadingWidth + spacing, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: cache.trailingWidth, height: cache.rowHeight)
            )
            return
        }
        var y = bounds.minY
        for (index, subview) in subviews.enumerated() {
            let height = index < cache.stackedHeights.count
                ? cache.stackedHeights[index]
                : subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
            subview.place(
                at: CGPoint(x: bounds.minX, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
            y += height
            if index + 1 < subviews.count {
                y += spacing
            }
        }
    }
}

/// The outlet the active profile routes through: the node, the group that
/// chose it, and its last latency result.
private struct ActiveOutlet: Equatable {
    let groupName: String
    let node: String
    let resolvedNode: String
    let latency: ProxyLatencyStatus
    let isDirectMode: Bool

    @MainActor
    init?(tunnel: TunnelManager) {
        let mode = tunnel.effectiveRoutingMode
        switch mode {
        case .direct:
            let directTitle = AppLocalization.string("Direct outbound (no proxy)")
            groupName = "DIRECT"
            node = directTitle
            resolvedNode = directTitle
            latency = .untested
            isDirectMode = true
        case .global:
            guard let summary = tunnel.activeProfileSummary else { return nil }
            let selected = tunnel.proxySelections["GLOBAL"]?.selectedMember
                ?? TunnelManager.resolvedGlobalTargetMember(in: summary)
            guard let selected else { return nil }
            groupName = "GLOBAL"
            node = selected
            resolvedNode = tunnel.resolvedLeafNode(from: selected)
            latency = tunnel.resolvedOutletLatencyStatus(
                groupName: "GLOBAL",
                selectedMember: selected
            ).status
            isDirectMode = false
        case .rule:
            guard let group = tunnel.resolvedPrimaryRoutingGroup(),
                  let selected = tunnel.proxySelections[group.name]?.selectedMember
            else { return nil }
            groupName = group.name
            node = selected
            resolvedNode = tunnel.resolvedLeafNode(from: selected)
            latency = tunnel.resolvedOutletLatencyStatus(
                groupName: group.name,
                selectedMember: selected
            ).status
            isDirectMode = false
        }
    }
}

/// Why the last connection failed and the next step, shown at the foot of
/// the hero. Retrying is the hero's own switch, so this section only adds
/// what the switch cannot: the reason, and a way to the profiles.
private struct RecoverySection: View {
    let plan: ConnectionRecoveryPlan
    let openProfiles: () -> Void
    let openNetworkSetup: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: AetherVisual.s3) {
            Image(systemName: "wrench.and.screwdriver")
                .font(.body.weight(.semibold))
                .foregroundStyle(AetherReadableTint(color: .orange))
                .accessibilityHidden(true)
            Text(recoveryDetail)
                .font(.callout)
                .foregroundStyle(AetherVisual.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: AetherVisual.s2)
            // A withdrawn permission (extension switched off, configuration
            // removed) is fixed with the same page as first-run setup.
            if plan.context == .configuration {
                Button {
                    openNetworkSetup()
                } label: {
                    Label(AppLocalization.string("Set Up Permissions Again"), systemImage: "lock.shield")
                }
                .aetherButton(prominent: true)
                .accessibilityIdentifier("recovery-networkSetup")
            }
            if plan.primaryAction == .reviewProfiles || plan.secondaryAction == .reviewProfiles {
                let button = Button(action: openProfiles) {
                    Label(AppLocalization.string("Review Profiles"), systemImage: "doc.badge.gearshape")
                }
                .accessibilityIdentifier("recovery-reviewProfiles")
                if plan.primaryAction == .reviewProfiles {
                    button.aetherButton(prominent: true)
                } else {
                    button.aetherButton()
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("connection-recovery-card")
    }

    private var recoveryDetail: String {
        switch plan.context {
        case .missingProfile:
            AppLocalization.string("Import or select a validated profile before connecting.")
        case .configuration:
            AppLocalization.string("The saved network extension configuration needs to be checked and prepared again.")
        case .provider:
            AppLocalization.string("The network extension stopped before it could report ready. Retry once, then review the active profile.")
        case .unknown:
            AppLocalization.string("AetherRoute could not confirm a healthy connection. Retry once, then review the active profile.")
        }
    }
}

/// The state at a glance: a medallion, one large word and the switch. The
/// glass takes a faint tint of the state colour, so the card itself reads as
/// connected, idle or failed before any text is read.
private struct ConnectionHero: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    let isActive: Bool
    let openProfiles: () -> Void
    let openNetworkSetup: () -> Void
    @State private var isRecheckingApproval = false

    var body: some View {
        let _ = locale
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            HStack(alignment: .center, spacing: AetherVisual.s3) {
                Text(AppSection.overview.title)
                    .font(.title2.weight(.bold))
                    .tracking(-0.4)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)

                HStack(spacing: AetherVisual.s2) {
                    AetherStatusBeacon(
                        isConnected: tunnel.isConnected,
                        isConnecting: phase.isTransitional,
                        isFailed: tunnel.isFailed,
                        size: AetherVisual.statusDotSize
                    )
                    let outlet = connectedOutlet
                    if let outlet {
                        Text(verbatim: outlet.resolvedNode)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(outlet.resolvedNode)
                            .accessibilityIdentifier("overview-connected-outlet")
                        Text(verbatim: "·")
                            .font(.caption)
                            .foregroundStyle(AetherVisual.tertiaryText)
                            .accessibilityHidden(true)
                    }
                    Text(tunnel.compactStatusTitle)
                        .font(.callout.weight(outlet == nil ? .semibold : .regular))
                        .foregroundStyle(outlet == nil ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                        .lineLimit(1)
                        .layoutPriority(1)
                        .contentTransition(.opacity)
                        .accessibilityIdentifier("overview-status-title")
                        .accessibilityValue(Text(tunnel.statusDetail))

                    if tunnel.isConnected {
                        Text(verbatim: "·")
                            .font(.caption)
                            .foregroundStyle(AetherVisual.tertiaryText)
                            .accessibilityHidden(true)
                        heroSubtitle
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .layoutPriority(-1)
                    }
                }

                Spacer(minLength: AetherVisual.s3)

                if tunnel.isConnected {
                    HeroRouteCheckCapsule(latencyStore: tunnel.latencyStore)
                }

                ConnectionSwitch()
                    .fixedSize()
            }

            if !tunnel.isConnected {
                heroSubtitle
                    .font(.subheadline)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            if let nextStep {
                Label {
                    Text(nextStep)
                } icon: {
                    Image(systemName: nextStepSymbol)
                        .foregroundStyle(tunnel.isFailed ? AnyShapeStyle(AetherReadableTint(color: .orange)) : AnyShapeStyle(AetherVisual.secondaryText))
                }
                .font(.subheadline)
                .foregroundStyle(AetherVisual.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
            }
            if tunnel.systemExtensionApprovalRequired {
                approvalControls
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if let plan = tunnel.recoveryPlan {
                AetherInstrumentHairline()
                RecoverySection(
                    plan: plan,
                    openProfiles: openProfiles,
                    openNetworkSetup: openNetworkSetup
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.bottom, AetherVisual.s1)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) {
            if phase.isTransitional {
                ConnectionLuminousBar()
                    .transition(.opacity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview-hero")
        .animation(AetherVisual.animation(AetherVisual.panelSpring, reduceMotion: reduceMotion), value: tunnel.state)
    }

    private var phase: ConnectionMedallion.Phase {
        ConnectionMedallion.Phase(tunnel: tunnel)
    }

    private var heroAmbientWash: LinearGradient {
        switch phase {
        case .connected: AetherVisual.heroConnectedWash
        case .connecting, .recovering: AetherVisual.heroRecoveringWash
        case .failed: AetherVisual.heroFailedWash
        case .disconnected: AetherVisual.heroDisconnectedWash
        }
    }

    private var approvalControls: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            Text(AppLocalization.string("In System Settings, open General > Login Items & Extensions > Network Extensions, then enable AetherRoute. This window will update after approval."))
                .font(.subheadline)
                .foregroundStyle(AetherVisual.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: AetherVisual.s3) {
                Button {
                    tunnel.openNetworkExtensionSettings()
                } label: {
                    Label(AppLocalization.string("Open System Settings"), systemImage: "gearshape")
                }
                .aetherButton(prominent: true)
                .accessibilityIdentifier("extension-approval-open-settings")
                Button {
                    guard !isRecheckingApproval else { return }
                    isRecheckingApproval = true
                    Task {
                        defer { isRecheckingApproval = false }
                        await tunnel.recheckSystemExtensionApproval()
                    }
                } label: {
                    AetherProgressButtonLabel(
                        AppLocalization.string("Check Again"),
                        systemImage: "arrow.clockwise",
                        isWorking: isRecheckingApproval || tunnel.isPreparing
                    )
                }
                .aetherButton()
                .disabled(isRecheckingApproval || tunnel.isPreparing)
                .accessibilityIdentifier("extension-approval-recheck")
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("extension-approval-controls")
    }

    private var connectedOutlet: ActiveOutlet? {
        guard phase == .connected else { return nil }
        return ActiveOutlet(tunnel: tunnel)
    }

    /// Keep the minute timer isolated from the active node and route controls.
    @ViewBuilder
    private var heroSubtitle: some View {
        if tunnel.isConnected, let since = tunnel.connectedSince {
            let engineTitle = tunnel.effectiveConnectedEngineMode.localizedTitle
            if isActive {
                TimelineView(.periodic(from: since, by: 60)) { context in
                    let duration = AppLocalization.duration(context.date.timeIntervalSince(since))
                    Text(verbatim: "\(engineTitle) · \(duration)")
                        .monospacedDigit()
                }
            } else {
                Text(verbatim: engineTitle)
                    .monospacedDigit()
            }
        } else if tunnel.state == .disconnected, tunnel.activeProfile != nil {
            Text(AppLocalization.string("Traffic uses the normal network. Turn on the switch to connect."))
        } else if tunnel.state == .connecting,
                  !tunnel.isSwitchingNetworkEngine,
                  !tunnel.systemExtensionApprovalRequired {
            Text(verbatim: "\(tunnel.statusDetail) · \(AppLocalization.string("You can cancel safely while readiness checks are running."))")
        } else {
            Text(tunnel.statusDetail)
        }
    }

    /// A next step only where the switch alone does not say what to do, and never
    /// repeating `heroSubtitle` (`tunnel.statusDetail`).
    private var nextStep: String? {
        guard tunnel.recoveryPlan == nil else { return nil }
        if tunnel.systemExtensionApprovalRequired {
            return AppLocalization.string("Open System Settings to allow the network extension.")
        }
        if tunnel.isSwitchingNetworkEngine {
            return nil
        }
        return switch tunnel.state {
        case .privacyConsentRequired:
            AppLocalization.string("Review the privacy disclosure to unlock connection controls.")
        case .disconnected where tunnel.activeProfile == nil:
            AppLocalization.string("Import or select a profile before connecting.")
        case .failed:
            AppLocalization.string("Retry once, then review the active profile and diagnostics.")
        case .loading, .connecting, .recovering, .disconnecting, .disconnected, .connected:
            nil
        }
    }

    private var nextStepSymbol: String {
        if tunnel.systemExtensionApprovalRequired { return "hand.raised.fill" }
        if tunnel.isSwitchingNetworkEngine { return "arrow.triangle.2.circlepath" }
        return switch tunnel.state {
        case .connected, .recovering: "arrow.triangle.2.circlepath"
        case .failed: "exclamationmark.triangle.fill"
        case .connecting, .disconnecting, .loading: "clock"
        case .privacyConsentRequired: "hand.raised.fill"
        case .disconnected: "arrow.right.circle"
        }
    }
}

/// Compact in-place route verification capsule inside `ConnectionHero`.
/// Probes the active outlet or direct path in place without navigating to Settings.
private struct HeroRouteCheckCapsule: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @ObservedObject var latencyStore: ProxyLatencyStore
    @State private var isHovered = false
    @State private var confirmBounce = false
    @State private var didManuallyRecheck = false
    @State private var confirmBounceTask: Task<Void, Never>?

    var body: some View {
        let _ = locale
        let effectiveReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        let quality = ConnectionQualityPolicy.displayedQuality(
            tunnel.connectionQuality,
            isConnected: tunnel.isConnected
        )
        let isChecking = quality == .verifying || tunnel.isVerifyingProxyReadiness
        let measuredLatency = activeLatencyText
        let showsConfirmFlash = didManuallyRecheck && !isChecking && quality == .verified

        Button {
            guard !isChecking else { return }
            Task {
                await tunnel.recheckActiveRouteInPlace()
                didManuallyRecheck = true
                confirmBounceTask?.cancel()
                confirmBounce = !effectiveReduceMotion
                confirmBounceTask = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(260))
                    if !Task.isCancelled {
                        confirmBounce = false
                    }
                    try? await Task.sleep(for: .milliseconds(1150))
                    if !Task.isCancelled {
                        didManuallyRecheck = false
                    }
                }
            }
        } label: {
            HStack(spacing: AetherVisual.sCompact) {
                if isChecking {
                    AetherMiniSpinner()
                } else {
                    Image(systemName: showsConfirmFlash ? "checkmark" : symbol(quality))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(
                            showsConfirmFlash
                                ? AnyShapeStyle(AetherVisual.actionConfirmText)
                                : (quality == .verified
                                    ? AnyShapeStyle(AetherVisual.actionConfirmText)
                                    : AnyShapeStyle(foregroundTint(quality)))
                        )
                        .aetherSymbolReplaceTransition(reduceMotion: effectiveReduceMotion)
                        .accessibilityHidden(true)
                }

                Text(statusTitle(quality, isChecking: isChecking))
                    .font(.caption.weight(showsConfirmFlash ? .semibold : .medium))
                    .foregroundStyle(showsConfirmFlash ? AnyShapeStyle(AetherVisual.actionConfirmText) : AnyShapeStyle(foregroundTint(quality)))
                    .lineLimit(1)

                if !isChecking, let measuredLatency {
                    Text(verbatim: "· \(measuredLatency)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(showsConfirmFlash ? AnyShapeStyle(AetherVisual.actionConfirmText) : AnyShapeStyle(foregroundTint(quality)))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .aetherLiveValue()
                }

                if !isChecking {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.tertiaryText))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, AetherVisual.sRow)
            .padding(.vertical, AetherVisual.sCompact)
            .background(
                showsConfirmFlash
                    ? AetherVisual.actionConfirmFill
                    : capsuleBackground(quality, isChecking: isChecking),
                in: RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous)
                    .strokeBorder(
                        showsConfirmFlash
                            ? AetherVisual.actionConfirmStroke
                            : (isHovered ? AetherVisual.instrumentChipSelectedStroke : capsuleBorder(quality, isChecking: isChecking)),
                        lineWidth: 0.5
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous))
        }
        .buttonStyle(.aetherPressable)
        .disabled(isChecking)
        .scaleEffect(confirmBounce && !effectiveReduceMotion ? 1.045 : 1.0)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpTooltip(quality, isChecking: isChecking))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("overview-diagnose-button")
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: effectiveReduceMotion), value: quality)
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: effectiveReduceMotion), value: isChecking)
        .animation(AetherVisual.animation(AetherVisual.confirmPulseSpring, reduceMotion: effectiveReduceMotion), value: confirmBounce)
        .onChange(of: quality) { oldValue, newValue in
            guard !effectiveReduceMotion, newValue == .verified, oldValue != .verified else { return }
            confirmBounceTask?.cancel()
            confirmBounce = true
            confirmBounceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(260))
                guard !Task.isCancelled else { return }
                confirmBounce = false
            }
        }
        .onDisappear {
            confirmBounceTask?.cancel()
            confirmBounceTask = nil
        }
    }

    private var activeLatencyText: String? {
        guard let outlet = ActiveOutlet(tunnel: tunnel), !outlet.isDirectMode else {
            return nil
        }
        let _ = latencyStore.proxyLatencies[outlet.groupName]
        let _ = latencyStore.memberLatencyRequests
        let resolved = tunnel.resolvedOutletLatencyStatus(
            groupName: outlet.groupName,
            selectedMember: outlet.node
        )
        guard case let .responded(ms) = resolved.status, ms > 0 else {
            return nil
        }
        return "\(ms) ms"
    }

    private func symbol(_ quality: ConnectionQuality?) -> String {
        switch quality {
        case .verified: "checkmark.circle.fill"
        case .verifying: "arrow.triangle.2.circlepath"
        case .degraded: "exclamationmark.triangle.fill"
        case nil, .unknown: "checkmark.shield"
        }
    }

    private func statusTitle(_ quality: ConnectionQuality?, isChecking: Bool) -> String {
        if isChecking {
            return AppLocalization.string("Checking route…")
        }
        return switch quality {
        case .verified: AppLocalization.string("Route verified")
        case .verifying: AppLocalization.string("Checking route…")
        case .degraded: AppLocalization.string("Route degraded")
        case nil, .unknown: AppLocalization.string("Check route")
        }
    }

    private func foregroundTint(_ quality: ConnectionQuality?) -> AnyShapeStyle {
        switch quality {
        case .verified:
            AnyShapeStyle(Color.primary)
        case .degraded:
            AnyShapeStyle(AetherReadableTint(color: .orange))
        case .verifying, nil, .unknown:
            AnyShapeStyle(AetherVisual.secondaryText)
        }
    }

    private func capsuleBackground(_ quality: ConnectionQuality?, isChecking: Bool) -> Color {
        if isChecking {
            return AetherVisual.instrumentChipTrack
        }
        return switch quality {
        case .verified:
            isHovered ? AetherVisual.tintWash(AetherVisual.liquidConnectedGreen) : AetherVisual.panelFill
        case .degraded:
            isHovered ? AetherVisual.tintFill(.orange) : AetherVisual.tintWash(.orange)
        case .verifying, nil, .unknown:
            isHovered ? AetherVisual.interactiveRowActiveFill : AetherVisual.instrumentChipTrack
        }
    }

    private func capsuleBorder(_ quality: ConnectionQuality?, isChecking: Bool) -> Color {
        if isChecking {
            return AetherVisual.subtleHairlineStroke
        }
        return switch quality {
        case .verified:
            isHovered ? AetherVisual.actionConfirmStroke : AetherVisual.subtleHairlineStroke
        case .degraded: AetherVisual.tintBorder(.orange)
        case .verifying, nil, .unknown: AetherVisual.subtleHairlineStroke
        }
    }

    private func helpTooltip(_ quality: ConnectionQuality?, isChecking: Bool) -> String {
        if isChecking {
            return AppLocalization.string("The tunnel is connected. AetherRoute is checking the selected route in the background.")
        }
        return switch quality {
        case .verified:
            AppLocalization.string("The selected route answered the latency and data-plane checks.")
        case .degraded:
            AppLocalization.string("Still connected. The route did not complete its checks within the time limit; target availability is not confirmed.")
        case .verifying, nil, .unknown:
            AppLocalization.string("Traffic is already routed. Click to verify the active route in place.")
        }
    }
}

/// State medallion shared by the Overview hero, Menu Bar popover, and detached
/// panel. Observes `AppMenuBarIconController` at the leaf so syncing the user's
/// custom menu bar SF Symbol never triggers page-level redraws.
struct ConnectionMedallion: View {
    enum Phase: Equatable {
        case connected, connecting, recovering, failed, disconnected

        @MainActor
        init(tunnel: TunnelManager) {
            if tunnel.isSwitchingNetworkEngine {
                self = .connecting
                return
            }
            switch tunnel.state {
            case .connected: self = .connected
            case .connecting, .disconnecting: self = .connecting
            case .recovering: self = .recovering
            case .failed: self = .failed
            default: self = .disconnected
            }
        }

        var isTransitional: Bool {
            self == .connecting || self == .recovering
        }

        var color: Color {
            switch self {
            case .connected: AetherVisual.liquidConnectedGreen
            case .connecting, .recovering: .orange
            case .failed: .red
            case .disconnected: Color(nsColor: .systemGray)
            }
        }

        var symbol: String {
            switch self {
            case .connected: "checkmark.shield.fill"
            case .connecting, .recovering: "shield.fill"
            case .failed: "exclamationmark.shield.fill"
            case .disconnected: "shield.slash.fill"
            }
        }
    }

    static let heroSize: CGFloat = AetherVisual.overviewHeroMedallionSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    @ObservedObject private var menuBarIconController: AppMenuBarIconController
    let phase: Phase
    var size: CGFloat = ConnectionMedallion.heroSize
    let pausesWhenInactive: Bool
    let isVisible: Bool
    @State private var celebrationNonce = 0
    @State private var failureNonce = 0
    @State private var rippleVisible = false
    @State private var rippleExpanded = false
    @State private var rippleTask: Task<Void, Never>?

    init(
        phase: Phase,
        size: CGFloat = ConnectionMedallion.heroSize,
        pausesWhenInactive: Bool = true,
        isVisible: Bool = true,
        menuBarIconController: AppMenuBarIconController = .shared
    ) {
        self.phase = phase
        self.size = size
        self.pausesWhenInactive = pausesWhenInactive
        self.isVisible = isVisible
        self._menuBarIconController = ObservedObject(wrappedValue: menuBarIconController)
    }

    /// How far the halo ring and the connecting arc reach past the medallion,
    /// relative to its size so the compact medallion keeps the proportion.
    private var haloOutset: CGFloat { size * 0.10 }

    private var cornerBadgeDiameter: CGFloat { max(14, round(size * 0.36)) }

    var body: some View {
        let effectiveReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        let isContextPaused = !isVisible || (pausesWhenInactive && (controlActiveState == .inactive || !isMainWindowVisible))
        let shouldPauseMotion = effectiveReduceMotion || isContextPaused
        let syncEnabled = menuBarIconController.syncInAppIcons
        let option = menuBarIconController.currentIcon
        let isConnected = phase == .connected
        let symbolName = syncEnabled ? option.inAppSymbol(isConnected: isConnected) : phase.symbol
        let pointSize = syncEnabled ? size * 0.44 * option.opticalScale : size * 0.44
        let symbolWeight: Font.Weight = syncEnabled
            ? option.inAppSymbolWeight(isConnected: isConnected, containerSize: size)
            : .semibold
        let symbolOffset: CGSize = syncEnabled
            ? CGSize(width: size * option.opticalOffset.width, height: size * option.opticalOffset.height)
            : .zero

        ZStack {
            Circle()
                .fill(AetherVisual.instrumentChipSelected)
                .overlay {
                    Circle()
                        .strokeBorder(
                            (phase == .failed || phase == .recovering || phase == .connecting)
                                ? AetherVisual.tintBorder(phase.color)
                                : AetherVisual.instrumentChipSelectedStroke,
                            lineWidth: 1
                        )
                }
            Image(systemName: symbolName)
                .font(.system(size: pointSize, weight: symbolWeight))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(
                    phase == .disconnected
                        ? AnyShapeStyle(AetherVisual.secondaryText)
                        : AnyShapeStyle(Color.primary)
                )
                .opacity(phase == .failed ? 0.90 : 1.0)
                .offset(x: symbolOffset.width, y: symbolOffset.height)
                .aetherSymbolReplaceTransition(reduceMotion: effectiveReduceMotion)
                .symbolEffect(
                    .bounce.up.byLayer,
                    value: effectiveReduceMotion ? 0 : celebrationNonce
                )
                .symbolEffect(
                    .wiggle,
                    value: effectiveReduceMotion ? 0 : failureNonce
                )
                .symbolEffect(
                    .pulse.wholeSymbol,
                    options: .repeating,
                    isActive: !shouldPauseMotion && (phase == .connecting || phase == .recovering)
                )
        }
        .frame(width: size, height: size)
        .background {
            ZStack {
                if rippleVisible {
                    Circle()
                        .strokeBorder(
                            AetherVisual.atmosphereRippleStroke(phase.color),
                            lineWidth: AetherVisual.atmosphereRippleStrokeWidth
                        )
                        .scaleEffect(rippleExpanded ? 1.55 : 0.96)
                        .opacity(rippleExpanded ? 0 : 0.72)
                        .animation(AetherVisual.animation(AetherVisual.medallionRipple, reduceMotion: reduceMotion), value: rippleExpanded)
                }
                if phase != .disconnected {
                    Circle()
                        .fill(AetherVisual.medallionHaloGradient(for: phase.color, radius: size * 0.72))
                        .frame(width: size * 1.44, height: size * 1.44)
                }
            }
            .allowsHitTesting(false)
        }
        .overlay {
            ZStack {
                if phase.isTransitional {
                    TimelineView(
                        .animation(
                            minimumInterval: 1.0 / 30.0,
                            paused: effectiveReduceMotion || isContextPaused
                        )
                    ) { context in
                        Circle()
                            .trim(from: 0, to: 0.28)
                            .stroke(phase.color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .padding(-haloOutset)
                            .rotationEffect(.degrees(shouldPauseMotion ? -90 : angle(at: context.date)))
                    }
                    .transition(.opacity)
                }
            }
            .allowsHitTesting(false)
        }
        .overlay(alignment: .bottomTrailing) {
            if phase == .failed {
                MedallionCornerBadge(
                    symbol: "exclamationmark.circle.fill",
                    fillColor: phase.color,
                    diameter: cornerBadgeDiameter
                )
                .offset(x: AetherVisual.sMicro, y: AetherVisual.sMicro)
                .transition(.opacity)
            } else if phase == .recovering {
                MedallionCornerBadge(
                    symbol: "arrow.triangle.2.circlepath.circle.fill",
                    fillColor: phase.color,
                    diameter: cornerBadgeDiameter
                )
                .offset(x: AetherVisual.sMicro, y: AetherVisual.sMicro)
                .transition(.opacity)
            }
        }
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: phase)
        .onChange(of: phase) { oldPhase, newPhase in
            guard !AetherVisual.isReduceMotionEffective(reduceMotion) else { return }
            if newPhase == .connected && oldPhase != .connected {
                celebrationNonce &+= 1
                rippleTask?.cancel()
                rippleVisible = true
                rippleExpanded = false
                rippleTask = Task { @MainActor in
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    rippleExpanded = true
                    try? await Task.sleep(for: .milliseconds(760))
                    guard !Task.isCancelled else { return }
                    rippleVisible = false
                    rippleExpanded = false
                }
            } else if newPhase == .failed && oldPhase != .failed {
                failureNonce &+= 1
            }
        }
        .onDisappear { rippleTask?.cancel() }
        .onChange(of: menuBarIconController.currentIcon) { _, _ in
            guard !AetherVisual.isReduceMotionEffective(reduceMotion),
                  menuBarIconController.syncInAppIcons else { return }
            celebrationNonce &+= 1
        }
        .accessibilityHidden(true)
    }

    private func angle(at date: Date) -> Double {
        guard !AetherVisual.isReduceMotionEffective(reduceMotion) else { return -90 }
        return date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2 * 360
    }
}

private struct MedallionCornerBadge: View {
    let symbol: String
    let fillColor: Color
    let diameter: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(AetherDynamicSurfaceStyle(role: .stageCanvas))
                .frame(
                    width: diameter + AetherVisual.sMicro * 2,
                    height: diameter + AetherVisual.sMicro * 2
                )
            Image(systemName: symbol)
                .font(.system(size: diameter, weight: .bold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, fillColor)
                .frame(width: diameter, height: diameter)
        }
        .accessibilityHidden(true)
    }
}

/// A mode's effect beside its heading. It cross-fades when the choice
/// changes, so the sentence visibly follows the control.
struct ModeHint: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
            .lineLimit(1)
            .truncationMode(.tail)
            .contentTransition(.opacity)
            .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: text)
    }
}

// MARK: - Route rows

/// One System Settings-style row: a colour tile, a title, then the value or
/// control on the trailing edge.
struct OverviewRow<Trailing: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    var help: HelpTopic?
    /// Puts the trailing control below the title, for when a fixed-width
    /// control does not fit beside it.
    var isStacked = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        Group {
            if isStacked {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    label
                    trailing
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.vertical, AetherVisual.s2)
            } else {
                HStack(spacing: AetherVisual.s3) {
                    label
                    Spacer(minLength: AetherVisual.s3)
                    trailing
                }
            }
        }
        .frame(minHeight: AetherVisual.compactRowHeight)
        .padding(.horizontal, AetherVisual.s1)
    }

    private var label: some View {
        OverviewRowLabel(symbol: symbol, tint: tint, title: title, help: help)
    }
}

/// The restrained icon, title and help button that lead an Overview row.
private struct OverviewRowLabel: View {
    let symbol: String
    let tint: Color
    let title: String
    var help: HelpTopic?

    var body: some View {
        HStack(spacing: AetherVisual.s3) {
            AetherSubtleRowIcon(symbol: symbol, color: tint, size: AetherVisual.rowTileSize)
            HStack(spacing: AetherVisual.s1) {
                // Wraps rather than widening the row: long translations
                // pushed the page past a narrow window.
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let help {
                    AetherHelpButton(topic: help)
                        .controlSize(.small)
                }
            }
        }
    }
}

/// Compact local proxy address footer at the bottom of `controlsSection` with
/// one-click copy feedback (`doc.on.doc` -> `checkmark`).
private struct OverviewLocalProxyFooterRow: View {
    let httpPort: Int
    let socksPort: Int

    private var endpointLabel: String {
        "127.0.0.1:\(httpPort)"
    }

    private var copyURLString: String {
        "http://127.0.0.1:\(httpPort)"
    }

    private var tooltipText: String {
        "HTTP 127.0.0.1:\(httpPort) · SOCKS5 127.0.0.1:\(socksPort)"
    }

    var body: some View {
        HStack(spacing: AetherVisual.s2) {
            Text(verbatim: endpointLabel)
                .font(.caption.weight(.medium).monospaced().monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .accessibilityIdentifier("overview-local-proxy-address")
            Text(verbatim: "SOCKS :\(socksPort)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(AetherVisual.tertiaryText)
                .padding(.horizontal, AetherVisual.sCompact)
                .padding(.vertical, AetherVisual.sMicro)
                .background(
                    AetherVisual.subtleFill,
                    in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                )
                .lineLimit(1)
                .fixedSize()
            AetherCopyButton(
                title: Text(AppLocalization.string("Copy")),
                copiedTitle: Text(AppLocalization.string("Copied"))
            ) {
                NSPasteboard.general.clearContents()
                return NSPasteboard.general.setString(copyURLString, forType: .string)
            }
            .buttonStyle(.aetherGlassCapsule(tier: .inline))
            .lineLimit(1)
            .fixedSize()
            .accessibilityIdentifier("overview-copy-local-proxy")
        }
        .frame(minHeight: AetherVisual.controlHeightCompact)
        .help(Text(verbatim: tooltipText))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview-local-proxy-row")
    }
}

private extension HelpTopic {
    var body: String {
        var blocks: [String] = [title]
        for section in sections {
            if let heading = section.heading {
                blocks.append(heading)
            }
            blocks.append(contentsOf: section.lines)
        }
        return blocks.joined(separator: "\n")
    }
}

/// A mode row: title, hint and control on one line when they fit, without
/// the hint when only the title and control do, and the control below the
/// title otherwise (long translations, narrow windows).
private struct OverviewModeRow<Control: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    var help: HelpTopic? = nil
    let hint: String
    @ViewBuilder var control: Control

    var body: some View {
        OverviewAdaptiveRowLayout {
            OverviewRowLabel(symbol: symbol, tint: tint, title: title, help: help)
            // Proposed no width when it does not fit, it draws nothing
            // rather than a lone ellipsis, without duplicating via ViewThatFits.
            AetherSessionOptionalSlotLayout {
                ModeHint(text: hint)
            }
            .clipped()
            control
        }
        .frame(minHeight: AetherVisual.compactRowHeight)
        .padding(.horizontal, AetherVisual.s1)
    }
}

/// Lays out a mode row's label, hint and control. One instance of each
/// rather than `ViewThatFits` over three whole rows, which built and
/// measured a native segmented control for every candidate on each visit
/// to Overview (1.5.1).
private struct OverviewAdaptiveRowLayout: Layout {
    private enum Arrangement {
        case withHint
        case inline
        case stacked
    }

    private static let gap = AetherVisual.s3
    private static let stackedSpacing = AetherVisual.s2

    private func arrangement(width: CGFloat, subviews: Subviews) -> Arrangement {
        let label = subviews[0].sizeThatFits(.unspecified).width
        let hint = subviews[1].sizeThatFits(.unspecified).width
        let control = subviews[2].sizeThatFits(.unspecified).width
        if label + Self.gap + hint + Self.gap + control <= width { return .withHint }
        if label + Self.gap + control <= width { return .inline }
        return .stacked
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let control = subviews[2].sizeThatFits(.unspecified)
        let label = subviews[0].sizeThatFits(.unspecified)
        let hint = subviews[1].sizeThatFits(.unspecified)
        // A zero-width probe asks for a minimum: answer with one line rather
        // than a label wrapped to nothing.
        guard let proposedWidth = proposal.width, proposedWidth >= 1, proposedWidth.isFinite else {
            return CGSize(width: 0, height: max(label.height, hint.height, control.height))
        }
        let width = proposedWidth
        switch arrangement(width: width, subviews: subviews) {
        case .withHint, .inline:
            return CGSize(width: width, height: max(label.height, hint.height, control.height))
        case .stacked:
            let wrapped = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
            return CGSize(
                width: width,
                height: Self.stackedSpacing * 3 + wrapped.height + control.height
            )
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let control = subviews[2].sizeThatFits(.unspecified)
        let hidden = ProposedViewSize(width: 0, height: 0)
        switch arrangement(width: bounds.width, subviews: subviews) {
        case .withHint, .inline:
            let showsHint = arrangement(width: bounds.width, subviews: subviews) == .withHint
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
            subviews[1].place(
                at: CGPoint(x: bounds.maxX - control.width - Self.gap, y: bounds.midY),
                anchor: .trailing,
                proposal: showsHint ? .unspecified : hidden
            )
        case .stacked:
            let wrapped = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + Self.stackedSpacing),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: nil)
            )
            subviews[2].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + Self.stackedSpacing * 2 + wrapped.height),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: control.height)
            )
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY), proposal: hidden)
        }
    }
}

struct OverviewRowDivider: View {
    var body: some View {
        AetherInstrumentHairline(leadingInset: AetherVisual.rowDividerInset)
    }
}

private struct OverviewDrawerProxyLookup {
    let summaries: [String: ProxyConfigurationSummary]
    let protocolsByName: [String: String]
    let transportsByName: [String: String]
    let dialersByName: [String: String]
    let unsupportedNames: Set<String>
    let groupNames: Set<String>

    static let empty = OverviewDrawerProxyLookup(
        summaries: [:],
        protocolsByName: [:],
        transportsByName: [:],
        dialersByName: [:],
        unsupportedNames: [],
        groupNames: []
    )

    static func build(from summary: ProfileConfigurationSummary?) -> OverviewDrawerProxyLookup {
        guard let summary else { return .empty }
        var summaries: [String: ProxyConfigurationSummary] = [:]
        summaries.reserveCapacity(summary.proxies.count)
        var protocolsByName: [String: String] = [:]
        protocolsByName.reserveCapacity(summary.proxies.count)
        var transportsByName: [String: String] = [:]
        var dialersByName: [String: String] = [:]
        var unsupportedNames: Set<String> = []
        for proxy in summary.proxies {
            if summaries[proxy.name] == nil {
                summaries[proxy.name] = proxy
            }
            protocolsByName[proxy.name] = proxy.protocolName
            if let transport = proxy.transportName {
                transportsByName[proxy.name] = transport
            }
            if let dialer = proxy.dialerProxy {
                dialersByName[proxy.name] = dialer
            }
            if !proxy.recognition.isSelectable {
                unsupportedNames.insert(proxy.name)
            }
        }
        let groupNames = Set(summary.proxyGroups.map(\.name))
        return OverviewDrawerProxyLookup(
            summaries: summaries,
            protocolsByName: protocolsByName,
            transportsByName: transportsByName,
            dialersByName: dialersByName,
            unsupportedNames: unsupportedNames,
            groupNames: groupNames
        )
    }
}

/// Drawer toolbar: keeps the group switcher leading and utility controls trailing
/// on one line when both fit, or stacks them cleanly on narrower widths.
private struct OverviewDrawerToolbarLayout: Layout {
    private static let gap = AetherVisual.s2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 2 else {
            return subviews.first?.sizeThatFits(proposal) ?? .zero
        }
        let group = subviews[0].sizeThatFits(.unspecified)
        let controls = subviews[1].sizeThatFits(.unspecified)
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: max(group.height, controls.height))
        }
        if group.width + Self.gap + controls.width <= width {
            return CGSize(width: width, height: max(group.height, controls.height))
        }
        let wrappedGroup = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let wrappedControls = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(
            width: width,
            height: wrappedGroup.height + Self.gap + wrappedControls.height
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else {
            subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
            return
        }
        let group = subviews[0].sizeThatFits(.unspecified)
        let controls = subviews[1].sizeThatFits(.unspecified)
        if group.width + Self.gap + controls.width <= bounds.width {
            let groupMaxWidth = max(0, bounds.width - controls.width - Self.gap)
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(width: min(group.width, groupMaxWidth), height: nil)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY),
                anchor: .trailing,
                proposal: .unspecified
            )
        } else {
            let wrappedGroup = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: nil)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + wrappedGroup.height + Self.gap),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: nil)
            )
        }
    }
}

// BEGIN OverviewExitDrawerPolicy
enum OverviewExitDrawerPolicy {
    private static let metadataTokens = [
        "剩余流量", "套餐到期", "过期时间", "距离下次重置", "已用流量", "重置流量", "流量重置",
        "expire", "remaining", "traffic", "官网:", "官网：", "网址:", "网址："
    ]

    static func isSubscriptionNotice(_ member: String) -> Bool {
        let trimmed = member.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        let lower = trimmed.lowercased()
        return metadataTokens.contains { lower.contains($0.lowercased()) }
    }

    static func selectableGroups(
        in groups: [ProxyGroupConfigurationSummary]
    ) -> [ProxyGroupConfigurationSummary] {
        groups.filter {
            $0.strategy.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "select"
                && $0.name.uppercased() != "GLOBAL"
        }
    }

    static func switcherGroups(
        in groups: [ProxyGroupConfigurationSummary]
    ) -> [ProxyGroupConfigurationSummary] {
        groups.filter { $0.name.uppercased() != "GLOBAL" }
    }

    static func displayMembers(from members: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for member in members where !isSubscriptionNotice(member) {
            if seen.insert(member).inserted {
                result.append(member)
            }
        }
        return result
    }

    static func shouldShowSearch(memberCount: Int) -> Bool {
        memberCount > 6
    }

    static func filterMembers(
        _ members: [String],
        query: String,
        protocolByName: [String: String],
        transportByName: [String: String],
        dialerByName: [String: String]
    ) -> [String] {
        NodeRegion.filterMembers(
            members,
            protocolByName: protocolByName,
            transportByName: transportByName,
            dialerByName: dialerByName,
            query: query,
            hideTimedOut: false,
            isTimedOut: { _ in false },
            selectedMember: nil
        )
    }

    static func resolvedActiveGroup(
        mode: RoutingMode,
        selectedGroupName: String?,
        primaryGroup: ProxyGroupConfigurationSummary?,
        manualGroups: [ProxyGroupConfigurationSummary],
        globalGroup: @autoclosure () -> ProxyGroupConfigurationSummary?
    ) -> ProxyGroupConfigurationSummary? {
        switch mode {
        case .global:
            return globalGroup()
        case .rule, .direct:
            if let selectedGroupName,
               let matched = manualGroups.first(where: { $0.name == selectedGroupName }) {
                return matched
            }
            if let primaryGroup,
               manualGroups.contains(where: { $0.name == primaryGroup.name }) {
                return primaryGroup
            }
            return manualGroups.first ?? primaryGroup ?? globalGroup()
        }
    }

    static func shouldSwitchToManualBeforeSelecting(
        groupName: String,
        isFastestMode: Bool
    ) -> Bool {
        groupName.uppercased() != "GLOBAL" && isFastestMode
    }

    static func protocolBadgeLabel(
        for member: String,
        protocolsByName: [String: String],
        groupNames: Set<String>
    ) -> String? {
        let upper = member.uppercased()
        if upper == "DIRECT" || upper == "REJECT" || upper == "REJECT-DROP" {
            return upper
        }
        if groupNames.contains(member) {
            return "GROUP"
        }
        if let proto = protocolsByName[member]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !proto.isEmpty {
            return proto.uppercased()
        }
        return nil
    }
}
// END OverviewExitDrawerPolicy

/// The exit node; clicking expands an inline drawer in Rule/Global mode so nodes can be
/// switched right from Overview without leaving the page.
private struct OverviewExitRow: View {
    @Environment(\.aetherPageActive) private var pageActive
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    @EnvironmentObject private var tunnel: TunnelManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .body) private var drawerRowHeight: CGFloat = AetherVisual.tableRowHeight
    @State private var isExpanded = false
    @State private var selectedGroupName: String?
    @State private var searchText = ""
    @State private var pendingMember: String?
    @State private var cachedSummary: ProfileConfigurationSummary?
    @State private var cachedProxyLookup = OverviewDrawerProxyLookup.empty

    private var activeProfileID: UUID? {
        tunnel.activeProfileID
    }

    private var exitRefreshTaskID: String {
        "\(activeProfileID?.uuidString ?? "none"):\(primaryGroupName ?? ""):\(tunnel.isConnected):\(effectiveRoutingMode.rawValue)"
    }

    private var effectiveRoutingMode: RoutingMode {
        tunnel.effectiveRoutingMode
    }

    private var allGroups: [ProxyGroupConfigurationSummary] {
        tunnel.activeProfileSummary?.proxyGroups ?? []
    }

    private var manualGroups: [ProxyGroupConfigurationSummary] {
        OverviewExitDrawerPolicy.switcherGroups(in: allGroups)
    }

    private var activeDrawerGroup: ProxyGroupConfigurationSummary? {
        OverviewExitDrawerPolicy.resolvedActiveGroup(
            mode: effectiveRoutingMode,
            selectedGroupName: selectedGroupName,
            primaryGroup: tunnel.resolvedPrimaryNodeSelectionGroup(),
            manualGroups: manualGroups,
            globalGroup: tunnel.globalProxyGroup ?? tunnel.menuGlobalProxyGroup
        )
    }

    private var resolvedProxyLookup: OverviewDrawerProxyLookup {
        if cachedSummary == tunnel.activeProfileSummary,
           !(tunnel.activeProfileSummary != nil && cachedSummary == nil) {
            return cachedProxyLookup
        }
        return OverviewDrawerProxyLookup.build(from: tunnel.activeProfileSummary)
    }

    private func refreshProxyLookup() {
        cachedSummary = tunnel.activeProfileSummary
        cachedProxyLookup = OverviewDrawerProxyLookup.build(from: tunnel.activeProfileSummary)
    }

    var body: some View {
        let _ = locale
        let outlet = ActiveOutlet(tunnel: tunnel)
        let drawerGroup = activeDrawerGroup

        let chipShape = RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous)
        Button {
            if drawerGroup == nil {
                isExpanded = false
                NotificationCenter.default.post(
                    name: .aetherRouteNavigateToSection,
                    object: AppSection.proxies.rawValue
                )
            } else {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: AetherVisual.sCompact) {
                if let outlet {
                    if outlet.isDirectMode {
                        Text(verbatim: outlet.resolvedNode)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityIdentifier("overview-active-outlet-node")
                    } else {
                        let node = outlet.resolvedNode
                        AetherRegionCode(name: node, reservesSlot: false)
                        Text(verbatim: node)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityIdentifier("overview-active-outlet-node")
                        HeaderLatencyLeaf(
                            groupName: outlet.groupName,
                            member: outlet.node,
                            latencyStore: tunnel.latencyStore,
                            tunnel: tunnel
                        )
                        .fixedSize(horizontal: true, vertical: false)
                    }
                } else {
                    Text(AppLocalization.string("Choose a node"))
                        .font(.callout)
                        .foregroundStyle(AetherVisual.secondaryText)
                }
                Image(
                    systemName: drawerGroup == nil
                        ? "chevron.right"
                        : (isExpanded ? "chevron.up" : "chevron.down")
                )
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isExpanded ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.tertiaryText))
            }
            .padding(.horizontal, AetherVisual.s2)
            .frame(minHeight: AetherVisual.controlHeightCompact)
            .background(
                isExpanded ? AetherVisual.instrumentChipSelected : AetherVisual.instrumentChipTrack,
                in: chipShape
            )
            .overlay {
                chipShape.strokeBorder(
                    isExpanded ? AetherVisual.instrumentChipSelectedStroke : AetherVisual.subtleHairlineStroke,
                    lineWidth: 0.5
                )
            }
            .contentShape(chipShape)
        }
        .buttonStyle(.aetherLiquidChip)
        .accessibilityElement(children: .combine)
        .accessibilityHint(
            drawerGroup == nil
                ? AppLocalization.string("Opens Proxies to change the node")
                : AppLocalization.string("Expands node list to switch the exit node")
        )
        .accessibilityIdentifier("overview-active-outlet")
        .popover(
            isPresented: Binding(
                get: { isExpanded && drawerGroup != nil },
                set: { newValue in isExpanded = newValue }
            ),
            arrowEdge: .bottom
        ) {
            if let group = activeDrawerGroup {
                drawerContent(for: group)
                    .frame(width: AetherVisual.exitNodePopoverWidth)
                    .environmentObject(tunnel)
            }
        }
        // The selection is read from the extension (or the profile while
        // disconnected); without this the row said "Choose a node" until
        // the Proxies page had been opened once.
        .task(id: pageActive ? exitRefreshTaskID : nil) {
            guard pageActive else { return }
            if effectiveRoutingMode == .global {
                tunnel.seedGlobalSelectionIfNeeded()
                await tunnel.refreshProxySelection(group: "GLOBAL")
            }
            guard let primaryGroupName else { return }
            await tunnel.refreshProxySelection(group: primaryGroupName)
        }
        .onChange(of: effectiveRoutingMode) { _, _ in
            searchText = ""
        }
        .onChange(of: tunnel.activeProfileID) { _, _ in
            selectedGroupName = nil
            searchText = ""
            pendingMember = nil
            cachedSummary = nil
            cachedProxyLookup = .empty
        }
        .onChange(of: tunnel.activeProfileSummary) { _, _ in
            cachedSummary = nil
            cachedProxyLookup = .empty
        }
        .onChange(of: isExpanded) { _, expanded in
            if expanded {
                refreshProxyLookup()
            }
        }
    }

    private func drawerContent(for group: ProxyGroupConfigurationSummary) -> some View {
        let rawMembers = group.name == "GLOBAL"
            ? group.members
            : (tunnel.proxySelections[group.name]?.members ?? group.members)
        let cleanMembers = OverviewExitDrawerPolicy.displayMembers(from: rawMembers)
        let lookup = resolvedProxyLookup
        let filteredMembers = OverviewExitDrawerPolicy.filterMembers(
            cleanMembers,
            query: searchText,
            protocolByName: lookup.protocolsByName,
            transportByName: lookup.transportsByName,
            dialerByName: lookup.dialersByName
        )
        let selectedMember = resolvedSelectedMember(for: group)
        let showsFastestNote = OverviewExitDrawerPolicy.shouldSwitchToManualBeforeSelecting(
            groupName: group.name,
            isFastestMode: tunnel.proxySelectionMode(for: group.name) == .fastest
        )
        let isSelectGroup = group.strategy.lowercased() == "select"
        let selectionMode = tunnel.proxySelectionMode(for: group.name)

        return VStack(alignment: .leading, spacing: AetherVisual.s2) {
            if effectiveRoutingMode == .direct {
                HStack(spacing: AetherVisual.s2) {
                    Image(systemName: "info.circle.fill")
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .accessibilityHidden(true)
                    Text(
                        AppLocalization.string("Direct mode routes all traffic without a proxy. Selected node takes effect in Rule or Global mode.")
                    )
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("overview-outlet-direct-mode-banner")

                    Button {
                        Task { await tunnel.setRoutingMode(.rule) }
                    } label: {
                        Text(
                            AppLocalization.string("Switch to Rule Mode")
                        )
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("overview-outlet-switch-to-rule")
                }
                .padding(.horizontal, AetherVisual.s2)
                .padding(.vertical, AetherVisual.sCompact)
                .background(
                    AetherVisual.subtleFill,
                    in: RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                )
            }

            OverviewDrawerToolbarLayout {
                groupToolbarSwitcher(activeGroup: group)
                AetherFlowLayout(spacing: AetherVisual.sCompact) {
                    if OverviewExitDrawerPolicy.shouldShowSearch(memberCount: cleanMembers.count) {
                        AetherSearchField(
                            text: $searchText,
                            prompt: AppLocalization.string("Search nodes"),
                            accessibilityIdentifier: "overview-outlet-search"
                        )
                        .frame(width: AetherVisual.searchFieldMinWidth)
                    }
                    DrawerTestLatencyButton(
                        groupName: group.name,
                        latencyStore: tunnel.latencyStore,
                        action: {
                            Task { await tunnel.testProxyLatency(group: group.name) }
                        },
                        cancelAction: {
                            tunnel.cancelProxyLatency(group: group.name)
                        }
                    )

                    Button {
                        isExpanded = false
                        NotificationCenter.default.post(
                            name: .aetherRouteNavigateToSection,
                            object: AppSection.proxies.rawValue
                        )
                    } label: {
                        HStack(spacing: AetherVisual.sMicro) {
                            Text(AppLocalization.string("Open Proxies"))
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .lineLimit(1)
                    }
                    .aetherButton()
                    .controlSize(.small)
                    .accessibilityIdentifier("overview-outlet-open-proxies")
                }
            }

            if !isSelectGroup {
                Text(
                    group.strategy.lowercased() == "load-balance"
                        ? AppLocalization.string("Load-balanced across available nodes")
                        : AppLocalization.string("Managed automatically by this group's strategy")
                )
                .font(.caption2)
                .foregroundStyle(AetherVisual.secondaryText)
                .accessibilityIdentifier("overview-outlet-auto-strategy-note")
            } else if showsFastestNote {
                Text(
                    AppLocalization.string("Auto-fastest active · click any node to switch to manual")
                )
                .font(.caption2)
                .foregroundStyle(AetherVisual.secondaryText)
                .accessibilityIdentifier("overview-outlet-fastest-note")
            } else if selectionMode == .failover {
                Text(
                    AppLocalization.string("Failover active · click any node to set preferred node")
                )
                .font(.caption2)
                .foregroundStyle(AetherVisual.secondaryText)
                .accessibilityIdentifier("overview-outlet-failover-note")
            }

            if let message = tunnel.proxySelectionMessages[group.name] {
                AetherInlineMessage(text: message, kind: .failure, isCompact: true)
                    .accessibilityIdentifier("overview-outlet-selection-message")
            }

            if cleanMembers.isEmpty {
                Text(AppLocalization.string("No nodes available"))
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, AetherVisual.s3)
            } else if filteredMembers.isEmpty {
                VStack(spacing: AetherVisual.s2) {
                    Text(AppLocalization.string("No matching nodes"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                    if !searchText.isEmpty {
                        Button(AppLocalization.string("Clear search")) {
                            searchText = ""
                        }
                        .aetherButton()
                        .controlSize(.small)
                        .accessibilityIdentifier("overview-outlet-clear-search")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, AetherVisual.s3)
            } else {
                let deterministicHeight = min(
                    CGFloat(filteredMembers.count) * drawerRowHeight
                        + CGFloat(max(0, filteredMembers.count - 1)) * AetherVisual.sMicro,
                    AetherVisual.exitNodePopoverListMaxHeight
                )
                ScrollView {
                    LazyVStack(spacing: AetherVisual.sMicro) {
                        ForEach(filteredMembers, id: \.self) { member in
                            drawerNodeRow(
                                member: member,
                                group: group,
                                isSelected: member == selectedMember,
                                isUnavailable: lookup.unsupportedNames.contains(member),
                                proxySummary: lookup.summaries[member],
                                badgeLabel: OverviewExitDrawerPolicy.protocolBadgeLabel(
                                    for: member,
                                    protocolsByName: lookup.protocolsByName,
                                    groupNames: lookup.groupNames
                                )
                            )
                        }
                    }
                }
                .frame(height: deterministicHeight)
                .frame(maxHeight: AetherVisual.exitNodePopoverListMaxHeight)
            }
        }
        .padding(AetherVisual.s3)
        .background(AetherVisual.popoverSlateBackground)
        .aetherWindowTransparencyRoot()
        .task(id: "\(activeProfileID?.uuidString ?? "none"):\(group.name):\(tunnel.isConnected)") {
            if group.name == "GLOBAL" {
                tunnel.seedGlobalSelectionIfNeeded()
            }
            await tunnel.refreshProxySelection(group: group.name)
            guard !Task.isCancelled else { return }
            if tunnel.isConnected {
                await tunnel.refreshProxyLatencyIfNeeded(group: group.name)
            }
        }
    }

    @ViewBuilder
    private func groupToolbarSwitcher(activeGroup: ProxyGroupConfigurationSummary) -> some View {
        if effectiveRoutingMode == .global {
            groupPillLabel(proxyGroupDisplayName("GLOBAL"), isSelected: true)
                .accessibilityIdentifier("overview-outlet-group-GLOBAL")
        } else if manualGroups.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AetherVisual.s1) {
                    ForEach(manualGroups) { candidate in
                        let isSelectedGroup = candidate.name == activeGroup.name
                        Button {
                            withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                                selectedGroupName = candidate.name
                                searchText = ""
                            }
                            Task {
                                await tunnel.refreshProxySelection(group: candidate.name)
                            }
                        } label: {
                            groupPillLabel(candidate.name, isSelected: isSelectedGroup)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("overview-outlet-group-\(candidate.name)")
                    }
                }
            }
        } else {
            groupPillLabel(activeGroup.name, isSelected: true)
                .accessibilityIdentifier("overview-outlet-group-\(activeGroup.name)")
        }
    }

    private func groupPillLabel(_ title: String, isSelected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous)
        return Text(verbatim: title)
            .font(.caption.weight(isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
            .lineLimit(1)
            .padding(.horizontal, AetherVisual.pillHorizontalPadding)
            .padding(.vertical, AetherVisual.pillVerticalPadding)
            .background(
                isSelected ? AetherVisual.instrumentChipSelected : AetherVisual.instrumentChipTrack,
                in: shape
            )
            .overlay {
                shape
                    .strokeBorder(
                        isSelected ? AetherVisual.instrumentChipSelectedStroke : AetherVisual.subtleHairlineStroke,
                        lineWidth: 0.5
                    )
            }
    }

    private func drawerNodeRow(
        member: String,
        group: ProxyGroupConfigurationSummary,
        isSelected: Bool,
        isUnavailable: Bool,
        proxySummary: ProxyConfigurationSummary?,
        badgeLabel: String?
    ) -> some View {
        let isSwitchingThis = pendingMember == member
        let isAutoStrategy = group.strategy.lowercased() != "select"
        let isSelectionDisabled = pendingMember != nil
            || tunnel.proxySelectionRequests.contains(group.name)
            || tunnel.isTransitioning
            || tunnel.isSwitchingNetworkEngine
            || isAutoStrategy
            || isUnavailable

        return Button {
            let needsManualSwitch = OverviewExitDrawerPolicy.shouldSwitchToManualBeforeSelecting(
                groupName: group.name,
                isFastestMode: tunnel.proxySelectionMode(for: group.name) == .fastest
            )
            guard needsManualSwitch || member != resolvedSelectedMember(for: group) else {
                isExpanded = false
                return
            }
            pendingMember = member
            isExpanded = false
            Task {
                defer { pendingMember = nil }
                if group.name == "GLOBAL" {
                    await tunnel.selectGlobalOutlet(member)
                } else {
                    if OverviewExitDrawerPolicy.shouldSwitchToManualBeforeSelecting(
                        groupName: group.name,
                        isFastestMode: tunnel.proxySelectionMode(for: group.name) == .fastest
                    ) {
                        await tunnel.setProxySelectionMode(.manual, for: group.name)
                    }
                    await tunnel.selectProxy(group: group.name, member: member)
                }
            }
        } label: {
            HStack(spacing: AetherVisual.s2) {
                if isSwitchingThis {
                    AetherMiniSpinner()
                        .frame(width: AetherVisual.s3)
                } else if isSelected {
                    Circle()
                        .fill(AetherVisual.liquidConnectedGreen)
                        .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                        .frame(width: AetherVisual.s3)
                        .accessibilityHidden(true)
                } else {
                    Circle()
                        .strokeBorder(AetherVisual.tertiaryText, lineWidth: 1)
                        .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                        .frame(width: AetherVisual.s3)
                        .accessibilityHidden(true)
                }
                AetherRegionCode(name: member, reservesSlot: true)
                Text(verbatim: member)
                    .font(.callout.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let badgeLabel {
                    AetherProtocolBadge(
                        type: badgeLabel,
                        transport: proxySummary?.transportName
                    )
                }
                DrawerNodeLatencyLeaf(
                    groupName: group.name,
                    member: member,
                    isUnavailable: isUnavailable,
                    latencyStore: tunnel.latencyStore,
                    tunnel: tunnel
                )
            }
            .padding(.horizontal, AetherVisual.s2)
            .padding(.vertical, AetherVisual.sCompact)
            .contentShape(RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous))
        }
        .buttonStyle(.aetherInteractiveRow(isActive: isSelected, cornerRadius: AetherVisual.instrumentChipRadius))
        .disabled(isSelectionDisabled)
        .opacity((isAutoStrategy || isUnavailable) ? 0.55 : 1)
        .accessibilityIdentifier("overview-outlet-node-\(member)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func resolvedSelectedMember(for group: ProxyGroupConfigurationSummary) -> String? {
        if group.name == "GLOBAL" {
            return tunnel.proxySelections["GLOBAL"]?.selectedMember
                ?? tunnel.activeProfileSummary.flatMap { TunnelManager.resolvedGlobalTargetMember(in: $0) }
        }
        if group.strategy.lowercased() != "select" {
            return tunnel.resolvedAutomaticGroupMember(for: group.name)
        }
        return tunnel.proxySelections[group.name]?.selectedMember
    }

    private var primaryGroupName: String? {
        tunnel.resolvedPrimaryNodeSelectionGroup()?.name
    }

    private struct HeaderLatencyLeaf: View {
        let groupName: String
        let member: String
        @ObservedObject var latencyStore: ProxyLatencyStore
        let tunnel: TunnelManager

        var body: some View {
            let _ = latencyStore.proxyLatencies[groupName]
            let _ = latencyStore.proxyLatencyRequests.contains(groupName)
            let _ = latencyStore.memberLatencyRequests
            let resolved = tunnel.resolvedOutletLatencyStatus(groupName: groupName, selectedMember: member)
            if case let .responded(ms) = resolved.status {
                Text(verbatim: "\(ms) ms")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(
                        ms < 400
                            ? AnyShapeStyle(AetherReadableTint(color: .green))
                            : (ms <= 1200
                                ? AnyShapeStyle(AetherReadableTint(color: .orange))
                                : AnyShapeStyle(AetherReadableTint(color: .red)))
                    )
                    .aetherNumericValue(resolved.status)
            } else if resolved.status != .untested || tunnel.isConnected {
                ProxyLatencyText(status: resolved.status)
            }
        }
    }

    private struct DrawerTestLatencyButton: View {
        let groupName: String
        @ObservedObject var latencyStore: ProxyLatencyStore
        let action: () -> Void
        let cancelAction: () -> Void

        var body: some View {
            let isTestingGroup = latencyStore.proxyLatencyRequests.contains(groupName)
            Button(action: isTestingGroup ? cancelAction : action) {
                if isTestingGroup {
                    HStack(spacing: AetherVisual.s1) {
                        AetherMiniSpinner()
                        Text(AppLocalization.string("Cancel"))
                    }
                } else {
                    Label(AppLocalization.string("Test latency"), systemImage: "bolt")
                }
            }
            .aetherButton()
            .controlSize(.small)
            .accessibilityIdentifier(isTestingGroup ? "overview-outlet-latency-cancel" : "overview-outlet-latency")
        }
    }

    private struct DrawerNodeLatencyLeaf: View {
        let groupName: String
        let member: String
        let isUnavailable: Bool
        @ObservedObject var latencyStore: ProxyLatencyStore
        let tunnel: TunnelManager

        var body: some View {
            let _ = latencyStore.proxyLatencies[groupName]
            let _ = latencyStore.proxyLatencyRequests.contains(groupName)
            let _ = latencyStore.memberLatencyRequests
            let resolved: (status: ProxyLatencyStatus, confidence: ProxyLatencyConfidence) = isUnavailable
                ? (.timedOut, tunnel.latencyConfidence(group: groupName, member: member))
                : tunnel.resolvedOutletLatencyStatus(groupName: groupName, selectedMember: member)
            ProxyLatencyText(
                status: resolved.status,
                confidence: resolved.confidence
            )
        }
    }
}

/// Routing mode and network engine. Takes plain values rather than observing
/// the tunnel, so the native segmented controls only update when a mode
/// actually changes.
private struct OverviewModeRows: View, @MainActor Equatable {
    let networkEngineMode: NetworkEngineMode
    let routingMode: RoutingMode
    let canChangeNetworkEngine: Bool
    let canChangeRoutingMode: Bool
    let locale: Locale
    let selectNetworkEngine: (NetworkEngineMode) -> Void
    let selectRoutingMode: (RoutingMode) -> Void

    @MainActor static func == (lhs: OverviewModeRows, rhs: OverviewModeRows) -> Bool {
        lhs.networkEngineMode == rhs.networkEngineMode
            && lhs.routingMode == rhs.routingMode
            && lhs.canChangeNetworkEngine == rhs.canChangeNetworkEngine
            && lhs.canChangeRoutingMode == rhs.canChangeRoutingMode
            && lhs.locale == rhs.locale
    }

    var body: some View {
        OverviewBentoTwoColumnLayout(
            minWidth: AetherVisual.overviewBentoMinWidth,
            leadingFraction: 0.50,
            spacing: 0
        ) {
            HStack(spacing: AetherVisual.s2) {
                cellHeader(symbol: "arrow.triangle.branch", title: AppLocalization.string("Routing mode"))
                Spacer(minLength: AetherVisual.s2)
                routingPicker
                    .fixedSize()
                    .help(Text(verbatim: HelpTopic.routingMode.body))
            }
            .padding(.horizontal, AetherVisual.s4)
            .padding(.vertical, AetherVisual.s3)
            .frame(maxWidth: .infinity, alignment: .leading)

#if AETHERROUTE_INDEPENDENT
            HStack(spacing: AetherVisual.s2) {
                cellHeader(symbol: "cpu", title: AppLocalization.string("Network engine"))
                Spacer(minLength: AetherVisual.s2)
                enginePicker
                    .fixedSize()
                    .help(Text(verbatim: HelpTopic.networkEngine.body))
            }
            .padding(.horizontal, AetherVisual.s4)
            .padding(.vertical, AetherVisual.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(AetherVisual.subtleHairlineStroke)
                    .frame(width: 0.5)
            }
#endif
        }
    }

    private func cellHeader(symbol: String, title: String) -> some View {
        HStack(spacing: AetherVisual.sCompact) {
            Image(systemName: symbol)
                .font(.caption.weight(.medium))
                .foregroundStyle(AetherVisual.secondaryText)
                .accessibilityHidden(true)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var routingPicker: some View {
        RoutingModeSegmentedControl(
            selection: Binding(
                get: { routingMode },
                set: { mode in selectRoutingMode(mode) }
            ),
            isEnabled: canChangeRoutingMode,
            fillsWidth: false
        )
    }

#if AETHERROUTE_INDEPENDENT
    private var enginePicker: some View {
        NetworkEngineSegmentedControl(
            selection: Binding(
                get: { networkEngineMode },
                set: { mode in selectNetworkEngine(mode) }
            ),
            isEnabled: canChangeNetworkEngine,
            usesShortTitles: true,
            fillsWidth: false
        )
    }
#endif
}

#if AETHERROUTE_INDEPENDENT
struct NetworkEngineSegmentedControl: NSViewRepresentable {
    @Binding var selection: NetworkEngineMode
    let isEnabled: Bool
    /// The menu bar panel: see `NSSegmentedControl.markSelectedSegment`.
    var marksSelection = false
    /// Short engine names, for the narrow menu bar panel and Bento control column.
    var usesShortTitles = false
    /// Expands segments evenly to fill the offered width when stacked.
    var fillsWidth = false

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    private func title(_ mode: NetworkEngineMode) -> String {
        usesShortTitles ? mode.shortTitle : mode.localizedTitle
    }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: NetworkEngineMode.allCases.map(title),
            trackingMode: .selectOne,
            target: context.coordinator,
            action: #selector(Coordinator.selectionChanged(_:))
        )
        control.installLiquidGlassCell()
        configure(control)
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.selection = $selection
        control.installLiquidGlassCell()
        configure(control, context: context)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView control: NSSegmentedControl,
        context: Context
    ) -> CGSize? {
        let intrinsicHeight = control.intrinsicContentSize.height
        let height = marksSelection ? max(intrinsicHeight, 26) : max(intrinsicHeight, AetherVisual.controlHeightCompact)
        let titles = NetworkEngineMode.allCases.map(title)
        let targetSize = Self.resolvedControlSize(context.environment.controlSize)
        if marksSelection {
            let proportionalWidth = titles.reduce(CGFloat(0)) { total, label in
                total + AetherSegmentedPicker<NetworkEngineMode>.measureSegmentWidth(
                    for: [label],
                    controlSize: targetSize,
                    dynamicTypeSize: context.environment.dynamicTypeSize
                )
            }
            return CGSize(width: proportionalWidth, height: height)
        }
        let segmentWidth = AetherSegmentedPicker<NetworkEngineMode>.measureSegmentWidth(
            for: titles,
            controlSize: targetSize,
            dynamicTypeSize: context.environment.dynamicTypeSize
        )
        let naturalWidth = max(fillsWidth ? 200 : 240, segmentWidth * CGFloat(titles.count))
        if fillsWidth, let proposedWidth = proposal.width, proposedWidth >= 1, proposedWidth.isFinite {
            return CGSize(width: proposedWidth, height: height)
        }
        return CGSize(width: naturalWidth, height: height)
    }

    private static func resolvedControlSize(_ controlSize: ControlSize) -> NSControl.ControlSize {
        switch controlSize {
        case .mini: .mini
        case .small: .small
        case .large, .extraLarge: .large
        default: .regular
        }
    }

    private func configure(_ control: NSSegmentedControl, context: Context? = nil) {
        let modes = NetworkEngineMode.allCases
        for (index, mode) in modes.enumerated() {
            let label = title(mode)
            if control.label(forSegment: index) != label {
                control.setLabel(label, forSegment: index)
            }
            let tip = mode.localizedTitle
            if control.toolTip(forSegment: index) != tip {
                control.setToolTip(tip, forSegment: index)
            }
        }
        let targetSegment = modes.firstIndex(of: selection) ?? -1
        if control.selectedSegment != targetSegment {
            control.selectedSegment = targetSegment
        }
        if control.isEnabled != isEnabled {
            control.isEnabled = isEnabled
        }
        if marksSelection {
            for index in 0..<modes.count where control.image(forSegment: index) != nil {
                control.setImage(nil, forSegment: index)
            }
        } else if fillsWidth {
            for index in 0..<modes.count where control.width(forSegment: index) != 0 {
                control.setWidth(0, forSegment: index)
            }
        } else {
            let titles = modes.map(title)
            let targetSize = Self.resolvedControlSize(context?.environment.controlSize ?? .regular)
            let dynamicType = context?.environment.dynamicTypeSize ?? .large
            let minSegmentWidth = AetherSegmentedPicker<NetworkEngineMode>.measureSegmentWidth(
                for: titles,
                controlSize: targetSize,
                dynamicTypeSize: dynamicType
            )
            let equalWidth = max(minSegmentWidth, 240 / CGFloat(max(1, modes.count)))
            for index in 0..<modes.count where control.width(forSegment: index) != equalWidth {
                control.setWidth(equalWidth, forSegment: index)
            }
        }
        let targetDistribution: NSSegmentedControl.Distribution = marksSelection
            ? .fillProportionally
            : (fillsWidth ? .fillEqually : .fit)
        if control.segmentDistribution != targetDistribution {
            control.segmentDistribution = targetDistribution
        }
        if control.contentHuggingPriority(for: .horizontal) != .defaultLow {
            control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        }
        if control.accessibilityIdentifier() != "network-engine-picker" {
            control.setAccessibilityIdentifier("network-engine-picker")
        }
        let accessibilityLabel = AppLocalization.string("Network engine")
        if control.accessibilityLabel() != accessibilityLabel {
            control.setAccessibilityLabel(accessibilityLabel)
        }
    }

    final class Coordinator: NSObject {
        var selection: Binding<NetworkEngineMode>

        init(selection: Binding<NetworkEngineMode>) {
            self.selection = selection
        }

        @MainActor @objc func selectionChanged(_ sender: NSSegmentedControl) {
            let modes = NetworkEngineMode.allCases
            guard modes.indices.contains(sender.selectedSegment) else { return }
            selection.wrappedValue = modes[sender.selectedSegment]
        }
    }
}
#endif

struct RoutingModeSegmentedControl: NSViewRepresentable {
    @Binding var selection: RoutingMode
    let isEnabled: Bool
    /// The menu bar panel: see `NSSegmentedControl.markSelectedSegment`.
    var marksSelection = false
    /// Expands segments evenly to fill the offered width when stacked.
    var fillsWidth = false

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: RoutingMode.allCases.map(\.localizedTitle),
            trackingMode: .selectOne,
            target: context.coordinator,
            action: #selector(Coordinator.selectionChanged(_:))
        )
        control.installLiquidGlassCell()
        configure(control)
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.selection = $selection
        control.installLiquidGlassCell()
        configure(control, context: context)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView control: NSSegmentedControl,
        context: Context
    ) -> CGSize? {
        let intrinsicHeight = control.intrinsicContentSize.height
        let height = marksSelection ? max(intrinsicHeight, 26) : max(intrinsicHeight, AetherVisual.controlHeightCompact)
        let titles = RoutingMode.allCases.map(\.localizedTitle)
        let targetSize = Self.resolvedControlSize(context.environment.controlSize)
        if marksSelection {
            let proportionalWidth = titles.reduce(CGFloat(0)) { total, label in
                total + AetherSegmentedPicker<RoutingMode>.measureSegmentWidth(
                    for: [label],
                    controlSize: targetSize,
                    dynamicTypeSize: context.environment.dynamicTypeSize
                )
            }
            return CGSize(width: proportionalWidth, height: height)
        }
        let segmentWidth = AetherSegmentedPicker<RoutingMode>.measureSegmentWidth(
            for: titles,
            controlSize: targetSize,
            dynamicTypeSize: context.environment.dynamicTypeSize
        )
        let naturalWidth = max(fillsWidth ? 200 : 240, segmentWidth * CGFloat(titles.count))
        if fillsWidth, let proposedWidth = proposal.width, proposedWidth >= 1, proposedWidth.isFinite {
            return CGSize(width: proposedWidth, height: height)
        }
        return CGSize(width: naturalWidth, height: height)
    }

    private static func resolvedControlSize(_ controlSize: ControlSize) -> NSControl.ControlSize {
        switch controlSize {
        case .mini: .mini
        case .small: .small
        case .large, .extraLarge: .large
        default: .regular
        }
    }

    private func configure(_ control: NSSegmentedControl, context: Context? = nil) {
        let modes = RoutingMode.allCases
        for (index, mode) in modes.enumerated() {
            let label = mode.localizedTitle
            if control.label(forSegment: index) != label {
                control.setLabel(label, forSegment: index)
            }
        }
        let targetSegment = modes.firstIndex(of: selection) ?? -1
        if control.selectedSegment != targetSegment {
            control.selectedSegment = targetSegment
        }
        if control.isEnabled != isEnabled {
            control.isEnabled = isEnabled
        }
        if marksSelection {
            for index in 0..<modes.count where control.image(forSegment: index) != nil {
                control.setImage(nil, forSegment: index)
            }
        } else if fillsWidth {
            for index in 0..<modes.count where control.width(forSegment: index) != 0 {
                control.setWidth(0, forSegment: index)
            }
        } else {
            let titles = modes.map(\.localizedTitle)
            let targetSize = Self.resolvedControlSize(context?.environment.controlSize ?? .regular)
            let dynamicType = context?.environment.dynamicTypeSize ?? .large
            let minSegmentWidth = AetherSegmentedPicker<RoutingMode>.measureSegmentWidth(
                for: titles,
                controlSize: targetSize,
                dynamicTypeSize: dynamicType
            )
            let equalWidth = max(minSegmentWidth, 240 / CGFloat(max(1, modes.count)))
            for index in 0..<modes.count where control.width(forSegment: index) != equalWidth {
                control.setWidth(equalWidth, forSegment: index)
            }
        }
        let targetDistribution: NSSegmentedControl.Distribution = marksSelection
            ? .fillProportionally
            : (fillsWidth ? .fillEqually : .fit)
        if control.segmentDistribution != targetDistribution {
            control.segmentDistribution = targetDistribution
        }
        if control.contentHuggingPriority(for: .horizontal) != .defaultLow {
            control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        }
        if control.accessibilityIdentifier() != "routing-mode-picker" {
            control.setAccessibilityIdentifier("routing-mode-picker")
        }
        let accessibilityLabel = AppLocalization.string("Routing mode")
        if control.accessibilityLabel() != accessibilityLabel {
            control.setAccessibilityLabel(accessibilityLabel)
        }
    }

    final class Coordinator: NSObject {
        var selection: Binding<RoutingMode>

        init(selection: Binding<RoutingMode>) {
            self.selection = selection
        }

        @MainActor @objc func selectionChanged(_ sender: NSSegmentedControl) {
            let modes = RoutingMode.allCases
            guard modes.indices.contains(sender.selectedSegment) else { return }
            selection.wrappedValue = modes[sender.selectedSegment]
        }
    }
}

private enum LiveTelemetryMetricKind {
    case download
    case upload
    case connections
}

/// A metric's label stays put while only the number observes high-frequency
/// telemetry updates.
private struct LiveTelemetryMetric: View {
    let label: String
    let dot: Color?
    let metric: LiveTelemetryMetricKind
    let isConnected: Bool
    var isActive: Bool = true
    let telemetry: NetworkTelemetryViewModel
    var isHero: Bool = false
    var trailingAligned: Bool = false

    var body: some View {
        VStack(alignment: trailingAligned ? .trailing : .leading, spacing: AetherVisual.sMicro) {
            HStack(spacing: AetherVisual.sCompact) {
                if let dot {
                    Circle().fill(dot).frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                }
                Text(label)
                    .lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
            if isActive {
                LiveTelemetryMetricValue(
                    metric: metric,
                    isConnected: isConnected,
                    telemetry: telemetry,
                    isHero: isHero
                )
            } else {
                Text(verbatim: "—")
                    .font(isHero ? .title.weight(.bold) : .title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(AetherVisual.secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The sidebar's live connection count. It observes telemetry on its own so
/// each sample redraws only this badge, not the sidebar or the page.
private struct ConnectionCountBadge: View {
    @ObservedObject var telemetry: NetworkTelemetryViewModel

    var body: some View {
        let count = telemetry.snapshot.totalActiveConnections
        if count > 0 {
            AetherCountBadge(count: count)
        }
    }
}

/// Opens the traffic statistics from the overview's traffic card.
private struct TrafficStatisticsButton: View {
    let action: () -> Void
    @State private var isHovered = false

    private var cleanTitle: String {
        AppLocalization.string("Statistics…")
            .replacingOccurrences(of: "…", with: "")
            .replacingOccurrences(of: "...", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous)
        return Button(action: action) {
            HStack(spacing: AetherVisual.s1) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.caption2.weight(.semibold))
                Text(verbatim: cleanTitle)
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
            .padding(.horizontal, AetherVisual.s2)
            .padding(.vertical, AetherVisual.s1)
            .background(
                isHovered ? AetherVisual.instrumentChipSelected : AetherVisual.instrumentChipTrack,
                in: shape
            )
            .overlay {
                shape
                    .strokeBorder(
                        isHovered ? AetherVisual.instrumentChipSelectedStroke : AetherVisual.subtleHairlineStroke,
                        lineWidth: 0.5
                    )
            }
            .contentShape(shape)
        }
        .buttonStyle(.aetherLiquidChip)
        .onHover { isHovered = $0 }
        .accessibilityIdentifier("overview-traffic-statistics")
    }
}

/// The number large and the unit small, as in Apple's Activity app.
private struct LiveTelemetryMetricValue: View {
    let metric: LiveTelemetryMetricKind
    let isConnected: Bool
    @ObservedObject var telemetry: NetworkTelemetryViewModel
    var isHero: Bool = false

    var body: some View {
        let parts = split(value)
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s1) {
            Text(verbatim: parts.number)
                .font(isHero ? .title.weight(.bold) : .title3.weight(.semibold))
                .tracking(isHero ? -0.6 : -0.2)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isConnected ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                .aetherLiveValue()
            if let unit = parts.unit {
                Text(verbatim: unit)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AetherVisual.secondaryText)
            }
        }
    }

    private var value: String {
        guard isConnected else { return "—" }
        switch metric {
        case .download:
            return formattedRate(telemetry.snapshot.downloadBytesPerSecond)
        case .upload:
            return formattedRate(telemetry.snapshot.uploadBytesPerSecond)
        case .connections:
            return String(telemetry.snapshot.totalActiveConnections)
        }
    }

    private func split(_ text: String) -> (number: String, unit: String?) {
        guard let space = text.lastIndex(of: " ") else { return (text, nil) }
        return (String(text[..<space]), String(text[text.index(after: space)...]))
    }
}

private enum OverviewTrafficWindow: String, CaseIterable, Identifiable {
    case oneMinute = "1m"
    case fiveMinutes = "5m"

    var id: Self { self }

    var duration: TimeInterval {
        switch self {
        case .oneMinute: 60
        case .fiveMinutes: 5 * 60
        }
    }

    var shortLabel: String {
        switch self {
        case .oneMinute: AppLocalization.string("1m")
        case .fiveMinutes: AppLocalization.string("5m")
        }
    }

    var axisStartLabel: String {
        switch self {
        case .oneMinute: AppLocalization.string("1 min ago")
        case .fiveMinutes: AppLocalization.string("5 min ago")
        }
    }
}

private struct LiveTrafficHeaderPeakObserver: View {
    let isConnected: Bool
    let isRealtime: Bool
    let windowDuration: TimeInterval
    @ObservedObject var model: NetworkTelemetryViewModel

    var body: some View {
        if isConnected {
            let samples = model.history.samples
            let anchor = windowAnchor(for: samples)
            let stats = LiveTrafficHistoryGraphActive.visibleWindowStats(
                in: samples,
                at: anchor,
                windowDuration: windowDuration
            )
            LiveTrafficPeakBadge(peakRateText: stats.peakRateText)
        }
    }

    private func windowAnchor(for samples: [TrafficHistory.Sample]) -> Date {
        guard isRealtime else {
            return samples.last?.date ?? .now
        }
        let lagged = Date.now.addingTimeInterval(
            -TimeInterval(TunnelStartupTimingPolicy.activeTelemetryPollingIntervalSeconds)
        )
        if let last = samples.last?.date, lagged.timeIntervalSince(last) > windowDuration * 0.5 {
            return last
        }
        return samples.count >= 2 ? max(lagged, samples[1].date) : lagged
    }
}

/// Mirrored throughput readouts below the connection controls.
private struct TrafficHeroReadoutsBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let isConnected: Bool
    var isActive: Bool = true
    let telemetry: NetworkTelemetryViewModel

    private var usesStackedLayout: Bool {
        dynamicTypeSize >= .xxxLarge
            || UserDefaults.standard.bool(forKey: "NSDoubleLocalizedStrings")
    }

    var body: some View {
        if usesStackedLayout {
            VStack(alignment: .leading, spacing: AetherVisual.s3) {
                LiveTelemetryMetric(
                    label: AppLocalization.string("Download"),
                    dot: nil,
                    metric: .download,
                    isConnected: isConnected,
                    isActive: isActive,
                    telemetry: telemetry,
                    isHero: true
                )
                LiveTelemetryMetric(
                    label: AppLocalization.string("Upload"),
                    dot: nil,
                    metric: .upload,
                    isConnected: isConnected,
                    isActive: isActive,
                    telemetry: telemetry,
                    isHero: true
                )
            }
        } else {
            HStack(alignment: .center, spacing: AetherVisual.s6) {
                HStack(spacing: AetherVisual.sRow) {
                    AetherInstrumentRotorBadge(
                        direction: .down,
                        size: AetherVisual.cardTileSize,
                        isActive: isConnected
                    )
                    LiveTelemetryMetric(
                        label: AppLocalization.string("Download"),
                        dot: nil,
                        metric: .download,
                        isConnected: isConnected,
                        isActive: isActive,
                        telemetry: telemetry,
                        isHero: true
                    )
                }

                Rectangle()
                    .fill(AetherVisual.subtleHairlineStroke)
                    .frame(width: AetherVisual.atmosphereHairlineWidth, height: AetherVisual.cardTileSize)
                    .accessibilityHidden(true)

                HStack(spacing: AetherVisual.sRow) {
                    AetherInstrumentRotorBadge(
                        direction: .up,
                        size: AetherVisual.cardTileSize,
                        isActive: isConnected
                    )
                    LiveTelemetryMetric(
                        label: AppLocalization.string("Upload"),
                        dot: nil,
                        metric: .upload,
                        isConnected: isConnected,
                        isActive: isActive,
                        telemetry: telemetry,
                        isHero: true
                    )
                }

                Spacer(minLength: AetherVisual.s2)
            }
            .padding(.vertical, AetherVisual.s1)
        }
    }
}

/// Full-width 30-second synchronized link waveform & 56-bar density pulse strip,
/// with a compact live memory status strip along the bottom.
private struct TrafficCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @AppStorage("overviewTrafficWindow") private var selectedWindowRaw = OverviewTrafficWindow.oneMinute.rawValue
    let isConnected: Bool
    var isActive: Bool = true
    let isRealtime: Bool
    let isBackground: Bool
    var subscriptionUsage: SubscriptionUsage? = nil
    let telemetry: NetworkTelemetryViewModel
    let openStatistics: () -> Void

    private var selectedWindow: OverviewTrafficWindow {
        OverviewTrafficWindow(rawValue: selectedWindowRaw) ?? .oneMinute
    }

    private var usesStackedLayout: Bool {
        dynamicTypeSize >= .xxxLarge
            || UserDefaults.standard.bool(forKey: "NSDoubleLocalizedStrings")
    }

    var body: some View {
        let _ = locale
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            trafficSection
            if let subscriptionUsage {
                AetherInstrumentHairline()
                SubscriptionUsageLine(usage: subscriptionUsage)
            }
        }
        .padding(.vertical, AetherVisual.s1)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview-traffic")
        .animation(AetherVisual.animation(AetherVisual.panelSpring, reduceMotion: reduceMotion), value: isConnected)
    }

    private var trafficSection: some View {
        VStack(alignment: .leading, spacing: AetherVisual.sRow) {
            AetherWrapPairLayout(horizontalGap: AetherVisual.s3, verticalGap: AetherVisual.s1) {
                HStack(alignment: .center, spacing: AetherVisual.s3) {
                    Text(AppLocalization.string("Live traffic"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityAddTraits(.isHeader)
                    if isActive {
                        LiveTrafficHeaderPeakObserver(
                            isConnected: isConnected,
                            isRealtime: isRealtime,
                            windowDuration: selectedWindow.duration,
                            model: telemetry
                        )
                    } else {
                        LiveTrafficPeakBadge(peakRateText: nil)
                    }
                    HStack(spacing: AetherVisual.s2) {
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
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityHidden(true)
                }
                HStack(alignment: .center, spacing: AetherVisual.s3) {
                    windowRangePicker
                    HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s1) {
                        Text(AppLocalization.string("Active connections"))
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                        if isActive {
                            LiveTelemetryMetricValue(
                                metric: .connections,
                                isConnected: isConnected,
                                telemetry: telemetry,
                                isHero: false
                            )
                        } else {
                            Text(verbatim: "—")
                                .font(.title3.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AetherVisual.secondaryText)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    TrafficStatisticsButton(action: openStatistics)
                }
            }
            if isConnected {
                if isActive {
                    LiveTrafficHistoryGraph(
                        model: telemetry,
                        isRealtime: isRealtime,
                        isBackground: isBackground,
                        trafficWindow: selectedWindow
                    )
                    .transition(.opacity)
                } else {
                    Color.clear
                        .frame(height: AetherVisual.trafficChartHeight)
                }
            } else {
                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    Text(AppLocalization.string("Once connected, live download and upload curves appear here."))
                        .font(.subheadline)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: AetherVisual.trafficChartHeight)
                        .overlay {
                            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                                .strokeBorder(AetherVisual.subtleHairlineStroke, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        }
                    Text(verbatim: selectedWindow.axisStartLabel)
                        .font(.caption)
                        .hidden()
                        .accessibilityHidden(true)
                }
                .transition(.opacity)
            }
        }
    }

    private var windowRangePicker: some View {
        let trackShape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        return HStack(spacing: AetherVisual.sMicro) {
            ForEach(OverviewTrafficWindow.allCases) { option in
                let isSelected = option == selectedWindow
                let chipShape = RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous)
                Button {
                    withAnimation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion)) {
                        selectedWindowRaw = option.rawValue
                    }
                } label: {
                    Text(verbatim: option.shortLabel)
                        .font(.caption2.weight(isSelected ? .semibold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                        .padding(.horizontal, AetherVisual.s2)
                        .padding(.vertical, AetherVisual.s1)
                        .background(isSelected ? AetherVisual.instrumentChipSelected : Color.clear, in: chipShape)
                        .overlay {
                            if isSelected {
                                chipShape.strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.5)
                            }
                        }
                        .contentShape(chipShape)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("overview-traffic-window-\(option.rawValue)")
            }
        }
        .padding(AetherVisual.sMicro)
        .background(AetherVisual.instrumentChipTrack, in: trackShape)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview-traffic-window-picker")
    }
}

/// Observe high-frequency updates only when this window is actually visible.
private struct LiveTrafficHistoryGraph: View {
    let model: NetworkTelemetryViewModel
    let isRealtime: Bool
    let isBackground: Bool
    let trafficWindow: OverviewTrafficWindow

    var body: some View {
        if isRealtime || isBackground {
            LiveTrafficHistoryGraphActive(
                model: model,
                isRealtime: isRealtime,
                isBackground: isBackground,
                trafficWindow: trafficWindow
            )
        } else {
            LiveTrafficHistoryGraphFrozen(
                history: model.history,
                trafficWindow: trafficWindow
            )
        }
    }
}

private struct LiveTrafficHistoryGraphFrozen: View {
    let history: TrafficHistory
    let trafficWindow: OverviewTrafficWindow

    var body: some View {
        let anchor = history.samples.last?.date ?? .now
        let stats = LiveTrafficHistoryGraphActive.visibleWindowStats(
            in: history.samples,
            at: anchor,
            windowDuration: trafficWindow.duration
        )
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            ZStack {
                OverviewTrafficAreaChart(
                    samples: history.samples,
                    windowEnd: anchor,
                    windowDuration: trafficWindow.duration,
                    height: AetherVisual.trafficChartHeight,
                    isLive: false
                )
                if stats.visibleCount < 2 {
                    Text(AppLocalization.string("Collecting traffic samples…"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                }
            }
            HStack {
                Text(verbatim: trafficWindow.axisStartLabel)
                Spacer(minLength: AetherVisual.s2)
                Text(AppLocalization.string("Now"))
            }
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
        }
    }
}

private struct LiveTrafficHistoryGraphActive: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var model: NetworkTelemetryViewModel
    let isRealtime: Bool
    let isBackground: Bool
    let trafficWindow: OverviewTrafficWindow

    /// About 12 frames a second: silky smooth waveform progression while halving
    /// heap allocations and timer interruptions compared to 24 FPS.
    private static let frameInterval: TimeInterval = 1.0 / 12
    private static let entryLag = TimeInterval(
        TunnelStartupTimingPolicy.activeTelemetryPollingIntervalSeconds
    )

    var body: some View {
        // Only the waveform redraws every frame. The labels around it change
        // at most once per sample, so they sit outside the timeline: inside
        // it every caption was re-resolved and laid out 24 times a second
        // (1.5.1).
        let samples = model.history.samples
        let lastSample = samples.last?.date
        let duration = trafficWindow.duration
        VStack(alignment: .leading, spacing: AetherVisual.s1) {
            TimelineView(
                .animation(
                    minimumInterval: Self.frameInterval,
                    paused: reduceMotion || !isRealtime || !model.history.hasActiveTraffic
                )
            ) { context in
                let now = windowEnd(at: context.date, lastSample: lastSample, windowDuration: duration)
                let visibleCount = Self.visibleSampleCount(in: samples, at: now, windowDuration: duration)
                ZStack {
                    OverviewTrafficAreaChart(
                        samples: samples,
                        windowEnd: now,
                        windowDuration: duration,
                        height: AetherVisual.trafficChartHeight,
                        isLive: isRealtime
                    )
                    if visibleCount < 2 {
                        Text(AppLocalization.string("Collecting traffic samples…"))
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .transition(.opacity)
                    }
                }
                .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: visibleCount < 2)
            }
            HStack {
                Text(verbatim: trafficWindow.axisStartLabel)
                Spacer(minLength: AetherVisual.s2)
                refreshStatus(lastSample: lastSample)
                Spacer(minLength: AetherVisual.s2)
                Text(AppLocalization.string("Now"))
            }
            .font(.caption)
            .foregroundStyle(AetherVisual.secondaryText)
        }
    }

    private func windowEnd(at date: Date, lastSample: Date?, windowDuration: TimeInterval) -> Date {
        guard isRealtime else { return lastSample ?? date }
        let lagged = date.addingTimeInterval(-Self.entryLag)
        if let lastSample, lagged.timeIntervalSince(lastSample) > windowDuration * 0.5 {
            return lastSample
        }
        if model.history.samples.count >= 2 {
            return max(lagged, model.history.samples[1].date)
        }
        return lagged
    }

    fileprivate static func visibleSampleCount(
        in samples: [TrafficHistory.Sample],
        at date: Date,
        windowDuration: TimeInterval = TrafficHistory.window
    ) -> Int {
        var count = 0
        for sample in samples {
            let age = date.timeIntervalSince(sample.date)
            if age >= 0 && age <= windowDuration {
                count += 1
            }
        }
        return count
    }

    fileprivate static func visibleWindowStats(
        in samples: [TrafficHistory.Sample],
        at date: Date,
        windowDuration: TimeInterval = TrafficHistory.window
    ) -> (visibleCount: Int, peakRateText: String?) {
        var count = 0
        var peak: Double = 0
        for sample in samples {
            let age = date.timeIntervalSince(sample.date)
            guard age >= 0 && age <= windowDuration else { continue }
            count += 1
            let high = max(sample.download, sample.upload)
            if high > peak {
                peak = high
            }
        }
        guard count > 1, peak >= 1 else {
            return (count, nil)
        }
        return (count, formattedRate(UInt64(peak)))
    }

    @ViewBuilder
    private func refreshStatus(lastSample: Date?) -> some View {
        Group {
            if isRealtime {
                Text(AppLocalization.string("Refresh: every 1 second"))
            } else if isBackground {
                Text(AppLocalization.string("Refresh: every 10 seconds"))
            } else if let lastSample {
                Text(
                    AppLocalization.format(
                        "Paused while AetherRoute is in the background · updated %@",
                        lastSample.formatted(.dateTime.hour().minute().second().locale(AppLocalization.currentLocale))
                    )
                )
            } else {
                Text(AppLocalization.string("Paused while AetherRoute is in the background"))
            }
        }
        .font(.caption)
        .foregroundStyle(AetherVisual.secondaryText)
        .contentTransition(.opacity)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isRealtime)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isBackground)
    }
}

private struct LiveTrafficPeakBadge: View {
    let peakRateText: String?

    var body: some View {
        let label = peakRateText.map { AppLocalization.format("Peak %@", $0) } ?? " "
        Text(verbatim: label)
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)
            .opacity(peakRateText != nil ? 1 : 0)
            .aetherLiveValue()
    }
}

/// Interactive 30-second RX/TX smooth area-gradient chart with dashed reference
/// gridlines, vertical hover crosshair, and a clamped floating readout pill.
/// Rendered with pure SwiftUI `Path`/`Shape` fills so mounting Overview never
/// allocates a Retina `Canvas` Metal backing surface or triggers mount-time
/// geometry state churn.
private struct OverviewTrafficAreaChart: View {
    let samples: [TrafficHistory.Sample]
    let windowEnd: Date
    let windowDuration: TimeInterval
    var height: CGFloat = AetherVisual.trafficChartHeight
    var isLive: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    @State private var hoverX: CGFloat?
    @State private var tipPulse = false

    private var rxSeriesColor: Color { AetherVisual.trafficDownloadTipColor }
    private var txSeriesColor: Color { AetherVisual.trafficUploadTipColor }
    private var rxAreaGradient: LinearGradient { AetherVisual.trafficDownloadAreaGradient }
    private var txAreaGradient: LinearGradient { AetherVisual.trafficUploadAreaGradient }
    private var rxStrokeGradient: LinearGradient { AetherVisual.trafficDownloadStrokeGradient }
    private var txStrokeGradient: LinearGradient { AetherVisual.trafficUploadStrokeGradient }
    private var rxGlowStroke: Color { AetherVisual.trafficDownloadGlowStroke }
    private var txGlowStroke: Color { AetherVisual.trafficUploadGlowStroke }

    private var shouldPulseTip: Bool {
        isLive
            && controlActiveState != .inactive
            && isMainWindowVisible
            && !AetherVisual.isReduceMotionEffective(reduceMotion)
    }

    private func syncTipPulse() {
        if shouldPulseTip {
            tipPulse = true
        } else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                tipPulse = false
            }
        }
    }

    fileprivate struct VisiblePoint {
        let xFraction: CGFloat
        let age: TimeInterval
        let download: Double
        let upload: Double
    }

    private struct HoverReadout {
        let x: CGFloat
        let downloadY: CGFloat
        let uploadY: CGFloat
        let downloadRate: Double
        let uploadRate: Double
        let ageSeconds: Int
    }

    private struct GridLinesShape: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            guard rect.width > 0, rect.height > 0 else { return path }
            for y in [CGFloat(2), rect.height * 0.34, rect.height * 0.67] {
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

    private struct SeriesPathShape: Shape {
        let points: [VisiblePoint]
        let isDownload: Bool
        let scaleMax: Double
        let closedArea: Bool

        func path(in rect: CGRect) -> Path {
            guard points.count > 1, rect.width > 0, rect.height > 0 else {
                return Path()
            }
            let canvasPoints = OverviewTrafficAreaChart.buildPoints(
                from: points,
                isDownload: isDownload,
                maxVal: scaleMax,
                width: rect.width,
                height: rect.height
            )
            guard canvasPoints.count > 1 else { return Path() }
            var path = Path()
            if closedArea {
                path.move(to: CGPoint(x: canvasPoints[0].x, y: rect.height))
                path.addLine(to: canvasPoints[0])
                OverviewTrafficAreaChart.appendMonotoneCurves(to: &path, points: canvasPoints)
                path.addLine(to: CGPoint(x: canvasPoints[canvasPoints.count - 1].x, y: rect.height))
                path.closeSubpath()
            } else {
                path.move(to: canvasPoints[0])
                OverviewTrafficAreaChart.appendMonotoneCurves(to: &path, points: canvasPoints)
            }
            return path
        }
    }

    private struct VerticalCrosshairShape: Shape {
        let x: CGFloat

        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: rect.height))
            return path
        }
    }

    var body: some View {
        let prepared = prepareVisibleSeries()
        ZStack(alignment: .topLeading) {
            GridLinesShape()
                .stroke(AetherVisual.trafficGridLine, style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
            BaselineShape()
                .stroke(AetherVisual.cardStroke, lineWidth: 0.5)

            if prepared.points.count > 1 {
                ZStack {
                    SeriesPathShape(
                        points: prepared.points,
                        isDownload: true,
                        scaleMax: prepared.scaleMax,
                        closedArea: true
                    )
                    .fill(rxAreaGradient)

                    SeriesPathShape(
                        points: prepared.points,
                        isDownload: true,
                        scaleMax: prepared.scaleMax,
                        closedArea: false
                    )
                    .stroke(
                        rxGlowStroke,
                        style: StrokeStyle(lineWidth: 5.0, lineCap: .round, lineJoin: .round)
                    )

                    SeriesPathShape(
                        points: prepared.points,
                        isDownload: true,
                        scaleMax: prepared.scaleMax,
                        closedArea: false
                    )
                    .stroke(
                        rxStrokeGradient,
                        style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
                    )

                    SeriesPathShape(
                        points: prepared.points,
                        isDownload: false,
                        scaleMax: prepared.scaleMax,
                        closedArea: true
                    )
                    .fill(txAreaGradient)

                    SeriesPathShape(
                        points: prepared.points,
                        isDownload: false,
                        scaleMax: prepared.scaleMax,
                        closedArea: false
                    )
                    .stroke(
                        txGlowStroke,
                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
                    )

                    SeriesPathShape(
                        points: prepared.points,
                        isDownload: false,
                        scaleMax: prepared.scaleMax,
                        closedArea: false
                    )
                    .stroke(
                        txStrokeGradient,
                        style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round)
                    )
                }
                .mask(AetherVisual.trafficEdgeFadeMask)

                scaleTickOverlay(scaleMax: prepared.scaleMax)

                liveTipBeaconOverlay(points: prepared.points, scaleMax: prepared.scaleMax)
                    .opacity(hoverX == nil ? 1 : 0)
            }

            if let rawX = hoverX, prepared.points.count > 1 {
                GeometryReader { proxy in
                    let chartWidth = proxy.size.width
                    if chartWidth > 0,
                       let readout = computeHoverReadout(
                           at: rawX,
                           in: prepared.points,
                           scaleMax: prepared.scaleMax,
                           width: chartWidth,
                           height: proxy.size.height
                       ) {
                        ZStack(alignment: .topLeading) {
                            VerticalCrosshairShape(x: readout.x)
                                .stroke(
                                    AetherVisual.trafficCrosshairGradient,
                                    style: StrokeStyle(lineWidth: 1, dash: [3, 2])
                                )
                            hoverMarkerDot(color: rxSeriesColor)
                                .position(x: readout.x, y: readout.downloadY)
                            hoverMarkerDot(color: txSeriesColor)
                                .position(x: readout.x, y: readout.uploadY)
                            hoverReadoutPill(readout)
                                .offset(x: clampedPillX(for: readout.x, chartWidth: chartWidth), y: AetherVisual.s1)
                        }
                    }
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .frame(height: height)
        .contentShape(Rectangle())
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let location):
                hoverX = location.x
            case .ended:
                hoverX = nil
            }
        }
        .onAppear {
            syncTipPulse()
        }
        .onDisappear {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                tipPulse = false
            }
        }
        .onChange(of: reduceMotion) { _, _ in
            syncTipPulse()
        }
        .onChange(of: controlActiveState) { _, _ in
            syncTipPulse()
        }
        .onChange(of: isMainWindowVisible) { _, _ in
            syncTipPulse()
        }
        .onChange(of: isLive) { _, _ in
            syncTipPulse()
        }
        .accessibilityHidden(true)
    }

    private func scaleTickOverlay(scaleMax: Double) -> some View {
        Text(verbatim: formattedRate(UInt64(max(0, scaleMax))))
            .font(.caption2.monospacedDigit())
            .foregroundStyle(AetherVisual.tertiaryText)
            .padding(.top, AetherVisual.sMicro)
            .allowsHitTesting(false)
    }

    private func liveTipBeaconOverlay(points: [VisiblePoint], scaleMax: Double) -> some View {
        GeometryReader { proxy in
            if proxy.size.width > 0, proxy.size.height > 0, let last = points.last {
                let plotWidth = max(1, proxy.size.width - AetherVisual.trafficRightInset)
                let usableHeight = max(1, proxy.size.height - 6)
                let tipX = max(0, min(plotWidth, last.xFraction * plotWidth))
                let downloadY = proxy.size.height - CGFloat(min(last.download / scaleMax, 1.0)) * usableHeight - 3
                let uploadY = proxy.size.height - CGFloat(min(last.upload / scaleMax, 1.0)) * usableHeight - 3
                ZStack(alignment: .topLeading) {
                    Circle()
                        .fill(txSeriesColor)
                        .frame(width: AetherVisual.s1, height: AetherVisual.s1)
                        .position(x: tipX, y: uploadY)
                    liveTipBeacon(color: rxSeriesColor)
                        .position(x: tipX, y: downloadY)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func liveTipBeacon(color: Color) -> some View {
        let activePulse = shouldPulseTip
        return ZStack {
            Circle()
                .fill(AetherVisual.trafficLiveTipHalo(for: color))
                .frame(width: AetherVisual.trafficTipHaloSize, height: AetherVisual.trafficTipHaloSize)
                .scaleEffect(activePulse ? (tipPulse ? 1.28 : 0.92) : 1.0)
                .opacity(activePulse ? (tipPulse ? 0.36 : 0.84) : 0.65)
                .animation(
                    activePulse
                        ? AetherVisual.animation(AetherVisual.attentionPulse, reduceMotion: reduceMotion)
                        : nil,
                    value: tipPulse
                )
            Circle()
                .fill(color)
                .frame(width: AetherVisual.trafficTipCoreSize, height: AetherVisual.trafficTipCoreSize)
                .overlay {
                    Circle()
                        .strokeBorder(AetherVisual.glassSpecularStroke, lineWidth: 0.75)
                }
        }
    }

    private func hoverMarkerDot(color: Color) -> some View {
        ZStack {
            Circle()
                .fill(AetherDynamicSurfaceStyle(role: .stageCanvas))
                .frame(width: AetherVisual.sCompact + AetherVisual.s1, height: AetherVisual.sCompact + AetherVisual.s1)
            Circle()
                .fill(color)
                .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
        }
    }

    private func clampedPillX(for crosshairX: CGFloat, chartWidth: CGFloat) -> CGFloat {
        let estimatedWidth: CGFloat = 156
        let preferredX = crosshairX + AetherVisual.s2
        if preferredX + estimatedWidth <= chartWidth - AetherVisual.s1 {
            return preferredX
        }
        let flippedX = crosshairX - estimatedWidth - AetherVisual.s2
        return max(AetherVisual.s1, flippedX)
    }

    private func hoverReadoutPill(_ readout: HoverReadout) -> some View {
        let timeLabel: String = {
            if readout.ageSeconds <= 0 {
                return AppLocalization.string("Now")
            }
            if readout.ageSeconds < 60 {
                return AppLocalization.format("%lld s ago", Int64(readout.ageSeconds))
            }
            let mins = readout.ageSeconds / 60
            let secs = readout.ageSeconds % 60
            if secs == 0 {
                return AppLocalization.format("%lld min ago", Int64(mins))
            }
            return AppLocalization.format("%lldm %llds ago", Int64(mins), Int64(secs))
        }()
        return VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
            Text(verbatim: timeLabel)
                .font(.caption2.weight(.medium).monospacedDigit())
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
            HStack(spacing: AetherVisual.s2) {
                HStack(spacing: AetherVisual.s1) {
                    Circle()
                        .fill(AetherVisual.trafficDownloadColor)
                        .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    Text(verbatim: formattedRate(UInt64(max(0, readout.downloadRate))))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .aetherLiveValue()
                }
                HStack(spacing: AetherVisual.s1) {
                    Circle()
                        .fill(AetherVisual.trafficUploadColor)
                        .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    Text(verbatim: formattedRate(UInt64(max(0, readout.uploadRate))))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .aetherLiveValue()
                }
            }
        }
        .padding(.horizontal, AetherVisual.s2)
        .padding(.vertical, AetherVisual.s1)
        .background {
            let pillShape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
            ZStack {
                pillShape.fill(AetherVisual.panelFill)
                pillShape.fill(AetherVisual.dynamicControlGlassFill)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.75)
        }
    }

    private func prepareVisibleSeries() -> (points: [VisiblePoint], scaleMax: Double) {
        guard samples.count > 1, windowDuration > 0 else {
            return ([], 1024)
        }
        var rawPoints: [VisiblePoint] = []
        rawPoints.reserveCapacity(samples.count)
        var peak: Double = 1024
        var needsSort = false
        var lastFraction: CGFloat = -1

        for sample in samples {
            let age = windowEnd.timeIntervalSince(sample.date)
            guard age >= 0, age <= windowDuration else { continue }
            let fraction = CGFloat(max(0, min(1, 1 - age / windowDuration)))
            if fraction < lastFraction { needsSort = true }
            lastFraction = fraction
            if sample.download > peak { peak = sample.download }
            if sample.upload > peak { peak = sample.upload }
            rawPoints.append(VisiblePoint(xFraction: fraction, age: age, download: sample.download, upload: sample.upload))
        }
        if needsSort {
            rawPoints.sort { $0.xFraction < $1.xFraction }
        }

        // Smooth bucket aggregation + gentle 3-point silk filter so 1m / 5m curves
        // flow organically without high-frequency sawtooth spikes.
        let maxVisualPoints = windowDuration > 120 ? 72 : 60
        var series: [VisiblePoint]
        if rawPoints.count > maxVisualPoints {
            var reduced: [VisiblePoint] = []
            reduced.reserveCapacity(maxVisualPoints)
            let bucketSize = Double(rawPoints.count) / Double(maxVisualPoints)
            for bucketIndex in 0..<maxVisualPoints {
                let start = Int(Double(bucketIndex) * bucketSize)
                let end = min(rawPoints.count, max(start + 1, Int(Double(bucketIndex + 1) * bucketSize)))
                if bucketIndex == maxVisualPoints - 1, let last = rawPoints.last {
                    reduced.append(last)
                    continue
                }
                var sumFrac: CGFloat = 0
                var sumAge: TimeInterval = 0
                var sumDl: Double = 0
                var sumUl: Double = 0
                let count = Double(end - start)
                for idx in start..<end {
                    let p = rawPoints[idx]
                    sumFrac += p.xFraction
                    sumAge += p.age
                    sumDl += p.download
                    sumUl += p.upload
                }
                reduced.append(
                    VisiblePoint(
                        xFraction: sumFrac / CGFloat(count),
                        age: sumAge / count,
                        download: sumDl / count,
                        upload: sumUl / count
                    )
                )
            }
            series = reduced
        } else {
            series = rawPoints
        }

        if series.count >= 3 {
            var smoothed = series
            for idx in 1..<(series.count - 1) {
                let prev = series[idx - 1]
                let curr = series[idx]
                let next = series[idx + 1]
                smoothed[idx] = VisiblePoint(
                    xFraction: curr.xFraction,
                    age: curr.age,
                    download: prev.download * 0.22 + curr.download * 0.56 + next.download * 0.22,
                    upload: prev.upload * 0.22 + curr.upload * 0.56 + next.upload * 0.22
                )
            }
            series = smoothed
        }

        return (series, peak * 1.15)
    }

    private func computeHoverReadout(
        at rawX: CGFloat,
        in points: [VisiblePoint],
        scaleMax: Double,
        width: CGFloat,
        height: CGFloat
    ) -> HoverReadout? {
        guard points.count > 1, width > 0 else { return nil }
        let plotWidth = max(1, width - AetherVisual.trafficRightInset)
        let clampedX = max(0, min(plotWidth, rawX))
        let targetFraction = clampedX / plotWidth
        let targetAge = (1.0 - Double(targetFraction)) * windowDuration

        let downloadRate: Double
        let uploadRate: Double
        if targetFraction <= points[0].xFraction {
            downloadRate = points[0].download
            uploadRate = points[0].upload
        } else if let last = points.last, targetFraction >= last.xFraction {
            downloadRate = last.download
            uploadRate = last.upload
        } else {
            var lower = points[0]
            var upper = points[points.count - 1]
            for index in 0..<(points.count - 1) {
                let a = points[index]
                let b = points[index + 1]
                if targetFraction >= a.xFraction && targetFraction <= b.xFraction {
                    lower = a
                    upper = b
                    break
                }
            }
            let span = upper.xFraction - lower.xFraction
            let t = span > 0.0001 ? Double((targetFraction - lower.xFraction) / span) : 0
            downloadRate = lower.download + (upper.download - lower.download) * t
            uploadRate = lower.upload + (upper.upload - lower.upload) * t
        }

        let usableHeight = max(1, height - 6)
        let downloadY = height - CGFloat(min(downloadRate / scaleMax, 1.0)) * usableHeight - 3
        let uploadY = height - CGFloat(min(uploadRate / scaleMax, 1.0)) * usableHeight - 3
        return HoverReadout(
            x: clampedX,
            downloadY: downloadY,
            uploadY: uploadY,
            downloadRate: downloadRate,
            uploadRate: uploadRate,
            ageSeconds: max(0, Int(round(targetAge)))
        )
    }

    nonisolated private static func buildPoints(
        from points: [VisiblePoint],
        isDownload: Bool,
        maxVal: Double,
        width: CGFloat,
        height: CGFloat
    ) -> [CGPoint] {
        let usableHeight = max(1, height - 6)
        let plotWidth = max(1, width - AetherVisual.trafficRightInset)
        var raw: [CGPoint] = []
        raw.reserveCapacity(points.count + 2)
        for point in points {
            let x = max(0, min(plotWidth, point.xFraction * plotWidth))
            let val = isDownload ? point.download : point.upload
            let y = height - CGFloat(min(val / maxVal, 1.0)) * usableHeight - 3
            raw.append(CGPoint(x: x, y: y))
        }
        var result: [CGPoint] = []
        result.reserveCapacity(raw.count + 2)
        for p in raw {
            if result.isEmpty {
                if p.x > 0 {
                    result.append(CGPoint(x: 0, y: p.y))
                }
                result.append(p)
            } else if let last = result.last, p.x - last.x < 1.0 {
                if result.count == 1 && p.x > 0 {
                    result[0] = CGPoint(x: p.x, y: min(last.y, p.y))
                } else {
                    result[result.count - 1] = CGPoint(x: p.x, y: min(last.y, p.y))
                }
            } else {
                result.append(p)
            }
        }
        return result
    }

    nonisolated private static func appendMonotoneCurves(to path: inout Path, points: [CGPoint]) {
        guard points.count > 1 else { return }
        for i in 0..<(points.count - 1) {
            let p1 = points[i]
            let p2 = points[i + 1]
            let dx = p2.x - p1.x
            guard dx > 0.001 else {
                path.addLine(to: p2)
                continue
            }
            let s = (p2.y - p1.y) / dx
            let sPrev: CGFloat = if i > 0 {
                (p1.y - points[i - 1].y) / max(0.001, p1.x - points[i - 1].x)
            } else {
                s
            }
            let sNext: CGFloat = if i + 2 < points.count {
                (points[i + 2].y - p2.y) / max(0.001, points[i + 2].x - p2.x)
            } else {
                0
            }
            let m1: CGFloat
            if sPrev * s <= 0 {
                m1 = 0
            } else {
                let avg = (sPrev + s) * 0.5
                let sign: CGFloat = avg >= 0 ? 1 : -1
                m1 = sign * min(abs(avg), 2 * min(abs(sPrev), abs(s)))
            }
            let m2: CGFloat
            if s * sNext <= 0 {
                m2 = 0
            } else {
                let avg = (s + sNext) * 0.5
                let sign: CGFloat = avg >= 0 ? 1 : -1
                m2 = sign * min(abs(avg), 2 * min(abs(s), abs(sNext)))
            }
            path.addCurve(
                to: p2,
                control1: CGPoint(x: p1.x + dx / 3.0, y: p1.y + m1 * (dx / 3.0)),
                control2: CGPoint(x: p2.x - dx / 3.0, y: p2.y - m2 * (dx / 3.0))
            )
        }
    }
}

extension NSSegmentedControl {
    /// An accent dot on the selected segment, for the menu bar panel only.
    /// The panel never activates the app, and AppKit then draws the selected
    /// segment as a barely lighter grey; the person chose this dot over a
    /// self-drawn control to keep the native look there.
    func markSelectedSegment() {
        for index in 0..<segmentCount {
            let wanted = index == selectedSegment ? Self.selectionDot : nil
            if image(forSegment: index) !== wanted {
                setImage(wanted, forSegment: index)
                setImageScaling(.scaleNone, forSegment: index)
            }
        }
    }

    private static let selectionDotDiameter: CGFloat = 7
    private static let selectionDotSpacing: CGFloat = 3
    /// Extra width reserved when a segment displays `selectionDot` (dot + trailing
    /// image padding + AppKit's image-to-title gap).
    static let selectionDotReservedWidth: CGFloat = selectionDotDiameter + selectionDotSpacing + 2

    /// Drawn at display time, so it follows the accent colour and the light
    /// or dark appearance. Not a template: AppKit would recolour it.
    private static let selectionDot: NSImage = {
        let diameter = selectionDotDiameter
        let image = NSImage(size: NSSize(width: diameter + selectionDotSpacing, height: diameter), flipped: false) { _ in
            NSColor(AetherVisual.dynamicThemeAccent).setFill()
            NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: diameter, height: diameter)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }()
}

struct UpdateAvailableBannerView: View {
    let version: String
    let onUpdate: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: AetherVisual.s3) {
            leadingIcon
            textContent
            Spacer(minLength: AetherVisual.s2)
            trailingActions
        }
        .padding(.horizontal, AetherVisual.s4)
        .padding(.vertical, AetherVisual.s3)
        .fixedSize(horizontal: false, vertical: true)
        .background(AetherVisual.dynamicPanelFill)
        .overlay(alignment: .bottom) {
            Divider()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("update-available-banner")
    }

    private var leadingIcon: some View {
        AetherSubtleRowIcon(
            symbol: "sparkles",
            color: AetherVisual.dynamicThemeAccent,
            size: AetherVisual.rowTileSize
        )
    }

    private var textContent: some View {
        VStack(alignment: .leading, spacing: AetherVisual.sMicro) {
            HStack(spacing: AetherVisual.s1) {
                Text(AppLocalization.format("AetherRoute v%@ is available", version))
                    .font(.system(.subheadline, design: .default, weight: .semibold).monospacedDigit())

                Text(AppLocalization.string("New"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AetherReadableTint(color: AetherVisual.dynamicThemeAccent))
                    .padding(.horizontal, AetherVisual.sCompact)
                    .padding(.vertical, AetherVisual.sMicro)
                    .background(
                        Capsule()
                            .fill(AetherVisual.tintFill(AetherVisual.dynamicThemeAccent))
                    )
            }

            Text(AppLocalization.string("A new version is ready with improvements and bug fixes."))
                .font(.caption)
                .foregroundStyle(AetherVisual.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var trailingActions: some View {
        HStack(spacing: AetherVisual.s2) {
            Button(AppLocalization.string("Update Now")) {
                onUpdate()
            }
            .buttonStyle(.aetherGlassProminent(tier: .compact))

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AetherVisual.secondaryText)
                    .frame(width: AetherVisual.iconButtonSize, height: AetherVisual.iconButtonSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.aetherLiquidChip)
            .help(AppLocalization.string("Dismiss for this version"))
            .accessibilityLabel(AppLocalization.string("Dismiss for this version"))
        }
    }
}
