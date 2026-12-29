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
        testColorStudyContinuousSpectrumAndWCAGContrast()
        testAtmospherePalettesAndGeometryRenderAcrossModes()
        try testAtmosphereSourceAndLayoutGuards(rootURL: rootURL)
        testWindowTransparencyPersistenceAndFallback()
        testWindowTransparencyOpticalCurvesMonotonicity()
        try testWindowTransparencySourceAndLayoutGuards(rootURL: rootURL)
        testLiveColorStudyWindowAndPanelReactivity()

        print("All AtmosphereTests passed.")
    }

    @MainActor
    private static func testFlightScenes(root: URL) throws {
        let app = root.appendingPathComponent("Sources/AetherRouteApp")
        for borderlessFile in ["ContentView.swift", "AetherRouteApp.swift", "AetherAtmosphereView.swift"] {
            let source = try String(contentsOf: app.appendingPathComponent(borderlessFile), encoding: .utf8)
            precondition(!source.contains("AtmosphereLandscape("), "\(borderlessFile) must not mount local clipped AtmosphereLandscape banners")
        }
        let content = try String(contentsOf: app.appendingPathComponent("ContentView.swift"), encoding: .utf8)
        precondition(content.contains("overview-connected-outlet") && content.contains("overview-status-title"),
                     "Connected outlet and connection status must be distinct elements")
    }

    private static func resolveRepoRoot() -> URL {
        if let envRoot = ProcessInfo.processInfo.environment["AETHERROUTE_REPO_ROOT"] {
            return URL(fileURLWithPath: envRoot, isDirectory: true)
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    }

    private static func testAtmosphereStyleCatalog() {
        let expected: [AppAtmosphereStyle] = [
            .classic,
            .cashmereSand,
            .velvetBordeaux,
            .nordicFjord,
            .smokedIris,
            .amberDusk,
            .champagneSlate,
            .venetianClay,
            .silverNoir,
            .obsidianPine,
            .kyotoMatcha,
        ]
        precondition(
            AppAtmosphereStyle.allCases == expected,
            "v4.0 must expose Pure Default (.classic) + all 10 Quiet Luxury Color Studies in canonical order: got \(AppAtmosphereStyle.allCases)"
        )
        precondition(
            AppAtmosphereStyle.defaultStyle == .classic,
            "Default theme must be .classic (Pure Default White & Black)"
        )
        precondition(
            AppAtmosphereStyle.spectrumStudies.count == 10 && !AppAtmosphereStyle.classic.isSpectrumTheme,
            "spectrumStudies must contain the 10 living spectrum themes while .classic stays pure monochrome"
        )

        let expectedHexes: [AppAtmosphereStyle: [String]] = [
            .classic: ["#FFFFFF", "#EFEFF4", "#2C2C32", "#101013"],
            .cashmereSand: ["#F6F1E9", "#DFD1BF", "#9D8C7A", "#2F2721"],
            .velvetBordeaux: ["#F6ECEE", "#D5A7B1", "#7E3546", "#2A0E16"],
            .nordicFjord: ["#EDF3F7", "#A3BED0", "#3A617E", "#0F1F2E"],
            .smokedIris: ["#F2EEF6", "#C8BCD6", "#6D5B7E", "#22192B"],
            .amberDusk: ["#FAF2E2", "#E4BE82", "#A66332", "#2C170C"],
            .champagneSlate: ["#F9F5EB", "#E2D4B7", "#8B8780", "#242321"],
            .venetianClay: ["#F8ECE4", "#DFB39E", "#A85848", "#3B1E1B"],
            .silverNoir: ["#F5F5F3", "#C4C5C1", "#5A5C60", "#131416"],
            .obsidianPine: ["#E8EFEA", "#8FA89B", "#1E4D45", "#0B1F1C"],
            .kyotoMatcha: ["#F5F3E8", "#C9CFAF", "#68734A", "#252A18"],
        ]

        var seenNumbers = Set<String>()
        for style in AppAtmosphereStyle.allCases {
            precondition(
                style.tierHexStrings == expectedHexes[style],
                "Tier HEX mismatch for \(style.rawValue): got \(style.tierHexStrings), expected \(String(describing: expectedHexes[style]))"
            )
            precondition(
                seenNumbers.insert(style.studyNumber).inserted && style.studyNumber.count == 2,
                "Duplicate or malformed studyNumber \(style.studyNumber) for \(style.rawValue)"
            )
            precondition(
                !style.englishLead.isEmpty && !style.englishAccent.isEmpty,
                "englishLead/englishAccent must be non-empty for \(style.rawValue)"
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
        precondition(initial.style == .classic && initial.isMotionEnabled, "Fresh controller must default to .classic with living motion ready")

        for style in AppAtmosphereStyle.allCases {
            initial.select(style)
            precondition(initial.style == style, "select(\(style.rawValue)) did not update style")
            let reloaded = AppAtmosphereController(defaults: defaults)
            precondition(reloaded.style == style, "Persisted style did not reload as \(style.rawValue)")
        }

        defaults.set("nonexistent-theme-xyz", forKey: AppAtmosphereController.storageKey)
        let fallback = AppAtmosphereController(defaults: defaults)
        precondition(fallback.style == .classic, "Unknown persisted value must fall back to .classic")

        let legacyMigrations: [(String, AppAtmosphereStyle)] = [
            ("none", .classic),
            ("off", .classic),
            ("aether", .silverNoir),
            ("amber", .amberDusk),
            ("firefly", .amberDusk),
            ("winter", .nordicFjord),
            ("caustics", .nordicFjord),
            ("rain", .nordicFjord),
            ("aurora", .obsidianPine),
            ("prism", .smokedIris),
        ]
        for (legacyKey, expectedTarget) in legacyMigrations {
            defaults.set(legacyKey, forKey: AppAtmosphereController.storageKey)
            let migrated = AppAtmosphereController(defaults: defaults)
            precondition(
                migrated.style == expectedTarget,
                "Legacy '\(legacyKey)' must migrate cleanly to \(expectedTarget.rawValue), got \(migrated.style.rawValue)"
            )
        }

        precondition(
            AppAtmosphereController.intensityRange == 0.0...1.0,
            "intensityRange must be 0.0...1.0 for full 0%-100% spectrum scrubbing"
        )
        precondition(
            abs(AppAtmosphereController.defaultIntensity - 0.78) < 0.001,
            "defaultIntensity must be 0.78"
        )
        defaults.removeObject(forKey: AppAtmosphereController.intensityStorageKey)
        let freshIntensity = AppAtmosphereController(defaults: defaults)
        precondition(
            abs(freshIntensity.intensity - 0.78) < 0.001,
            "Fresh controller intensity must default to 0.78, got \(freshIntensity.intensity)"
        )
        for samplePos in [0.0, 0.15, 0.50, 0.82, 1.0] {
            freshIntensity.setIntensity(samplePos)
            precondition(
                abs(freshIntensity.intensity - samplePos) < 0.001,
                "setIntensity(\(samplePos)) must update intensity"
            )
            let reloadedPos = AppAtmosphereController(defaults: defaults)
            precondition(
                abs(reloadedPos.intensity - samplePos) < 0.001,
                "Persisted intensity must reload as \(samplePos)"
            )
        }
        freshIntensity.setIntensity(-0.25)
        precondition(
            abs(freshIntensity.intensity - 0.0) < 0.001,
            "Out-of-range low intensity must clamp to 0.0"
        )
        freshIntensity.setIntensity(2.5)
        precondition(
            abs(freshIntensity.intensity - 1.0) < 0.001,
            "Out-of-range high intensity must clamp to 1.0"
        )
        freshIntensity.selectPhase(.obsidian)
        precondition(freshIntensity.phase == .obsidian && abs(freshIntensity.intensity - 0.15) < 0.001)
        freshIntensity.selectPhase(.pigment)
        precondition(freshIntensity.phase == .pigment && abs(freshIntensity.intensity - 0.50) < 0.001)
        freshIntensity.selectPhase(.silk)
        precondition(freshIntensity.phase == .silk && abs(freshIntensity.intensity - 0.82) < 0.001)

        freshIntensity.setMotionEnabled(false)
        precondition(!freshIntensity.isMotionEnabled, "setMotionEnabled(false) must update isMotionEnabled")
        let reloadedMotion = AppAtmosphereController(defaults: defaults)
        precondition(!reloadedMotion.isMotionEnabled, "Persisted isMotionEnabled=false must reload")

        freshIntensity.select(.velvetBordeaux)
        freshIntensity.resetToDefault()
        precondition(
            freshIntensity.style == .classic && abs(freshIntensity.intensity - 0.78) < 0.001 && freshIntensity.isMotionEnabled,
            "resetToDefault() must restore (.classic, 0.78, motion=true)"
        )

        defaults.set("invalid", forKey: AppAtmosphereController.intensityStorageKey)
        let invalidStored = AppAtmosphereController(defaults: defaults)
        precondition(
            abs(invalidStored.intensity - 0.78) < 0.001,
            "Invalid persisted intensity must fall back to 0.78"
        )
    }

    private static func relativeLuminance(_ rgb: AetherSRGB) -> Double {
        func linear(_ c: Double) -> Double {
            let clamped = min(max(c, 0.0), 1.0)
            return clamped <= 0.03928 ? clamped / 12.92 : pow((clamped + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb.r) + 0.7152 * linear(rgb.g) + 0.0722 * linear(rgb.b)
    }

    private static func wcagContrast(_ a: AetherSRGB, _ b: AetherSRGB) -> Double {
        let l1 = relativeLuminance(a)
        let l2 = relativeLuminance(b)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    private static func rgbDistance(_ a: AetherSRGB, _ b: AetherSRGB) -> Double {
        let dr = a.r - b.r
        let dg = a.g - b.g
        let db = a.b - b.b
        return sqrt(dr * dr + dg * dg + db * db)
    }

    @MainActor
    private static func renderBitmapHash<V: View>(
        _ view: V,
        size: NSSize,
        appearanceName: NSAppearance.Name
    ) -> UInt64 {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.appearance = NSAppearance(named: appearanceName)
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            preconditionFailure("Failed to allocate bitmapImageRepForCachingDisplay")
        }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let ptr = rep.bitmapData else {
            preconditionFailure("Missing bitmapData")
        }
        let byteCount = rep.bytesPerPlane
        var hash: UInt64 = 14695981039346656037
        let strideStep = max(1, byteCount / 16_384)
        var idx = 0
        while idx < byteCount {
            hash ^= UInt64(ptr[idx])
            hash &*= 1099511628211
            idx += strideStep
        }
        return hash
    }

    @MainActor
    private static func testColorStudyContinuousSpectrumAndWCAGContrast() {
        // 1. Pure Default (.classic) zero-optics baseline + Continuous 0% -> 50% -> 100% chromatic shift across all 10 Spectrum Color Studies.
        for isDark in [false, true] {
            let classicSample = AetherColorStudySpectrum.sample(style: .classic, position: 0.78, isDark: isDark)
            precondition(
                classicSample.opticsIntensity == 0.0,
                "Pure Default (.classic) must keep opticsIntensity == 0.0"
            )

            var midPulseFingerprints = Set<String>()
            for style in AppAtmosphereStyle.spectrumStudies {
                let s15 = AetherColorStudySpectrum.sample(style: style, position: 0.15, isDark: isDark)
                let s50 = AetherColorStudySpectrum.sample(style: style, position: 0.50, isDark: isDark)
                let s85 = AetherColorStudySpectrum.sample(style: style, position: 0.85, isDark: isDark)

                precondition(
                    s15.opticsIntensity > 0 && s15.waveFrontRatio < s50.waveFrontRatio && s50.waveFrontRatio < s85.waveFrontRatio,
                    "waveFrontRatio must advance strictly with slider position for \(style.rawValue)"
                )
                precondition(
                    rgbDistance(s15.chipSelectedRGB, s50.chipSelectedRGB) >= 0.02
                        && rgbDistance(s50.chipSelectedRGB, s85.chipSelectedRGB) >= 0.02
                        && rgbDistance(s15.chipSelectedRGB, s85.chipSelectedRGB) >= 0.04,
                    "chipSelectedRGB must shift continuously across 15% -> 50% -> 85% for \(style.rawValue) (dark=\(isDark))"
                )
                precondition(
                    rgbDistance(s15.pulsePrimaryRGB, s85.pulsePrimaryRGB) >= 0.03,
                    "pulsePrimaryRGB must shift across 15% -> 85% for \(style.rawValue) (dark=\(isDark))"
                )

                let fp = String(
                    format: "%.3f-%.3f-%.3f|%.3f-%.3f-%.3f",
                    s50.pulsePrimaryRGB.r, s50.pulsePrimaryRGB.g, s50.pulsePrimaryRGB.b,
                    s50.chipSelectedRGB.r, s50.chipSelectedRGB.g, s50.chipSelectedRGB.b
                )
                precondition(
                    midPulseFingerprints.insert(fp).inserted,
                    "Duplicate 50% Color Study palette fingerprint for \(style.rawValue) (dark=\(isDark)): \(fp)"
                )
            }
        }

        // 2. 110-point WCAG contrast gate (all 11 themes x Light/Dark x 5 spectrum stops + white CTA button contrast).
        let pureWhite = AetherSRGB(r: 1.0, g: 1.0, b: 1.0)
        for style in AppAtmosphereStyle.allCases {
            for isDark in [false, true] {
                let secondaryGray = isDark ? AetherSRGB(r: 0.72, g: 0.72, b: 0.74) : AetherSRGB(r: 0.32, g: 0.32, b: 0.34)
                for stop in [0.0, 0.25, 0.50, 0.75, 1.0] {
                    let sample = AetherColorStudySpectrum.sample(style: style, position: stop, isDark: isDark)
                    let primaryVsStage = wcagContrast(sample.primaryInkRGB, sample.stageRGB)
                    let primaryVsPanel = wcagContrast(sample.primaryInkRGB, sample.panelSolidRGB)
                    let secondaryVsPanel = wcagContrast(secondaryGray, sample.panelSolidRGB)
                    precondition(
                        primaryVsStage >= 7.0 && primaryVsPanel >= 7.0,
                        "Primary ink contrast fell below WCAG AAA (7.0:1) for \(style.rawValue) at \(stop) (dark=\(isDark)): stage=\(primaryVsStage), panel=\(primaryVsPanel)"
                    )
                    precondition(
                        secondaryVsPanel >= 4.5,
                        "Secondary ink contrast fell below WCAG AA (4.5:1) for \(style.rawValue) at \(stop) (dark=\(isDark)): panel=\(secondaryVsPanel)"
                    )
                    if style.isSpectrumTheme {
                        let ctaWhiteContrast = wcagContrast(pureWhite, sample.prominentAccentRGB)
                        precondition(
                            ctaWhiteContrast >= 4.6,
                            "Prominent CTA white-label contrast fell below 4.6:1 for \(style.rawValue) at \(stop): \(ctaWhiteContrast)"
                        )
                    }
                }
            }
        }

        // 3. Offscreen rendered pixel hash deduplication across all 10 Color Studies AND across 15%/50%/85% drag positions.
        let cardSize = NSSize(width: 360, height: 168)
        for (scheme, appName) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            var themeHashes = Set<UInt64>()
            for style in AppAtmosphereStyle.allCases {
                let h = renderBitmapHash(
                    AetherColorStudyPreviewCard(style: style, position: 0.68, onScrubPosition: nil)
                        .environment(\.colorScheme, scheme),
                    size: cardSize,
                    appearanceName: appName
                )
                precondition(
                    themeHashes.insert(h).inserted,
                    "Rendered AetherColorStudyPreviewCard produced duplicate pixels for \(style.rawValue) in \(scheme)"
                )
            }
        }

        for style in [AppAtmosphereStyle.silverNoir, .nordicFjord, .velvetBordeaux, .amberDusk, .obsidianPine] {
            var stopHashes = Set<UInt64>()
            for stop in [0.15, 0.50, 0.85] {
                let h = renderBitmapHash(
                    AetherColorStudyPreviewCard(style: style, position: stop, onScrubPosition: nil)
                        .environment(\.colorScheme, .dark),
                    size: cardSize,
                    appearanceName: .darkAqua
                )
                precondition(
                    stopHashes.insert(h).inserted,
                    "Dragging \(style.rawValue) to \(stop) did not change rendered preview pixels"
                )
            }
        }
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
            (0.58...0.78).contains(lightGlass.a),
            "glassPanelFill light alpha must be translucent, got \(lightGlass.a)"
        )
        let darkGlass = resolveSRGB(AetherVisual.glassPanelFill, appearanceName: .darkAqua)
        precondition(
            (0.40...0.60).contains(darkGlass.a),
            "glassPanelFill dark alpha must be translucent, got \(darkGlass.a)"
        )
        let lightHoverGlass = resolveSRGB(AetherVisual.glassPanelHoverFill, appearanceName: .aqua)
        precondition(
            (0.72...0.92).contains(lightHoverGlass.a) && lightHoverGlass.a > lightGlass.a,
            "glassPanelHoverFill light alpha must lift above glassPanelFill, got \(lightHoverGlass.a)"
        )
        let darkHoverGlass = resolveSRGB(AetherVisual.glassPanelHoverFill, appearanceName: .darkAqua)
        precondition(
            (0.54...0.74).contains(darkHoverGlass.a) && darkHoverGlass.a > darkGlass.a,
            "glassPanelHoverFill dark alpha must lift above glassPanelFill, got \(darkHoverGlass.a)"
        )
        let lightPopoverCard = resolveSRGB(AetherVisual.popoverCardFill, appearanceName: .aqua)
        precondition(
            (0.55...1.0).contains(lightPopoverCard.a),
            "popoverCardFill light alpha must be legible, got \(lightPopoverCard.a)"
        )
        let darkPopoverCard = resolveSRGB(AetherVisual.popoverCardFill, appearanceName: .darkAqua)
        precondition(
            (0.36...1.0).contains(darkPopoverCard.a),
            "popoverCardFill dark alpha must be legible, got \(darkPopoverCard.a)"
        )
        let lightPopoverControl = resolveSRGB(AetherVisual.popoverControlFill, appearanceName: .aqua)
        precondition(
            (0.62...0.90).contains(lightPopoverControl.a),
            "popoverControlFill light alpha must be translucent, got \(lightPopoverControl.a)"
        )
        let darkPopoverControl = resolveSRGB(AetherVisual.popoverControlFill, appearanceName: .darkAqua)
        precondition(
            (0.08...0.26).contains(darkPopoverControl.a),
            "popoverControlFill dark alpha must be airy translucent, got \(darkPopoverControl.a)"
        )
        let lightBackdropTint = resolveSRGB(AetherVisual.windowBackdropTint, appearanceName: .aqua)
        precondition(
            (0.30...0.68).contains(lightBackdropTint.a),
            "windowBackdropTint light alpha must gently veil behind-window frost, got \(lightBackdropTint.a)"
        )
        let darkBackdropTint = resolveSRGB(AetherVisual.windowBackdropTint, appearanceName: .darkAqua)
        precondition(
            (0.34...0.72).contains(darkBackdropTint.a),
            "windowBackdropTint dark alpha must gently veil behind-window frost, got \(darkBackdropTint.a)"
        )

        verifyFiniteHosting(
            AetherWindowFrostedBackdropView(),
            widths: [0, 320, 960],
            height: 640,
            name: "AetherWindowFrostedBackdropView"
        )
        verifyFiniteHosting(
            AetherAtmosphereBackdropView(overrideStyle: AppAtmosphereStyle.silverNoir, isLive: false, isCompact: false),
            widths: [0, 320, 960],
            height: 640,
            name: "AetherAtmosphereBackdropView(.silverNoir)"
        )
        verifyFiniteHosting(
            AetherColorStudyPreviewCard(style: .nordicFjord, position: 0.78, onScrubPosition: nil),
            widths: [0, 320, 520, 960],
            height: 176,
            name: "AetherColorStudyPreviewCard(.nordicFjord)"
        )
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
        precondition(!atmViewSrc.contains("TimelineView("), "AetherAtmosphereView.swift must not use TimelineView loops")
        precondition(!atmViewSrc.contains("CAEmitterLayer"), "AetherAtmosphereView.swift must not allocate CAEmitterLayer offscreen surface pools")

        precondition(
            !contentSrc.contains("AetherWindowAtmosphereAnchor"),
            "ContentView must NOT use AetherWindowAtmosphereAnchor"
        )
        guard let detailRange = contentSrc.range(of: "private var detail: some View"),
              let switchRange = contentSrc.range(of: "switch section", range: detailRange.upperBound..<contentSrc.endIndex) else {
            preconditionFailure("Could not locate ContentView.detail / switch section")
        }
        let beforeSwitch = String(contentSrc[detailRange.upperBound..<switchRange.lowerBound])
        precondition(
            beforeSwitch.contains("AetherWindowFrostedBackdropView(")
                && !beforeSwitch.contains("AetherAtmosphereBackdropView("),
            "ContentView.detail must mount pure AetherWindowFrostedBackdropView without decorative atmosphere wallpaper layers"
        )
        let overviewBodyStart = contentSrc.range(of: "private struct OverviewView: View")!.upperBound
        let overviewBodyEnd = contentSrc.range(of: "private struct OverviewBentoTwoColumnLayout: Layout")!.lowerBound
        let overviewBody = String(contentSrc[overviewBodyStart..<overviewBodyEnd])
        precondition(
            !overviewBody.contains("AetherAtmosphereBackdropView("),
            "OverviewView must NOT mount AetherAtmosphereBackdropView"
        )

        // ConnectionHero corner accent + ConnectionMedallion ripple + Sidebar without per-row isSelected/matchedGeometryEffect animation
        guard let heroStart = contentSrc.range(of: "private struct ConnectionHero: View"),
              let heroEnd = contentSrc.range(of: "private struct HeroRouteCheckCapsule: View") else {
            preconditionFailure("Could not locate ConnectionHero")
        }
        let heroSrc = String(contentSrc[heroStart.upperBound..<heroEnd.lowerBound])
        precondition(
            !heroSrc.contains("AtmosphereLandscape(")
                && !heroSrc.contains("AetherHeroCornerAccentView(")
                && !heroSrc.contains("AetherHeroTopSnowRidgeView("),
            "ConnectionHero must stay seamless on the unified v4.0 sheet without a local clipped AtmosphereLandscape or corner sticker box"
        )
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
            !mbBodySrc.contains("AetherAtmosphereBackdropView(")
                && !mbBodySrc.contains("AetherAtmosphereGroundView("),
            "MenuBarContent must stay pure smoked-slate glass without decorative atmosphere overlays"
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
            appSettingsSrc.contains("ColorStudySettingsSection(")
                && appSettingsSrc.contains("WindowTransparencySettingsSection("),
            "SettingsView.appearanceSettings must mount ColorStudySettingsSection and WindowTransparencySettingsSection"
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
            switchSrc.contains("AetherVisual.liquidConnectedGreen")
                && switchSrc.contains("AetherVisual.switchPressedLensFill")
                && switchSrc.contains("let trackWidth: CGFloat = isCompact ? 46 : 54")
                && switchSrc.contains("let trackHeight: CGFloat = isCompact ? 28 : AetherVisual.controlHeightCompact")
                && !contentSrc.contains(".aetherGlass("),
            "ConnectionSwitchBody must render refined 54x32 / 46x28 smoked-slate switch proportions with emerald LED dot and switchPressedLensFill without .aetherGlass( in ContentView.swift"
        )

        guard let localProxyStart = contentSrc.range(of: "private struct OverviewLocalProxyFooterRow"),
              let localProxyEnd = contentSrc.range(of: "private extension HelpTopic", range: localProxyStart.upperBound..<contentSrc.endIndex) else {
            preconditionFailure("Could not locate OverviewLocalProxyFooterRow")
        }
        let localProxySrc = String(contentSrc[localProxyStart.upperBound..<localProxyEnd.lowerBound])
        precondition(
            localProxySrc.contains(".buttonStyle(.aetherGlassCapsule(") && !localProxySrc.contains(".aetherButton("),
            "OverviewLocalProxyFooterRow must use .buttonStyle(.aetherGlassCapsule(...))"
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
        precondition(
            appSrc.contains("private struct ColorStudySettingsSection: View")
                && appSrc.contains("color-study-living-motion-toggle")
                && appSrc.contains("color-study-tile-classic")
                && atmViewSrc.contains("struct AetherColorStudyPreviewCard: View")
                && atmViewSrc.contains("DragGesture(minimumDistance: 0)")
                && visualSysSrc.contains("CABasicAnimation(keyPath:")
                && visualSysSrc.contains("livingBeamStart")
                && visualSysSrc.contains("livingRibDrift"),
            "v4.0 must define ColorStudySettingsSection (with Pure Default tile + living motion toggle), DragGesture-scrubbable AetherColorStudyPreviewCard, and GPU CoreAnimation living fluted optics"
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
                && (switcherSrc.contains(".buttonStyle(.aetherLiquidChip)") || switcherSrc.contains(".buttonStyle(.aetherGlassCapsule(tier: .compact))")),
            "ProfileSwitcherMenu toolbar pill must use .aetherLiquidChip or .aetherGlassCapsule(tier: .compact)"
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
            chipFillSlice.contains("AetherVisual.instrumentChipSelected")
                || chipFillSlice.contains("AetherVisual.dynamicControlGlassFill")
                || chipFillSlice.contains("AetherVisual.controlGlassFill"),
            "ProxiesPageView ProxyGroupTabButton selected chipFill must use instrumentChipSelected or dynamicControlGlassFill / controlGlassFill"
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

    @MainActor
    private static func testLiveColorStudyWindowAndPanelReactivity() {
        let originalStyle = AppAtmosphereController.shared.style
        let originalIntensity = AppAtmosphereController.shared.intensity
        let originalMotion = AppAtmosphereController.shared.isMotionEnabled
        defer {
            AppAtmosphereController.shared.select(originalStyle)
            AppAtmosphereController.shared.setIntensity(originalIntensity)
            AppAtmosphereController.shared.setMotionEnabled(originalMotion)
        }

        // 1. Dynamic NSColor inequality across Color Study switches:
        //    `window.backgroundColor != AetherVisual.stageCanvasNSColor` MUST evaluate true
        //    when switching from .classic to .champagneSlate or .velvetBordeaux!
        AppAtmosphereController.shared.select(.classic)
        let classicStage = AetherVisual.stageCanvasNSColor
        let classicAccent = AetherVisual.dynamicThemeAccent

        AppAtmosphereController.shared.select(.champagneSlate)
        AppAtmosphereController.shared.setIntensity(0.82)
        let champagneStage = AetherVisual.stageCanvasNSColor
        let champagneAccent = AetherVisual.dynamicThemeAccent

        precondition(
            classicStage != champagneStage,
            "stageCanvasNSColor must not be a static singleton equal to itself across Color Study switches"
        )
        precondition(
            classicAccent != champagneAccent,
            "dynamicThemeAccent must update value identity across Color Study switches so SwiftUI redraws"
        )

        // 2. Live already-mounted SwiftUI NSHostingView invalidation:
        //    Mount a view using `.aetherStageBackground()` and `.aetherPanel()` under `.aetherWindowTransparencyRoot()`,
        //    render pixels in `.classic`, then mutate `AppAtmosphereController.shared.select(.velvetBordeaux)` on the
        //    LIVE mounted view and verify both stage and panel RGB pixels visibly change in Dark Mode!
        struct LiveProbeView: View {
            var body: some View {
                VStack(spacing: 16) {
                    Text(verbatim: "Overview Card")
                        .frame(width: 240, height: 96)
                        .aetherPanel()
                }
                .padding(24)
                .frame(width: 320, height: 180)
                .aetherStageBackground()
                .aetherWindowTransparencyRoot()
            }
        }

        AppAtmosphereController.shared.select(.classic)
        let host = NSHostingView(rootView: LiveProbeView())
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = NSRect(x: 0, y: 0, width: 320, height: 180)
        host.layoutSubtreeIfNeeded()

        func samplePixel(_ view: NSView, x: Int, y: Int) -> (Double, Double, Double) {
            view.layoutSubtreeIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                preconditionFailure("bitmapImageRepForCachingDisplay failed")
            }
            view.cacheDisplay(in: view.bounds, to: rep)
            let c = (rep.colorAt(x: x, y: y) ?? .black).usingColorSpace(.sRGB) ?? .black
            return (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
        }

        let classicCenter = samplePixel(host, x: 160, y: 90)
        let classicCorner = samplePixel(host, x: 8, y: 8)

        // Mutate live controller WITHOUT recreating NSHostingView!
        AppAtmosphereController.shared.select(.velvetBordeaux)
        AppAtmosphereController.shared.setIntensity(0.82)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        let bordeauxCenter = samplePixel(host, x: 160, y: 90)
        let bordeauxCorner = samplePixel(host, x: 8, y: 8)

        let centerDelta = abs(bordeauxCenter.0 - classicCenter.0)
            + abs(bordeauxCenter.1 - classicCenter.1)
            + abs(bordeauxCenter.2 - classicCenter.2)
        let cornerDelta = abs(bordeauxCorner.0 - classicCorner.0)
            + abs(bordeauxCorner.1 - classicCorner.1)
            + abs(bordeauxCorner.2 - classicCorner.2)

        precondition(
            centerDelta >= 0.045,
            "Live .aetherPanel() failed to visibly re-tint when switching from .classic to .velvetBordeaux on mounted NSHostingView (delta=\(centerDelta), classic=\(classicCenter), bordeaux=\(bordeauxCenter))"
        )
        precondition(
            cornerDelta >= 0.025,
            "Live .aetherStageBackground() failed to visibly re-tint when switching from .classic to .velvetBordeaux on mounted NSHostingView (delta=\(cornerDelta), classic=\(classicCorner), bordeaux=\(bordeauxCorner))"
        )

        // Option A Apple Native Pure Minimalist regressions:
        // 1. Primary RX uses crisp single-accent Apple System Blue, while secondary TX uses calm
        //    neutral slate (zero cyan/orange clash) and clearly separates from RX in both modes.
        let rxNS = NSColor(AetherVisual.trafficDownloadColor)
        let txNS = NSColor(AetherVisual.trafficUploadColor)
        for mode: NSAppearance.Name in [.aqua, .darkAqua] {
            let appearance = NSAppearance(named: mode)!
            var rxRGB: (Double, Double, Double) = (0, 0, 0)
            var txRGB: (Double, Double, Double, Double) = (0, 0, 0, 0)
            appearance.performAsCurrentDrawingAppearance {
                let r = rxNS.usingColorSpace(.sRGB)!
                let t = txNS.usingColorSpace(.sRGB)!
                rxRGB = (Double(r.redComponent), Double(r.greenComponent), Double(r.blueComponent))
                txRGB = (Double(t.redComponent), Double(t.greenComponent), Double(t.blueComponent), Double(t.alphaComponent))
            }
            let rxChroma = max(rxRGB.0, rxRGB.1, rxRGB.2) - min(rxRGB.0, rxRGB.1, rxRGB.2)
            let txChroma = max(txRGB.0, txRGB.1, txRGB.2) - min(txRGB.0, txRGB.1, txRGB.2)
            precondition(
                rxChroma >= 0.70 && rxRGB.2 > rxRGB.0 && txChroma <= 0.05 && txRGB.3 >= 0.30,
                "Option A traffic palette must pair chromatic Apple Blue RX with neutral slate TX in \(mode.rawValue) (rx=\(rxRGB), tx=\(txRGB))"
            )
        }

        // 2. 1-second refresh copy & legend in Overview and TrafficStatisticsSheet.
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let contentSrc = try! String(contentsOf: root.appendingPathComponent("Sources/AetherRouteApp/ContentView.swift"), encoding: .utf8)
        let statsSrc = try! String(contentsOf: root.appendingPathComponent("Sources/AetherRouteApp/TrafficStatisticsSheet.swift"), encoding: .utf8)
        let transparencySrc = try! String(contentsOf: root.appendingPathComponent("Sources/AetherRouteApp/AppWindowTransparencyController.swift"), encoding: .utf8)
        let appSrc = try! String(contentsOf: root.appendingPathComponent("Sources/AetherRouteApp/AetherRouteApp.swift"), encoding: .utf8)
        precondition(
            contentSrc.contains("\"Refresh: every 1 second\"") && !contentSrc.contains("\"Refresh: every 3 seconds\""),
            "ContentView must display 1-second refresh interval and remove stale 3-second caption"
        )
        precondition(
            statsSrc.contains("every 1s while traffic views are open") && !statsSrc.contains("every 3s while traffic views are open"),
            "TrafficStatisticsSheet must reflect 1-second active sampling"
        )
        precondition(
            transparencySrc.contains("cachedReduceTransparency")
                && transparencySrc.contains("func setTransparencyInteractive(")
                && transparencySrc.contains("func commitTransparency(")
                && transparencySrc.contains("scheduleSyncOpenWindows()"),
            "AppWindowTransparencyController must cache Reduce Transparency and defer persistence/window sync during interactive drags"
        )
        precondition(
            appSrc.contains("onEditingChanged:")
                && appSrc.contains(".removeDuplicates()"),
            "WindowTransparencySettingsSection must use onEditingChanged and WindowChromeView must deduplicate opaque boundary changes"
        )

        // 3. Interactive transparency updates live value immediately without synchronous UserDefaults write.
        let perfSuiteName = "com.aetherroute.tests.transparency-interactive.\(UUID().uuidString)"
        let perfDefaults = UserDefaults(suiteName: perfSuiteName)!
        defer { perfDefaults.removePersistentDomain(forName: perfSuiteName) }
        let perfController = AppWindowTransparencyController(defaults: perfDefaults)
        perfController.setTransparency(0.20)
        perfController.setTransparencyInteractive(0.68)
        precondition(
            abs(perfController.transparency - 0.68) < 0.0001,
            "setTransparencyInteractive must update live transparency immediately"
        )
        let midDragPersisted = perfDefaults.double(forKey: AppWindowTransparencyController.storageKey)
        precondition(
            abs(midDragPersisted - 0.20) < 0.0001,
            "setTransparencyInteractive must not synchronously write UserDefaults on drag ticks (got \(midDragPersisted))"
        )
        perfController.commitTransparency()
        let committed = perfDefaults.double(forKey: AppWindowTransparencyController.storageKey)
        precondition(
            abs(committed - 0.68) < 0.0001,
            "commitTransparency must persist the final transparency value (got \(committed))"
        )

        // 4. Theme-adaptive AetherInstrumentPalette contrast & differentiation across theme families.
        func rgbDist(_ a: AetherSRGB, _ b: AetherSRGB) -> Double {
            abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b)
        }
        func chroma(_ c: AetherSRGB) -> Double {
            max(c.r, c.g, c.b) - min(c.r, c.g, c.b)
        }
        let sampledStyles: [AppAtmosphereStyle] = [.classic, .velvetBordeaux, .nordicFjord, .smokedIris]
        for scheme: ColorScheme in [.light, .dark] {
            let reference = AetherInstrumentPalette.resolve(colorStudy: .init(style: .classic, position: 0.78), colorScheme: scheme)
            for style in AppAtmosphereStyle.allCases {
                let palette = AetherInstrumentPalette.resolve(colorStudy: .init(style: style, position: 0.78), colorScheme: scheme)
                precondition(palette.healthyRGB == reference.healthyRGB && palette.cautionRGB == reference.cautionRGB &&
                    palette.downloadRGB == reference.downloadRGB && palette.uploadRGB == reference.uploadRGB,
                    "Semantic instrument colors must stay consistent across themes")
            }
            for style in sampledStyles {
                let p = AetherInstrumentPalette.resolve(
                    colorStudy: AetherColorStudySnapshot(style: style, position: 0.78),
                    colorScheme: scheme
                )
                precondition(
                    chroma(p.downloadRGB) >= 0.70 && chroma(p.uploadRGB) <= 0.08 && rgbDist(p.downloadRGB, p.uploadRGB) >= 0.60,
                    "Option A Download must stay chromatic Apple Blue while Upload stays neutral slate for \(style) in \(scheme)"
                )
                if style.isSpectrumTheme && style != .silverNoir {
                    precondition(
                        chroma(p.primaryRGB) >= 0.14 && chroma(p.secondaryRGB) >= 0.40 && chroma(p.tertiaryRGB) >= 0.40 && chroma(p.healthyRGB) >= 0.45,
                        "Instrument palette slots must be chromatic for \(style) in \(scheme) (primary=\(p.primaryRGB), secondary=\(p.secondaryRGB), tertiary=\(p.tertiaryRGB), healthy=\(p.healthyRGB))"
                    )
                } else {
                    precondition(
                        chroma(p.primaryRGB) >= 0.70 && chroma(p.secondaryRGB) <= 0.08 && chroma(p.tertiaryRGB) >= 0.45 && chroma(p.healthyRGB) >= 0.45,
                        "Option A classic instrument palette must keep single Apple Blue primary + neutral slate secondary in \(scheme)"
                    )
                }
                precondition(
                    rgbDist(p.primaryRGB, p.secondaryRGB) >= 0.45 && rgbDist(p.secondaryRGB, p.tertiaryRGB) >= 0.35,
                    "Instrument primary/secondary/tertiary must clearly contrast for \(style) in \(scheme)"
                )
            }
            let warmP = AetherInstrumentPalette.resolve(colorStudy: .init(style: .velvetBordeaux, position: 0.78), colorScheme: scheme)
            let coolP = AetherInstrumentPalette.resolve(colorStudy: .init(style: .nordicFjord, position: 0.78), colorScheme: scheme)
            precondition(
                rgbDist(warmP.secondaryRGB, coolP.secondaryRGB) >= 0.50,
                "Warm and cool themes must pick distinct contrasting secondary hues in \(scheme)"
            )
        }
    }
}
