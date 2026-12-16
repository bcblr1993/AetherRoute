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
    case overview, proxies, profiles, connections, rules, dns, logs
    var id: Self { self }
    var title: String { rawValue.capitalized }
    var subtitle: String { rawValue }
    var symbol: String { "globe" }
    var tileColor: Color { .blue }
}

@main
struct AtmosphereTests {
    @MainActor
    static func main() throws {
        NSApplication.shared.finishLaunching()
        let rootURL = resolveRepoRoot()

        try testFlightScenes(root: rootURL)
        testAtmosphereStyleCatalog()
        testAtmosphereControllerPersistenceAndFallback()
        testAtmospherePalettesAndGeometryRenderAcrossModes()
        try testAtmosphereSourceAndLayoutGuards(rootURL: rootURL)
        testWindowTransparencyPersistenceAndFallback()
        testWindowTransparencyOpticalCurvesMonotonicity()
        try testWindowTransparencySourceAndLayoutGuards(rootURL: rootURL)

        print("All AtmosphereTests passed.")
    }

    @MainActor
    private static func testFlightScenes(root: URL) throws {
        let app = root.appendingPathComponent("Sources/AetherRouteApp")
        for file in ["ContentView.swift", "AetherAtmosphereView.swift", "AetherRouteApp.swift"] {
            let source = try String(contentsOf: app.appendingPathComponent(file), encoding: .utf8)
            precondition(source.contains("AtmosphereLandscape("), "Missing theme landscape in \(file)")
        }
        let content = try String(contentsOf: app.appendingPathComponent("ContentView.swift"), encoding: .utf8)
        precondition(content.contains("overview-connected-outlet") && content.contains("overview-status-title"),
                     "Connected outlet and connection status must be distinct elements")
        for scheme in [ColorScheme.light, .dark] {
            var images = Set<Data>()
            for style in AppAtmosphereStyle.allCases {
                let view = AtmosphereLandscape(style: style, intensity: 1, compact: true)
                    .frame(width: 280, height: 78)
                    .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: view)
                guard let image = renderer.nsImage, let data = image.tiffRepresentation else {
                    preconditionFailure("Cannot render \(style)")
                }
                precondition(images.insert(data).inserted, "Duplicate theme artwork: \(style)")
            }
        }
    }

    private static func resolveRepoRoot() -> URL {
        if let envRoot = ProcessInfo.processInfo.environment["AETHERROUTE_REPO_ROOT"] {
            return URL(fileURLWithPath: envRoot, isDirectory: true)
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    }

    private static func testAtmosphereStyleCatalog() {
        let expected: [AppAtmosphereStyle] = [.winter, .prism, .caustics, .aurora, .rain, .aether, .amber, .none]
        precondition(
            AppAtmosphereStyle.allCases == expected,
            "Unexpected AppAtmosphereStyle cases: \(AppAtmosphereStyle.allCases)"
        )
        precondition(
            AppAtmosphereStyle.defaultStyle == .none,
            "Default atmosphere style must be .none"
        )
        for style in AppAtmosphereStyle.allCases {
            precondition(
                style.isVisible == (style != .none),
                "isVisible mismatch for \(style.rawValue)"
            )
            precondition(
                !style.localizedTitle.isEmpty,
                "localizedTitle must be non-empty for \(style.rawValue)"
            )
            precondition(
                !style.localizedSubtitle.isEmpty,
                "localizedSubtitle must be non-empty for \(style.rawValue)"
            )
            precondition(
                NSImage(systemSymbolName: style.symbolName, accessibilityDescription: nil) != nil,
                "Invalid SF Symbol \(style.symbolName) for \(style.rawValue)"
            )
        }
    }

    @MainActor
    private static func testAtmosphereControllerPersistenceAndFallback() {
        let suite = "com.aetherroute.test.atmosphere"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            let plistURL = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Preferences/\(suite).plist")
            try? FileManager.default.removeItem(at: plistURL)
        }

        let initial = AppAtmosphereController(defaults: defaults)
        precondition(initial.style == .none, "Fresh controller must default to .none")

        for style in AppAtmosphereStyle.allCases {
            initial.select(style)
            precondition(initial.style == style, "select(\(style.rawValue)) did not update style")
            let reloaded = AppAtmosphereController(defaults: defaults)
            precondition(reloaded.style == style, "Persisted style did not reload as \(style.rawValue)")
        }

        defaults.set("nonexistent-theme-xyz", forKey: AppAtmosphereController.storageKey)
        let fallback = AppAtmosphereController(defaults: defaults)
        precondition(fallback.style == .none, "Unknown persisted value must fall back to .none")

        defaults.set("firefly", forKey: AppAtmosphereController.storageKey)
        let migrated = AppAtmosphereController(defaults: defaults)
        precondition(migrated.style == .amber, "Legacy 'firefly' persisted value must migrate cleanly to .amber")

        precondition(
            AppAtmosphereController.intensityRange == 0.35...1.0,
            "intensityRange must be 0.35...1.0"
        )
        precondition(
            abs(initial.intensity - 1.0) < 0.001,
            "Fresh controller intensity must default to 1.0"
        )
        initial.setIntensity(0.65)
        precondition(
            abs(initial.intensity - 0.65) < 0.001,
            "setIntensity(0.65) must update intensity"
        )
        let reloadedIntensity = AppAtmosphereController(defaults: defaults)
        precondition(
            abs(reloadedIntensity.intensity - 0.65) < 0.001,
            "Persisted intensity must reload as 0.65"
        )
        initial.setIntensity(0.05)
        precondition(
            abs(initial.intensity - 0.35) < 0.001,
            "Out-of-range low intensity must clamp to 0.35"
        )
        initial.setIntensity(2.5)
        precondition(
            abs(initial.intensity - 1.0) < 0.001,
            "Out-of-range high intensity must clamp to 1.0"
        )
        defaults.set(0.12, forKey: AppAtmosphereController.intensityStorageKey)
        let clampedStored = AppAtmosphereController(defaults: defaults)
        precondition(
            abs(clampedStored.intensity - 0.35) < 0.001,
            "Stored out-of-range intensity must clamp on load"
        )
        defaults.set("invalid", forKey: AppAtmosphereController.intensityStorageKey)
        let invalidStored = AppAtmosphereController(defaults: defaults)
        precondition(
            abs(invalidStored.intensity - 1.0) < 0.001,
            "Invalid persisted intensity must fall back to 1.0"
        )
    }

    private static func resolveSRGB(_ color: Color, appearanceName: NSAppearance.Name) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        let appearance = NSAppearance(named: appearanceName)
        var resolved = NSColor.clear
        appearance?.performAsCurrentDrawingAppearance {
            resolved = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.clear
        }
        return (resolved.redComponent, resolved.greenComponent, resolved.blueComponent, resolved.alphaComponent)
    }

    @MainActor
    private static func testAtmospherePalettesAndGeometryRenderAcrossModes() {
        @MainActor
        func verifyFiniteHosting<Content: View>(_ view: Content, widths: [CGFloat], height: CGFloat, name: String) {
            for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                let host = NSHostingView(rootView: view)
                host.appearance = NSAppearance(named: appearanceName)
                for width in widths {
                    host.frame = NSRect(x: 0, y: 0, width: width, height: height)
                    host.layoutSubtreeIfNeeded()
                    let fitting = host.fittingSize
                    precondition(
                        fitting.width.isFinite && fitting.height.isFinite && fitting.width >= 0 && fitting.height >= 0,
                        "\(name) (\(appearanceName.rawValue)) produced invalid fitting size \(fitting) at width \(width)"
                    )
                }
            }
        }

        let lightGlass = resolveSRGB(AetherVisual.glassPanelFill, appearanceName: .aqua)
        precondition(
            (0.58...0.72).contains(lightGlass.a),
            "glassPanelFill light alpha must be translucent (~0.64), got \(lightGlass.a)"
        )
        let darkGlass = resolveSRGB(AetherVisual.glassPanelFill, appearanceName: .darkAqua)
        precondition(
            (0.40...0.56).contains(darkGlass.a),
            "glassPanelFill dark alpha must be translucent (~0.46), got \(darkGlass.a)"
        )
        let lightHoverGlass = resolveSRGB(AetherVisual.glassPanelHoverFill, appearanceName: .aqua)
        precondition(
            (0.72...0.86).contains(lightHoverGlass.a) && lightHoverGlass.a > lightGlass.a,
            "glassPanelHoverFill light alpha must lift above glassPanelFill (~0.78), got \(lightHoverGlass.a)"
        )
        let darkHoverGlass = resolveSRGB(AetherVisual.glassPanelHoverFill, appearanceName: .darkAqua)
        precondition(
            (0.54...0.70).contains(darkHoverGlass.a) && darkHoverGlass.a > darkGlass.a,
            "glassPanelHoverFill dark alpha must lift above glassPanelFill (~0.60), got \(darkHoverGlass.a)"
        )
        let lightPopoverCard = resolveSRGB(AetherVisual.popoverCardFill, appearanceName: .aqua)
        precondition(
            (0.55...0.74).contains(lightPopoverCard.a),
            "popoverCardFill light alpha must be translucent (~0.64), got \(lightPopoverCard.a)"
        )
        let darkPopoverCard = resolveSRGB(AetherVisual.popoverCardFill, appearanceName: .darkAqua)
        precondition(
            (0.36...0.56).contains(darkPopoverCard.a),
            "popoverCardFill dark alpha must be translucent (~0.44), got \(darkPopoverCard.a)"
        )
        let lightPopoverControl = resolveSRGB(AetherVisual.popoverControlFill, appearanceName: .aqua)
        precondition(
            (0.62...0.82).contains(lightPopoverControl.a),
            "popoverControlFill light alpha must be translucent (~0.72), got \(lightPopoverControl.a)"
        )
        let darkPopoverControl = resolveSRGB(AetherVisual.popoverControlFill, appearanceName: .darkAqua)
        precondition(
            (0.10...0.26).contains(darkPopoverControl.a),
            "popoverControlFill dark alpha must be airy translucent (~0.14), got \(darkPopoverControl.a)"
        )
        let lightBackdropTint = resolveSRGB(AetherVisual.windowBackdropTint, appearanceName: .aqua)
        precondition(
            (0.30...0.56).contains(lightBackdropTint.a),
            "windowBackdropTint light alpha must gently veil behind-window frost (~0.44), got \(lightBackdropTint.a)"
        )
        let darkBackdropTint = resolveSRGB(AetherVisual.windowBackdropTint, appearanceName: .darkAqua)
        precondition(
            (0.34...0.60).contains(darkBackdropTint.a),
            "windowBackdropTint dark alpha must gently veil behind-window frost (~0.48), got \(darkBackdropTint.a)"
        )
        let winterLightStroke = resolveSRGB(AetherVisual.AtmospherePalette.winter.cornerStroke, appearanceName: .aqua)
        precondition(
            (0.28...0.50).contains(winterLightStroke.a),
            "winter light cornerStroke alpha must be delicate (~0.42), got \(winterLightStroke.a)"
        )
        precondition(
            AetherVisual.atmosphereWinterCornerSize >= 92,
            "atmosphereWinterCornerSize must be >= 92pt for dendritic crystal frost"
        )

        for style in AppAtmosphereStyle.allCases {
            if style.isVisible {
                let pal = AetherVisual.AtmospherePalette.forStyle(style)
                let _ = (pal.skyTopNS, pal.skyMidNS)
                let _ = (pal.particlePrimary, pal.particleSecondary, pal.particleTertiary)
                let _ = (pal.groundTop, pal.groundMid, pal.groundBottom, pal.groundRim)
                let _ = (pal.cornerMist, pal.cornerStroke, pal.cornerSpecular)
                let _ = (pal.swatchTop, pal.swatchBottom)

                for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                    for (tokenName, color) in [
                        ("particlePrimary", pal.particlePrimary),
                        ("groundRim", pal.groundRim),
                        ("cornerStroke", pal.cornerStroke),
                        ("swatchTop", pal.swatchTop),
                        ("swatchBottom", pal.swatchBottom)
                    ] {
                        let resolved = resolveSRGB(color, appearanceName: appearanceName)
                        precondition(
                            resolved.a > 0.15,
                            "\(style.rawValue).\(tokenName) (\(appearanceName.rawValue)) must have non-zero alpha > 0.15, got \(resolved.a)"
                        )
                    }
                }

                let lightSwatch = resolveSRGB(pal.swatchTop, appearanceName: .aqua)
                let lightLuma = 0.2126 * lightSwatch.r + 0.7152 * lightSwatch.g + 0.0722 * lightSwatch.b
                precondition(
                    lightLuma > 0.72,
                    "\(style.rawValue) light swatchTop luminance must be > 0.72, got \(lightLuma)"
                )
                let darkSwatch = resolveSRGB(pal.swatchTop, appearanceName: .darkAqua)
                let darkLuma = 0.2126 * darkSwatch.r + 0.7152 * darkSwatch.g + 0.0722 * darkSwatch.b
                precondition(
                    darkLuma < 0.35,
                    "\(style.rawValue) dark swatchTop luminance must be < 0.35, got \(darkLuma)"
                )

                let lightStroke = resolveSRGB(pal.cornerStroke, appearanceName: .aqua)
                precondition(
                    !(lightStroke.r > 0.92 && lightStroke.g > 0.92 && lightStroke.b > 0.92),
                    "\(style.rawValue) light cornerStroke must not be washed-out white: \(lightStroke)"
                )
            }

            verifyFiniteHosting(
                AetherAtmosphereSwatchCard(style: style, isSelected: style == .winter, action: {}),
                widths: [110, 160],
                height: 84,
                name: "AetherAtmosphereSwatchCard(\(style.rawValue))"
            )

            verifyFiniteHosting(
                AetherWindowFrostedBackdropView(),
                widths: [0, 320, 960],
                height: 640,
                name: "AetherWindowFrostedBackdropView"
            )
            verifyFiniteHosting(
                AetherAtmosphereBackdropView(overrideStyle: style, isLive: true, isCompact: false),
                widths: [0, 320, 960],
                height: 640,
                name: "AetherAtmosphereBackdropView(\(style.rawValue))"
            )
            verifyFiniteHosting(
                AetherAtmosphereGroundView(overrideStyle: style, isLive: true, isCompact: false, showForWinter: true),
                widths: [0, 320, 960],
                height: 32,
                name: "AetherAtmosphereGroundView(\(style.rawValue))"
            )
            verifyFiniteHosting(
                AetherHeroTopSnowRidgeView(overrideStyle: style),
                widths: [0, 320, 960],
                height: 18,
                name: "AetherHeroTopSnowRidgeView(\(style.rawValue))"
            )
            verifyFiniteHosting(
                AetherHeroCornerAccentView(overrideStyle: style),
                widths: [0, 320, 960],
                height: 120,
                name: "AetherHeroCornerAccentView(\(style.rawValue))"
            )
        }
    }

    private static func testAtmosphereSourceAndLayoutGuards(rootURL: URL) throws {
        let appDir = rootURL.appendingPathComponent("Sources/AetherRouteApp")
        let atmViewSrc = try String(contentsOf: appDir.appendingPathComponent("AetherAtmosphereView.swift"), encoding: .utf8)
        let visualSysSrc = try String(contentsOf: appDir.appendingPathComponent("AetherRouteVisualSystem.swift"), encoding: .utf8)
        let motionSrc = try String(contentsOf: appDir.appendingPathComponent("AetherMotion.swift"), encoding: .utf8)
        let segPickerSrc = try String(contentsOf: appDir.appendingPathComponent("AetherSegmentedPicker.swift"), encoding: .utf8)
        let contentSrc = try String(contentsOf: appDir.appendingPathComponent("ContentView.swift"), encoding: .utf8)
        let egressSrc = try String(contentsOf: appDir.appendingPathComponent("OverviewEgressRow.swift"), encoding: .utf8)
        let paletteSrc = try String(contentsOf: appDir.appendingPathComponent("CommandPaletteView.swift"), encoding: .utf8)
        let appSrc = try String(contentsOf: appDir.appendingPathComponent("AetherRouteApp.swift"), encoding: .utf8)
        let logsSrc = try String(contentsOf: appDir.appendingPathComponent("LiveLogsPageView.swift"), encoding: .utf8)
        let connectionsSrc = try String(contentsOf: appDir.appendingPathComponent("ConnectionsPageView.swift"), encoding: .utf8)
        let rulesSrc = try String(contentsOf: appDir.appendingPathComponent("RulesPageView.swift"), encoding: .utf8)
        let profilesSrc = try String(contentsOf: appDir.appendingPathComponent("ProfilesPageView.swift"), encoding: .utf8)
        let profilesOnboardingSrc = try String(contentsOf: appDir.appendingPathComponent("ProfilesOnboardingAndImportViews.swift"), encoding: .utf8)
        let proxiesSrc = try String(contentsOf: appDir.appendingPathComponent("ProxiesPageView.swift"), encoding: .utf8)
        let switcherSrc = try String(contentsOf: appDir.appendingPathComponent("ProfileSwitcherMenu.swift"), encoding: .utf8)
        let diagSrc = try String(contentsOf: appDir.appendingPathComponent("SupportDiagnosticsView.swift"), encoding: .utf8)
        let distSrc = try String(contentsOf: appDir.appendingPathComponent("IndependentDistributionView.swift"), encoding: .utf8)
        let uninstallSrc = try String(contentsOf: appDir.appendingPathComponent("AppUninstallView.swift"), encoding: .utf8)
        let privacySrc = try String(contentsOf: appDir.appendingPathComponent("PrivacyDisclosureView.swift"), encoding: .utf8)
        let dnsSrc = try String(contentsOf: appDir.appendingPathComponent("DNSPageView.swift"), encoding: .utf8)
        let quickDiagSrc = try String(contentsOf: appDir.appendingPathComponent("OverviewQuickDiagnosticsCard.swift"), encoding: .utf8)
        let appUpdateSrc = try String(contentsOf: appDir.appendingPathComponent("AppUpdateWindow.swift"), encoding: .utf8)
        let mitmRulesSrc = try String(contentsOf: appDir.appendingPathComponent("MITMRulesSheet.swift"), encoding: .utf8)
        let mitmWorkbenchSrc = try String(contentsOf: appDir.appendingPathComponent("MITMHTTPWorkbenchSheet.swift"), encoding: .utf8)
        let licensesSrc = try String(contentsOf: appDir.appendingPathComponent("ThirdPartyLicensesView.swift"), encoding: .utf8)
        let appearanceSrc = try String(contentsOf: appDir.appendingPathComponent("AppAppearanceController.swift"), encoding: .utf8)
        let detachedPanelSrc = try String(contentsOf: appDir.appendingPathComponent("DetachedMenuPanelController.swift"), encoding: .utf8)
        let xcstringsSrc = try String(contentsOf: appDir.appendingPathComponent("Localizable.xcstrings"), encoding: .utf8)

        precondition(
            xcstringsSrc.contains("\"浅蓝细雪微尘缓落、底部有机薄雪棱线与卡片边角冰晶细丝\"")
                && !xcstringsSrc.contains("冰晶细丝（默认）")
                && xcstringsSrc.contains("\"保持纯净无氛围背景（默认）\""),
            "Localizable.xcstrings must mark .none (Off) rather than .winter as the default atmosphere style"
        )

        precondition(
            visualSysSrc.contains("struct AetherWindowFrostedBackdropView")
                && visualSysSrc.contains(".behindWindow")
                && visualSysSrc.contains(".underWindowBackground")
                && visualSysSrc.contains("view.state = .active")
                && visualSysSrc.contains("view.state = .inactive")
                && visualSysSrc.contains("windowBackdropTint")
                && visualSysSrc.contains("accessibilityReduceTransparency"),
            "AetherRouteVisualSystem.swift must define AetherWindowFrostedBackdropView using .behindWindow + .underWindowBackground + .active + windowBackdropTint and accessibilityReduceTransparency fallback"
        )
        precondition(
            visualSysSrc.contains("class AetherLiquidGlassSegmentedCell")
                && visualSysSrc.contains("func installLiquidGlassCell("),
            "AetherRouteVisualSystem.swift must define AetherLiquidGlassSegmentedCell and NSSegmentedControl.installLiquidGlassCell()"
        )

        precondition(!atmViewSrc.contains("Canvas("), "AetherAtmosphereView.swift must not allocate Canvas(")
        precondition(!atmViewSrc.contains(".drawingGroup("), "AetherAtmosphereView.swift must not use .drawingGroup(")
        precondition(!atmViewSrc.contains(".shadow("), "AetherAtmosphereView.swift must not use .shadow(")
        precondition(!atmViewSrc.contains("TimelineView("), "AetherAtmosphereView.swift must run on GPU CoreAnimation without main-thread TimelineView loops")
        precondition(!atmViewSrc.contains("CAEmitterLayer"), "AetherAtmosphereView.swift must not allocate CAEmitterLayer offscreen surface pools")
        precondition(!atmViewSrc.contains(".mask ="), "AetherAtmosphereView.swift must not allocate offscreen CALayer masks")
        precondition(
            atmViewSrc.contains("override var wantsUpdateLayer: Bool { true }")
                && atmViewSrc.contains("override func makeBackingLayer()")
                && atmViewSrc.contains("layerContentsRedrawPolicy = .never"),
            "AetherAtmosphereView.swift must set wantsUpdateLayer = true, override makeBackingLayer(), and set layerContentsRedrawPolicy = .never to prevent Retina IOSurface allocation"
        )
        precondition(
            !atmViewSrc.contains("contentView.wantsLayer"),
            "AetherAtmosphereView.swift must NOT set contentView.wantsLayer on NSWindow"
        )
        precondition(
            atmViewSrc.contains("CABasicAnimation") && atmViewSrc.contains("CAGradientLayer"),
            "AetherAtmosphereView.swift must drive ambient layers via GPU CABasicAnimation and CAGradientLayer"
        )
        precondition(
            atmViewSrc.contains("reduceMotion") && atmViewSrc.contains(".speed ="),
            "AetherAtmosphereView.swift must pause CoreAnimation speed when Reduce Motion or inactive state applies"
        )
        precondition(
            atmViewSrc.contains("Image(decorative:") && !atmViewSrc.contains("NSImage(size:"),
            "AetherAtmosphereView.swift must use pre-rasterized CGImage via Image(decorative:) instead of lazy NSImage drawing handlers"
        )

        // ContentView must mount AetherAtmosphereBackdropView inside detail ZStack and AetherAtmosphereGroundView at .bottom,
        // without AetherWindowAtmosphereAnchor or remounting inside OverviewView
        precondition(
            !contentSrc.contains("AetherWindowAtmosphereAnchor"),
            "ContentView must NOT use AetherWindowAtmosphereAnchor"
        )
        guard let detailRange = contentSrc.range(of: "private var detail: some View"),
              let switchRange = contentSrc.range(of: "switch section", range: detailRange.upperBound..<contentSrc.endIndex) else {
            preconditionFailure("Could not locate ContentView.detail / switch section")
        }
        let beforeSwitch = String(contentSrc[detailRange.upperBound..<switchRange.lowerBound])
        let detailTailEnd = contentSrc.range(of: "#if DEBUG", range: switchRange.upperBound..<contentSrc.endIndex)?.lowerBound ?? contentSrc.endIndex
        let afterSwitch = String(contentSrc[switchRange.upperBound..<detailTailEnd])
        precondition(
            beforeSwitch.contains("AetherWindowFrostedBackdropView(")
                && beforeSwitch.contains("AetherAtmosphereBackdropView("),
            "ContentView.detail must mount AetherWindowFrostedBackdropView and AetherAtmosphereBackdropView inside ZStack before switch section"
        )
        precondition(
            afterSwitch.contains("AetherAtmosphereGroundView("),
            "ContentView.detail must overlay AetherAtmosphereGroundView at .bottom"
        )
        let overviewBodyStart = contentSrc.range(of: "private struct OverviewView: View")!.upperBound
        let overviewBodyEnd = contentSrc.range(of: "private struct OverviewBentoTwoColumnLayout: Layout")!.lowerBound
        let overviewBody = String(contentSrc[overviewBodyStart..<overviewBodyEnd])
        precondition(
            !overviewBody.contains("AetherAtmosphereBackdropView("),
            "OverviewView must NOT remount AetherAtmosphereBackdropView inside page content"
        )

        // ConnectionHero corner accent + ConnectionMedallion ripple + Sidebar without per-row isSelected/matchedGeometryEffect animation
        guard let heroStart = contentSrc.range(of: "private struct ConnectionHero: View"),
              let heroEnd = contentSrc.range(of: "private struct HeroRouteCheckCapsule: View") else {
            preconditionFailure("Could not locate ConnectionHero")
        }
        let heroSrc = String(contentSrc[heroStart.upperBound..<heroEnd.lowerBound])
        precondition(heroSrc.contains("AetherHeroCornerAccentView("), "ConnectionHero must mount AetherHeroCornerAccentView")
        if let cornerRange = heroSrc.range(of: "AetherHeroCornerAccentView("),
           let panelRange = heroSrc.range(of: ".aetherPanel()") {
            precondition(
                cornerRange.lowerBound < panelRange.lowerBound
                    && !heroSrc.contains(".overlay {\n            AetherHeroCornerAccentView()")
                    && !heroSrc.contains("AetherHeroCornerAccentView()\n                .clipShape("),
                "ConnectionHero must mount AetherHeroCornerAccentView inside .background before .aetherPanel() without offscreen .clipShape masks"
            )
        } else {
            preconditionFailure("Could not locate AetherHeroCornerAccentView and .aetherPanel() in ConnectionHero")
        }
        precondition(heroSrc.contains("AetherHeroTopSnowRidgeView("), "ConnectionHero must mount AetherHeroTopSnowRidgeView")
        precondition(
            contentSrc.contains("installLiquidGlassCell()"),
            "NetworkEngineSegmentedControl and RoutingModeSegmentedControl must call installLiquidGlassCell()"
        )

        guard let medallionStart = contentSrc.range(of: "struct ConnectionMedallion: View"),
              let medallionEnd = contentSrc.range(of: "private struct MedallionCornerBadge: View") else {
            preconditionFailure("Could not locate ConnectionMedallion")
        }
        let medallionSrc = String(contentSrc[medallionStart.upperBound..<medallionEnd.lowerBound])
        precondition(medallionSrc.contains("medallionRipple"), "ConnectionMedallion must wire single-shot medallionRipple")

        guard let sidebarStart = contentSrc.range(of: "private var sidebar: some View"),
              let sidebarEnd = contentSrc.range(of: "private var sidebarVersionLabel: some View") else {
            preconditionFailure("Could not locate sidebar")
        }
        let sidebarSrc = String(contentSrc[sidebarStart.upperBound..<sidebarEnd.lowerBound])
        precondition(
            !sidebarSrc.contains("matchedGeometryEffect") && !sidebarSrc.contains("value: isSelected"),
            "ContentView.sidebar must avoid matchedGeometryEffect and per-row value: isSelected animation"
        )

        // Equal-height Bento alignment
        guard let bentoStart = contentSrc.range(of: "private struct OverviewBentoTwoColumnLayout: Layout"),
              let bentoEnd = contentSrc.range(of: "private struct ActiveOutlet: Equatable") else {
            preconditionFailure("Could not locate OverviewBentoTwoColumnLayout")
        }
        let bentoSrc = String(contentSrc[bentoStart.upperBound..<bentoEnd.lowerBound])
        precondition(
            bentoSrc.contains("height: cache.rowHeight"),
            "OverviewBentoTwoColumnLayout.placeSubviews must pass height: cache.rowHeight for equal-height Bento columns"
        )

        // MenuBarContent & SettingsView wiring
        guard let mbStart = appSrc.range(of: "private struct MenuBarContent: View"),
              let mbEnd = appSrc.range(of: "private var nodePaneTransition: AnyTransition") else {
            preconditionFailure("Could not locate MenuBarContent")
        }
        let mbSrc = String(appSrc[mbStart.upperBound..<mbEnd.lowerBound])
        guard let mbBodyStart = mbSrc.range(of: "var body: some View"),
              let mbReadyStart = mbSrc.range(of: "private var availableMenuMaxHeight", range: mbBodyStart.upperBound..<mbSrc.endIndex) else {
            preconditionFailure("Could not locate MenuBarContent.body")
        }
        let mbBodySrc = String(mbSrc[mbBodyStart.upperBound..<mbReadyStart.lowerBound])
        precondition(
            mbSrc.contains("if isMenuVisible")
                && mbSrc.contains("AetherAtmosphereBackdropView(isLive: isMenuVisible")
                && mbSrc.contains("AetherAtmosphereGroundView(isLive: isMenuVisible"),
            "MenuBarContent must gate atmosphere views inside if isMenuVisible"
        )
        precondition(
            mbBodySrc.contains(".background {\n            if isMenuVisible {\n                ZStack")
                && mbBodySrc.contains("AetherHeroCornerAccentView()")
                && mbBodySrc.contains("AetherAtmosphereGroundView(isLive: isMenuVisible")
                && !mbBodySrc.contains(".overlay(alignment: .bottom) {\n            if isMenuVisible {\n                AetherAtmosphereGroundView")
                && !mbBodySrc.contains(".overlay {\n            if isMenuVisible {\n                AetherHeroCornerAccentView()"),
            "MenuBarContent must mount both AetherHeroCornerAccentView and AetherAtmosphereGroundView inside .background behind interactive controls rather than overlapping footer buttons in .overlay"
        )
        precondition(
            appearanceSrc.contains("static let shared = AppAppearanceController()")
                && appearanceSrc.contains("var colorScheme: ColorScheme?")
                && appearanceSrc.contains("func apply(to window: NSWindow)")
                && appearanceSrc.contains("for window in NSApplication.shared.windows"),
            "AppAppearanceController must expose shared singleton, ColorScheme mapping, and window-level appearance synchronization"
        )
        precondition(
            detachedPanelSrc.contains("AppAppearanceController.shared.apply(to: targetPanel)"),
            "DetachedMenuPanelController must synchronize the floating panel NSWindow appearance on presentation"
        )
        precondition(
            appSrc.contains("MenuBarExtra {")
                && appSrc.contains(".preferredColorScheme(appearance.preference.colorScheme)")
                && mbBodySrc.contains("appearance.preference.colorScheme"),
            "MenuBarExtra and detached MenuBarContent must subscribe to appearance.preference.colorScheme"
        )
        precondition(
            appSrc.contains("func menuPopoverCard(cornerRadius: CGFloat)")
                && appSrc.contains("MenuPopoverCardModifier")
                && (appSrc.contains("AetherVisual.dynamicPopoverCardFill") || appSrc.contains("AetherVisual.popoverCardFill")),
            "MenuBarContent.menuPopoverCard must use translucent dynamicPopoverCardFill / popoverCardFill with accessibilityReduceTransparency fallback"
        )
        guard let mbHeaderStart = appSrc.range(of: "private var header: some View"),
              let mbHeaderEnd = appSrc.range(of: "private var headerSubtitle: some View", range: mbHeaderStart.upperBound..<appSrc.endIndex) else {
            preconditionFailure("Could not locate MenuBarContent.header")
        }
        let mbHeaderSrc = String(appSrc[mbHeaderStart.upperBound..<mbHeaderEnd.lowerBound])
        precondition(
            mbHeaderSrc.contains("AetherVisual.strongSecondaryText"),
            "MenuBarContent.header must render headerSubtitle with AetherVisual.strongSecondaryText for legible contrast over translucent glass"
        )
        guard let closeAllRange = appSrc.range(of: "menu-close-all-connections-button") else {
            preconditionFailure("Could not locate menu-close-all-connections-button")
        }
        let closeAllStart = appSrc.index(closeAllRange.lowerBound, offsetBy: -min(360, appSrc.distance(from: appSrc.startIndex, to: closeAllRange.lowerBound)))
        let closeAllSlice = String(appSrc[closeAllStart..<closeAllRange.upperBound])
        precondition(
            closeAllSlice.contains("MenuInlineActionButtonStyle") && !closeAllSlice.contains(".aetherButton("),
            "menu-close-all-connections-button must use borderless MenuInlineActionButtonStyle instead of nested .aetherButton() strokes"
        )

        guard let appSettingsStart = appSrc.range(of: "private var appearanceSettings: some View"),
              let appSettingsEnd = appSrc.range(of: "private var dockSettings: some View") else {
            preconditionFailure("Could not locate SettingsView.appearanceSettings")
        }
        let appSettingsSrc = String(appSrc[appSettingsStart.upperBound..<appSettingsEnd.lowerBound])
        precondition(
            appSettingsSrc.contains("AtmosphereSettingsSection("),
            "SettingsView.appearanceSettings must embed AtmosphereSettingsSection"
        )

        // X Liquid Glass full alignment guards (7 alignment items)
        precondition(
            visualSysSrc.contains("animatedThumbRect")
                && visualSysSrc.contains("stepSlideAnimation")
                && visualSysSrc.contains("isReduceMotionForced"),
            "AetherLiquidGlassSegmentedCell must implement spring-damped thumb sliding (animatedThumbRect + stepSlideAnimation) with Reduce Motion snap"
        )
        precondition(
            visualSysSrc.contains("AetherGlassCapsuleLabel")
                && visualSysSrc.contains("AetherGlassProminentLabel")
                && visualSysSrc.contains("tracksHover: true"),
            "AetherGlassCapsuleLabel & AetherGlassProminentLabel must enable X/Y decoupled hover wobble (tracksHover: true)"
        )
        precondition(
            visualSysSrc.contains("static func prominentAmbientHalo(") && !visualSysSrc.contains(".shadow("),
            "AetherVisual must provide zero-blur prominentAmbientHalo(for:) without .shadow("
        )
        guard let searchStart = visualSysSrc.range(of: "struct AetherSearchField: View"),
              let searchEnd = visualSysSrc.range(of: "struct AetherLensSlider: View", range: searchStart.upperBound..<visualSysSrc.endIndex) else {
            preconditionFailure("Could not locate AetherSearchField in AetherRouteVisualSystem.swift")
        }
        let searchFieldSlice = String(visualSysSrc[searchStart.upperBound..<searchEnd.lowerBound])
        precondition(
            searchFieldSlice.contains(".move(edge: .leading)")
                && visualSysSrc.contains("AetherPinchClearButtonStyle")
                && !searchFieldSlice.contains("GlassEffectContainer("),
            "AetherSearchField must use directional pinch-out (.move(edge: .leading)) and spring clear button without GlassEffectContainer("
        )
        precondition(
            visualSysSrc.contains("static let switchOnIndicator")
                && visualSysSrc.contains("static let switchPressedLensFill"),
            "AetherVisual must define switchOnIndicator and switchPressedLensFill tokens"
        )

        precondition(
            motionSrc.contains("static let confirmPulseSpring")
                && motionSrc.contains("liquidPressSpring = Animation.spring(response: 0.28, dampingFraction: 0.60)"),
            "AetherMotion.swift must define confirmPulseSpring and crisp liquidPressSpring (response: 0.28, dampingFraction: 0.60)"
        )
        guard let copyBtnStart = motionSrc.range(of: "struct AetherCopyButton: View") else {
            preconditionFailure("Could not locate AetherCopyButton")
        }
        let copyBtnSrc = String(motionSrc[copyBtnStart.upperBound..<motionSrc.endIndex])
        precondition(
            copyBtnSrc.contains("confirmPulseSpring"),
            "AetherCopyButton must apply confirmPulseSpring confirmation bounce"
        )

        precondition(
            segPickerSrc.contains("installLiquidGlassCell()")
                && segPickerSrc.contains("control.selectedSegment !=")
                && segPickerSrc.contains("control.isEnabled !="),
            "AetherSegmentedPicker must install Liquid Glass cell while keeping SHELL-23 guarded mutations"
        )

        guard let engineSegStart = contentSrc.range(of: "struct NetworkEngineSegmentedControl"),
              let segEnd = contentSrc.range(of: "private enum LiveTelemetryMetricKind", range: engineSegStart.upperBound..<contentSrc.endIndex) else {
            preconditionFailure("Could not locate segmented controls in ContentView.swift")
        }
        let segAreaSrc = String(contentSrc[engineSegStart.lowerBound..<segEnd.lowerBound])
        precondition(
            !segAreaSrc.contains("if !marksSelection") && segAreaSrc.contains("control.installLiquidGlassCell()"),
            "NetworkEngineSegmentedControl and RoutingModeSegmentedControl must install Liquid Glass cell unconditionally"
        )

        guard let switchStart = contentSrc.range(of: "private struct ConnectionSwitchBody: View"),
              let switchEnd = contentSrc.range(of: "private enum OverviewSheet", range: switchStart.upperBound..<contentSrc.endIndex) else {
            preconditionFailure("Could not locate ConnectionSwitchBody")
        }
        let switchSrc = String(contentSrc[switchStart.upperBound..<switchEnd.lowerBound])
        precondition(
            switchSrc.contains("AetherVisual.switchOnIndicator")
                && switchSrc.contains("AetherVisual.switchPressedLensFill")
                && switchSrc.contains("let trackWidth: CGFloat = isCompact ? 46 : 54")
                && switchSrc.contains("let trackHeight: CGFloat = isCompact ? 28 : AetherVisual.controlHeightCompact")
                && switchSrc.contains(".padding(.leading, isCompact ? AetherVisual.sRow : AetherVisual.s3)")
                && !contentSrc.contains(".aetherGlass("),
            "ConnectionSwitchBody must render refined 54x32 / 46x28 switch proportions with switchOnIndicator and switchPressedLensFill without .aetherGlass( in ContentView.swift"
        )

        guard let localProxyStart = contentSrc.range(of: "private struct OverviewLocalProxyFooterRow"),
              let localProxyEnd = contentSrc.range(of: "private extension HelpTopic", range: localProxyStart.upperBound..<contentSrc.endIndex) else {
            preconditionFailure("Could not locate OverviewLocalProxyFooterRow")
        }
        let localProxySrc = String(contentSrc[localProxyStart.upperBound..<localProxyEnd.lowerBound])
        precondition(
            localProxySrc.contains(".buttonStyle(.aetherGlassCapsule(tier: .compact))") && !localProxySrc.contains(".aetherButton("),
            "OverviewLocalProxyFooterRow must use .buttonStyle(.aetherGlassCapsule(tier: .compact))"
        )

        guard let checkCapsuleStart = contentSrc.range(of: "private struct HeroRouteCheckCapsule"),
              let checkCapsuleEnd = contentSrc.range(of: "private var activeLatencyText", range: checkCapsuleStart.upperBound..<contentSrc.endIndex)
                ?? contentSrc.range(of: "private func activeLatencyText", range: checkCapsuleStart.upperBound..<contentSrc.endIndex) else {
            preconditionFailure("Could not locate HeroRouteCheckCapsule")
        }
        let checkCapsuleSrc = String(contentSrc[checkCapsuleStart.upperBound..<checkCapsuleEnd.lowerBound])
        precondition(
            checkCapsuleSrc.contains("confirmPulseSpring"),
            "HeroRouteCheckCapsule must apply confirmPulseSpring confirmation bounce"
        )

        precondition(
            egressSrc.contains(".buttonStyle(.aetherGlassCapsule(tier: .compact))"),
            "OverviewEgressRow Check/Recheck/Retry buttons must use .buttonStyle(.aetherGlassCapsule(tier: .compact))"
        )

        guard let paletteClearStart = paletteSrc.range(of: "private var searchCapsuleRow") else {
            preconditionFailure("Could not locate CommandPaletteView.searchCapsuleRow")
        }
        let paletteClearSrc = String(paletteSrc[paletteClearStart.upperBound..<paletteSrc.endIndex])
        precondition(
            paletteClearSrc.contains(".move(edge: .leading)"),
            "CommandPaletteView clearSearchButton must use directional pinch-out (.move(edge: .leading))"
        )

        guard let settingsStart = appSrc.range(of: "private struct SettingsView: View"),
              let settingsEnd = appSrc.range(of: "private var uiReviewColorScheme", range: settingsStart.upperBound..<appSrc.endIndex) else {
            preconditionFailure("Could not locate SettingsView detail pane")
        }
        let settingsSrc = String(appSrc[settingsStart.upperBound..<settingsEnd.lowerBound])
        precondition(
            settingsSrc.contains("AetherWindowFrostedBackdropView("),
            "SettingsView must mount AetherWindowFrostedBackdropView() behind selectedSettings"
        )

        guard let atmSectionStart = appSrc.range(of: "private struct AtmosphereSettingsSection: View") else {
            preconditionFailure("Could not locate AtmosphereSettingsSection")
        }
        let atmSectionSrc = String(appSrc[atmSectionStart.upperBound..<appSrc.endIndex])
        precondition(
            atmSectionSrc.contains("AetherLensSlider(") && atmSectionSrc.contains("atmosphere.intensity"),
            "AtmosphereSettingsSection must render AetherLensSlider bound to atmosphere.intensity"
        )
        let flexColMatches = atmSectionSrc.components(separatedBy: "GridItem(.flexible(), spacing: AetherVisual.s2)").count - 1
        precondition(
            flexColMatches == 4,
            "AtmosphereSettingsSection must use a symmetrical 4-column grid for the 8 styles, got \(flexColMatches)"
        )

        guard let topRidgeStart = atmViewSrc.range(of: "struct AetherHeroTopSnowRidgeView: View"),
              let topRidgeEnd = atmViewSrc.range(of: "private struct AtmosphereGroundRepresentable:", range: topRidgeStart.upperBound..<atmViewSrc.endIndex) else {
            preconditionFailure("Could not locate AetherHeroTopSnowRidgeView")
        }
        let topRidgeSrc = String(atmViewSrc[topRidgeStart.upperBound..<topRidgeEnd.lowerBound])
        precondition(
            (topRidgeSrc.contains("style.isVisible") || topRidgeSrc.contains("activeStyle.isVisible"))
                && topRidgeSrc.contains("heroSnowbank(isDark:")
                && topRidgeSrc.contains("AtmosphereHeroTopRepresentable("),
            "AetherHeroTopSnowRidgeView must render heroSnowbank for .winter and AtmosphereHeroTopRepresentable for all visible styles"
        )

        guard let cornerViewStart = atmViewSrc.range(of: "struct AetherHeroCornerAccentView: View"),
              let cornerViewEnd = atmViewSrc.range(of: "private enum AtmosphereCornerImageCache", range: cornerViewStart.upperBound..<atmViewSrc.endIndex) else {
            preconditionFailure("Could not locate AetherHeroCornerAccentView")
        }
        let cornerViewSrc = String(atmViewSrc[cornerViewStart.upperBound..<cornerViewEnd.lowerBound])
        precondition(
            !cornerViewSrc.contains("(_, .bottomLeading):"),
            "AetherHeroCornerAccentView must render both topTrailing and bottomLeading corners for all visible styles"
        )

        guard let cornerCacheStart = atmViewSrc.range(of: "private enum AtmosphereCornerImageCache"),
              let cornerCacheEnd = atmViewSrc.range(of: "struct AetherAtmosphereSwatchCard: View", range: cornerCacheStart.upperBound..<atmViewSrc.endIndex) else {
            preconditionFailure("Could not locate AtmosphereCornerImageCache")
        }
        let cornerCacheSrc = String(atmViewSrc[cornerCacheStart.upperBound..<cornerCacheEnd.lowerBound])
        for styleToken in ["case .winter:", "case .prism:", "case .caustics:", "case .aurora:", "case .rain:", "case .aether:", "case .amber:"] {
            precondition(
                cornerCacheSrc.contains(styleToken),
                "AtmosphereCornerImageCache must draw distinct corner filigree for \(styleToken)"
            )
        }
        precondition(
            cornerCacheSrc.contains("case .none:\n            break"),
            "AtmosphereCornerImageCache must only break for case .none"
        )

        guard let swatchCardStart = atmViewSrc.range(of: "struct AetherAtmosphereSwatchCard: View") else {
            preconditionFailure("Could not locate AetherAtmosphereSwatchCard")
        }
        let swatchCardSrc = String(atmViewSrc[swatchCardStart.upperBound..<atmViewSrc.endIndex])
        precondition(
            swatchCardSrc.contains("AetherAtmosphereBackdropView("),
            "AetherAtmosphereSwatchCard must mount AetherAtmosphereBackdropView inside swatch previews"
        )

        // 1. Visual system luminous chart tokens & Liquid Glass row switch.
        for token in [
            "trafficDownloadStrokeGradient",
            "trafficUploadStrokeGradient",
            "trafficDownloadGlowStroke",
            "trafficUploadGlowStroke",
            "trafficCrosshairGradient",
            "trafficEdgeFadeMask",
            "trafficLiveTipHalo(for "
        ] {
            precondition(
                visualSysSrc.contains(token),
                "AetherRouteVisualSystem.swift must define \(token)"
            )
        }
        guard let rowToggleStart = visualSysSrc.range(of: "struct AetherRowToggleStyle: ToggleStyle") else {
            preconditionFailure("Could not locate AetherRowToggleStyle")
        }
        let rowToggleEnd = visualSysSrc.range(of: "struct AetherRowLiquidSwitchVisual", range: rowToggleStart.upperBound..<visualSysSrc.endIndex)?.lowerBound
            ?? visualSysSrc.endIndex
        let rowToggleSrc = String(visualSysSrc[rowToggleStart.lowerBound..<rowToggleEnd])
        precondition(
            rowToggleSrc.contains("AetherRowLiquidSwitchVisual(")
                && rowToggleSrc.contains("@Environment(\\.isEnabled)")
                && rowToggleSrc.contains("@Environment(\\.labelsVisibility)")
                && rowToggleSrc.contains("!= .hidden")
                && rowToggleSrc.contains(".accessibilityRepresentation"),
            "AetherRowToggleStyle must render AetherRowLiquidSwitchVisual while preserving accessibility and visibility environment hooks"
        )
        guard let switchVisualStart = visualSysSrc.range(of: "struct AetherRowLiquidSwitchVisual: View") else {
            preconditionFailure("Could not locate AetherRowLiquidSwitchVisual")
        }
        let switchVisualSrc = String(visualSysSrc[switchVisualStart.upperBound..<visualSysSrc.endIndex])
        precondition(
            switchVisualSrc.contains("switchOnIndicator") && switchVisualSrc.contains("switchPressedLensFill"),
            "AetherRowLiquidSwitchVisual must use switchOnIndicator and switchPressedLensFill tokens"
        )

        // 2. Motion tokens: Accordion expand, Toast arrive, Liquid Chip button style.
        for motionToken in [
            "accordionExpandSpring",
            "toastArriveSpring",
            "accordionExpand(reduceMotion:",
            "toastArrive(reduceMotion:",
            "AetherLiquidChipButtonStyle",
            "static var aetherLiquidChip"
        ] {
            precondition(
                motionSrc.contains(motionToken),
                "AetherMotion.swift must define \(motionToken)"
            )
        }

        // 3. OverviewTrafficAreaChart & UpdateAvailableBannerView in ContentView.swift.
        guard let chartStart = contentSrc.range(of: "private struct OverviewTrafficAreaChart: View") else {
            preconditionFailure("Could not locate OverviewTrafficAreaChart")
        }
        let chartSrc = String(contentSrc[chartStart.upperBound..<contentSrc.endIndex])
        for chartToken in [
            "trafficDownloadStrokeGradient",
            "trafficUploadStrokeGradient",
            "trafficDownloadGlowStroke",
            "trafficUploadGlowStroke",
            "trafficEdgeFadeMask",
            "trafficCrosshairGradient",
            "liveTipBeacon",
            "scaleTickOverlay",
            "glassSpecularStroke"
        ] {
            precondition(
                chartSrc.contains(chartToken),
                "OverviewTrafficAreaChart must integrate \(chartToken)"
            )
        }
        precondition(
            chartSrc.contains("dynamicControlGlassFill") || chartSrc.contains("controlGlassFill"),
            "OverviewTrafficAreaChart must integrate dynamicControlGlassFill / controlGlassFill"
        )
        guard let updateBannerCall = contentSrc.range(of: "UpdateAvailableBannerView(") else {
            preconditionFailure("Could not locate UpdateAvailableBannerView in ContentView.swift")
        }
        let updateBannerSlice = String(contentSrc[updateBannerCall.upperBound..<contentSrc.index(updateBannerCall.upperBound, offsetBy: min(450, contentSrc.distance(from: updateBannerCall.upperBound, to: contentSrc.endIndex)))])
        precondition(
            updateBannerSlice.contains("AetherVisual.toastArrive("),
            "UpdateAvailableBannerView must use AetherVisual.toastArrive transition"
        )

        // 4. MenuTrafficAreaSparkline in AetherRouteApp.swift (luminous strokes + Swift 6 nonisolated geometry).
        guard let sparkStart = appSrc.range(of: "private struct MenuTrafficAreaSparkline: View"),
              let sparkEnd = appSrc.range(of: "private struct MenuStaticTrafficValue", range: sparkStart.upperBound..<appSrc.endIndex) else {
            preconditionFailure("Could not locate MenuTrafficAreaSparkline")
        }
        let sparkSrc = String(appSrc[sparkStart.upperBound..<sparkEnd.lowerBound])
        for sparkToken in [
            "trafficDownloadStrokeGradient",
            "trafficUploadStrokeGradient",
            "trafficDownloadGlowStroke",
            "trafficUploadGlowStroke",
            "nonisolated static func waveformPoints",
            "nonisolated static func closedAreaPath",
            "nonisolated static func linePath"
        ] {
            precondition(
                sparkSrc.contains(sparkToken),
                "MenuTrafficAreaSparkline must include \(sparkToken)"
            )
        }

        // 5. Egress expandable drawer accordion expand spring & transition.
        precondition(
            egressSrc.contains("AetherVisual.accordionExpand(") && egressSrc.contains("accordionExpandSpring"),
            "OverviewEgressRow must use AetherVisual.accordionExpand transition and accordionExpandSpring"
        )

        // 6. Page header Liquid Glass capsule controls & Liquid filter chips.
        guard let streamStart = logsSrc.range(of: "private var streamActions: some View"),
              let streamEnd = logsSrc.range(of: "private var toolbarHeader: some View", range: streamStart.upperBound..<logsSrc.endIndex) else {
            preconditionFailure("Could not locate LiveLogsPageView streamActions")
        }
        let streamSrc = String(logsSrc[streamStart.upperBound..<streamEnd.lowerBound])
        precondition(
            streamSrc.contains(".aetherGlassCapsule(tier: .compact)")
                && streamSrc.contains(".aetherGlassProminent(tier: .compact")
                && !streamSrc.contains(".aetherButton("),
            "LiveLogsPageView streamActions must use compact Liquid Glass capsule/prominent styles"
        )
        guard let chipStart = logsSrc.range(of: "private func levelFilterChip("),
              let chipEnd = logsSrc.range(of: "private var logStreamPanel: some View", range: chipStart.upperBound..<logsSrc.endIndex) else {
            preconditionFailure("Could not locate levelFilterChip in LiveLogsPageView.swift")
        }
        let chipSlice = String(logsSrc[chipStart.upperBound..<chipEnd.lowerBound])
        precondition(
            chipSlice.contains(".buttonStyle(.aetherLiquidChip)"),
            "LiveLogsPageView levelFilterChip must use .buttonStyle(.aetherLiquidChip)"
        )

        guard let httpCapStart = connectionsSrc.range(of: "connections-http-captures-button"),
              let pauseStart = connectionsSrc.range(of: "connections-pause-button") else {
            preconditionFailure("Could not locate ConnectionsPageView header action identifiers")
        }
        let connHeaderStart = connectionsSrc.index(httpCapStart.lowerBound, offsetBy: -min(350, connectionsSrc.distance(from: connectionsSrc.startIndex, to: httpCapStart.lowerBound)))
        let connHeaderEnd = connectionsSrc.index(pauseStart.upperBound, offsetBy: min(350, connectionsSrc.distance(from: pauseStart.upperBound, to: connectionsSrc.endIndex)))
        let connHeaderSrc = String(connectionsSrc[connHeaderStart..<connHeaderEnd])
        precondition(
            connHeaderSrc.contains(".aetherGlassCapsule(tier: .compact)")
                && connHeaderSrc.contains(".aetherGlassProminent(tier: .compact")
                && !connHeaderSrc.contains(".aetherButton("),
            "ConnectionsPageView header actions must use compact Liquid Glass capsule/prominent styles"
        )

        guard let quicStart = rulesSrc.range(of: "private var blockQUICButton: some View") else {
            preconditionFailure("Could not locate blockQUICButton in RulesPageView.swift")
        }
        let quicSlice = String(rulesSrc[quicStart.upperBound..<rulesSrc.index(quicStart.upperBound, offsetBy: min(1100, rulesSrc.distance(from: quicStart.upperBound, to: rulesSrc.endIndex)))])
        precondition(
            quicSlice.contains(".aetherGlassCapsule(tier: .compact)") && !quicSlice.contains(".aetherButton("),
            "RulesPageView blockQUICButton must use .aetherGlassCapsule(tier: .compact)"
        )

        // 7. Fixed Medallion layout bounds & zero Overview connect/disconnect jump.
        guard let bgRange = medallionSrc.range(of: ".background {"),
              let haloRange = medallionSrc.range(of: "medallionHaloGradient(") else {
            preconditionFailure("ConnectionMedallion must render medallionHaloGradient inside .background { } so layout size never jumps from 44pt")
        }
        precondition(
            haloRange.lowerBound > bgRange.lowerBound,
            "ConnectionMedallion halo must sit in .background behind the fixed size frame"
        )

        guard let liveCardStart = contentSrc.range(of: "private struct TrafficCard: View"),
              let liveCardEnd = contentSrc.range(of: "private struct LiveTrafficHistoryGraph: View", range: liveCardStart.upperBound..<contentSrc.endIndex) else {
            preconditionFailure("Could not locate TrafficCard")
        }
        let liveCardSrc = String(contentSrc[liveCardStart.upperBound..<liveCardEnd.lowerBound])
        precondition(
            liveCardSrc.contains("height: AetherVisual.trafficChartHeight") && liveCardSrc.contains(".hidden()"),
            "OverviewLiveTrafficCard disconnected placeholder must reserve exact trafficChartHeight + caption footer height"
        )

        // 8. UpdateAvailableBannerView unclipped text & Liquid Glass CTA.
        guard let updateViewStart = contentSrc.range(of: "struct UpdateAvailableBannerView: View") else {
            preconditionFailure("Could not locate UpdateAvailableBannerView")
        }
        let updateViewSrc = String(contentSrc[updateViewStart.upperBound..<contentSrc.endIndex])
        precondition(
            updateViewSrc.contains(".fixedSize(horizontal: false, vertical: true)")
                && updateViewSrc.contains(".buttonStyle(.aetherGlassProminent(tier: .compact))")
                && !updateViewSrc.contains(".buttonStyle(.borderedProminent)"),
            "UpdateAvailableBannerView must not clip text vertically and must use compact Liquid Glass prominent CTA"
        )

        // 9. Unified Liquid Glass button & switch system across all views.
        for sysToken in [
            "controlHeightInline",
            "case inline",
            "struct AetherCompactLiquidSwitchToggleStyle: ToggleStyle",
            "buttonStyle(.aetherGlassProminent(tier: .inline))"
        ] {
            precondition(
                visualSysSrc.contains(sysToken),
                "AetherRouteVisualSystem.swift must define \(sysToken)"
            )
        }
        guard let aetherBtnStart = visualSysSrc.range(of: "func aetherButton("),
              let aetherBtnEnd = visualSysSrc.range(of: "enum AetherPageWidth", range: aetherBtnStart.upperBound..<visualSysSrc.endIndex) else {
            preconditionFailure("Could not locate func aetherButton")
        }
        let aetherBtnSrc = String(visualSysSrc[aetherBtnStart.upperBound..<aetherBtnEnd.lowerBound])
        precondition(
            !aetherBtnSrc.contains(".bordered"),
            "aetherButton must delegate to Liquid Glass capsule/prominent styles, not .bordered"
        )

        guard let profHeaderStart = profilesSrc.range(of: "profiles-update-all-subscriptions"),
              let profMoreEnd = profilesSrc.range(of: "profiles-more-menu", range: profHeaderStart.upperBound..<profilesSrc.endIndex) else {
            preconditionFailure("Could not locate ProfilesPageView header actions")
        }
        let profStartWindow = profilesSrc.index(profHeaderStart.lowerBound, offsetBy: -min(600, profilesSrc.distance(from: profilesSrc.startIndex, to: profHeaderStart.lowerBound)))
        let profHeaderSlice = String(profilesSrc[profStartWindow..<profMoreEnd.upperBound])
        precondition(
            profHeaderSlice.contains("tier: .compact") && !profHeaderSlice.contains("tier: .regular"),
            "ProfilesPageView header buttons must align on tier: .compact (32pt)"
        )

        guard let profEmptyStart = profilesSrc.range(of: "private var emptyOnboardingSection: some View"),
              let profEmptyEnd = profilesSrc.range(of: "private var filteredProfiles: [ManagedProfile]", range: profEmptyStart.upperBound..<profilesSrc.endIndex) else {
            preconditionFailure("Could not locate ProfilesPageView.emptyOnboardingSection / onboardingOptionTile")
        }
        let profEmptySlice = String(profilesSrc[profEmptyStart.upperBound..<profEmptyEnd.lowerBound])
        precondition(
            profEmptySlice.contains("repeating: GridItem(.flexible(")
                && profEmptySlice.contains("count: 3")
                && !profEmptySlice.contains(".adaptive(")
                && profEmptySlice.contains("AetherVisual.cardStroke")
                && !profEmptySlice.contains("Color(nsColor: .separatorColor)"),
            "ProfilesPageView emptyOnboardingSection must use a 3-column flexible LazyVGrid and AetherVisual.cardStroke"
        )

        guard let onboardActionsStart = profilesOnboardingSrc.range(of: "private var onboardingActions: some View"),
              let onboardActionsEnd = profilesOnboardingSrc.range(of: "struct ExternalSubscriptionConfirmationSheet", range: onboardActionsStart.upperBound..<profilesOnboardingSrc.endIndex) else {
            preconditionFailure("Could not locate EmptyProfileOnboardingCard.onboardingActions")
        }
        let onboardActionsSlice = String(profilesOnboardingSrc[onboardActionsStart.upperBound..<onboardActionsEnd.lowerBound])
        precondition(
            onboardActionsSlice.contains(".buttonStyle(.aetherGlassProminent(tier: .compact))")
                && onboardActionsSlice.contains(".buttonStyle(.aetherGlassCapsule(tier: .compact))")
                && !onboardActionsSlice.contains("tier: .prominent")
                && !onboardActionsSlice.contains("tier: .regular"),
            "EmptyProfileOnboardingCard onboardingActions must align all 3 buttons on compact (32pt) height"
        )

        precondition(
            switcherSrc.contains("toolbarPillBody")
                && switcherSrc.contains(".buttonStyle(.aetherGlassCapsule(tier: .compact))"),
            "ProfileSwitcherMenu toolbar pill must use .aetherGlassCapsule(tier: .compact)"
        )
        precondition(
            proxiesSrc.contains(".buttonStyle(.aetherLiquidChip)"),
            "ProxiesPageView filter pills and tool buttons must adopt .aetherLiquidChip"
        )
        guard let menuSwitchStart = appSrc.range(of: "private struct MenuPopoverSwitchButtonStyle: ButtonStyle"),
              let menuSwitchEnd = appSrc.range(of: "private struct MenuBarLANAddressBanner", range: menuSwitchStart.upperBound..<appSrc.endIndex) else {
            preconditionFailure("Could not locate MenuPopoverSwitchButtonStyle")
        }
        let menuSwitchSrc = String(appSrc[menuSwitchStart.upperBound..<menuSwitchEnd.lowerBound])
        precondition(
            menuSwitchSrc.contains("switchOnIndicator") && menuSwitchSrc.contains("switchPressedLensFill"),
            "MenuPopoverSwitchButtonStyle must include switchOnIndicator and switchPressedLensFill"
        )

        // Repo-wide UI consistency sweep: zero .bordered / .borderedProminent and zero visible .toggleStyle(.switch).
        let swiftFiles = try FileManager.default.contentsOfDirectory(at: appDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        for fileURL in swiftFiles {
            let fileName = fileURL.lastPathComponent
            let src = try String(contentsOf: fileURL, encoding: .utf8)
            precondition(
                !src.contains(".buttonStyle(.bordered)") && !src.contains(".buttonStyle(.borderedProminent)"),
                "\(fileName) must not use legacy .bordered or .borderedProminent button styles"
            )
            if fileName != "AetherRouteVisualSystem.swift" {
                precondition(
                    !src.contains(".toggleStyle(.switch)"),
                    "\(fileName) must use AetherCompactLiquidSwitchToggleStyle instead of .toggleStyle(.switch)"
                )
            }
            precondition(
                !src.contains(".pickerStyle(.segmented)"),
                "\(fileName) must use AetherSegmentedPicker instead of legacy .pickerStyle(.segmented)"
            )
        }

        // 10. System Proxy UI surfaces must be completely removed.
        precondition(
            !appSrc.contains("\"menu-system-proxy-toggle\"") && !appSrc.contains("\"local-proxy-system-proxy-toggle\""),
            "AetherRouteApp.swift must not render System Proxy toggles in Menu Bar or Settings"
        )
        precondition(
            !paletteSrc.contains("\"action.toggle-system-proxy\""),
            "CommandPaletteView.swift must not expose action.toggle-system-proxy"
        )

        // 11. Crisp prominent blue glass without heavy halo bleed.
        precondition(
            visualSysSrc.contains("tint.opacity(0.95)") && visualSysSrc.contains("endRadius: 44"),
            "AetherRouteVisualSystem.swift must use crisp prominentGlassFill (0.95) and subtle prominentAmbientHalo (endRadius: 44)"
        )

        // 12. Connections secondary Rule Filter, Export menus, and transport chips.
        guard let secStripStart = connectionsSrc.range(of: "private func connectionsSecondaryFilterStrip("),
              let secStripEnd = connectionsSrc.range(of: "private func transportChip(", range: secStripStart.upperBound..<connectionsSrc.endIndex) else {
            preconditionFailure("Could not locate connectionsSecondaryFilterStrip in ConnectionsPageView.swift")
        }
        let secStripSlice = String(connectionsSrc[secStripStart.upperBound..<secStripEnd.lowerBound])
        precondition(
            secStripSlice.components(separatedBy: ".aetherButton()").count - 1 >= 3,
            "connectionsSecondaryFilterStrip must apply .aetherButton() to Rule Filter, Close Selected, and Export menus"
        )
        guard let transportEnd = connectionsSrc.range(of: "private func exportConnections(", range: secStripEnd.upperBound..<connectionsSrc.endIndex) else {
            preconditionFailure("Could not locate transportChip in ConnectionsPageView.swift")
        }
        let transportSlice = String(connectionsSrc[secStripEnd.upperBound..<transportEnd.lowerBound])
        precondition(
            transportSlice.contains(".buttonStyle(.aetherLiquidChip)"),
            "ConnectionsPageView transportChip must use .buttonStyle(.aetherLiquidChip)"
        )

        // 13. Settings Privacy, Diagnostics, Updates, Uninstall buttons & titlebar backing.
        for diagID in ["rerun-diagnostics", "show-node-inventory", "view-logs", "export-diagnostics"] {
            guard let idRange = diagSrc.range(of: "\"\(diagID)\"") else {
                preconditionFailure("Missing \(diagID) in SupportDiagnosticsView.swift")
            }
            let prefixStart = diagSrc.index(idRange.lowerBound, offsetBy: -min(260, diagSrc.distance(from: diagSrc.startIndex, to: idRange.lowerBound)))
            let prefix = String(diagSrc[prefixStart..<idRange.lowerBound])
            precondition(
                prefix.contains(".aetherButton("),
                "SupportDiagnosticsView \(diagID) button must apply .aetherButton()"
            )
        }
        guard let checkUpdatesID = distSrc.range(of: "\"check-for-updates-button\"") else {
            preconditionFailure("Missing check-for-updates-button in IndependentDistributionView.swift")
        }
        let checkUpdatesPrefix = String(distSrc[distSrc.index(checkUpdatesID.lowerBound, offsetBy: -min(260, distSrc.distance(from: distSrc.startIndex, to: checkUpdatesID.lowerBound)))..<checkUpdatesID.lowerBound])
        precondition(
            checkUpdatesPrefix.contains(".aetherButton()"),
            "IndependentDistributionView Check Now button must apply .aetherButton()"
        )
        guard let uninstallID = uninstallSrc.range(of: "\"about-uninstall\"") else {
            preconditionFailure("Missing about-uninstall in AppUninstallView.swift")
        }
        let uninstallPrefix = String(uninstallSrc[uninstallSrc.index(uninstallID.lowerBound, offsetBy: -min(260, uninstallSrc.distance(from: uninstallSrc.startIndex, to: uninstallID.lowerBound)))..<uninstallID.lowerBound])
        precondition(
            uninstallPrefix.contains(".aetherButton()"),
            "AppUninstallView Uninstall button must apply .aetherButton()"
        )
        guard let privacyShowID = privacySrc.range(of: "\"privacy-commitments-show\"") else {
            preconditionFailure("Missing privacy-commitments-show in PrivacyDisclosureView.swift")
        }
        let privacyShowPrefix = String(privacySrc[privacySrc.index(privacyShowID.lowerBound, offsetBy: -min(260, privacySrc.distance(from: privacySrc.startIndex, to: privacyShowID.lowerBound)))..<privacyShowID.lowerBound])
        precondition(
            privacyShowPrefix.contains(".aetherButton()"),
            "PrivacyDisclosureView Show… button must apply .aetherButton()"
        )
        guard let settingsViewStart = appSrc.range(of: "private struct SettingsView: View"),
              let settingsViewEnd = appSrc.range(of: "private var selectedSettings", range: settingsViewStart.upperBound..<appSrc.endIndex) else {
            preconditionFailure("Could not locate SettingsView body in AetherRouteApp.swift")
        }
        let settingsViewSlice = String(appSrc[settingsViewStart.upperBound..<settingsViewEnd.lowerBound])
        precondition(
            !settingsViewSlice.contains(".toolbarBackgroundVisibility(.visible, for: .windowToolbar)")
                && settingsViewSlice.contains("showsTitle: false"),
            "SettingsView must hide redundant toolbar chrome and centered title so sidebar controls and scrolling content stay clean"
        )

        // 14. Proxies page declutter: no broken region.flag tofu, unified control bar, gate untested sparklines.
        guard let facetStart = proxiesSrc.range(of: "private var facetFilterChipStrip: some View"),
              let facetEnd = proxiesSrc.range(of: "private func facetChip(", range: facetStart.upperBound..<proxiesSrc.endIndex) else {
            preconditionFailure("Could not locate facetFilterChipStrip in ProxiesPageView.swift")
        }
        let facetSlice = String(proxiesSrc[facetStart.upperBound..<facetEnd.lowerBound])
        precondition(
            !facetSlice.contains("region.flag")
                && facetSlice.contains("AetherRegionFlag.filterChipTitle(")
                && facetSlice.contains("Divider()"),
            "ProxiesPageView facetFilterChipStrip must use tofu-safe AetherRegionFlag.filterChipTitle( without raw region.flag and separate region/protocol chips"
        )
        guard let activeGroupStart = proxiesSrc.range(of: "private struct ActiveProxyGroupView"),
              let activeScrollStart = proxiesSrc.range(of: "proxy-node-scroll", range: activeGroupStart.upperBound..<proxiesSrc.endIndex) else {
            preconditionFailure("Could not locate ActiveProxyGroupView toolbar region")
        }
        let activeToolbarSlice = String(proxiesSrc[activeGroupStart.upperBound..<activeScrollStart.lowerBound])
        precondition(
            activeToolbarSlice.contains("AetherVisual.compactPanelRadius")
                && (activeToolbarSlice.contains("AetherVisual.dynamicPanelFill") || activeToolbarSlice.contains("AetherVisual.glassPanelFill")),
            "ActiveProxyGroupView must group toolbar and filter strip into a unified frosted control bar"
        )
        guard let latencyAccStart = proxiesSrc.range(of: "private struct ProxyNodeLatencyAccessory"),
              let sparklineLineEnd = proxiesSrc.range(of: "HStack(spacing: AetherVisual.s1)", range: latencyAccStart.upperBound..<proxiesSrc.endIndex) else {
            preconditionFailure("Could not locate ProxyNodeLatencyAccessory")
        }
        let latencyAccSlice = String(proxiesSrc[latencyAccStart.upperBound..<sparklineLineEnd.lowerBound])
        precondition(
            latencyAccSlice.contains("status != .untested"),
            "ProxyNodeLatencyAccessory must hide history sparklines when status == .untested"
        )

        // 15. Prevent legacy 15pt vertical scrollbar track from shifting page width on Overview connect/disconnect and Settings tab switches.
        guard let overviewStart = contentSrc.range(of: "private struct OverviewView: View"),
              let overviewEnd = contentSrc.range(of: "private var needsOnboarding", range: overviewStart.upperBound..<contentSrc.endIndex) else {
            preconditionFailure("Could not locate OverviewView")
        }
        let overviewSlice = String(contentSrc[overviewStart.upperBound..<overviewEnd.lowerBound])
        precondition(
            overviewSlice.contains(".scrollIndicators(.hidden)"),
            "OverviewView ScrollView must hide legacy scrollbar gutter so width never flickers between connected and disconnected states"
        )
        guard let formStart = visualSysSrc.range(of: "struct AetherGlassFormStyle: FormStyle"),
              let formEnd = visualSysSrc.range(of: "private struct AetherGlassFormSection", range: formStart.upperBound..<visualSysSrc.endIndex) else {
            preconditionFailure("Could not locate AetherGlassFormStyle")
        }
        let formSlice = String(visualSysSrc[formStart.upperBound..<formEnd.lowerBound])
        precondition(
            formSlice.contains(".scrollIndicators(.hidden)"),
            "AetherGlassFormStyle ScrollView must hide legacy scrollbar gutter so Settings panes keep identical width"
        )

        // 16. Main-page ScrollViews hide legacy scrollbar gutters across card pages,
        // while LiveLogsPageView preserves automatic bidirectional scrollbars for long log lines.
        for (name, src) in [
            ("ProfilesPageView.swift", profilesSrc),
            ("ProxiesPageView.swift", proxiesSrc),
            ("RulesPageView.swift", rulesSrc),
            ("DNSPageView.swift", dnsSrc),
        ] {
            precondition(
                src.contains(".scrollIndicators(.hidden)"),
                "\(name) ScrollView must hide legacy scrollbar gutter"
            )
        }
        precondition(
            logsSrc.contains(".scrollIndicators(.automatic)"),
            "LiveLogsPageView.swift bidirectional log stream must show automatic scrollbars"
        )

        // 17. Connections header buttons unify on compact 32pt height.
        for connID in ["connections-view-menu", "connections-clear-recently-closed", "connections-more-menu"] {
            guard let idRange = connectionsSrc.range(of: "\"\(connID)\"") else {
                preconditionFailure("Missing \(connID) in ConnectionsPageView.swift")
            }
            let prefix = String(connectionsSrc[connectionsSrc.index(idRange.lowerBound, offsetBy: -min(260, connectionsSrc.distance(from: connectionsSrc.startIndex, to: idRange.lowerBound)))..<idRange.lowerBound])
            precondition(
                prefix.contains(".buttonStyle(.aetherGlassCapsule(tier: .compact))"),
                "ConnectionsPageView \(connID) must use .buttonStyle(.aetherGlassCapsule(tier: .compact))"
            )
        }

        // 18. Latency preset URL dropdown uses .aetherButton().
        guard let presetRange = appSrc.range(of: "LatencyTestPreferences.presetProbeURLs") else {
            preconditionFailure("Could not locate LatencyTestPreferences.presetProbeURLs menu in AetherRouteApp.swift")
        }
        let presetSuffix = String(appSrc[presetRange.upperBound..<appSrc.index(presetRange.upperBound, offsetBy: min(700, appSrc.distance(from: presetRange.upperBound, to: appSrc.endIndex)))])
        precondition(
            presetSuffix.contains(".aetherButton()"),
            "Latency test URL preset menu must apply .aetherButton()"
        )

        // 19. Frosted glass surfaces, Accordion expand, and Liquid Chip parity.
        guard let profHoverStart = profilesSrc.range(of: "private struct ManagedProfileRowHoverModifier") else {
            preconditionFailure("Could not locate ManagedProfileRowHoverModifier")
        }
        let profHoverSlice = String(profilesSrc[profHoverStart.upperBound..<profilesSrc.index(profHoverStart.upperBound, offsetBy: min(650, profilesSrc.distance(from: profHoverStart.upperBound, to: profilesSrc.endIndex)))])
        precondition(
            (profHoverSlice.contains("AetherVisual.dynamicPanelFill") || profHoverSlice.contains("AetherVisual.glassPanelFill"))
                && (profHoverSlice.contains("AetherVisual.dynamicPanelHoverFill") || profHoverSlice.contains("AetherVisual.glassPanelHoverFill"))
                && !profHoverSlice.contains("AetherVisual.cardFill"),
            "ProfilesPageView row cards must lift with dynamicPanelHoverFill / glassPanelHoverFill on hover instead of recessed AetherVisual.cardFill"
        )
        guard let proxyHoverStart = proxiesSrc.range(of: "private var cardFill:") ?? proxiesSrc.range(of: "private var cardFill: Color"),
              let proxyHoverEnd = proxiesSrc.range(of: "private struct OptionalChainedProxyActionModifier", range: proxyHoverStart.upperBound..<proxiesSrc.endIndex) else {
            preconditionFailure("Could not locate ProxiesPageView cardFill / listRowFill")
        }
        let proxyHoverSlice = String(proxiesSrc[proxyHoverStart.upperBound..<proxyHoverEnd.lowerBound])
        precondition(
            (proxyHoverSlice.contains("AetherVisual.dynamicPanelHoverFill") || proxyHoverSlice.contains("AetherVisual.glassPanelHoverFill")) && !proxyHoverSlice.contains("AetherVisual.cardFill"),
            "ProxiesPageView node cards and list rows must lift with dynamicPanelHoverFill / glassPanelHoverFill on hover instead of recessed AetherVisual.cardFill"
        )
        guard let paletteResultsStart = paletteSrc.range(of: "private var resultsShell: some View"),
              let paletteResultsEnd = paletteSrc.range(of: "private func moveSelection", range: paletteResultsStart.upperBound..<paletteSrc.endIndex) else {
            preconditionFailure("Could not locate CommandPaletteView.resultsShell")
        }
        let paletteResultsSlice = String(paletteSrc[paletteResultsStart.upperBound..<paletteResultsEnd.lowerBound])
        precondition(
            paletteResultsSlice.contains(".background(AetherVisual.dynamicPopoverCardFill, in: listWellShape)")
                || paletteResultsSlice.contains(".background(reduceTransparency ? AetherVisual.panelFill : AetherVisual.popoverCardFill, in: listWellShape)"),
            "CommandPaletteView resultsShell list well must use dynamicPopoverCardFill / translucent popoverCardFill with accessibilityReduceTransparency fallback"
        )
        guard let outletCellStart = connectionsSrc.range(of: "private struct ConnectionOutletCell: View"),
              let outletCellEnd = connectionsSrc.range(of: "private struct ConnectionTrafficCell", range: outletCellStart.upperBound..<connectionsSrc.endIndex) else {
            preconditionFailure("Could not locate ConnectionOutletCell in ConnectionsPageView.swift")
        }
        let outletCellSlice = String(connectionsSrc[outletCellStart.upperBound..<outletCellEnd.lowerBound])
        precondition(
            outletCellSlice.contains("AetherRegionCode(") && outletCellSlice.contains("case let .proxied("),
            "ConnectionsPageView ConnectionOutletCell must render AetherRegionCode flags for proxied outlet nodes"
        )
        precondition(
            appUpdateSrc.contains("AetherWindowFrostedBackdropView()")
                && appUpdateSrc.contains("AetherVisual.glassPanelFill")
                && appUpdateSrc.contains("accessibilityReduceTransparency"),
            "AppUpdateWindowView must use AetherWindowFrostedBackdropView and AetherVisual.glassPanelFill with accessibilityReduceTransparency fallback"
        )
        for (fileName, fileSrc) in [
            ("MITMRulesSheet.swift", mitmRulesSrc),
            ("MITMHTTPWorkbenchSheet.swift", mitmWorkbenchSrc),
            ("ThirdPartyLicensesView.swift", licensesSrc)
        ] {
            precondition(
                !fileSrc.contains("Color(nsColor: .textBackgroundColor)") && fileSrc.contains("AetherVisual.cardFill"),
                "\(fileName) must replace legacy opaque textBackgroundColor wells with AetherVisual.cardFill"
            )
        }
        guard let chipFillStart = proxiesSrc.range(of: "private var chipFill:") ?? proxiesSrc.range(of: "private var chipFill: Color") else {
            preconditionFailure("Could not locate chipFill in ProxiesPageView.swift")
        }
        let chipFillSlice = String(proxiesSrc[chipFillStart.upperBound..<proxiesSrc.index(chipFillStart.upperBound, offsetBy: min(260, proxiesSrc.distance(from: chipFillStart.upperBound, to: proxiesSrc.endIndex)))])
        precondition(
            chipFillSlice.contains("AetherVisual.dynamicControlGlassFill") || chipFillSlice.contains("AetherVisual.controlGlassFill"),
            "ProxiesPageView ProxyGroupTabButton selected chipFill must use dynamicControlGlassFill / controlGlassFill"
        )
        precondition(
            updateViewSrc.contains(".background(AetherVisual.dynamicPanelFill)") || updateViewSrc.contains(".background(AetherVisual.glassPanelFill)"),
            "UpdateAvailableBannerView must use dynamicPanelFill / translucent glassPanelFill"
        )
        precondition(
            quickDiagSrc.contains("accordionExpandSpring") && quickDiagSrc.contains("AetherVisual.accordionExpand("),
            "OverviewQuickDiagnosticsCard must match OverviewEgressRow accordionExpand animation"
        )
        precondition(
            dnsSrc.contains(".buttonStyle(.aetherLiquidChip)") && rulesSrc.contains(".buttonStyle(.aetherLiquidChip)"),
            "DNSPageView and RulesPageView inline action menus must use .buttonStyle(.aetherLiquidChip)"
        )
    }

    @MainActor
    private static func testWindowTransparencyPersistenceAndFallback() {
        precondition(
            AppWindowTransparencyController.range == 0.0...1.0,
            "AppWindowTransparencyController.range must be 0.0...1.0"
        )
        precondition(
            abs(AppWindowTransparencyController.defaultTransparency - 0.35) < 0.0001,
            "AppWindowTransparencyController.defaultTransparency must be 0.35"
        )
        precondition(
            AppWindowTransparencyController.storageKey == "AetherRouteWindowTransparency",
            "Unexpected transparency storageKey"
        )

        let suite = "com.aetherroute.test.window-transparency"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            let plistURL = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Preferences/\(suite).plist")
            try? FileManager.default.removeItem(at: plistURL)
        }

        let initial = AppWindowTransparencyController(defaults: defaults)
        precondition(
            abs(initial.transparency - 0.35) < 0.0001 && initial.isDefault,
            "Fresh transparency controller must default to 0.35"
        )
        precondition(
            initial.tier == .frosted,
            "Fresh transparency controller tier must be .frosted"
        )

        let expectedTiers: [(Double, AppWindowTransparencyTier)] = [
            (0.0, .solid),
            (0.35, .frosted),
            (0.70, .clear),
            (1.0, .ultraClear),
        ]
        for (value, tier) in expectedTiers {
            initial.setTransparency(value)
            precondition(
                abs(initial.transparency - value) < 0.0001,
                "setTransparency(\(value)) did not update transparency"
            )
            precondition(
                initial.tier == tier,
                "Expected tier \(tier) at transparency \(value), got \(initial.tier)"
            )
            let reloaded = AppWindowTransparencyController(defaults: defaults)
            precondition(
                abs(reloaded.transparency - value) < 0.0001,
                "Persisted transparency did not reload as \(value)"
            )
        }

        initial.setTransparency(-0.5)
        precondition(abs(initial.transparency - 0.0) < 0.0001, "Low out-of-range must clamp to 0.0")
        initial.setTransparency(1.8)
        precondition(abs(initial.transparency - 1.0) < 0.0001, "High out-of-range must clamp to 1.0")

        precondition(
            abs(initial.effectiveTransparency(reduceTransparency: true) - 0.0) < 0.0001,
            "Reduce Transparency must force effectiveTransparency to 0.0"
        )
        precondition(
            abs(initial.effectiveTransparency(reduceTransparency: false) - 1.0) < 0.0001,
            "effectiveTransparency without Reduce Transparency must preserve controller value"
        )

        initial.resetToDefault()
        precondition(
            abs(initial.transparency - 0.35) < 0.0001 && initial.isDefault,
            "resetToDefault() must restore 0.35"
        )

        defaults.set("bad", forKey: AppWindowTransparencyController.storageKey)
        let invalidString = AppWindowTransparencyController(defaults: defaults)
        precondition(
            abs(invalidString.transparency - 0.35) < 0.0001,
            "Invalid stored type must fall back to 0.35"
        )

        defaults.set(Double.nan, forKey: AppWindowTransparencyController.storageKey)
        let invalidNaN = AppWindowTransparencyController(defaults: defaults)
        precondition(
            abs(invalidNaN.transparency - 0.35) < 0.0001,
            "NaN stored transparency must fall back to 0.35"
        )

        defaults.set(Double.infinity, forKey: AppWindowTransparencyController.storageKey)
        let invalidInf = AppWindowTransparencyController(defaults: defaults)
        precondition(
            abs(invalidInf.transparency - 0.35) < 0.0001,
            "Infinite stored transparency must fall back to 0.35"
        )
    }

    private static func testWindowTransparencyOpticalCurvesMonotonicity() {
        let samples: [Double] = [0.0, 0.15, 0.35, 0.55, 0.70, 0.85, 1.0]

        precondition(abs(AetherWindowTransparencyMetrics.backdropBlurAlpha(for: 0.0) - 0.0) < 0.0001)
        precondition(abs(AetherWindowTransparencyMetrics.backdropBlurAlpha(for: 0.35) - 1.0) < 0.0001)
        let blur70 = AetherWindowTransparencyMetrics.backdropBlurAlpha(for: 0.70)
        let blur100 = AetherWindowTransparencyMetrics.backdropBlurAlpha(for: 1.0)
        precondition(
            blur70 < 1.0 && blur100 < blur70 && blur100 >= 0.30 - 0.0001 && blur100 <= 0.40,
            "backdropBlurAlpha must strictly decrease 0.35->0.70->1.0 and preserve Crystal readability floor (>= 0.30), got \(blur100)"
        )

        precondition(abs(AetherWindowTransparencyMetrics.sidebarBlurAlpha(for: 0.35) - 1.0) < 0.0001)
        precondition(abs(AetherWindowTransparencyMetrics.sidebarBlurAlpha(for: 1.0) - 0.20) < 0.0001)

        for isDark in [false, true] {
            var prevTint = Double.infinity
            var prevPanel = Double.infinity
            var prevHover = Double.infinity
            var prevPopover = Double.infinity
            var prevControl = Double.infinity
            var prevPopoverControl = Double.infinity

            for t in samples {
                let tint = AetherWindowTransparencyMetrics.windowBackdropTintAlpha(for: t, isDark: isDark)
                let panel = AetherWindowTransparencyMetrics.panelFillAlpha(for: t, isDark: isDark)
                let hover = AetherWindowTransparencyMetrics.panelHoverFillAlpha(for: t, isDark: isDark)
                let popover = AetherWindowTransparencyMetrics.popoverCardFillAlpha(for: t, isDark: isDark)
                let control = AetherWindowTransparencyMetrics.controlGlassFillAlpha(for: t, isDark: isDark)
                let popoverControl = AetherWindowTransparencyMetrics.popoverControlFillAlpha(for: t, isDark: isDark)

                precondition(tint <= prevTint + 1e-9, "windowBackdropTintAlpha must be non-increasing")
                precondition(panel <= prevPanel + 1e-9, "panelFillAlpha must be non-increasing")
                precondition(hover <= prevHover + 1e-9, "panelHoverFillAlpha must be non-increasing")
                precondition(popover <= prevPopover + 1e-9, "popoverCardFillAlpha must be non-increasing")
                precondition(control <= prevControl + 1e-9, "controlGlassFillAlpha must be non-increasing")
                precondition(popoverControl <= prevPopoverControl + 1e-9, "popoverControlFillAlpha must be non-increasing")

                prevTint = tint
                prevPanel = panel
                prevHover = hover
                prevPopover = popover
                prevControl = control
                prevPopoverControl = popoverControl
            }

            precondition(abs(AetherWindowTransparencyMetrics.windowBackdropTintAlpha(for: 0.35, isDark: isDark) - (isDark ? 0.48 : 0.44)) < 0.0001)
            precondition(abs(AetherWindowTransparencyMetrics.panelFillAlpha(for: 0.35, isDark: isDark) - (isDark ? 0.46 : 0.64)) < 0.0001)
            precondition(abs(AetherWindowTransparencyMetrics.panelHoverFillAlpha(for: 0.35, isDark: isDark) - (isDark ? 0.60 : 0.78)) < 0.0001)
            precondition(abs(AetherWindowTransparencyMetrics.popoverCardFillAlpha(for: 0.35, isDark: isDark) - (isDark ? 0.44 : 0.64)) < 0.0001)
            precondition(abs(AetherWindowTransparencyMetrics.controlGlassFillAlpha(for: 0.35, isDark: isDark) - (isDark ? 0.52 : 0.76)) < 0.0001)
            precondition(abs(AetherWindowTransparencyMetrics.popoverControlFillAlpha(for: 0.35, isDark: isDark) - (isDark ? 0.14 : 0.72)) < 0.0001)

            let panel100 = AetherWindowTransparencyMetrics.panelFillAlpha(for: 1.0, isDark: isDark)
            let tint100 = AetherWindowTransparencyMetrics.windowBackdropTintAlpha(for: 1.0, isDark: isDark)
            let expectedPanelFloor = isDark ? 0.24 : 0.28
            precondition(
                panel100 >= expectedPanelFloor - 0.0001 && panel100 <= 0.36,
                "100% panelFillAlpha must stay at/above Crystal readability floor (\(expectedPanelFloor)): \(panel100)"
            )
            precondition((0.03...0.14).contains(tint100), "100% windowBackdropTintAlpha out of range: \(tint100)")
        }

        precondition(abs(AetherWindowTransparencyMetrics.panelStrokeBoost(for: 0.0)) < 0.0001)
        precondition(abs(AetherWindowTransparencyMetrics.panelStrokeBoost(for: 0.35)) < 0.0001)
        precondition(AetherWindowTransparencyMetrics.panelStrokeBoost(for: 1.0) > 0.0)
        precondition(abs(AetherWindowTransparencyMetrics.secondaryTextContrastBoost(for: 0.0)) < 0.0001)
        precondition(abs(AetherWindowTransparencyMetrics.secondaryTextContrastBoost(for: 0.35)) < 0.0001)
        precondition(AetherWindowTransparencyMetrics.secondaryTextContrastBoost(for: 1.0) > 0.0)
    }

    @MainActor
    private static func testWindowTransparencySourceAndLayoutGuards(rootURL: URL) throws {
        let appDir = rootURL.appendingPathComponent("Sources/AetherRouteApp")
        let appSrc = try String(contentsOf: appDir.appendingPathComponent("AetherRouteApp.swift"), encoding: .utf8)
        let visualSysSrc = try String(contentsOf: appDir.appendingPathComponent("AetherRouteVisualSystem.swift"), encoding: .utf8)
        let transparencySrc = try String(contentsOf: appDir.appendingPathComponent("AppWindowTransparencyController.swift"), encoding: .utf8)

        guard let appSettingsStart = appSrc.range(of: "private var appearanceSettings: some View"),
              let appSettingsEnd = appSrc.range(of: "private var dockSettings: some View") else {
            preconditionFailure("Could not locate SettingsView.appearanceSettings")
        }
        let appSettingsSrc = String(appSrc[appSettingsStart.upperBound..<appSettingsEnd.lowerBound])
        precondition(
            appSettingsSrc.contains("WindowTransparencySettingsSection("),
            "SettingsView.appearanceSettings must embed WindowTransparencySettingsSection outside AtmosphereSettingsSection"
        )

        guard let wtSectionStart = appSrc.range(of: "private struct WindowTransparencySettingsSection: View") else {
            preconditionFailure("Could not locate WindowTransparencySettingsSection")
        }
        let wtSectionSrc = String(appSrc[wtSectionStart.upperBound..<appSrc.endIndex])
        precondition(
            wtSectionSrc.contains("AetherLensSlider(")
                && wtSectionSrc.contains("\"window-transparency-slider\"")
                && wtSectionSrc.contains("AppWindowTransparencyTier.allCases"),
            "WindowTransparencySettingsSection must use AetherLensSlider with window-transparency-slider and tier preset buttons"
        )

        precondition(
            transparencySrc.contains("AetherWindowTransparencyMetrics.backdropBlurAlpha(for: effective) >= 0.999"),
            "AppWindowTransparencyController.applyWindowBacking must keep main windows opaque whenever backdropBlurAlpha(for: effective) >= 0.999 to avoid extra alpha backing stores at default Frosted transparency"
        )
        precondition(
            visualSysSrc.contains("struct AetherDynamicSurfaceStyle: ShapeStyle")
                && visualSysSrc.contains("aetherEffectiveWindowTransparency"),
            "AetherRouteVisualSystem.swift must define AetherDynamicSurfaceStyle driven by aetherEffectiveWindowTransparency"
        )

        guard let backdropStart = visualSysSrc.range(of: "struct AetherWindowFrostedBackdropView: View"),
              let backdropEnd = visualSysSrc.range(of: "private struct WindowFrostedBackdropRepresentable", range: backdropStart.upperBound..<visualSysSrc.endIndex) else {
            preconditionFailure("Could not locate AetherWindowFrostedBackdropView")
        }
        let backdropSrc = String(visualSysSrc[backdropStart.upperBound..<backdropEnd.lowerBound])
        precondition(
            backdropSrc.contains("AppWindowTransparencyController")
                && backdropSrc.contains("reduceTransparency")
                && !backdropSrc.contains("Rectangle()"),
            "AetherWindowFrostedBackdropView must respond to AppWindowTransparencyController and reduceTransparency without allocating a full-window SwiftUI Rectangle backing store"
        )
        precondition(
            visualSysSrc.contains("class AetherBackdropTintNSView")
                && visualSysSrc.contains("windowBackdropTintNSColor")
                && visualSysSrc.contains("layerContentsRedrawPolicy = .never"),
            "AetherRouteVisualSystem.swift must render windowBackdropTint via zero-IOSurface CALayer in AetherBackdropTintNSView"
        )

        for t in [0.0, 0.35, 0.70, 1.0] {
            for scheme in [ColorScheme.light, .dark] {
                var env = EnvironmentValues()
                env.colorScheme = scheme
                env.aetherWindowTransparency = t
                let resolvedPanel = AetherVisual.dynamicPanelFill.resolve(in: env)
                let resolvedStroke = AetherVisual.panelStroke.resolve(in: env)
                let resolvedText = AetherVisual.secondaryText.resolve(in: env)
                _ = (resolvedStroke, resolvedText)

                let appearanceName: NSAppearance.Name = scheme == .dark ? .darkAqua : .aqua
                let rgba = resolveSRGB(resolvedPanel, appearanceName: appearanceName)
                let expectedAlpha = AetherWindowTransparencyMetrics.panelFillAlpha(for: t, isDark: scheme == .dark)
                precondition(
                    abs(Double(rgba.a) - expectedAlpha) < 0.02,
                    "dynamicPanelFill alpha mismatch at t=\(t), dark=\(scheme == .dark): got \(rgba.a), expected \(expectedAlpha)"
                )
            }
        }
    }
}
