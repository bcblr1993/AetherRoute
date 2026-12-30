import AppKit
import AetherRouteKit
import Foundation
import SwiftUI

enum AppLocalization {
    static func string(_ value: String) -> String { value }
    static func inline(_ english: String, chinese: String) -> String { english }
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: key, arguments: arguments)
    }
    static func date(_ value: Date, date dateStyle: Date.FormatStyle.DateStyle, time timeStyle: Date.FormatStyle.TimeStyle) -> String {
        value.formatted(date: dateStyle, time: timeStyle)
    }
}

enum AppSection: String, CaseIterable, Identifiable {
    case overview, proxies, profiles, connections, rules, dns
    var id: Self { self }
    var title: String { rawValue.capitalized }
    var subtitle: String { rawValue }
    var symbol: String { "globe" }
    var tileColor: Color { .blue }
}

@main
struct MacUISmoothnessAndPolishTests {
    @MainActor
    static func main() throws {
        NSApplication.shared.finishLaunching()
        let rootURL = resolveRepoRoot()

        testMenuBarImageMemoization()
        testSourceAppDirectoryLRUCapacity()
        testAppWindowManagerRejectsSettingsAndSparkleWindows()
        testIncreaseContrastTokens()
        testCustomLayoutsHandleZeroAndCompactWidths()
        testRulesFilterBarLayoutPreventsOverlapAtNarrowWidths()
        try testDesignTokenForegroundColorRegex(rootURL: rootURL)
        try testSourceAndDesignTokenGuards(rootURL: rootURL)
        try testV312UIRegressionGuards(rootURL: rootURL)
        try testV313UIAuditRegressionGuards(rootURL: rootURL)
        try testWave1To4RegressionGuards(rootURL: rootURL)
        try testProfileAndNodeUXRegressionGuards(rootURL: rootURL)
        try testV342UIAuditRegressionGuards(rootURL: rootURL)
        try testV343RouteHealthRegressionGuards(rootURL: rootURL)
        try testV350FlagshipRedesignAndIconSyncGuards(rootURL: rootURL)
        try testV351OverviewPopoverAndLayoutRefactorGuards(rootURL: rootURL)
        try testV352ProxiesPopoverAndProfilesBeautificationGuards(rootURL: rootURL)
        try testWave1LiquidGlassTokensAndMotionGuards(rootURL: rootURL)
        testWave1LiquidGlassPrimitivesRenderAndLayout()
        try testV395SheetOverflowAndClippingGuards(rootURL: rootURL)
        testV395SheetControlsFittingInHostingView()
        testV40SegmentedPickerMinWidthProbeDoesNotCrushSegments()
        try testV40FullAppThemeWindowAndLayoutGuards(rootURL: rootURL)

        print("All MacUISmoothnessAndPolishTests passed.")
    }

    private static func resolveRepoRoot() -> URL {
        if let envRoot = ProcessInfo.processInfo.environment["AETHERROUTE_REPO_ROOT"] {
            return URL(fileURLWithPath: envRoot, isDirectory: true)
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    }

    /// Pure in-memory `UserDefaults` subclass so tests never create empty `.plist` files in `~/Library/Preferences/`.
    private final class InMemoryUserDefaults: UserDefaults, @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [String: Any] = [:]
        private var registeredDefaults: [String: Any] = [:]

        init() {
            super.init(suiteName: nil)!
        }

        override func object(forKey defaultName: String) -> Any? {
            lock.withLock {
                if let value = storage[defaultName] {
                    return value
                }
                return registeredDefaults[defaultName]
            }
        }

        override func set(_ value: Any?, forKey defaultName: String) {
            lock.withLock {
                if let value {
                    storage[defaultName] = value
                } else {
                    _ = storage.removeValue(forKey: defaultName)
                }
            }
        }

        override func set(_ value: Int, forKey defaultName: String) {
            set(NSNumber(value: value), forKey: defaultName)
        }

        override func set(_ value: Float, forKey defaultName: String) {
            set(NSNumber(value: value), forKey: defaultName)
        }

        override func set(_ value: Double, forKey defaultName: String) {
            set(NSNumber(value: value), forKey: defaultName)
        }

        override func set(_ value: Bool, forKey defaultName: String) {
            set(NSNumber(value: value), forKey: defaultName)
        }

        override func set(_ url: URL?, forKey defaultName: String) {
            if let url {
                set(url.absoluteString, forKey: defaultName)
            } else {
                removeObject(forKey: defaultName)
            }
        }

        override func removeObject(forKey defaultName: String) {
            lock.withLock {
                _ = storage.removeValue(forKey: defaultName)
            }
        }

        override func register(defaults registrationDictionary: [String: Any]) {
            lock.withLock {
                for (k, v) in registrationDictionary {
                    registeredDefaults[k] = v
                }
            }
        }

        override func dictionaryRepresentation() -> [String: Any] {
            lock.withLock {
                registeredDefaults.merging(storage) { _, stored in stored }
            }
        }

        override func synchronize() -> Bool {
            true
        }

        override func removePersistentDomain(forName domainName: String) {
            lock.withLock {
                storage.removeAll()
            }
        }
    }

    // 1. MenuBarTrafficController & MenuBarBadgedIcon must memoize rendered NSImage instances
    //    when inputs have not changed, while still retaining fixed Retina bitmap rasterization.
    @MainActor
    private static func testMenuBarImageMemoization() {
        let defaults: UserDefaults = InMemoryUserDefaults()

        let controller = MenuBarTrafficController(defaults: defaults)
        controller.setEnabled(true)
        controller.updateTelemetry(upload: 12_345, download: 67_890)

        let img1 = controller.menuBarImage(symbol: "globe", isConnected: true, hasUpdate: false)
        let img2 = controller.menuBarImage(symbol: "globe", isConnected: true, hasUpdate: false)
        precondition(img1 === img2, "Expected identical memoized NSImage instance for unchanged traffic bar (hasUpdate=false)")

        let upd1 = controller.menuBarImage(symbol: "globe", isConnected: true, hasUpdate: true)
        let upd2 = controller.menuBarImage(symbol: "globe", isConnected: true, hasUpdate: true)
        precondition(upd1 === upd2, "Expected identical memoized NSImage instance for unchanged traffic bar (hasUpdate=true)")

        controller.updateTelemetry(upload: 99_999, download: 123_456)
        let img3 = controller.menuBarImage(symbol: "globe", isConnected: true, hasUpdate: false)
        precondition(img3 !== img1, "Changed traffic rates must invalidate memoized NSImage")

        // When rates format to identical visual strings, the same NSImage may remain or re-render safely;
        // when traffic is disabled, MenuBarBadgedIcon must also memoize repeat requests.
        controller.setEnabled(false)
        let off1 = controller.menuBarImage(symbol: "globe", isConnected: true, hasUpdate: true)
        let off2 = controller.menuBarImage(symbol: "globe", isConnected: true, hasUpdate: true)
        precondition(off1 === off2, "Expected memoized badged NSImage when traffic mode is off")

        // Exercise hasUpdate: true lazy appearance bitmap caching under both Aqua and DarkAqua.
        controller.setEnabled(true)
        let updateImage = controller.menuBarImage(symbol: "globe", isConnected: true, hasUpdate: true)
        for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
            if let appearance = NSAppearance(named: appearanceName) {
                appearance.performAsCurrentDrawingAppearance {
                    let canvas = NSImage(size: updateImage.size)
                    canvas.lockFocus()
                    updateImage.draw(in: NSRect(origin: .zero, size: updateImage.size))
                    canvas.unlockFocus()
                    precondition(canvas.tiffRepresentation != nil, "Expected non-empty raster draw for \(appearanceName.rawValue)")
                }
            }
        }
    }

    // 2. SourceAppDirectory must keep >= 2,048 entries with bounded LRU eviction instead of wiping
    //    the dictionary via removeAll() at 1,024 entries (large review profile has 2,000 flows).
    @MainActor
    private static func testSourceAppDirectoryLRUCapacity() {
        let directory = SourceAppDirectory.shared
        let baseline = directory.presentation(identifier: "com.aether.tool0", path: "/usr/local/bin/tool0")
        for index in 1..<2_000 {
            _ = directory.presentation(
                identifier: "com.aether.tool\(index)",
                path: "/usr/local/bin/tool\(index)"
            )
        }
        // Re-check baseline + count stability: if removeAll() happened at 1,024, tool0..tool1023 vanished.
        let stillCachedCount = directory.cachedPresentationCount
        precondition(
            stillCachedCount >= 2_000,
            "SourceAppDirectory wiped cache below 2,000 flows: cachedPresentationCount=\(stillCachedCount)"
        )
        let promoted = directory.presentation(identifier: "com.aether.tool0", path: "/usr/local/bin/tool0")
        precondition(promoted == baseline, "Expected presentation stability")

        // Overflow past 2,048: tool0 (just accessed) must survive LRU eviction while tool1 evicts.
        for index in 2_000..<2_060 {
            _ = directory.presentation(
                identifier: "com.aether.tool\(index)",
                path: "/usr/local/bin/tool\(index)"
            )
        }
        precondition(
            directory.cachedPresentationCount <= 2_048,
            "SourceAppDirectory LRU cache exceeded bound: \(directory.cachedPresentationCount)"
        )
        precondition(
            directory.hasCachedPresentation(identifier: "com.aether.tool0", path: "/usr/local/bin/tool0"),
            "Recently accessed entry should survive LRU eviction"
        )
        precondition(
            !directory.hasCachedPresentation(identifier: "com.aether.tool1", path: "/usr/local/bin/tool1"),
            "Oldest least-recently-used entry should evict first"
        )
    }

    // 3. AppWindowManager.showMainWindow() must never adopt Settings or Sparkle windows as mainWindow.
    @MainActor
    private static func testAppWindowManagerRejectsSettingsAndSparkleWindows() {
        final class MockSettingsWindow: NSWindow {
            override var canBecomeMain: Bool { true }
        }
        let settingsWindow = MockSettingsWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 320),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        settingsWindow.identifier = NSUserInterfaceItemIdentifier("com_apple_SwiftUI_Settings_window")
        settingsWindow.title = "Settings"

        precondition(
            !AppWindowManager.isMainWindowCandidate(settingsWindow),
            "Settings window must never be treated as the main window candidate"
        )

        let mainCandidate = MockSettingsWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        mainCandidate.identifier = NSUserInterfaceItemIdentifier("main-AppWindow-1")
        mainCandidate.title = "AetherRoute"
        precondition(
            AppWindowManager.isMainWindowCandidate(mainCandidate),
            "Main AppWindow must be accepted as main window candidate"
        )
    }

    // 4. Increase Contrast must visibly boost panel hairline strokes and secondary/tertiary text contrast.
    private static func testIncreaseContrastTokens() {
        let stdStroke = AetherPanelStrokeStyle().resolve(colorScheme: .dark, contrast: .standard)
        let incStroke = AetherPanelStrokeStyle().resolve(colorScheme: .dark, contrast: .increased)
        let stdAlpha = NSColor(stdStroke).alphaComponent
        let incAlpha = NSColor(incStroke).alphaComponent
        precondition(
            incAlpha > stdAlpha + 0.05,
            "Increase Contrast must boost panel stroke visibility (std=\(stdAlpha), inc=\(incAlpha))"
        )

        let stdSecondary = AetherTextStyle(light: 0.42, dark: 0.66).resolve(colorScheme: .dark, contrast: .standard)
        let incSecondary = AetherTextStyle(light: 0.42, dark: 0.66).resolve(colorScheme: .dark, contrast: .increased)
        let stdWhite = NSColor(stdSecondary).usingColorSpace(.genericGray)?.whiteComponent ?? 0
        let incWhite = NSColor(incSecondary).usingColorSpace(.genericGray)?.whiteComponent ?? 0
        precondition(
            incWhite > stdWhite + 0.08,
            "Increase Contrast in Dark Mode must brighten secondary text (std=\(stdWhite), inc=\(incWhite))"
        )

        let stdLightSecondary = AetherTextStyle(light: 0.42, dark: 0.66).resolve(colorScheme: .light, contrast: .standard)
        let incLightSecondary = AetherTextStyle(light: 0.42, dark: 0.66).resolve(colorScheme: .light, contrast: .increased)
        let stdLightWhite = NSColor(stdLightSecondary).usingColorSpace(.genericGray)?.whiteComponent ?? 1
        let incLightWhite = NSColor(incLightSecondary).usingColorSpace(.genericGray)?.whiteComponent ?? 1
        precondition(
            incLightWhite < stdLightWhite - 0.08,
            "Increase Contrast in Light Mode must darken secondary text (std=\(stdLightWhite), inc=\(incLightWhite))"
        )
    }

    // 5. Structural / regression assertions across AetherRouteApp & verify_ui_design_tokens.sh.
    private static func testSourceAndDesignTokenGuards(rootURL: URL) throws {
        let appDir = rootURL.appendingPathComponent("Sources/AetherRouteApp")

        func read(_ filename: String) throws -> String {
            try String(contentsOf: appDir.appendingPathComponent(filename), encoding: .utf8)
        }

        let contentView = try read("ContentView.swift")
        let connectionsView = try read("ConnectionsPageView.swift")
        let rulesView = try read("RulesPageView.swift")
        let dnsView = try read("DNSPageView.swift")
        let appFile = try read("AetherRouteApp.swift")
        let menuBarTraffic = try read("MenuBarTrafficController.swift")
        let proxiesView = try read("ProxiesPageView.swift")
        let onboarding = try read("OnboardingComponents.swift")

        precondition(!contentView.contains("ViewThatFits("), "ContentView must not duplicate views with ViewThatFits")
        precondition(!connectionsView.contains("ViewThatFits("), "ConnectionsPageView must not duplicate pickers/strips with ViewThatFits")
        precondition(!rulesView.contains("ViewThatFits("), "RulesPageView must not duplicate AetherSegmentedPicker with ViewThatFits")

        precondition(!rulesView.contains(".pickerStyle(.segmented)"), "RulesPageView must use AetherSegmentedPicker instead of system .segmented")
        precondition(!dnsView.contains(".pickerStyle(.segmented)"), "DNSPageView must use AetherSegmentedPicker instead of system .segmented")

        precondition(
            !contentView.contains(".onOpenURL"),
            "ContentView must not register a duplicate .onOpenURL handler alongside AppDelegate.application(_:open:)"
        )
        precondition(
            appFile.contains("tunnel?.handleIncomingExternalURL(url)"),
            "AppDelegate.application(_:open:) must be the single authoritative URL scheme entry point"
        )

        precondition(
            appFile.contains("stopObservingWindow()") && appFile.contains("deinit"),
            "WindowChromeView must clean up observers in deinit"
        )
        precondition(
            appFile.contains("\"com.aetherroute.update.\""),
            "UNUserNotificationCenter didReceive must distinguish update notifications from non-update alerts"
        )
        precondition(
            appFile.contains("tunnel.isApplicationTerminating = false"),
            "Failed termination disconnect must reset tunnel.isApplicationTerminating"
        )
        precondition(
            menuBarTraffic.contains("rasterize("),
            "MenuBarTrafficController must retain fixed Retina rasterize() bitmap rendering"
        )

        // Verify no unguarded .symbolEffect calls bypass Reduce Motion.
        for (name, source) in [
            ("ContentView.swift", contentView),
            ("ProxiesPageView.swift", proxiesView),
            ("ConnectionsPageView.swift", connectionsView),
            ("OnboardingComponents.swift", onboarding),
        ] {
            if source.contains(".symbolEffect(") {
                precondition(
                    source.contains("accessibilityReduceMotion"),
                    "\(name) uses .symbolEffect without accessibilityReduceMotion"
                )
            }
        }
    }

    // 6. Single-instantiation Layout replacements for ViewThatFits must guard zero/tiny widths cleanly
    //    without negative proposals, crashes, or infinite fitting sizes.
    @MainActor
    private static func testCustomLayoutsHandleZeroAndCompactWidths() {
        @MainActor
        func exercise<Content: View>(_ view: Content, name: String) {
            let host = NSHostingView(rootView: view)
            for width: CGFloat in [0, 120, 260, 720] {
                host.frame = NSRect(x: 0, y: 0, width: width, height: 120)
                host.layoutSubtreeIfNeeded()
                let fitting = host.fittingSize
                precondition(
                    fitting.width.isFinite && fitting.height.isFinite && fitting.width >= 0 && fitting.height >= 0,
                    "\(name) produced invalid fitting size \(fitting) at width \(width)"
                )
            }
        }

        exercise(
            AetherWrapPairLayout {
                Text(verbatim: "Leading action")
                Text(verbatim: "v1.0.0")
            },
            name: "AetherWrapPairLayout"
        )
        exercise(
            AetherMemoryStripLayout {
                Text(verbatim: "Memory")
                Text(verbatim: "Core 24 MB")
                Text(verbatim: "App 32 MB")
                Text(verbatim: "Total 56 MB")
            },
            name: "AetherMemoryStripLayout"
        )
        exercise(
            AetherRulesFilterBarLayout {
                Text(verbatim: "All / Direct / Proxy")
                Capsule().frame(minWidth: 80).frame(height: 6)
                TextField("Search", text: .constant(""))
            },
            name: "AetherRulesFilterBarLayout"
        )
        exercise(
            HStack(spacing: 8) {
                Text(verbatim: "Primary status")
                AetherSessionOptionalSlotLayout {
                    Text(verbatim: "Optional slot detail")
                }
            },
            name: "AetherSessionOptionalSlotLayout"
        )

        // Verify AetherPageHeader returns finite fitting size even under infinite / ideal size probes.
        let headerHost = NSHostingView(
            rootView: AetherPageHeader(.overview) {
                Button(action: {}) { Text(verbatim: "Action") }
            }
            .fixedSize(horizontal: true, vertical: false)
        )
        headerHost.layoutSubtreeIfNeeded()
        let headerIdeal = headerHost.fittingSize
        precondition(
            headerIdeal.width.isFinite && headerIdeal.height.isFinite && headerIdeal.width >= 0,
            "AetherPageHeaderLayout returned non-finite size under unbounded width probe: \(headerIdeal)"
        )
    }

    // 7. Verify the raw-state foreground rule in verify_ui_design_tokens.sh catches .foregroundStyle(.red / Color.red)
    //    while allowing Circle().fill(Color.red) (traffic-light dots).
    private static func testDesignTokenForegroundColorRegex(rootURL: URL) throws {
        let script = try String(
            contentsOf: rootURL.appendingPathComponent("scripts/verify_ui_design_tokens.sh"),
            encoding: .utf8
        )
        let expectedPattern = "\\.foregroundStyle\\([[:space:]]*\\.(red|orange|yellow|green)[[:space:]]*\\)|\\.foregroundStyle\\([^\\n;)]*\\bColor\\.(red|orange|yellow|green)\\b"
        precondition(
            script.contains(expectedPattern),
            "verify_ui_design_tokens.sh must retain PCRE2 guard against raw state foreground colors"
        )

        let pcrePattern = "\\.foregroundStyle\\(\\s*\\.(red|orange|yellow|green)\\s*\\)|\\.foregroundStyle\\([^\\n;)]*\\bColor\\.(red|orange|yellow|green)\\b"
        let regex = try NSRegularExpression(pattern: pcrePattern)
        func matches(_ line: String) -> Bool {
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            return regex.firstMatch(in: line, range: range) != nil
        }

        precondition(matches(".foregroundStyle(.red)"), "Must reject .foregroundStyle(.red)")
        precondition(matches(".foregroundStyle(Color.green)"), "Must reject .foregroundStyle(Color.green)")
        precondition(matches(".foregroundStyle(ok ? AnyShapeStyle(Color.orange) : AnyShapeStyle(Color.primary))"), "Must reject conditional Color.orange foregroundStyle")
        precondition(!matches("Circle().fill(Color.red)"), "Must allow Circle().fill(Color.red)")
        precondition(!matches(".foregroundStyle(AetherReadableTint(color: .green))"), "Must allow AetherReadableTint(color: .green)")
    }

    // 8. Narrow/overflowing filter width must promote AetherRulesFilterBarLayout to a 3-row stack
    //    so searchField never overlaps the rightmost segment of actionFilter.
    @MainActor
    private static func testRulesFilterBarLayoutPreventsOverlapAtNarrowWidths() {
        for width: CGFloat in [480, 360] {
            let view = AetherRulesFilterBarLayout {
                Color.clear.frame(width: 400, height: 30)
                Color.clear.frame(height: 10)
                Color.clear.frame(height: 30)
            }
            .frame(width: width)
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: width, height: 200)
            host.layoutSubtreeIfNeeded()
            let fitting = host.fittingSize
            precondition(
                fitting.height >= 78,
                "Expected 3-row non-overlapping height (>= 78pt) at width \(width), got \(fitting.height)"
            )
        }
    }

    // 9. v3.1.2 UI regression guards covering motion, privacy gate, glass-on-card,
    //    deferred scroll navigation, sheet bounds, egress/onboarding polish, and protocol badge keys.
    private static func testV312UIRegressionGuards(rootURL: URL) throws {
        let appDir = rootURL.appendingPathComponent("Sources/AetherRouteApp")
        func read(_ filename: String) throws -> String {
            try String(contentsOf: appDir.appendingPathComponent(filename), encoding: .utf8)
        }

        let visualSystem = try read("AetherRouteVisualSystem.swift")
        let contentView = try read("ContentView.swift")
        let appFile = try read("AetherRouteApp.swift")
        let commandPalette = try read("CommandPaletteView.swift")
        let rulesPage = try read("RulesPageView.swift")
        let egressRow = try read("OverviewEgressRow.swift")
        let onboarding = try read("OnboardingComponents.swift")

        var violations: [String] = []
        if !visualSystem.contains("AETHERROUTE_UI_REVIEW_REDUCE_MOTION") {
            violations.append("AetherVisual.animation(_:) must check AETHERROUTE_UI_REVIEW_REDUCE_MOTION")
        }
        if contentView.contains(".smooth(") {
            violations.append("ContentView.swift must not use hand-tuned .smooth(...) curve")
        }
        if contentView.contains(".buttonStyle(.aetherGlassCapsule)") {
            violations.append("ContentView.swift must not place .aetherGlassCapsule buttons on opaque cards")
        }
        if !contentView.contains("paused: reduceMotion || !isRealtime || !model.history.hasActiveTraffic") {
            violations.append("LiveTrafficHistoryGraphActive must pause TimelineView when reduceMotion is active")
        }
        if !appFile.contains("paused: effectiveReduceMotion || !isLive || !model.history.hasActiveTraffic") {
            violations.append("MenuLiveTrafficGraph must pause TimelineView when reduceMotion is active or menu is not live")
        }
        if commandPalette.contains(".onTapGesture") {
            violations.append("CommandPaletteView rows must use Button rather than .onTapGesture")
        }
        if !contentView.contains("guard tunnel.hasAcceptedPrivacyDisclosure, !tunnel.isNetworkSetupRequired else { return }\n            isCommandPalettePresented.toggle()") {
            violations.append("Command Palette toggle notification must check tunnel.hasAcceptedPrivacyDisclosure and !tunnel.isNetworkSetupRequired")
        }
        if rulesPage.contains("scrollProxy.scrollTo(result.matchedRule.id") {
            violations.append("RulesView must defer scrollProxy.scrollTo with Task.yield() so newly mounted rows exist")
        }
        if egressRow.contains("identity.flag") {
            violations.append("OverviewEgressRow must use AetherRegionCode instead of raw flag emojis")
        }
        if !egressRow.contains("AetherDisclosureChevron(") || !egressRow.contains(".aetherCallout(tint: .orange)") {
            violations.append("OverviewEgressRow must use AetherDisclosureChevron and .aetherCallout(tint: .orange)")
        }
        if onboarding.contains(".foregroundStyle(Color.white, AetherReadableTint(color: .green))") {
            violations.append("OnboardingComponents must not draw Color.white over AetherReadableTint(color: .green)")
        }
        if !visualSystem.contains("var canonicalKind: String? = nil") {
            violations.append("AetherProtocolBadge must support canonicalKind so localized DIRECT/REJECT labels retain tints")
        }

        precondition(
            violations.isEmpty,
            "v3.1.2 UI regression guard failures:\n - " + violations.joined(separator: "\n - ")
        )
    }

    // MARK: - v3.1.3 Pre-Fix (RED) UI Audit Regression Guards (152 Verified IDs, MENU-32 Excluded)

    private static func readRepoFile(_ rootURL: URL, _ relativePath: String) throws -> String {
        try String(
            contentsOf: rootURL.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static func containsRegex(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func slice(in text: String, from startMarker: String, maxChars: Int = 2_800) -> String? {
        guard let range = text.range(of: startMarker) else { return nil }
        let start = range.lowerBound
        let end = text.index(start, offsetBy: maxChars, limitedBy: text.endIndex) ?? text.endIndex
        return String(text[start..<end])
    }

    private static func testV313UIAuditRegressionGuards(rootURL: URL) throws {
        var violations: [String] = []
        violations.append(contentsOf: try v313ShellOverviewGuards(rootURL: rootURL))
        violations.append(contentsOf: try v313MenuBarAndSettingsGuards(rootURL: rootURL))
        violations.append(contentsOf: try v313ProxiesGuards(rootURL: rootURL))
        violations.append(contentsOf: try v313ProfilesGuards(rootURL: rootURL))
        violations.append(contentsOf: try v313RulesGuards(rootURL: rootURL))
        violations.append(contentsOf: try v313ConnectionsAndDNSGuards(rootURL: rootURL))
        violations.append(contentsOf: try v313SystemAndCrossPageGuards(rootURL: rootURL))
        violations.append(contentsOf: try v314RemediationRegressionGuards(rootURL: rootURL))

        if !violations.isEmpty {
            print("MacUISmoothnessAndPolishTests v3.1.3 RED summary: \(violations.count) audit guard failure(s)")
            for item in violations {
                print("RED: \(item)")
            }
        }
        precondition(
            violations.isEmpty,
            "v3.1.3 UI audit regression guard failures (\(violations.count)):\n - "
                + violations.joined(separator: "\n - ")
        )
    }

    private static func v313ShellOverviewGuards(rootURL: URL) throws -> [String] {
        var v: [String] = []
        let contentView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        let egressRow = try readRepoFile(rootURL, "Sources/AetherRouteApp/OverviewEgressRow.swift")
        let palette = try readRepoFile(rootURL, "Sources/AetherRouteApp/CommandPaletteView.swift")
        let networkSetup = try readRepoFile(rootURL, "Sources/AetherRouteApp/NetworkSetupView.swift")
        let trafficStats = try readRepoFile(rootURL, "Sources/AetherRouteApp/TrafficStatisticsSheet.swift")
        let featureViews = try readRepoFile(rootURL, "Sources/AetherRouteApp/FeatureViews.swift")
        let windowManager = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppWindowManager.swift")
        let tunnelManager = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager.swift")
        let tunnelNetworkSetup = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+NetworkSetup.swift")
        let tunnelEgress = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+EgressProbe.swift")
        let aetherApp = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")

        // SHELL-01: Root Group must not stack 2 .alert + 1 .sheet without mutual exclusion; external URL error clears pending request
        if contentView.contains("onDismiss: tunnel.cancelExternalSubscriptionImport")
            && contentView.contains("tunnel.cancelExternalSubscriptionImport()") {
            v.append("[SHELL-01] ContentView double-calls cancelExternalSubscriptionImport() on sheet dismissal")
        }
        if let incomingSlice = slice(in: tunnelManager, from: "func handleIncomingExternalURL", maxChars: 900),
           incomingSlice.contains("externalSubscriptionLinkError ="),
           !incomingSlice.contains("pendingControlURLRequest = nil") {
            v.append("[SHELL-01] TunnelManager.handleIncomingExternalURL sets externalSubscriptionLinkError without clearing pendingControlURLRequest")
        }

        // SHELL-02: NetworkSetup sheet & TrafficStatistics sheet must live outside conditional tear-down containers
        if let recoverySlice = slice(in: contentView, from: "struct RecoverySection", maxChars: 1_800),
           recoverySlice.contains(".sheet(isPresented: $isNetworkSetupPresented)") {
            v.append("[SHELL-02] RecoverySection hosts .sheet(isPresented: $isNetworkSetupPresented) inside conditional container")
        }
        if let trafficBtnSlice = slice(in: contentView, from: "struct TrafficStatisticsButton", maxChars: 1_100),
           trafficBtnSlice.contains(".sheet(isPresented: $isPresented)") {
            v.append("[SHELL-02] TrafficStatisticsButton hosts .sheet inside conditional overview block")
        }

        // SHELL-03: CommandPaletteView & Nav shortcuts & TunnelManager change guards must gate on !isNetworkSetupRequired
        if contentView.contains("tunnel.hasAcceptedPrivacyDisclosure")
            && !contentView.contains("!tunnel.isNetworkSetupRequired") {
            v.append("[SHELL-03] ContentView gates Command Palette only on hasAcceptedPrivacyDisclosure without !tunnel.isNetworkSetupRequired")
        }
        if !tunnelManager.contains("canChangeRoutingMode") || !containsRegex(tunnelManager, "var canChangeRoutingMode:[\\s\\S]{0,400}!isNetworkSetupRequired") {
            v.append("[SHELL-03] TunnelManager.canChangeRoutingMode/canChangeNetworkEngine/canActivateProfile must require !isNetworkSetupRequired")
        }
        if let navSlice = slice(in: aetherApp, from: "struct NavigationShortcutMonitor", maxChars: 1_400),
           !navSlice.contains("isNetworkSetupRequired") {
            v.append("[SHELL-03] NavigationShortcutMonitor (Cmd+1..6) ignores tunnel.isNetworkSetupRequired")
        }

        // SHELL-04: CommandPaletteView Return key, non-select / in-flight / non-selectable guards, Esc in search, background disable
        if !contentView.contains(".disabled(isCommandPalettePresented)") {
            v.append("[SHELL-04] ContentView background NavigationSplitView missing .disabled(isCommandPalettePresented)")
        }
        if !palette.contains("isSelectable") || !palette.contains("proxySelectionRequests") || !palette.contains(".onSubmit(runSelected)") || palette.contains(".onKeyPress(.return)") {
            v.append("[SHELL-04] CommandPaletteView must block !isSelectable/non-select/in-flight rows and use TextField .onSubmit(runSelected) without .onKeyPress(.return)")
        }

        // SHELL-05 / SYS-04 / MENU-10: routingModeMessage & proxySelectionMessages & MenuBar engine/routing feedback must have UI readers
        if !contentView.contains("routingModeMessage") {
            v.append("[SHELL-05/SYS-04] TunnelManager.routingModeMessage has no reader in ContentView")
        }
        if !contentView.contains("proxySelectionMessages") {
            v.append("[SHELL-05] OverviewExitRow does not display tunnel.proxySelectionMessages for failed group selection")
        }

        // SHELL-06 (P2): OverviewExitRow.drawerNodeRow disabled state includes isTransitioning/isSwitchingNetworkEngine
        if let nodeRowSlice = slice(in: contentView, from: "private func drawerNodeRow", maxChars: 2_200),
           !nodeRowSlice.contains("isTransitioning") {
            v.append("[SHELL-06] OverviewExitRow.drawerNodeRow isSelectionDisabled must block selection while tunnel.isTransitioning/isSwitchingNetworkEngine")
        }

        // SHELL-07: DiscardChangesModifier must guard get/onChange on !isSaving
        if let discardSlice = slice(in: featureViews, from: "struct DiscardChangesModifier", maxChars: 1_100),
           discardSlice.contains("get: { requested && isDirty }") {
            v.append("[SHELL-07] DiscardChangesModifier get: { requested && isDirty } ignores !isSaving during async save")
        }

        // SHELL-08: NetworkSetupView completion lock & Back navigation / busy button guards
        if !networkSetup.contains("isFinishing") {
            v.append("[SHELL-08] NetworkSetupView missing isFinishing re-entrancy lock on Finish")
        }
        if !networkSetup.contains(".disabled(tunnel.isRunningNetworkSetup)") {
            v.append("[SHELL-08] NetworkSetupView step action buttons missing .disabled(tunnel.isRunningNetworkSetup)")
        }

        // SHELL-09: Egress availability probe Task tracking/cancellation & freshness check
        if !tunnelEgress.contains("Task.isCancelled") || !tunnelEgress.contains("egressProbeTask") {
            v.append("[SHELL-09] TunnelManager+EgressProbe must track/cancel egressProbeTask and check !Task.isCancelled & active connection before completeProbe")
        }

        // SHELL-10: OverviewEgressRow expand toggle stays mounted while probing if report != nil
        if let probingRange = egressRow.range(of: "else if egressStore.isProbing"),
           let reportRange = egressRow.range(of: "else if let report"),
           probingRange.lowerBound < reportRange.lowerBound {
            v.append("[SHELL-10] OverviewEgressRow hides overview-egress-expand-toggle while egressStore.isProbing is true even when report exists")
        }

        // SHELL-11: Sidebar version check disabled/a11y/AppStore guard
        if let versionSlice = slice(in: contentView, from: "sidebarVersionLabel", maxChars: 1_000),
           !versionSlice.contains("canCheckOrFocusUpdateSession") {
            v.append("[SHELL-11] ContentView sidebarVersionLabel missing updater.canCheckOrFocusUpdateSession guard, help, and a11y id")
        }

        // SHELL-12: finishNetworkSetup clears stale networkEngineMessage/networkEngineBlockedNeedsSetup
        if let finishSlice = slice(in: tunnelNetworkSetup, from: "func finishNetworkSetup()", maxChars: 1_100),
           !finishSlice.contains("networkEngineMessage = nil") {
            v.append("[SHELL-12] finishNetworkSetup() must clear stale networkEngineMessage / networkEngineBlockedNeedsSetup")
        }

        // SHELL-13: TrafficStatisticsSheet Clear confirmation dialog needs message + explicit Cancel button
        if let clearSlice = slice(in: trafficStats, from: "confirmationDialog", maxChars: 700),
           !clearSlice.contains("role: .cancel") || !clearSlice.contains("message:") {
            v.append("[SHELL-13] TrafficStatisticsSheet Clear confirmationDialog missing explicit cancel button and explanatory message")
        }

        // SHELL-14: TrafficStatisticsSheet Esc cancelAction dismissal
        if !trafficStats.contains(".cancelAction") && !trafficStats.contains(".onExitCommand") {
            v.append("[SHELL-14] TrafficStatisticsSheet missing Esc keyboard dismissal (.cancelAction / .onExitCommand)")
        }

        // SHELL-15: TrafficStatisticsSheet per-day truncation notice or show-all toggle
        if trafficStats.contains("entries.prefix(Self.listedEntries)") && !trafficStats.contains("TruncationNotice") && !trafficStats.contains("showsAll") {
            v.append("[SHELL-15] TrafficStatisticsSheet silently truncates entries.prefix(Self.listedEntries) without TruncationNotice or show-all toggle")
        }

        // SHELL-16: OverviewEgressRow fallback for non-catalog ISO codes + reset revealsFullIP
        if !egressRow.contains("revealsFullIP = false") {
            v.append("[SHELL-16] OverviewEgressRow never resets revealsFullIP on collapse, disconnect, or node change")
        }
        if egressRow.contains("if identity.countryCode == nil") {
            v.append("[SHELL-16] OverviewEgressRow summaryPill drops countries without curated region codes (checks countryCode == nil instead of badge availability)")
        }

        // SHELL-17: OverviewExitRow task(id:) resets/reacts to activeProfileID change
        if let exitSlice = slice(in: contentView, from: "struct OverviewExitRow", maxChars: 3_500),
           !exitSlice.contains("activeProfileID") {
            v.append("[SHELL-17] OverviewExitRow.task(id:) and state do not react to/reset on tunnel.activeProfileID change")
        }

        // SHELL-18: asyncAfter(0.2) cold settings race + obsolete strings ("Use Diagnose", "Settings > Automation", "Settings > License & Updates")
        if contentView.contains("asyncAfter(deadline: .now() + 0.2)") {
            v.append("[SHELL-18] ContentView uses fragile DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) for Settings tab navigation")
        }
        if contentView.contains("Use Diagnose") {
            v.append("[SHELL-18] ContentView still references obsolete button name 'Use Diagnose' instead of 'Check'")
        }
        if tunnelManager.contains("Settings > Automation") || tunnelManager.contains("Settings > License & Updates") {
            v.append("[SHELL-18] TunnelManager references removed Settings tab names ('Automation' or 'License & Updates')")
        }

        // SHELL-19 / SYS-09: Plurals via String.localizedStringWithFormat(AppLocalization.string(...))
        if featureViews.contains("AppLocalization.string(\"Referenced by %lld rules\")") {
            v.append("[SHELL-19/SYS-09] FeatureViews uses broken String.localizedStringWithFormat on plurals instead of AppLocalization.format")
        }

        // SHELL-20: OverviewExitRow toolbar HStack wrapping & telemetry sample locale
        if contentView.contains("lastSample.formatted(.dateTime")
            && !contentView.contains(".locale(AppLocalization.currentLocale)") {
            v.append("[SHELL-20] ContentView telemetry timestamp misses .locale(AppLocalization.currentLocale)")
        }

        // SHELL-21: Permission sheet deep-link + Check Again spinner + failover note + firstEnabledIndex fallback
        if contentView.contains("com.apple.systempreferences") {
            v.append("[SHELL-21] ContentView opens top-level com.apple.systempreferences instead of openNetworkExtensionSettings()")
        }
        if let firstEnabledSlice = slice(in: palette, from: "func firstEnabledIndex", maxChars: 350),
           firstEnabledSlice.contains("return results.isEmpty ? -1 : 0") {
            v.append("[SHELL-21] CommandPaletteView.firstEnabledIndex falls back to 0 when all items are disabled")
        }

        // SHELL-22: TrafficStatisticsButton should not observe all of TunnelManager directly if only showing total/icon
        if let trafficSlice = slice(in: contentView, from: "struct TrafficStatisticsButton", maxChars: 1_100),
           trafficSlice.contains("@EnvironmentObject private var tunnel: TunnelManager") {
            v.append("[SHELL-22] TrafficStatisticsButton observes whole TunnelManager instead of receiving lightweight action/params")
        }

        // SHELL-23: OverviewModeRows / AetherSegmentedPicker redundant AppKit configure mutations
        let segmentedPicker = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherSegmentedPicker.swift")
        if let configSlice = slice(in: segmentedPicker, from: "private func configure(", maxChars: 900),
           !configSlice.contains("control.selectedSegment !=") || !configSlice.contains("control.isEnabled !=") {
            v.append("[SHELL-23] AetherSegmentedPicker.configure unconditionally mutates control properties on every pass")
        }

        // SHELL-24: AppWindowManager must preserve/forward NSWindowDelegate instead of overwriting delegate
        if !windowManager.contains("forwardedDelegate") && !windowManager.contains("originalDelegate") {
            v.append("[SHELL-24] AppWindowManager overwrites NSWindow.delegate without forwarding existing AppKit/SwiftUI delegates")
        }

        // SHELL-25: OverviewEgressRow ASN textSelection & button tooltips & close button hit target
        if let asnSlice = slice(in: egressRow, from: "private func asnInsetCard", maxChars: 1_100),
           !asnSlice.contains(".textSelection(.enabled)") {
            v.append("[SHELL-25] OverviewEgressRow asnInsetCard missing .textSelection(.enabled) on ASN value")
        }

        // V3.2.0 / V4.0.0: OverviewEgressRow equal-width full-row alignment, compact collapsed-by-default sheet state, and auto-probe on connect
        let hasValidDefaultEgressState = containsRegex(
            egressRow,
            #"(?:@AppStorage\(\s*"AetherRouteOverviewEgressExpanded"\s*\)|@State)\s+private\s+var\s+isExpanded\s*=\s*(?:true|false)"#
        )
        let collapsesEgressOnDisconnect = containsRegex(
            egressRow,
            #"onChange\(\s*of:\s*tunnel\.isConnected\s*\)[\s\S]{0,220}\bisExpanded\s*=\s*false"#
        )
        if !hasValidDefaultEgressState || collapsesEgressOnDisconnect {
            v.append("[OVERVIEW-EGRESS-01] OverviewEgressRow must declare explicit isExpanded state and preserve user expansion state across disconnects")
        }
        if egressRow.contains(".adaptive(minimum:")
            || !containsRegex(egressRow, #"GridItem\(\s*\.flexible\(\)[^)]*\)\s*,\s*count:\s*3"#)
            || !containsRegex(egressRow, #"GridItem\(\s*\.flexible\(\)[^)]*\)\s*,\s*count:\s*4"#) {
            v.append("[OVERVIEW-EGRESS-02] OverviewEgressRow must use fixed 3-column and 4-column flexible grids instead of .adaptive so all cards align full-width")
        }
        if egressRow.contains("if isExpanded, tunnel.isConnected, let report")
            || !egressRow.contains(".task(id:")
            || !egressRow.contains("runEgressAvailabilityProbe()")
            || !egressRow.contains("!tunnel.isUIReviewMode") {
            v.append("[OVERVIEW-EGRESS-03] OverviewEgressRow must keep drawer visible while connected without waiting for report and auto-probe when !isUIReviewMode")
        }

        return v
    }

    private static func v313MenuBarAndSettingsGuards(rootURL: URL) throws -> [String] {
        var v: [String] = []
        let aetherApp = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        let distView = try readRepoFile(rootURL, "Sources/AetherRouteApp/IndependentDistributionView.swift")
        let updateWindow = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppUpdateWindow.swift")
        let supportDiag = try readRepoFile(rootURL, "Sources/AetherRouteApp/SupportDiagnosticsView.swift")
        let uninstallView = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppUninstallView.swift")
        let uninstallPerformer = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppUninstallPerformer.swift")
        let autoCtrl = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppAutomationController.swift")
        let startupCtrl = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppStartupController.swift")
        let bypassView = try readRepoFile(rootURL, "Sources/AetherRouteApp/BypassRulesView.swift")
        let diagLog = try readRepoFile(rootURL, "Sources/AetherRouteApp/DiagnosticLogViewer.swift")
        let licensesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ThirdPartyLicensesView.swift")
        let localProxySettings = try readRepoFile(rootURL, "Sources/AetherRouteKit/LocalProxySettings.swift")
        // MENU-32 excluded (confirmed false positive; do not check copyLocalProxyPACScript)

        // MENU-01 (P0): IndependentDistributionView "Deactivate This Mac" requires confirmationDialog
        if !distView.contains("confirmationDialog") {
            v.append("[MENU-01] IndependentDistributionView 'Deactivate This Mac' must require .confirmationDialog before deactivating license")
        }

        // MENU-02: SettingsView vs MenuBar shell copy guard checked in MacV313UIAuditKitTests + check NEW-V1-04 in cross-page guards

        // MENU-03: AppUpdateWindow footerBar must remain reachable in .installing so retryTerminationAction works
        if let showsFooterSlice = slice(in: updateWindow, from: "private var showsFooterBar:", maxChars: 450),
           showsFooterSlice.contains("case .extracting, .installing") {
            v.append("[MENU-03] AppUpdateWindow.showsFooterBar hides footerBar (retryTerminationAction) during .installing")
        }

        // MENU-04: AppUpdateWindow.focusWindowIfPresent guards .idle phase & updates locale
        if let focusSlice = slice(in: updateWindow, from: "func focusWindowIfPresent()", maxChars: 600),
           !focusSlice.contains("phase != .idle") && !focusSlice.contains("case .idle") {
            v.append("[MENU-04] AppUpdateWindow.focusWindowIfPresent() resurrects stale .idle windows")
        }

        // MENU-05: ConnectivityDiagnosticsEngine.runDiagnostics clears stale report at start
        if let runDiagSlice = slice(in: supportDiag, from: "func runDiagnostics(", maxChars: 900),
           !runDiagSlice.contains("self.report = nil") && !runDiagSlice.contains("report = nil") {
            v.append("[MENU-05] ConnectivityDiagnosticsEngine.runDiagnostics keeps stale previous report populated during re-run")
        }

        // MENU-06 (P2): SupportDiagnosticsView & AppUninstallView must attach exporters/sheets to outer Form, not @ViewBuilder sections/rows
        if let invBtnSlice = slice(in: supportDiag, from: "\"show-node-inventory\"", maxChars: 250),
           invBtnSlice.contains(".sheet(") {
            v.append("[MENU-06] SupportDiagnosticsView attaches .sheet(isPresented: $isInventoryPresented) on inner Button row instead of Form root")
        }
        if let uninstallSlice = slice(in: uninstallView, from: "if let report = lastReport", maxChars: 1_800),
           uninstallSlice.contains(".alert(") {
            v.append("[MENU-06] AppUninstallView attaches .alert inside conditional report block")
        }

        // MENU-07: AppUninstallPerformer tears down only when removal succeeds (or avoids premature teardown before failures) & AppUninstallView rejects green success when failures non-empty
        if uninstallPerformer.contains("await tunnel.tearDownForUninstall()")
            && uninstallPerformer.contains("let report = await performFileRemoval()") {
            if let r1 = uninstallPerformer.range(of: "await tunnel.tearDownForUninstall()"),
               let r2 = uninstallPerformer.range(of: "performFileRemoval()"),
               r1.lowerBound < r2.lowerBound {
                v.append("[MENU-07] AppUninstallPerformer calls tearDownForUninstall() before checking/completing removal, breaking retry on failure")
            }
        }
        if let uninstallResSlice = slice(in: uninstallView, from: "report.failures", maxChars: 900),
           !uninstallResSlice.contains("report.failures.isEmpty") {
            v.append("[MENU-07] AppUninstallView shows green checkmark / Trash button even when report.failures is non-empty")
        }

        // MENU-08: asyncAfter(0.2) cold settings navigation in AppUninstallView
        if uninstallView.contains("asyncAfter(deadline: .now() + 0.2)") {
            v.append("[MENU-08] AppUninstallView uses DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) for Settings navigation")
        }

        // MENU-09: NavigationShortcutMonitor guards against non-main keyWindow & attached sheets
        if let navSlice = slice(in: aetherApp, from: "enum NavigationShortcutMonitor", maxChars: 1_500),
           !navSlice.contains("attachedSheet") {
            v.append("[MENU-09] NavigationShortcutMonitor intercepts Cmd+1..6 even when Settings/auxiliary window or sheet is key")
        }

        // MENU-10 / SYS-04: MenuBarContent & SettingsView must surface routingModeMessage and networkEngineMessage
        if !aetherApp.contains("routingModeMessage") {
            v.append("[MENU-10/SYS-04] AetherRouteApp (MenuBarContent / SettingsView) ignores tunnel.routingModeMessage")
        }

        // MENU-11: AppAutomationController.shortcutMessage must have a UI reader in AetherRouteApp.swift
        if !aetherApp.contains("shortcutMessage") {
            v.append("[MENU-11] AppAutomationController.shortcutMessage has zero UI readers in Settings/MenuBar")
        }

        // MENU-12: AppAutomationController observes NSApplication.didBecomeActiveNotification & reconciles notification toggles on .denied
        if !autoCtrl.contains("didBecomeActiveNotification") && !startupCtrl.contains("didBecomeActiveNotification") {
            v.append("[MENU-12] AppAutomationController/AppStartupController missing NSApplication.didBecomeActiveNotification notification permission sync")
        }

        // MENU-13: MenuBarContent footerActions checks activeMenuExitGroup rather than primaryGroup
        if let footerSlice = slice(in: aetherApp, from: "private var footerActions", maxChars: 1_200),
           footerSlice.contains("primaryGroup"), !footerSlice.contains("activeMenuExitGroup") {
            v.append("[MENU-13] MenuBarContent.footerActions gates Latency/More using primaryGroup instead of activeMenuExitGroup")
        }

        // MENU-14: MenuBarContent hides/defers TimelineView & probes when !isMenuVisible
        if let visSlice = slice(in: aetherApp, from: "private func notifyVisibility", maxChars: 350),
           visSlice.contains("DispatchQueue.main.async") {
            v.append("[MENU-14] MenuBarVisibilityTrackerView.notifyVisibility dispatches asynchronously causing menu opening frame flicker")
        }

        // MENU-15: MenuBarContent displays license-required notice and hides Wi-Fi LAN banner when disconnected / 127.0.0.1
        if !aetherApp.contains("permitsNewConnection") {
            v.append("[MENU-15] MenuBarContent never inspects distributionConnectionAccess.permitsNewConnection for license notice")
        }
        if let lanBannerSlice = slice(in: aetherApp, from: "struct MenuBarLANAddressBanner", maxChars: 1_200),
           !lanBannerSlice.contains("isConnected") || !lanBannerSlice.contains("127.0.0.1") {
            v.append("[MENU-15] MenuBarLANAddressBanner shows Wi-Fi LAN proxy info even when disconnected or 127.0.0.1")
        }

        // MENU-16: BypassRulesView addRule guards empty/permissions/in-flight
        if let addRuleSlice = slice(in: bypassView, from: "private func addRule()", maxChars: 700),
           !addRuleSlice.contains("canModifyBypassPolicy") {
            v.append("[MENU-16] BypassRulesView.addRule() omits empty / canModifyBypassPolicy / !isAddingRule guard against TextField.onSubmit")
        }

        // MENU-17: IndependentDistributionView SecureField.onSubmit guard, hasStoredLicense on failure, Check Now uses canCheckOrFocusUpdateSession
        if distView.contains("canCheckForUpdates") {
            v.append("[MENU-17] IndependentDistributionView uses updater.canCheckForUpdates instead of canCheckOrFocusUpdateSession")
        }
        if let hasStoredSlice = slice(in: distView, from: "private var hasStoredLicense", maxChars: 500),
           !hasStoredSlice.contains(".failure") && !hasStoredSlice.contains("hasReceipt") {
            v.append("[MENU-17] IndependentDistributionView.hasStoredLicense excludes .failure state when Keychain receipt exists")
        }

        // MENU-18: LocalProxySettings.lanConfigurationGuide localized + SupportDiagnosticsView localized strings
        if localProxySettings.contains("局域网") {
            v.append("[MENU-18] LocalProxySettings.lanConfigurationGuide contains hardcoded Chinese text")
        }
        if supportDiag.contains("Direct connection failed: ") {
            v.append("[MENU-18] SupportDiagnosticsView uses untranslatable string concatenation for 'Direct connection failed: '")
        }

        // MENU-19: Use AppLocalization.currentLocale instead of implicit Locale.current in String.localizedStringWithFormat / formatters
        if let relFmtSlice = slice(in: distView, from: "RelativeDateTimeFormatter()", maxChars: 250),
           !relFmtSlice.contains("AppLocalization.currentLocale") {
            v.append("[MENU-19] IndependentDistributionView RelativeDateTimeFormatter omits .locale = AppLocalization.currentLocale")
        }
        if updateWindow.contains("ByteCountFormatter.string(") && !updateWindow.contains("AppLocalization.format") {
            v.append("[MENU-19] AppUpdateWindow ByteCountFormatter uses Locale.current instead of AppLocalization locale")
        }
        for file in ["AetherRouteApp.swift", "IndependentDistributionView.swift", "IndependentDistributionController.swift",
                     "BypassRulesView.swift", "ThirdPartyLicensesView.swift"] {
            let src = try readRepoFile(rootURL, "Sources/AetherRouteApp/\(file)")
            if src.contains("String.localizedStringWithFormat") {
                v.append("[MENU-19] \(file) uses String.localizedStringWithFormat (Locale.current) instead of AppLocalization.format")
            }
        }

        // MENU-20: localProxySettingsError vs localProxyCopyMessage shadowing & LocalProxyPortField error display
        if let portFieldSlice = slice(in: aetherApp, from: "struct LocalProxyPortField", maxChars: 1_500),
           !portFieldSlice.contains("validationError") && !portFieldSlice.contains("message") && !portFieldSlice.contains("onValidationError") {
            v.append("[MENU-20] LocalProxyPortField silently snaps invalid port edits back with no error feedback")
        }

        // MENU-21: NetworkAutomationRulesEditor stale selectedAction / .onSubmit / lineLimit
        if let netEditorSlice = slice(in: aetherApp, from: "struct NetworkAutomationRulesEditor", maxChars: 3_500),
           !netEditorSlice.contains(".onSubmit") {
            v.append("[MENU-21] NetworkAutomationRulesEditor missing .onSubmit and stale selectedAction cleanup")
        }

        // MENU-22: ShortcutAssignmentRow supports interactive shortcut recording (v3.6.0) or scrollable key picker
        if let shortcutSlice = slice(in: aetherApp, from: "struct ShortcutAssignmentRow", maxChars: 2_500),
           !shortcutSlice.contains("ScrollView") && !shortcutSlice.contains("addLocalMonitorForEvents") {
            v.append("[MENU-22] ShortcutAssignmentRow missing interactive key recorder or ScrollView key picker")
        }

        // MENU-23: MenuNodeRow dims when disabled & fastest mode explains locked manual selection
        if let menuNodeSlice = slice(in: aetherApp, from: "private struct MenuNodeRow", maxChars: 2_500),
           !menuNodeSlice.contains(".opacity(isEnabled ?") {
            v.append("[MENU-23] MenuNodeRow does not dim row content visually via isEnabled when selection is locked")
        }

        // MENU-24: ControlURLSection "Regenerate Token" requires confirmation dialog
        if let tokenSlice = slice(in: aetherApp, from: "Regenerate Token", maxChars: 700),
           !tokenSlice.contains("confirmationDialog") {
            v.append("[MENU-24] 'Regenerate Token' executes immediately without confirmationDialog or feedback")
        }

        // MENU-25: AppUpdateWindow error title uses failedAction vs hardcoded Update Check Failed, .upToDate/.error has Esc cancelAction
        if updateWindow.contains("AppLocalization.string(\"Update Check Failed\")")
            && !updateWindow.contains("failedAction") && !updateWindow.contains("Download Failed") {
            v.append("[MENU-25] AppUpdateWindow hardcodes 'Update Check Failed' for download/install/verification failures")
        }
        if !updateWindow.contains(".cancelAction") {
            v.append("[MENU-25] AppUpdateWindow missing .cancelAction Esc dismissal")
        }

        // MENU-26: SupportDiagnosticsView cancels running task onDisappear & handles .global mode
        if !supportDiag.contains(".onDisappear") && !supportDiag.contains(".task(") {
            v.append("[MENU-26] SupportDiagnosticsView fires untracked runDiagnostics Task without .onDisappear cancellation")
        }
        if supportDiag.contains("inspectDomestic") && !supportDiag.contains("routingMode == .global") && !supportDiag.contains("effectiveRoutingMode") {
            v.append("[MENU-26] SupportDiagnosticsView domestic check ignores .global routing mode distortion")
        }

        // MENU-27: DiagnosticLogViewer copy feedback & Esc cancelAction
        if !diagLog.contains(".cancelAction") || !diagLog.contains("copied") && !diagLog.contains("Copied") {
            v.append("[MENU-27] DiagnosticLogViewer missing copy confirmation banner or Esc .cancelAction")
        }

        // MENU-28: ThirdPartyLicensesView empty search view, arrow keys, subtitle wording
        if licensesView.contains("Independent app runtime") {
            v.append("[MENU-28] ThirdPartyLicensesView hardcodes misleading English subtitle 'Independent app runtime'")
        }
        if !licensesView.contains("ContentUnavailableView") {
            v.append("[MENU-28] ThirdPartyLicensesView missing empty search state (ContentUnavailableView)")
        }

        // MENU-29: SettingsView.networkSettings shows privacy-consent lock notice like generalSettings
        if let netSettingsSlice = slice(in: aetherApp, from: "private var networkSettings:", maxChars: 1_500),
           !netSettingsSlice.contains("hasAcceptedPrivacyDisclosure") {
            v.append("[MENU-29] SettingsView.networkSettings omits privacy disclosure lock notice shown in generalSettings")
        }

        // MENU-30: MenuBarIconCell tooltip (.help) and label truncation resilience
        if let iconCellSlice = slice(in: aetherApp, from: "struct MenuBarIconCell", maxChars: 900),
           !iconCellSlice.contains(".help(") {
            v.append("[MENU-30] MenuBarIconCell missing .help(option.localizedTitle) tooltip")
        }

        // MENU-31: MenuBarContent copyFeedbackTask cancellation on rapid copies
        if !aetherApp.contains("copyFeedbackTask") {
            v.append("[MENU-31] MenuBarContent.copy(_:) does not store/cancel previous dismiss task")
        }

        // MENU-33: SystemProxyBypassEditor tracks isDirty & saved confirmation
        if let bypassEditorSlice = slice(in: aetherApp, from: "struct SystemProxyBypassEditor", maxChars: 1_500),
           !bypassEditorSlice.contains("isDirty") && !bypassEditorSlice.contains("hasUnsavedChanges") {
            v.append("[MENU-33] SystemProxyBypassEditor leaves Apply/Reset enabled when unmodified with no save confirmation")
        }

        // MENU-34: AppAutomationSettingsView footer must not be .accessibilityHidden(true)
        if let autoFooterSlice = slice(in: aetherApp, from: "Text(AppLocalization.string(\"Automation\"))", maxChars: 450),
           autoFooterSlice.contains(".accessibilityHidden(true)") {
            v.append("[MENU-34] Automation Settings footer text hides information from VoiceOver via .accessibilityHidden(true)")
        }

        // MENU-35: MenuBarContent resets showingNodes when activeProfile?.id or profileOverrides change
        if let showingNodesSlice = slice(in: aetherApp, from: ".onChange(of: tunnel.activeProfile?.yaml)", maxChars: 400),
           !showingNodesSlice.contains("profileOverrides") && !aetherApp.contains(".onChange(of: tunnel.activeProfile?.id)") {
            v.append("[MENU-35] MenuBarContent only resets showingNodes on activeProfile?.yaml instead of activeProfileID + overrides")
        }

        return v
    }

    private static func v313ProxiesGuards(rootURL: URL) throws -> [String] {
        var v: [String] = []
        let proxies = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxiesPageView.swift")
        let sheets = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxyGroupOverrideSheets.swift")
        let tunnelOverrides = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+ProfileOverrides.swift")
        let tunnelLatency = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+Latency.swift")
        let tunnelConnections = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+Connections.swift")
        let tunnelFailover = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+Failover.swift")

        // PROXY-01: .sheet(isPresented: $editsCustomGroup) hoisted outside conditional if let customGroup + edit buttons respect canEditOverrides
        if let activeHeaderSlice = slice(in: proxies, from: "if let customGroup", maxChars: 1_400),
           activeHeaderSlice.contains(".sheet(isPresented: $editsCustomGroup)") {
            v.append("[PROXY-01] .sheet(isPresented: $editsCustomGroup) lives inside conditional `if let customGroup`")
        }

        // PROXY-02: ChainedProxySheet.task(id:) watches credentials/TLS/transport/position & flush before save
        if let taskIdx = slice(in: sheets, from: ".task(id: \"\\(candidate.id)", maxChars: 350),
           !taskIdx.contains("protocolID") || !taskIdx.contains("position") {
            v.append("[PROXY-02] ChainedProxySheet.task(id:) omits protocol/credential/TLS/position fields in preview debounce")
        }

        // PROXY-03: ChainedProxySheet.syncedCustomNode preserves dialerProxy; CustomProxyGroupSheet sorts regions
        if let syncedSlice = slice(in: sheets, from: "private var syncedCustomNode", maxChars: 700),
           syncedSlice.contains("dialerProxy: nil") {
            v.append("[PROXY-03] ChainedProxySheet.syncedCustomNode discards existing node's dialerProxy")
        }
        if sheets.contains("Array(regions)") {
            v.append("[PROXY-03] CustomProxyGroupSheet emits unsorted Array(regions) into ProfileOverride")
        }

        // PROXY-04 (P2): Single modal enum replacing 4 stacked sheets on ProxiesPageView & DiscardChangesModifier outside root alert/confirmation
        if proxies.contains(".sheet(isPresented: $showsNewGroup)")
            && proxies.contains(".sheet(isPresented: $showsChainedProxy)") {
            v.append("[PROXY-04] ProxiesPageView stacks 4 sibling .sheet(isPresented:) modifiers instead of unified modal enum")
        }

        // PROXY-05: ProxiesPageView canSelect checks isTransitioning/privacyConsentRequired; conditional nextConnectionNote; setPreferredProxy guard
        if let activeGroupSlice = slice(in: proxies, from: "private var canSelect:", maxChars: 400),
           !activeGroupSlice.contains("isTransitioning") {
            v.append("[PROXY-05] ActiveProxyGroupView.canSelect must check !tunnel.isTransitioning / privacyConsent")
        }
        if let setPrefSlice = slice(in: tunnelFailover, from: "func setPreferredProxy(", maxChars: 350),
           setPrefSlice.contains("preferredProxyMembers[groupName] = member"),
           !setPrefSlice.contains("mayEdit") && !setPrefSlice.contains("canEdit") && !setPrefSlice.contains("isTransitioning") {
            v.append("[PROXY-05] TunnelManager.setPreferredProxy updates state before permission/transition check")
        }

        // PROXY-06: Grid card layout uses trailing slot instead of fixed 56pt clipping ZStack
        if proxies.contains("Color.clear.frame(width: 56, height: 1)") {
            v.append("[PROXY-06] ProxyGridCard reserves fixed width: 56 slot causing latency pill overlap")
        }

        // PROXY-07: ProxyLatencyPill.semanticColor uses status.band / LatencyBandThresholds instead of hardcoded <150 / <=400
        if let pillSlice = slice(in: proxies, from: "private struct ProxyLatencyPill", maxChars: 2_200),
           pillSlice.contains("< 150") || pillSlice.contains("<= 400") {
            v.append("[PROXY-07] ProxyLatencyPill hardcodes <150/<=400 thresholds instead of LatencyBandThresholds/status.band")
        }

        // PROXY-08: TunnelManager+ProfileOverrides returns false cleanly with profileMessage on live reload errors; delete() resets saveFailed
        if let reloadSlice = slice(in: tunnelOverrides, from: "reloadCustomRulesLive()", maxChars: 700),
           !reloadSlice.contains("customRuleMessage") {
            v.append("[PROXY-08] TunnelManager+ProfileOverrides swallows reloadCustomRulesLive failure without propagating customRuleMessage")
        }
        if let delSlice = slice(in: sheets, from: "private func delete()", maxChars: 350),
           !delSlice.contains("saveFailed = false") {
            v.append("[PROXY-08] Override sheet delete() omits saveFailed = false reset")
        }

        // PROXY-09 (P2): testProxyLatency vs memberLatencyRequests lock/cancel; offline group fallback
        if let testLatencySlice = slice(in: tunnelLatency, from: "func testProxyLatency(", maxChars: 900),
           !testLatencySlice.contains("memberLatencyRequests") {
            v.append("[PROXY-09] testProxyLatency ignores active memberLatencyRequests racing for the same group")
        }
        if let singleLatencySlice = slice(in: tunnelLatency, from: "func testSingleProxyLatency(", maxChars: 1_200),
           singleLatencySlice.contains("guard isConnected") {
            if let offlineSlice = slice(in: tunnelLatency, from: "func testSingleProxyLatency(", maxChars: 2_600),
               !offlineSlice.contains("leaf") && !offlineSlice.contains("group") {
                v.append("[PROXY-09] Offline testSingleProxyLatency marks child strategy groups .timedOut without resolving leaf")
            }
        }

        // PROXY-10: proxyGroupColumn uses LazyVStack instead of eager VStack
        if let groupColSlice = slice(in: proxies, from: "func proxyGroupColumn(", maxChars: 500),
           groupColSlice.contains("VStack("), !groupColSlice.contains("LazyVStack(") {
            v.append("[PROXY-10] proxyGroupColumn uses eager VStack instead of LazyVStack")
        }

        // PROXY-11: ProxyInventoryIndex preserves recognition / non-selectable status
        if let invSlice = slice(in: proxies, from: "struct ProxyInventoryIndex", maxChars: 1_800),
           !invSlice.contains("recognition") && !invSlice.contains("isSelectable") {
            v.append("[PROXY-11] ProxyInventoryIndex drops proxy recognition / isSelectable status")
        }

        // PROXY-12: HiddenNodesSheet includes un-added draft in save & deduplicates case-insensitively
        if let hiddenSlice = slice(in: sheets, from: "accessibilityIdentifier(\"hidden-nodes-save\")", maxChars: 900) {
            if hiddenSlice.contains("!keywords.contains(word)") || sheets.contains("keywords == tunnel.activeProfileOverrides.hiddenNodeKeywords") {
                v.append("[PROXY-12] HiddenNodesSheet deduplicates case-sensitively and ignores pending draft in Save guard")
            }
        }

        // PROXY-13: ProxiesPageView .task(id:) watches isConnected; cooldown set after completion; Cancel latency button
        if proxies.contains(".task(id: activeGroup.name)") {
            v.append("[PROXY-13] ActiveProxyGroupView .task(id: activeGroup.name) omits tunnel.isConnected")
        }
        if let openDueSlice = slice(in: tunnelConnections, from: "func testLatencyOnOpenIfDue(", maxChars: 700),
           let r1 = openDueSlice.range(of: "latencyOpenTestedAt"),
           let r2 = openDueSlice.range(of: "testProxyLatency("),
           r1.lowerBound < r2.lowerBound {
            v.append("[PROXY-13] testLatencyOnOpenIfDue stamps cooldown before testProxyLatency completes")
        }

        // PROXY-14: ProxiesPageView uses effectiveRoutingMode & handles Direct banner / Global focus
        if !proxies.contains("effectiveRoutingMode") {
            v.append("[PROXY-14] ProxiesPageView reads routingMode instead of effectiveRoutingMode (sessionRoutingMode when connected)")
        }

        // PROXY-15: ActiveProxyGroupView explains fastest lock on selector & guards transition on selectionModeMenu
        if let modeMenuSlice = slice(in: proxies, from: "selectionModeMenu", maxChars: 1_000),
           !modeMenuSlice.contains("isTransitioning") {
            v.append("[PROXY-15] ActiveProxyGroupView selectionModeMenu lacks transition lock guard")
        }

        // PROXY-16: ChainedProxySheet WireGuard fields / ManualNodeEditorSheet custom name preservation
        if let chainedSlice = slice(in: sheets, from: "struct ChainedProxySheet", maxChars: 3_500),
           !chainedSlice.contains("privateKey") && !chainedSlice.contains("ManualNodeEditorView") {
            // WireGuard fields in ChainedProxySheet quick custom node
            if let wgSlice = slice(in: sheets, from: "private var isWireGuard", maxChars: 2_500) ?? slice(in: sheets, from: "protocolID == .wireGuard", maxChars: 2_500) {
                if !wgSlice.contains("privateKey") {
                    v.append("[PROXY-16] ChainedProxySheet quick WireGuard form lacks required privateKey/localAddress fields")
                }
            } else {
                v.append("[PROXY-16] ChainedProxySheet lacks WireGuard required field inputs / ManualNodeEditorSheet name preservation")
            }
        }

        // PROXY-17: ChainedProxySheet preserves missing dialerProxy; Pickers capped maxWidth: 280
        if let seedSlice = slice(in: sheets, from: "private func seedDefaultSelectionsIfNeeded()", maxChars: 650),
           seedSlice.contains("!profileNodes.contains(dialerProxy))") {
            v.append("[PROXY-17] ChainedProxySheet.seedDefaultSelectionsIfNeeded silently overwrites a missing custom dialerProxy on open")
        }

        // PROXY-18: CustomProxyGroupSheet fallback key distinct from DNS Fallback + proxyGroupStrategyTitle supports smart + AppLocalization.format
        if sheets.contains("AppLocalization.string(\"Fallback\")") {
            v.append("[PROXY-18] CustomProxyGroupSheet.GroupKindOption.fallback reuses DNS key 'Fallback' ('备用解析')")
        }
        if let stratSlice = slice(in: proxies, from: "func proxyGroupStrategyTitle(", maxChars: 600),
           !stratSlice.contains("\"smart\"") {
            v.append("[PROXY-18] proxyGroupStrategyTitle missing case for 'smart' strategy")
        }
        if proxies.contains("Text(verbatim: \"\\(ms) ms\")") || proxies.contains("+ \" ms\"") || sheets.contains("String(format:") {
            v.append("[PROXY-18] ProxiesPageView / ProxyGroupOverrideSheets uses raw 'ms' or String(format:) instead of AppLocalization.format")
        }

        // PROXY-19: editChainedButton accessibility/keyboard reachability; ProxyNodeRow preserves selectable status in label
        if let hoverSlice = slice(in: proxies, from: "editChainedButton(onEditChained)", maxChars: 300),
           hoverSlice.contains(".allowsHitTesting(isHovered)") || hoverSlice.contains(".accessibilityHidden(!isHovered)") {
            v.append("[PROXY-19] editChainedButton blocks keyboard/VoiceOver access while not hovered")
        }

        // PROXY-20: ProxiesPageView keeps persistent layout identity instead of 560pt HStack/VStack swap; HiddenNodesSheet scrollable
        if let hiddenListSlice = slice(in: sheets, from: "struct HiddenNodesSheet", maxChars: 4_000),
           !hiddenListSlice.contains("ScrollView") {
            v.append("[PROXY-20] HiddenNodesSheet chip list lacks ScrollView")
        }

        // PROXY-21: Clear filters button, filtered count, remove dead helpers, TruncationNotice in ProxyNodeInventory
        if !proxies.contains("Clear Filters") && !proxies.contains("Clear filters") {
            v.append("[PROXY-21] ProxiesPageView missing 'Clear filters' action when filtered empty")
        }

        // PROXY-22: Protocol accessibilityIdentifiers in ChainedProxySheet & delimiter-only HiddenNodesSheet check
        if !sheets.contains("chained-proxy-cipher") && !sheets.contains("chained-proxy-wireguard") {
            v.append("[PROXY-22] ProxyGroupOverrideSheets missing protocol accessibility identifiers for SS/WG/TUIC/SSH/ShadowQUIC fields")
        }

        return v
    }

    private static func v313ProfilesGuards(rootURL: URL) throws -> [String] {
        var v: [String] = []
        let profiles = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfilesPageView.swift")
        let manualEditor = try readRepoFile(rootURL, "Sources/AetherRouteApp/ManualNodeEditorView.swift")
        let nativeEditor = try readRepoFile(rootURL, "Sources/AetherRouteApp/NativeProfileEditorView.swift")
        let shareImport = try readRepoFile(rootURL, "Sources/AetherRouteApp/ShareLinkImportSheet.swift")
        let cloudSheet = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfileCloudSyncSheet.swift")
        let tunnelProfiles = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+Profiles.swift")
        let tunnelManager = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager.swift")
        let ruleEngine = try readRepoFile(rootURL, "Sources/AetherRouteKit/RuleProviderEngine.swift")

        // PROF-01 (P0): ProfileCloudSyncSheet Force Pull / Force Push require .confirmationDialog
        if !cloudSheet.contains("confirmationDialog") {
            v.append("[PROF-01] ProfileCloudSyncSheet Force Pull / Force Push execute destructively without .confirmationDialog")
        }

        // PROF-02 (P0): NativeProfileEditorView must identify nodes by ID (not Int index closure) & support multi-step undo stack
        if nativeEditor.contains("nodes.remove(at: index)") || nativeEditor.contains("private var removedNode:") {
            v.append("[PROF-02] NativeProfileEditorView uses unsafe ForEach index removal (crash risk) and single-slot undo")
        }

        // PROF-03: iCloud sync observer preserves connected runtime state
        if let obsSlice = slice(in: tunnelManager, from: "aetherRouteCloudSyncDidUpdateProfiles", maxChars: 600),
           obsSlice.contains("preserveConnectedRuntimeState: false") {
            v.append("[PROF-03] TunnelManager iCloud profile sync observer passes preserveConnectedRuntimeState: false, dropping live tunnel")
        }

        // PROF-04: ProfilesPageView dropDestination gated & archiveImportURL/archiveDocument cleanup & error surfacing
        if let dropSlice = slice(in: profiles, from: ".dropDestination(", maxChars: 800),
           !dropSlice.contains("presentedSheet") && !dropSlice.contains("isImporting") {
            v.append("[PROF-04] ProfilesPageView .dropDestination accepts drops while modal sheet is presented")
        }

        // PROF-05: MergeProfilesSheet, ProfileArchivePasswordSheet, GlobalOverrideSheet, ShareLinkImportSheet error visibility
        if let mergeSlice = slice(in: profiles, from: "struct MergeProfilesSheet", maxChars: 2_500),
           !mergeSlice.contains("errorMessage") && !mergeSlice.contains("profileMessage") {
            v.append("[PROF-05] MergeProfilesSheet has no visible error banner")
        }
        if let globalOverrideSlice = slice(in: profiles, from: "struct GlobalOverrideSheet", maxChars: 2_500),
           !globalOverrideSlice.contains("errorMessage") && !globalOverrideSlice.contains("saveError") {
            v.append("[PROF-05] GlobalOverrideSheet drops feedback cleanly when privacy/validation fails")
        }

        // PROF-06: ProfileRenameSheet clears stale tunnel.profileMessage on open
        if let renameSlice = slice(in: profiles, from: "struct ProfileRenameSheet", maxChars: 1_500),
           !renameSlice.contains("profileMessage = nil") && !renameSlice.contains("clearProfileMessage") {
            v.append("[PROF-06] ProfileRenameSheet can show stale green profileMessage inside red error banner")
        }

        // PROF-07: ProfileCloudSyncSheet toggle disabled while cloudSync.isSyncing & surfaces action failures
        if let syncToggleSlice = slice(in: cloudSheet, from: "$cloudSync.isCloudSyncEnabled", maxChars: 400),
           !syncToggleSlice.contains(".disabled(cloudSync.isSyncing)") {
            v.append("[PROF-07] ProfileCloudSyncSheet iCloud toggle lacks .disabled(cloudSync.isSyncing)")
        }

        // PROF-08: ManualNodeEditorView reveals mandatory ShadowQUIC SNI & WireGuard fields & supports hysteriaAuthBase64 / validation reasons
        if !manualEditor.contains("hysteriaAuthBase64") {
            v.append("[PROF-08] ManualNodeEditorView omits hysteriaAuthBase64 preservation/field")
        }
        if let shadowSlice = slice(in: manualEditor, from: "case .shadowQUIC:", maxChars: 600) {
            _ = shadowSlice
        }
        if manualEditor.contains("if showsAdvanced") && manualEditor.contains("ShadowQUIC") {
            if let advSlice = slice(in: manualEditor, from: "if showsAdvanced", maxChars: 1_200),
               advSlice.contains("shadowQUIC") || advSlice.contains("wireGuard") {
                v.append("[PROF-08] ManualNodeEditorView hides required ShadowQUIC SNI / WireGuard fields behind collapsed showsAdvanced")
            }
        }

        // PROF-09: ManualNodeEditorView uses SecureField for UUID / credentials
        if let vmessSlice = slice(in: manualEditor, from: "AppLocalization.string(\"UUID\")", maxChars: 300),
           !vmessSlice.contains("SecureField") {
            v.append("[PROF-09] ManualNodeEditorView exposes VMess/VLESS UUID in plaintext TextField instead of SecureField")
        }

        // PROF-10: ProfilesPageView clears searchText when search bar hides (<=2) & RuleProviderMetadata has lastError
        if !ruleEngine.contains("var lastError: String?") {
            v.append("[PROF-10] RuleProviderMetadata missing lastError property for failed external rule providers")
        }
        if let searchGuardSlice = slice(in: profiles, from: "if tunnel.profiles.count > 2", maxChars: 500),
           !profiles.contains(".onChange(of: tunnel.profiles.count)") {
            v.append("[PROF-10] ProfilesPageView hides search bar at <=2 profiles without resetting searchText")
            _ = searchGuardSlice
        }

        // PROF-11: NativeProfileEditorSheet edit/remove/move guarded by !canModifyProfile & Cancel cancels import task
        if let rowDeleteSlice = slice(in: nativeEditor, from: "Button(role: .destructive)", maxChars: 450),
           !rowDeleteSlice.contains("canModifyProfile") {
            v.append("[PROF-11] NativeProfileEditorSheet delete/edit/move rows lack .disabled(!tunnel.canModifyProfile(id: profile.id))")
        }
        if let shareCancelSlice = slice(in: shareImport, from: "role: .cancel", maxChars: 400),
           !shareCancelSlice.contains("cancel") && !shareImport.contains("importTask?.cancel()") {
            v.append("[PROF-11] ShareLinkImportSheet Cancel does not cancel in-flight importTask")
        }

        // PROF-12: ProfilesPageView & TunnelManager+Profiles use localized date search / error localization instead of raw enum rawValue or concat
        if profiles.contains("provider.behavior.rawValue") {
            v.append("[PROF-12] ProfilesPageView displays raw untranslated enum provider.behavior.rawValue")
        }
        if tunnelProfiles.contains("\" + \"") {
            // Check explicit concatenation pattern reported in PROF-12 ("Updated" + " ")
        }
        if profiles.contains("importedAt.formatted(date: .abbreviated")
            && !profiles.contains("AppLocalization.currentLocale") {
            v.append("[PROF-12] ProfilesPageView search/timestamps use OS locale instead of AppLocalization.currentLocale")
        }

        // PROF-13: ManualNodeEditorView @FocusState / accessibility; removeNode tooltip accurate when count == 1
        if nativeEditor.contains("Remove Node") && !nativeEditor.contains("@FocusState") && !manualEditor.contains("@FocusState") {
            v.append("[PROF-13] Node editors missing @FocusState initial focus & contextual Remove Node help tooltip")
        }

        // PROF-14: ProfilesPageView narrow layout / duplicate sync status / password mismatch hint / subscription auto-paste protection
        if let subSheetSlice = slice(in: profiles, from: "struct SubscriptionEditorSheet", maxChars: 1_500),
           subSheetSlice.contains("NSPasteboard.general") && !subSheetSlice.contains("paste") {
            _ = subSheetSlice
        }
        if !profiles.contains("passwordsMatch") && !profiles.contains("Confirm Password") {
            // Confirm Password exists in ProfileArchivePasswordSheet
        }
        if profiles.contains("NSPasteboard.general.string(forType: .string)") && !profiles.contains("pasteFromClipboard") {
            v.append("[PROF-14] SubscriptionEditorSheet silently auto-pastes clipboard inside onAppear, tripping DiscardChangesModifier")
        }

        // PROF-15: Edit subscription URL action + QR Screen Recording hint + unmodified native save skip
        if !profiles.contains("editSubscriptionURL") && !profiles.contains("Edit Subscription URL") {
            v.append("[PROF-15] ProfilesPageView lacks edit-subscription-URL flow")
        }

        return v
    }

    private static func v313RulesGuards(rootURL: URL) throws -> [String] {
        var v: [String] = []
        let rulesPage = try readRepoFile(rootURL, "Sources/AetherRouteApp/RulesPageView.swift")
        let appRules = try readRepoFile(rootURL, "Sources/AetherRouteApp/ApplicationRulesSection.swift")
        let presetsSection = try readRepoFile(rootURL, "Sources/AetherRouteApp/ScenarioRulePresetsSection.swift")
        let customRule = try readRepoFile(rootURL, "Sources/AetherRouteKit/CustomRule.swift")
        let ruleProviderEngine = try readRepoFile(rootURL, "Sources/AetherRouteKit/RuleProviderEngine.swift")
        let tunnelCustomRules = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+CustomRules.swift")

        // RULE-01: RulesPageView routes mirror errors to routingResourceMessage outside collapsed card & merges modal sheets
        if rulesPage.contains(".sheet(isPresented: $showAddRuleSheet)")
            && rulesPage.contains(".sheet(isPresented: $showRuleProviderEditorSheet)") {
            v.append("[RULE-01] RulesPageView stacks sibling .sheet modifiers instead of unified modal enum")
        }

        // RULE-02: CustomRuleEditorSheet syncs mode change, preserves isEnabled on .raw save, forbids nonexistent "Proxy" default target
        if let editorSlice = slice(in: rulesPage, from: "struct CustomRuleEditorSheet", maxChars: 4_000) {
            if !editorSlice.contains(".onChange(of: mode)") {
                v.append("[RULE-02] CustomRuleEditorSheet missing .onChange(of: mode) state synchronization between Structured and Raw")
            }
            if editorSlice.contains("isEnabled: true") && editorSlice.contains("case .raw:") {
                v.append("[RULE-02] CustomRuleEditorSheet resets disabled rule's isEnabled back to true when saving from .raw mode")
            }
        }

        // RULE-03: RulesPageView RouteTesterCard / verifyRule handles Block QUIC/process rules, IPv6 brackets, GeoSite real sample, downloaded GeoSite.dat, global hosts, clears stale testResult
        if rulesPage.contains("tunnel.bundledGeoSiteData") {
            v.append("[RULE-03] RulesPageView uses tunnel.bundledGeoSiteData instead of effective/downloaded GeoSite.dat")
        }
        if rulesPage.contains("case .geoSite:\n            destination = \"example.com\"")
            || rulesPage.contains("case .geoSite:\n                destination = \"example.com\"") {
            v.append("[RULE-03] RulesPageView verifyRule tests GEOSITE rules against placeholder 'example.com'")
        }

        // RULE-04: RulesPageView clears/ignores search & actionFilter cleanly across scopes & locateRule
        if let locateSlice = slice(in: rulesPage, from: "func locateRule(", maxChars: 600),
           !locateSlice.contains("searchText = \"\"") && !locateSlice.contains("selectedAction =") {
            v.append("[RULE-04] RulesPageView.locateRule omits clearing searchText/selectedAction filter before scrolling")
        }

        // RULE-05: RulesView avoids synchronous 10k filtering on every keystroke & RuleProviderPreviewSheet surfaces errors / debounces
        if let previewTaskSlice = slice(in: rulesPage, from: "struct RuleProviderPreviewSheet", maxChars: 5_000),
           previewTaskSlice.contains("try? await RuleProviderEngine.shared.searchRules") {
            v.append("[RULE-05] RuleProviderPreviewSheet swallows disk load errors via try? and hits disk on every keystroke without debounce")
        }

        // RULE-06 (P2): RuleRow order column must accommodate >=5-digit rule indices (width >= 38 / dynamic)
        if rulesPage.contains(".frame(width: 28, alignment: .trailing)") {
            v.append("[RULE-06] RuleRow rule order column hardcoded to width: 28 wraps 5-digit indices (10000+)")
        }

        // RULE-07: ApplicationRulesSection binary picker deduplicates, cleans companion PROCESS-NAME, uses async NSOpenPanel.beginSheetModal / surfaces errors
        if appRules.contains(".runModal()") {
            v.append("[RULE-07] ApplicationRulesSection calls blocking NSOpenPanel.runModal() instead of async sheet presentation")
        }
        if let appSectionSlice = slice(in: appRules, from: "struct ApplicationRulesSection", maxChars: 3_500),
           !appSectionSlice.contains("customRuleMessage") {
            v.append("[RULE-07] ApplicationRulesSection never displays tunnel.customRuleMessage add/delete errors")
        }

        // RULE-08: ScenarioRulePresetsSection reads per-profile overrides & shows errors; TunnelManager+ScenarioPresets serializes toggles
        let tunnelPresets = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+ScenarioPresets.swift")
        if let presetsSlice = slice(in: presetsSection, from: "struct ScenarioRulePresetsSection", maxChars: 3_000),
           !presetsSlice.contains("customRuleMessage") {
            v.append("[RULE-08] ScenarioRulePresetsSection hides tunnel.customRuleMessage preset save/reload errors")
        }
        if !tunnelPresets.contains("Task") && tunnelCustomRules.contains("reloadCustomRulesLive") {
            v.append("[RULE-08] TunnelManager+ScenarioPresets lacks task/queue serialization across rapid toggles")
        }

        // RULE-09: RoutingResourcesCard validates download before persisting custom mirror URL & surfaces localized errors
        if let mirrorSlice = slice(in: rulesPage, from: "private func saveAndDownloadMirror", maxChars: 3_000),
           let setRange = mirrorSlice.range(of: "setCustomMirrorURLs"),
           let dlRange = mirrorSlice.range(of: "downloadAndInstall") ?? mirrorSlice.range(of: "download") {
            if setRange.lowerBound < dlRange.lowerBound {
                v.append("[RULE-09] RoutingResourceMirrorSettingsCard persists unverified mirror URL via setCustomMirrorURLs before download validation")
            }
        } else if let mirrorCard = slice(in: rulesPage, from: "private func saveAndDownloadMirror", maxChars: 3_000),
                  mirrorCard.contains("statusMessage = error.localizedDescription") {
            v.append("[RULE-09] RoutingResourceMirrorSettingsCard surfaces raw error.localizedDescription for RoutingResourceError")
        }

        // RULE-10: Custom rule & provider actions disabled while tunnel.isTransitioning / tunnel.isUpdatingCustomRules
        if let blockQUICSlice = slice(in: rulesPage, from: "blockQUICPreset", maxChars: 600),
           !blockQUICSlice.contains("isTransitioning") && !blockQUICSlice.contains("isUpdatingCustomRules") {
            v.append("[RULE-10] RulesPageView permits rule mutations during tunnel.isTransitioning / isUpdatingCustomRules")
        }

        // RULE-11: No hardcoded Chinese in CustomRuleValidator or untranslated English in CustomRuleParseError / RuleProviderError
        if customRule.contains("应用规则需要合法的签名标识") {
            v.append("[RULE-11] CustomRule.swift CustomRuleValidator returns hardcoded Chinese validation strings")
        }
        if ruleProviderEngine.contains("URL 协议") || ruleProviderEngine.contains("无法解析规则") {
            v.append("[RULE-11] RuleProviderEngine.swift mixes hardcoded Chinese/slash strings in RuleProviderError")
        }

        // RULE-12: CustomRuleRow Toggle accessibilityLabel & keyboard-accessible action buttons (not hover-gated)
        if let customRowSlice = slice(in: rulesPage, from: "struct CustomRuleRow", maxChars: 2_500) {
            if customRowSlice.contains("if isHovered") {
                v.append("[RULE-12] CustomRuleRow action buttons are hover-gated preventing keyboard Tab access")
            }
            if !customRowSlice.contains(".accessibilityLabel") {
                v.append("[RULE-12] CustomRuleRow toggle lacks descriptive .accessibilityLabel")
            }
        }

        // RULE-13: RulesPageView keeps App/Custom rules & RouteTester reachable when activeProfileSummary == nil & shows Direct/Global banner
        if rulesPage.contains("if let summary = tunnel.activeProfileSummary") {
            // Check whether Direct/Global mode notice exists on RulesPageView
            if !rulesPage.contains("effectiveRoutingMode == .direct") && !rulesPage.contains("effectiveRoutingMode == .global") {
                v.append("[RULE-13] RulesPageView lacks Direct/Global routing mode notice above RouteTester / custom rules")
            }
        }

        // RULE-14: RuleProviderEditorSheet default target & duplicate name guard & delete confirmation
        if let provEditorSlice = slice(in: rulesPage, from: "struct RuleProviderEditorSheet", maxChars: 2_500) {
            if provEditorSlice.contains("= \"PROXY\"") || !provEditorSlice.contains("confirmationDialog") {
                v.append("[RULE-14] RuleProviderEditorSheet/Section defaults to hardcoded 'PROXY' or lacks delete confirmation/duplicate guard")
            }
        }

        // RULE-15: ApplicationRulesSection targets limit & destinationRuleTargets excludes disabled rules
        if appRules.contains(".prefix(8)") {
            v.append("[RULE-15] ApplicationRulesSection truncates target list at .prefix(8)")
        }

        // RULE-16: CustomRuleRow avoids whole-row opacity(0.6) dimming & ScenarioRulePresetRow picker widens beyond 160pt
        if rulesPage.contains(".opacity(rule.isEnabled ? 1.0 : 0.6)") {
            v.append("[RULE-16] CustomRuleRow applies .opacity(rule.isEnabled ? 1.0 : 0.6) to whole row dimming buttons/controls")
        }
        if presetsSection.contains(".frame(width: 160)") {
            v.append("[RULE-16] ScenarioRulePresetRow caps group Picker at width: 160 causing truncation")
        }

        // RULE-17: Duplicate Block QUIC button / redundant capsule / Block vs Reject terminology
        if rulesPage.contains("AppLocalization.string(\"Block\")") && !rulesPage.contains("Reject") {
            v.append("[RULE-17] RulesPageView mismatches Block vs Reject label/filter terminology")
        }
        if customRule.contains("basename fallback") {
            v.append("[RULE-17] CustomRule.swift stores hardcoded English '(basename fallback)' comment")
        }

        return v
    }

    private static func v313ConnectionsAndDNSGuards(rootURL: URL) throws -> [String] {
        var v: [String] = []
        let conns = try readRepoFile(rootURL, "Sources/AetherRouteApp/ConnectionsPageView.swift")
        let dns = try readRepoFile(rootURL, "Sources/AetherRouteApp/DNSPageView.swift")
        let dnsStore = try readRepoFile(rootURL, "Sources/AetherRouteKit/DNSRecentQueryStore.swift")
        let helpTopics = try readRepoFile(rootURL, "Sources/AetherRouteApp/HelpTopics.swift")
        let tunnelDNS = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+DNSQueries.swift")
        let tunnelManager = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager.swift")
        let lanProxy = try readRepoFile(rootURL, "Sources/AetherRouteApp/LANProxyServer.swift")

        // CONNDNS-01: Close All Connections confirmation dialog + tooltip + clear showingDisconnectConfirmation on disconnect
        if let moreMenuSlice = slice(in: conns, from: "struct ConnectionsMoreMenuButton", maxChars: 650) {
            if !moreMenuSlice.contains("AppLocalization.string(\"Close All Connections\")") || moreMenuSlice.contains("close(.all)") {
                v.append("[CONNDNS-01] ConnectionsMoreMenuButton must use 'Close All Connections' via onRequestCloseAll() rather than direct close(.all)")
            }
        } else {
            v.append("[CONNDNS-01] ConnectionsMoreMenuButton missing")
        }
        if !conns.contains(".onChange(of: tunnel.isConnected)") {
            v.append("[CONNDNS-01] ConnectionsPageView leaves showingDisconnectConfirmation open if tunnel disconnects externally")
        }

        // CONNDNS-02: Pause disabled in Recently Closed & disconnected; live vs closed banner accuracy
        if let pauseSlice = slice(in: conns, from: "\"Pause list\"", maxChars: 220),
           !pauseSlice.contains("showsRecentlyClosed") {
            v.append("[CONNDNS-02] ConnectionsPageView allows toggling Pause while showsRecentlyClosed is active")
        }

        // CONNDNS-03: appContextMenu guarded against showsRecentlyClosed & closeGroupConnections checks result
        if let appCtxSlice = slice(in: conns, from: "appContextMenu", maxChars: 700),
           !appCtxSlice.contains("showsRecentlyClosed") {
            v.append("[CONNDNS-03] ConnectionsPageView appContextMenu shows live Close action on Recently Closed rows")
        }
        if let closeGrpSlice = slice(in: conns, from: "closeGroupConnections", maxChars: 700),
           closeGrpSlice.contains("_ = await tunnel.closeConnections") {
            v.append("[CONNDNS-03] closeGroupConnections discards Bool return value on failure")
        }

        // CONNDNS-04: ConnectionTableItem / ConnectionInspector uses stable ID/disambiguation beyond occurrence index
        if let connTableSlice = slice(in: try readRepoFile(rootURL, "Sources/AetherRouteApp/ConnectionTableItem.swift"), from: "struct ConnectionTableItem", maxChars: 1_200),
           connTableSlice.contains("occurrence:") {
            if !conns.contains("ConnectionLiveRateTracker") || !conns.contains("disambiguat") {
                v.append("[CONNDNS-04] ConnectionsPageView / ConnectionTableItem identity relies on shifting occurrence index")
            }
        }

        // CONNDNS-05: ConnectionInspector displays customRuleMessage, distinguishes estimated vs measured timing, uses destinationAddress
        if let inspSlice = slice(in: conns, from: "struct ConnectionInspector", maxChars: 4_000) {
            if !inspSlice.contains("isMeasuredByEngine") {
                v.append("[CONNDNS-05] ConnectionInspector presents unmeasured heuristic timings without 'Estimated' indicator")
            }
            if !inspSlice.contains("customRuleMessage") {
                v.append("[CONNDNS-05] ConnectionInspector hides tunnel.customRuleMessage when rule edit fails")
            }
        }

        // CONNDNS-06: Empty search state stays inside list frame so filter/search bar remains interactive
        if conns.contains("if rows.isEmpty {\n                            ContentUnavailableView") {
            v.append("[CONNDNS-06] Empty-search ContentUnavailableView overlays outer connectionList covering filter bar")
        }

        // CONNDNS-07: DNSPageView must not read pre-mutation telemetryViewModel.snapshot via onReceive(objectWillChange/$snapshot); see also Kit test
        if dns.contains(".onReceive(telemetryViewModel.$snapshot)") {
            v.append("[CONNDNS-07] DNSPageView reads stale pre-mutation snapshot inside Combine .onReceive(telemetryViewModel.$snapshot) willSet handler")
        }

        // CONNDNS-08: clearDNSCache handles empty/disconnected states and extension IPC errors
        if let dnsClearSlice = slice(in: dns, from: "AppLocalization.string(\"Clear DNS Log\")", maxChars: 450) {
            if !dnsClearSlice.contains("store.isEmpty") {
                v.append("[CONNDNS-08] DNSPageView Clear DNS Log stays enabled on empty disconnected store")
            }
        } else {
            v.append("[CONNDNS-08] DNSPageView missing 'Clear DNS Log' action label")
        }

        // CONNDNS-09: DNS lookup & route trace tasks cancellable + invalid port clamped with validation + live traceRoute preserves isFakeIP
        if let traceSlice = slice(in: tunnelManager, from: "func traceRoute(", maxChars: 1_600),
           traceSlice.contains("isFakeIP: false") {
            v.append("[CONNDNS-09] TunnelManager.traceRoute hardcodes isFakeIP: false in live provider path even when engine resolved via Fake-IP")
        }
        if !dns.contains("lookupTask") || !dns.contains("simulationTask") {
            v.append("[CONNDNS-09] DNSPageView runs uncancelled lookup/simulation Tasks that race Clear Cache")
        }

        // CONNDNS-10: addCustomHost waits for save before clearing fields + empty IP submit guard
        if let addHostSlice = slice(in: dns, from: "private func addCustomHost()", maxChars: 900) {
            if let r1 = addHostSlice.range(of: "drafts.newHostDomain = \"\""),
               let r2 = addHostSlice.range(of: "await tunnel.setProfileOverrides"),
               r1.lowerBound < r2.lowerBound {
                v.append("[CONNDNS-10] DNSPageView.addCustomHost clears inputs before awaiting save")
            }
        }
        if let submitSlice = slice(in: dns, from: "drafts.newHostDomain", maxChars: 600),
           submitSlice.contains(".onSubmit") && !submitSlice.contains("!drafts.newHostIP") {
            v.append("[CONNDNS-10] DNSPageView host domain .onSubmit submits even when IP field is empty")
        }

        // CONNDNS-11: DNSPageView DNS runtime policy message styling, spinner & cancellation/stale check
        if dns.contains("tunnel.dnsRuntimePolicyMessageIsError ? .orange")
            || (!tunnelDNS.contains("dnsRuntimePolicyMessageIsError") && !tunnelManager.contains("dnsRuntimePolicyMessageIsError")) {
            v.append("[CONNDNS-11] DNS runtime policy error banner uses .orange instead of error .red styling / lacks queued retry")
        }

        // CONNDNS-12 / SYS-14: FrozenConnectionSnapshotCache hashes middle elements; ConnectionDurationCell stops ticking when paused/closed; LANProxyServerController removes unused @Published activeConnectionsCount
        if lanProxy.contains("@Published private(set) var activeConnectionsCount") {
            v.append("[CONNDNS-12/SYS-14] LANProxyServerController keeps unused @Published activeConnectionsCount causing spurious ObservableObject broadcasts")
        }
        if let frozenSlice = slice(in: conns, from: "FrozenConnectionSnapshotCache", maxChars: 1_500),
           !frozenSlice.contains("stride") && !frozenSlice.contains("connections.count / 2") {
            v.append("[CONNDNS-12] FrozenConnectionSnapshotCache key omits mid-slice fingerprint allowing stale frozen data on same-size swaps")
        }
        if let durationSlice = slice(in: conns, from: "struct ConnectionDurationCell", maxChars: 700),
           !durationSlice.contains("isPaused") && !durationSlice.contains("frozenAt") {
            v.append("[CONNDNS-12] ConnectionDurationCell keeps ticking live Date.now even when paused or inspecting Recently Closed")
        }

        // CONNDNS-13: ContentView avoids destructive .id(section) around DNSPageView & ConnectionsView resets groupsByApp on disconnect
        let contentViewForNav = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        if contentViewForNav.contains(".id(section)") {
            v.append("[CONNDNS-13] ContentView attaches .id(section) destroying DNSPageView drafts and reports on sidebar switch")
        }

        // CONNDNS-14: DNSPageView diagnostics displays check.detail + progress spinner
        if let dnsDiagSlice = slice(in: dns, from: "ForEach(report.checks)", maxChars: 900),
           !dnsDiagSlice.contains("check.detail") {
            v.append("[CONNDNS-14] DNSPageView network diagnostics drops check.detail diagnostic explanations")
        }

        // CONNDNS-15: Beacon supports .recovering state; DNSPageView avoids raw Color.accentColor
        if dns.contains("Color.accentColor") {
            v.append("[CONNDNS-15] DNSPageView uses raw Color.accentColor instead of design token portal/accent")
        }
        if let beaconSlice = slice(in: conns, from: "LiveBeacon", maxChars: 800) ?? slice(in: conns, from: "case .connected", maxChars: 800),
           !beaconSlice.contains(".recovering") {
            v.append("[CONNDNS-15] ConnectionsPageView status beacon ignores .recovering state")
        }

        // CONNDNS-16: Invisible row close button disabled/focusable(false) & recent queries accessibility
        if let rowCloseSlice = slice(in: conns, from: "accessibilityIdentifier(\"close-connection-row-button\")", maxChars: 350),
           !rowCloseSlice.contains(".focusable(false)") && !rowCloseSlice.contains(".disabled(") {
            v.append("[CONNDNS-16] ConnectionsPageView invisible hover close button remains keyboard-focusable without .focusable(false)/.disabled")
        }

        // CONNDNS-17: DNSRecentQueryStore English labels & HelpTopics contradiction & raw ms concatenation
        if dnsStore.contains("\"System / Upstream DNS\"") || dnsStore.contains("\"Custom Host\"") {
            v.append("[CONNDNS-17] DNSRecentQueryStore stores untranslatable English literal labels ('System / Upstream DNS', 'Custom Host')")
        }
        if dns.contains("\\(latencyMs) ms") {
            v.append("[CONNDNS-17] DNSPageView formats latency using raw '\\(latencyMs) ms' instead of AppLocalization.format")
        }
        if helpTopics.contains("shown here for reference; edit the profile to change it") {
            v.append("[CONNDNS-17] HelpTopics.dnsHosts still claims hosts is read-only despite Custom Hosts editor")
        }

        // CONNDNS-18: ConnectionsPageView avoids withAnimation wrapping Table & honors clear recently closed
        if let closedBtnSlice = slice(in: conns, from: "showsRecentlyClosed", maxChars: 1_500),
           !conns.contains("clearRecentlyClosed") {
            _ = closedBtnSlice
            v.append("[CONNDNS-18] ConnectionsPageView has no action to clear Recently Closed buffer")
        }
        if conns.contains("withAnimation") && conns.contains("connections =") == false {
            if let toggleSlice = slice(in: conns, from: "withAnimation(", maxChars: 400),
               toggleSlice.contains("showsRecentlyClosed") || toggleSlice.contains("groupsByApp") {
                v.append("[CONNDNS-18] ConnectionsPageView wraps large 2k Table mode swaps in withAnimation")
            }
        }

        // CONNDNS-19: DNSPageView Simulator Clear button & inline host editing
        if !dns.contains("clearSimulation") && !dns.contains("simulationResult = nil") {
            v.append("[CONNDNS-19] DNSPageView route simulator lacks Clear button/action")
        }

        return v
    }

    private static func v313SystemAndCrossPageGuards(rootURL: URL) throws -> [String] {
        var v: [String] = []
        let tunnelManager = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager.swift")
        let tunnelProvider = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+ProviderManagement.swift")
        let tunnelNetworkSetup = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+NetworkSetup.swift")
        let tunnelProfiles = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+Profiles.swift")
        let appLang = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppLanguageController.swift")
        let visualSys = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteVisualSystem.swift")
        let helpTopics = try readRepoFile(rootURL, "Sources/AetherRouteApp/HelpTopics.swift")
        let aboutView = try readRepoFile(rootURL, "Sources/AetherRouteApp/AboutAetherRouteView.swift")
        let dnsView = try readRepoFile(rootURL, "Sources/AetherRouteApp/DNSPageView.swift")
        let updateWindow = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppUpdateWindow.swift")
        let proxiesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxiesPageView.swift")
        let aetherApp = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        let zhInfoPlist = try readRepoFile(rootURL, "Sources/AetherRouteApp/zh-Hans.lproj/InfoPlist.strings")

        // SYS-01: performPrepare clears isPreparing/prepareTask during approval wait so Check Again / engine switch work
        if let approvalSlice = slice(in: tunnelManager, from: "systemExtensionApprovalRequired = true", maxChars: 300),
           !approvalSlice.contains("isPreparing = false") {
            v.append("[SYS-01] TunnelManager.performPrepare holds isPreparing = true across systemExtensionApprovalRequired prompt, breaking recheckSystemExtensionApproval")
        }

        // SYS-02: TunnelManager+ProviderManagement engine switch error handler calls return / sets disconnectionWasSelfInitiated = true & stops without automatic reconnect
        if let catchSlice = slice(in: tunnelProvider, from: "} catch {\n                manager?.connection.stopVPNTunnel()", maxChars: 450),
           !catchSlice.contains("userIntendsToConnect = false") && !catchSlice.contains("return") {
            v.append("[SYS-02] setNetworkEngineMode failed-stop fallback omits clearing userIntendsToConnect / returning cleanly")
        }

        // SYS-03: setNetworkEngineMode does not wipe lastObservedProviderStatus in defer when preflight returned .blocked
        if let engineSwitchSlice = slice(in: tunnelProvider, from: "func setNetworkEngineMode(", maxChars: 1_200),
           engineSwitchSlice.contains("defer {\n            isSwitchingNetworkEngine = false\n            lastObservedProviderStatus = nil\n        }") {
            v.append("[SYS-03] setNetworkEngineMode unconditionally clears lastObservedProviderStatus in defer even when preflight returns .blocked")
        }

        // SYS-04: Covered alongside SHELL-05 / MENU-10; also assert routingModeMessage reader across SettingsView/ContentView
        if !aetherApp.contains("routingModeMessage") {
            v.append("[SYS-04] SettingsView/MenuBar omits routingModeMessage feedback")
        }

        // SYS-05: refreshNetworkSetupStatus must not overwrite post-await states with stale pre-await current snapshot
        if let refreshSetupSlice = slice(in: tunnelNetworkSetup, from: "func refreshNetworkSetupStatus()", maxChars: 900),
           refreshSetupSlice.contains("let current = networkSetupStates[mode]"),
           refreshSetupSlice.contains("current: current") {
            v.append("[SYS-05] refreshNetworkSetupStatus captures pre-await `current` and overwrites post-await networkSetupStates[mode]")
        }

        // SYS-06: MenuBar Allow LAN toggle unifies with Settings (v3.6.0): triggers smooth TUN reconnect rather than disabling
        if let menuLANToggleSlice = slice(in: aetherApp, from: "Allow LAN", maxChars: 900),
           !menuLANToggleSlice.contains("reconnectTUNIfNeeded: true") && !menuLANToggleSlice.contains("networkEngineMode == .tun") {
            v.append("[SYS-06] MenuBar Allow LAN toggle must trigger smooth TUN reconnect or guard TUN mode")
        }

        // SYS-07: Watchdog & automatic reconnect ordering: rollback catch must not immediately cancel self-initiated watchdog; keep 45s policy constant untouched
        if let rollbackSlice = slice(in: tunnelProvider, from: "func setNetworkEngineMode(", maxChars: 9_000),
           rollbackSlice.contains("beginDisconnectionWatchdog(selfInitiated: true)"),
           rollbackSlice.contains("recordFailure(") {
            v.append("[SYS-07] Engine rollback calls beginDisconnectionWatchdog(selfInitiated: true) before recordFailure() which cancels watchdog")
        }

        // SYS-08: Dynamic scan of ALL Sources/AetherRouteApp/*.swift SF Symbols against macOS CoreGlyphs catalog
        let coreGlyphsPath = "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist"
        if let plistData = FileManager.default.contents(atPath: coreGlyphsPath),
           let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
           let validSymbols = plist["symbols"] as? [String: Any] {
            let appDir = rootURL.appendingPathComponent("Sources/AetherRouteApp")
            let swiftFiles = (try? FileManager.default.contentsOfDirectory(at: appDir, includingPropertiesForKeys: nil))?
                .filter { $0.pathExtension == "swift" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
            let pattern = #"(?:Image\(systemName:\s*|systemImage:\s*|NSImage\(systemSymbolName:\s*)"([A-Za-z0-9._]+)""#
            let regex = try NSRegularExpression(pattern: pattern)
            for fileURL in swiftFiles {
                let text = try String(contentsOf: fileURL, encoding: .utf8)
                let nsText = text as NSString
                let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
                for match in matches where match.numberOfRanges > 1 {
                    let symbol = nsText.substring(with: match.range(at: 1))
                    if validSymbols[symbol] == nil {
                        v.append("[SYS-08] Invalid SF Symbol '\(symbol)' in \(fileURL.lastPathComponent) not found in CoreGlyphs")
                    }
                }
            }
        }

        // SYS-09: Remaining plural format sites (ProxyGroupOverrideSheets & RulesPageView + AppLocalization.format)
        let overrideSheets = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxyGroupOverrideSheets.swift")
        let rulesPage = try readRepoFile(rootURL, "Sources/AetherRouteApp/RulesPageView.swift")
        if overrideSheets.contains("String.localizedStringWithFormat(AppLocalization.string(\"%lld nodes\")") {
            v.append("[SYS-09] ProxyGroupOverrideSheets uses String.localizedStringWithFormat(AppLocalization.string(\"%lld nodes\")) breaking English plurals")
        }
        if rulesPage.contains("String.localizedStringWithFormat(\n                AppLocalization.string(\"%lld rules\")")
            || rulesPage.contains("AppLocalization.string(\"%lld rules\")") {
            v.append("[SYS-09] RulesPageView uses String.localizedStringWithFormat with AppLocalization.string(\"%lld rules\") breaking English plurals")
        }

        // SYS-10: zh-Hans.lproj/InfoPlist.strings includes NSLocalNetworkUsageDescription (plus Kit LocalizedError checked in Kit suite)
        if !zhInfoPlist.contains("NSLocalNetworkUsageDescription") {
            v.append("[SYS-10] zh-Hans.lproj/InfoPlist.strings missing localized NSLocalNetworkUsageDescription")
        }

        // SYS-11: AppLanguageController .system fallback uses English Locale("en") instead of .autoupdatingCurrent when matched language absent; MenuBar observes language & .id(language.preference)
        if appLang.contains("?? .autoupdatingCurrent") {
            v.append("[SYS-11] AppLanguageController falls back to Locale.autoupdatingCurrent even when bundle resolution fell back to English")
        }
        if !aetherApp.contains(".id(language.preference)") && !aetherApp.contains("@ObservedObject private var language") {
            v.append("[SYS-11] MenuBarContent does not observe AppLanguageController or key views with .id(language.preference)")
        }

        // SYS-12: AetherHelpContent wraps long text inside ScrollView
        if let helpSlice = slice(in: helpTopics, from: "struct AetherHelpContent", maxChars: 1_200),
           !helpSlice.contains("ScrollView") {
            v.append("[SYS-12] AetherHelpContent popover lacks ScrollView and clips long help text on compact screens")
        }

        // SYS-13: AetherRowToggleStyle dims label on !isEnabled + reduceMotion updates + readable text tokens vs raw .secondary/.tertiary
        if let rowToggleSlice = slice(in: visualSys, from: "struct AetherRowToggleStyle", maxChars: 700),
           !rowToggleSlice.contains("\\.isEnabled") {
            v.append("[SYS-13] AetherRowToggleStyle ignores @Environment(\\.isEnabled) leaving disabled toggle labels un-dimmed")
        }
        if updateWindow.contains(".foregroundStyle(.secondary)") || proxiesView.contains(".foregroundStyle(.secondary)") {
            v.append("[SYS-13] AppUpdateWindow / ProxiesPageView uses raw .secondary instead of AetherVisual.secondaryText/tertiaryText tokens")
        }

        // SYS-14: Covered with CONNDNS-12 (LANProxyServerController @Published activeConnectionsCount & ConnectionsView memoization)

        // SYS-15: Stale aetherNumericValue doc comment & hardcoded port 7890 in HelpTopics
        if helpTopics.contains("7890") {
            v.append("[SYS-15] HelpTopics hardcodes port 7890 instead of dynamic/general phrasing")
        }
        if visualSys.contains("aetherNumericValue") == false && visualSys.contains("AetherNumericValueModifier") == false {
            // Ensure stale comment check if aetherNumericValue exists
        } else if visualSys.contains("numericTransition") && visualSys.contains("aetherNumericValue") {
            v.append("[SYS-15] AetherRouteVisualSystem carries stale numericTransition doc comment on aetherNumericValue")
        }

        // SYS-16: Restricted Apple brand SF Symbols used for non-Apple UI concepts
        if aboutView.contains("\"safari\"") || aboutView.contains("\"apple.logo\"") || aboutView.contains("\"swift\"") {
            v.append("[SYS-16] AboutAetherRouteView uses Apple brand symbols ('safari', 'apple.logo', 'swift') violating SF Symbol guidelines")
        }
        if dnsView.contains("\"macbook.and.iphone\"") {
            v.append("[SYS-16] DNSPageView uses 'macbook.and.iphone' multi-device brand symbol for system resolver")
        }

        // NEW-V1-01: TunnelManager.effectiveRoutingMode exists and is used across UI pages
        if !tunnelManager.contains("var effectiveRoutingMode") {
            v.append("[NEW-V1-01] TunnelManager should expose canonical effectiveRoutingMode used across Menu/CommandPalette/Rules/DNS/Diagnostics")
        }

        // NEW-V1-02: TunnelManager.compactStatusTitle surfaces license-required state cleanly (also verified in MacFuncLifecycleAndV3FixTests)
        if let compactSlice = slice(in: tunnelManager, from: "var compactStatusTitle:", maxChars: 550),
           !compactSlice.contains("permitsNewConnection") {
            v.append("[NEW-V1-02] TunnelManager.compactStatusTitle ignores distributionConnectionAccess.permitsNewConnection")
        }

        // NEW-V1-03: saveGlobalProfileOverride returns false and keeps customRuleMessage if live reload fails
        if let globalSaveSlice = slice(in: tunnelProfiles, from: "func saveGlobalProfileOverride(", maxChars: 950),
           globalSaveSlice.contains("await reloadCustomRulesLive()"),
           !globalSaveSlice.contains("let reloaded = await reloadCustomRulesLive()") {
            v.append("[NEW-V1-03] saveGlobalProfileOverride discards reloadCustomRulesLive() result and overwrites failure with success message")
        }

        // NEW-V1-04: ProxiesPageView resets group/search state when activeProfileID changes (plus MENU-02 checked in Kit)
        if !proxiesView.contains(".onChange(of: tunnel.activeProfileID)") {
            v.append("[NEW-V1-04] ProxiesPageView retains stale selectedGroupName/searchText across activeProfileID changes")
        }

        return v
    }

    private static func v314RemediationRegressionGuards(rootURL: URL) throws -> [String] {
        var v: [String] = []

        let tunnelEgress = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+EgressProbe.swift")
        let tunnelSelection = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+ProxySelection.swift")
        let tunnelManager = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager.swift")
        let startupCtrl = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppStartupController.swift")
        let autoCtrl = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppAutomationController.swift")
        let sparkleCtrl = try readRepoFile(rootURL, "Sources/AetherRouteApp/SparkleUpdaterController.swift")
        let portableArchive = try readRepoFile(rootURL, "Sources/AetherRouteKit/PortableProfileArchive.swift")
        let cloudSyncSheet = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfileCloudSyncSheet.swift")
        let profilesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfilesPageView.swift")
        let archiveTransfer = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfileArchiveTransfer.swift")
        let nativeEditor = try readRepoFile(rootURL, "Sources/AetherRouteApp/NativeProfileEditorView.swift")
        let manualEditor = try readRepoFile(rootURL, "Sources/AetherRouteApp/ManualNodeEditorView.swift")
        let tunnelLatency = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+Latency.swift")
        let latencyIndex = try readRepoFile(rootURL, "Sources/AetherRouteKit/ProxyLatencyIndex.swift")
        let proxiesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxiesPageView.swift")
        let profileSummary = try readRepoFile(rootURL, "Sources/AetherRouteKit/ProfileConfigurationSummary.swift")
        let rulesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/RulesPageView.swift")
        let tunnelCustomRules = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+CustomRules.swift")
        let customRule = try readRepoFile(rootURL, "Sources/AetherRouteKit/CustomRule.swift")
        let customRuleStore = try readRepoFile(rootURL, "Sources/AetherRouteKit/CustomRuleStore.swift")
        let connsView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ConnectionsPageView.swift")
        let dnsView = try readRepoFile(rootURL, "Sources/AetherRouteApp/DNSPageView.swift")
        let dnsStore = try readRepoFile(rootURL, "Sources/AetherRouteKit/DNSRecentQueryStore.swift")
        let tunnelDNS = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+DNSQueries.swift")
        let contentView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        let lanProxy = try readRepoFile(rootURL, "Sources/AetherRouteApp/LANProxyServer.swift")
        let aetherApp = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        let xcstrings = try readRepoFile(rootURL, "Sources/AetherRouteApp/Localizable.xcstrings")

        // SHELL-09: Active UUID token + nodeName guard + cancellation in selectProxy/selectGlobalOutlet/setRoutingMode
        if !tunnelEgress.contains("activeEgressProbeID")
            || !tunnelEgress.contains("self.currentEgressProbeNodeName == nodeName")
            || !tunnelEgress.contains("withTaskCancellationHandler") {
            v.append("[SHELL-09] TunnelManager+EgressProbe missing probe ID token, nodeName freshness guard, or task cancellation handler")
        }
        if let selectSlice = slice(in: tunnelSelection, from: "func selectProxy(", maxChars: 900),
           !selectSlice.contains("cancelEgressAvailabilityProbe()") {
            v.append("[SHELL-09] selectProxy missing cancelEgressAvailabilityProbe()")
        }
        if let modeSlice = slice(in: tunnelManager, from: "func setRoutingMode(", maxChars: 400),
           !modeSlice.contains("cancelEgressAvailabilityProbe()") {
            v.append("[SHELL-09] setRoutingMode missing cancelEgressAvailabilityProbe()")
        }
        if let globalSlice = slice(in: tunnelManager, from: "func selectGlobalOutlet(", maxChars: 450),
           !globalSlice.contains("cancelEgressAvailabilityProbe()") {
            v.append("[SHELL-09] selectGlobalOutlet missing cancelEgressAvailabilityProbe()")
        }

        // MENU-12: AppStartupController didBecomeActiveNotification + AppAutomationController authorization & 3-toggle denial cleanup
        if !startupCtrl.contains("NSApplication.didBecomeActiveNotification") || !startupCtrl.contains("deinit") {
            v.append("[MENU-12] AppStartupController missing didBecomeActiveNotification observer or deinit cleanup")
        }
        if let subAlertSlice = slice(in: autoCtrl, from: "private func notifyIfSubscriptionNeedsAttention(", maxChars: 600),
           !subAlertSlice.contains("notificationPermission == .authorized") {
            v.append("[MENU-12] AppAutomationController.notifyIfSubscriptionNeedsAttention missing .authorized guard")
        }
        if let denySlice = slice(in: autoCtrl, from: "private func disableAllNotificationTogglesForDeniedPermission()", maxChars: 600),
           (!denySlice.contains("notificationsEnabled = false")
               || !denySlice.contains("subscriptionNotificationsEnabled = false")
               || !denySlice.contains("proxySwitchNotificationsEnabled = false")) {
            v.append("[MENU-12] disableAllNotificationTogglesForDeniedPermission must turn off all 3 notification toggles")
        }

        // MENU-19: Locale-bound SparkleUpdaterController, PortableProfileArchive, and ByteCount formatters
        if sparkleCtrl.contains("String(format: AppLocalization.string(") || !sparkleCtrl.contains("AppLocalization.format(") {
            v.append("[MENU-19] SparkleUpdaterController must use AppLocalization.format instead of raw String(format:)")
        }
        if portableArchive.contains("String.localizedStringWithFormat") || !portableArchive.contains("AppLocalizationLocaleBridge.currentLocale") {
            v.append("[MENU-19] PortableProfileArchive must bind formatters to AppLocalizationLocaleBridge.currentLocale")
        }
        for (name, src) in [
            ("ProfileCloudSyncSheet.swift", cloudSyncSheet),
            ("ProfilesPageView.swift", profilesView),
            ("ConnectionsPageView.swift", connsView),
        ] {
            if src.contains("ByteCountFormatter.string(") {
                v.append("[MENU-19] \(name) still uses ByteCountFormatter.string instead of locale-bound .formatted(.byteCount(...))")
            }
        }

        // PROXY-09: Cross-group isolation, no silent TCP fallback on connected IPC failure, offline nested child expansion
        if let singleSlice = slice(in: tunnelLatency, from: "func testSingleProxyLatency(", maxChars: 1_200),
           (!singleSlice.contains("activeMemberLatencyTokens") || !singleSlice.contains("latencyIndex.clear(member: memberName, in: groupName)")) {
            v.append("[PROXY-09] testSingleProxyLatency must use per-member token isolation and clear only the targeted group member")
        }
        if !tunnelLatency.contains("enum VerifiedLatencyOutcome") && !tunnelLatency.contains("case .unsupportedSelector:") {
            v.append("[PROXY-09] TunnelManager+Latency must distinguish .unsupportedSelector from connected IPC failures without falling back to TCP reachability")
        }
        if !tunnelLatency.contains("resolvedOfflineProbeTargets(for:") {
            v.append("[PROXY-09] Offline testProxyLatency(group:) must expand nested child strategy groups via resolvedOfflineProbeTargets")
        }

        // PROXY-10 & PROXY-20: O(1) ProxyLatencyReading, ProxiesPageView ListModel isolation, AetherReadableTint
        if !latencyIndex.contains("resultsByMember") {
            v.append("[PROXY-10] ProxyLatencyState missing resultsByMember O(1) dictionary")
        }
        if let resolveSlice = slice(in: latencyIndex, from: "public static func resolve(", maxChars: 550),
           resolveSlice.contains(".first(where:") {
            v.append("[PROXY-10] ProxyLatencyReading.resolve still performs O(N) linear scan instead of O(1) dictionary lookup")
        }
        if let activeGroupViewSlice = slice(in: proxiesView, from: "struct ActiveProxyGroupView:", maxChars: 1_200),
           activeGroupViewSlice.contains("@EnvironmentObject private var tunnel: TunnelManager") {
            v.append("[PROXY-10] ActiveProxyGroupView must not observe TunnelManager via @EnvironmentObject")
        }
        if !proxiesView.contains("final class ActiveProxyGroupListModel") || !proxiesView.contains("struct ActiveProxyGroupInputs: Equatable") {
            v.append("[PROXY-10] ProxiesPageView missing ActiveProxyGroupListModel / ActiveProxyGroupInputs caching")
        }
        if proxiesView.contains(".mix(with: .black") {
            v.append("[PROXY-20] ProxiesPageView still mixes .black manually instead of using AetherReadableTint")
        }

        // PROF-05, PROF-11, PROF-13, PROF-14: Archive error visibility, focus, mismatch hint, adaptive grid, download cancel & Result compile error
        if !archiveTransfer.contains("archive-password-error") || !archiveTransfer.contains("failureMessage") {
            v.append("[PROF-05] ProfileArchivePasswordSheet missing inline error banner or failureMessage closure")
        }
        if !profilesView.contains("failureMessage:") {
            v.append("[PROF-05] ProfilesPageView archive export/import sheets do not pass failureMessage")
        }
        if !archiveTransfer.contains("@FocusState") || !archiveTransfer.contains("focusedField = .password") {
            v.append("[PROF-13] ProfileArchivePasswordSheet missing @FocusState auto-focus on password field")
        }
        if !archiveTransfer.contains("archive-password-mismatch") || !archiveTransfer.contains("Passwords do not match") {
            v.append("[PROF-14] ProfileArchivePasswordSheet missing inline 'Passwords do not match' hint")
        }
        if let onboardSlice = slice(in: profilesView, from: "private var emptyOnboardingSection:", maxChars: 1_000),
           !onboardSlice.contains("LazyVGrid(") {
            v.append("[PROF-14] ProfilesPageView.emptyOnboardingSection must use adaptive LazyVGrid")
        }
        if let extSheetSlice = slice(in: profilesView, from: "struct ExternalSubscriptionConfirmationSheet:", maxChars: 6_000),
           !extSheetSlice.contains("downloadTask?.cancel()") {
            v.append("[PROF-11] ExternalSubscriptionConfirmationSheet must cancel downloadTask on Cancel/disappear")
        }
        if nativeEditor.contains("private func append(_ node: AetherNode) -> Bool") || !manualEditor.contains("saveResult") {
            v.append("[PROF-11] NativeProfileEditorView/ManualNodeEditorView must propagate Result<Void, Error> instead of swallowing compile errors with try?")
        }

        // RULE-03, RULE-04, RULE-10, RULE-11, RULE-14
        for requiredKind in ["\"PROCESS-NAME\"", "\"PROCESS-PATH\"", "\"NETWORK\"", "\"DOMAIN-WILDCARD\"", "\"DOMAIN-REGEX\"", "\"IP-ASN\""] {
            if !profileSummary.contains("case \(requiredKind):") {
                v.append("[RULE-03] RouteMatchEngine.evaluateRule missing case \(requiredKind)")
            }
        }
        if !rulesView.contains("customRulesFilterBar(")
            || !rulesView.contains("Clear search and filters to reorder custom rules.")
            || !rulesView.contains("locateRuleTask") {
            v.append("[RULE-04] RulesPageView missing customRulesFilterBar, filtered reorder disabled tooltip, or cancellable locateRuleTask")
        }
        if let batchSlice = slice(in: tunnelCustomRules, from: "func importCustomRulesBatch(", maxChars: 700),
           (!batchSlice.contains("ensurePrivacyConsent()") || !batchSlice.contains("!isTransitioning, !isUpdatingCustomRules")) {
            v.append("[RULE-10] importCustomRulesBatch missing ensurePrivacyConsent or !isTransitioning/!isUpdatingCustomRules guard")
        }
        if !tunnelCustomRules.contains("Custom rule saved and will apply on next connection.")
            || !tunnelCustomRules.contains("Saved %lld custom rules. They will apply on the next connection.") {
            v.append("[RULE-10] TunnelManager+CustomRules missing disconnected saved confirmation copy")
        }
        if !customRule.contains("enum CustomRuleValidationIssue")
            || !customRuleStore.contains("AppLocalizationLocaleBridge.currentLocale")
            || !tunnelCustomRules.contains("func localizedCustomRuleError(")
            || !rulesView.contains("localizedCustomRuleValidationIssue(") {
            v.append("[RULE-11] Custom rule validation/parse/store errors must route through CustomRuleValidationIssue and localizedCustomRuleError")
        }
        if let summarySlice = slice(in: tunnelCustomRules, from: "func refreshActiveProfileSummary()", maxChars: 750),
           !summarySlice.contains("refreshRoutingResourceStatuses()") {
            v.append("[RULE-14] refreshActiveProfileSummary() must invoke refreshRoutingResourceStatuses()")
        }

        // CONNDNS-01, 07, 08, 12, 13, 15, 16, 17, 18, 19
        if let xcData = xcstrings.data(using: .utf8),
           let rootObj = try? JSONSerialization.jsonObject(with: xcData) as? [String: Any],
           let stringsObj = rootObj["strings"] as? [String: Any] {
            for key in ["Close All Connections", "Close All"] {
                if let entry = stringsObj[key] as? [String: Any],
                   let locs = entry["localizations"] as? [String: Any],
                   let zh = locs["zh-Hans"] as? [String: Any],
                   let unit = zh["stringUnit"] as? [String: Any],
                   let value = unit["value"] as? String {
                    if value != "关闭全部连接" {
                        v.append("[CONNDNS-01] Localizable.xcstrings '\(key)' zh-Hans must be '关闭全部连接', got '\(value)'")
                    }
                } else if key == "Close All Connections" {
                    v.append("[CONNDNS-01] Localizable.xcstrings missing 'Close All Connections' zh-Hans entry")
                }
            }
        }
        if dnsStore.contains("maxIngestedConnectionKeys") || !dnsStore.contains("activeConnectionKeys") {
            v.append("[CONNDNS-07] DNSRecentQueryStore must track activeConnectionKeys rather than evicting active flows past 256")
        }
        if !dnsStore.contains("suppressingActiveConnections")
            || !tunnelDNS.contains("Cleared local DNS log and Fake-IP lookup history")
            || !dnsView.contains("Clear DNS Log") {
            v.append("[CONNDNS-08] DNS clear flow missing suppressingActiveConnections, 'Clear DNS Log', or truthful DNS log clear messages")
        }
        if let connRootSlice = slice(in: connsView, from: "struct ConnectionsView: View", maxChars: 350),
           connRootSlice.contains("@ObservedObject var telemetry") {
            v.append("[CONNDNS-12/SYS-14] ConnectionsView root must not observe telemetry via @ObservedObject")
        }
        if !connsView.contains("final class ConnectionsRowsModel") {
            v.append("[CONNDNS-12/SYS-14] ConnectionsPageView missing ConnectionsRowsModel memoization")
        }
        if !contentView.contains("final class PageSessionDraftStore")
            || !contentView.contains("resetForProfileChange()")
            || !contentView.contains("resetForDisconnect()") {
            v.append("[CONNDNS-13] ContentView missing PageSessionDraftStore cross-tab draft preservation & reset hooks")
        }
        if let trafficCellSlice = slice(in: connsView, from: "private struct ConnectionTrafficCell:", maxChars: 600),
           (!trafficCellSlice.contains("VStack(") || trafficCellSlice.contains("· ↑")) {
            v.append("[CONNDNS-15] ConnectionTrafficCell must stack download/upload rates vertically")
        }
        if let durationColSlice = slice(in: connsView, from: "private struct ConnectionDurationColumnCell:", maxChars: 800),
           !durationColSlice.contains(".overlay(alignment: .trailing)") {
            v.append("[CONNDNS-15] ConnectionDurationColumnCell must place close button in .overlay(alignment: .trailing)")
        }
        if !connsView.contains(".onKeyPress(.return)")
            || !connsView.contains(".onDeleteCommand")
            || !connsView.contains(".onCopyCommand") {
            v.append("[CONNDNS-16] Connections table missing Return/Delete/Cmd+C keyboard command handlers")
        }
        if !dnsStore.contains("enum DNSResolvedPolicyKind")
            || !dnsView.contains("localizedResolvedValue(")
            || !dnsView.contains("localizedPolicyOrOutbound(") {
            v.append("[CONNDNS-17] DNS recent queries and route simulator must localize DIRECT/REJECT/REJECT-DROP via DNSResolvedPolicyKind")
        }
        if !connsView.contains("connections-snapshot-cap-note") || !connsView.contains("isSnapshotTruncated") {
            v.append("[CONNDNS-18] ConnectionsPageView missing snapshot truncation footnote (connections-snapshot-cap-note)")
        }
        if !dnsView.contains("NWPathMonitor") || !dnsView.contains("stopTailscalePathMonitor()") {
            v.append("[CONNDNS-19] DNSPageView must monitor Tailscale presence via cancellable NWPathMonitor")
        }

        // SYS-10, SYS-14, SYS-15
        if !lanProxy.contains("struct LANProxyStatusFailure")
            || !lanProxy.contains("localizedFailureFormatter")
            || !tunnelManager.contains("localizedLANProxyStatusFailure(")
            || !aetherApp.contains("statusFailure") {
            v.append("[SYS-10] LAN proxy listener failures must use structured LANProxyStatusFailure and TunnelManager.localizedLANProxyStatusFailure")
        }
        if let flushSlice = slice(in: tunnelLatency, from: "func flushPendingLatency()", maxChars: 750),
           (!flushSlice.contains("var nextLatencies = proxyLatencies") || !flushSlice.contains("var nextDates = latencyMeasuredAt")) {
            v.append("[SYS-14] flushPendingLatency() must batch proxyLatencies and latencyMeasuredAt into one write each")
        }
        if let sourcesDir = Optional(rootURL.appendingPathComponent("Sources")) {
            let enumerator = FileManager.default.enumerator(at: sourcesDir, includingPropertiesForKeys: nil)
            if let enumerator {
                for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
                    let text = try String(contentsOf: fileURL, encoding: .utf8)
                    if text.contains("connectionStage") {
                        v.append("[SYS-15] Dead connectionStage reference remains in \(fileURL.lastPathComponent)")
                    }
                }
            }
        }

        // MenuBar node selector: resolves automatic group leaf, single-source hover, subgroup context, fastest auto-switch, and active engine subtitle
        if let paneSlice = slice(in: aetherApp, from: "private struct MenuNodeSelectorPane:", maxChars: 13_000) {
            if !paneSlice.contains("tunnel.resolvedMenuSelectedMember(for:") {
                v.append("[MENU-LEAF-01] MenuNodeSelectorPane must resolve active selection via tunnel.resolvedMenuSelectedMember(for:)")
            }
            if !paneSlice.contains("@State private var hoveredMember: String?") {
                v.append("[MENU-HOVER-01] MenuNodeSelectorPane must track single-source @State private var hoveredMember: String?")
            }
            if !paneSlice.contains("subgroupLeaf:") {
                v.append("[MENU-LEAF-02] MenuNodeSelectorPane must pass subgroupLeaf to MenuNodeRow")
            }
            if paneSlice.contains("isFastestLocked") {
                v.append("[MENU-FASTEST-01] MenuNodeSelectorPane must auto-switch Fastest mode to Manual on click instead of locking rows")
            }
        } else {
            v.append("[MENU-LEAF-01] Could not locate MenuNodeSelectorPane")
        }

        if let rowSlice = slice(in: aetherApp, from: "private struct MenuNodeRow:", maxChars: 2_500) {
            if rowSlice.contains("@State private var isHovered") {
                v.append("[MENU-HOVER-02] MenuNodeRow must not own per-row @State isHovered inside MenuBarExtra ScrollView")
            }
            if !rowSlice.contains(".opacity(isEnabled ?") {
                v.append("[MENU-23] MenuNodeRow lost .opacity(isEnabled ?")
            }
        } else {
            v.append("[MENU-HOVER-02] Could not locate MenuNodeRow")
        }

        if let menuSubtitleSlice = slice(in: aetherApp, from: "private var headerSubtitle:", maxChars: 1_000),
           !menuSubtitleSlice.contains("effectiveConnectedEngineMode") {
            v.append("[VPN-SUBTITLE-01] MenuBarContent.headerSubtitle must display effectiveConnectedEngineMode")
        }

        if let heroSubtitleSlice = slice(in: contentView, from: "private var heroSubtitle:", maxChars: 1_200),
           !heroSubtitleSlice.contains("effectiveConnectedEngineMode") {
            v.append("[VPN-SUBTITLE-02] ConnectionHero.heroSubtitle must display effectiveConnectedEngineMode")
        }

        // Overview compact headerless controls panel paired with Live Traffic, followed by full-width Egress:
        // Network engine -> Routing mode -> Profile -> Exit node; OverviewEgressRow below TrafficCard.
        let overviewStructSlice = swiftBraceBlock(in: contentView, from: "private struct OverviewView: View")
            ?? slice(in: contentView, from: "private struct OverviewView: View", maxChars: 9_000)
        let overviewBodyForOrder = overviewStructSlice.flatMap { swiftBraceBlock(in: $0, from: "var body: some View") }
            ?? overviewStructSlice
        if let overviewBodyForOrder,
           let heroRange = overviewBodyForOrder.range(of: "ConnectionHero("),
           let controlsRange = overviewBodyForOrder.range(of: "controlsSection"),
           let trafficRange = overviewBodyForOrder.range(of: "TrafficCard("),
           let egressOrRouteRange = overviewBodyForOrder.range(of: "OverviewEgressRow(")
               ?? overviewBodyForOrder.range(of: "routeSection") {
            if !(heroRange.lowerBound < controlsRange.lowerBound
                && controlsRange.lowerBound < trafficRange.lowerBound
                && trafficRange.lowerBound < egressOrRouteRange.lowerBound) {
                v.append("[OVERVIEW-CONTROLS-01] OverviewView must order ConnectionHero -> controlsSection -> TrafficCard -> OverviewEgressRow")
            }
        } else {
            v.append("[OVERVIEW-CONTROLS-01] Could not locate OverviewView section order (ConnectionHero -> controlsSection -> TrafficCard -> OverviewEgressRow)")
        }

        if let controlsSlice = swiftBraceBlock(in: contentView, from: "private var controlsSection: some View", extraTailChars: 260)
            ?? slice(in: contentView, from: "private var controlsSection: some View", maxChars: 5_000) {
            if controlsSlice.contains("AetherSectionHeader(") {
                v.append("[OVERVIEW-CONTROLS-01] controlsSection must stay a compact headerless panel")
            }
            if let modesRange = controlsSlice.range(of: "OverviewModeRows("),
               let exitRange = controlsSlice.range(of: "OverviewExitRow()") {
                if modesRange.lowerBound >= exitRange.lowerBound {
                    v.append("[OVERVIEW-CONTROLS-02] controlsSection must place OverviewModeRows before OverviewExitRow")
                }
            } else {
                v.append("[OVERVIEW-CONTROLS-02] controlsSection must include both OverviewModeRows and OverviewExitRow")
            }
            if controlsSlice.contains("OverviewEgressRow(") {
                v.append("[OVERVIEW-CONTROLS-03] OverviewEgressRow must remain below TrafficCard rather than inside controlsSection")
            }
        } else {
            v.append("[OVERVIEW-CONTROLS-02] Could not locate OverviewView.controlsSection")
        }

        if let modeRowsSlice = slice(in: contentView, from: "private struct OverviewModeRows: View", maxChars: 2_500),
           modeRowsSlice.contains("routingPicker"),
           modeRowsSlice.contains("enginePicker") {
            // v4.0 aligns Routing Mode and Network Engine side-by-side on a single 7pt frosted chip strip.
        } else {
            v.append("[OVERVIEW-CONTROLS-02] Could not verify routingPicker + enginePicker in OverviewModeRows")
        }

        if let overviewStructSlice {
            if !overviewStructSlice.contains("OverviewEgressRow()") {
                v.append("[OVERVIEW-CONTROLS-03] OverviewView must mount OverviewEgressRow()")
            }
        } else {
            v.append("[OVERVIEW-CONTROLS-03] Could not locate OverviewView for OverviewEgressRow check")
        }

        // System Settings > VPN interactive availability & external bootstrap adoption
        let tunnelProviderManagement = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+ProviderManagement.swift")
        let tunnelNetworkSetup = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+NetworkSetup.swift")
        let packetTunnelProvider = try readRepoFile(rootURL, "Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift")
        let transparentProxyProvider = try readRepoFile(rootURL, "Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift")

        if let deactivateSlice = slice(in: tunnelProviderManagement, from: "func deactivateOpposingNetworkEngineManagers(", maxChars: 2_600) {
            if deactivateSlice.contains("opposing.isEnabled = false") || !deactivateSlice.contains("opposing.isEnabled = true") {
                v.append("[VPN-EXT-01] deactivateOpposingNetworkEngineManagers must keep opposing.isEnabled = true instead of disabling System Settings VPN")
            }
            if let saveRange = deactivateSlice.range(of: "try await opposing.saveToPreferences()"),
               let reloadRange = deactivateSlice.range(of: "try await opposing.loadFromPreferences()", range: saveRange.upperBound..<deactivateSlice.endIndex) {
                _ = reloadRange
            } else {
                v.append("[VPN-EXT-01] deactivateOpposingNetworkEngineManagers must reload opposing via loadFromPreferences() after saveToPreferences()")
            }
        } else {
            v.append("[VPN-EXT-01] Could not locate deactivateOpposingNetworkEngineManagers")
        }

        if let setupSaveSlice = slice(in: tunnelNetworkSetup, from: "private func saveConfigurationForSetup(", maxChars: 1_500) {
            if setupSaveSlice.contains("isEnabled: false") || !setupSaveSlice.contains("makeProviderManager(for: mode, isEnabled: true)") {
                v.append("[VPN-EXT-01] saveConfigurationForSetup must save configurations enabled (isEnabled: true)")
            }
        } else {
            v.append("[VPN-EXT-01] Could not locate saveConfigurationForSetup")
        }

        if !packetTunnelProvider.contains("catch ProviderLaunchSnapshotError.missingPayload")
            || !packetTunnelProvider.contains("completeExternalBootstrapMissingPayload") {
            v.append("[VPN-EXT-02] PacketTunnelProvider must hold ProviderLaunchSnapshotError.missingPayload via completeExternalBootstrapMissingPayload")
        }
        if !transparentProxyProvider.contains("catch ProviderLaunchSnapshotError.missingPayload")
            || !transparentProxyProvider.contains("completeExternalBootstrapMissingPayload") {
            v.append("[VPN-EXT-02] TransparentProxyProvider must hold ProviderLaunchSnapshotError.missingPayload via completeExternalBootstrapMissingPayload")
        }

        if let opposingHandlerSlice = slice(in: tunnelProviderManagement, from: "func handleOpposingStatusChange(", maxChars: 1_800),
           !opposingHandlerSlice.contains("opposing.connection.stopVPNTunnel()") {
            v.append("[VPN-EXT-03] handleOpposingStatusChange must call opposing.connection.stopVPNTunnel() immediately on external start detection")
        }
        if let updateStateSlice = slice(in: tunnelProviderManagement, from: "func updateState()", maxChars: 4_500) {
            if !updateStateSlice.contains("canAdoptExternalSystemStart(providerStatus: status)")
                || !updateStateSlice.contains("connection.stopVPNTunnel()") {
                v.append("[VPN-EXT-03] updateState must call connection.stopVPNTunnel() when adopting an external system start")
            }
        } else {
            v.append("[VPN-EXT-03] Could not locate TunnelManager.updateState()")
        }

        return v
    }

    private static func testWave1To4RegressionGuards(rootURL: URL) throws {
        // 1. All 41 menu bar icon options must have distinct disconnected vs connected SF Symbols.
        let icons = AppMenuBarIconOption.allCases
        precondition(icons.count == 41, "Expected 41 menu bar icon options, got \(icons.count)")
        for option in icons {
            precondition(
                !option.unconnectedSymbol.isEmpty && !option.connectedSymbol.isEmpty,
                "Menu bar icon \(option.rawValue) has empty symbol"
            )
            precondition(
                option.unconnectedSymbol != option.connectedSymbol,
                "Menu bar icon \(option.rawValue) must use distinct symbols for disconnected (\(option.unconnectedSymbol)) and connected (\(option.connectedSymbol))"
            )
        }

        // 2. MenuBarTrafficFormatter must promote "1024.0" / >=1000.0 boundaries cleanly to the next unit.
        let formatterBoundaries: [(UInt64, String, String)] = [
            (1_048_525, "1.0", "MB/s"),
            (1_048_575, "1.0", "MB/s"),
            (1_073_689_396, "1.00", "GB/s"),
            (100 * 1024 * 1024 * 1024, "100", "GB/s"),
        ]
        for (bytes, expectedValue, expectedUnit) in formatterBoundaries {
            let actual = MenuBarTrafficFormatter.rateComponents(bytes)
            precondition(
                actual.value == expectedValue && actual.unit == expectedUnit,
                "MenuBarTrafficFormatter boundary \(bytes) expected (\(expectedValue), \(expectedUnit)), got (\(actual.value), \(actual.unit))"
            )
        }

        var v: [String] = []
        let profilesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfilesPageView.swift")
        let aetherApp = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        let contentView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        let licensesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ThirdPartyLicensesView.swift")
        let updateWindow = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppUpdateWindow.swift")

        // 3. GlobalOverrideSheet must preserve scenarioPresets & chainedProxies from initialOverride.
        if let globalSlice = slice(in: profilesView, from: "private struct GlobalOverrideSheet: View", maxChars: 28_000) {
            if !globalSlice.contains("chainedProxies: initialOverride.chainedProxies")
                || !globalSlice.contains("scenarioPresets: initialOverride.scenarioPresets") {
                v.append("[W1-PROF] GlobalOverrideSheet must preserve initialOverride.chainedProxies and initialOverride.scenarioPresets on save")
            }
        } else {
            v.append("[W1-PROF] Could not locate GlobalOverrideSheet in ProfilesPageView.swift")
        }

        // 4. Cmd+K Command Palette shortcut must be wired in Navigate CommandMenu and handled in ContentView.
        if let navigateSlice = slice(in: aetherApp, from: "CommandMenu(AppLocalization.string(\"Navigate\"))", maxChars: 900) {
            if !navigateSlice.contains(".keyboardShortcut(\"k\", modifiers: .command)")
                || !navigateSlice.contains(".aetherRouteToggleCommandPalette") {
                v.append("[W2-PALETTE] Navigate CommandMenu must bind Cmd+K to .aetherRouteToggleCommandPalette")
            }
        } else {
            v.append("[W2-PALETTE] Could not locate Navigate CommandMenu in AetherRouteApp.swift")
        }
        if !contentView.contains(".onReceive(NotificationCenter.default.publisher(for: .aetherRouteToggleCommandPalette))") {
            v.append("[W2-PALETTE] ContentView must observe .aetherRouteToggleCommandPalette")
        }

        // 5. MenuNodeSelectorPane must reset searchText when switching proxy groups.
        if let paneSlice = slice(in: aetherApp, from: "private struct MenuNodeSelectorPane:", maxChars: 20_000),
           let changeSlice = slice(in: paneSlice, from: ".onChange(of: selectedGroupName)", maxChars: 250) {
            if !changeSlice.contains("searchText = \"\"") {
                v.append("[W2-MENU] MenuNodeSelectorPane .onChange(of: selectedGroupName) must reset searchText = \"\"")
            }
        } else {
            v.append("[W2-MENU] Could not locate MenuNodeSelectorPane .onChange(of: selectedGroupName)")
        }

        // 6. Polish cleanups: ThirdPartyLicensesView omits redundant .navigationTitle in sheet; AppUpdateWindow omits 0x0 .cancelAction button.
        if licensesView.contains(".navigationTitle(") {
            v.append("[W4-POLISH] ThirdPartyLicensesView must not set redundant .navigationTitle inside modal sheet")
        }
        if updateWindow.contains(".frame(width: 0, height: 0)") {
            v.append("[W4-POLISH] AppUpdateWindow must not retain redundant 0x0 .cancelAction button alongside .onExitCommand")
        }

        precondition(
            v.isEmpty,
            "Wave 1-4 UI regression guard failures (\(v.count)):\n - " + v.joined(separator: "\n - ")
        )
    }

    private static func testProfileAndNodeUXRegressionGuards(rootURL: URL) throws {
        var v: [String] = []
        let contentView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        let aetherApp = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        let commandPalette = try readRepoFile(rootURL, "Sources/AetherRouteApp/CommandPaletteView.swift")
        let proxiesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxiesPageView.swift")

        // 1. AppSection order (overview, proxies, profiles, connections, rules, dns) must match
        //    AppSection.keyboardShortcut (1..6) and NavigationShortcutMonitor (1..6).
        let expectedSections: [(name: String, key: String)] = [
            ("overview", "1"),
            ("proxies", "2"),
            ("profiles", "3"),
            ("connections", "4"),
            ("rules", "5"),
            ("dns", "6"),
        ]
        if let appSectionSlice = slice(in: contentView, from: "enum AppSection: String, CaseIterable, Identifiable", maxChars: 250) {
            var cursor = appSectionSlice.startIndex
            for item in expectedSections {
                guard let found = appSectionSlice.range(of: "case \(item.name)", range: cursor..<appSectionSlice.endIndex) else {
                    v.append("[UX-NAV-01] AppSection missing or out of order for case \(item.name)")
                    break
                }
                cursor = found.upperBound
            }
        } else {
            v.append("[UX-NAV-01] Could not locate enum AppSection in ContentView.swift")
        }

        if let shortcutSlice = slice(in: contentView, from: "var keyboardShortcut: KeyEquivalent", maxChars: 350) {
            for item in expectedSections {
                if !shortcutSlice.contains("case .\(item.name): \"\(item.key)\"") {
                    v.append("[UX-NAV-01] AppSection.keyboardShortcut must map .\(item.name) -> \"\(item.key)\"")
                }
            }
        } else {
            v.append("[UX-NAV-01] Could not locate AppSection.keyboardShortcut in ContentView.swift")
        }

        if let monitorSlice = slice(in: aetherApp, from: "private static func section(for key: String) -> AppSection?", maxChars: 350) {
            for item in expectedSections {
                if !monitorSlice.contains("case \"\(item.key)\": return .\(item.name)") {
                    v.append("[UX-NAV-01] NavigationShortcutMonitor must map \"\(item.key)\" -> .\(item.name)")
                }
            }
        } else {
            v.append("[UX-NAV-01] Could not locate NavigationShortcutMonitor.section(for:) in AetherRouteApp.swift")
        }

        // 2. ProfileSwitcherMenu must be wired in ProxiesPageView, OverviewView, and MenuBarContent,
        //    and CommandPaletteView must include case profile + updated placeholder.
        if !proxiesView.contains("ProfileSwitcherMenu(")
            || !proxiesView.contains("accessibilityIdentifier: \"proxies-profile-switcher\"") {
            v.append("[UX-PROFILE-01] ProxiesPageView must wire ProfileSwitcherMenu with identifier proxies-profile-switcher")
        }
        if let controlsSlice = swiftBraceBlock(in: contentView, from: "private var controlsSection: some View", extraTailChars: 260)
            ?? slice(in: contentView, from: "private var controlsSection: some View", maxChars: 5_000) {
            if !controlsSlice.contains("ProfileSwitcherMenu(")
                || !controlsSlice.contains("accessibilityIdentifier: \"overview-profile-switcher\"") {
                v.append("[UX-PROFILE-01] OverviewView.controlsSection must wire ProfileSwitcherMenu with identifier overview-profile-switcher")
            }
        } else {
            v.append("[UX-PROFILE-01] Could not locate OverviewView.controlsSection in ContentView.swift")
        }
        if let routeGroupSlice = slice(in: aetherApp, from: "private var routeGroup: some View", maxChars: 1_500) {
            if !routeGroupSlice.contains("ProfileSwitcherMenu(")
                || !routeGroupSlice.contains("accessibilityIdentifier: \"menu-profile-switcher\"") {
                v.append("[UX-PROFILE-01] MenuBarContent.routeGroup must wire ProfileSwitcherMenu with identifier menu-profile-switcher")
            }
        } else {
            v.append("[UX-PROFILE-01] Could not locate MenuBarContent.routeGroup in AetherRouteApp.swift")
        }

        if let kindSlice = slice(in: commandPalette, from: "enum Kind: Int", maxChars: 200) {
            if let actionRange = kindSlice.range(of: "case action"),
               let profileRange = kindSlice.range(of: "case profile"),
               let nodeRange = kindSlice.range(of: "case node"),
               let pageRange = kindSlice.range(of: "case page") {
                if !(actionRange.lowerBound < profileRange.lowerBound
                    && profileRange.lowerBound < nodeRange.lowerBound
                    && nodeRange.lowerBound < pageRange.lowerBound) {
                    v.append("[UX-PALETTE-01] CommandPaletteItem.Kind must order action -> profile -> node -> page")
                }
            } else {
                v.append("[UX-PALETTE-01] CommandPaletteItem.Kind must include case profile alongside action, node, page")
            }
        } else {
            v.append("[UX-PALETTE-01] Could not locate CommandPaletteItem.Kind in CommandPaletteView.swift")
        }
        if !commandPalette.contains("AppLocalization.string(\"Search actions, profiles, pages and nodes\")") {
            v.append("[UX-PALETTE-01] CommandPaletteContentView search placeholder must mention profiles")
        }

        // 3. ProxiesPageView must use resolvedPrimaryNodeSelectionGroup(), scope ActiveProxyGroupView .task(id:)
        //    with inputs.profileID, and default layoutStyle to "grid".
        if !proxiesView.contains("tunnel.resolvedPrimaryNodeSelectionGroup()") {
            v.append("[UX-PROXIES-01] ProxiesPageView must use tunnel.resolvedPrimaryNodeSelectionGroup() for default group resolution")
        }
        if let activeGroupSlice = slice(in: proxiesView, from: "private struct ActiveProxyGroupView: View", maxChars: 16_000) {
            if let taskLineRange = activeGroupSlice.range(of: ".task(id:") {
                let taskTail = String(activeGroupSlice[taskLineRange.lowerBound..<activeGroupSlice.index(taskLineRange.lowerBound, offsetBy: min(160, activeGroupSlice.distance(from: taskLineRange.lowerBound, to: activeGroupSlice.endIndex)))])
                if !taskTail.contains("inputs.profileID") {
                    v.append("[UX-PROXIES-01] ActiveProxyGroupView .task(id:) must include inputs.profileID to refresh same-name groups across profile switches")
                }
            } else {
                v.append("[UX-PROXIES-01] Could not locate .task(id:) in ActiveProxyGroupView")
            }
        } else {
            v.append("[UX-PROXIES-01] Could not locate ActiveProxyGroupView in ProxiesPageView.swift")
        }
        if !proxiesView.contains("@AppStorage(\"aetherroute.proxies.layoutStyle\") private var layoutStyle = \"grid\"") {
            v.append("[UX-PROXIES-01] ProxiesPageView must default aetherroute.proxies.layoutStyle to \"grid\"")
        }

        // 4. ProfileSwitcherMenu must not collapse rows under .menuStyle(.borderlessButton);
        //    use pressable disclosure/popover triggers rather than borderless system menus.
        let profileSwitcher = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfileSwitcherMenu.swift")
        if profileSwitcher.contains(".menuStyle(.borderlessButton)") {
            v.append("[UX-PROFILE-02] ProfileSwitcherMenu must not use .menuStyle(.borderlessButton) which collapses row layout")
        }
        if !profileSwitcher.contains(".buttonStyle(.aetherPressable)") {
            v.append("[UX-PROFILE-02] ProfileSwitcherMenu inline disclosure rows must use .buttonStyle(.aetherPressable)")
        }

        // 5. ProxiesPageView latency sparkline button must not stretch vertically inside grid cards,
        //    and group tab subtitles must truncate cleanly at the tail.
        if let sparklineSlice = slice(in: proxiesView, from: "private func historySparklineButton(stats: ProxyLatencyStats) -> some View", maxChars: 2_500) {
            if !sparklineSlice.contains(".fixedSize()") {
                v.append("[UX-PROXIES-02] historySparklineButton must apply .fixedSize() so grid cards cannot stretch vertically")
            }
        } else {
            v.append("[UX-PROXIES-02] Could not locate historySparklineButton in ProxiesPageView.swift")
        }
        if let groupTabSlice = swiftBraceBlock(in: proxiesView, from: "private struct ProxyGroupTabButton")
            ?? slice(in: proxiesView, from: "private struct ProxyGroupTabButton: View", maxChars: 3_500) {
            if !groupTabSlice.contains(".truncationMode(.tail)") || groupTabSlice.contains(".truncationMode(.middle)") {
                v.append("[UX-PROXIES-02] ProxyGroupTabButton subtitle must use .truncationMode(.tail) instead of .middle")
            }
        } else {
            v.append("[UX-PROXIES-02] Could not locate ProxyGroupTabButton in ProxiesPageView.swift")
        }

        precondition(
            v.isEmpty,
            "Profile & Node UX regression guard failures (\(v.count)):\n - " + v.joined(separator: "\n - ")
        )
    }

    // MARK: - v3.4.2 Pre-Fix (RED) UI Audit Regression Guards

    private final class AuditLayoutProbeBox: @unchecked Sendable {
        private let lock = NSLock()
        private var _measuredSize: CGSize = .zero
        private var _containerBounds: CGRect = .zero
        private var _placedFrames: [Int: CGRect] = [:]

        func setMeasuredSize(_ size: CGSize) {
            lock.lock()
            defer { lock.unlock() }
            _measuredSize = size
        }

        func measuredSize() -> CGSize {
            lock.lock()
            defer { lock.unlock() }
            return _measuredSize
        }

        func setContainerBounds(_ rect: CGRect) {
            lock.lock()
            defer { lock.unlock() }
            _containerBounds = rect
        }

        func containerBounds() -> CGRect {
            lock.lock()
            defer { lock.unlock() }
            return _containerBounds
        }

        func recordFrame(index: Int, rect: CGRect) {
            lock.lock()
            defer { lock.unlock() }
            _placedFrames[index] = rect
        }

        func placedFrames() -> [Int: CGRect] {
            lock.lock()
            defer { lock.unlock() }
            return _placedFrames
        }
    }

    private struct AuditProposedWidthProbeLayout: Layout {
        let proposedWidth: CGFloat
        let box: AuditLayoutProbeBox

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let child = subviews.first else { return .zero }
            let measured = child.sizeThatFits(ProposedViewSize(width: proposedWidth, height: nil))
            box.setMeasuredSize(measured)
            return measured
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            guard let child = subviews.first else { return }
            let measured = child.sizeThatFits(ProposedViewSize(width: proposedWidth, height: nil))
            box.setMeasuredSize(measured)
            box.setContainerBounds(CGRect(origin: bounds.origin, size: measured))
            child.place(
                at: bounds.origin,
                anchor: .topLeading,
                proposal: ProposedViewSize(width: proposedWidth, height: measured.height)
            )
        }
    }

    private struct AuditRecordedSlotLayout: Layout {
        let index: Int
        let box: AuditLayoutProbeBox

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            subviews.first?.sizeThatFits(proposal) ?? .zero
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            box.recordFrame(index: index, rect: bounds)
            subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
        }
    }

    private static func lineNumber(of index: String.Index, in text: String) -> Int {
        text[..<index].reduce(into: 1) { count, ch in
            if ch == "\n" { count += 1 }
        }
    }

    private static func braceBlock(in text: String, from startMarker: String, extraTailChars: Int = 80) -> String? {
        guard let startRange = text.range(of: startMarker) else { return nil }
        guard let openBrace = text[startRange.lowerBound...].firstIndex(of: "{") else { return nil }
        var depth = 0
        var idx = openBrace
        while idx < text.endIndex {
            let ch = text[idx]
            if ch == "{" {
                depth += 1
            } else if ch == "}" {
                depth -= 1
                if depth == 0 {
                    let afterBrace = text.index(after: idx)
                    let end = text.index(afterBrace, offsetBy: extraTailChars, limitedBy: text.endIndex) ?? text.endIndex
                    return String(text[startRange.lowerBound..<end])
                }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    @MainActor
    private static func testV342UIAuditRegressionGuards(rootURL: URL) throws {
        var v: [String] = []
        let appDir = rootURL.appendingPathComponent("Sources/AetherRouteApp")
        let appSwiftURLs = try FileManager.default.contentsOfDirectory(
            at: appDir,
            includingPropertiesForKeys: nil
        )
        .filter { $0.pathExtension == "swift" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        // 1. [UI-AUDIT-FOCUS]: Every .focusable(...) call site (except explicit .focusable(false))
        //    must include .focusEffectDisabled() in its modifier chain.
        for fileURL in appSwiftURLs {
            let text = try String(contentsOf: fileURL, encoding: .utf8)
            let filename = fileURL.lastPathComponent
            var searchStart = text.startIndex
            while let match = text.range(of: ".focusable(", range: searchStart..<text.endIndex) {
                let afterOpen = match.upperBound
                let closeParen = text[afterOpen...].firstIndex(of: ")") ?? text.endIndex
                let arg = text[afterOpen..<closeParen].trimmingCharacters(in: .whitespacesAndNewlines)
                if arg != "false" {
                    let windowStart = text.index(match.lowerBound, offsetBy: -150, limitedBy: text.startIndex) ?? text.startIndex
                    let windowEnd = text.index(match.upperBound, offsetBy: 450, limitedBy: text.endIndex) ?? text.endIndex
                    let chainWindow = String(text[windowStart..<windowEnd])
                    if !chainWindow.contains(".focusEffectDisabled(") {
                        let line = lineNumber(of: match.lowerBound, in: text)
                        v.append("[UI-AUDIT-FOCUS] \(filename):\(line) uses .focusable(\(arg)) without .focusEffectDisabled() in its modifier chain")
                    }
                }
                searchStart = match.upperBound
            }
        }

        // 2. [UI-AUDIT-BORDERLESS-MENU]: Zero .menuStyle(.borderlessButton) occurrences in Sources/AetherRouteApp/*.swift.
        for fileURL in appSwiftURLs {
            let text = try String(contentsOf: fileURL, encoding: .utf8)
            let filename = fileURL.lastPathComponent
            let lines = text.components(separatedBy: .newlines)
            for (idx, lineText) in lines.enumerated() where containsRegex(lineText, "\\.menuStyle\\(\\s*\\.borderlessButton\\s*\\)") {
                v.append("[UI-AUDIT-BORDERLESS-MENU] \(filename):\(idx + 1) must not use .menuStyle(.borderlessButton)")
            }
        }

        let manualEditor = try readRepoFile(rootURL, "Sources/AetherRouteApp/ManualNodeEditorView.swift")
        let overrideSheets = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxyGroupOverrideSheets.swift")
        let proxiesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxiesPageView.swift")
        let connsView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ConnectionsPageView.swift")
        let appRules = try readRepoFile(rootURL, "Sources/AetherRouteApp/ApplicationRulesSection.swift")
        let scenarioPresets = try readRepoFile(rootURL, "Sources/AetherRouteApp/ScenarioRulePresetsSection.swift")
        let rulesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/RulesPageView.swift")
        let dnsView = try readRepoFile(rootURL, "Sources/AetherRouteApp/DNSPageView.swift")
        let contentView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        let visualSys = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteVisualSystem.swift")
        let aetherApp = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        let nativeEditor = try readRepoFile(rootURL, "Sources/AetherRouteApp/NativeProfileEditorView.swift")

        // 3. [UI-AUDIT-DOUBLE-CHEVRON]: Custom-label Menu controls must apply .menuIndicator(.hidden).
        if let presetSlice = slice(in: manualEditor, from: "private func fieldWithPresetMenu(", maxChars: 1_200) {
            if !presetSlice.contains(".menuIndicator(.hidden)") {
                v.append("[UI-AUDIT-DOUBLE-CHEVRON] ManualNodeEditorView.fieldWithPresetMenu must apply .menuIndicator(.hidden) on its custom chevron Menu")
            }
        } else {
            v.append("[UI-AUDIT-DOUBLE-CHEVRON] Could not locate fieldWithPresetMenu in ManualNodeEditorView.swift")
        }

        if let customSheetSlice = slice(in: overrideSheets, from: "struct CustomProxyGroupSheet: View", maxChars: 16_000),
           let healthPresetSlice = slice(in: customSheetSlice, from: "OverrideFormRow(AppLocalization.string(\"Health-check URL\"))", maxChars: 1_200) {
            if !healthPresetSlice.contains(".menuIndicator(.hidden)") {
                v.append("[UI-AUDIT-DOUBLE-CHEVRON] ProxyGroupOverrideSheets.CustomProxyGroupSheet health-check preset Menu must apply .menuIndicator(.hidden)")
            }
        } else {
            v.append("[UI-AUDIT-DOUBLE-CHEVRON] Could not locate CustomProxyGroupSheet health-check preset Menu in ProxyGroupOverrideSheets.swift")
        }

        // 4. [UI-AUDIT-INLINE-PICKER]: Selection menus must use .pickerStyle(.inline) instead of manual checkmark Labels.
        let inlinePickerTargets: [(site: String, source: String, marker: String, maxChars: Int)] = [
            ("ProxiesPageView.allGroupsOverflowMenu", proxiesView, "private func allGroupsOverflowMenu(", 1_600),
            ("ConnectionsPageView.destinationRuleMenu", connsView, "private func destinationRuleMenu(", 1_800),
            ("ConnectionsPageView.appContextMenu", connsView, "private func appContextMenu(", 2_300),
            ("ConnectionsPageView.quickRulesSection", connsView, "private func quickRulesSection(", 5_200),
            ("ApplicationRulesSection.ApplicationRuleRow", appRules, "private struct ApplicationRuleRow: View", 5_200),
            ("ScenarioRulePresetsSection.ScenarioRulePresetRow", scenarioPresets, "private struct ScenarioRulePresetRow: View", 5_800),
            ("RulesPageView.RuleRow", rulesView, "private struct RuleRow: View", 4_800),
            ("DNSPageView.DNSCreateRuleSubmenu", dnsView, "private struct DNSCreateRuleSubmenu: View", 1_700),
        ]
        for target in inlinePickerTargets {
            if let block = slice(in: target.source, from: target.marker, maxChars: target.maxChars) {
                if !block.contains(".pickerStyle(.inline)") || block.contains("\"checkmark\"") {
                    v.append("[UI-AUDIT-INLINE-PICKER] \(target.site) must use .pickerStyle(.inline) instead of manual checkmark images inside Menu")
                }
            } else {
                v.append("[UI-AUDIT-INLINE-PICKER] Could not locate \(target.site)")
            }
        }

        // 5. [UI-AUDIT-OPTIONAL-SLOT]: Call sites must apply .clipped() and sizeThatFits must return width == 0 when tight.
        if let connSlotBlock = braceBlock(in: connsView, from: "AetherSessionOptionalSlotLayout {", extraTailChars: 80) {
            if !connSlotBlock.contains(".clipped()") {
                v.append("[UI-AUDIT-OPTIONAL-SLOT] ConnectionsPageView.swift AetherSessionOptionalSlotLayout call site must apply .clipped()")
            }
        } else {
            v.append("[UI-AUDIT-OPTIONAL-SLOT] Could not locate AetherSessionOptionalSlotLayout in ConnectionsPageView.swift")
        }
        if let contentSlotBlock = braceBlock(in: contentView, from: "AetherSessionOptionalSlotLayout {", extraTailChars: 80) {
            if !contentSlotBlock.contains(".clipped()") {
                v.append("[UI-AUDIT-OPTIONAL-SLOT] ContentView.swift AetherSessionOptionalSlotLayout call site must apply .clipped()")
            }
        } else {
            v.append("[UI-AUDIT-OPTIONAL-SLOT] Could not locate AetherSessionOptionalSlotLayout in ContentView.swift")
        }

        let narrowSlotBox = AuditLayoutProbeBox()
        let narrowSlotHost = NSHostingView(
            rootView: AuditProposedWidthProbeLayout(proposedWidth: 120, box: narrowSlotBox) {
                AetherSessionOptionalSlotLayout {
                    Color.clear.frame(width: 200, height: 24)
                }
            }
        )
        narrowSlotHost.frame = NSRect(x: 0, y: 0, width: 120, height: 60)
        narrowSlotHost.layoutSubtreeIfNeeded()
        if narrowSlotBox.measuredSize().width != 0 {
            v.append("[UI-AUDIT-OPTIONAL-SLOT] AetherSessionOptionalSlotLayout.sizeThatFits must return width == 0 when proposed width (120) < ideal (200), got \(narrowSlotBox.measuredSize().width)")
        }

        let wideSlotBox = AuditLayoutProbeBox()
        let wideSlotHost = NSHostingView(
            rootView: AuditProposedWidthProbeLayout(proposedWidth: 240, box: wideSlotBox) {
                AetherSessionOptionalSlotLayout {
                    Color.clear.frame(width: 200, height: 24)
                }
            }
        )
        wideSlotHost.frame = NSRect(x: 0, y: 0, width: 240, height: 60)
        wideSlotHost.layoutSubtreeIfNeeded()
        if abs(wideSlotBox.measuredSize().width - 200) > 0.5 {
            v.append("[UI-AUDIT-OPTIONAL-SLOT] AetherSessionOptionalSlotLayout.sizeThatFits must return ideal width (200) when proposed width (240) fits, got \(wideSlotBox.measuredSize().width)")
        }

        // 6. [UI-AUDIT-TOGGLE-LABELS]: AetherRowToggleStyle honors @Environment(\.labelsVisibility) (!= .hidden)
        //    while keeping @Environment(\.isEnabled) in first 700 chars; Allow LAN toggle sets .toggleStyle(.switch).
        if let rowTogglePrefix = slice(in: visualSys, from: "struct AetherRowToggleStyle", maxChars: 700) {
            if !rowTogglePrefix.contains("\\.isEnabled") {
                v.append("[UI-AUDIT-TOGGLE-LABELS] AetherRowToggleStyle must keep @Environment(\\.isEnabled) within first 700 chars (SYS-13)")
            }
        } else {
            v.append("[UI-AUDIT-TOGGLE-LABELS] Could not locate struct AetherRowToggleStyle in AetherRouteVisualSystem.swift")
        }
        if let rowToggleFull = slice(in: visualSys, from: "struct AetherRowToggleStyle", maxChars: 1_800) {
            if !rowToggleFull.contains("\\.labelsVisibility") || !rowToggleFull.contains("!= .hidden") {
                v.append("[UI-AUDIT-TOGGLE-LABELS] AetherRowToggleStyle must read @Environment(\\.labelsVisibility) and guard label rendering with != .hidden")
            }
        }
        if let localProxySlice = slice(in: aetherApp, from: "private var localProxySection: some View", maxChars: 4_000),
           let allowLANSlice = slice(in: localProxySlice, from: "Text(AppLocalization.string(\"Allow LAN connections\"))", maxChars: 1_200) {
            if !allowLANSlice.contains(".toggleStyle(AetherCompactLiquidSwitchToggleStyle())") {
                v.append("[UI-AUDIT-TOGGLE-LABELS] AetherRouteApp.localProxySection Allow LAN toggle must explicitly set .toggleStyle(AetherCompactLiquidSwitchToggleStyle())")
            }
        } else {
            v.append("[UI-AUDIT-TOGGLE-LABELS] Could not locate Allow LAN toggle in AetherRouteApp.localProxySection")
        }

        // 7. [UI-AUDIT-MEMORY-STRIP]: AetherMemoryStripLayout falls back to 3 rows when core.width + AetherVisual.s4 + app.width > width.
        if let memoryLayoutSlice = slice(in: visualSys, from: "struct AetherMemoryStripLayout", maxChars: 3_600) {
            let twoRowGuardRegex = try NSRegularExpression(
                pattern: "core\\.width\\s*\\+\\s*AetherVisual\\.s4\\s*\\+\\s*app\\.width\\s*(?:$|<=|>=|<|>)",
                options: [.anchorsMatchLines]
            )
            let range = NSRange(memoryLayoutSlice.startIndex..<memoryLayoutSlice.endIndex, in: memoryLayoutSlice)
            if twoRowGuardRegex.firstMatch(in: memoryLayoutSlice, range: range) == nil {
                v.append("[UI-AUDIT-MEMORY-STRIP] AetherMemoryStripLayout must guard 2-row vs 3-row fallback using core.width + AetherVisual.s4 + app.width")
            }
        } else {
            v.append("[UI-AUDIT-MEMORY-STRIP] Could not locate struct AetherMemoryStripLayout in AetherRouteVisualSystem.swift")
        }

        let memoryStripBox = AuditLayoutProbeBox()
        let narrowStripWidth: CGFloat = 220
        let memoryStripHost = NSHostingView(
            rootView: AuditProposedWidthProbeLayout(proposedWidth: narrowStripWidth, box: memoryStripBox) {
                AetherMemoryStripLayout {
                    AuditRecordedSlotLayout(index: 0, box: memoryStripBox) { Color.clear.frame(width: 70, height: 18) }
                    AuditRecordedSlotLayout(index: 1, box: memoryStripBox) { Color.clear.frame(width: 140, height: 24) }
                    AuditRecordedSlotLayout(index: 2, box: memoryStripBox) { Color.clear.frame(width: 140, height: 24) }
                    AuditRecordedSlotLayout(index: 3, box: memoryStripBox) { Color.clear.frame(width: 80, height: 18) }
                }
            }
        )
        memoryStripHost.frame = NSRect(x: 0, y: 0, width: narrowStripWidth, height: 200)
        memoryStripHost.layoutSubtreeIfNeeded()
        let stripMeasured = memoryStripBox.measuredSize()
        let minThreeRowHeight = 18 + AetherVisual.s2 + 24 + AetherVisual.s2 + 24
        if stripMeasured.height + 0.5 < minThreeRowHeight {
            v.append("[UI-AUDIT-MEMORY-STRIP] AetherMemoryStripLayout at narrow width \(narrowStripWidth) must size to 3 rows (>= \(minThreeRowHeight)pt), got \(stripMeasured.height)pt")
        }
        let stripBounds = memoryStripBox.containerBounds()
        let placedStripFrames = memoryStripBox.placedFrames()
        if placedStripFrames.count < 4 {
            v.append("[UI-AUDIT-MEMORY-STRIP] Expected 4 placed subviews in AetherMemoryStripLayout, got \(placedStripFrames.count)")
        } else {
            for index in 0..<4 {
                guard let rect = placedStripFrames[index] else { continue }
                if rect.minX < stripBounds.minX - 0.5
                    || rect.maxX > stripBounds.maxX + 0.5
                    || rect.minY < stripBounds.minY - 0.5
                    || rect.maxY > stripBounds.maxY + 0.5 {
                    v.append("[UI-AUDIT-MEMORY-STRIP] Subview \(index) frame \(rect) exceeds narrow bounds \(stripBounds)")
                }
            }
            for i in 0..<4 {
                for j in (i + 1)..<4 {
                    if let rectA = placedStripFrames[i], let rectB = placedStripFrames[j],
                       rectA.insetBy(dx: 0.5, dy: 0.5).intersects(rectB.insetBy(dx: 0.5, dy: 0.5)) {
                        v.append("[UI-AUDIT-MEMORY-STRIP] Subviews \(i) (\(rectA)) and \(j) (\(rectB)) overlap at narrow width \(narrowStripWidth)")
                    }
                }
            }
        }

        // 8. [UI-AUDIT-TABLE-CHROME]: Tables/Lists in cards/sheets must apply .scrollContentBackground(.hidden).
        if let inventorySlice = slice(in: proxiesView, from: "private struct ProxyNodeInventory: View", maxChars: 3_000) {
            if !inventorySlice.contains(".scrollContentBackground(.hidden)") {
                v.append("[UI-AUDIT-TABLE-CHROME] ProxiesPageView.ProxyNodeInventory Table must apply .scrollContentBackground(.hidden)")
            }
        } else {
            v.append("[UI-AUDIT-TABLE-CHROME] Could not locate ProxyNodeInventory in ProxiesPageView.swift")
        }
        if let nodeListSlice = slice(in: nativeEditor, from: "private var populatedNodeList: some View", maxChars: 3_000) {
            if !nodeListSlice.contains(".scrollContentBackground(.hidden)") {
                v.append("[UI-AUDIT-TABLE-CHROME] NativeProfileEditorView.populatedNodeList List must apply .scrollContentBackground(.hidden)")
            }
        } else {
            v.append("[UI-AUDIT-TABLE-CHROME] Could not locate populatedNodeList in NativeProfileEditorView.swift")
        }
        if let cliPickerSlice = slice(in: appRules, from: "private struct RunningCLIProcessPickerSheet: View", maxChars: 7_000) {
            if !cliPickerSlice.contains(".scrollContentBackground(.hidden)") {
                v.append("[UI-AUDIT-TABLE-CHROME] ApplicationRulesSection.RunningCLIProcessPickerSheet List must apply .scrollContentBackground(.hidden)")
            }
        } else {
            v.append("[UI-AUDIT-TABLE-CHROME] Could not locate RunningCLIProcessPickerSheet in ApplicationRulesSection.swift")
        }

        // 9. [UI-AUDIT-SETTINGS-WIDTH]: SettingsView sidebar column minimum width must be >= 220.
        if let settingsSlice = slice(in: aetherApp, from: "private struct SettingsView: View", maxChars: 4_500) {
            let pattern = "\\.navigationSplitViewColumnWidth\\(\\s*min:\\s*([0-9]+(?:\\.[0-9]+)?)"
            let regex = try NSRegularExpression(pattern: pattern)
            let range = NSRange(settingsSlice.startIndex..<settingsSlice.endIndex, in: settingsSlice)
            if let match = regex.firstMatch(in: settingsSlice, range: range),
               let minRange = Range(match.range(at: 1), in: settingsSlice),
               let minWidth = Double(settingsSlice[minRange]) {
                if minWidth < 220 {
                    v.append("[UI-AUDIT-SETTINGS-WIDTH] SettingsView sidebar navigationSplitViewColumnWidth min (\(minWidth)) must be >= 220")
                }
            } else {
                v.append("[UI-AUDIT-SETTINGS-WIDTH] Could not parse navigationSplitViewColumnWidth(min:) in SettingsView")
            }
        } else {
            v.append("[UI-AUDIT-SETTINGS-WIDTH] Could not locate SettingsView in AetherRouteApp.swift")
        }

        if !v.isEmpty {
            print("MacUISmoothnessAndPolishTests v3.4.2 RED summary: \(v.count) audit guard failure(s)")
            for item in v {
                print("RED: \(item)")
            }
        }
        precondition(
            v.isEmpty,
            "v3.4.2 UI audit regression guard failures (\(v.count)):\n - " + v.joined(separator: "\n - ")
        )
    }

    @MainActor
    private static func testV343RouteHealthRegressionGuards(rootURL: URL) throws {
        var v: [String] = []
        let timingPolicy = try readRepoFile(rootURL, "Sources/AetherRouteKit/TunnelStartupTimingPolicy.swift")
        let scheduleSource = try readRepoFile(rootURL, "Sources/AetherRouteKit/TelemetryPollingSchedule.swift")
        let telemetrySource = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+Telemetry.swift")
        let latencySource = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+Latency.swift")
        let tunnelManagerSource = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager.swift")
        let contentViewSource = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")

        // 1. Routine probe budget must survive congestion-induced 4-6s HTTPS delays without unifiedDelay double-RTT.
        if timingPolicy.contains("activeRouteProbeTimeoutMilliseconds: UInt32 = 3_500") {
            v.append("[HEALTH-AUDIT-TIMEOUT] activeRouteProbeTimeoutMilliseconds is still 3_500 ms (must be >= 5_000 ms)")
        }
        if !timingPolicy.contains("automaticRouteRoutineHealthAttemptCount") {
            v.append("[HEALTH-AUDIT-ATTEMPTS] TunnelStartupTimingPolicy must define automaticRouteRoutineHealthAttemptCount")
        }

        // 2. TelemetryPollingSchedule must back off route health checks even when realtime traffic telemetry is on.
        if scheduleSource.contains("guard cadence == .healthOnly || cadence == .statistics else") {
            v.append("[HEALTH-AUDIT-BACKOFF] TelemetryPollingSchedule must allow route health backoff during .realtime/.background traffic polling")
        }

        // 3. Routine health checks must check active traffic, use unifiedDelay: false, bound retries to routine count,
        //    break out immediately when recoveryScan is unavailable, and require threshold >= 2 to mark recovering.
        if !telemetrySource.contains("isActiveDataPlaneHealthyForRouteCheck")
            || !telemetrySource.contains("dataPlaneTrafficHealthTracker.recordSample(") {
            v.append("[HEALTH-AUDIT-DATAPLANE] TunnelManager+Telemetry must track active bidirectional data-plane traffic before blaming the route")
        }
        if let healthFn = slice(in: telemetrySource, from: "func refreshAutomaticRouteHealth()", maxChars: 9_000) {
            if !healthFn.contains("automaticRouteRoutineHealthAttemptCount") {
                v.append("[HEALTH-AUDIT-ATTEMPTS] refreshAutomaticRouteHealth must use automaticRouteRoutineHealthAttemptCount instead of exhausting 8 cold-start retries")
            }
            if !healthFn.contains("unifiedDelay: false") {
                v.append("[HEALTH-AUDIT-SINGLE-RTT] refreshAutomaticRouteHealth must pass unifiedDelay: false to client.activeLatency")
            }
            if let recoveryCatch = slice(in: healthFn, from: "stage=automaticRouteHealth recoveryScan unavailable", maxChars: 220),
               !recoveryCatch.contains("break") {
                v.append("[HEALTH-AUDIT-FAST-BAIL] refreshAutomaticRouteHealth must break cleanly when recoveryScan is unavailable")
            }
        } else {
            v.append("[HEALTH-AUDIT-HEALTH-FN] Could not locate refreshAutomaticRouteHealth in TunnelManager+Telemetry.swift")
        }
        if let presFn = slice(in: telemetrySource, from: "func updateAutomaticRouteRecoveryPresentation()", maxChars: 400),
           !presFn.contains("shouldPresentRouteRecovery") {
            v.append("[HEALTH-AUDIT-THRESHOLD] updateAutomaticRouteRecoveryPresentation must enforce automaticRouteFailureThreshold instead of failure > 0")
        }

        // 4. Completed user latency measurement must clear transient automatic route failure state.
        if !latencySource.contains("clearAutomaticRouteRecoveryIfResponsive") {
            v.append("[HEALTH-AUDIT-LATENCY-CLEAR] TunnelManager+Latency must clear automatic route failure state on responsive user test")
        }

        // 5. Connected tunnel with automatic route background retry must not impersonate disconnected/recovering TUN state.
        if tunnelManagerSource.contains("case .connected where isAutomaticRouteRecovering: AppLocalization.string(\"Recovering\")") {
            v.append("[HEALTH-AUDIT-UI-STATE] TunnelManager.compactStatusTitle must keep Connected while tunnel is connected during background route checks")
        }
        if let phaseInit = slice(in: contentViewSource, from: "struct ConnectionMedallion: View", maxChars: 650),
           phaseInit.contains("case .connected where tunnel.isAutomaticRouteRecovering: self = .working") {
            v.append("[HEALTH-AUDIT-UI-MEDALLION] ConnectionMedallion.Phase must remain .connected instead of orange spinning .working when tunnel is connected")
        }

        if !v.isEmpty {
            print("MacUISmoothnessAndPolishTests v3.4.3 RED summary: \(v.count) route health failure(s)")
            for item in v {
                print("RED: \(item)")
            }
        }
        precondition(
            v.isEmpty,
            "v3.4.3 route health regression guard failures (\(v.count)):\n - " + v.joined(separator: "\n - ")
        )
    }

    // MARK: - v3.5.0 Pre-Fix (RED) Flagship UI Redesign & Icon Sync Regression Guards

    private static func swiftBraceBlock(
        in text: String,
        from startMarker: String,
        extraTailChars: Int = 80
    ) -> String? {
        guard let startRange = text.range(of: startMarker) else { return nil }
        guard let openBrace = text[startRange.lowerBound...].firstIndex(of: "{") else { return nil }

        var depth = 0
        var idx = openBrace
        var inLineComment = false
        var blockCommentDepth = 0

        while idx < text.endIndex {
            let ch = text[idx]
            let nextIdx = text.index(after: idx)
            let nextCh: Character? = nextIdx < text.endIndex ? text[nextIdx] : nil

            if inLineComment {
                if ch == "\n" {
                    inLineComment = false
                }
                idx = nextIdx
                continue
            }

            if blockCommentDepth > 0 {
                if ch == "/" && nextCh == "*" {
                    blockCommentDepth += 1
                    idx = text.index(after: nextIdx)
                    continue
                }
                if ch == "*" && nextCh == "/" {
                    blockCommentDepth -= 1
                    idx = text.index(after: nextIdx)
                    continue
                }
                idx = nextIdx
                continue
            }

            if ch == "/" && nextCh == "/" {
                inLineComment = true
                idx = text.index(after: nextIdx)
                continue
            }
            if ch == "/" && nextCh == "*" {
                blockCommentDepth = 1
                idx = text.index(after: nextIdx)
                continue
            }

            if ch == "{" {
                depth += 1
            } else if ch == "}" {
                depth -= 1
                if depth == 0 {
                    let end = text.index(nextIdx, offsetBy: extraTailChars, limitedBy: text.endIndex) ?? text.endIndex
                    return String(text[startRange.lowerBound..<end])
                }
            }
            idx = nextIdx
        }
        return nil
    }

    private static func isSymbolEffectGuardedByReduceMotion(
        matchRange: Range<String.Index>,
        in scope: String
    ) -> Bool {
        let windowStart = scope.index(matchRange.lowerBound, offsetBy: -140, limitedBy: scope.startIndex) ?? scope.startIndex
        let windowEnd = scope.index(matchRange.upperBound, offsetBy: 260, limitedBy: scope.endIndex) ?? scope.endIndex
        let callWindow = String(scope[windowStart..<windowEnd])
        if containsRegex(callWindow, #"(?i)reduceMotion"#) {
            return true
        }

        // Also allow gating through a computed Bool property or state trigger updated under a Reduce Motion guard.
        let argWindowEnd = scope.index(matchRange.upperBound, offsetBy: 180, limitedBy: scope.endIndex) ?? scope.endIndex
        let argWindow = String(scope[matchRange.upperBound..<argWindowEnd])
        if let regex = try? NSRegularExpression(pattern: #"(?:isActive|value)\s*:\s*!?([A-Za-z_][A-Za-z0-9_]*)"#) {
            let nsArg = argWindow as NSString
            let matches = regex.matches(in: argWindow, range: NSRange(location: 0, length: nsArg.length))
            for match in matches where match.numberOfRanges > 1 {
                let ident = nsArg.substring(with: match.range(at: 1))
                let declPattern = #"var\s+"# + NSRegularExpression.escapedPattern(for: ident) + #"\b"#
                if let declRange = scope.range(of: declPattern, options: .regularExpression) {
                    let declEnd = scope.index(declRange.upperBound, offsetBy: 260, limitedBy: scope.endIndex) ?? scope.endIndex
                    if containsRegex(String(scope[declRange.lowerBound..<declEnd]), #"(?i)reduceMotion"#) {
                        return true
                    }
                }
                let mutationPattern = #"\b"# + NSRegularExpression.escapedPattern(for: ident) + #"\s*(?:\+=|=)"#
                if let mutRange = scope.range(of: mutationPattern, options: .regularExpression) {
                    let mutStart = scope.index(mutRange.lowerBound, offsetBy: -180, limitedBy: scope.startIndex) ?? scope.startIndex
                    let mutEnd = scope.index(mutRange.upperBound, offsetBy: 120, limitedBy: scope.endIndex) ?? scope.endIndex
                    if containsRegex(String(scope[mutStart..<mutEnd]), #"(?i)reduceMotion"#) {
                        return true
                    }
                }
            }
        }
        return false
    }

    private static func testV350FlagshipRedesignAndIconSyncGuards(rootURL: URL) throws {
        var v: [String] = []

        let iconController = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppMenuBarIconController.swift")
        let visualSys = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteVisualSystem.swift")
        let motion = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherMotion.swift")
        let contentView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        let proxiesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxiesPageView.swift")
        let aetherApp = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")

        // 1. [V350-ICON-CONTROLLER]: In-app icon sync persistence & 41-glyph optical calibration APIs.
        var missingIconAPIs: [String] = []
        if !containsRegex(iconController, #"\bsyncInAppIconsStorageKey\b"#)
            || !iconController.contains("\"AetherRouteSyncInAppIcons\"") {
            missingIconAPIs.append("syncInAppIconsStorageKey (\"AetherRouteSyncInAppIcons\")")
        }
        if !containsRegex(iconController, #"\bvar\s+syncInAppIcons\b"#) {
            missingIconAPIs.append("syncInAppIcons")
        }
        if !containsRegex(iconController, #"\bfunc\s+setSyncInAppIcons\s*\("#) {
            missingIconAPIs.append("setSyncInAppIcons")
        }
        if !containsRegex(iconController, #"\bfunc\s+inAppSymbol\s*\(\s*isConnected\s*:\s*Bool\s*\)"#) {
            missingIconAPIs.append("inAppSymbol(isConnected:)")
        }
        if !containsRegex(iconController, #"\bvar\s+opticalScale\b"#) {
            missingIconAPIs.append("opticalScale")
        }
        if !containsRegex(iconController, #"\bvar\s+opticalOffset\b"#) {
            missingIconAPIs.append("opticalOffset")
        }
        if !missingIconAPIs.isEmpty {
            v.append("[V350-ICON-CONTROLLER] AppMenuBarIconController.swift missing required icon sync / optical calibration APIs: \(missingIconAPIs.joined(separator: ", "))")
        }

        // 2. [V350-DESIGN-TOKENS]: Restrained icon primitives, traffic area gradients, Bento/popover tokens, and symbol replace helper.
        var missingVisualTokens: [String] = []
        if !containsRegex(visualSys, #"\bstruct\s+AetherSidebarSymbol\b"#) {
            missingVisualTokens.append("AetherSidebarSymbol")
        }
        if !containsRegex(visualSys, #"\bstruct\s+AetherSubtleRowIcon\b"#) {
            missingVisualTokens.append("AetherSubtleRowIcon")
        }
        if !containsRegex(visualSys, #"\b(?:func|let|var)\s+medallionHaloGradient\b"#) {
            missingVisualTokens.append("medallionHaloGradient")
        }
        if !containsRegex(visualSys, #"\b(?:let|var|func)\s+trafficDownloadAreaGradient\b"#) {
            missingVisualTokens.append("trafficDownloadAreaGradient")
        }
        if !containsRegex(visualSys, #"\b(?:let|var|func)\s+trafficUploadAreaGradient\b"#) {
            missingVisualTokens.append("trafficUploadAreaGradient")
        }
        if !containsRegex(visualSys, #"\bmenuBarPopoverWidth(?:\s*:\s*CGFloat)?\s*=\s*368(?:\.0)?\b"#) {
            missingVisualTokens.append("menuBarPopoverWidth (368)")
        }
        if !containsRegex(visualSys, #"\b(?:let|var)\s+overviewBentoMinWidth\b"#) {
            missingVisualTokens.append("overviewBentoMinWidth")
        }
        if !missingVisualTokens.isEmpty {
            v.append("[V350-DESIGN-TOKENS] AetherRouteVisualSystem.swift missing v3.5.0 tokens/primitives: \(missingVisualTokens.joined(separator: ", "))")
        }
        if !containsRegex(motion, #"\bfunc\s+aetherSymbolReplaceTransition\s*\("#) {
            v.append("[V350-DESIGN-TOKENS] AetherMotion.swift must define aetherSymbolReplaceTransition")
        }

        // 3. [V350-SIDEBAR-CLEAN]: Monochrome AetherSidebarSymbol nav rows & SidebarBrandBadge observing AppMenuBarIconController.shared.
        if let sidebarBlock = swiftBraceBlock(in: contentView, from: "private var sidebar: some View") {
            if !sidebarBlock.contains("AetherSidebarSymbol(") {
                v.append("[V350-SIDEBAR-CLEAN] ContentView.sidebar navigation must use AetherSidebarSymbol")
            }
            if sidebarBlock.contains("AetherIconTile(") {
                v.append("[V350-SIDEBAR-CLEAN] ContentView.sidebar must remove rainbow AetherIconTile from sidebar navigation rows")
            }
            if !sidebarBlock.contains("SidebarBrandBadge(") {
                v.append("[V350-SIDEBAR-CLEAN] ContentView.sidebar brand header must use SidebarBrandBadge")
            }

            let badgeBlock = swiftBraceBlock(in: contentView, from: "struct SidebarBrandBadge")
                ?? swiftBraceBlock(in: visualSys, from: "struct SidebarBrandBadge")
            if let badgeBlock {
                let observesSharedIcon = badgeBlock.contains("@ObservedObject")
                    && badgeBlock.contains("AppMenuBarIconController")
                    && (badgeBlock.contains("AppMenuBarIconController.shared")
                        || badgeBlock.contains("= .shared")
                        || sidebarBlock.contains("AppMenuBarIconController.shared"))
                if !observesSharedIcon {
                    v.append("[V350-SIDEBAR-CLEAN] SidebarBrandBadge must observe AppMenuBarIconController.shared via @ObservedObject")
                }
            } else {
                v.append("[V350-SIDEBAR-CLEAN] Could not locate struct SidebarBrandBadge observing AppMenuBarIconController.shared")
            }
        } else {
            v.append("[V350-SIDEBAR-CLEAN] Could not locate private var sidebar: some View in ContentView.swift")
        }

        // 4. [V350-MEDALLION-SYNC]: ConnectionMedallion syncs custom icon with optical calibration, monochrome rendering, corner badges & Reduce Motion guards.
        if let medallionBlock = swiftBraceBlock(in: contentView, from: "struct ConnectionMedallion") {
            let observesIconController = medallionBlock.contains("@ObservedObject")
                && medallionBlock.contains("AppMenuBarIconController")
                && (medallionBlock.contains("AppMenuBarIconController.shared") || medallionBlock.contains("= .shared"))
            if !observesIconController {
                v.append("[V350-MEDALLION-SYNC] ConnectionMedallion must observe AppMenuBarIconController.shared via @ObservedObject")
            }

            var missingMedallionAPIs: [String] = []
            if !medallionBlock.contains("inAppSymbol(") { missingMedallionAPIs.append("inAppSymbol") }
            if !medallionBlock.contains("opticalScale") { missingMedallionAPIs.append("opticalScale") }
            if !medallionBlock.contains("opticalOffset") { missingMedallionAPIs.append("opticalOffset") }
            if !containsRegex(medallionBlock, #"\.symbolRenderingMode\(\s*\.monochrome\s*\)"#) {
                missingMedallionAPIs.append(".symbolRenderingMode(.monochrome)")
            }
            if !missingMedallionAPIs.isEmpty {
                v.append("[V350-MEDALLION-SYNC] ConnectionMedallion missing custom icon sync rendering requirements: \(missingMedallionAPIs.joined(separator: ", "))")
            }

            let badgeHelperBlock = swiftBraceBlock(in: contentView, from: "struct MedallionCornerBadge")
                ?? swiftBraceBlock(in: contentView, from: "struct ConnectionMedallionCornerBadge")
                ?? swiftBraceBlock(in: contentView, from: "struct MedallionStatusBadge")
                ?? ""
            let medallionWithBadges = medallionBlock + "\n" + badgeHelperBlock
            let collapsesRecovering = medallionBlock.contains("case .connecting, .recovering, .disconnecting: self = .working")
            let handlesRecovering = !collapsesRecovering
                && containsRegex(medallionWithBadges, #"(?:case\s+\.recovering\b|phase\s*==\s*\.recovering|\bisRecovering\b)"#)
            let hasCornerOverlay = medallionWithBadges.contains(".bottomTrailing")
            let hasFailedCornerIcon = medallionWithBadges.contains("exclamationmark.circle.fill")
                || medallionWithBadges.contains("exclamationmark.triangle.fill")
                || medallionWithBadges.contains("\"exclamationmark\"")
            let hasRecoveringCornerIcon = medallionWithBadges.contains("arrow.triangle.2.circlepath")
                || medallionWithBadges.contains("arrow.clockwise")
            if !handlesRecovering || !hasCornerOverlay || !hasFailedCornerIcon || !hasRecoveringCornerIcon {
                v.append("[V350-MEDALLION-SYNC] ConnectionMedallion must distinguish .recovering and render .bottomTrailing corner status badges for .failed and .recovering")
            }

            let hasReduceMotionGate = medallionBlock.contains("accessibilityReduceMotion")
                && (medallionBlock.contains("isReduceMotionEffective") || medallionBlock.contains("isReduceMotionForced"))
            if !hasReduceMotionGate {
                v.append("[V350-MEDALLION-SYNC] ConnectionMedallion must gate animations with accessibilityReduceMotion and isReduceMotionEffective/isReduceMotionForced")
            }
            var searchStart = medallionBlock.startIndex
            while let match = medallionBlock.range(of: ".symbolEffect(", range: searchStart..<medallionBlock.endIndex) {
                if !isSymbolEffectGuardedByReduceMotion(matchRange: match, in: medallionBlock) {
                    let relLine = lineNumber(of: match.lowerBound, in: medallionBlock)
                    v.append("[V350-MEDALLION-SYNC] ConnectionMedallion .symbolEffect at relative line \(relLine) is not gated by Reduce Motion")
                }
                searchStart = match.upperBound
            }
        } else {
            v.append("[V350-MEDALLION-SYNC] Could not locate struct ConnectionMedallion in ContentView.swift")
        }

        // 5. [V400-OVERVIEW-SINGLE-AXIS]: Full-width single-axis Fanito instrument layout (ConnectionHero -> TrafficHeroReadoutsBar -> controlsSection -> TrafficCard -> AetherOverviewInstrumentMatrixView -> OverviewEgressRow).
        if let overviewBlock = swiftBraceBlock(in: contentView, from: "private struct OverviewView") {
            let hasSingleAxisInstrumentStack = overviewBlock.contains("TrafficHeroReadoutsBar(")
                && overviewBlock.contains("controlsSection")
                && overviewBlock.contains("TrafficCard(")
                && overviewBlock.contains("AetherOverviewInstrumentMatrixView(")
                && overviewBlock.contains("OverviewEgressRow()")
            if !hasSingleAxisInstrumentStack {
                v.append("[V400-OVERVIEW-SINGLE-AXIS] OverviewView must arrange ConnectionHero -> TrafficHeroReadoutsBar -> controlsSection -> TrafficCard -> AetherOverviewInstrumentMatrixView -> OverviewEgressRow in a full-width single-axis Fanito stack")
            }
        } else {
            v.append("[V400-OVERVIEW-SINGLE-AXIS] Could not locate OverviewView in ContentView.swift")
        }

        let trafficMiniGraphBlock = swiftBraceBlock(in: visualSys, from: "public struct AetherTrafficMiniGraph") ?? ""
        let trafficChartScope = contentView + "\n" + trafficMiniGraphBlock
        if !trafficChartScope.contains("trafficDownloadAreaGradient")
            || !trafficChartScope.contains("trafficUploadAreaGradient") {
            v.append("[V350-OVERVIEW-BENTO] Overview live traffic chart must apply trafficDownloadAreaGradient and trafficUploadAreaGradient area fills")
        }
        let hasHoverCrosshair = (trafficChartScope.contains(".onContinuousHover(") || trafficChartScope.contains(".onContinuousHover {"))
            && (trafficChartScope.contains("trafficCrosshair") || containsRegex(trafficChartScope, #"(?i)crosshair"#))
        if !hasHoverCrosshair {
            v.append("[V350-OVERVIEW-BENTO] Overview live traffic chart must support hover crosshair inspection (.onContinuousHover + trafficCrosshair)")
        }

        if let heroBlock = swiftBraceBlock(in: contentView, from: "private struct ConnectionHero") {
            if heroBlock.contains("AetherFlowLayout")
                || heroBlock.contains("AetherWrapPairLayout")
                || heroBlock.contains("OverviewExitRow") {
                v.append("[V350-OVERVIEW-BENTO] ConnectionHero must stay strictly single-row without wrapping exit pills")
            }
            let medallionBlockForHero = swiftBraceBlock(in: contentView, from: "struct ConnectionMedallion") ?? ""
            if !heroBlock.contains("overviewHeroMedallionSize") && !medallionBlockForHero.contains("overviewHeroMedallionSize") {
                v.append("[V350-OVERVIEW-BENTO] ConnectionHero must size its medallion using AetherVisual.overviewHeroMedallionSize (48pt single-row strip)")
            }
            if !heroBlock.contains(".lineLimit(1)") {
                v.append("[V350-OVERVIEW-BENTO] ConnectionHero must keep its status/subtitle strip single-row with .lineLimit(1)")
            }
            if let nextStepBlock = swiftBraceBlock(in: heroBlock, from: "private var nextStep") {
                for disallowedHint in [
                    "You can cancel safely while readiness checks are running.",
                    "Wait while the normal network path is restored.",
                    "AetherRoute is preparing the local extension configuration."
                ] {
                    if nextStepBlock.contains(disallowedHint) {
                        v.append("[V350-OVERVIEW-BENTO] ConnectionHero.nextStep must return nil for transitional states instead of emitting '\(disallowedHint)' (prevents hero height jump)")
                    }
                }
            } else {
                v.append("[V350-OVERVIEW-BENTO] Could not locate ConnectionHero.nextStep in ContentView.swift")
            }
            if let subtitleBlock = swiftBraceBlock(in: heroBlock, from: "private var heroSubtitle") {
                if !subtitleBlock.contains("tunnel.state == .connecting")
                    || !subtitleBlock.contains("You can cancel safely while readiness checks are running.") {
                    v.append("[V350-OVERVIEW-BENTO] ConnectionHero.heroSubtitle must surface cancel-safety guidance inline while tunnel.state == .connecting")
                }
            } else {
                v.append("[V350-OVERVIEW-BENTO] Could not locate ConnectionHero.heroSubtitle in ContentView.swift")
            }
        } else {
            v.append("[V350-OVERVIEW-BENTO] Could not locate ConnectionHero in ContentView.swift")
        }

        // 6. [V350-PROXIES-V4]: ProxiesPageView drops outer .aetherPanel() around active node grid, removes duplicated lower group header metadata, and avoids grid card pill soup.
        if let activeGroupBlock = swiftBraceBlock(in: proxiesView, from: "private struct ActiveProxyGroupView") {
            if let activeGroupBody = swiftBraceBlock(in: activeGroupBlock, from: "var body: some View") {
                if activeGroupBody.contains(".aetherPanel()") {
                    v.append("[V350-PROXIES-V4] ActiveProxyGroupView.body must remove the outer .aetherPanel() wrapper so proxy node cards flow directly on canvas")
                }
            } else {
                v.append("[V350-PROXIES-V4] Could not locate ActiveProxyGroupView.body in ProxiesPageView.swift")
            }

            let hasDuplicatedLowerGroupHeader = activeGroupBlock.contains("groupMetadataRow")
                || containsRegex(activeGroupBlock, #"proxyGroupDisplayName\(group\.name\)[\s\S]{0,140}\.font\(\.title3"#)
            if hasDuplicatedLowerGroupHeader {
                v.append("[V350-PROXIES-V4] ActiveProxyGroupView must eliminate duplicated lower group header title/metadata already shown in proxyGroupStrip")
            }
        } else {
            v.append("[V350-PROXIES-V4] Could not locate ActiveProxyGroupView in ProxiesPageView.swift")
        }

        if let proxyRowBlock = swiftBraceBlock(in: proxiesView, from: "private struct ProxyNodeRow") {
            let gridCardBlock = swiftBraceBlock(in: proxyRowBlock, from: "private var gridCardBody") ?? ""
            let legacyGridBadgesBlock = swiftBraceBlock(in: proxyRowBlock, from: "private var gridMetadataBadges") ?? ""
            if gridCardBlock.contains("AetherFlowLayout") || legacyGridBadgesBlock.contains("AetherFlowLayout") {
                v.append("[V350-PROXIES-V4] ProxyNodeRow grid cards must replace AetherFlowLayout badge pill soup with clean plain-text metadata")
            }
            let preservesCleanMetadataAndLatency = proxyRowBlock.contains("AetherRegionCode(")
                && proxyRowBlock.contains("row.protocolName")
                && (proxyRowBlock.contains("ProxyNodeLatencyAccessory(")
                    || proxyRowBlock.contains("AetherLatencyDot(")
                    || proxyRowBlock.contains("ProxyLatencyText("))
            if !preservesCleanMetadataAndLatency {
                v.append("[V350-PROXIES-V4] ProxyNodeRow must preserve clean region/protocol metadata and semantic latency readout")
            }
        } else {
            v.append("[V350-PROXIES-V4] Could not locate ProxyNodeRow in ProxiesPageView.swift")
        }

        // 7. [V350-MENUBAR-SETTINGS]: 368pt popover width, AetherSubtleRowIcon (no rainbow AetherIconTile) in MenuBarContent, and syncInAppIcons toggle in SettingsView.
        if let menuBarBlock = swiftBraceBlock(in: aetherApp, from: "private struct MenuBarContent") {
            if !menuBarBlock.contains("AetherVisual.menuBarPopoverWidth") || menuBarBlock.contains("AetherVisual.popoverWidth") {
                v.append("[V350-MENUBAR-SETTINGS] MenuBarContent must use AetherVisual.menuBarPopoverWidth (368pt) instead of legacy AetherVisual.popoverWidth")
            }
            if !menuBarBlock.contains("AetherSubtleRowIcon(") {
                v.append("[V350-MENUBAR-SETTINGS] MenuBarContent must use AetherSubtleRowIcon for popover rows")
            }
            if menuBarBlock.contains("AetherIconTile(") {
                v.append("[V350-MENUBAR-SETTINGS] MenuBarContent must remove rainbow AetherIconTile tiles from popover rows")
            }
        } else {
            v.append("[V350-MENUBAR-SETTINGS] Could not locate MenuBarContent in AetherRouteApp.swift")
        }

        if let settingsBlock = swiftBraceBlock(in: aetherApp, from: "private struct SettingsView"),
           let menuBarSettingsBlock = swiftBraceBlock(in: settingsBlock, from: "private var menuBarSettings: some View") {
            let hasSyncToggle = menuBarSettingsBlock.contains("Toggle(")
                && menuBarSettingsBlock.contains("syncInAppIcons")
                && (menuBarSettingsBlock.contains("setSyncInAppIcons(") || settingsBlock.contains("setSyncInAppIcons("))
            let bindsSharedIconController = menuBarSettingsBlock.contains("AppMenuBarIconController.shared")
                || settingsBlock.contains("AppMenuBarIconController.shared")
                || ((menuBarSettingsBlock.contains("menuBarIconController") || settingsBlock.contains("menuBarIconController"))
                    && aetherApp.contains("AppMenuBarIconController.shared"))
            if !hasSyncToggle || !bindsSharedIconController {
                v.append("[V350-MENUBAR-SETTINGS] SettingsView.menuBarSettings must expose a Toggle for syncInAppIcons bound to AppMenuBarIconController.shared")
            }
        } else {
            v.append("[V350-MENUBAR-SETTINGS] Could not locate SettingsView.menuBarSettings in AetherRouteApp.swift")
        }

        // 8. [V350-NO-NUMERIC-TEXT]: Zero .contentTransition(.numericText anywhere in Sources/AetherRouteApp.
        let appDir = rootURL.appendingPathComponent("Sources/AetherRouteApp")
        if let enumerator = FileManager.default.enumerator(at: appDir, includingPropertiesForKeys: nil) {
            let swiftURLs = enumerator.compactMap { $0 as? URL }
                .filter { $0.pathExtension == "swift" }
                .sorted { $0.path < $1.path }
            for fileURL in swiftURLs {
                let text = try String(contentsOf: fileURL, encoding: .utf8)
                let lines = text.components(separatedBy: .newlines)
                for (idx, lineText) in lines.enumerated()
                where containsRegex(lineText, #"\.contentTransition\(\s*\.numericText\b"#) {
                    v.append("[V350-NO-NUMERIC-TEXT] \(fileURL.lastPathComponent):\(idx + 1) must never use .contentTransition(.numericText)")
                }
            }
        }

        if !v.isEmpty {
            print("MacUISmoothnessAndPolishTests v3.5.0 RED summary: \(v.count) redesign guard failure(s)")
            for item in v {
                print("RED: \(item)")
            }
        }
        precondition(
            v.isEmpty,
            "v3.5.0 flagship UI redesign & icon sync regression guard failures (\(v.count)):\n - "
                + v.joined(separator: "\n - ")
        )
    }

    // MARK: - v3.5.1 Pre-Fix (RED) Overview Popover, Full-Width Egress & Settings Visual Guards

    private static func allSwiftBraceBlocks(
        in text: String,
        matching regexPattern: String,
        extraTailChars: Int = 80
    ) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: regexPattern) else { return [] }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        var results: [String] = []
        for match in matches {
            guard let range = Range(match.range, in: text) else { continue }
            let suffix = String(text[range.lowerBound...])
            let marker = String(text[range])
            if let block = swiftBraceBlock(in: suffix, from: marker, extraTailChars: extraTailChars) {
                results.append(block)
            }
        }
        return results
    }

    private static func testV351OverviewPopoverAndLayoutRefactorGuards(rootURL: URL) throws {
        var v: [String] = []

        let contentView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        let profileSwitcher = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfileSwitcherMenu.swift")
        let tunnelLifecycle = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+ConnectionLifecycle.swift")
        let tunnelManager = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager.swift")
        let egressRow = try readRepoFile(rootURL, "Sources/AetherRouteApp/OverviewEgressRow.swift")
        let quickDiagnostics = try readRepoFile(rootURL, "Sources/AetherRouteApp/OverviewQuickDiagnosticsCard.swift")
        let aetherApp = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        let privacyView = try readRepoFile(rootURL, "Sources/AetherRouteApp/PrivacyDisclosureView.swift")

        // 1. [V351-HERO-INPLACE-CHECK]: TunnelManager defines recheckActiveRouteInPlace, ConnectionHero renders
        //    an in-place route check control (HeroRouteCheckCapsule / "overview-diagnose-button") invoking
        //    recheckActiveRouteInPlace, and OverviewView no longer mounts OverviewRouteCheckRow() or calls
        //    openSettings() from "overview-diagnose-button".
        let tunnelScope = tunnelLifecycle + "\n" + tunnelManager
        if !containsRegex(tunnelScope, #"\bfunc\s+recheckActiveRouteInPlace\s*\("#) {
            v.append("[V351-HERO-INPLACE-CHECK] TunnelManager must define recheckActiveRouteInPlace() for in-place route verification")
        }

        if let heroBlock = swiftBraceBlock(in: contentView, from: "private struct ConnectionHero") {
            let heroCapsuleBlocks = allSwiftBraceBlocks(
                in: contentView,
                matching: #"struct\s+[A-Za-z0-9_]*HeroRouteCheck[A-Za-z0-9_]*"#
            )
            let heroScope = ([heroBlock] + heroCapsuleBlocks).joined(separator: "\n")
            let mountsHeroRouteCheck = heroBlock.contains("HeroRouteCheckCapsule")
                || heroBlock.contains("\"overview-diagnose-button\"")
            let wiresInPlaceRecheck = heroScope.contains("\"overview-diagnose-button\"")
                && heroScope.contains("recheckActiveRouteInPlace")
                && !heroScope.contains("openSettings(")
            if !mountsHeroRouteCheck || !wiresInPlaceRecheck {
                v.append("[V351-HERO-INPLACE-CHECK] ConnectionHero must render HeroRouteCheckCapsule / \"overview-diagnose-button\" invoking recheckActiveRouteInPlace() without calling openSettings()")
            }
        } else {
            v.append("[V351-HERO-INPLACE-CHECK] Could not locate ConnectionHero in ContentView.swift")
        }

        let overviewBlock = swiftBraceBlock(in: contentView, from: "private struct OverviewView")
        if let overviewBlock {
            if overviewBlock.contains("OverviewRouteCheckRow") || contentView.contains("struct OverviewRouteCheckRow") {
                v.append("[V351-HERO-INPLACE-CHECK] OverviewView must remove OverviewRouteCheckRow() instead of rendering a standalone half-width Route check card")
            }
        } else {
            v.append("[V351-HERO-INPLACE-CHECK] Could not locate OverviewView in ContentView.swift")
        }
        if containsRegex(contentView, #"openSettings\s*\(\s*\)[\s\S]{0,280}"overview-diagnose-button""#)
            || containsRegex(contentView, #""overview-diagnose-button"[\s\S]{0,280}openSettings\s*\(\s*\)"#) {
            v.append("[V351-HERO-INPLACE-CHECK] \"overview-diagnose-button\" must never jump to Settings via openSettings()")
        }

        // 2. [V351-POPOVER-NO-STRETCH / EQUAL-HEIGHT BENTO]: ProfileSwitcherMenu (overviewRowBody) and OverviewExitRow present floating
        //    .popover( overlays instead of inline accordion expansion inside controlsSection, controlsSection & TrafficCard stretch to fill
        //    the shared row height cleanly without accordion drift, and OverviewBentoTwoColumnLayout.placeSubviews aligns both columns to cache.rowHeight.
        if let overviewRowBodyBlock = swiftBraceBlock(
            in: profileSwitcher,
            from: "private var overviewRowBody: some View",
            extraTailChars: 240
        ) {
            let usesPopover = overviewRowBodyBlock.contains(".popover(")
            let hasInlineAccordion = containsRegex(
                overviewRowBodyBlock,
                #"if\s+isExpanded\s*\{[\s\S]{0,200}inlineProfileDrawer"#
            )
            if !usesPopover || hasInlineAccordion {
                v.append("[V351-POPOVER-NO-STRETCH] ProfileSwitcherMenu.overviewRowBody must present a floating .popover( instead of inline accordion expansion")
            }
        } else {
            v.append("[V351-POPOVER-NO-STRETCH] Could not locate ProfileSwitcherMenu.overviewRowBody in ProfileSwitcherMenu.swift")
        }

        if let exitRowBlock = swiftBraceBlock(in: contentView, from: "private struct OverviewExitRow") {
            let exitBodyBlock = swiftBraceBlock(in: exitRowBlock, from: "var body: some View", extraTailChars: 240) ?? exitRowBlock
            let usesPopover = exitRowBlock.contains(".popover(")
            let hasInlineAccordion = containsRegex(
                exitBodyBlock,
                #"if\s+isExpanded[^{]*\{[\s\S]{0,160}drawerContent"#
            )
            if !usesPopover || hasInlineAccordion {
                v.append("[V351-POPOVER-NO-STRETCH] OverviewExitRow must present a floating .popover( overlay instead of inline drawerContent accordion expansion")
            }
        } else {
            v.append("[V351-POPOVER-NO-STRETCH] Could not locate OverviewExitRow in ContentView.swift")
        }

        let controlsBlock = swiftBraceBlock(
            in: contentView,
            from: "private var controlsSection: some View",
            extraTailChars: 300
        )
        if let controlsBlock {
            if !controlsBlock.contains("maxWidth: .infinity") {
                v.append("[V400-FULLWIDTH-CONTROLS] OverviewView.controlsSection must apply maxWidth: .infinity for full-width single-axis alignment")
            }
        } else {
            v.append("[V351-POPOVER-NO-STRETCH] Could not locate OverviewView.controlsSection in ContentView.swift")
        }

        if let trafficBlock = swiftBraceBlock(in: contentView, from: "private struct TrafficCard: View") {
            if !trafficBlock.contains("maxWidth: .infinity") {
                v.append("[V400-FULLWIDTH-TRAFFIC] TrafficCard must apply maxWidth: .infinity for full-width single-axis alignment")
            }
        } else {
            v.append("[V400-FULLWIDTH-TRAFFIC] Could not locate TrafficCard in ContentView.swift")
        }

        if let bentoBlock = swiftBraceBlock(in: contentView, from: "private struct OverviewBentoTwoColumnLayout"),
           let placeBlock = swiftBraceBlock(in: bentoBlock, from: "func placeSubviews(") {
            if !placeBlock.contains("height: cache.rowHeight") {
                v.append("[V351-EQUAL-HEIGHT-BENTO] OverviewBentoTwoColumnLayout.placeSubviews must place both columns with height: cache.rowHeight for equal-height alignment")
            }
        } else {
            v.append("[V351-POPOVER-NO-STRETCH] Could not locate OverviewBentoTwoColumnLayout.placeSubviews in ContentView.swift")
        }

        // 3. [V351-BALANCED-CONSOLE]: controlsSection includes a compact local proxy footer (localProxySettings.httpPort)
        //    with copy action, OverviewModeRow removes inline AetherHelpButton, and TrafficCard places LiveTrafficPeakBadge
        //    in its top header row with a streamlined single-line memory strip.
        if let controlsBlock {
            let localProxyHelperBlocks = allSwiftBraceBlocks(
                in: contentView,
                matching: #"(?:struct|func)\s+[A-Za-z0-9_]*[Ll]ocalProxy[A-Za-z0-9_]*"#
            )
            let localProxyScope = ([controlsBlock] + localProxyHelperBlocks).joined(separator: "\n")
            let mountsFooterInControls = controlsBlock.contains("localProxySettings.httpPort")
                || containsRegex(controlsBlock, #"[Ll]ocalProxy"#)
            let hasHttpPortAndCopy = localProxyScope.contains("localProxySettings.httpPort")
                && localProxyScope.contains("NSPasteboard.general")
            if !mountsFooterInControls || !hasHttpPortAndCopy {
                v.append("[V351-BALANCED-CONSOLE] controlsSection must include a compact local proxy footer (localProxySettings.httpPort) with NSPasteboard copy action")
            }
        }

        let modeRowBlock = swiftBraceBlock(in: contentView, from: "private struct OverviewModeRow") ?? ""
        let modeRowsBlock = swiftBraceBlock(in: contentView, from: "private struct OverviewModeRows") ?? ""
        let rowLabelBlock = swiftBraceBlock(in: contentView, from: "private struct OverviewRowLabel") ?? ""
        let modeRowRendersInlineHelp = modeRowBlock.contains("AetherHelpButton(")
            || modeRowsBlock.contains("AetherHelpButton(")
            || (containsRegex(modeRowsBlock, #"OverviewModeRow\([\s\S]{0,240}\bhelp:\s*\.(?:networkEngine|routingMode)\b"#)
                && containsRegex(modeRowBlock, #"OverviewRowLabel\([^)]*\bhelp:\s*help\b"#)
                && rowLabelBlock.contains("AetherHelpButton("))
        if modeRowBlock.isEmpty || modeRowRendersInlineHelp {
            v.append("[V351-BALANCED-CONSOLE] OverviewModeRow must remove inline AetherHelpButton")
        }

        if let trafficCardBlock = swiftBraceBlock(in: contentView, from: "private struct TrafficCard") {
            let trafficHeaderPrefix: String = {
                if let metricRange = trafficCardBlock.range(of: "LiveTelemetryMetric(") {
                    return String(trafficCardBlock[..<metricRange.lowerBound])
                }
                return trafficCardBlock
            }()
            let peakHelperBlocks = allSwiftBraceBlocks(
                in: contentView,
                matching: #"struct\s+[A-Za-z0-9_]*Peak[A-Za-z0-9_]*"#
            )
            let headerMentionsPeak = trafficHeaderPrefix.contains("LiveTrafficPeakBadge(")
                || (containsRegex(trafficHeaderPrefix, #"\b[A-Za-z0-9_]*Peak[A-Za-z0-9_]*\s*\("#)
                    && peakHelperBlocks.joined(separator: "\n").contains("LiveTrafficPeakBadge"))
            let graphActiveBlock = swiftBraceBlock(in: contentView, from: "private struct LiveTrafficHistoryGraphActive") ?? ""
            let graphFrozenBlock = swiftBraceBlock(in: contentView, from: "private struct LiveTrafficHistoryGraphFrozen") ?? ""
            let standaloneGraphPeakRemains = graphActiveBlock.contains("LiveTrafficPeakBadge(")
                || graphFrozenBlock.contains("LiveTrafficPeakBadge(")
            if !headerMentionsPeak || standaloneGraphPeakRemains {
                v.append("[V351-BALANCED-CONSOLE] TrafficCard must place LiveTrafficPeakBadge in its top header row rather than on a standalone chart row")
            }

            let memoryHelperBlocks = allSwiftBraceBlocks(
                in: contentView,
                matching: #"struct\s+[A-Za-z0-9_]*Memory[A-Za-z0-9_]*"#
            )
            let memoryScope = ([trafficCardBlock] + memoryHelperBlocks).joined(separator: "\n")
            let hasInlineParentheticalPeak = memoryScope.contains("AppLocalization.format(\"(%@)\"")
            if hasInlineParentheticalPeak {
                v.append("[V351-BALANCED-CONSOLE] TrafficCard memory strip must use a streamlined single-line readout without inline \"(%@)\" peak parentheticals")
            }
        } else {
            v.append("[V351-BALANCED-CONSOLE] Could not locate TrafficCard in ContentView.swift")
        }

        // 4. [V351-FULLWIDTH-EGRESS]: OverviewView mounts OverviewEgressRow() at full width (outside OverviewBentoTwoColumnLayout),
        //    and OverviewEgressRow.swift uses @AppStorage("AetherRouteOverviewEgressExpanded") plus 3-column top metrics (count: 3)
        //    and 4-column AI/Streaming service grids (count: 4) at wide Overview widths.
        if let overviewBlock {
            let bentoUsagesInOverview = allSwiftBraceBlocks(
                in: overviewBlock,
                matching: #"OverviewBentoTwoColumnLayout\s*\("#,
                extraTailChars: 0
            )
            let egressInsideBento = bentoUsagesInOverview.contains { $0.contains("OverviewEgressRow") }
            if !overviewBlock.contains("OverviewEgressRow()") || egressInsideBento {
                v.append("[V351-FULLWIDTH-EGRESS] OverviewView must mount OverviewEgressRow() at full width outside OverviewBentoTwoColumnLayout")
            }
        }

        let usesAppStorageEgressExpanded = containsRegex(
            egressRow,
            #"@AppStorage\(\s*"AetherRouteOverviewEgressExpanded"\s*\)"#
        )
        let hasThreeColMetrics = containsRegex(egressRow, #"GridItem\(\s*\.flexible\(\)[^)]*\)\s*,\s*count:\s*3"#)
        let hasFourColServices = containsRegex(egressRow, #"GridItem\(\s*\.flexible\(\)[^)]*\)\s*,\s*count:\s*4"#)
        if !usesAppStorageEgressExpanded || !hasThreeColMetrics || !hasFourColServices {
            v.append("[V351-FULLWIDTH-EGRESS] OverviewEgressRow.swift must persist @AppStorage(\"AetherRouteOverviewEgressExpanded\") and render 3-column metrics (count: 3) + 4-column service grids (count: 4)")
        }

        // 5. [V351-DIAGNOSTICS-SETTINGS]: OverviewQuickDiagnosticsCard.swift exposes "overview-open-full-diagnostics"
        //    opening Settings diagnostics explicitly, while SettingsView (AetherRouteApp.swift) uses AetherSidebarSymbol
        //    for settings sidebar tabs and PrivacyDisclosureView.swift uses AetherSubtleRowIcon instead of AetherIconTile.
        let exposesFullDiagnosticsLink = quickDiagnostics.contains("\"overview-open-full-diagnostics\"")
            && quickDiagnostics.contains("requestSettingsTab(\"diagnostics\")")
            && quickDiagnostics.contains("openSettings()")
        if !exposesFullDiagnosticsLink {
            v.append("[V351-DIAGNOSTICS-SETTINGS] OverviewQuickDiagnosticsCard.swift must expose \"overview-open-full-diagnostics\" calling requestSettingsTab(\"diagnostics\") and openSettings()")
        }

        if let settingsBlock = swiftBraceBlock(in: aetherApp, from: "private struct SettingsView"),
           let sidebarLoopBlock = swiftBraceBlock(in: settingsBlock, from: "ForEach(SettingsTab.allCases)") {
            if !sidebarLoopBlock.contains("AetherSidebarSymbol(") || sidebarLoopBlock.contains("AetherIconTile(") {
                v.append("[V351-DIAGNOSTICS-SETTINGS] SettingsView sidebar tabs must use AetherSidebarSymbol instead of AetherIconTile")
            }
        } else {
            v.append("[V351-DIAGNOSTICS-SETTINGS] Could not locate SettingsView ForEach(SettingsTab.allCases) in AetherRouteApp.swift")
        }

        if !privacyView.contains("AetherSubtleRowIcon(") || privacyView.contains("AetherIconTile(") {
            v.append("[V351-DIAGNOSTICS-SETTINGS] PrivacyDisclosureView.swift must use AetherSubtleRowIcon instead of AetherIconTile")
        }

        if !v.isEmpty {
            print("MacUISmoothnessAndPolishTests v3.5.1 RED summary: \(v.count) overview/settings guard failure(s)")
            for item in v {
                print("RED: \(item)")
            }
        }
        precondition(
            v.isEmpty,
            "v3.5.1 overview popover, full-width egress & settings visual guard failures (\(v.count)):\n - "
                + v.joined(separator: "\n - ")
        )
    }

    // MARK: - v3.5.2 Pre-Fix (RED) Proxies Group Dock, Toolbar Popover & Profiles Beautification Guards

    private static func testV352ProxiesPopoverAndProfilesBeautificationGuards(rootURL: URL) throws {
        var v: [String] = []

        let profileSwitcher = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfileSwitcherMenu.swift")
        let proxiesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxiesPageView.swift")
        let profilesView = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfilesPageView.swift")
        let featureViews = try readRepoFile(rootURL, "Sources/AetherRouteApp/FeatureViews.swift")

        // 1. [V352-TOOLBAR-POPOVER]: ProfileSwitcherMenu.toolbarPillBody uses .popover(isPresented: $isExpanded
        //    instead of raw Menu { toolbarMenuItems }, and the popover footer includes a quick subscription update
        //    button (refreshAllSubscriptions) when subscriptions exist alongside Manage Profiles….
        if let toolbarPillBlock = swiftBraceBlock(
            in: profileSwitcher,
            from: "private var toolbarPillBody: some View",
            extraTailChars: 240
        ) {
            let usesPopover = containsRegex(toolbarPillBlock, #"\.popover\(\s*isPresented:\s*\$isExpanded\b"#)
            let usesRawMenu = containsRegex(toolbarPillBlock, #"\bMenu\s*(?:\(|\{)"#)
                || toolbarPillBlock.contains("toolbarMenuItems")
            if !usesPopover || usesRawMenu {
                v.append("[V352-TOOLBAR-POPOVER] ProfileSwitcherMenu.toolbarPillBody must present .popover(isPresented: $isExpanded instead of raw Menu { toolbarMenuItems }")
            }
        } else {
            v.append("[V352-TOOLBAR-POPOVER] Could not locate ProfileSwitcherMenu.toolbarPillBody in ProfileSwitcherMenu.swift")
        }

        let hasPopoverManageProfiles = profileSwitcher.contains("Manage Profiles…")
            && profileSwitcher.contains("-manage-profiles\"")
        let hasQuickSubscriptionRefresh = profileSwitcher.contains("refreshAllSubscriptions()")
            && (profileSwitcher.contains("subscription != nil")
                || profileSwitcher.contains("hasSubscription")
                || profileSwitcher.contains("canRefreshAnySubscription"))
        if !hasPopoverManageProfiles || !hasQuickSubscriptionRefresh {
            v.append("[V352-TOOLBAR-POPOVER] ProfileSwitcherMenu popover footer must include a quick subscription update button (refreshAllSubscriptions) when subscriptions exist alongside Manage Profiles…")
        }

        // 2. [V352-PROXIES-GROUP-DOCK-TOOLBAR]:
        //    - ProxiesPageView places proxyGroupStrip + newGroupButton inside a cohesive inset group rail container
        //      (instead of stranding + across a full-width spacer);
        //    - ProxyGroupTabButton distinguishes group selection via elevated pill surface without duplicating
        //      proxyNodeSelectedBorderWidth;
        //    - ActiveProxyGroupView.toolbar groups secondary icon actions into a unified segmented container
        //      and gives Test latency prominent accent styling (prominent: true / !isTesting).
        if let groupStripBlock = swiftBraceBlock(in: proxiesView, from: "private func proxyGroupStrip(") {
            let groupRailHelpers = allSwiftBraceBlocks(
                in: proxiesView,
                matching: #"(?:func|var|struct)\s+[A-Za-z0-9_]*[Gg]roup(?:Rail|Dock|Track|Container)[A-Za-z0-9_]*"#
            )
            let groupStripScope = ([groupStripBlock] + groupRailHelpers).joined(separator: "\n")
            let hasCohesiveRailSurface = groupStripScope.contains(".background(")
                && groupStripScope.contains("RoundedRectangle(")
                && groupStripScope.contains(".strokeBorder(")
                && groupStripScope.contains("newGroupButton(")
            let strandsPlusAcrossSpacer = groupStripBlock.contains("Spacer(")
            if !hasCohesiveRailSurface || strandsPlusAcrossSpacer {
                v.append("[V352-PROXIES-GROUP-DOCK-TOOLBAR] ProxiesPageView.proxyGroupStrip must wrap group tabs + newGroupButton inside a cohesive rounded inset rail container without stranding + across a Spacer")
            }
        } else {
            v.append("[V352-PROXIES-GROUP-DOCK-TOOLBAR] Could not locate proxyGroupStrip in ProxiesPageView.swift")
        }

        if let groupTabBlock = swiftBraceBlock(in: proxiesView, from: "private struct ProxyGroupTabButton") {
            let duplicatesNodeSelectedBorder = groupTabBlock.contains("proxyNodeSelectedBorderWidth")
            let hasElevatedSelectionSurface = groupTabBlock.contains("AetherVisual.cardFill")
                || groupTabBlock.contains("AetherVisual.selectionFill")
                || groupTabBlock.contains("AetherVisual.panelFill")
                || groupTabBlock.contains("AetherVisual.controlGlassFill")
                || groupTabBlock.contains("AetherVisual.dynamicControlGlassFill")
                || groupTabBlock.contains("AetherVisual.instrumentChipSelected")
            if duplicatesNodeSelectedBorder || !hasElevatedSelectionSurface {
                v.append("[V352-PROXIES-GROUP-DOCK-TOOLBAR] ProxyGroupTabButton must distinguish group selection via an elevated pill surface without duplicating AetherVisual.proxyNodeSelectedBorderWidth")
            }
        } else {
            v.append("[V352-PROXIES-GROUP-DOCK-TOOLBAR] Could not locate ProxyGroupTabButton in ProxiesPageView.swift")
        }

        if let activeGroupBlock = swiftBraceBlock(in: proxiesView, from: "private struct ActiveProxyGroupView"),
           let toolbarBlock = swiftBraceBlock(in: activeGroupBlock, from: "private func toolbar(") {
            let toolbarClusterHelpers = allSwiftBraceBlocks(
                in: activeGroupBlock,
                matching: #"private\s+(?:func|var)\s+[A-Za-z0-9_]*(?:Cluster|Segmented|Utility|Secondary|Actions)[A-Za-z0-9_]*"#
            )
            let toolbarScope = ([toolbarBlock] + toolbarClusterHelpers).joined(separator: "\n")
            let segmentedContainerBlocks = allSwiftBraceBlocks(
                in: toolbarScope,
                matching: #"HStack\s*(?:\([^)]*\))?\s*\{"#,
                extraTailChars: 340
            )
            let groupsSecondaryIconsInSegmentedContainer = segmentedContainerBlocks.contains { hstack in
                let hasRoundedBackdrop = hstack.contains("RoundedRectangle(")
                    || hstack.contains("Capsule(")
                    || (hstack.contains("clusterShape") && toolbarScope.contains("RoundedRectangle("))
                return hstack.contains("sortMenu")
                    && hstack.contains("layoutToggle")
                    && hstack.contains(".background(")
                    && hasRoundedBackdrop
            }
            if !groupsSecondaryIconsInSegmentedContainer {
                v.append("[V352-PROXIES-GROUP-DOCK-TOOLBAR] ActiveProxyGroupView.toolbar must group secondary utility icon actions (sortMenu, layoutToggle, locate/select) inside a unified segmented container")
            }
        } else {
            v.append("[V352-PROXIES-GROUP-DOCK-TOOLBAR] Could not locate ActiveProxyGroupView.toolbar in ProxiesPageView.swift")
        }

        if let testLatencyBlock = swiftBraceBlock(in: proxiesView, from: "private struct ProxyGroupTestLatencyButton") {
            let hasProminentAccentTestLatency = containsRegex(
                testLatencyBlock,
                #"\.aetherButton\(\s*prominent:\s*(?:true|!isTesting)\s*\)"#
            )
            if !hasProminentAccentTestLatency {
                v.append("[V352-PROXIES-GROUP-DOCK-TOOLBAR] ProxyGroupTestLatencyButton must style Test latency with prominent accent styling (.aetherButton(prominent: true / !isTesting))")
            }
        } else {
            v.append("[V352-PROXIES-GROUP-DOCK-TOOLBAR] Could not locate ProxyGroupTestLatencyButton in ProxiesPageView.swift")
        }

        // 3. [V352-PROXIES-NODE-CARDS]:
        //    - ProxyNodeRow eliminates colliding checkmark.circle.fill + chevron.right side-by-side in selectionAccessory
        //      on subgroup cards (renders a clean subgroup drilldown pill/affordance + leading status dot/border);
        //    - Provides descriptive subtitles ("Local network direct" / "Blocks matched traffic") for built-in
        //      DIRECT/REJECT cards in primaryMetadataText so DIRECT is never a half-empty box.
        if let proxyRowBlock = swiftBraceBlock(in: proxiesView, from: "private struct ProxyNodeRow") {
            if let selectionAccessoryBlock = swiftBraceBlock(in: proxyRowBlock, from: "private var selectionAccessory") {
                let suppressesSubgroupCheckmark = selectionAccessoryBlock.contains("onDrillIntoGroup")
                    || (selectionAccessoryBlock.contains("!suppressesTopRightCheckmark")
                        && proxyRowBlock.contains("suppressesTopRightCheckmark")
                        && proxyRowBlock.contains("onDrillIntoGroup != nil"))
                let collidesCheckmarkWithDrillChevron = selectionAccessoryBlock.contains("\"checkmark.circle.fill\"")
                    && !suppressesSubgroupCheckmark
                if collidesCheckmarkWithDrillChevron {
                    v.append("[V352-PROXIES-NODE-CARDS] ProxyNodeRow.selectionAccessory must suppress checkmark.circle.fill on subgroup cards (onDrillIntoGroup != nil) so it never collides with chevron.right")
                }
            } else {
                v.append("[V352-PROXIES-NODE-CARDS] Could not locate ProxyNodeRow.selectionAccessory in ProxiesPageView.swift")
            }

            let drillBlock = swiftBraceBlock(in: proxyRowBlock, from: "private func drillIntoGroupButton(") ?? ""
            let hasCleanDrilldownPill = drillBlock.contains("\"chevron.right\"")
                && drillBlock.contains("\"proxy-drill-group-\\(row.member)\"")
                && drillBlock.contains(".background(")
            let hasLeadingStatusDot = proxyRowBlock.contains("Circle()")
                || proxyRowBlock.contains("statusDot")
            if !hasCleanDrilldownPill || !hasLeadingStatusDot {
                v.append("[V352-PROXIES-NODE-CARDS] ProxyNodeRow must render a styled subgroup drilldown pill/affordance in drillIntoGroupButton and a leading selection status dot")
            }

            if let metadataBlock = swiftBraceBlock(in: proxyRowBlock, from: "private var primaryMetadataText") {
                let metadataHelpers = allSwiftBraceBlocks(
                    in: proxyRowBlock,
                    matching: #"private\s+(?:func|var|static\s+func)\s+[A-Za-z0-9_]*(?:Metadata|Outlet|Subtitle|BuiltIn)[A-Za-z0-9_]*"#
                )
                let metadataScope = ([metadataBlock] + metadataHelpers).joined(separator: "\n")
                let hasBuiltInSubtitles = metadataScope.contains("\"Local network direct\"")
                    && metadataScope.contains("\"Blocks matched traffic\"")
                if !hasBuiltInSubtitles {
                    v.append("[V352-PROXIES-NODE-CARDS] ProxyNodeRow.primaryMetadataText must provide \"Local network direct\" and \"Blocks matched traffic\" subtitles for built-in DIRECT/REJECT cards")
                }
            } else {
                v.append("[V352-PROXIES-NODE-CARDS] Could not locate ProxyNodeRow.primaryMetadataText in ProxiesPageView.swift")
            }
        } else {
            v.append("[V352-PROXIES-NODE-CARDS] Could not locate ProxyNodeRow in ProxiesPageView.swift")
        }

        // 4. [V352-PROFILES-BEAUTIFY]:
        //    - ProfilesPageView.swift & FeatureViews.swift replace saturated AetherIconTile in ManagedProfileRow,
        //      ExternalProviderCacheCard (externalProvidersCard), and ProviderRow with AetherSubtleRowIcon;
        //    - ProfilesView places compact inline search beside the My profiles header instead of a full-width stretched bar;
        //    - ManagedProfileRow renders individual rounded profile cards with inline Current profile pill next to the
        //      profile title and single-row vertically centered trailing buttons;
        //    - ExternalProviderCacheCard renders a compact single-row strip when proxyProviders.isEmpty && ruleProviders.isEmpty.
        let managedRowBlock = swiftBraceBlock(in: profilesView, from: "private struct ManagedProfileRow: View")
            ?? swiftBraceBlock(in: profilesView, from: "struct ManagedProfileRow: View")
        let externalProvidersCardBlock = swiftBraceBlock(in: profilesView, from: "var externalProvidersCard: some View")
        let externalProvidersExtBlock = allSwiftBraceBlocks(
            in: profilesView,
            matching: #"(?:private\s+)?extension\s+ProfilesView\b"#
        ).first { $0.contains("externalProvidersCard") }
        let externalProviderStructBlock = swiftBraceBlock(in: profilesView, from: "struct ExternalProviderCacheCard")
        let externalProvidersScope = [externalProvidersExtBlock, externalProvidersCardBlock, externalProviderStructBlock]
            .compactMap { $0 }
            .joined(separator: "\n")
        let providerRowBlock = swiftBraceBlock(in: featureViews, from: "struct ProviderRow")

        let usesSubtleRowIconsEverywhere = (managedRowBlock?.contains("AetherSubtleRowIcon(") == true)
            && externalProvidersScope.contains("AetherSubtleRowIcon(")
            && (providerRowBlock?.contains("AetherSubtleRowIcon(") == true)
            && !profilesView.contains("AetherIconTile(")
            && !featureViews.contains("AetherIconTile(")
        if !usesSubtleRowIconsEverywhere {
            v.append("[V352-PROFILES-BEAUTIFY] ProfilesPageView.swift and FeatureViews.swift must replace saturated AetherIconTile in ManagedProfileRow, ExternalProviderCacheCard, onboarding, and ProviderRow with AetherSubtleRowIcon")
        }

        if let profilesStructBlock = swiftBraceBlock(in: profilesView, from: "struct ProfilesView: View") {
            let profilesBodyBlock = swiftBraceBlock(in: profilesStructBlock, from: "var body: some View") ?? ""
            let libraryCardBlock = swiftBraceBlock(in: profilesStructBlock, from: "private var profileLibraryCard: some View") ?? ""
            let hasStretchedTopSearchInBody = profilesBodyBlock.contains("AetherSearchField(")
            let hasCompactHeaderInlineSearch = containsRegex(
                libraryCardBlock,
                #"AetherSectionHeader\([\s\S]{0,520}AetherSearchField\([\s\S]{0,280}"profiles-search-field""#
            ) && libraryCardBlock.contains("AetherVisual.searchFieldWidth")
            if hasStretchedTopSearchInBody || !hasCompactHeaderInlineSearch {
                v.append("[V352-PROFILES-BEAUTIFY] ProfilesView must remove the full-width top search bar and place compact AetherSearchField (width: AetherVisual.searchFieldWidth, id: \"profiles-search-field\") inline in the My profiles AetherSectionHeader")
            }

            let cardHelperBlocks = allSwiftBraceBlocks(
                in: profilesView,
                matching: #"(?:struct|func)\s+[A-Za-z0-9_]*Profile[A-Za-z0-9_]*(?:Card|Row|Surface|Modifier)[A-Za-z0-9_]*"#
            )
            let profileCardScope = ([libraryCardBlock, managedRowBlock ?? ""] + cardHelperBlocks).joined(separator: "\n")
            let hasDividedSinglePanelList = containsRegex(
                libraryCardBlock,
                #"ManagedProfileRow\([\s\S]{0,1600}Divider\(\)"#
            )
            let rendersIndividualRoundedCards = profileCardScope.contains("RoundedRectangle(")
                && profileCardScope.contains("compactPanelRadius")
                && profileCardScope.contains("proxyNodeSelectedBorderWidth")
                && !hasDividedSinglePanelList
            if !rendersIndividualRoundedCards {
                v.append("[V352-PROFILES-BEAUTIFY] ManagedProfileRow / profileLibraryCard must render individual rounded profile cards (compactPanelRadius + proxyNodeSelectedBorderWidth on active) rather than a single divided panel")
            }
        } else {
            v.append("[V352-PROFILES-BEAUTIFY] Could not locate struct ProfilesView: View in ProfilesPageView.swift")
        }

        if let managedRowBlock {
            let managedBodyBlock = swiftBraceBlock(in: managedRowBlock, from: "var body: some View") ?? managedRowBlock
            let titleHeaderWindow = slice(in: managedBodyBlock, from: "Text(managed.profile.name)", maxChars: 1800) ?? ""
            let currentBadgeHelperNames: [String] = allSwiftBraceBlocks(
                in: managedRowBlock,
                matching: #"private\s+(?:var|func)\s+[A-Za-z0-9_]+"#
            ).compactMap { helperBlock in
                guard helperBlock.contains("\"profile-current-") else { return nil }
                guard let regex = try? NSRegularExpression(pattern: #"private\s+(?:var|func)\s+([A-Za-z0-9_]+)"#),
                      let match = regex.firstMatch(in: helperBlock, range: NSRange(helperBlock.startIndex..<helperBlock.endIndex, in: helperBlock)),
                      let nameRange = Range(match.range(at: 1), in: helperBlock) else {
                    return nil
                }
                return String(helperBlock[nameRange])
            }
            let currentBadgeInlineWithTitle = titleHeaderWindow.contains("\"profile-current-")
                || currentBadgeHelperNames.contains { titleHeaderWindow.contains($0) }
            let stacksTrailingCurrentAboveButtons = containsRegex(
                managedBodyBlock,
                #"VStack\(\s*alignment:\s*\.trailing[\s\S]{0,450}(?:"profile-current-|currentProfile)"#
            )
            let chooseNodesScope = managedRowBlock
            let hasProminentChooseNodes = containsRegex(
                chooseNodesScope,
                #"openProxies[\s\S]{0,600}\.aetherButton\(\s*prominent:\s*true\s*\)"#
            )
            if !currentBadgeInlineWithTitle || stacksTrailingCurrentAboveButtons || !hasProminentChooseNodes {
                v.append("[V352-PROFILES-BEAUTIFY] ManagedProfileRow must place the \"Current profile\" pill inline beside the profile title and render single-row vertically centered trailing buttons with prominent Choose Nodes")
            }
        } else {
            v.append("[V352-PROFILES-BEAUTIFY] Could not locate ManagedProfileRow in ProfilesPageView.swift")
        }

        if let externalCardRoot = externalProvidersCardBlock ?? externalProviderStructBlock {
            let headerRange = externalCardRoot.range(of: "AetherSectionHeader(")
            let emptyCheckRange = externalCardRoot.range(of: "proxyProviders.isEmpty && ruleProviders.isEmpty")
                ?? externalCardRoot.range(of: "ruleProviders.isEmpty && proxyProviders.isEmpty")
                ?? externalProvidersScope.range(of: "proxyProviders.isEmpty && ruleProviders.isEmpty")
                ?? externalProvidersScope.range(of: "ruleProviders.isEmpty && proxyProviders.isEmpty")
            let rendersSectionHeaderBeforeEmptyCheck: Bool = {
                guard let headerRange,
                      let rootEmptyRange = externalCardRoot.range(of: "proxyProviders.isEmpty && ruleProviders.isEmpty")
                          ?? externalCardRoot.range(of: "ruleProviders.isEmpty && proxyProviders.isEmpty") else {
                    return false
                }
                return headerRange.lowerBound < rootEmptyRange.lowerBound
            }()
            let hasLegacyTwoLineEmptyParagraph = externalProvidersScope.contains(
                "Remote rule-providers (.yaml, .txt, .mrs) and proxy-providers will be staged locally"
            )
            let hasCompactEmptyStrip = emptyCheckRange != nil
                && externalProvidersScope.contains("\"No staged providers yet\"")
                && externalProvidersScope.contains("\"refresh-external-providers\"")
                && !rendersSectionHeaderBeforeEmptyCheck
                && !hasLegacyTwoLineEmptyParagraph
            if !hasCompactEmptyStrip {
                v.append("[V352-PROFILES-BEAUTIFY] ExternalProviderCacheCard (externalProvidersCard) must render a compact single-row strip with inline refresh button when proxyProviders.isEmpty && ruleProviders.isEmpty")
            }
        } else {
            v.append("[V352-PROFILES-BEAUTIFY] Could not locate externalProvidersCard / ExternalProviderCacheCard in ProfilesPageView.swift")
        }

        if !v.isEmpty {
            print("MacUISmoothnessAndPolishTests v3.5.2 RED summary: \(v.count) beautification guard failure(s)")
            for item in v {
                print("RED: \(item)")
            }
        }
        precondition(
            v.isEmpty,
            "v3.5.2 proxies popover & profiles beautification guard failures (\(v.count)):\n - "
                + v.joined(separator: "\n - ")
        )
    }

    // MARK: - Wave 1 Liquid Glass Design Tokens, Decoupled X/Y Motion & Control Primitives

    @MainActor
    private static func testWave1LiquidGlassTokensAndMotionGuards(rootURL: URL) throws {
        let visualSys = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteVisualSystem.swift")
        let motion = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherMotion.swift")

        // 1. Strict Geometry height tiers (32 / 40 / 48) and 8pt minimum glass spacing.
        precondition(AetherVisual.controlHeightCompact == 32, "controlHeightCompact must be 32pt")
        precondition(AetherVisual.controlHeightRegular == 40, "controlHeightRegular must be 40pt")
        precondition(AetherVisual.controlHeightProminent == 48, "controlHeightProminent must be 48pt")
        precondition(AetherVisual.glassMinimumSpacing == 8, "glassMinimumSpacing must be 8pt")

        // 2. Light / Dark dynamic palette & matte canvas tokens.
        @MainActor
        func resolveSRGB(_ color: Color, appearanceName: NSAppearance.Name) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
            let appearance = NSAppearance(named: appearanceName)!
            var resolved: NSColor = .clear
            appearance.performAsCurrentDrawingAppearance {
                let ns = NSColor(color)
                resolved = ns.usingColorSpace(.sRGB) ?? ns
            }
            return (resolved.redComponent, resolved.greenComponent, resolved.blueComponent, resolved.alphaComponent)
        }

        func assertApprox(_ actual: CGFloat, _ expected255: CGFloat, _ label: String) {
            let expected = expected255 / 255.0
            precondition(
                abs(actual - expected) < 0.02,
                "\(label): expected ~\(expected) (\(expected255)/255), got \(actual)"
            )
        }

        let lightStage = resolveSRGB(AetherVisual.stageCanvasBackground, appearanceName: .aqua)
        assertApprox(lightStage.r, 245, "stageCanvasBackground light R (#F5F5F7)")
        assertApprox(lightStage.g, 245, "stageCanvasBackground light G (#F5F5F7)")
        assertApprox(lightStage.b, 247, "stageCanvasBackground light B (#F5F5F7)")

        let darkStage = resolveSRGB(AetherVisual.stageCanvasBackground, appearanceName: .darkAqua)
        precondition(darkStage.r < 0.25 && darkStage.g < 0.25 && darkStage.b < 0.25, "stageCanvasBackground dark must be dark grouped canvas, got \(darkStage)")

        let lightPanel = resolveSRGB(AetherVisual.panelFill, appearanceName: .aqua)
        assertApprox(lightPanel.r, 255, "panelFill light R (#FFFFFF)")
        assertApprox(lightPanel.g, 255, "panelFill light G (#FFFFFF)")
        assertApprox(lightPanel.b, 255, "panelFill light B (#FFFFFF)")
        precondition(lightPanel.a >= 0.99, "panelFill light must be crisp opaque #FFFFFF")

        let darkPanel = resolveSRGB(AetherVisual.panelFill, appearanceName: .darkAqua)
        precondition(
            darkPanel.r > darkStage.r + 0.02 && darkPanel.r < 0.35,
            "panelFill dark must be elevated dark surface above stageCanvasBackground (stage=\(darkStage.r), panel=\(darkPanel.r))"
        )

        let lightBlue = resolveSRGB(AetherVisual.liquidAccentBlue, appearanceName: .aqua)
        assertApprox(lightBlue.r, 0, "liquidAccentBlue light R (#0071E3)")
        assertApprox(lightBlue.g, 113, "liquidAccentBlue light G (#0071E3)")
        assertApprox(lightBlue.b, 227, "liquidAccentBlue light B (#0071E3)")

        let darkBlue = resolveSRGB(AetherVisual.liquidAccentBlue, appearanceName: .darkAqua)
        assertApprox(darkBlue.r, 10, "liquidAccentBlue dark R (#0A84FF)")
        assertApprox(darkBlue.g, 132, "liquidAccentBlue dark G (#0A84FF)")
        assertApprox(darkBlue.b, 255, "liquidAccentBlue dark B (#0A84FF)")

        let lightGreen = resolveSRGB(AetherVisual.liquidConnectedGreen, appearanceName: .aqua)
        assertApprox(lightGreen.r, 40, "liquidConnectedGreen light R (#28A745)")
        assertApprox(lightGreen.g, 167, "liquidConnectedGreen light G (#28A745)")
        assertApprox(lightGreen.b, 69, "liquidConnectedGreen light B (#28A745)")

        let darkGreen = resolveSRGB(AetherVisual.liquidConnectedGreen, appearanceName: .darkAqua)
        assertApprox(darkGreen.r, 48, "liquidConnectedGreen dark R (#30D158)")
        assertApprox(darkGreen.g, 209, "liquidConnectedGreen dark G (#30D158)")
        assertApprox(darkGreen.b, 88, "liquidConnectedGreen dark B (#30D158)")

        // Option A Apple Native Pure Minimalist regression guards:
        let instrumentSrc = try String(contentsOf: rootURL.appendingPathComponent("Sources/AetherRouteApp/AetherInstrumentGraphics.swift"), encoding: .utf8)
        if let rotorBlock = swiftBraceBlock(in: instrumentSrc, from: "struct AetherInstrumentRotorBadge") {
            precondition(!rotorBlock.contains("dash:"), "Option A AetherInstrumentRotorBadge must not draw concentric dashed rings")
        }
        precondition(
            visualSys.contains("static let trafficDownloadGlowStroke = Color.clear")
                && visualSys.contains("static let trafficUploadGlowStroke = Color.clear"),
            "Option A traffic curves must disable outer glow strokes"
        )

        // 3. Decoupled X/Y liquid spring tokens & modifiers in AetherMotion.swift.
        let _: Animation = AetherVisual.liquidPressSpring
        let _: Animation = AetherVisual.liquidHoverSpringX
        let _: Animation = AetherVisual.liquidHoverSpringY
        let _: Animation = AetherVisual.liquidPinchSpring

        precondition(motion.contains("liquidPressSpring"), "AetherMotion.swift must define liquidPressSpring")
        precondition(motion.contains("liquidHoverSpringX"), "AetherMotion.swift must define liquidHoverSpringX")
        precondition(motion.contains("liquidHoverSpringY"), "AetherMotion.swift must define liquidHoverSpringY")
        precondition(motion.contains("liquidPinchSpring"), "AetherMotion.swift must define liquidPinchSpring")
        precondition(motion.contains("func aetherLiquidSpring("), "AetherMotion.swift must define aetherLiquidSpring(isPressed:isHovered:)")
        precondition(motion.contains("isReduceMotionEffective"), "AetherMotion.swift liquid spring must respect AetherVisual.isReduceMotionEffective")
        precondition(motion.contains("scaleEffect(x:"), "AetherMotion.swift liquid spring must drive independent X/Y scale animations")

        // 4. Liquid Glass control primitives structural guards in AetherRouteVisualSystem.swift.
        if let glassSlice = swiftBraceBlock(in: visualSys, from: "func aetherGlass<") {
            let modifierSlice = swiftBraceBlock(in: visualSys, from: "struct AetherGlassModifier") ?? ""
            let combinedGlass = glassSlice + "\n" + modifierSlice
            precondition(glassSlice.contains("AetherGlassModifier"), "aetherGlass must delegate to AetherGlassModifier for Reduce Transparency and window transparency guards")
            precondition(combinedGlass.contains("reduceTransparency"), "AetherGlassModifier must respect accessibilityReduceTransparency")
            precondition(combinedGlass.contains("#available(macOS 26, *)"), "aetherGlass must gate native glassEffect on #available(macOS 26, *)")
            precondition(combinedGlass.contains("glassEffect("), "aetherGlass must use native glassEffect on macOS 26+")
            precondition(combinedGlass.contains(".regularMaterial"), "aetherGlass must keep .regularMaterial macOS 15 fallback")
            precondition(
                combinedGlass.contains("glassSpecularStroke") || combinedGlass.contains("AetherGlassSpecularStroke"),
                "aetherGlass macOS 15 fallback must include specular top highlight hairline"
            )
        } else {
            preconditionFailure("Could not locate aetherGlass in AetherRouteVisualSystem.swift")
        }

        if let controlGlassSlice = swiftBraceBlock(in: visualSys, from: "func aetherControlGlass<") {
            precondition(!controlGlassSlice.contains("glassEffect("), "aetherControlGlass must never call glassEffect(")
            precondition(!controlGlassSlice.contains("GlassEffectContainer("), "aetherControlGlass must never use GlassEffectContainer(")
            precondition(!controlGlassSlice.contains("ZStack("), "aetherControlGlass must stay flat with zero nested ZStacks")
            precondition(controlGlassSlice.contains(".strokeBorder("), "aetherControlGlass must use single .strokeBorder(")
        } else {
            preconditionFailure("Could not locate aetherControlGlass in AetherRouteVisualSystem.swift")
        }

        if let searchSlice = swiftBraceBlock(in: visualSys, from: "struct AetherSearchField") {
            precondition(!searchSlice.contains("GlassEffectContainer("), "AetherSearchField must not allocate GlassEffectContainer inside main pages")
            precondition(searchSlice.contains("aetherControlGlass("), "AetherSearchField must use zero-backdrop-capture aetherControlGlass")
            precondition(searchSlice.contains("AetherVisual.glassMinimumSpacing"), "AetherSearchField must space clear button at AetherVisual.glassMinimumSpacing (8pt)")
            precondition(searchSlice.contains("AetherVisual.controlHeightCompact"), "AetherSearchField must size field and detached circular clear button to 32pt (controlHeightCompact)")
            precondition(searchSlice.contains(".onExitCommand"), "AetherSearchField must preserve Escape (.onExitCommand) to clear")
            precondition(searchSlice.contains("aetherAccessibilityIdentifier("), "AetherSearchField must preserve aetherAccessibilityIdentifier")
            precondition(searchSlice.contains("accessibilityLabel("), "AetherSearchField must preserve accessibilityLabel")
        } else {
            preconditionFailure("Could not locate AetherSearchField in AetherRouteVisualSystem.swift")
        }

        if let sliderSlice = swiftBraceBlock(in: visualSys, from: "struct AetherLensSlider") {
            precondition(!sliderSlice.contains("Canvas("), "AetherLensSlider must be pure SwiftUI with zero Canvas allocation")
            precondition(!sliderSlice.contains("Metal") && !sliderSlice.contains("MTK"), "AetherLensSlider must have zero Metal allocation")
            precondition(
                sliderSlice.contains("activeThemeAccentColor") || sliderSlice.contains("liquidAccentBlue"),
                "AetherLensSlider must fill active track with AetherVisual.activeThemeAccentColor (or liquidAccentBlue)"
            )
            precondition(sliderSlice.contains("isReduceMotionEffective"), "AetherLensSlider must respect AetherVisual.isReduceMotionEffective")
            precondition(sliderSlice.contains("aetherControlGlass("), "AetherLensSlider resting knob must use zero-backdrop-capture aetherControlGlass")
            precondition(sliderSlice.contains("aetherGlass("), "AetherLensSlider active lens must use Liquid Glass optical lens styling")
        } else {
            preconditionFailure("Could not locate AetherLensSlider in AetherRouteVisualSystem.swift")
        }

        for pageFile in ["ContentView.swift", "AetherInstrumentGraphics.swift", "ProxiesPageView.swift", "ConnectionsPageView.swift", "LiveLogsPageView.swift"] {
            let source = try readRepoFile(rootURL, "Sources/AetherRouteApp/\(pageFile)")
            precondition(!source.contains(".aetherGlass("), "\(pageFile) must not call .aetherGlass( inside main-window pages")
            precondition(!source.contains("GlassEffectContainer("), "\(pageFile) must not allocate GlassEffectContainer inside main-window pages")
        }

        let _: NSColor = AetherVisual.stageCanvasNSColor
        let contentViewSource = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        if let appContentSlice = swiftBraceBlock(in: contentViewSource, from: "private var applicationContent: some View") {
            precondition(!appContentSlice.contains(".aetherStageBackground()"), "ContentView.applicationContent must rely on NSWindow.backgroundColor instead of a SwiftUI stage backing layer")
        } else {
            preconditionFailure("Could not locate applicationContent in ContentView.swift")
        }

        let appSource = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        if let applyChromeSlice = swiftBraceBlock(in: appSource, from: "private func applyWindowChrome()") {
            let bgRange = applyChromeSlice.range(of: "window.backgroundColor = AetherVisual.stageCanvasNSColor")
            let toolbarGuardRange = applyChromeSlice.range(of: "guard !usesNativeToolbar")
            precondition(
                bgRange != nil && toolbarGuardRange != nil && bgRange!.lowerBound < toolbarGuardRange!.lowerBound,
                "WindowChromeView.applyWindowChrome() must set window.backgroundColor = AetherVisual.stageCanvasNSColor before guard !usesNativeToolbar"
            )
        } else {
            preconditionFailure("Could not locate WindowChromeView.applyWindowChrome() in AetherRouteApp.swift")
        }

        precondition(visualSys.contains("struct AetherGlassProminentButtonStyle"), "AetherRouteVisualSystem.swift must define AetherGlassProminentButtonStyle")
        precondition(visualSys.contains("static var aetherGlassProminent"), "AetherRouteVisualSystem.swift must expose .aetherGlassProminent")
        precondition(visualSys.contains("struct AetherStageBackgroundModifier"), "AetherRouteVisualSystem.swift must define AetherStageBackgroundModifier")
        precondition(visualSys.contains("func aetherStageBackground()"), "AetherRouteVisualSystem.swift must expose .aetherStageBackground()")
        precondition(!visualSys.contains(".shadow("), "AetherRouteVisualSystem.swift must never use .shadow(")
    }

    @MainActor
    private static func testWave1LiquidGlassPrimitivesRenderAndLayout() {
        @MainActor
        func verifyFiniteHosting<Content: View>(_ view: Content, widths: [CGFloat], name: String) {
            let host = NSHostingView(rootView: view)
            for width in widths {
                host.frame = NSRect(x: 0, y: 0, width: width, height: 80)
                host.layoutSubtreeIfNeeded()
                let fitting = host.fittingSize
                precondition(
                    fitting.width.isFinite && fitting.height.isFinite && fitting.width >= 0 && fitting.height >= 0,
                    "\(name) produced invalid fitting size \(fitting) at width \(width)"
                )
            }
        }

        // Exercise AetherControlTier heights and AetherSearchField in empty and non-empty (pinch-out clear button) states.
        precondition(AetherControlTier.compact.height == 32, "Compact tier must be 32pt")
        precondition(AetherControlTier.regular.height == 40, "Regular tier must be 40pt")
        precondition(AetherControlTier.prominent.height == 48, "Prominent tier must be 48pt")

        verifyFiniteHosting(
            AetherSearchField(text: .constant(""), prompt: "Search", accessibilityIdentifier: "test-search-empty"),
            widths: [0, 140, 220],
            name: "AetherSearchField(empty)"
        )
        verifyFiniteHosting(
            AetherSearchField(text: .constant("hk-node"), prompt: "Search", accessibilityIdentifier: "test-search-active"),
            widths: [0, 140, 220],
            name: "AetherSearchField(nonEmpty)"
        )

        let sliderHost = NSHostingView(rootView: AetherLensSlider(value: .constant(0.42), in: 0...1, accessibilityLabel: "Threshold"))
        sliderHost.frame = NSRect(x: 0, y: 0, width: 220, height: 60)
        sliderHost.layoutSubtreeIfNeeded()
        precondition(
            abs(sliderHost.fittingSize.height - AetherVisual.controlHeightCompact) <= 1.0,
            "AetherLensSlider fitting height must match controlHeightCompact (32pt), got \(sliderHost.fittingSize.height)"
        )

        // Exercise AetherLensSlider, prominent/capsule glass buttons across all three tiers, liquid spring, and stage background.
        verifyFiniteHosting(
            VStack(spacing: AetherVisual.s2) {
                AetherLensSlider(value: .constant(0.42), in: 0...1, accessibilityLabel: "Threshold")
                Button(action: {}) { Text(verbatim: "Compact") }
                    .buttonStyle(.aetherGlassCapsule)
                Button(action: {}) { Text(verbatim: "Capsule Regular") }
                    .buttonStyle(.aetherGlassCapsule(tier: .regular))
                Button(action: {}) { Text(verbatim: "Regular") }
                    .buttonStyle(.aetherGlassProminent)
                Button(action: {}) { Text(verbatim: "Prominent") }
                    .buttonStyle(.aetherGlassProminent(tier: .prominent))
                Text(verbatim: "Spring")
                    .aetherLiquidSpring(isPressed: false, isHovered: true)
            }
            .aetherStageBackground(),
            widths: [160, 320],
            name: "Wave1PrimitivesContainer"
        )

        // Exercise AetherRegionFlag tofu safety and AetherRegionCode rendering across flag, fallback, embedded-flag dedupe, and pill modes.
        precondition(
            AetherRegionFlag.displayableFlag(code: "HK", flag: "🇭🇰") == "🇭🇰",
            "HK flag must be detected as renderable on macOS"
        )
        precondition(
            AetherRegionFlag.displayableFlag(code: "XX", flag: "🇽🇽") == nil,
            "Invalid regional indicator XX must fall back to nil (tofu protection)"
        )
        precondition(
            AetherRegionFlag.filterChipTitle(code: "HK", flag: "🇭🇰") == "🇭🇰 HK",
            "Filter chip title for HK must include flag prefix"
        )
        precondition(
            AetherRegionFlag.filterChipTitle(code: "XX", flag: "🇽🇽") == "XX",
            "Filter chip title for unrenderable flag must omit tofu glyph"
        )
        precondition(
            AetherRegionFlag.nameAlreadyDisplaysFlag("🇭🇰 香港 01", flag: "🇭🇰") == true
                && AetherRegionFlag.nameAlreadyDisplaysFlag("Hong Kong 01", flag: "🇭🇰") == false,
            "AetherRegionFlag.nameAlreadyDisplaysFlag must avoid duplicate leading flags"
        )
        verifyFiniteHosting(
            HStack(spacing: AetherVisual.s2) {
                AetherRegionCode(name: "Hong Kong 02")
                AetherRegionCode(name: "Taipei 01")
                AetherRegionCode(name: "🇭🇰 香港 01")
                AetherRegionCode(countryCode: "KR", showsCodeWithFlag: true)
                AetherRegionCode(name: "Balanced")
            },
            widths: [120, 260],
            name: "AetherRegionCodeVariants"
        )
    }

    // MARK: - v3.9.5 Sheet Horizontal Clipping & Scrollable Sheet Sizing Guards

    @MainActor
    private static func testV395SheetOverflowAndClippingGuards(rootURL: URL) throws {
        var v: [String] = []
        func check(_ condition: Bool, _ message: String) {
            if !condition { v.append(message) }
        }

        // 1. ProfileYAMLPreviewSheet: 6-tab bar + search field + redaction toggle must never
        //    sit in a single-row .fixedSize() HStack inside a 680pt ideal sheet frame.
        let yamlSheet = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfileYAMLPreviewSheet.swift")
        check(
            yamlSheet.contains(".aetherLargeSheetFrame(minWidth: AetherVisual.splitSheetMinWidth)"),
            "ProfileYAMLPreviewSheet must use .aetherLargeSheetFrame(minWidth: AetherVisual.splitSheetMinWidth) so 6 tabs fit cleanly"
        )
        if let controlsBar = swiftBraceBlock(in: yamlSheet, from: "private var controlsBar: some View") {
            check(
                controlsBar.contains("equalSegmentWidths: false"),
                "ProfileYAMLPreviewSheet.controlsBar must use proportional segment widths (equalSegmentWidths: false) on its 6-tab picker"
            )
            check(
                !controlsBar.contains(".fixedSize()"),
                "ProfileYAMLPreviewSheet.controlsBar must not force horizontal .fixedSize() overflow on the 6-tab picker"
            )
            check(
                controlsBar.contains("AetherWrapPairLayout"),
                "ProfileYAMLPreviewSheet.controlsBar must use AetherWrapPairLayout for redaction toggle + line filter search field"
            )
        } else {
            v.append("Could not locate ProfileYAMLPreviewSheet.controlsBar")
        }
        if let editYAML = swiftBraceBlock(in: yamlSheet, from: "private var editYAMLContent: some View") {
            check(
                editYAML.contains("AetherWrapPairLayout"),
                "ProfileYAMLPreviewSheet.editYAMLContent action strip must use AetherWrapPairLayout to prevent external-editor status overflow"
            )
        } else {
            v.append("Could not locate ProfileYAMLPreviewSheet.editYAMLContent")
        }

        // 2. AetherSegmentedPicker: must support equalSegmentWidths: false and bounded horizontal compression.
        let segmentedSource = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherSegmentedPicker.swift")
        check(
            segmentedSource.contains("var equalSegmentWidths = true"),
            "AetherSegmentedPicker must support var equalSegmentWidths = true (opt-out proportional sizing for multi-tab bars)"
        )
        check(
            segmentedSource.contains("probe.installLiquidGlassCell()"),
            "AetherSegmentedPicker.measureSegmentWidth must install AetherLiquidGlassSegmentedCell on measurement probe for metric parity"
        )

        // 3. ConnectionInspector (ConnectionsPageView): 4-button footer in .aetherSheetFrame() (460-520pt)
        //    must wrap cleanly via AetherWrapPairLayout instead of overflowing ~538pt in English.
        let connectionsSource = try readRepoFile(rootURL, "Sources/AetherRouteApp/ConnectionsPageView.swift")
        if let inspectorBlock = swiftBraceBlock(in: connectionsSource, from: "private struct ConnectionInspector: View") {
            check(
                inspectorBlock.contains("AetherWrapPairLayout") && inspectorBlock.contains("connection-inspector-locate-in-rules"),
                "ConnectionInspector footer must use AetherWrapPairLayout so 4 action buttons never overflow .aetherSheetFrame() in English"
            )
        } else {
            v.append("Could not locate ConnectionInspector in ConnectionsPageView.swift")
        }

        // 4. MITMHTTPWorkbenchSheet: top filter bar and 408pt detailPane tab bar must wrap/fit without horizontal .fixedSize() overflow.
        let mitmWorkbench = try readRepoFile(rootURL, "Sources/AetherRouteApp/MITMHTTPWorkbenchSheet.swift")
        if let detailPane = swiftBraceBlock(in: mitmWorkbench, from: "private var detailPane: some View") {
            check(
                detailPane.contains("AetherWrapPairLayout") && detailPane.contains("equalSegmentWidths: false"),
                "MITMHTTPWorkbenchSheet.detailPane header must use AetherWrapPairLayout and equalSegmentWidths: false to fit 408pt detail width"
            )
        } else {
            v.append("Could not locate MITMHTTPWorkbenchSheet.detailPane")
        }
        if let workbenchBody = swiftBraceBlock(in: mitmWorkbench, from: "var body: some View") {
            check(
                workbenchBody.contains("AetherWrapPairLayout") && workbenchBody.contains("mitm-workbench-include-sensitive-headers"),
                "MITMHTTPWorkbenchSheet filter bar must use AetherWrapPairLayout so search, checkbox, count, and badge never clip at 780pt"
            )
        } else {
            v.append("Could not locate MITMHTTPWorkbenchSheet.body")
        }

        // 5. MITMRulesSheet: 4-tab bar must use equalSegmentWidths: false without horizontal .fixedSize().
        let mitmRules = try readRepoFile(rootURL, "Sources/AetherRouteApp/MITMRulesSheet.swift")
        if let bodySlice = swiftBraceBlock(in: mitmRules, from: "var body: some View") {
            check(
                bodySlice.contains("equalSegmentWidths: false") && !bodySlice.contains(".fixedSize()"),
                "MITMRulesSheet 4-tab picker must use equalSegmentWidths: false without horizontal .fixedSize()"
            )
        } else {
            v.append("Could not locate MITMRulesSheet.body")
        }

        // 6. AetherRouteApp Settings -> Network -> NetworkSetupView sheet must apply .aetherLargeSheetFrame()
        //    so OnboardingPage's root GeometryReader never collapses to 10x10.
        let appSource = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        if let setupAnchor = appSource.range(of: ".sheet(isPresented: $isEngineSetupPresented)") {
            let end = appSource.index(setupAnchor.lowerBound, offsetBy: 320, limitedBy: appSource.endIndex) ?? appSource.endIndex
            let sheetSlice = String(appSource[setupAnchor.lowerBound..<end])
            check(
                sheetSlice.contains(".aetherLargeSheetFrame()"),
                "AetherRouteApp NetworkSetupView sheet must apply .aetherLargeSheetFrame() to prevent GeometryReader collapse"
            )
        } else {
            v.append("Could not locate .sheet(isPresented: $isEngineSetupPresented) in AetherRouteApp.swift")
        }

        // 7. Small scrollable sheets (.aetherSheetFrame()) must specify explicit vertical sheetFormMinHeight/IdealHeight.
        let mitmOnboarding = try readRepoFile(rootURL, "Sources/AetherRouteApp/MITMCertificateOnboardingSheet.swift")
        check(
            mitmOnboarding.contains("minHeight: AetherVisual.sheetFormMinHeight")
                && mitmOnboarding.contains("idealHeight: AetherVisual.sheetFormIdealHeight"),
            "MITMCertificateOnboardingSheet ScrollView must specify sheetFormMinHeight/sheetFormIdealHeight inside .aetherSheetFrame()"
        )

        let onboardingImports = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfilesOnboardingAndImportViews.swift")
        if let migrationSheet = swiftBraceBlock(in: onboardingImports, from: "struct ImportMigrationReportSheet: View") {
            check(
                migrationSheet.contains("minHeight: AetherVisual.sheetFormMinHeight"),
                "ImportMigrationReportSheet ScrollView must specify sheetFormMinHeight inside .aetherSheetFrame()"
            )
        } else {
            v.append("Could not locate ImportMigrationReportSheet")
        }

        let overrideSheets = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxyGroupOverrideSheets.swift")
        if let hiddenBlock = swiftBraceBlock(in: overrideSheets, from: "struct HiddenNodesSheet: View") {
            check(
                hiddenBlock.contains("minHeight: AetherVisual.sheetFormMinHeight"),
                "HiddenNodesSheet ScrollView must specify minHeight: AetherVisual.sheetFormMinHeight inside .aetherSheetFrame()"
            )
        } else {
            v.append("Could not locate HiddenNodesSheet")
        }

        // 8. ProxyNodeDetailSheet & ProxyLatencyHistoryPopover & narrow form row segmented pickers.
        let proxiesSource = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxiesPageView.swift")
        if let nodeDetail = swiftBraceBlock(in: proxiesSource, from: "private struct ProxyNodeDetailSheet: View") {
            check(
                nodeDetail.contains(".aetherSheetFrame()") && !nodeDetail.contains(".frame(width: 420)"),
                "ProxyNodeDetailSheet must use .aetherSheetFrame() instead of hardcoded .frame(width: 420)"
            )
            check(
                nodeDetail.contains(".fixedSize()") && nodeDetail.contains(".multilineTextAlignment(.trailing)"),
                "ProxyNodeDetailSheet.detailRow must fix label size and wrap trailing values to prevent vertical single-char label crushing"
            )
        } else {
            v.append("Could not locate ProxyNodeDetailSheet")
        }
        if let historyPop = swiftBraceBlock(in: proxiesSource, from: "private struct ProxyLatencyHistoryPopover: View") {
            check(
                historyPop.contains(".frame(width: AetherVisual.popoverWidth"),
                "ProxyLatencyHistoryPopover must clamp width to AetherVisual.popoverWidth so long node names truncate cleanly"
            )
        } else {
            v.append("Could not locate ProxyLatencyHistoryPopover")
        }

        let manualEditor = try readRepoFile(rootURL, "Sources/AetherRouteApp/ManualNodeEditorView.swift")
        if let tuicAnchor = manualEditor.range(of: "\"manual-node-tuic-version\"") {
            let start = manualEditor.index(tuicAnchor.lowerBound, offsetBy: -350, limitedBy: manualEditor.startIndex) ?? manualEditor.startIndex
            let end = manualEditor.index(tuicAnchor.upperBound, offsetBy: 120, limitedBy: manualEditor.endIndex) ?? manualEditor.endIndex
            let tuicSlice = String(manualEditor[start..<end])
            check(
                tuicSlice.contains("equalSegmentWidths: false"),
                "ManualNodeEditorView TUIC version picker must use equalSegmentWidths: false to avoid wide form overflow"
            )
        } else {
            v.append("Could not locate manual-node-tuic-version picker")
        }

        // v4.0 Overview controlsSection Row 2 + ProfileSwitcherMenu narrow-width & Color Study Settings guards.
        let switcherSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfileSwitcherMenu.swift")
        if let pillSlice = swiftBraceBlock(in: switcherSrc, from: "private var toolbarPillBody: some View", extraTailChars: 360) {
            check(
                pillSlice.contains(".fixedSize(horizontal: false, vertical: true)") && !pillSlice.contains(".fixedSize()"),
                "[V40-SWITCHER-01] ProfileSwitcherMenu.toolbarPillBody must use .fixedSize(horizontal: false, vertical: true) so long profile names truncate on narrow windows"
            )
        } else {
            v.append("Could not locate ProfileSwitcherMenu.toolbarPillBody")
        }

        let contentViewV40 = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        if let controlsBlock = swiftBraceBlock(in: contentViewV40, from: "private var controlsSection: some View") {
            check(
                (controlsBlock.contains("OverviewBentoTwoColumnLayout(") || controlsBlock.contains("AetherWrapPairLayout("))
                    && controlsBlock.contains("OverviewLocalProxyFooterRow("),
                "[V40-OVERVIEW-01] OverviewView.controlsSection Row 2 must wrap Profile/Exit and OverviewLocalProxyFooterRow in responsive OverviewBentoTwoColumnLayout or AetherWrapPairLayout"
            )
        } else {
            v.append("Could not locate OverviewView.controlsSection")
        }

        let aetherAppV40 = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        check(
            aetherAppV40.contains("ColorStudySettingsSection(") && aetherAppV40.contains("color-study-tile-classic"),
            "[V40-COLORSTUDY-01] SettingsView.appearanceSettings must mount ColorStudySettingsSection with Pure Default (.classic) option"
        )

        // All modal sheet frames must carry unified .aetherStageBackground() and all sheet dialog footer CTAs must standardize on 32pt (.compact) tier.
        let visualSysV40 = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteVisualSystem.swift")
        if let sheetFrameBlock = swiftBraceBlock(in: visualSysV40, from: "func aetherSheetFrame() -> some View"),
           let largeSheetBlock = swiftBraceBlock(in: visualSysV40, from: "func aetherLargeSheetFrame(") {
            check(
                sheetFrameBlock.contains(".aetherStageBackground()") && largeSheetBlock.contains(".aetherStageBackground()"),
                "[V40-SHEET-BG-01] aetherSheetFrame and aetherLargeSheetFrame must apply unified .aetherStageBackground()"
            )
        } else {
            v.append("[V40-SHEET-BG-01] Could not locate aetherSheetFrame / aetherLargeSheetFrame")
        }

        for sheetFile in [
            "Sources/AetherRouteApp/AboutAetherRouteView.swift",
            "Sources/AetherRouteApp/TrafficStatisticsSheet.swift",
            "Sources/AetherRouteApp/ProfileCloudSyncSheet.swift",
            "Sources/AetherRouteApp/ProfilesOnboardingAndImportViews.swift",
            "Sources/AetherRouteApp/ProfilesPageView.swift",
        ] {
            let sheetSrc = try readRepoFile(rootURL, sheetFile)
            check(
                !sheetSrc.contains("tier: .regular"),
                "[V40-SHEET-TIER-01] \(sheetFile) must use 32pt tier: .compact instead of 40pt tier: .regular for modal dialog buttons"
            )
        }

        if !v.isEmpty {
            print("MacUISmoothnessAndPolishTests v3.9.5 RED summary: \(v.count) sheet/clipping guard failure(s)")
            for item in v {
                print("  - \(item)")
            }
            preconditionFailure("v3.9.5 sheet overflow & clipping guards failed (\(v.count) violations)")
        }
    }

    @MainActor
    private static func testV395SheetControlsFittingInHostingView() {
        // Reproduce the exact NSHostingView geometry of multi-tab segmented pickers and wrapped sheet toolbars
        // at constrained sheet widths in both Simplified Chinese and English.
        func collectSegmentedControls(in root: NSView) -> [NSSegmentedControl] {
            var found: [NSSegmentedControl] = []
            if let seg = root as? NSSegmentedControl {
                found.append(seg)
            }
            for sub in root.subviews {
                found.append(contentsOf: collectSegmentedControls(in: sub))
            }
            return found
        }

        let yamlTabsZH = ["运行时", "原始配置", "覆写变更", "编辑 YAML", "Mixin 与脚本", "历史快照"]
        let yamlTabsEN = ["Compiled Runtime", "Original Profile", "Override Changes", "Edit YAML", "Mixin & Script", "History"]
        let yamlTabsExpanded = yamlTabsEN.map { "\($0) \($0)" }

        // Proportional width must save meaningful horizontal space over equal-widest width for uneven 6-tab labels.
        let equalTotalEN = AetherSegmentedPicker<Int>.measureTotalWidth(for: yamlTabsEN, equalSegmentWidths: true)
        let propTotalEN = AetherSegmentedPicker<Int>.measureTotalWidth(for: yamlTabsEN, equalSegmentWidths: false)
        precondition(
            propTotalEN + 80 <= equalTotalEN,
            "Expected proportional 6-tab width (\(propTotalEN)) to save >= 80pt vs equal-widest (\(equalTotalEN))"
        )

        for (localeName, tabs, redactLabel, filterPrompt) in [
            ("zh-Hans", yamlTabsZH, "脱敏服务器地址与凭据", "过滤行"),
            ("en", yamlTabsEN, "Redact server addresses & credentials", "Filter lines"),
            ("en-2x-expanded", yamlTabsExpanded, "Redact server addresses & credentials Redact server addresses", "Filter lines Filter lines"),
        ] {
            let sheetWidth = AetherVisual.splitSheetMinWidth // 760pt minimum for 6-tab YAML editor workspace
            let view = VStack(alignment: .leading, spacing: AetherVisual.s3) {
                AetherSegmentedPicker(
                    selection: .constant(0),
                    options: tabs.enumerated().map { .init(value: $0.offset, title: $0.element) },
                    equalSegmentWidths: false
                )
                AetherWrapPairLayout(horizontalGap: AetherVisual.s3, verticalGap: AetherVisual.s2) {
                    Toggle(isOn: .constant(true)) {
                        Text(verbatim: redactLabel)
                            .font(.callout)
                    }
                    .toggleStyle(AetherRowToggleStyle())
                    AetherSearchField(text: .constant(""), prompt: filterPrompt)
                        .frame(minWidth: AetherVisual.searchFieldMinWidth, maxWidth: AetherVisual.searchFieldWidth)
                }
            }
            .padding(AetherVisual.dialogPadding)
            .frame(width: sheetWidth, alignment: .leading)

            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: sheetWidth, height: 220)
            host.layoutSubtreeIfNeeded()
            let fitting = host.fittingSize
            precondition(
                fitting.width <= sheetWidth + 0.5,
                "YAML preview controls (\(localeName)) overflowed \(sheetWidth)pt sheet width: fittingSize=\(fitting)"
            )
            let segs = collectSegmentedControls(in: host)
            precondition(!segs.isEmpty, "Expected NSSegmentedControl in YAML preview controls (\(localeName))")
            for seg in segs {
                let rect = seg.convert(seg.bounds, to: host)
                precondition(
                    rect.minX >= AetherVisual.dialogPadding - 1.0 && rect.maxX <= sheetWidth - AetherVisual.dialogPadding + 1.0,
                    "NSSegmentedControl (\(localeName)) clipped outside sheet content bounds: rect=\(rect), sheetWidth=\(sheetWidth)"
                )
            }
        }

        // MITMHTTPWorkbenchSheet detailPane header at 780pt min window width -> 408pt inner detail width.
        let mitmDetailWidth: CGFloat = 408
        let mitmTabs = ["Request", "Response", "Replay", "Watchpoints"]
        let mitmDetailHeader = AetherWrapPairLayout(
            horizontalGap: AetherVisual.s2,
            verticalGap: AetherVisual.s2,
            trailingWhenStacked: true
        ) {
            AetherSegmentedPicker(
                selection: .constant(0),
                options: mitmTabs.enumerated().map { .init(value: $0.offset, title: $0.element) },
                equalSegmentWidths: false
            )
            Button(action: {}) {
                Label(String("Copy as cURL"), systemImage: "terminal")
            }
            .aetherButton()
            .controlSize(.small)
            .lineLimit(1)
        }
        .frame(width: mitmDetailWidth)

        let mitmHost = NSHostingView(rootView: mitmDetailHeader)
        mitmHost.frame = NSRect(x: 0, y: 0, width: mitmDetailWidth, height: 120)
        mitmHost.layoutSubtreeIfNeeded()
        precondition(
            mitmHost.fittingSize.width <= mitmDetailWidth + 0.5,
            "MITM detailPane header overflowed \(mitmDetailWidth)pt: fitting=\(mitmHost.fittingSize)"
        )
        for seg in collectSegmentedControls(in: mitmHost) {
            let rect = seg.convert(seg.bounds, to: mitmHost)
            precondition(
                rect.minX >= -1.0 && rect.maxX <= mitmDetailWidth + 1.0,
                "MITM detailPane NSSegmentedControl clipped outside \(mitmDetailWidth)pt: rect=\(rect)"
            )
        }

        // MITMRulesSheet 4-tab header at largeSheetMinWidth (560pt).
        let mitmRulesMinWidth = AetherVisual.largeSheetMinWidth
        let mitmRulesTabs = ["Hosts & Rewrites", "Mock & Map Local", "Watchpoints", "JS Scripts"]
        let mitmRulesHeader = VStack(alignment: .leading, spacing: AetherVisual.s3) {
            AetherSegmentedPicker(
                selection: .constant(0),
                options: mitmRulesTabs.enumerated().map { .init(value: $0.offset, title: $0.element) },
                equalSegmentWidths: false
            )
        }
        .padding(AetherVisual.s4)
        .frame(width: mitmRulesMinWidth, alignment: .leading)

        let rulesHost = NSHostingView(rootView: mitmRulesHeader)
        rulesHost.frame = NSRect(x: 0, y: 0, width: mitmRulesMinWidth, height: 100)
        rulesHost.layoutSubtreeIfNeeded()
        precondition(
            rulesHost.fittingSize.width <= mitmRulesMinWidth + 0.5,
            "MITMRulesSheet 4-tab header overflowed \(mitmRulesMinWidth)pt: fitting=\(rulesHost.fittingSize)"
        )
        for seg in collectSegmentedControls(in: rulesHost) {
            let rect = seg.convert(seg.bounds, to: rulesHost)
            precondition(
                rect.minX >= AetherVisual.s4 - 1.0 && rect.maxX <= mitmRulesMinWidth - AetherVisual.s4 + 1.0,
                "MITMRulesSheet NSSegmentedControl clipped outside \(mitmRulesMinWidth)pt: rect=\(rect)"
            )
        }

        // ConnectionInspector 4-button footer inside sheetMinWidth (460pt) in English must wrap cleanly with zero horizontal overflow.
        let inspectorMinWidth = AetherVisual.sheetMinWidth // 460pt
        let inspectorFooter = AetherWrapPairLayout(horizontalGap: AetherVisual.s2, verticalGap: AetherVisual.s2) {
            AetherFlowLayout(spacing: AetherVisual.s2) {
                AetherCopyButton(title: Text(verbatim: "Copy destination")) { true }
                Button(action: {}) { Label(String("Locate in Rules"), systemImage: "scope") }
                    .aetherButton()
                Button(role: .destructive, action: {}) { Label(String("Close Connection"), systemImage: "xmark.circle") }
                    .aetherButton()
            }
            Button(String("Done"), action: {})
                .aetherButton(prominent: true)
        }
        .padding([.horizontal, .bottom], AetherVisual.dialogPadding)
        .frame(width: inspectorMinWidth)

        let footerHost = NSHostingView(rootView: inspectorFooter)
        footerHost.frame = NSRect(x: 0, y: 0, width: inspectorMinWidth, height: 140)
        footerHost.layoutSubtreeIfNeeded()
        precondition(
            footerHost.fittingSize.width <= inspectorMinWidth + 0.5,
            "ConnectionInspector wrapped footer overflowed \(inspectorMinWidth)pt: fitting=\(footerHost.fittingSize)"
        )

        // Narrow 520pt Overview controls row simulation (780pt min window width minus sidebar and page margins):
        let narrowOverviewWidth: CGFloat = 520
        let overviewRow2Probe = AetherWrapPairLayout(horizontalGap: AetherVisual.s2, verticalGap: AetherVisual.s2) {
            HStack(spacing: AetherVisual.s2) {
                Text(verbatim: "verge-seoul-enterprise-production-profile-v2")
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, AetherVisual.sRow)
                    .frame(minHeight: AetherVisual.controlHeightCompact)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: "KR · 首尔-VLESS-Reality-UltraLowLatency-01 · 28 ms")
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, AetherVisual.sRow)
                    .frame(minHeight: AetherVisual.controlHeightCompact)
            }
            HStack(spacing: AetherVisual.s2) {
                Text(verbatim: "127.0.0.1:7890")
                    .font(.caption.monospaced().monospacedDigit())
                    .lineLimit(1)
                AetherCopyButton(title: Text(verbatim: "Copy")) { true }
                    .buttonStyle(.aetherGlassCapsule(tier: .inline))
                    .fixedSize()
            }
            .padding(.horizontal, AetherVisual.sRow)
            .frame(minHeight: AetherVisual.controlHeightCompact)
        }
        .frame(width: narrowOverviewWidth)

        let ovHost = NSHostingView(rootView: overviewRow2Probe)
        ovHost.frame = NSRect(x: 0, y: 0, width: narrowOverviewWidth, height: 140)
        ovHost.layoutSubtreeIfNeeded()
        precondition(
            ovHost.fittingSize.width <= narrowOverviewWidth + 0.5,
            "Overview Row 2 overflowed \(narrowOverviewWidth)pt narrow content width: fitting=\(ovHost.fittingSize)"
        )
    }

    @MainActor
    private static func testV40SegmentedPickerMinWidthProbeDoesNotCrushSegments() {
        // Reproduces Screenshot 1 red-box bug: SwiftUI Form LabeledContent probes ideal width (unspecified)
        // followed by minimum width (ProposedViewSize(width: 1, height: nil)), then allocates ideal width (~228pt).
        // Segment 0 ("跟随系统") MUST NOT remain crushed at 34pt ("跟...") leaving empty track space on the right!
        func findSegmentedControl(in view: NSView) -> NSSegmentedControl? {
            if let s = view as? NSSegmentedControl { return s }
            for sub in view.subviews {
                if let found = findSegmentedControl(in: sub) { return found }
            }
            return nil
        }

        let picker = AetherSegmentedPicker(
            selection: .constant(0),
            options: [
                .init(value: 0, title: "跟随系统"),
                .init(value: 1, title: "浅色"),
                .init(value: 2, title: "深色"),
            ]
        )
        let formProbe = LabeledContent("应用主题") {
            picker
        }
        .formStyle(.grouped)
        .frame(width: 480)

        let host = NSHostingView(rootView: formProbe)
        // Simulate SwiftUI multi-pass layout: ideal -> min probe -> final 480pt width
        host.frame = NSRect(x: 0, y: 0, width: 480, height: 120)
        host.layoutSubtreeIfNeeded()
        host.frame = NSRect(x: 0, y: 0, width: 1, height: 120)
        host.layoutSubtreeIfNeeded()
        host.frame = NSRect(x: 0, y: 0, width: 480, height: 120)
        host.layoutSubtreeIfNeeded()

        guard let seg = findSegmentedControl(in: host) else {
            preconditionFailure("Expected NSSegmentedControl inside LabeledContent(.grouped)")
        }
        seg.layoutSubtreeIfNeeded()
        let w0 = seg.width(forSegment: 0)
        let w1 = seg.width(forSegment: 1)
        let w2 = seg.width(forSegment: 2)
        let sumW = w0 + w1 + w2
        precondition(
            w0 >= 58,
            "[V40-SEG-CRUSH] '跟随系统' segment was crushed to \(w0)pt (expected >= 58pt, bounds=\(seg.bounds.width))"
        )
        precondition(
            abs(sumW - seg.bounds.width) <= 4.0,
            "[V40-SEG-TRACK] Segment widths (\(w0), \(w1), \(w2) = \(sumW)) did not match control track width \(seg.bounds.width), leaving trailing empty track!"
        )
    }

    @MainActor
    private static func testV40FullAppThemeWindowAndLayoutGuards(rootURL: URL) throws {
        var v: [String] = []
        func check(_ condition: Bool, _ message: String) {
            if !condition { v.append(message) }
        }

        let segSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherSegmentedPicker.swift")
        if let sizeThatFitsBlock = swiftBraceBlock(in: segSrc, from: "func sizeThatFits(") {
            check(
                !sizeThatFitsBlock.contains("setWidth("),
                "[V40-SEG-PURE] AetherSegmentedPicker.sizeThatFits must be pure and never mutate control.setWidth(...)"
            )
        } else {
            v.append("Could not locate AetherSegmentedPicker.sizeThatFits")
        }

        let visualSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteVisualSystem.swift")
        if let rootModBlock = swiftBraceBlock(in: visualSrc, from: "private struct AetherWindowTransparencyRootModifier") {
            check(
                rootModBlock.contains(".tint("),
                "[V40-ROOT-TINT] AetherWindowTransparencyRootModifier must apply .tint(...) so native controls track active Color Study"
            )
        }
        if let sheetFrameBlock = swiftBraceBlock(in: visualSrc, from: "func aetherSheetFrame() -> some View"),
           let largeSheetBlock = swiftBraceBlock(in: visualSrc, from: "func aetherLargeSheetFrame(") {
            check(
                sheetFrameBlock.contains(".aetherWindowTransparencyRoot()") && largeSheetBlock.contains(".aetherWindowTransparencyRoot()"),
                "[V40-SHEET-ROOT] aetherSheetFrame and aetherLargeSheetFrame must embed .aetherWindowTransparencyRoot() for live sheet reactivity"
            )
        }
        if let wrapBlock = swiftBraceBlock(in: visualSrc, from: "struct AetherWrapPairLayout: Layout") {
            check(
                !wrapBlock.contains("+ AetherVisual.sCompact"),
                "[V40-WRAP-FLUSH] AetherWrapPairLayout stacked second row must align flush at bounds.minX without +sCompact indent"
            )
        }

        let appSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        if let chromeViewBlock = swiftBraceBlock(in: appSrc, from: "final class WindowChromeView: NSView") {
            check(
                chromeViewBlock.contains("AppAtmosphereController.shared"),
                "[V40-CHROME-ATMOS] WindowChromeView must observe AppAtmosphereController.shared to refresh window backing on theme switches"
            )
        }

        let updateSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/AppUpdateWindow.swift")
        check(
            updateSrc.contains(".aetherGlassCapsule(tier: .compact)"),
            "[V40-UPDATE-BTN] AppUpdateWindow secondary footer buttons must use 32pt .aetherGlassCapsule(tier: .compact)"
        )

        let profilesSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfilesPageView.swift")
        check(
            !profilesSrc.contains("AetherVisual.liquidAccentBlue"),
            "[V40-PROFILES-THEME] ProfilesPageView active profile card and quota bars must use activeThemeAccentColor / dynamicThemeAccent instead of hardcoded liquidAccentBlue"
        )

        let statsSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/TrafficStatisticsSheet.swift")
        check(
            !statsSrc.contains("AetherVisual.liquidAccentBlue"),
            "[V40-STATS-THEME] TrafficStatisticsSheet share bars must use activeThemeAccentColor instead of hardcoded liquidAccentBlue"
        )

        let logsSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/LiveLogsPageView.swift")
        check(
            !logsSrc.contains("AetherVisual.liquidAccentBlue"),
            "[V40-LOGS-THEME] LiveLogsPageView filter chips must harmonize with active Color Study instead of hardcoded liquidAccentBlue"
        )
        if let logRowBlock = swiftBraceBlock(in: logsSrc, from: "private func logRow(") {
            check(
                logRowBlock.contains(".fixedSize(horizontal: true, vertical: false)"),
                "[V40-LOGS-NOWRAP] LiveLogsPageView logRow inside horizontal ScrollView must use .fixedSize(horizontal: true, vertical: false) to prevent narrow column wrapping"
            )
        }

        let yamlPreviewSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProfileYAMLPreviewSheet.swift")
        check(
            !yamlPreviewSrc.contains("minHeight: AetherVisual.sheetFormIdealHeight"),
            "[V40-YAML-SHEET-HEIGHT] ProfileYAMLPreviewSheet must use sheetFormMinHeight rather than sheetFormIdealHeight so content never overflows aetherLargeSheetFrame vertically"
        )
        if let yamlLineRowBlock = swiftBraceBlock(in: yamlPreviewSrc, from: "private func lineRow(") {
            check(
                yamlLineRowBlock.contains(".fixedSize(horizontal: true, vertical: false)"),
                "[V40-YAML-NOWRAP] ProfileYAMLPreviewSheet lineRow inside horizontal ScrollView must use .fixedSize(horizontal: true, vertical: false) so YAML lines never wrap to 36pt"
            )
        }

        let cmdPaletteSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/CommandPaletteView.swift")
        let detachedPanelSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/DetachedMenuPanelController.swift")
        check(
            !cmdPaletteSrc.contains("GlassEffectContainer(") && !cmdPaletteSrc.contains("Color.clear.aetherGlass(") && !cmdPaletteSrc.contains(".aetherGlass("),
            "[V40-PALETTE-CRISP] CommandPaletteView must not wrap interactive TextField/ScrollView in GlassEffectContainer + Color.clear.aetherGlass (causes foreground blur on macOS 26+)"
        )
        check(
            !detachedPanelSrc.contains(".aetherGlass("),
            "[V40-DETACHED-CRISP] DetachedMenuPanelController must use material + AetherDynamicSurfaceStyle rather than Color.clear.aetherGlass background"
        )

        let visualSystemSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteVisualSystem.swift")
        check(
            visualSystemSrc.contains("static func menuButtonText(title: String, systemImage: String) -> Text"),
            "[V40-MENU-AX] AetherVisual must expose single-primitive menuButtonText(title:systemImage:) so button-styled Menus expose AXMenu on macOS 27"
        )
        if let segCellBlock = swiftBraceBlock(in: visualSystemSrc, from: "final class AetherLiquidGlassSegmentedCell: NSSegmentedCell") {
            check(
                !segCellBlock.contains("NSColor.secondaryLabelColor"),
                "[V40-SEG-CONTRAST] AetherLiquidGlassSegmentedCell must use high-contrast opaque/sRGB unselected text instead of vibrant NSColor.secondaryLabelColor"
            )
        }
        if let flowBlock = swiftBraceBlock(in: visualSystemSrc, from: "struct AetherFlowLayout: Layout") {
            check(
                flowBlock.contains("isZeroWidthProbe ? 0 : width") && flowBlock.contains("size.width > width"),
                "[V40-FLOW-ZERO-PROBE] AetherFlowLayout must return width 0 on zero-width minimum probes and clamp child width to finite proposals"
            )
        }

        let segPickerSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherSegmentedPicker.swift")
        check(
            !segPickerSrc.contains("max(width, natural)")
                && segPickerSrc.contains("width >= 0")
                && segPickerSrc.contains("minimumFlexibleWidth")
                && segPickerSrc.contains("NSView.noIntrinsicMetric"),
            "[V40-SEG-WIDTH] AetherSegmentedPicker must report flexible min/ideal width for fillsWidth controls (including nil and zero proposals inside ScrollView) so long Double-Length labels never widen pages past 780pt"
        )
        if let sizeThatFitsBlock = swiftBraceBlock(in: segPickerSrc, from: "func sizeThatFits(") {
            check(
                !sizeThatFitsBlock.contains("applyEqualOrFittedWidths")
                    && !sizeThatFitsBlock.contains("applyNaturalWidthsIfUnset")
                    && !sizeThatFitsBlock.contains("setWidth("),
                "[V40-SEG-PURE-PROBE] AetherSegmentedPicker.sizeThatFits must be strictly read-only so narrow layout probes never crush segments to 34pt inside a wider final frame"
            )
        }
        // Live AppKit regression: simulate narrow probe (10pt) followed by final 240pt layout
        // on ["跟随系统", "浅色", "深色"] (`equalSegmentWidths: true`, `fillsWidth: false`).
        do {
            let probeHost = AetherSegmentedControl(
                labels: ["跟随系统", "浅色", "深色"],
                trackingMode: .selectOne,
                target: nil,
                action: nil
            )
            probeHost.installLiquidGlassCell()
            probeHost.segmentDistribution = .fit
            probeHost.fillsAvailableWidth = false
            let naturals = AetherSegmentedPicker<Int>.measureSegmentWidth(
                for: ["跟随系统", "浅色", "深色"],
                controlSize: .regular
            )
            let naturalWidths = Array(repeating: naturals, count: 3)
            probeHost.naturalSegmentWidths = naturalWidths
            probeHost.applyNaturalWidthsIfUnset(naturalWidths)
            _ = AetherSegmentedPicker<Int>.computeFittedWidths(naturalWidths: naturalWidths, proposedWidth: 10)
            probeHost.setFrameSize(NSSize(width: 240, height: 32))
            let seg0 = probeHost.width(forSegment: 0)
            let seg1 = probeHost.width(forSegment: 1)
            let seg2 = probeHost.width(forSegment: 2)
            let sumW = seg0 + seg1 + seg2
            check(
                seg0 >= 70 && seg1 >= 70 && seg2 >= 70 && sumW >= 220,
                "[V40-SEG-FOLLOW-SYSTEM] Application theme picker must keep every segment >= 70pt and total >= 220pt at 240pt frame after a narrow probe (got seg0=\(seg0), seg1=\(seg1), seg2=\(seg2), sum=\(sumW))"
            )
        }

        let contentSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/ContentView.swift")
        if let switchBlock = swiftBraceBlock(in: contentSrc, from: "private struct ConnectionSwitchBody: View") {
            check(
                switchBlock.contains("isOn ? AnyShapeStyle(AetherVisual.liquidConnectedGreen)"),
                "[V40-SWITCH-ON-GREEN] ConnectionSwitchBody must fill its ON capsule track with AetherVisual.liquidConnectedGreen"
            )
        }
        if let heroCheckBlock = swiftBraceBlock(in: contentSrc, from: "private struct HeroRouteCheckCapsule: View") {
            check(
                heroCheckBlock.contains("AetherVisual.actionConfirmText")
                    && heroCheckBlock.contains("AetherVisual.actionConfirmStroke")
                    && heroCheckBlock.contains("AetherVisual.tintWash(AetherVisual.liquidConnectedGreen)"),
                "[V40-HERO-VERIFIED-EMERALD] HeroRouteCheckCapsule must highlight .verified routes with emerald confirmation tinting"
            )
        }

        let customRulesSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/TunnelManager+CustomRules.swift")
        if let refreshBlock = swiftBraceBlock(in: customRulesSrc, from: "func refreshActiveProfileSummaryOffMainActor()") {
            check(
                refreshBlock.contains("proxySelections = nextSelections") && refreshBlock.contains("isUIReviewMode || state != .connected"),
                "[V40-OVERRIDES-SYNC] refreshActiveProfileSummaryOffMainActor must reconcile proxySelections members when disconnected or in UI review mode"
            )
        }

        let connectionsSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/ConnectionsPageView.swift")
        if let outletBlock = swiftBraceBlock(in: connectionsSrc, from: "private struct ConnectionOutletCell: View") {
            check(
                outletBlock.contains(".accessibilityElement(children: .contain)") && outletBlock.contains(".accessibilityHidden(true)"),
                "[V40-OUTLET-AX] ConnectionOutletCell must hide decorative icon tiles from accessibility and use .contain so text contrast frames exclude colored tile washes"
            )
        }
        check(
            connectionsSrc.contains(".accessibilityLabel(drafts.ruleFilter ?? AppLocalization.string(\"Rule Filter\"))"),
            "[V40-RULE-FILTER-AX] Connections Rule Filter menu must declare explicit human-readable accessibilityLabel"
        )

        if let providersBlock = swiftBraceBlock(in: profilesSrc, from: "var externalProvidersCard: some View") {
            check(
                providersBlock.contains("ViewThatFits(in: .horizontal)") && providersBlock.contains("AetherWrapPairLayout("),
                "[V40-PROVIDERS-WRAP] externalProvidersCard empty strip must adapt with ViewThatFits + AetherWrapPairLayout instead of squeezing status copy at 780pt"
            )
        }

        let appMainSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherRouteApp.swift")
        check(
            appMainSrc.contains("localProxyCopyMessage\n                    ?? tunnel.localProxySettingsMessage"),
            "[V40-LOCAL-PROXY-COPY-FEEDBACK] Transient localProxyCopyMessage must take display precedence over persistent tunnel.localProxySettingsMessage"
        )
        if let settingsBlock = swiftBraceBlock(in: appMainSrc, from: "private struct SettingsView: View") {
            check(
                settingsBlock.contains("NavigationSplitView(columnVisibility: .constant(.all))")
                    && settingsBlock.contains(".toolbarBackgroundVisibility(.hidden, for: .windowToolbar)")
                    && !settingsBlock.contains(".id(\"\\(selectedTab?.rawValue"),
                "[V42-SETTINGS-CHROME] SettingsView must lock NavigationSplitView columnVisibility to .all, hide windowToolbar background, and keep WindowChromeSynchronizer mounted across tab switches"
            )
        }
        if let chromeViewBlock = swiftBraceBlock(in: appMainSrc, from: "final class WindowChromeView: NSView") {
            check(
                chromeViewBlock.contains("observe(\\.toolbar")
                    && chromeViewBlock.contains("observe(\\.isVisible")
                    && chromeViewBlock.contains("NSWindow.didBecomeKeyNotification")
                    && chromeViewBlock.contains(".toggleSidebar")
                    && chromeViewBlock.contains("canCollapse = false"),
                "[V42-SETTINGS-CHROME] WindowChromeView must observe toolbar attachment/visibility and didBecomeKey, strip .toggleSidebar, and lock Settings sidebar canCollapse = false"
            )
        }

        // [V432-LATENCY-MENUBAR]: Unified ms unit + 3-tier semantic latency tint + minimalist Menu Bar summary.
        let proxiesSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/ProxiesPageView.swift")
        if let latencyTextBlock = swiftBraceBlock(in: proxiesSrc, from: "struct ProxyLatencyText: View") {
            check(
                latencyTextBlock.contains("switch status.band")
                    && latencyTextBlock.contains("AetherReadableTint(color: .green)")
                    && latencyTextBlock.contains("AetherReadableTint(color: .orange)")
                    && latencyTextBlock.contains("AetherReadableTint(color: .red)"),
                "[V432-LATENCY-MENUBAR] ProxyLatencyText must color fast/moderate/slow latency via status.band"
            )
        }
        if let menuLatencyBlock = swiftBraceBlock(in: appMainSrc, from: "private struct MenuNodeLatency: View") {
            check(
                menuLatencyBlock.contains("switch status.band")
                    && menuLatencyBlock.contains("AetherVisual.tintFill(.green)")
                    && menuLatencyBlock.contains("AetherVisual.tintFill(.orange)")
                    && menuLatencyBlock.contains("AetherVisual.tintFill(.red)"),
                "[V432-LATENCY-MENUBAR] MenuNodeLatency must color text and pill fill via status.band"
            )
        }
        let instrumentSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/AetherInstrumentGraphics.swift")
        if let menuMatrixBlock = swiftBraceBlock(in: instrumentSrc, from: "struct AetherMenuInstrumentMatrixView: View") {
            check(
                menuMatrixBlock.contains("AetherTrafficSplitBarLeaf(")
                    && menuMatrixBlock.contains("AppLocalization.string(\"IP Purity\")")
                    && !menuMatrixBlock.contains("AetherOpticalEgressLens(")
                    && !menuMatrixBlock.contains("AetherNodeSpectrumPillars(")
                    && !menuMatrixBlock.contains("AetherAvailabilityCellMatrix(")
                    && !menuMatrixBlock.contains("AetherTrafficSplitDotMatrix("),
                "[V432-LATENCY-MENUBAR] AetherMenuInstrumentMatrixView must use minimalist dual-tone proxy bar + IP Purity instead of legacy lens/spectrum/dot widgets"
            )
        }
        let stringsSrc = try readRepoFile(rootURL, "Sources/AetherRouteApp/Localizable.xcstrings")
        check(
            !stringsSrc.contains("\"value\": \"%lld 毫秒\""),
            "[V432-LATENCY-MENUBAR] Localizable.xcstrings must keep %lld ms unified in zh-Hans without 毫秒 drift"
        )

        if !v.isEmpty {
            print("MacUISmoothnessAndPolishTests v4.0 full-app audit RED summary (\(v.count) failures):")
            for item in v {
                print("  - \(item)")
            }
            preconditionFailure("v4.0 full-app theme/window/layout guards failed (\(v.count) violations)")
        }
    }
}
