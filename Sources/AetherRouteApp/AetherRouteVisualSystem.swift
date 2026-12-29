import AetherRouteKit
import CoreGraphics
import CoreText
import SwiftUI

enum AetherVisual {
    // Brand colors are identity-only. Runtime state always uses system
    // semantic colors so accessibility and accent-color preferences win.
    // The palette shares a family with the system accent so the app reads as a
    // native network tool; the known cost is that brand and selection sit close
    // together, which is why brand color appears only in the sidebar header and
    // never carries state.
    static let portalLight = Color(red: 0.298, green: 0.659, blue: 1.0)
    static let portalMid = Color(red: 0.039, green: 0.431, blue: 0.980)
    static let portalDark = Color(red: 0.035, green: 0.259, blue: 0.659)
    // Four-point spacing grid from the final design handoff.
    static let sMicro: CGFloat = 2
    static let s1: CGFloat = 4
    static let sCompact: CGFloat = 6
    static let s2: CGFloat = 8
    static let sRow: CGFloat = 10
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24

    // Strict Liquid Glass control height tiers and minimum glass spacing.
    static let controlHeightInline: CGFloat = 26
    static let controlHeightCompact: CGFloat = 32
    static let controlHeightRegular: CGFloat = 40
    static let controlHeightProminent: CGFloat = 48
    /// Adjacent independent Liquid Glass controls must maintain >= 8pt spacing.
    static let glassMinimumSpacing: CGFloat = s2

    // Radii, smallest to largest. A card is always a `panelRadius` surface
    // (`aetherPanel()`); anything drawn inside a card uses `cardRadius` or
    // smaller so nested corners stay concentric.
    /// Badges and tags.
    static let badgeRadius: CGFloat = 4
    /// Micro-instrument bar & needle corner radii.
    static let instrumentBarRadius: CGFloat = 1.0
    static let instrumentMicroRadius: CGFloat = 1.5
    static let instrumentTrackRadius: CGFloat = 1.75
    static let instrumentCellRadius: CGFloat = 2.2
    /// Controls, search fields and hover highlights (Fanito 7pt frosted chip radius).
    static let instrumentChipRadius: CGFloat = 7
    static let controlRadius: CGFloat = 7
    /// Small filled wells inside a row.
    static let insetRadius: CGFloat = 7
    /// Rounded selection pill in the sidebar navigation list (Fanito 7pt frosted chip).
    static let sidebarSelectionRadius: CGFloat = 7
    /// Compact pills inside the single-row Overview Hero strip.
    static let heroPillRadius: CGFloat = 7
    /// A surface nested in a card: a selectable group row, a placeholder,
    /// a status callout.
    static let cardRadius: CGFloat = 10
    /// Apple native node card corner radius on the Proxies canvas.
    static let proxyNodeCardRadius: CGFloat = 10
    /// Selected border width for an active proxy node card.
    static let proxyNodeSelectedBorderWidth: CGFloat = 1.0
    /// Selected border width for an active proxy group tab in the inset dock.
    static let groupTabSelectedBorderWidth: CGFloat = 0.5
    /// Atmosphere layer heights and corner accent dimensions.
    static let atmosphereGroundHeight: CGFloat = 18
    static let atmosphereMenuBarGroundHeight: CGFloat = 18
    static let atmosphereHeroSnowHeight: CGFloat = 16
    static let atmosphereHeroSnowOffset: CGFloat = -13
    static let atmosphereCornerWidth: CGFloat = 136
    static let atmosphereCornerHeight: CGFloat = 82
    static let atmosphereWinterCornerSize: CGFloat = 96
    static let atmosphereSwatchHeight: CGFloat = 44
    static let colorStudyPreviewHeight: CGFloat = 152
    static let colorStudySwatchBarHeight: CGFloat = 16
    static let atmosphereSwatchRadius: CGFloat = cardRadius
    static let atmosphereSwatchBorderWidth: CGFloat = 1.5
    static let atmosphereFrameInterval: TimeInterval = 1.0 / 15.0
    static let atmosphereHairlineWidth: CGFloat = 0.85
    static let atmosphereFrostRimWidth: CGFloat = 1.05
    static let atmosphereFrostStrokeWidth: CGFloat = 0.75
    static let atmosphereRippleStrokeWidth: CGFloat = 2
    /// Every top-level card (Option A concentric 14pt surface).
    static let panelRadius: CGFloat = 14
    /// Glass groups on compact surfaces: the menu bar panel and the
    /// Connections session bar.
    static let compactPanelRadius: CGFloat = 12
    static let sidebarRadius: CGFloat = 14

    /// Tile colours of the three kinds of profile, shared by the profile
    /// list, the onboarding cards and the sheets that create each kind.
    static let subscriptionTint = Color.teal
    static let manualNodesTint = Color.indigo
    static let localProfileTint = Color.orange
    static let iCloudTint = Color.blue
    static let directOutletTileTint = Color(red: 0.09, green: 0.50, blue: 0.24)

    private static let stageCanvasLight = NSColor(srgbRed: 245.0 / 255.0, green: 245.0 / 255.0, blue: 247.0 / 255.0, alpha: 1.0)
    private static let stageCanvasDark = NSColor(srgbRed: 20.0 / 255.0, green: 20.0 / 255.0, blue: 22.0 / 255.0, alpha: 1.0)
    private static let liquidAccentBlueLight = NSColor(srgbRed: 0.0 / 255.0, green: 113.0 / 255.0, blue: 227.0 / 255.0, alpha: 1.0)
    private static let liquidAccentBlueDark = NSColor(srgbRed: 10.0 / 255.0, green: 132.0 / 255.0, blue: 1.0, alpha: 1.0)
    private static let liquidConnectedGreenLight = NSColor(srgbRed: 40.0 / 255.0, green: 167.0 / 255.0, blue: 69.0 / 255.0, alpha: 1.0)
    private static let liquidConnectedGreenDark = NSColor(srgbRed: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0, alpha: 1.0)
    private static let panelFillLight = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
    private static let panelFillDark = NSColor(srgbRed: 30.0 / 255.0, green: 30.0 / 255.0, blue: 34.0 / 255.0, alpha: 1.0)
    private static let glassPanelFillLight = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.76)
    private static let glassPanelFillDark = NSColor(srgbRed: 30.0 / 255.0, green: 30.0 / 255.0, blue: 34.0 / 255.0, alpha: 0.58)
    private static let glassPanelHoverFillLight = NSColor(srgbRed: 242.0 / 255.0, green: 242.0 / 255.0, blue: 245.0 / 255.0, alpha: 0.90)
    private static let glassPanelHoverFillDark = NSColor(srgbRed: 37.0 / 255.0, green: 37.0 / 255.0, blue: 42.0 / 255.0, alpha: 0.72)
    private static let popoverCardFillLight = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.98)
    private static let popoverCardFillDark = NSColor(srgbRed: 30.0 / 255.0, green: 30.0 / 255.0, blue: 34.0 / 255.0, alpha: 0.96)
    private static let controlGlassFillLight = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.96)
    private static let controlGlassFillDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.11)
    private static let popoverControlFillLight = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.88)
    private static let popoverControlFillDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.11)
    private static let windowBackdropTintLight = NSColor(srgbRed: 245.0 / 255.0, green: 245.0 / 255.0, blue: 247.0 / 255.0, alpha: 0.64)
    private static let windowBackdropTintDark = NSColor(srgbRed: 20.0 / 255.0, green: 20.0 / 255.0, blue: 22.0 / 255.0, alpha: 0.68)
    private static let cardFillLight = NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.025)
    private static let cardFillDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.035)
    private static let sidebarSelectionLight = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.98)
    private static let sidebarSelectionDark = NSColor(srgbRed: 44.0 / 255.0, green: 44.0 / 255.0, blue: 50.0 / 255.0, alpha: 0.96)
    private static let insetTrayLight = NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.025)
    private static let insetTrayDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.032)
    private static let proxySelectedFillLight = NSColor(srgbRed: 0.0 / 255.0, green: 113.0 / 255.0, blue: 227.0 / 255.0, alpha: 0.085)
    private static let proxySelectedFillDark = NSColor(srgbRed: 10.0 / 255.0, green: 132.0 / 255.0, blue: 1.0, alpha: 0.145)
    private static let subtleHairlineLight = NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.08)
    private static let subtleHairlineDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.085)

    /// Bounded lock-protected cache for snapshot-keyed dynamic `NSColor` and `Color` instances:
    /// returns the exact same pointer/value (`===` / `==`) across 1 Hz telemetry ticks and page
    /// switches when `(style, posPermille)` is unchanged, while producing a fresh identity as soon
    /// as the active Color Study or continuous `0%...100%` spectrum position changes.
    private final class DynamicColorCacheStore: @unchecked Sendable {
        static let shared = DynamicColorCacheStore()
        private let lock = NSLock()
        private var nsColors: [String: NSColor] = [:]
        private var colors: [String: Color] = [:]

        func nsColor(
            key: String,
            snap: AetherColorStudySnapshot,
            resolve: @escaping @Sendable (AetherColorStudySnapshot, Bool) -> NSColor
        ) -> NSColor {
            lock.lock()
            if let existing = nsColors[key] {
                lock.unlock()
                return existing
            }
            lock.unlock()
            let created = NSColor(name: NSColor.Name(key)) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return resolve(snap, isDark)
            }
            lock.lock()
            if nsColors.count >= 256 {
                nsColors.removeAll(keepingCapacity: true)
                colors.removeAll(keepingCapacity: true)
            }
            if let raced = nsColors[key] {
                lock.unlock()
                return raced
            }
            nsColors[key] = created
            lock.unlock()
            return created
        }

        func color(
            key: String,
            snap: AetherColorStudySnapshot,
            resolve: @escaping @Sendable (AetherColorStudySnapshot, Bool) -> NSColor
        ) -> Color {
            lock.lock()
            if let existing = colors[key] {
                lock.unlock()
                return existing
            }
            lock.unlock()
            let ns = nsColor(key: key, snap: snap, resolve: resolve)
            let created = Color(nsColor: ns)
            lock.lock()
            colors[key] = created
            lock.unlock()
            return created
        }
    }

    /// Event-driven cache of `NSWorkspace.shared.accessibilityDisplayShould*` flags so AppKit
    /// `draw(_:)` and CoreAnimation update paths never make synchronous UniversalAccess IPC calls.
    final class AccessibilityDisplayCache: @unchecked Sendable {
        static let shared = AccessibilityDisplayCache()
        private let lock = NSLock()
        private var reduceTransparencyValue: Bool
        private var increaseContrastValue: Bool
        private var reduceMotionValue: Bool

        private init() {
            let ws = NSWorkspace.shared
            self.reduceTransparencyValue = ws.accessibilityDisplayShouldReduceTransparency
            self.increaseContrastValue = ws.accessibilityDisplayShouldIncreaseContrast
            self.reduceMotionValue = ws.accessibilityDisplayShouldReduceMotion
            ws.notificationCenter.addObserver(
                forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.refresh()
            }
        }

        private func refresh() {
            let ws = NSWorkspace.shared
            let rt = ws.accessibilityDisplayShouldReduceTransparency
            let ic = ws.accessibilityDisplayShouldIncreaseContrast
            let rm = ws.accessibilityDisplayShouldReduceMotion
            lock.lock()
            reduceTransparencyValue = rt
            increaseContrastValue = ic
            reduceMotionValue = rm
            lock.unlock()
        }

        var reduceTransparency: Bool {
            lock.lock(); defer { lock.unlock() }
            return reduceTransparencyValue
        }
        var increaseContrast: Bool {
            lock.lock(); defer { lock.unlock() }
            return increaseContrastValue
        }
        var reduceMotion: Bool {
            lock.lock(); defer { lock.unlock() }
            return reduceMotionValue
        }
    }

    private static func colorStudyDynamicNSColor(
        baseName: String,
        resolve: @escaping @Sendable (AetherColorStudySnapshot, Bool) -> NSColor
    ) -> NSColor {
        let snap = AetherColorStudyRuntimeState.current
        let posPermille = Int((snap.position * 1000.0).rounded())
        let key = "\(baseName).\(snap.style.rawValue).\(posPermille)"
        return DynamicColorCacheStore.shared.nsColor(key: key, snap: snap, resolve: resolve)
    }

    private static func colorStudyDynamicColor(
        baseName: String,
        resolve: @escaping @Sendable (AetherColorStudySnapshot, Bool) -> NSColor
    ) -> Color {
        let snap = AetherColorStudyRuntimeState.current
        let posPermille = Int((snap.position * 1000.0).rounded())
        let key = "\(baseName).\(snap.style.rawValue).\(posPermille)"
        return DynamicColorCacheStore.shared.color(key: key, snap: snap, resolve: resolve)
    }

    /// Matte stage canvas behind content cards, dynamically tinted by the active
    /// v4.0 Quiet Luxury Color Study and continuous 0%...100% spectrum position.
    /// Shared directly with `NSWindow.backgroundColor` so primary and settings
    /// windows avoid a full-window SwiftUI Retina backing layer.
    static var stageCanvasNSColor: NSColor {
        colorStudyDynamicNSColor(baseName: "AetherStageCanvasBackground") { snap, isDark in
            AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
                .stageRGB.nsColor(alpha: 1.0)
        }
    }

    static var stageCanvasBackground: Color {
        colorStudyDynamicColor(baseName: "AetherStageCanvasBackground") { snap, isDark in
            AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
                .stageRGB.nsColor(alpha: 1.0)
        }
    }

    /// Primary interactive Liquid Glass accent (`#3291FF` Light, `#0A84FF` Dark).
    static let liquidAccentBlue = Color(
        nsColor: NSColor(name: NSColor.Name("AetherLiquidAccentBlue")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? liquidAccentBlueDark : liquidAccentBlueLight
        }
    )

    /// Theme-harmonized primary interactive accent: preserves classic Apple Liquid Blue in
    /// `.classic` (Pure Default) and shifts smoothly into contrast-safe (`>= 4.8:1` vs white)
    /// bespoke pigment across the 10 Quiet Luxury Spectrum Color Studies.
    static var dynamicThemeAccent: Color {
        colorStudyDynamicColor(baseName: "AetherDynamicThemeAccent") { snap, isDark in
            if snap.style == .classic {
                return isDark ? liquidAccentBlueDark : liquidAccentBlueLight
            }
            return AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
                .prominentAccentRGB.nsColor(alpha: 1.0)
        }
    }

    static func activeThemeAccentColor(
        for colorStudy: AetherColorStudySnapshot,
        colorScheme: ColorScheme
    ) -> Color {
        if colorStudy.style == .classic {
            return liquidAccentBlue
        }
        return AetherColorStudySpectrum.sample(
            style: colorStudy.style,
            position: colorStudy.position,
            isDark: colorScheme == .dark
        ).prominentAccentRGB.color()
    }

    /// Style A Sidebar Brand Icon color: classic Apple System Blue in `.classic`,
    /// automatically harmonizing to each Color Study's calibrated pigment in Light
    /// and luminous mineral tone in Dark mode.
    static func brandIconColor(
        for colorStudy: AetherColorStudySnapshot,
        colorScheme: ColorScheme
    ) -> Color {
        let isDark = colorScheme == .dark
        switch colorStudy.style {
        case .classic:
            return liquidAccentBlue
        case .silverNoir:
            return isDark
                ? AetherSRGB(hex: 0xD8D9D6).color()
                : AetherSRGB(hex: 0x3A3C40).color()
        default:
            let sample = AetherColorStudySpectrum.sample(
                style: colorStudy.style,
                position: colorStudy.position,
                isDark: isDark
            )
            if isDark {
                return sample.t2.mixed(with: sample.t1, by: 0.14).color()
            }
            return sample.t3.clampedMaxLuminance(0.24, toward: sample.t4).color()
        }
    }

    /// Calibrated official brand colors & soft tile washes for AI / Streaming
    /// availability badges in `OverviewEgressRow` (Light & Dark tuned).
    enum EgressBrand {
        static func tileWash(hex: UInt32, colorScheme: ColorScheme, lightAlpha: Double = 0.10, darkAlpha: Double = 0.18) -> Color {
            let alpha = colorScheme == .dark ? darkAlpha : lightAlpha
            return AetherSRGB(hex: hex).color(opacity: alpha)
        }

        static func chatGPTPrimary(_ scheme: ColorScheme) -> Color {
            AetherSRGB(hex: scheme == .dark ? 0x19C37D : 0x10A37F).color()
        }
        static func chatGPTWash(_ scheme: ColorScheme) -> Color {
            tileWash(hex: 0x10A37F, colorScheme: scheme, lightAlpha: 0.11, darkAlpha: 0.18)
        }

        static func claudePrimary(_ scheme: ColorScheme) -> Color {
            AetherSRGB(hex: scheme == .dark ? 0xE68A6B : 0xD97757).color()
        }
        static func claudeWash(_ scheme: ColorScheme) -> Color {
            tileWash(hex: 0xD97757, colorScheme: scheme, lightAlpha: 0.12, darkAlpha: 0.19)
        }

        static func geminiGradientColors(_ scheme: ColorScheme) -> [Color] {
            if scheme == .dark {
                return [
                    AetherSRGB(hex: 0x5EA1FF).color(),
                    AetherSRGB(hex: 0xA685FF).color(),
                    AetherSRGB(hex: 0xF2778B).color(),
                ]
            }
            return [
                AetherSRGB(hex: 0x4285F4).color(),
                AetherSRGB(hex: 0x8E6CFF).color(),
                AetherSRGB(hex: 0xDF6375).color(),
            ]
        }
        static func geminiWash(_ scheme: ColorScheme) -> Color {
            tileWash(hex: 0x4285F4, colorScheme: scheme, lightAlpha: 0.10, darkAlpha: 0.18)
        }

        static func copilotFrame(_ scheme: ColorScheme) -> Color {
            AetherSRGB(hex: scheme == .dark ? 0xF0F6FC : 0x24292F).color()
        }
        static func copilotAccent(_ scheme: ColorScheme) -> Color {
            AetherSRGB(hex: scheme == .dark ? 0xA78BFA : 0x6E40C9).color()
        }
        static func copilotEye(_ scheme: ColorScheme) -> Color {
            AetherSRGB(hex: scheme == .dark ? 0x58A6FF : 0x2F81F7).color()
        }
        static func copilotWash(_ scheme: ColorScheme) -> Color {
            tileWash(hex: 0x6E40C9, colorScheme: scheme, lightAlpha: 0.09, darkAlpha: 0.18)
        }

        static func netflixStem(_ scheme: ColorScheme) -> Color {
            AetherSRGB(hex: scheme == .dark ? 0xC20A14 : 0xB20710).color()
        }
        static func netflixRibbon(_ scheme: ColorScheme) -> Color {
            AetherSRGB(hex: scheme == .dark ? 0xF6121D : 0xE50914).color()
        }
        static func netflixWash(_ scheme: ColorScheme) -> Color {
            tileWash(hex: 0xE50914, colorScheme: scheme, lightAlpha: 0.09, darkAlpha: 0.16)
        }

        static func disneyGradientColors(_ scheme: ColorScheme) -> [Color] {
            if scheme == .dark {
                return [
                    AetherSRGB(hex: 0x2B8BFF).color(),
                    AetherSRGB(hex: 0x2AD6E2).color(),
                ]
            }
            return [
                AetherSRGB(hex: 0x0063E5).color(),
                AetherSRGB(hex: 0x11B5C9).color(),
            ]
        }
        static func disneyWash(_ scheme: ColorScheme) -> Color {
            tileWash(hex: 0x0063E5, colorScheme: scheme, lightAlpha: 0.10, darkAlpha: 0.18)
        }

        static func youtubeRed(_ scheme: ColorScheme) -> Color {
            AetherSRGB(hex: scheme == .dark ? 0xFF1F1F : 0xFF0000).color()
        }
        static func youtubePlayTriangle() -> Color {
            AetherSRGB(hex: 0xFFFFFF).color()
        }
        static func youtubeWash(_ scheme: ColorScheme) -> Color {
            tileWash(hex: 0xFF0000, colorScheme: scheme, lightAlpha: 0.09, darkAlpha: 0.16)
        }

        static func tiktokCyan() -> Color {
            AetherSRGB(hex: 0x25F4EE).color()
        }
        static func tiktokMagenta() -> Color {
            AetherSRGB(hex: 0xFE2C55).color()
        }
        static func tiktokCore(_ scheme: ColorScheme) -> Color {
            AetherSRGB(hex: scheme == .dark ? 0xFFFFFF : 0x111114).color()
        }
        static func tiktokWash(_ scheme: ColorScheme) -> Color {
            if scheme == .dark {
                return AetherSRGB(hex: 0xFFFFFF).color(opacity: 0.10)
            }
            return AetherSRGB(hex: 0x111114).color(opacity: 0.06)
        }
    }

    /// Connected semantic accent (`#34C759` Light, `#30D158` Dark).
    static let liquidConnectedGreen = Color(
        nsColor: NSColor(name: NSColor.Name("AetherLiquidConnectedGreen")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? liquidConnectedGreenDark : liquidConnectedGreenLight
        }
    )

    /// The outer surface of every top-level panel (`.aetherPanel()`). Content
    /// does not sit on Liquid Glass: Apple reserves glass for the navigation and
    /// control layer (sidebar, toolbars, floating panels), and glass cards with
    /// glass buttons on them stacked glass on glass (1.5.1). Crisp `#FFFFFF`
    /// in Light Mode and elevated `#2C2C2E` in Dark Mode, with Increase Contrast
    /// enforced by `AetherPanelStrokeStyle`.
    static var panelFill: Color {
        colorStudyDynamicColor(baseName: "AetherPanelFill") { snap, isDark in
            if snap.style == .classic {
                return isDark ? panelFillDark : panelFillLight
            }
            return AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
                .panelSolidRGB.nsColor(alpha: 1.0)
        }
    }
    /// Translucent Liquid Glass surface for `.aetherPanel()` when Reduce Transparency
    /// is off, allowing behind-window frost and ambient atmosphere to show softly through
    /// top-level panels while preserving crisp legibility.
    static var glassPanelFill: Color {
        colorStudyDynamicColor(baseName: "AetherGlassPanelFill") { snap, isDark in
            if snap.style == .classic {
                return isDark ? glassPanelFillDark : glassPanelFillLight
            }
            return AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
                .panelSolidRGB.nsColor(alpha: isDark ? 0.52 : 0.72)
        }
    }
    /// Elevated translucent glass fill on card hover (`white @ 0.78` Light, `slate @ 0.60` Dark).
    static var glassPanelHoverFill: Color {
        colorStudyDynamicColor(baseName: "AetherGlassPanelHoverFill") { snap, isDark in
            if snap.style == .classic {
                return isDark ? glassPanelHoverFillDark : glassPanelHoverFillLight
            }
            return AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
                .panelHoverRGB.nsColor(alpha: isDark ? 0.64 : 0.88)
        }
    }
    /// Airy translucent card surface for menu bar popover & detached floating panel cards.
    static var popoverCardFill: Color {
        colorStudyDynamicColor(baseName: "AetherPopoverCardFill") { snap, isDark in
            if snap.style == .classic {
                return isDark ? popoverCardFillDark : popoverCardFillLight
            }
            return AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
                .popoverCardRGB.nsColor(alpha: 0.96)
        }
    }
    /// Soft translucent veil layered over WindowServer's `.underWindowBackground` material
    /// so main-window content cards pop cleanly while retaining behind-window depth.
    static let windowBackdropTint = Color(
        nsColor: NSColor(name: NSColor.Name("AetherWindowBackdropTint")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? windowBackdropTintDark : windowBackdropTintLight
        }
    )
    static let dynamicPanelFill = AetherDynamicSurfaceStyle(role: .panel)
    static let dynamicPanelHoverFill = AetherDynamicSurfaceStyle(role: .panelHover)
    static let dynamicPopoverCardFill = AetherDynamicSurfaceStyle(role: .popoverCard)
    static let dynamicControlGlassFill = AetherDynamicSurfaceStyle(role: .controlGlass)
    static let dynamicPopoverControlFill = AetherDynamicSurfaceStyle(role: .popoverControl)
    static func windowBackdropTintNSColor(
        for transparency: Double,
        colorStudy: AetherColorStudySnapshot = AetherColorStudyRuntimeState.current,
        isDark: Bool
    ) -> NSColor {
        let t = AppWindowTransparencyController.clamped(transparency)
        let sample = AetherColorStudySpectrum.sample(
            style: colorStudy.style,
            position: colorStudy.position,
            isDark: isDark
        )
        if t <= 0.001 {
            return sample.stageRGB.nsColor(alpha: 1.0)
        }
        let alpha = AetherWindowTransparencyMetrics.windowBackdropTintAlpha(for: t, isDark: isDark)
        return sample.backdropVeilRGB.nsColor(alpha: alpha)
    }
    static let dynamicWindowBackdropTint = AetherDynamicSurfaceStyle(role: .windowBackdropTint)

    /// Refined Quiet Luxury pill fill for active sidebar navigation rows.
    static var sidebarSelectionFill: Color {
        colorStudyDynamicColor(baseName: "AetherSidebarSelectionFill") { snap, isDark in
            let sample = AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
            return sample.chipSelectedRGB.nsColor(alpha: sample.chipSelectedOpacity)
        }
    }
    /// Single-layer recessed reading tray inside top-level panels (zero box-inside-box clutter).
    static let insetTrayFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInsetTrayFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? insetTrayDark : insetTrayLight
        }
    )
    /// Whisper-quiet 0.5pt hairline border for single-layer inset trays and studio dividers.
    static let subtleHairlineStroke = Color(
        nsColor: NSColor(name: NSColor.Name("AetherSubtleHairlineStroke")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? subtleHairlineDark : subtleHairlineLight
        }
    )
    /// Refined tinted glass surface for the active proxy node card.
    static var proxyNodeSelectedFill: Color {
        colorStudyDynamicColor(baseName: "AetherProxyNodeSelectedFill") { snap, isDark in
            if !snap.style.isSpectrumTheme || snap.style == .silverNoir {
                return isDark ? proxySelectedFillDark : proxySelectedFillLight
            }
            let sample = AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
            return sample.chipSelectedRGB.nsColor(alpha: isDark ? 0.32 : 0.92)
        }
    }
    /// Single-accent Apple System Blue active border for selected proxy node cards.
    static let proxyNodeSelectedStroke = Color(
        nsColor: NSColor(name: NSColor.Name("AetherProxyNodeSelectedStroke")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? liquidAccentBlueDark
                : liquidAccentBlueLight
        }
    )

    // MARK: - v4.0 Fanito Monochrome Instrument Tokens

    /// Primary instrument telemetry ink (`#FFFFFF` Dark, `#16161A` Light).
    static let instrumentInkPrimary = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInstrumentInkPrimary")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.96)
                : NSColor(srgbRed: 22.0 / 255.0, green: 22.0 / 255.0, blue: 26.0 / 255.0, alpha: 0.94)
        }
    )
    /// Mid-tone silver-slate telemetry ink (`54%` white Dark, `50%` ink Light).
    static let instrumentInkMid = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInstrumentInkMid")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.54)
                : NSColor(srgbRed: 22.0 / 255.0, green: 22.0 / 255.0, blue: 26.0 / 255.0, alpha: 0.50)
        }
    )
    /// Quiet capacity / idle matrix cell / gauge track fill (`13%` white Dark, `11%` ink Light).
    static let instrumentInkDim = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInstrumentInkDim")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.13)
                : NSColor(srgbRed: 22.0 / 255.0, green: 22.0 / 255.0, blue: 26.0 / 255.0, alpha: 0.11)
        }
    )
    /// 7pt continuous recessed frosted chip track (`5.5%` white Dark, `5.5%` black Light).
    static let instrumentChipTrack = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInstrumentChipTrack")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.055)
                : NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.055)
        }
    )
    /// 7pt frosted active chip tile dynamically tracking the active Color Study spectrum.
    static var instrumentChipSelected: Color {
        colorStudyDynamicColor(baseName: "AetherInstrumentChipSelected") { snap, isDark in
            let sample = AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
            return sample.chipSelectedRGB.nsColor(alpha: sample.chipSelectedOpacity)
        }
    }
    /// 0.5pt border around an active 7pt frosted chip tracking the active Color Study spectrum.
    static var instrumentChipSelectedStroke: Color {
        colorStudyDynamicColor(baseName: "AetherInstrumentChipSelectedStroke") { snap, isDark in
            let sample = AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
            return sample.chipStrokeRGB.nsColor(alpha: sample.chipStrokeOpacity)
        }
    }
    /// Subtle hover wash over borderless instrument blocks (`4%` white Dark, `3%` black Light).
    static let instrumentBlockHover = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInstrumentBlockHover")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.04)
                : NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.03)
        }
    )
    /// Restrained amber highlight for limited/degraded cells in monochrome matrices.
    static let instrumentAmberCell = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInstrumentAmberCell")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 159.0 / 255.0, blue: 10.0 / 255.0, alpha: 0.90)
                : NSColor(srgbRed: 217.0 / 255.0, green: 119.0 / 255.0, blue: 6.0 / 255.0, alpha: 0.88)
        }
    )
    /// Interactive instrument row hover fill (`5.5%` white Dark, `4%` black Light).
    static let interactiveRowHoverFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInteractiveRowHoverFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.055)
                : NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.04)
        }
    )
    /// Interactive instrument row hover hairline (`10%` white Dark, `6.5%` black Light).
    static let interactiveRowHoverStroke = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInteractiveRowHoverStroke")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.10)
                : NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.065)
        }
    )
    /// Interactive instrument row press fill (`9%` white Dark, `7%` black Light).
    static let interactiveRowPressedFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInteractiveRowPressedFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.09)
                : NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.07)
        }
    )
    /// Interactive instrument row open/expanded locked fill (`12.5%` white Dark, `#FFFFFF` Light).
    static let interactiveRowActiveFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInteractiveRowActiveFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.125)
                : NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.96)
        }
    )
    /// Interactive instrument row open/expanded locked border (`26%` white Dark, `11%` black Light).
    static let interactiveRowActiveStroke = Color(
        nsColor: NSColor(name: NSColor.Name("AetherInteractiveRowActiveStroke")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.26)
                : NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.11)
        }
    )
    /// Subtle emerald confirmation fill for 1.4s completed action capsules (`✓ 已拷贝 / ✓ 已刷新`).
    static let actionConfirmFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherActionConfirmFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0, alpha: 0.15)
                : NSColor(srgbRed: 52.0 / 255.0, green: 199.0 / 255.0, blue: 89.0 / 255.0, alpha: 0.13)
        }
    )
    /// Crisp emerald confirmation border for 1.4s completed action capsules.
    static let actionConfirmStroke = Color(
        nsColor: NSColor(name: NSColor.Name("AetherActionConfirmStroke")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0, alpha: 0.48)
                : NSColor(srgbRed: 36.0 / 255.0, green: 168.0 / 255.0, blue: 72.0 / 255.0, alpha: 0.42)
        }
    )
    /// Contrast-safe emerald confirmation foreground for completed action capsules.
    static let actionConfirmText = Color(
        nsColor: NSColor(name: NSColor.Name("AetherActionConfirmText")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 118.0 / 255.0, green: 242.0 / 255.0, blue: 150.0 / 255.0, alpha: 1.0)
                : NSColor(srgbRed: 20.0 / 255.0, green: 128.0 / 255.0, blue: 52.0 / 255.0, alpha: 1.0)
        }
    )
    /// High-contrast inverted foreground for pinned floating island pin chip.
    static let pinLockedForeground = Color(
        nsColor: NSColor(name: NSColor.Name("AetherPinLockedForeground")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 17.0 / 255.0, green: 20.0 / 255.0, blue: 26.0 / 255.0, alpha: 1.0)
                : NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
        }
    )
    /// Monochrome silver-white gradient for Appearance lens sliders.
    static var monochromeSliderGradient: LinearGradient {
        LinearGradient(
            colors: [instrumentInkMid, instrumentInkPrimary],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    /// 1pt inner specular hairline on `.aetherPanel()`.
    static let panelStroke = AetherPanelStrokeStyle()
    /// Specular top highlight hairline for Liquid Glass fallbacks on macOS 15.
    static let glassSpecularStroke = AetherGlassSpecularStrokeStyle()
    /// Zero-backdrop-capture translucent surface fill for page-embedded Liquid Glass
    /// controls (`white @ 0.76` Light, slate `@ 0.52` Dark).
    static let controlGlassFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherControlGlassFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? controlGlassFillDark : controlGlassFillLight
        }
    )
    /// Lighter airy glass pill fill for footer capsules inside the system-glass menu bar popover.
    static let popoverControlFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherPopoverControlFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? popoverControlFillDark : popoverControlFillLight
        }
    )
    /// Crisp outer hairline for zero-backdrop-capture control glass surfaces.
    static let controlGlassOuterStroke = Color(nsColor: .separatorColor)
    /// Nested card surface inside `.aetherPanel()` (or standalone compact
    /// bars), differentiated from `glassPanelFill` so nested cards pop cleanly.
    static let cardFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherCardFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? cardFillDark : cardFillLight
        }
    )
    /// 0.5pt hairline border for nested cards (`cardFill`).
    static let cardStroke = Color(nsColor: .separatorColor)

    /// Inner specular edge on `ConnectionMedallion`.
    static let medallionInnerRing = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.56), location: 0.0),
            .init(color: Color.white.opacity(0.14), location: 0.45),
            .init(color: Color.white.opacity(0.04), location: 1.0),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Sculpted optical dome specular sheen layered over `ConnectionMedallion`.
    static let medallionOpticalSheen = RadialGradient(
        stops: [
            .init(color: Color.white.opacity(0.34), location: 0.0),
            .init(color: Color.white.opacity(0.09), location: 0.42),
            .init(color: Color.clear, location: 0.78),
        ],
        center: UnitPoint(x: 0.30, y: 0.22),
        startRadius: 1,
        endRadius: 34
    )

    /// Subtle bottom depth vignette giving `ConnectionMedallion` physical optical weight.
    static let medallionDepthShade = LinearGradient(
        stops: [
            .init(color: Color.clear, location: 0.35),
            .init(color: Color.black.opacity(0.20), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Localized soft ambient radial halo drawn behind `ConnectionMedallion`
    /// to anchor status color without drop-shadow blur.
    static func medallionHaloGradient(for color: Color) -> RadialGradient {
        medallionHaloGradient(for: color, radius: 34)
    }

    static func medallionHaloGradient(for color: Color, radius: CGFloat) -> RadialGradient {
        RadialGradient(
            stops: [
                .init(color: Color.clear, location: 0.0),
                .init(color: Color.clear, location: 1.0),
            ],
            center: .center,
            startRadius: 2,
            endRadius: radius
        )
    }

    /// Restrained state-driven top-leading ambient sheen for `ConnectionHero`
    /// keeping the Obsidian / Studio card calm beyond the leading medallion.
    static let heroConnectedWash = LinearGradient(
        stops: [
            .init(color: liquidConnectedGreen.opacity(0.055), location: 0.0),
            .init(color: liquidConnectedGreen.opacity(0.012), location: 0.32),
            .init(color: Color.clear, location: 0.65),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let heroRecoveringWash = LinearGradient(
        stops: [
            .init(color: Color.orange.opacity(0.065), location: 0.0),
            .init(color: Color.orange.opacity(0.015), location: 0.34),
            .init(color: Color.clear, location: 0.68),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let heroFailedWash = LinearGradient(
        stops: [
            .init(color: Color.red.opacity(0.07), location: 0.0),
            .init(color: Color.red.opacity(0.015), location: 0.36),
            .init(color: Color.clear, location: 0.70),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let heroDisconnectedWash = LinearGradient(
        stops: [
            .init(color: Color.secondary.opacity(0.025), location: 0.0),
            .init(color: Color.clear, location: 0.50),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Option A Apple Native Pure Minimalist traffic palette:
    /// Primary RX (Download) uses the single global Apple System Blue (`#0071E3` Light / `#0A84FF` Dark);
    /// Secondary TX (Upload) uses calm neutral slate (`#111113 @ 38%` Light / `#F5F5F7 @ 40%` Dark)
    /// so charts stay serene with zero cyan/orange or blue/purple clash.
    static let trafficDownloadColor = Color(
        nsColor: NSColor(name: NSColor.Name("AetherTrafficDownloadColor")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? liquidAccentBlueDark
                : liquidAccentBlueLight
        }
    )
    static let trafficUploadColor = Color(
        nsColor: NSColor(name: NSColor.Name("AetherTrafficUploadColor")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 245.0 / 255.0, green: 245.0 / 255.0, blue: 247.0 / 255.0, alpha: 0.42)
                : NSColor(srgbRed: 17.0 / 255.0, green: 17.0 / 255.0, blue: 19.0 / 255.0, alpha: 0.38)
        }
    )

    /// Whisper-quiet translucent area wash under the RX (Download) curve (Style 1 Apple Silk).
    static let trafficDownloadAreaGradient = LinearGradient(
        stops: [
            .init(color: trafficDownloadColor.opacity(0.14), location: 0.0),
            .init(color: trafficDownloadColor.opacity(0.035), location: 0.55),
            .init(color: trafficDownloadColor.opacity(0.0), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Option A keeps TX (Upload) as a clean thin neutral line with zero competing area wash.
    static let trafficUploadAreaGradient = LinearGradient(
        stops: [
            .init(color: Color.clear, location: 0.0),
            .init(color: Color.clear, location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Crisp uniform Apple System Blue stroke for the RX (Download) curve.
    static let trafficDownloadStrokeGradient = LinearGradient(
        stops: [
            .init(color: trafficDownloadColor, location: 0.0),
            .init(color: trafficDownloadColor, location: 1.0),
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    /// Crisp uniform neutral slate stroke for the TX (Upload) curve.
    static let trafficUploadStrokeGradient = LinearGradient(
        stops: [
            .init(color: trafficUploadColor, location: 0.0),
            .init(color: trafficUploadColor, location: 1.0),
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    /// Glow strokes disabled in Option A to eliminate fuzzy neon lines.
    static let trafficDownloadGlowStroke = Color.clear
    static let trafficUploadGlowStroke = Color.clear
    static let trafficDownloadTipColor = trafficDownloadColor
    static let trafficUploadTipColor = trafficUploadColor
    static let trafficTipCoreSize: CGFloat = 6
    static let trafficTipHaloSize: CGFloat = 15
    static let trafficRightInset: CGFloat = 8

    /// Restrained Apple Silk breathing ring around the live download leading tip.
    static func trafficLiveTipHalo(for color: Color) -> RadialGradient {
        RadialGradient(
            stops: [
                .init(color: color.opacity(0.20), location: 0.0),
                .init(color: color.opacity(0.07), location: 0.62),
                .init(color: Color.clear, location: 1.0),
            ],
            center: .center,
            startRadius: 2,
            endRadius: trafficTipHaloSize * 0.5
        )
    }

    /// Subtle horizontal dashed reference line color in live traffic charts.
    static let trafficGridLine = Color(nsColor: .separatorColor).opacity(0.38)
    /// Crisp vertical hover crosshair line color in live traffic charts.
    static let trafficCrosshair = Color.primary.opacity(0.28)
    /// Tapered vertical crosshair gradient fading smoothly into chart top and bottom.
    static let trafficCrosshairGradient = LinearGradient(
        stops: [
            .init(color: .clear, location: 0.0),
            .init(color: Color.primary.opacity(0.32), location: 0.16),
            .init(color: Color.primary.opacity(0.32), location: 0.86),
            .init(color: .clear, location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    /// Soft left-edge fade mask keeping live traffic tips at the right edge 100% opaque.
    static let trafficEdgeFadeMask = LinearGradient(
        stops: [
            .init(color: .clear, location: 0.0),
            .init(color: .white, location: 0.05),
            .init(color: .white, location: 1.0),
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    // Fills, weakest to strongest. Every drawn background picks one of
    // these instead of its own opacity.
    /// A quiet well behind grouped text (status lists, code samples).
    static let subtleFill = Color.secondary.opacity(0.06)
    /// Background of a hovered row or button that draws its own fill.
    static let hoverFill = Color.secondary.opacity(0.12)
    /// Neutral badges, tags, chips and count capsules.
    static let neutralFill = Color.secondary.opacity(0.12)
    /// The selected row in a list the app draws itself (v4.0 monochrome silver-white frosted plate).
    static let selectionFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherMonochromeSelectionFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.15)
                : NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.075)
        }
    )
    /// Crisp smoked-slate / gallery-silver background for popovers so underlying charts never bleed through.
    static var popoverSlateBackground: Color {
        colorStudyDynamicColor(baseName: "AetherPopoverSlateBackground") { snap, isDark in
            if snap.style == .classic {
                return isDark ? popoverCardFillDark : popoverCardFillLight
            }
            return AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)
                .popoverCardRGB.nsColor(alpha: 0.96)
        }
    }
    /// A badge, pill or round icon button tinted by what it marks.
    static func tintFill(_ color: Color) -> Color { color.opacity(0.12) }
    /// A restrained low-saturation well behind subtle row icons.
    static func subtleTintFill(_ color: Color) -> Color { color.opacity(0.10) }
    /// A faint wash of colour behind a whole message, row or drop target.
    static func tintWash(_ color: Color) -> Color { color.opacity(0.08) }
    /// The edge of a card or callout that a state colours.
    static func tintBorder(_ color: Color) -> Color { color.opacity(0.4) }
    /// Behind a floating overlay (command palette).
    static let scrimFill = Color.black.opacity(0.20)
    /// Secondary text on a row drawn with the accent selection.
    static let selectedSecondaryText = Color.white.opacity(0.82)
    /// The drawn connection switch: its track when off, its knob's edge, on-indicator, and pressed lens fill.
    static let switchOffTrack = Color.secondary.opacity(0.32)
    static let switchKnobEdge = Color.black.opacity(0.12)
    static let switchOnIndicator = Color.white.opacity(0.72)
    static let switchPressedLensFill = Color.white.opacity(0.46)
    static let confirmTintBorder = Color.green.opacity(0.48)

    /// Option A removes outer radial glows beneath prominent CTA pills while preserving the token API.
    static func prominentAmbientHalo(for tint: Color) -> RadialGradient {
        RadialGradient(
            stops: [
                .init(color: Color.clear, location: 0.0),
                .init(color: Color.clear, location: 1.0),
            ],
            center: .center,
            startRadius: 4,
            endRadius: 44
        )
    }

    /// Liquid Glass control surface opacities, strokes, and `AetherLensSlider` geometry.
    static func prominentGlassFill(_ tint: Color) -> Color { tint.opacity(0.95) }
    static let sliderTrackHeight: CGFloat = 6
    static let sliderThumbRestWidth: CGFloat = 22
    static let sliderThumbRestHeight: CGFloat = 18
    static let sliderThumbLensWidth: CGFloat = 36
    static let sliderThumbLensHeight: CGFloat = 26
    static let sliderThumbRestFill = Color.white.opacity(0.92)
    static let sliderLensTint = Color.white.opacity(0.28)
    static let prominentGlassPressedOpacity: Double = 0.88
    static let glassPressedOpacity: Double = 0.85
    static let disabledControlOpacity: Double = 0.45
    static let focusRingOpacity: Double = 0.65
    static let glassFallbackHairlineWidth: CGFloat = 0.75
    static let focusRingWidth: CGFloat = 1.5

    // MARK: - Motion
    //
    // A shared motion vocabulary so state changes read as one system instead
    // of each view inventing its own timing. Durations stay short because this
    // is a utility app: motion should explain what changed, never make the
    // user wait for it. All of these respect Reduce Motion through
    // `AetherVisual.animation(_:)`.

    /// Status changes, badges, and inline text swaps.
    static let quickFade = Animation.easeOut(duration: 0.18)
    /// A page arriving after sidebar navigation: opacity only, so the page
    /// is laid out once and only composited during the fade.
    static let pageFade = Animation.easeOut(duration: 0.16)
    /// Default for layout and value changes that should feel physical.
    static let gentleSpring = Animation.spring(response: 0.32, dampingFraction: 0.86)
    /// Larger surfaces: panel swaps, list reflow, section reveals.
    static let panelSpring = Animation.spring(response: 0.42, dampingFraction: 0.88)

    /// Whether reduced motion is forced via the UI review environment or the
    /// system accessibility display preference.
    static var isReduceMotionForced: Bool {
#if DEBUG
        if ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_REDUCE_MOTION"] == "1" {
            return true
        }
#endif
        return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Returns `animation` unless the user asked for reduced motion, in which
    /// case state still changes but does so without travel.
    static func animation(_ animation: Animation) -> Animation? {
        isReduceMotionForced ? nil : animation
    }

    /// Variant that also respects SwiftUI's reactive `accessibilityReduceMotion`
    /// environment alongside `AETHERROUTE_UI_REVIEW_REDUCE_MOTION` and AppKit's setting.
    static func animation(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : Self.animation(animation)
    }

    static let pageHorizontalPadding = s5
    static let pageTopPadding = s5
    static let pageBottomPadding = s6
    /// Space between top-level blocks of a page, including after its header.
    static let sectionSpacing = s4
    // Card insets, one per kind of card:
    /// A card of content: text, controls, a graph.
    static let cardPadding = s4
    /// A welcome or onboarding card that stands alone on a page.
    static let heroCardPadding = s5
    /// A card that holds a list whose rows carry their own padding.
    static let listCardInset = s2
    /// How far a group's heading and footnote sit in from its card's edge,
    /// on pages and in Settings alike.
    static let sectionHeaderInset = s2
    /// Reading width for forms and settings-like pages.
    static let contentMaxWidth: CGFloat = 720
    /// Secondary and tertiary text as plain greys. Liquid Glass renders the
    /// hierarchical `.secondary`/`.tertiary` styles — and AppKit's label
    /// colours — vibrantly, which on a glass card measured about 3:1, under
    /// the 4.5:1 small text needs. These keep about 6:1 in both appearances.
    static let secondaryText = AetherTextStyle(light: 0.18, dark: 0.86)
    static let tertiaryText = AetherTextStyle(light: 0.26, dark: 0.80)
    /// Secondary text on a tinted card, such as the Overview hero.
    static let strongSecondaryText = AetherTextStyle(light: 0.18, dark: 0.86)
    static let formMaxWidth: CGFloat = 720
    /// Dashboard and list pages use more of a large window before centering,
    /// so a maximized window does not read as half-loaded.
    static let wideContentMaxWidth: CGFloat = 960
    static let sidebarWidth: CGFloat = 200
    static let sidebarMinWidth: CGFloat = 180
    static let sidebarMaxWidth: CGFloat = 260
    static let windowWidth: CGFloat = 960
    static let windowHeight: CGFloat = 680
    /// The smallest main and Settings window; every page is reviewed at it.
    static let windowMinWidth: CGFloat = 780
    static let windowMinHeight: CGFloat = 560
    static let popoverWidth: CGFloat = 380
    /// Floating profile picker popover width on Overview (`0` layout shift).
    static let overviewPopoverWidth: CGFloat = 320
    /// Floating profile switcher popover width from the page toolbar pill.
    static let toolbarPopoverWidth: CGFloat = 340
    /// Maximum text column width inside a proxy group dock tab.
    static let groupTabTextMaxWidth: CGFloat = 176
    /// Floating exit-node picker popover width on Overview (`0` layout shift).
    static let exitNodePopoverWidth: CGFloat = 380
    /// Maximum scroll viewport height for the floating exit-node popover list.
    static let exitNodePopoverListMaxHeight: CGFloat = 240
    /// Fanito-standard 368pt all-in-one instrument menu bar popover width.
    static let menuBarPopoverWidth: CGFloat = 368
    /// Minimum available width to switch Overview into the 2-column 42/58 Bento layout.
    static let overviewBentoMinWidth: CGFloat = 740
    /// Height of the Overview live RX/TX area waveform chart.
    static let trafficChartHeight: CGFloat = 110
    /// Compact height of the Menu Bar popover RX/TX area sparkline (Plan B).
    static let menuCompactTrafficChartHeight: CGFloat = 40
    /// Medallion diameter in the single-row Overview Hero strip.
    static let overviewHeroMedallionSize: CGFloat = 48
    /// Medallion diameter in the compact Menu Bar popover header.
    static let menuBarPopoverMedallionSize: CGFloat = 40
    /// Linked brand badge diameter in the sidebar header.
    static let sidebarBrandBadgeSize: CGFloat = 28
    static let helpPopoverMaxHeight: CGFloat = 360

    private final class MenuButtonTextCache: @unchecked Sendable {
        static let shared = MenuButtonTextCache()
        private let lock = NSLock()
        private var cache: [String: Text] = [:]

        func text(title: String, systemImage: String) -> Text {
            let key = "\(systemImage)|\(title)"
            lock.lock()
            if let existing = cache[key] {
                lock.unlock()
                return existing
            }
            lock.unlock()
            var interpolation = LocalizedStringKey.StringInterpolation(literalCapacity: 1, interpolationCount: 2)
            interpolation.appendInterpolation(Image(systemName: systemImage))
            interpolation.appendLiteral(" ")
            interpolation.appendInterpolation(Text(verbatim: title))
            let built = Text(LocalizedStringKey(stringInterpolation: interpolation))
            lock.lock()
            if cache.count >= 256 {
                cache.removeAll(keepingCapacity: true)
            }
            cache[key] = built
            lock.unlock()
            return built
        }
    }

    /// Renders an SF Symbol and localized title as a single primitive `Text` leaf
    /// inside `Menu` labels styled with `.menuStyle(.button)` + custom `ButtonStyle`,
    /// preventing macOS 27 from splitting `HStack`/`Label` into multiple or detached `AXMenuButton`s.
    static func menuButtonText(title: String, systemImage: String) -> Text {
        MenuButtonTextCache.shared.text(title: title, systemImage: systemImage)
    }
    static let shortcutPopoverListMinHeight: CGFloat = 168
    static let shortcutPopoverListIdealHeight: CGFloat = 224
    static let shortcutPopoverListMaxHeight: CGFloat = 260
    static let menuNodePaneDefaultHeight: CGFloat = 396
    static let menuNodePaneMinHeight: CGFloat = 340
    /// Sheet content follows the final dialog handoff rather than the page
    /// spacing grid.
    static let dialogPadding: CGFloat = 26
    /// Every capsule (status, count, latency) shares these insets so pills
    /// line up wherever they sit side by side.
    static let pillHorizontalPadding = s2
    static let pillVerticalPadding = s1
    // Icon tiles come in five sizes and no others:
    /// Sidebar rows and tiles inline with text (table cells).
    static let iconTileSize: CGFloat = 22
    /// Colour tile leading a System Settings-style row (Overview route
    /// group, DNS settings, menu bar rows). Row dividers start after it.
    static let rowTileSize: CGFloat = 26
    /// Leading tile of a card or a two-line list row.
    static let cardTileSize: CGFloat = 34
    /// Symbol tile at the top of every sheet and onboarding card.
    static let sheetIconSize: CGFloat = 44
    /// The single tile above a centred empty or welcome state.
    static let heroTileSize: CGFloat = 56
    /// A search field in a page header or toolbar. On a row of its own it
    /// fills the column instead.
    static let searchFieldWidth: CGFloat = 220
    /// The narrowest a search field shrinks to beside a filter.
    static let searchFieldMinWidth: CGFloat = 140
    /// A vertical separator between groups of values on one line.
    static let inlineSeparatorHeight: CGFloat = 18
    /// The brand mark: beside the app name in the sidebar, and large on
    /// About and network setup.
    static let brandMarkSize: CGFloat = 28
    static let brandHeroSize: CGFloat = 72
    /// An icon-only button inside a row (edit, delete, copy, more).
    static let iconButtonSize: CGFloat = 24
    /// An app's own icon beside its name in a list or table.
    static let appIconSize: CGFloat = 20
    // Row heights, one per kind of row:
    /// A System Settings row in a card: Overview route rows, DNS policy
    /// rows and every Settings form row.
    static let rowHeight: CGFloat = 52
    /// A row on a compact surface: the menu bar panel, the session bar.
    static let compactRowHeight: CGFloat = 44
    /// A row in a dense list: rules, proxy nodes.
    static let listRowHeight: CGFloat = 40
    /// A table cell or an inline input bar.
    static let tableRowHeight: CGFloat = 36
    /// A two-line row led by a `cardTileSize` tile: profiles.
    static let twoLineRowHeight: CGFloat = 60
    /// An inline placeholder where content appears later (traffic graph).
    static let placeholderMinHeight: CGFloat = 96
    /// The empty-state card that stands in for a whole page or section.
    static let emptyStateMinHeight: CGFloat = 210
    /// Where a divider between rows that lead with a `rowTileSize` tile
    /// starts: past the row inset, the tile and the gap after it.
    static let rowDividerInset = s4 + rowTileSize + s3
    /// Gap between the drawn connection switch's track and its knob.
    static let switchKnobInset: CGFloat = 3
    /// Status dots beside a row title or in a pill.
    static let statusDotSize: CGFloat = 6
    /// Width shared by the small single-purpose sheets (rename, subscription,
    /// archive password, iCloud, custom rule, connection details).
    static let sheetMinWidth: CGFloat = 460
    static let sheetIdealWidth: CGFloat = 520
    static let sheetMaxWidth: CGFloat = 680
    /// Sheets that hold a list, a long form or a document: node editors,
    /// the node inventory, network setup, privacy commitments, licenses.
    static let largeSheetMinWidth: CGFloat = 560
    static let largeSheetIdealWidth: CGFloat = 680
    static let largeSheetMaxWidth: CGFloat = 900
    static let largeSheetMinHeight: CGFloat = 480
    static let largeSheetIdealHeight: CGFloat = 600
    static let largeSheetMaxHeight: CGFloat = 760
    /// The scrolling form of a detail sheet whose actions stay pinned below
    /// it, so the sheet fits the smallest window under the toolbar.
    static let sheetFormMinHeight: CGFloat = 240
    static let sheetFormIdealHeight: CGFloat = 420
    static let sheetFormMaxHeight: CGFloat = 520
    static let codeEditorMinHeight: CGFloat = 152
    /// A large sheet with a sidebar and a detail pane (licenses).
    static let splitSheetMinWidth: CGFloat = 760
    static let onboardingTopPadding = s6 + s5
    /// First-run pages: the card of what is granted, its row hairline inset
    /// (past the leading icon), the primary button and the illustration band.
    static let onboardingCardWidth: CGFloat = 520
    static let onboardingRowDividerInset = s4 + rowTileSize + s3
    static let onboardingButtonWidth: CGFloat = 240
    static let onboardingIllustrationHeight: CGFloat = 128
    /// Distance from the window top to floating overlays (command palette).
    static let overlayTopInset = s6 * 3
    static let tableContentIndent = s6 * 3

    static let brandGradient = LinearGradient(
        colors: [portalLight, portalMid, portalDark],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

}

struct AetherRouteBrandTile: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.aetherColorStudy) private var colorStudy
    var size: CGFloat = 32
    var isActive = false

    var body: some View {
        let radius = size * 0.27
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape
                .fill(AetherVisual.dynamicPanelFill)
                .overlay {
                    shape.strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.75)
                }
            Image(systemName: "paperplane.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(AetherVisual.brandIconColor(for: colorStudy, colorScheme: colorScheme))
                .offset(x: -size * 0.015, y: size * 0.015)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(Text(verbatim: "AetherRoute"))
    }
}

/// Indeterminate progress sweep shown while connecting. It is an overlay
/// strip, so the card height never changes when it appears.
struct ConnectionLuminousBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var controlActiveState
    var isVisible: Bool = true
    @State private var phase: CGFloat = -0.5

    private var effectiveReduceMotion: Bool {
        reduceMotion || AetherVisual.isReduceMotionForced
    }

    private var shouldAnimate: Bool {
        !effectiveReduceMotion
            && controlActiveState != .inactive
            && isVisible
    }

    var body: some View {
        let barAccent = AetherVisual.dynamicThemeAccent
        GeometryReader { proxy in
            let width = proxy.size.width
            Rectangle()
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: barAccent.opacity(0.3), location: 0.2),
                            .init(color: barAccent, location: 0.5),
                            .init(color: barAccent.opacity(0.3), location: 0.8),
                            .init(color: .clear, location: 1.0),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: max(width * 0.45, 120), height: 2.5)
                .offset(x: phase * width)
        }
        .frame(height: 2.5)
        .clipped()
        .onAppear {
            updateAnimation(active: shouldAnimate)
        }
        .onDisappear {
            updateAnimation(active: false)
        }
        .onChange(of: reduceMotion) { _, _ in
            updateAnimation(active: shouldAnimate)
        }
        .onChange(of: controlActiveState) { _, _ in
            updateAnimation(active: shouldAnimate)
        }
        .onChange(of: isVisible) { _, _ in
            updateAnimation(active: shouldAnimate)
        }
    }

    private func updateAnimation(active: Bool) {
        // Reduce Motion or inactive/hidden window keeps the strip as a static cue and stops ongoing repeats dynamically.
        guard active else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                phase = 0.275
            }
            return
        }
        phase = -0.5
        withAnimation(
            .linear(duration: 1.3)
                .repeatForever(autoreverses: false)
        ) {
            phase = 1.1
        }
    }
}

/// 0.5pt whisper-quiet horizontal hairline divider for v4.0 unified smoked-slate sheets.
struct AetherInstrumentHairline: View {
    var leadingInset: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(AetherVisual.subtleHairlineStroke)
            .frame(height: 0.5)
            .padding(.leading, leadingInset)
            .accessibilityHidden(true)
    }
}

private struct AetherPanelModifier: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.aetherColorStudy) private var colorStudy

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.panelRadius, style: .continuous)
        let panelFillStyle = AetherDynamicSurfaceStyle(
            role: .panel,
            colorStudy: colorStudy
        )
        let rimStyle = AetherPanelStrokeStyle(
            colorStudy: colorStudy
        )
        content
            .background(panelFillStyle, in: shape)
            .overlay {
                shape.strokeBorder(
                    rimStyle,
                    lineWidth: contrast == .increased ? 1 : 0.75
                )
            }
    }
}

struct AetherStageBackgroundModifier: ViewModifier {
    @Environment(\.aetherColorStudy) private var colorStudy

    func body(content: Content) -> some View {
        content
            .background(
                AetherDynamicSurfaceStyle(
                    role: .stageCanvas,
                    colorStudy: colorStudy,
                    transparency: 0.0
                )
            )
    }
}

private struct AetherGlassModifier<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.aetherEffectiveWindowTransparency) private var envTransparency
    @Environment(\.aetherColorStudy) private var colorStudy
    let shape: S
    let tint: Color?
    let interactive: Bool
    let prefersClear: Bool
    let transparency: Double

    func body(content: Content) -> some View {
        let effective = reduceTransparency ? 0.0 : min(transparency, envTransparency)
        if reduceTransparency || effective <= 0.001 {
            content
                .background {
                    ZStack {
                        shape.fill(
                            AetherDynamicSurfaceStyle(
                                role: .panel,
                                colorStudy: colorStudy,
                                transparency: 0.0
                            )
                        )
                        if let tint {
                            shape.fill(AetherVisual.tintFill(tint))
                        }
                    }
                }
                .overlay {
                    shape.stroke(
                        AetherVisual.cardStroke,
                        lineWidth: AetherVisual.glassFallbackHairlineWidth
                    )
                }
        } else if #available(macOS 26, *) {
            content.glassEffect(
                (prefersClear ? Glass.clear : Glass.regular).tint(tint).interactive(interactive),
                in: shape
            )
        } else {
            let materialOpacity = AetherWindowTransparencyMetrics.floatingMaterialOpacity(for: effective)
            content
                .background {
                    ZStack {
                        if prefersClear || effective >= 0.65 {
                            shape.fill(.ultraThinMaterial)
                                .opacity(materialOpacity)
                        } else {
                            shape.fill(.regularMaterial)
                                .opacity(materialOpacity)
                        }
                        if let tint {
                            shape.fill(AetherVisual.tintFill(tint))
                        }
                    }
                }
                .overlay {
                    shape.stroke(
                        AetherVisual.glassSpecularStroke,
                        lineWidth: AetherVisual.glassFallbackHairlineWidth
                    )
                }
        }
    }
}

/// Hardware-composited native macOS behind-window frosted glass (`NSVisualEffectView`
/// with `.behindWindow` blending) plus Color Study living fluted optics. When Reduce Transparency
/// is enabled or Window Transparency is Solid (`0%`), disables desktop behind-window blur while
/// retaining the opaque Color Study stage canvas and living fluted light optics (`0%` @MainActor CPU).
struct AetherWindowFrostedBackdropView: View {
    @ObservedObject private var transparencyController = AppWindowTransparencyController.shared
    @ObservedObject private var atmosphereController = AppAtmosphereController.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible

    var body: some View {
        let effectiveTransparency = reduceTransparency ? 0.0 : transparencyController.transparency
        let snap = atmosphereController.snapshot
        if !reduceTransparency && effectiveTransparency > 0.001 {
            WindowFrostedBackdropRepresentable(
                transparency: effectiveTransparency,
                colorStudy: snap,
                isActive: isMainWindowVisible
            )
                .equatable()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else if snap.style.isSpectrumTheme {
            AetherSolidStageOpticsRepresentable(
                colorStudy: snap,
                isActive: isMainWindowVisible
            )
                .equatable()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private final class AetherBackdropTintNSView: NSView {
    private var transparency: Double = AppWindowTransparencyController.defaultTransparency
    private var colorStudy: AetherColorStudySnapshot = .default
    private var isWindowActive: Bool = true
    private var motionActiveSignature: String = ""
    private let ambientSilkLayer = CAGradientLayer()
    private let beamLayer = CAGradientLayer()
    private var ribLayers: [CAShapeLayer] = []

    override var wantsUpdateLayer: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        autoresizingMask = [.width, .height]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func makeBackingLayer() -> CALayer {
        let tintLayer = CALayer()
        let noAnim: [String: CAAction] = [
            "backgroundColor": NSNull(),
            "bounds": NSNull(),
            "position": NSNull(),
            "hidden": NSNull(),
            "colors": NSNull(),
            "locations": NSNull(),
            "startPoint": NSNull(),
            "endPoint": NSNull(),
            "path": NSNull(),
            "strokeColor": NSNull(),
            "opacity": NSNull(),
            "transform": NSNull(),
        ]
        tintLayer.actions = noAnim
        ambientSilkLayer.actions = noAnim
        beamLayer.actions = noAnim
        tintLayer.addSublayer(ambientSilkLayer)
        tintLayer.addSublayer(beamLayer)

        var ribs: [CAShapeLayer] = []
        ribs.reserveCapacity(7)
        for idx in 0..<7 {
            let rib = CAShapeLayer()
            rib.fillColor = nil
            rib.lineWidth = idx == 3 ? 1.15 : 0.75
            rib.actions = noAnim
            tintLayer.addSublayer(rib)
            ribs.append(rib)
        }
        ribLayers = ribs
        return tintLayer
    }

    func update(
        transparency: Double,
        colorStudy: AetherColorStudySnapshot = AetherColorStudyRuntimeState.current,
        isActive: Bool? = nil
    ) {
        self.transparency = transparency
        self.colorStudy = colorStudy
        if let isActive {
            self.isWindowActive = isActive
        }
        refreshTintColor()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            clearLivingAnimations()
        } else {
            refreshTintColor()
        }
    }

    override func layout() {
        super.layout()
        refreshOpticsGeometry()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshTintColor()
    }

    override func updateLayer() {
        refreshTintColor()
    }

    private func refreshTintColor() {
        guard let layer else { return }
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        layer.backgroundColor = AetherVisual.windowBackdropTintNSColor(
            for: transparency,
            colorStudy: colorStudy,
            isDark: isDark
        ).cgColor
        refreshOpticsGeometry()
    }

    private func clearLivingAnimations() {
        guard !motionActiveSignature.isEmpty else { return }
        motionActiveSignature = ""
        ambientSilkLayer.removeAllAnimations()
        beamLayer.removeAllAnimations()
        for rib in ribLayers {
            rib.removeAllAnimations()
        }
    }

    private func refreshOpticsGeometry() {
        let w = bounds.width
        let h = bounds.height
        let p = min(max(colorStudy.position, 0.0), 1.0)
        let increasedContrast = AetherVisual.AccessibilityDisplayCache.shared.increaseContrast
        guard w > 24, h > 24, colorStudy.style.isSpectrumTheme, p > 0.005 else {
            clearLivingAnimations()
            ambientSilkLayer.isHidden = true
            beamLayer.isHidden = true
            for rib in ribLayers { rib.isHidden = true }
            return
        }

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let sample = AetherColorStudySpectrum.sample(style: colorStudy.style, position: p, isDark: isDark)
        let contrastScale = increasedContrast ? 0.45 : 1.0
        let opticsScale = sample.opticsIntensity * contrastScale
        let waveRatio = CGFloat(sample.waveFrontRatio)

        // Layer 1: Secondary counter-drifting silk mist harmonic sheen
        ambientSilkLayer.isHidden = false
        ambientSilkLayer.frame = bounds
        let silkStart = CGPoint(x: max(0.0, 1.0 - waveRatio - 0.25), y: 0.0)
        let silkEnd = CGPoint(x: min(1.0, 1.0 - waveRatio + 0.30), y: 1.0)
        ambientSilkLayer.startPoint = silkStart
        ambientSilkLayer.endPoint = silkEnd
        let silkAlpha = (isDark ? 0.16 : 0.20) * opticsScale
        ambientSilkLayer.colors = [
            NSColor.clear.cgColor,
            sample.t2.mixed(with: sample.t3, by: isDark ? 0.45 : 0.22).nsColor(alpha: silkAlpha).cgColor,
            NSColor.clear.cgColor,
        ]
        ambientSilkLayer.locations = [0.0, 0.50, 1.0]

        // Layer 2: Primary 28-deg architectural sunbeam ("Light in a Line")
        beamLayer.isHidden = false
        beamLayer.frame = bounds
        let beamStart = CGPoint(x: max(0.0, waveRatio - 0.24), y: 1.0)
        let beamEnd = CGPoint(x: min(1.0, waveRatio + 0.22), y: 0.0)
        beamLayer.startPoint = beamStart
        beamLayer.endPoint = beamEnd
        let beamPeakAlpha = (isDark ? 0.23 : 0.28) * opticsScale
        let beamMidAlpha = (isDark ? 0.14 : 0.17) * opticsScale
        let beamColor = isDark ? sample.t2.mixed(with: sample.t3, by: 0.38) : sample.t2.mixed(with: sample.t1, by: 0.32)
        beamLayer.colors = [
            NSColor.clear.cgColor,
            beamColor.nsColor(alpha: beamPeakAlpha).cgColor,
            sample.t3.nsColor(alpha: beamMidAlpha).cgColor,
            NSColor.clear.cgColor,
        ]
        beamLayer.locations = [0.0, 0.44, 0.68, 1.0]

        // Layer 3: 7 Fluted S-curve refractive glass ribs
        let waveX = w * waveRatio
        let spacing = CGFloat(26.0 + 16.0 * p)
        for (idx, rib) in ribLayers.enumerated() {
            rib.isHidden = false
            rib.frame = bounds
            let offset = (CGFloat(idx) - 3.0) * spacing
            let xTop = waveX + offset + 38.0
            let xBot = waveX + offset - 32.0
            let bend = CGFloat(24.0 * sin(p * .pi + Double(idx) * 0.36))

            let path = CGMutablePath()
            let topY = isFlipped ? -8.0 : h + 8.0
            let botY = isFlipped ? h + 8.0 : -8.0
            let c1Y = isFlipped ? h * 0.35 : h * 0.65
            let c2Y = isFlipped ? h * 0.66 : h * 0.34
            path.move(to: CGPoint(x: xTop, y: topY))
            path.addCurve(
                to: CGPoint(x: xBot, y: botY),
                control1: CGPoint(x: xTop - bend, y: c1Y),
                control2: CGPoint(x: xBot + bend, y: c2Y)
            )
            rib.path = path
            let distPenalty = Double(abs(idx - 3)) * 0.03
            let baseAlpha = max(0.045, (isDark ? 0.20 : 0.23) - distPenalty) * opticsScale
            let ribTone = isDark ? sample.t1 : sample.t3.mixed(with: sample.t2, by: 0.35)
            rib.strokeColor = ribTone.nsColor(alpha: baseAlpha).cgColor
        }

        syncLivingMotion(beamStart: beamStart, beamEnd: beamEnd, silkStart: silkStart, silkEnd: silkEnd)
    }

    /// Pure WindowServer GPU-composited CoreAnimation breathing loops (`0.0%` @MainActor CPU, `0 MB` IOSurface).
    private func syncLivingMotion(
        beamStart: CGPoint,
        beamEnd: CGPoint,
        silkStart: CGPoint,
        silkEnd: CGPoint
    ) {
        let hostWindowVisible: Bool = {
            guard let win = window else { return false }
            return win.isVisible && !win.isMiniaturized && win.occlusionState.contains(.visible)
        }()
        let shouldAnimate = colorStudy.style.isSpectrumTheme
            && colorStudy.isMotionEnabled
            && isWindowActive
            && hostWindowVisible
            && !AetherVisual.AccessibilityDisplayCache.shared.reduceMotion
            && !AetherVisual.isReduceMotionForced

        guard shouldAnimate else {
            clearLivingAnimations()
            return
        }

        let pctBucket = Int((colorStudy.position * 100.0).rounded())
        let sig = "\(pctBucket)"
        guard sig != motionActiveSignature || beamLayer.animation(forKey: "livingBeamStart") == nil else { return }
        motionActiveSignature = sig

        let ease = CAMediaTimingFunction(name: .easeInEaseOut)

        let beamStartAnim = CABasicAnimation(keyPath: "startPoint")
        beamStartAnim.fromValue = CGPoint(x: max(0.0, beamStart.x - 0.08), y: beamStart.y)
        beamStartAnim.toValue = CGPoint(x: min(1.0, beamStart.x + 0.08), y: beamStart.y)
        beamStartAnim.duration = 11.5
        beamStartAnim.autoreverses = true
        beamStartAnim.repeatCount = .infinity
        beamStartAnim.isRemovedOnCompletion = false
        beamStartAnim.timingFunction = ease

        let beamEndAnim = CABasicAnimation(keyPath: "endPoint")
        beamEndAnim.fromValue = CGPoint(x: max(0.0, beamEnd.x - 0.08), y: beamEnd.y)
        beamEndAnim.toValue = CGPoint(x: min(1.0, beamEnd.x + 0.08), y: beamEnd.y)
        beamEndAnim.duration = 11.5
        beamEndAnim.autoreverses = true
        beamEndAnim.repeatCount = .infinity
        beamEndAnim.isRemovedOnCompletion = false
        beamEndAnim.timingFunction = ease

        let beamBreath = CABasicAnimation(keyPath: "opacity")
        beamBreath.fromValue = 0.76
        beamBreath.toValue = 1.0
        beamBreath.duration = 7.2
        beamBreath.autoreverses = true
        beamBreath.repeatCount = .infinity
        beamBreath.isRemovedOnCompletion = false
        beamBreath.timingFunction = ease

        beamLayer.add(beamStartAnim, forKey: "livingBeamStart")
        beamLayer.add(beamEndAnim, forKey: "livingBeamEnd")
        beamLayer.add(beamBreath, forKey: "livingBeamBreath")

        let silkDrift = CABasicAnimation(keyPath: "startPoint")
        silkDrift.fromValue = CGPoint(x: min(1.0, silkStart.x + 0.10), y: silkStart.y)
        silkDrift.toValue = CGPoint(x: max(0.0, silkStart.x - 0.10), y: silkStart.y)
        silkDrift.duration = 15.5
        silkDrift.autoreverses = true
        silkDrift.repeatCount = .infinity
        silkDrift.isRemovedOnCompletion = false
        silkDrift.timingFunction = ease
        ambientSilkLayer.add(silkDrift, forKey: "livingSilkDrift")

        for (idx, rib) in ribLayers.enumerated() {
            let driftAmp = CGFloat(14.0 + Double(idx % 3) * 4.5)
            let ribDrift = CABasicAnimation(keyPath: "transform.translation.x")
            ribDrift.fromValue = -driftAmp
            ribDrift.toValue = driftAmp
            ribDrift.duration = 8.6 + Double(idx) * 0.72
            ribDrift.timeOffset = Double(idx) * 1.1
            ribDrift.autoreverses = true
            ribDrift.repeatCount = .infinity
            ribDrift.isRemovedOnCompletion = false
            ribDrift.timingFunction = ease

            let ribShimmer = CABasicAnimation(keyPath: "opacity")
            ribShimmer.fromValue = 0.68
            ribShimmer.toValue = 1.0
            ribShimmer.duration = 5.8 + Double(idx) * 0.55
            ribShimmer.timeOffset = Double(idx) * 0.85
            ribShimmer.autoreverses = true
            ribShimmer.repeatCount = .infinity
            ribShimmer.isRemovedOnCompletion = false
            ribShimmer.timingFunction = ease

            rib.add(ribDrift, forKey: "livingRibDrift")
            rib.add(ribShimmer, forKey: "livingRibShimmer")
        }
    }
}

final class AetherSolidStageOpticsNSView: NSView {
    private let tintView: AetherBackdropTintNSView
    nonisolated(unsafe) private var occlusionObserver: NSObjectProtocol?

    override init(frame frameRect: NSRect) {
        self.tintView = AetherBackdropTintNSView(frame: frameRect)
        super.init(frame: frameRect)
        layerContentsRedrawPolicy = .never
        addSubview(tintView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let occlusionObserver {
            NotificationCenter.default.removeObserver(occlusionObserver)
        }
    }

    override func layout() {
        super.layout()
        if tintView.frame != bounds {
            tintView.frame = bounds
        }
    }

    func updateOptics(colorStudy: AetherColorStudySnapshot, isActive: Bool? = nil) {
        tintView.update(transparency: 0.0, colorStudy: colorStudy, isActive: isActive)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let occlusionObserver {
            NotificationCenter.default.removeObserver(occlusionObserver)
            self.occlusionObserver = nil
        }
        guard let window else {
            tintView.update(transparency: 0.0, colorStudy: AetherColorStudyRuntimeState.current, isActive: false)
            return
        }
        AppWindowTransparencyController.shared.applyWindowBacking(
            to: window,
            opaqueBackgroundColor: AetherVisual.stageCanvasNSColor
        )
        occlusionObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tintView.update(transparency: 0.0, colorStudy: AetherColorStudyRuntimeState.current)
            }
        }
    }
}

private struct AetherSolidStageOpticsRepresentable: NSViewRepresentable, Equatable {
    let colorStudy: AetherColorStudySnapshot
    let isActive: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.colorStudy == rhs.colorStudy && lhs.isActive == rhs.isActive
    }

    func makeNSView(context: Context) -> AetherSolidStageOpticsNSView {
        let view = AetherSolidStageOpticsNSView()
        view.updateOptics(colorStudy: colorStudy, isActive: isActive)
        return view
    }

    func updateNSView(_ nsView: AetherSolidStageOpticsNSView, context: Context) {
        nsView.updateOptics(colorStudy: colorStudy, isActive: isActive)
        if let window = nsView.window {
            AppWindowTransparencyController.shared.applyWindowBacking(
                to: window,
                opaqueBackgroundColor: AetherVisual.stageCanvasNSColor
            )
        }
    }
}

final class AetherFrostedBackdropNSView: NSVisualEffectView {
    private let tintView: AetherBackdropTintNSView
    nonisolated(unsafe) private var occlusionObserver: NSObjectProtocol?

    override init(frame frameRect: NSRect) {
        self.tintView = AetherBackdropTintNSView(frame: frameRect)
        super.init(frame: frameRect)
        blendingMode = .behindWindow
        material = .underWindowBackground
        state = .active
        isEmphasized = false
        layerContentsRedrawPolicy = .never
        addSubview(tintView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let occlusionObserver {
            NotificationCenter.default.removeObserver(occlusionObserver)
        }
    }

    override func layout() {
        super.layout()
        if tintView.frame != bounds {
            tintView.frame = bounds
        }
    }

    func updateBackdropTint(
        transparency: Double,
        colorStudy: AetherColorStudySnapshot = AetherColorStudyRuntimeState.current,
        isActive: Bool? = nil
    ) {
        tintView.update(transparency: transparency, colorStudy: colorStudy, isActive: isActive)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let occlusionObserver {
            NotificationCenter.default.removeObserver(occlusionObserver)
            self.occlusionObserver = nil
        }
        guard let window else {
            tintView.update(transparency: 0.0, colorStudy: AetherColorStudyRuntimeState.current, isActive: false)
            return
        }
        AppWindowTransparencyController.shared.applyWindowBacking(
            to: window,
            opaqueBackgroundColor: AetherVisual.stageCanvasNSColor
        )
        occlusionObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.tintView.update(
                    transparency: AppWindowTransparencyController.shared.effectiveTransparency,
                    colorStudy: AetherColorStudyRuntimeState.current
                )
            }
        }
    }
}

private struct WindowFrostedBackdropRepresentable: NSViewRepresentable, Equatable {
    let transparency: Double
    let colorStudy: AetherColorStudySnapshot
    let isActive: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        abs(lhs.transparency - rhs.transparency) < 0.001
            && lhs.colorStudy == rhs.colorStudy
            && lhs.isActive == rhs.isActive
    }

    func makeNSView(context: Context) -> AetherFrostedBackdropNSView {
        let view = AetherFrostedBackdropNSView()
        applyState(to: view)
        return view
    }

    func updateNSView(_ nsView: AetherFrostedBackdropNSView, context: Context) {
        applyState(to: nsView)
        if let window = nsView.window {
            AppWindowTransparencyController.shared.applyWindowBacking(
                to: window,
                opaqueBackgroundColor: AetherVisual.stageCanvasNSColor
            )
        }
    }

    private func applyState(to view: AetherFrostedBackdropNSView) {
        if view.blendingMode != .behindWindow {
            view.blendingMode = .behindWindow
        }
        let targetMaterial = AetherWindowTransparencyMetrics.backdropMaterial(for: transparency)
        if view.material != targetMaterial {
            view.material = targetMaterial
        }
        if isActive {
            if view.state != .active {
                view.state = .active
            }
        } else if view.state != .inactive {
            view.state = .inactive
        }
        let targetAlpha = CGFloat(AetherWindowTransparencyMetrics.backdropBlurAlpha(for: transparency))
        if abs(view.alphaValue - targetAlpha) > 0.001 {
            view.alphaValue = targetAlpha
        }
        view.updateBackdropTint(transparency: transparency, colorStudy: colorStudy, isActive: isActive)
    }
}

extension View {
    /// Applies the matte stage canvas background (`#EFEFF4` in Light Mode,
    /// grouped dark canvas in Dark Mode) beneath content cards.
    func aetherStageBackground() -> some View {
        modifier(AetherStageBackgroundModifier())
    }

    /// Injects global Window Transparency (resolved against Reduce Transparency)
    /// into the SwiftUI environment from `AppWindowTransparencyController.shared`.
    func aetherWindowTransparencyRoot() -> some View {
        modifier(AetherWindowTransparencyRootModifier())
    }

    /// System Liquid Glass from macOS 26, so floating chrome (`DetachedMenuPanelSurface`,
    /// `CommandPaletteView`, active `AetherLensSlider` lens) follows the person's
    /// Liquid Glass setting and Reduce Transparency. Earlier systems and Reduce Transparency /
    /// Solid mode get an opaque fallback or material with a specular top highlight hairline.
    func aetherGlass<S: Shape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false,
        prefersClear: Bool = false,
        transparency: Double = AppWindowTransparencyController.defaultTransparency
    ) -> some View {
        modifier(
            AetherGlassModifier(
                shape: shape,
                tint: tint,
                interactive: interactive,
                prefersClear: prefersClear,
                transparency: transparency
            )
        )
    }

    /// Zero-backdrop-capture specular control surface for page-embedded Liquid Glass
    /// controls (buttons, search fields, docks, session bars, filter chips) so
    /// switching pages never triggers CoreAnimation backdrop-capture allocations.
    @ViewBuilder
    func aetherControlGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        prominent: Bool = false,
        surfaceFill: Color? = nil,
        surfaceStyle: AetherDynamicSurfaceStyle? = nil
    ) -> some View {
        let resolvedStyle: AnyShapeStyle = {
            if let tint {
                return AnyShapeStyle(prominent ? AetherVisual.prominentGlassFill(tint) : AetherVisual.tintFill(tint))
            }
            if let surfaceStyle {
                return AnyShapeStyle(surfaceStyle)
            }
            if let surfaceFill {
                return AnyShapeStyle(surfaceFill)
            }
            return AnyShapeStyle(AetherVisual.dynamicControlGlassFill)
        }()
        background(resolvedStyle, in: shape)
            .overlay {
                shape.strokeBorder(
                    prominent ? AnyShapeStyle(AetherVisual.glassSpecularStroke) : AnyShapeStyle(AetherVisual.controlGlassOuterStroke),
                    lineWidth: 0.5
                )
            }
    }

    /// A button in page or sheet content: unified onto the compact inline Liquid Glass
    /// pill style so cards, sheets, and popovers share the same translucent grammar.
    @ViewBuilder
    func aetherButton(prominent: Bool = false) -> some View {
        if prominent {
            self.menuStyle(.button)
                .buttonStyle(.aetherGlassProminent(tier: .inline))
        } else {
            self.menuStyle(.button)
                .buttonStyle(.aetherGlassCapsule(tier: .inline))
        }
    }
}


// MARK: - Page skeleton
//
// Every primary page uses the same grammar: a header naming the page (the
// same word as its sidebar row) with page-level actions on the trailing edge,
// followed by content constrained by one of three width classes. Deciding the
// width here instead of per page is what keeps navigation from visibly
// reflowing the window.

enum AetherPageWidth {
    /// Forms and configuration: a comfortable reading measure.
    case reading
    /// Dashboards and card lists.
    case wide
    /// Tables that benefit from every available column.
    case full

    var maxWidth: CGFloat? {
        switch self {
        case .reading: AetherVisual.contentMaxWidth
        case .wide: AetherVisual.wideContentMaxWidth
        case .full: nil
        }
    }

    /// The centered column that holds the page. Reading content sits at the
    /// leading edge of the same column a wide page uses.
    var columnWidth: CGFloat? {
        switch self {
        case .reading, .wide: AetherVisual.wideContentMaxWidth
        case .full: nil
        }
    }
}

/// A white symbol on a rounded colour tile, as in System Settings' sidebar
/// and rows. The colour identifies the item; it never carries state.
struct AetherIconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = AetherVisual.iconTileSize

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Monochrome/hierarchical SF Symbol for sidebar navigation (Proposal 1:
/// Surge 6 × OrbStack), replacing saturated multi-color sidebar tiles.
/// Uses a fixed uniform optical frame so every sidebar label aligns evenly.
struct AetherSidebarSymbol: View {
    let symbol: String
    var isSelected: Bool = false
    var size: CGFloat = AetherVisual.iconTileSize

    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.monochrome)
            .font(.callout)
            .fontWeight(isSelected ? .semibold : .regular)
            .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(AetherVisual.secondaryText))
            .frame(width: size, height: size, alignment: .center)
            .accessibilityHidden(true)
    }
}

/// v4.0 Fanito-grade borderless monochrome instrument outline glyph.
/// Eliminates iOS-Settings colored rounded-square tiles so rows read as a unified
/// v4.0 monochrome borderless outline SF Symbol glyph (`13pt` medium) for rows on the unified
/// smoked-slate instrument sheet; preserves semantic error tint only for `.red`.
struct AetherSubtleRowIcon: View {
    let symbol: String
    let color: Color
    var size: CGFloat = AetherVisual.iconTileSize

    private var outlineSymbol: String {
        switch symbol {
        case "doc.text.fill": "doc.text"
        case "bolt.shield.fill": "bolt.shield"
        case "shield.fill": "shield"
        case "bolt.fill": "bolt"
        default: symbol
        }
    }

    var body: some View {
        Image(systemName: outlineSymbol)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: size * 0.54, weight: .medium))
            .foregroundStyle(foregroundStyle)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private var foregroundStyle: AnyShapeStyle {
        if color == .red {
            return AnyShapeStyle(AetherReadableTint(color: color))
        }
        return AnyShapeStyle(AetherVisual.secondaryText)
    }
}

/// Tiny semantic status dot paired with a tabular latency readout (`● 64 ms`).
/// Uses `AetherReadableTint` for contrast-safe semantic colors and
/// `.aetherLiveValue()` with `.monospacedDigit()` so live updates swap cleanly
/// without CoreGraphics glyph-cache growth.
struct AetherLatencyDot: View {
    let text: String
    let color: Color
    var isHollow: Bool = false
    var font: Font = .caption

    var body: some View {
        HStack(spacing: AetherVisual.s1) {
            if isHollow {
                Circle()
                    .strokeBorder(dotStyle, lineWidth: 1.25)
                    .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    .accessibilityHidden(true)
            } else {
                Circle()
                    .fill(dotStyle)
                    .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    .accessibilityHidden(true)
            }

            Text(verbatim: text)
                .font(font.weight(isNeutral ? .regular : .medium).monospacedDigit())
                .foregroundStyle(textStyle)
                .lineLimit(1)
                .aetherLiveValue()
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var isNeutral: Bool {
        color == .secondary
    }

    private var dotStyle: AnyShapeStyle {
        isNeutral
            ? AnyShapeStyle(AetherVisual.tertiaryText)
            : AnyShapeStyle(color)
    }

    private var textStyle: AnyShapeStyle {
        isNeutral
            ? AnyShapeStyle(AetherVisual.secondaryText)
            : AnyShapeStyle(AetherReadableTint(color: color))
    }
}

/// The label of an icon-only button in a row: the symbol in a small circle,
/// tinted by what the button does (accent to run, red to delete) or neutral.
struct AetherRowIconLabel: View {
    let symbol: String
    var tint: Color?

    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline)
            .foregroundStyle(foreground)
            .frame(width: AetherVisual.iconButtonSize, height: AetherVisual.iconButtonSize)
            .background(background, in: Circle())
    }

    private var foreground: AnyShapeStyle {
        if let tint { return AnyShapeStyle(AetherReadableTint(color: tint)) }
        return AnyShapeStyle(Color.primary)
    }

    private var background: Color {
        if let tint { return AetherVisual.tintFill(tint) }
        return AetherVisual.neutralFill
    }
}

/// A one-line message about an action or a field: red with a circle when
/// something failed (saving, importing), orange with a triangle when
/// something needs attention (a weakened setting, an invalid value). The
/// colour is the readable variant so it passes the contrast audit.
struct AetherInlineMessage: View {
    enum Kind {
        case failure
        case warning
        case success
        case info
    }

    let text: String
    var kind: Kind = .failure
    /// Overrides the kind's symbol when it says more (an hourglass).
    var systemImage: String?
    /// Field notes inside a form use caption; sheet and page messages callout.
    var isCompact = false

    var body: some View {
        Label(text, systemImage: systemImage ?? defaultSymbol)
            .font(isCompact ? .caption : .callout)
            .foregroundStyle(AetherReadableTint(color: tintColor))
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private var tintColor: Color {
        switch kind {
        case .failure: .red
        case .warning: .orange
        case .success: .green
        case .info: AetherVisual.dynamicThemeAccent
        }
    }

    private var defaultSymbol: String {
        switch kind {
        case .failure: "exclamationmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .success: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        }
    }
}

/// `AetherIconTile` with a letter instead of a symbol (a node's protocol).
struct AetherMonogramTile: View {
    let text: String
    let color: Color
    var size: CGFloat = AetherVisual.cardTileSize

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A state symbol in the column where rows put their tile: green ready,
/// orange stale or restricted, red failed, grey absent. It has no tile on
/// purpose; a coloured tile names a thing and must never carry state.
struct AetherStatusSymbol: View {
    let symbol: String
    let color: Color
    var size: CGFloat = AetherVisual.cardTileSize

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.6, weight: .semibold))
            .foregroundStyle(style)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private var style: AnyShapeStyle {
        color == .secondary
            ? AnyShapeStyle(AetherVisual.secondaryText)
            : AnyShapeStyle(AetherReadableTint(color: color))
    }
}

/// The page's large title with its actions on the same line, aligned to the
/// content's margins, as in App Store and Music on macOS 26. The window's
/// glass toolbar keeps only the sidebar button; the page scrolls beneath it.
/// The title and the actions are each built once and placed by
/// `AetherPageHeaderLayout`: the `ViewThatFits` this replaced built every
/// action twice on each page visit and measured them again on every layout,
/// the largest fixed cost of a page switch (1.5.2).
struct AetherPageHeader<Accessory: View>: View {
    let section: AppSection
    @ViewBuilder var accessory: Accessory

    init(
        _ section: AppSection,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.section = section
        self.accessory = accessory()
    }

    var body: some View {
        AetherPageHeaderLayout {
            Text(section.title)
                .font(.largeTitle.weight(.bold))
                .tracking(-0.5)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint(Text(section.subtitle))
                .accessibilityIdentifier("page-header-title-\(section.rawValue)")
            // Wraps onto further lines rather than widening the page when
            // long translations or a narrow window leave too little room.
            AetherFlowLayout(spacing: AetherVisual.s2) {
                accessory
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

/// Lays its subviews out left to right at their ideal sizes and starts a
/// new line when the next one would pass the proposed width.
struct AetherFlowLayout: Layout {
    var spacing: CGFloat

    private func lines(width: CGFloat, subviews: Subviews) -> [[(index: Int, size: CGSize)]] {
        var result: [[(index: Int, size: CGSize)]] = [[]]
        var lineWidth: CGFloat = 0
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            if width.isFinite, size.width > width {
                let wrapped = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
                size = CGSize(width: min(wrapped.width, width), height: wrapped.height)
            }
            let needed = result[result.count - 1].isEmpty ? size.width : lineWidth + spacing + size.width
            if needed > width, !result[result.count - 1].isEmpty {
                result.append([(index, size)])
                lineWidth = size.width
            } else {
                result[result.count - 1].append((index, size))
                lineWidth = needed
            }
        }
        return result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // A zero-width probe asks for minimum width + non-exploded height:
        // return width 0 with the single-line height (matching AetherPageHeaderLayout)
        // so long sentences inside flow rows never lock NavigationSplitView above 780 pt.
        let isZeroWidthProbe = if let w = proposal.width { w < 1 } else { false }
        let effectiveWidth: CGFloat = if let w = proposal.width, w >= 1, w.isFinite {
            w
        } else {
            .infinity
        }
        let all = lines(width: effectiveWidth, subviews: subviews)
        // Spelled out with explicit types: as one chained expression it
        // exceeded the type checker's time limit on slower Macs (1.5.2).
        var width: CGFloat = 0
        var height: CGFloat = 0
        for (lineIndex, line) in all.enumerated() {
            var lineWidth: CGFloat = 0
            var lineHeight: CGFloat = 0
            for (itemIndex, item) in line.enumerated() {
                lineWidth += item.size.width
                if itemIndex > 0 { lineWidth += spacing }
                lineHeight = max(lineHeight, item.size.height)
            }
            width = max(width, lineWidth)
            height += lineHeight
            if lineIndex > 0 { height += spacing }
        }
        return CGSize(width: isZeroWidthProbe ? 0 : width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(width: bounds.width, subviews: subviews) {
            var lineHeight: CGFloat = 0
            for item in line { lineHeight = max(lineHeight, item.size.height) }
            var x = bounds.minX
            for item in line {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + lineHeight / 2),
                    anchor: .leading,
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + spacing
            }
            y += lineHeight + spacing
        }
    }
}

/// Title leading and actions trailing on one line when both fit; otherwise
/// the actions move below the title, leading-aligned.
private struct AetherPageHeaderLayout: Layout {
    private static let gap = AetherVisual.s3
    private static let stackedSpacing = AetherVisual.s2

    private func fitsOnOneLine(width: CGFloat, subviews: Subviews) -> Bool {
        let title = subviews[0].sizeThatFits(.unspecified).width
        let actions = subviews[1].sizeThatFits(.unspecified).width
        return actions == 0 || title + Self.gap + actions <= width
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let title = subviews[0].sizeThatFits(.unspecified)
        let actions = subviews[1].sizeThatFits(.unspecified)
        // Stacks probe their children with a zero width for a minimum size;
        // wrapping the title to zero width answered with one letter per
        // line, a page taller than the window (1.5.2). Answer such probes
        // with the one-line size; only a real width wraps.
        guard let proposedWidth = proposal.width, proposedWidth >= 1, proposedWidth.isFinite else {
            return CGSize(width: 0, height: max(title.height, actions.height))
        }
        let width = proposedWidth
        if fitsOnOneLine(width: width, subviews: subviews) {
            return CGSize(width: width, height: max(title.height, actions.height))
        }
        let wrapped = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let wrappedActions = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: width, height: wrapped.height + Self.stackedSpacing + wrappedActions.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if fitsOnOneLine(width: bounds.width, subviews: subviews) {
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else {
            let wrapped = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: nil)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + wrapped.height + Self.stackedSpacing),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: nil)
            )
        }
    }
}

/// A filter row: the filter leading, the search field trailing (1.5.2).
/// The search gets its width first, from 140 up to 220 pt; the filter is
/// offered what is left. One measurement of each per pass: an `HStack`
/// with a flexible search field probed the filter's `ViewThatFits` (and
/// its native segmented control) many times per layout, which made
/// switching to Connections about 70 ms slower.
struct AetherFilterBarLayout: Layout {
    private static let gap = AetherVisual.s3

    private func widths(for width: CGFloat, subviews: Subviews) -> (filter: CGFloat, search: CGFloat) {
        let filterIdeal = subviews[0].sizeThatFits(.unspecified).width
        let room = width - filterIdeal - Self.gap
        let search = min(AetherVisual.searchFieldWidth, max(AetherVisual.searchFieldMinWidth, room))
        return (max(0, width - search - Self.gap), search)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let filterHeight = subviews[0].sizeThatFits(.unspecified).height
        let searchHeight = subviews[1].sizeThatFits(.unspecified).height
        let height = max(filterHeight, searchHeight)
        // Zero-width and unspecified probes get the row's height without
        // measuring the filter again.
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let split = widths(for: bounds.width, subviews: subviews)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: split.filter, height: nil)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.midY),
            anchor: .trailing,
            proposal: ProposedViewSize(width: split.search, height: nil)
        )
    }
}

/// Two-item footer layout (leading button, trailing badge/version): keeps both
/// on one line when they fit, or stacks vertically without `ViewThatFits` duplication.
struct AetherWrapPairLayout: Layout {
    var horizontalGap: CGFloat = AetherVisual.s2
    var verticalGap: CGFloat = AetherVisual.s1
    var trailingWhenStacked = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 2 else {
            return subviews.first?.sizeThatFits(proposal) ?? .zero
        }
        let first = subviews[0].sizeThatFits(.unspecified)
        let second = subviews[1].sizeThatFits(.unspecified)
        let inlineHeight = max(first.height, second.height)
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: inlineHeight)
        }
        if first.width + horizontalGap + second.width <= width {
            return CGSize(width: width, height: inlineHeight)
        }
        let widthProposal = ProposedViewSize(width: width, height: nil)
        let firstStacked = first.width > width ? subviews[0].sizeThatFits(widthProposal) : first
        let secondAvailable = trailingWhenStacked ? width : max(1, width - AetherVisual.sCompact)
        let secondStacked = second.width > secondAvailable
            ? subviews[1].sizeThatFits(ProposedViewSize(width: secondAvailable, height: nil))
            : second
        return CGSize(width: width, height: firstStacked.height + verticalGap + secondStacked.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else {
            subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
            return
        }
        let first = subviews[0].sizeThatFits(.unspecified)
        let second = subviews[1].sizeThatFits(.unspecified)
        if first.width + horizontalGap + second.width <= bounds.width {
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else {
            let widthProposal = ProposedViewSize(width: max(1, bounds.width), height: nil)
            let firstProposal: ProposedViewSize = first.width > bounds.width ? widthProposal : .unspecified
            let firstPlacedHeight = first.width > bounds.width ? subviews[0].sizeThatFits(widthProposal).height : first.height
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: firstProposal)
            if trailingWhenStacked {
                let secondProposal: ProposedViewSize = second.width > bounds.width ? widthProposal : .unspecified
                subviews[1].place(
                    at: CGPoint(x: bounds.maxX, y: bounds.minY + firstPlacedHeight + verticalGap),
                    anchor: .topTrailing,
                    proposal: secondProposal
                )
            } else {
                let secondProposal: ProposedViewSize = second.width > bounds.width ? widthProposal : .unspecified
                subviews[1].place(
                    at: CGPoint(x: bounds.minX, y: bounds.minY + firstPlacedHeight + verticalGap),
                    anchor: .topLeading,
                    proposal: secondProposal
                )
            }
        }
    }
}

/// Single-instantiation 4-child memory status strip (`[heading, coreWell, appWell, totalFooter]`):
/// avoids `ViewThatFits` instantiating duplicate `@ObservedObject` telemetry leaves.
struct AetherMemoryStripLayout: Layout {
    var forceStacked: Bool = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 4 else { return .zero }
        let heading = subviews[0].sizeThatFits(.unspecified)
        let core = subviews[1].sizeThatFits(.unspecified)
        let app = subviews[2].sizeThatFits(.unspecified)
        let total = subviews[3].sizeThatFits(.unspecified)
        let inlineHeight = max(heading.height, core.height, app.height, total.height)
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: inlineHeight)
        }
        let neededInline = heading.width + AetherVisual.s4 + core.width + AetherVisual.s4 + app.width + AetherVisual.s2 + total.width
        if !forceStacked && neededInline <= width {
            return CGSize(width: width, height: inlineHeight)
        }
        let row1Height = max(heading.height, total.height)
        if core.width + AetherVisual.s4 + app.width > width {
            return CGSize(
                width: width,
                height: row1Height + AetherVisual.s2 + core.height + AetherVisual.s2 + app.height
            )
        }
        let row2Height = max(core.height, app.height)
        return CGSize(width: width, height: row1Height + AetherVisual.s2 + row2Height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 4 else { return }
        let heading = subviews[0].sizeThatFits(.unspecified)
        let core = subviews[1].sizeThatFits(.unspecified)
        let app = subviews[2].sizeThatFits(.unspecified)
        let total = subviews[3].sizeThatFits(.unspecified)
        let neededInline = heading.width + AetherVisual.s4 + core.width + AetherVisual.s4 + app.width + AetherVisual.s2 + total.width
        if !forceStacked && neededInline <= bounds.width {
            var x = bounds.minX
            subviews[0].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            x += heading.width + AetherVisual.s4
            subviews[1].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            x += core.width + AetherVisual.s4
            subviews[2].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[3].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else if core.width + AetherVisual.s4 + app.width > bounds.width {
            let row1Height = max(heading.height, total.height)
            let row2Y = bounds.minY + row1Height + AetherVisual.s2
            let row3Y = row2Y + core.height + AetherVisual.s2
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + row1Height * 0.5), anchor: .leading, proposal: .unspecified)
            subviews[3].place(at: CGPoint(x: bounds.maxX, y: bounds.minY + row1Height * 0.5), anchor: .trailing, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.minX, y: row2Y + core.height * 0.5), anchor: .leading, proposal: .unspecified)
            subviews[2].place(at: CGPoint(x: bounds.minX, y: row3Y + app.height * 0.5), anchor: .leading, proposal: .unspecified)
        } else {
            let row1Height = max(heading.height, total.height)
            let row2Y = bounds.minY + row1Height + AetherVisual.s2
            let row2Height = max(core.height, app.height)
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + row1Height * 0.5), anchor: .leading, proposal: .unspecified)
            subviews[3].place(at: CGPoint(x: bounds.maxX, y: bounds.minY + row1Height * 0.5), anchor: .trailing, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.minX, y: row2Y + row2Height * 0.5), anchor: .leading, proposal: .unspecified)
            subviews[2].place(at: CGPoint(x: bounds.minX + core.width + AetherVisual.s4, y: row2Y + row2Height * 0.5), anchor: .leading, proposal: .unspecified)
        }
    }
}

/// Single-instantiation 3-child Rules filter row (`[actionFilter, distributionBar, searchField]`):
/// avoids `ViewThatFits` duplicating `AetherSegmentedPicker` and `RuleDistributionBar`.
struct AetherRulesFilterBarLayout: Layout {
    private static let minBarWidth: CGFloat = 80

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 3 else { return .zero }
        let filter = subviews[0].sizeThatFits(.unspecified)
        let bar = subviews[1].sizeThatFits(.unspecified)
        let search = subviews[2].sizeThatFits(ProposedViewSize(width: AetherVisual.searchFieldWidth, height: nil))
        let inlineHeight = max(filter.height, bar.height, search.height)
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: inlineHeight)
        }
        let inlineNeeded = filter.width + AetherVisual.s3 + Self.minBarWidth + AetherVisual.s3 + AetherVisual.searchFieldWidth
        if inlineNeeded <= width {
            return CGSize(width: width, height: inlineHeight)
        }
        let twoRowNeeded = filter.width + AetherVisual.s3 + AetherVisual.searchFieldMinWidth
        if twoRowNeeded <= width {
            let row1Height = max(filter.height, search.height)
            return CGSize(width: width, height: row1Height + AetherVisual.s2 + bar.height)
        }
        return CGSize(
            width: width,
            height: filter.height + AetherVisual.s2 + search.height + AetherVisual.s2 + bar.height
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 3 else { return }
        let filter = subviews[0].sizeThatFits(.unspecified)
        let bar = subviews[1].sizeThatFits(.unspecified)
        let search = subviews[2].sizeThatFits(ProposedViewSize(width: AetherVisual.searchFieldWidth, height: nil))
        let inlineNeeded = filter.width + AetherVisual.s3 + Self.minBarWidth + AetherVisual.s3 + AetherVisual.searchFieldWidth
        let twoRowNeeded = filter.width + AetherVisual.s3 + AetherVisual.searchFieldMinWidth
        if inlineNeeded <= bounds.width {
            let barWidth = max(Self.minBarWidth, bounds.width - filter.width - AetherVisual.searchFieldWidth - AetherVisual.s3 * 2)
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[1].place(
                at: CGPoint(x: bounds.minX + filter.width + AetherVisual.s3, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(width: barWidth, height: bar.height)
            )
            subviews[2].place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY),
                anchor: .trailing,
                proposal: ProposedViewSize(width: AetherVisual.searchFieldWidth, height: search.height)
            )
        } else if twoRowNeeded <= bounds.width {
            let row1Height = max(filter.height, search.height)
            let searchWidth = max(AetherVisual.searchFieldMinWidth, bounds.width - filter.width - AetherVisual.s3)
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + row1Height * 0.5),
                anchor: .leading,
                proposal: .unspecified
            )
            subviews[2].place(
                at: CGPoint(x: bounds.maxX, y: bounds.minY + row1Height * 0.5),
                anchor: .trailing,
                proposal: ProposedViewSize(width: min(AetherVisual.searchFieldWidth, searchWidth), height: search.height)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + row1Height + AetherVisual.s2),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: bar.height)
            )
        } else {
            let row2Y = bounds.minY + filter.height + AetherVisual.s2
            let row3Y = row2Y + search.height + AetherVisual.s2
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + filter.height * 0.5),
                anchor: .leading,
                proposal: ProposedViewSize(width: min(filter.width, bounds.width), height: filter.height)
            )
            subviews[2].place(
                at: CGPoint(x: bounds.minX, y: row2Y + search.height * 0.5),
                anchor: .leading,
                proposal: ProposedViewSize(width: bounds.width, height: search.height)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: row3Y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: bar.height)
            )
        }
    }
}

/// Optional trailing/inline strip that expands to its natural width when room
/// allows and collapses cleanly to zero when tight, without `ViewThatFits`.
struct AetherSessionOptionalSlotLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let ideal = child.sizeThatFits(.unspecified)
        guard let width = proposal.width else {
            return ideal
        }
        guard width.isFinite else {
            return ideal
        }
        guard width >= 1, width + 0.5 >= ideal.width else {
            return .zero
        }
        return ideal
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let ideal = child.sizeThatFits(.unspecified)
        if bounds.width >= 1 && bounds.width + 0.5 >= ideal.width {
            child.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        } else {
            child.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: 0, height: 0))
        }
    }
}

/// Two-child horizontal dock (`[scrollableContent, trailingAccessory]`): hugs the
/// scroll content when it fits, and caps it at the remaining width when wider so
/// the trailing control stays tucked beside the items instead of stranded across
/// the window.
struct AetherScrollableDockLayout: Layout {
    var spacing: CGFloat = AetherVisual.s2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 2 else {
            return subviews.first?.sizeThatFits(proposal) ?? .zero
        }
        let scrollIdeal = subviews[0].sizeThatFits(.unspecified)
        let trailingSize = subviews[1].sizeThatFits(.unspecified)
        let height = max(scrollIdeal.height, trailingSize.height)
        guard let width = proposal.width else {
            return CGSize(width: scrollIdeal.width + spacing + trailingSize.width, height: height)
        }
        guard width.isFinite, width >= 1 else {
            return CGSize(width: 0, height: height)
        }
        let availableScroll = max(0, width - trailingSize.width - spacing)
        let scrollWidth = min(scrollIdeal.width, availableScroll)
        return CGSize(width: scrollWidth + spacing + trailingSize.width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else {
            subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
            return
        }
        let trailingSize = subviews[1].sizeThatFits(.unspecified)
        let scrollWidth = max(0, bounds.width - trailingSize.width - spacing)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: scrollWidth, height: bounds.height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.midY),
            anchor: .trailing,
            proposal: ProposedViewSize(trailingSize)
        )
    }
}

extension AetherPageHeader where Accessory == EmptyView {
    init(_ section: AppSection) {
        self.init(section) { EmptyView() }
    }
}

private struct AetherPageContentModifier: ViewModifier {
    let width: AetherPageWidth
    var sharesGlassContainer = false

    func body(content: Content) -> some View {
        glassContainer(
            content
                .padding(.horizontal, AetherVisual.pageHorizontalPadding)
                .padding(.top, AetherVisual.pageTopPadding)
                .padding(.bottom, AetherVisual.pageBottomPadding)
                .frame(maxWidth: width.maxWidth, alignment: .leading)
                // Reading pages narrow only their trailing edge: every page
                // title starts on the same leading line, so switching pages
                // never shifts the header sideways.
                .frame(maxWidth: width.columnWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
        )
    }

    /// All of a page's glass renders in one container, as Apple recommends
    /// for several glass shapes: one pass instead of one per card. Zero
    /// spacing keeps neighbouring cards from merging into each other.
    @ViewBuilder
    private func glassContainer<V: View>(_ view: V) -> some View {
        if sharesGlassContainer, #available(macOS 26, *) {
            GlassEffectContainer(spacing: 0) { view }
        } else {
            view
        }
    }
}

extension View {
    /// Applies the shared page margins and width class to a page's scroll
    /// content. Use exactly once per primary page.
    func aetherPageContent(_ width: AetherPageWidth, sharesGlassContainer: Bool = false) -> some View {
        modifier(AetherPageContentModifier(width: width, sharesGlassContainer: sharesGlassContainer))
    }
}

extension View {
    /// Applies `.accessibilityIdentifier` only when a non-empty identifier is provided.
    @ViewBuilder
    func aetherAccessibilityIdentifier(_ identifier: String?) -> some View {
        if let identifier, !identifier.isEmpty {
            accessibilityIdentifier(identifier)
        } else {
            self
        }
    }
}

/// The one search field style used by every page: magnifier, pinch-out clear
/// button, and Escape to clear. Pages previously mixed a toolbar `.searchable`
/// (which was invisible because the window hides its toolbar) with plain text
/// fields.
struct AetherSearchField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var text: String
    let prompt: String
    var accessibilityIdentifier: String?
    @FocusState private var isFocused: Bool

    init(
        text: Binding<String>,
        prompt: String,
        accessibilityIdentifier: String? = nil
    ) {
        self._text = text
        self.prompt = prompt
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    var body: some View {
        searchRow
            .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isFocused)
            .animation(AetherVisual.animation(AetherVisual.liquidPinchSpring, reduceMotion: reduceMotion), value: text.isEmpty)
    }

    private var searchRow: some View {
        let shouldReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        let pinchTransition: AnyTransition = shouldReduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .scale(scale: 0.35, anchor: .leading)
                    .combined(with: .move(edge: .leading))
                    .combined(with: .opacity),
                removal: .scale(scale: 0.35, anchor: .leading)
                    .combined(with: .move(edge: .leading))
                    .combined(with: .opacity)
            )
        return HStack(spacing: AetherVisual.glassMinimumSpacing) {
            fieldCapsule
            if !text.isEmpty {
                clearButton
                    .transition(pinchTransition)
            }
        }
    }

    private var fieldCapsule: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.instrumentChipRadius, style: .continuous)
        return HStack(spacing: AetherVisual.sCompact) {
            Image(systemName: "magnifyingglass")
                .font(.caption.weight(.medium))
                .foregroundStyle(isFocused ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                .accessibilityHidden(true)
            PageEntryField(prompt, text: $text, bordered: false)
                .textFieldStyle(.plain)
                .focusEffectDisabled()
                .focused($isFocused)
                .onExitCommand { text = "" }
                // The prompt is only a placeholder; give the field its name.
                .accessibilityLabel(prompt)
                .aetherAccessibilityIdentifier(accessibilityIdentifier)
        }
        .padding(.horizontal, AetherVisual.s3)
        .frame(minHeight: AetherVisual.controlHeightCompact)
        .contentShape(shape)
        .background(
            isFocused ? AetherVisual.interactiveRowActiveFill : AetherVisual.instrumentChipTrack,
            in: shape
        )
        .overlay {
            shape
                .strokeBorder(
                    isFocused
                        ? AnyShapeStyle(AetherVisual.instrumentChipSelectedStroke)
                        : AnyShapeStyle(AetherVisual.subtleHairlineStroke),
                    lineWidth: isFocused ? 1.0 : 0.5
                )
        }
    }

    private var clearButton: some View {
        Button {
            text = ""
        } label: {
            Image(systemName: "xmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
                .frame(width: AetherVisual.controlHeightCompact, height: AetherVisual.controlHeightCompact)
                .contentShape(Circle())
        }
        .buttonStyle(AetherPinchClearButtonStyle())
        .help(AppLocalization.string("Clear"))
        .accessibilityLabel(AppLocalization.string("Clear"))
    }

    private struct AetherPinchClearButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            AetherPinchClearButtonLabel(configuration: configuration)
        }
    }

    private struct AetherPinchClearButtonLabel: View {
        @Environment(\.isEnabled) private var isEnabled
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            let isPressed = isEnabled && configuration.isPressed
            configuration.label
                .aetherControlGlass(in: Circle())
                .onHover { isHovered = $0 }
                .aetherLiquidSpring(isPressed: isPressed, isHovered: isHovered, tracksHover: true)
                .opacity(isEnabled ? (isPressed ? AetherVisual.glassPressedOpacity : 1) : AetherVisual.disabledControlOpacity)
        }
    }
}

/// Pure SwiftUI capsule slider with a `#3291FF` / `#0A84FF` filled track and a
/// white specular glass thumb that expands into a translucent optical lens
/// capsule while held or dragged. Zero Metal or Canvas allocation.
struct AetherLensSlider: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.aetherEffectiveWindowTransparency) private var effectiveTransparency
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var usesMonochromeTrack: Bool = true
    var accessibilityLabel: String? = nil
    var accessibilityIdentifier: String? = nil
    var onEditingChanged: ((Bool) -> Void)? = nil

    @State private var isDragging = false
    @State private var isHovered = false

    init(
        value: Binding<Double>,
        in range: ClosedRange<Double> = 0...1,
        step: Double? = nil,
        usesMonochromeTrack: Bool = true,
        accessibilityLabel: String? = nil,
        accessibilityIdentifier: String? = nil,
        onEditingChanged: ((Bool) -> Void)? = nil
    ) {
        self._value = value
        self.range = range
        self.step = step
        self.usesMonochromeTrack = usesMonochromeTrack
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityIdentifier = accessibilityIdentifier
        self.onEditingChanged = onEditingChanged
    }

    private var normalizedFraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return (clamped - range.lowerBound) / span
    }

    var body: some View {
        let shouldReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        let activeLens = isEnabled && isDragging && !shouldReduceMotion
        let thumbWidth = activeLens ? AetherVisual.sliderThumbLensWidth : AetherVisual.sliderThumbRestWidth
        let thumbHeight = activeLens ? AetherVisual.sliderThumbLensHeight : AetherVisual.sliderThumbRestHeight

        GeometryReader { proxy in
            let totalWidth = max(proxy.size.width, thumbWidth)
            let travelWidth = max(0, totalWidth - thumbWidth)
            let thumbOffset = CGFloat(normalizedFraction) * travelWidth
            let fillWidth = min(totalWidth, thumbOffset + thumbWidth * 0.5)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(usesMonochromeTrack ? AetherVisual.instrumentInkDim : AetherVisual.neutralFill)
                    .frame(height: AetherVisual.sliderTrackHeight)

                Capsule()
                    .fill(
                        usesMonochromeTrack
                            ? AnyShapeStyle(AetherVisual.monochromeSliderGradient)
                            : AnyShapeStyle(AetherVisual.activeThemeAccentColor(for: colorStudy, colorScheme: colorScheme))
                    )
                    .frame(width: max(AetherVisual.sliderTrackHeight, fillWidth), height: AetherVisual.sliderTrackHeight)

                thumbView(width: thumbWidth, height: thumbHeight, activeLens: activeLens)
                    .offset(x: thumbOffset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        if !isDragging {
                            isDragging = true
                            onEditingChanged?(true)
                        }
                        updateValue(for: gesture.location.x, totalWidth: totalWidth, thumbWidth: thumbWidth)
                    }
                    .onEnded { _ in
                        guard isDragging else { return }
                        isDragging = false
                        onEditingChanged?(false)
                    }
            )
        }
        .frame(height: AetherVisual.controlHeightCompact)
        .onHover { isHovered = $0 }
        .opacity(isEnabled ? 1 : AetherVisual.disabledControlOpacity)
        .animation(AetherVisual.animation(AetherVisual.liquidPinchSpring, reduceMotion: reduceMotion), value: isDragging)
        .accessibilityRepresentation {
            Slider(value: $value, in: range) {
                Text(verbatim: accessibilityLabel ?? "")
            }
            .disabled(!isEnabled)
            .aetherAccessibilityIdentifier(accessibilityIdentifier)
        }
    }

    @ViewBuilder
    private func thumbView(width: CGFloat, height: CGFloat, activeLens: Bool) -> some View {
        let shape = Capsule()
        let usesOpticalLens = activeLens && !reduceTransparency && effectiveTransparency > 0.001
        Group {
            if usesOpticalLens {
                shape
                    .fill(Color.clear)
                    .aetherGlass(
                        in: shape,
                        tint: AetherVisual.sliderLensTint,
                        interactive: true,
                        transparency: effectiveTransparency
                    )
                    .overlay {
                        shape.stroke(AetherVisual.glassSpecularStroke, lineWidth: AetherVisual.glassFallbackHairlineWidth)
                    }
            } else {
                shape
                    .fill(AetherVisual.sliderThumbRestFill)
                    .aetherControlGlass(in: shape, tint: AetherVisual.sliderLensTint)
                    .overlay {
                        shape.stroke(AetherVisual.switchKnobEdge, lineWidth: AetherVisual.glassFallbackHairlineWidth)
                    }
            }
        }
        .frame(width: width, height: height)
        .aetherLiquidSpring(isPressed: false, isHovered: isHovered && !isDragging)
    }

    private func updateValue(for locationX: CGFloat, totalWidth: CGFloat, thumbWidth: CGFloat) {
        let travelWidth = max(1, totalWidth - thumbWidth)
        let rawFraction = (locationX - thumbWidth * 0.5) / travelWidth
        let clampedFraction = min(max(Double(rawFraction), 0), 1)
        let rawValue = range.lowerBound + clampedFraction * (range.upperBound - range.lowerBound)
        value = clampedAndStepped(rawValue)
    }

    private func clampedAndStepped(_ candidate: Double) -> Double {
        let clamped = min(max(candidate, range.lowerBound), range.upperBound)
        guard let step, step > 0 else { return clamped }
        let steps = ((clamped - range.lowerBound) / step).rounded()
        return min(max(range.lowerBound + steps * step, range.lowerBound), range.upperBound)
    }
}

/// Keeps asynchronous actions visually stable while work is in progress.
/// The action title remains visible, so the control neither collapses to a
/// spinner nor makes people guess which operation is running.
struct AetherProgressButtonLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: Text
    var systemImage: String?
    let isWorking: Bool

    /// Takes an already-localized title. A `LocalizedStringKey` overload
    /// used to sit beside this one, but Swift resolves a bare literal to the
    /// `String` overload, so literal titles silently stayed in English.
    init(
        _ titleString: String,
        systemImage: String? = nil,
        isWorking: Bool
    ) {
        self.title = Text(titleString)
        self.systemImage = systemImage
        self.isWorking = isWorking
    }

    var body: some View {
        let shouldReduceMotion = reduceMotion || AetherVisual.isReduceMotionForced
        HStack(spacing: AetherVisual.s2) {
            if isWorking {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            } else if let systemImage {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
                    .transition(shouldReduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            }
            title
        }
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isWorking)
        .accessibilityElement(children: .combine)
    }
}

/// Right-aligned monochrome tabular count for sidebar rows and section headers (v4.0 Fanito style).
struct AetherCountBadge: View {
    let count: Int

    var body: some View {
        Text(verbatim: "\(count)")
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)
            .padding(.horizontal, AetherVisual.sMicro)
            .aetherNumericValue(count)
    }
}

/// The quiet heading above a group of cards, as in System Settings: the
/// title in secondary semibold, an optional count and optional trailing
/// actions, inset like every other page heading and the Settings forms.
struct AetherSectionHeader<Accessory: View>: View {
    let title: String
    var count: Int?
    /// A quieter clause beside the title ("Checked before every other rule").
    var note: String?
    var help: HelpTopic?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s2) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
            if let count {
                AetherCountBadge(count: count)
            }
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
            }
            if let help {
                AetherHelpButton(topic: help)
            }
            Spacer(minLength: AetherVisual.s2)
            accessory()
        }
        .padding(.horizontal, AetherVisual.sectionHeaderInset)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }
}

extension AetherSectionHeader where Accessory == EmptyView {
    init(title: String, count: Int? = nil, note: String? = nil, help: HelpTopic? = nil) {
        self.init(title: title, count: count, note: note, help: help) { EmptyView() }
    }
}

/// The one header every sheet uses: a tinted symbol tile, the title, and a
/// single sentence saying what the sheet is for. Sheets used to size their
/// tiles, titles and subtitles independently, so opening two in a row read
/// like two different apps.
struct AetherSheetHeader<Accessory: View>: View {
    let symbol: String
    let title: String
    var subtitle: String?
    /// The colour of what the sheet is about: the same colour its page,
    /// profile kind or Settings pane uses for its tile.
    var tint: Color = AetherVisual.dynamicThemeAccent
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .center, spacing: AetherVisual.s4) {
            // The same colour tile as the sidebar and rows, larger.
            AetherIconTile(symbol: symbol, color: tint, size: AetherVisual.sheetIconSize)
            VStack(alignment: .leading, spacing: AetherVisual.s1) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: AetherVisual.s2)
            accessory()
        }
    }
}

extension AetherSheetHeader where Accessory == EmptyView {
    init(symbol: String, title: String, subtitle: String? = nil, tint: Color = AetherVisual.dynamicThemeAccent) {
        self.init(symbol: symbol, title: title, subtitle: subtitle, tint: tint) { EmptyView() }
    }
}

private struct AetherHoverHighlightModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isHovered: Bool
    let cornerRadius: CGFloat
    let hoverColor: Color

    func body(content: Content) -> some View {
        content
            .background(
                isHovered ? hoverColor : Color.clear,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isHovered)
    }
}

extension View {
    /// Every Settings pane and form sheet: sections as cards, the same as
    /// the main window's pages, with an optional large page title.
    func aetherSettingsForm(title: String? = nil, isSheet: Bool = false) -> some View {
        formStyle(AetherGlassFormStyle(title: title, isSheet: isSheet))
    }

    func aetherPanel() -> some View {
        modifier(AetherPanelModifier())
    }

    /// An inline message tinted by its meaning (green done, orange warning,
    /// red failed), drawn the same way wherever one appears.
    func aetherCallout(tint: Color) -> some View {
        background(
            AetherVisual.tintWash(tint),
            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                .strokeBorder(tint.opacity(0.2), lineWidth: 0.5)
        }
    }

    /// The width every small single-purpose sheet takes, backed by the unified matte stage canvas
    /// and live Color Study / Window Transparency root observation.
    func aetherSheetFrame() -> some View {
        frame(
            minWidth: AetherVisual.sheetMinWidth,
            idealWidth: AetherVisual.sheetIdealWidth,
            maxWidth: AetherVisual.sheetMaxWidth
        )
        .aetherStageBackground()
        .aetherWindowTransparencyRoot()
    }

    /// The size range every large sheet takes, backed by the unified matte stage canvas
    /// and live Color Study / Window Transparency root observation.
    func aetherLargeSheetFrame(minWidth: CGFloat = AetherVisual.largeSheetMinWidth) -> some View {
        frame(
            minWidth: minWidth,
            idealWidth: max(minWidth, AetherVisual.largeSheetIdealWidth),
            maxWidth: AetherVisual.largeSheetMaxWidth,
            minHeight: AetherVisual.largeSheetMinHeight,
            idealHeight: AetherVisual.largeSheetIdealHeight,
            maxHeight: AetherVisual.largeSheetMaxHeight
        )
        .aetherStageBackground()
        .aetherWindowTransparencyRoot()
    }

    /// Shared Color Study-tinted surface & live environment root for `.popover(...)` views.
    func aetherPopoverSurface() -> some View {
        background(AetherVisual.dynamicPopoverCardFill)
            .aetherWindowTransparencyRoot()
    }

    func aetherHoverHighlight(
        _ isHovered: Bool,
        cornerRadius: CGFloat = AetherVisual.controlRadius,
        hoverColor: Color = AetherVisual.hoverFill
    ) -> some View {
        aetherHoverHighlight(isHovered: isHovered, cornerRadius: cornerRadius, hoverColor: hoverColor)
    }

    func aetherHoverHighlight(
        isHovered: Bool,
        cornerRadius: CGFloat = AetherVisual.controlRadius,
        hoverColor: Color = AetherVisual.hoverFill
    ) -> some View {
        modifier(AetherHoverHighlightModifier(isHovered: isHovered, cornerRadius: cornerRadius, hoverColor: hoverColor))
    }
}

/// Protocol label for a node (SS, VMess, VLESS, Trojan, Hysteria2, ...).
struct AetherProtocolBadge: View {
    let type: String
    var transport: String? = nil
    var canonicalKind: String? = nil

    var body: some View {
        Text(displayLabel)
            .font(.caption2.weight(.semibold).monospaced())
            .lineLimit(1)
            .foregroundStyle(
                badgeColor == .secondary
                    ? AnyShapeStyle(AetherVisual.secondaryText)
                    : AnyShapeStyle(AetherReadableTint(color: badgeColor))
            )
            .padding(.horizontal, AetherVisual.s1)
            .padding(.vertical, AetherVisual.sMicro)
            .background(AetherVisual.tintFill(badgeColor), in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
            .fixedSize()
    }

    private var resolvedKind: String {
        (canonicalKind ?? type).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    private var displayLabel: String {
        guard let transport,
              !transport.isEmpty,
              transport.lowercased() != "tcp",
              !["DIRECT", "REJECT", "REJECT-DROP"].contains(resolvedKind)
        else {
            return displayType
        }
        return "\(displayType) · \(transport.uppercased())"
    }

    private var displayType: String {
        let trimmed = type.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if trimmed.isEmpty { return "PROXY" }
        if trimmed == "HYSTERIA2" { return "HY2" }
        if trimmed == "HYSTERIA" { return "HY1" }
        if trimmed == "SHADOWSOCKS" { return "SS" }
        if trimmed == "SHADOWSOCKSR" { return "SSR" }
        return trimmed
    }

    /// A protocol is not a state, so protocols share one neutral badge and
    /// leave colour to latency and connection state. DIRECT and REJECT are
    /// routing outcomes and keep the same colours the rule targets use.
    private var badgeColor: Color {
        switch resolvedKind {
        case "DIRECT": return .green
        case "REJECT", "REJECT-DROP": return .red
        default: return .secondary
        }
    }
}

/// Connection state dot: steady when connected, a rotating ring while
/// connecting.
public struct AetherStatusBeacon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var controlActiveState
    let isConnected: Bool
    let isConnecting: Bool
    let isFailed: Bool
    var size: CGFloat = 10
    var isVisible: Bool = true

    public init(
        isConnected: Bool,
        isConnecting: Bool = false,
        isFailed: Bool = false,
        size: CGFloat = 10,
        isVisible: Bool = true
    ) {
        self.isConnected = isConnected
        self.isConnecting = isConnecting
        self.isFailed = isFailed
        self.size = size
        self.isVisible = isVisible
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || AetherVisual.isReduceMotionForced
        let isContextPaused = controlActiveState == .inactive || !isVisible
        let shouldPause = effectiveReduceMotion || isContextPaused
        ZStack {
            if isConnected {
                Circle()
                    .fill(Color.green.opacity(0.22))
                    .frame(width: size * 1.8, height: size * 1.8)
                    .transition(effectiveReduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
            } else if isConnecting {
                // A partial arc, so the rotation is actually visible; a full
                // circle turning in place looks identical to a still one.
                TimelineView(
                    .animation(
                        minimumInterval: 1.0 / 30.0,
                        paused: effectiveReduceMotion || isContextPaused
                    )
                ) { context in
                    Circle()
                        .trim(from: 0, to: 0.3)
                        .stroke(Color.orange, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .frame(width: size * 1.8, height: size * 1.8)
                        .rotationEffect(.degrees(shouldPause ? -90 : angle(at: context.date)))
                }
                .transition(.opacity)
            }

            Circle()
                .fill(statusColor)
                .frame(width: size, height: size)
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: isConnected)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isConnecting)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isFailed)
    }

    private func angle(at date: Date) -> Double {
        guard !reduceMotion && !AetherVisual.isReduceMotionForced else { return -90 }
        return date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360
    }

    private var statusColor: Color {
        if isConnected { return .green }
        if isConnecting { return .orange }
        // Red like the menu bar panel and the overview lens, so a failure
        // never reads as a plain "not connected".
        if isFailed { return .red }
        return .secondary.opacity(0.6)
    }
}

/// Pure SwiftUI mini indeterminate spinner with explicit integer frame bounds.
/// Replaces mini-sized AppKit `NSProgressIndicator` views, which report a
/// fractional fitting size (~10.496491pt) on macOS 27 that triggers
/// `AppKitPlatformViewHost` `min <= max` layout faults and continuous CPU churn.
/// Automatically pauses when Reduce Motion is enabled or the window is inactive/hidden
/// (unless `pausesWhenInactive` is `false` for non-activating menu/detached panels).
public struct AetherMiniSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var controlActiveState
    private let size: CGFloat
    private let lineWidth: CGFloat
    private let tint: Color?
    private let pausesWhenInactive: Bool

    public init(
        size: CGFloat = 12,
        lineWidth: CGFloat = 1.5,
        tint: Color? = nil,
        pausesWhenInactive: Bool = true
    ) {
        self.size = size.rounded()
        self.lineWidth = lineWidth
        self.tint = tint
        self.pausesWhenInactive = pausesWhenInactive
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || AetherVisual.isReduceMotionForced
        let isPaused = effectiveReduceMotion || (pausesWhenInactive && controlActiveState == .inactive)
        TimelineView(
            .animation(
                minimumInterval: 1.0 / 30.0,
                paused: effectiveReduceMotion || (pausesWhenInactive && controlActiveState == .inactive)
            )
        ) { context in
            ZStack {
                Circle()
                    .inset(by: lineWidth / 2)
                    .stroke(
                        tint?.opacity(0.22) ?? Color.secondary.opacity(0.22),
                        lineWidth: lineWidth
                    )
                Circle()
                    .inset(by: lineWidth / 2)
                    .trim(from: 0, to: 0.72)
                    .stroke(
                        tint ?? Color.secondary,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(isPaused ? -90 : angle(at: context.date)))
            }
        }
        .frame(width: size, height: size)
        .fixedSize()
        .accessibilityHidden(true)
    }

    private func angle(at date: Date) -> Double {
        date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9 * 360.0
    }
}

/// Region lookup for node names. The matching rules live in
/// `NodeRegion` so they can be unit tested; an unrecognized name yields `nil`
/// rather than a placeholder region.
enum AetherRegionFlag {
    private static let renderabilityLock = NSLock()
    nonisolated(unsafe) private static var renderabilityCache: [String: Bool] = [:]

    static func region(for name: String) -> NodeRegion? {
        NodeRegion.resolve(from: name)
    }

    static func region(forCountryCode code: String) -> NodeRegion? {
        NodeRegion.fromCountryCode(code)
    }

    static func displayableFlag(for region: NodeRegion) -> String? {
        displayableFlag(code: region.code, flag: region.flag)
    }

    static func displayableFlag(code _: String, flag: String) -> String? {
        guard !flag.isEmpty else { return nil }
        if let cached = renderabilityLock.withLock({ renderabilityCache[flag] }) {
            return cached ? flag : nil
        }
        let renderable = isSystemFlagRenderable(flag)
        renderabilityLock.withLock {
            renderabilityCache[flag] = renderable
        }
        return renderable ? flag : nil
    }

    static func filterChipTitle(for region: NodeRegion) -> String {
        filterChipTitle(code: region.code, flag: region.flag)
    }

    static func filterChipTitle(code: String, flag: String) -> String {
        guard let displayable = displayableFlag(code: code, flag: flag) else {
            return code
        }
        return "\(displayable) \(code)"
    }

    static func nameAlreadyDisplaysFlag(_ name: String, flag: String) -> Bool {
        guard !flag.isEmpty else { return false }
        return name.trimmingCharacters(in: .whitespaces).hasPrefix(flag)
    }

    /// Verifies that AppleColorEmoji renders `flag` as a single full-color ligature
    /// glyph rather than a monochrome missing-region tofu box or split indicator letters.
    private static func isSystemFlagRenderable(_ flag: String) -> Bool {
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, 14, nil)
        guard let attr = CFAttributedStringCreate(
            nil,
            flag as CFString,
            [kCTFontAttributeName: font] as CFDictionary
        ) else {
            return false
        }
        let line = CTLineCreateWithAttributedString(attr)
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { return false }
        let totalGlyphs = runs.reduce(0) { $0 + CTRunGetGlyphCount($1) }
        guard totalGlyphs == 1 else { return false }

        let size = 16
        var buffer = [UInt8](repeating: 0, count: size * size * 4)
        guard let ctx = CGContext(
            data: &buffer,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return false
        }
        ctx.textPosition = CGPoint(x: 1, y: 2)
        CTLineDraw(line, ctx)

        var maxChroma = 0
        var uniqueColors = Set<UInt32>()
        for offset in stride(from: 0, to: buffer.count, by: 4) where buffer[offset + 3] > 20 {
            let red = Int(buffer[offset])
            let green = Int(buffer[offset + 1])
            let blue = Int(buffer[offset + 2])
            let chroma = max(abs(red - green), max(abs(green - blue), abs(red - blue)))
            if chroma > maxChroma {
                maxChroma = chroma
            }
            let packed = (UInt32(red) << 16) | (UInt32(green) << 8) | UInt32(blue)
            uniqueColors.insert(packed)
        }
        return maxChroma > 24 && uniqueColors.count > 8
    }
}

/// The region a node's name or country code states, rendered as a crisp native
/// flag emoji when the system font draws a full-color glyph, or falling back
/// cleanly to the rounded ISO code pill (never a tofu box).
struct AetherRegionCode: View {
    let name: String
    let explicitRegion: NodeRegion?
    var reservesSlot: Bool = true
    var showsCodeWithFlag: Bool = false

    init(name: String, reservesSlot: Bool = true, showsCodeWithFlag: Bool = false) {
        self.name = name
        self.explicitRegion = nil
        self.reservesSlot = reservesSlot
        self.showsCodeWithFlag = showsCodeWithFlag
    }

    init(countryCode: String, showsCodeWithFlag: Bool = true, reservesSlot: Bool = false) {
        self.name = countryCode
        self.explicitRegion = AetherRegionFlag.region(forCountryCode: countryCode)
        self.reservesSlot = reservesSlot
        self.showsCodeWithFlag = showsCodeWithFlag
    }

    var body: some View {
        let resolved = explicitRegion ?? AetherRegionFlag.region(for: name)
        Group {
            if let region = resolved {
                if let flag = AetherRegionFlag.displayableFlag(for: region) {
                    if !showsCodeWithFlag,
                       explicitRegion == nil,
                       AetherRegionFlag.nameAlreadyDisplaysFlag(name, flag: flag) {
                        EmptyView()
                    } else if showsCodeWithFlag {
                        HStack(spacing: AetherVisual.s1) {
                            Text(verbatim: flag)
                                .font(.body)
                            Text(verbatim: region.code)
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(AetherVisual.secondaryText)
                        }
                        .padding(.horizontal, AetherVisual.sCompact)
                        .frame(height: 18)
                        .background(AetherVisual.neutralFill, in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
                    } else {
                        Text(verbatim: flag)
                            .font(.title3)
                            .frame(width: reservesSlot ? 26 : 20, height: 18, alignment: .center)
                    }
                } else {
                    Text(verbatim: region.code)
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(AetherVisual.secondaryText)
                        .frame(width: 26, height: 18)
                        .background(AetherVisual.neutralFill, in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
                }
            } else if reservesSlot {
                Color.clear.frame(width: 26, height: 18)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Strict Liquid Glass control height tiers (26pt inline / 32pt compact / 40pt regular / 48pt prominent).
enum AetherControlTier: Sendable {
    case inline
    case compact
    case regular
    case prominent

    var height: CGFloat {
        switch self {
        case .inline: AetherVisual.controlHeightInline
        case .compact: AetherVisual.controlHeightCompact
        case .regular: AetherVisual.controlHeightRegular
        case .prominent: AetherVisual.controlHeightProminent
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .inline: AetherVisual.s3
        case .compact: AetherVisual.s3 + AetherVisual.sMicro
        case .regular: AetherVisual.s4
        case .prominent: AetherVisual.s5
        }
    }
}

/// A capsule of system glass with full-contrast text. The menu bar panel
/// never activates the app, and AppKit draws its own buttons there as if
/// disabled; this keeps them reading as live controls.
struct AetherGlassCapsuleButtonStyle: ButtonStyle {
    var tier: AetherControlTier = .compact
    var surfaceFill: Color? = nil
    var surfaceStyle: AetherDynamicSurfaceStyle? = nil

    func makeBody(configuration: Configuration) -> some View {
        AetherGlassCapsuleLabel(configuration: configuration, tier: tier, surfaceFill: surfaceFill, surfaceStyle: surfaceStyle)
    }
}

private struct AetherGlassCapsuleLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize
    let configuration: ButtonStyleConfiguration
    let tier: AetherControlTier
    let surfaceFill: Color?
    let surfaceStyle: AetherDynamicSurfaceStyle?
    @State private var isHovered = false

    private var effectiveTier: AetherControlTier {
        (tier == .inline && controlSize == .large) ? .compact : tier
    }

    var body: some View {
        let resolvedTier = effectiveTier
        let isPressed = isEnabled && configuration.isPressed
        let foreground: AnyShapeStyle = configuration.role == .destructive
            ? AnyShapeStyle(AetherReadableTint(color: .red))
            : AnyShapeStyle(.primary)
        configuration.label
            .font(labelFont(for: resolvedTier))
            .foregroundStyle(foreground)
            .padding(.horizontal, resolvedTier.horizontalPadding)
            .frame(minHeight: resolvedTier.height)
            .contentShape(Capsule())
            .aetherControlGlass(in: Capsule(), surfaceFill: surfaceFill, surfaceStyle: surfaceStyle)
            .onHover { isHovered = $0 }
            .aetherLiquidSpring(isPressed: isPressed, isHovered: isHovered, tracksHover: true)
            .opacity(isEnabled ? (isPressed ? AetherVisual.glassPressedOpacity : 1) : AetherVisual.disabledControlOpacity)
    }

    private func labelFont(for resolvedTier: AetherControlTier) -> Font {
        switch resolvedTier {
        case .inline: .subheadline.weight(.medium)
        case .compact, .regular: .callout.weight(.medium)
        case .prominent: .body.weight(.medium)
        }
    }
}

extension ButtonStyle where Self == AetherGlassCapsuleButtonStyle {
    static var aetherGlassCapsule: AetherGlassCapsuleButtonStyle { AetherGlassCapsuleButtonStyle() }
    static func aetherGlassCapsule(tier: AetherControlTier) -> AetherGlassCapsuleButtonStyle {
        AetherGlassCapsuleButtonStyle(tier: tier)
    }
    static func aetherGlassCapsule(tier: AetherControlTier = .compact, surfaceFill: Color?) -> AetherGlassCapsuleButtonStyle {
        AetherGlassCapsuleButtonStyle(tier: tier, surfaceFill: surfaceFill)
    }
    static func aetherGlassCapsule(tier: AetherControlTier = .compact, surfaceStyle: AetherDynamicSurfaceStyle) -> AetherGlassCapsuleButtonStyle {
        AetherGlassCapsuleButtonStyle(tier: tier, surfaceStyle: surfaceStyle)
    }
}

/// Translucent `#3291FF` / `#0A84FF` Liquid Glass primary CTA button supporting
/// 26 / 32 / 40 / 48pt height tiers and decoupled X/Y liquid spring physics.
struct AetherGlassProminentButtonStyle: ButtonStyle {
    var tier: AetherControlTier = .regular
    var tint: Color = AetherVisual.liquidAccentBlue

    func makeBody(configuration: Configuration) -> some View {
        AetherGlassProminentLabel(configuration: configuration, tier: tier, tint: tint)
    }
}

private struct AetherGlassProminentLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    let configuration: ButtonStyleConfiguration
    let tier: AetherControlTier
    let tint: Color
    @State private var isHovered = false

    private var effectiveTier: AetherControlTier {
        (tier == .inline && controlSize == .large) ? .compact : tier
    }

    var body: some View {
        let resolvedTier = effectiveTier
        let isPressed = isEnabled && configuration.isPressed
        let resolvedTint: Color = if configuration.role == .destructive && tint == AetherVisual.liquidAccentBlue {
            Color.red
        } else if tint == AetherVisual.liquidAccentBlue {
            AetherVisual.activeThemeAccentColor(for: colorStudy, colorScheme: colorScheme)
        } else {
            tint
        }
        configuration.label
            .font(labelFont(for: resolvedTier))
            .foregroundStyle(.white)
            .padding(.horizontal, resolvedTier.horizontalPadding)
            .frame(minHeight: resolvedTier.height)
            .contentShape(Capsule())
            .modifier(AetherProminentGlassSurfaceModifier(tint: resolvedTint))
            .onHover { isHovered = $0 }
            .aetherLiquidSpring(isPressed: isPressed, isHovered: isHovered, tracksHover: true)
            .opacity(isEnabled ? (isPressed ? AetherVisual.prominentGlassPressedOpacity : 1) : AetherVisual.disabledControlOpacity)
    }

    private func labelFont(for resolvedTier: AetherControlTier) -> Font {
        switch resolvedTier {
        case .inline: .subheadline.weight(.semibold)
        case .compact, .regular: .callout.weight(.semibold)
        case .prominent: .body.weight(.semibold)
        }
    }
}

private struct AetherProminentGlassSurfaceModifier: ViewModifier {
    let tint: Color

    func body(content: Content) -> some View {
        content
            .background {
                Capsule()
                    .fill(AetherVisual.prominentAmbientHalo(for: tint))
                    .padding(.horizontal, -AetherVisual.s1)
                    .padding(.top, AetherVisual.sMicro)
                    .padding(.bottom, -AetherVisual.sMicro)
                    .allowsHitTesting(false)
            }
            .aetherControlGlass(in: Capsule(), tint: tint, prominent: true)
    }
}

extension ButtonStyle where Self == AetherGlassProminentButtonStyle {
    static var aetherGlassProminent: AetherGlassProminentButtonStyle { AetherGlassProminentButtonStyle() }
    static func aetherGlassProminent(
        tier: AetherControlTier = .regular,
        tint: Color = AetherVisual.liquidAccentBlue
    ) -> AetherGlassProminentButtonStyle {
        AetherGlassProminentButtonStyle(tier: tier, tint: tint)
    }
}

/// Download and upload over the last 30 seconds.
public struct AetherTrafficMiniGraph: View {
    let downloadSamples: [Double]
    let uploadSamples: [Double]
    let samplePositions: [Double]
    private let directSampleCount: Int
    private let directWindowEnd: Date?
    private let directWindowDuration: TimeInterval
    private let directSampleAt: ((Int) -> (date: Date, download: Double, upload: Double))?
    var height: CGFloat = 46

    public init(downloadSamples: [Double], uploadSamples: [Double], samplePositions: [Double] = [], height: CGFloat = 46) {
        self.downloadSamples = downloadSamples
        self.uploadSamples = uploadSamples
        self.samplePositions = samplePositions
        self.directSampleCount = 0
        self.directWindowEnd = nil
        self.directWindowDuration = 30
        self.directSampleAt = nil
        self.height = height
    }

    init(
        sampleCount: Int,
        windowEnd: Date,
        windowDuration: TimeInterval = 30,
        height: CGFloat = 46,
        sampleAt: @escaping (Int) -> (date: Date, download: Double, upload: Double)
    ) {
        self.downloadSamples = []
        self.uploadSamples = []
        self.samplePositions = []
        self.directSampleCount = sampleCount
        self.directWindowEnd = windowEnd
        self.directWindowDuration = windowDuration
        self.directSampleAt = sampleAt
        self.height = height
    }

    public var body: some View {
        Canvas { context, size in
            let width = size.width
            let actualHeight = size.height
            guard width > 0, actualHeight > 0 else { return }

            let hairlineColor = Color(nsColor: .separatorColor)
            let dashedStyle = StrokeStyle(lineWidth: 0.5, dash: [3, 3])
            for y in [CGFloat(2), actualHeight * 0.5] {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: width, y: y))
                context.stroke(line, with: .color(hairlineColor.opacity(0.65)), style: dashedStyle)
            }
            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: actualHeight - 0.5))
            baseline.addLine(to: CGPoint(x: width, y: actualHeight - 0.5))
            context.stroke(baseline, with: .color(hairlineColor.opacity(0.8)), lineWidth: 0.5)

            if let directSampleAt, let directWindowEnd {
                drawDirectSamples(
                    count: directSampleCount,
                    windowEnd: directWindowEnd,
                    windowDuration: directWindowDuration,
                    sampleAt: directSampleAt,
                    in: &context,
                    width: width,
                    height: actualHeight
                )
                return
            }

            let maxDownload = downloadSamples.max() ?? 0
            let maxUpload = uploadSamples.max() ?? 0
            let maxVal = max(maxDownload, maxUpload, 1024)

            if downloadSamples.count > 1 {
                let downloadPoints = smoothPoints(
                    samples: downloadSamples,
                    width: width,
                    height: actualHeight,
                    maxVal: maxVal
                )
                drawSeries(points: downloadPoints, color: AetherVisual.trafficDownloadColor, fillTopOpacity: 0.10, in: &context, height: actualHeight)
            }

            if uploadSamples.count > 1 {
                let uploadPoints = smoothPoints(
                    samples: uploadSamples,
                    width: width,
                    height: actualHeight,
                    maxVal: maxVal
                )
                drawSeries(points: uploadPoints, color: AetherVisual.trafficUploadColor, fillTopOpacity: 0.0, in: &context, height: actualHeight)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private func drawSeries(
        points: [CGPoint],
        color: Color,
        fillTopOpacity: Double,
        in context: inout GraphicsContext,
        height: CGFloat
    ) {
        guard points.count > 1 else { return }
        let areaPath = smoothWaveformPath(points: points, height: height)
        context.fill(
            areaPath,
            with: .linearGradient(
                Gradient(colors: [color.opacity(fillTopOpacity), color.opacity(0.01)]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: height)
            )
        )
        let strokePath = smoothWaveformLine(points: points)
        context.stroke(
            strokePath,
            with: .color(color),
            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
        )
    }

    private func drawDirectSamples(
        count: Int,
        windowEnd: Date,
        windowDuration: TimeInterval,
        sampleAt: (Int) -> (date: Date, download: Double, upload: Double),
        in context: inout GraphicsContext,
        width: CGFloat,
        height: CGFloat
    ) {
        guard count > 1, windowDuration > 0 else { return }
        var visibleCount = 0
        var maxVal: Double = 1024
        for index in 0..<count {
            let sample = sampleAt(index)
            let age = windowEnd.timeIntervalSince(sample.date)
            guard age >= 0, age <= windowDuration else { continue }
            visibleCount += 1
            if sample.download > maxVal { maxVal = sample.download }
            if sample.upload > maxVal { maxVal = sample.upload }
        }
        guard visibleCount > 1 else { return }

        var downloadPoints: [CGPoint] = []
        var uploadPoints: [CGPoint] = []
        downloadPoints.reserveCapacity(visibleCount + 2)
        uploadPoints.reserveCapacity(visibleCount + 2)

        let usableHeight = height - 6
        var needsSort = false
        var lastX: CGFloat = -1

        for index in 0..<count {
            let sample = sampleAt(index)
            let age = windowEnd.timeIntervalSince(sample.date)
            guard age >= 0, age <= windowDuration else { continue }
            let pos = max(0, min(1, 1 - age / windowDuration))
            let x = max(0, min(width, CGFloat(pos) * width))
            if x < lastX { needsSort = true }
            lastX = x
            let dlY = height - CGFloat(min(sample.download / maxVal, 1.0)) * usableHeight - 3
            let ulY = height - CGFloat(min(sample.upload / maxVal, 1.0)) * usableHeight - 3
            downloadPoints.append(CGPoint(x: x, y: dlY))
            uploadPoints.append(CGPoint(x: x, y: ulY))
        }

        let normalizedDownload = finalizeWaveformPoints(&downloadPoints, width: width, needsSort: needsSort)
        let normalizedUpload = finalizeWaveformPoints(&uploadPoints, width: width, needsSort: needsSort)
        drawSeries(points: normalizedDownload, color: AetherVisual.trafficDownloadColor, fillTopOpacity: 0.10, in: &context, height: height)
        drawSeries(points: normalizedUpload, color: AetherVisual.trafficUploadColor, fillTopOpacity: 0.0, in: &context, height: height)
    }

    private func finalizeWaveformPoints(_ rawPoints: inout [CGPoint], width: CGFloat, needsSort: Bool) -> [CGPoint] {
        guard !rawPoints.isEmpty else { return [] }
        if needsSort {
            rawPoints.sort { $0.x < $1.x }
        }
        var result: [CGPoint] = []
        result.reserveCapacity(rawPoints.count + 2)
        for p in rawPoints {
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
        if let last = result.last, last.x < width {
            result.append(CGPoint(x: width, y: last.y))
        }
        return result
    }

    fileprivate func smoothPoints(samples: [Double], width: CGFloat, height: CGFloat, maxVal: Double) -> [CGPoint] {
        guard !samples.isEmpty else { return [] }
        let count = samples.count

        var rawPoints: [CGPoint] = []
        rawPoints.reserveCapacity(count)
        let hasPositions = samplePositions.count == count
        let step = count > 1 ? width / CGFloat(count - 1) : width
        var needsSort = false
        var lastX: CGFloat = -1

        for (i, val) in samples.enumerated() {
            let normalizedY = height - CGFloat(min(val / maxVal, 1.0)) * (height - 6) - 3
            let rawX = hasPositions ? CGFloat(samplePositions[i]) * width : CGFloat(i) * step
            let x = max(0, min(width, rawX))
            if x < lastX { needsSort = true }
            lastX = x
            rawPoints.append(CGPoint(x: x, y: normalizedY))
        }

        return finalizeWaveformPoints(&rawPoints, width: width, needsSort: needsSort)
    }

    private func appendSmoothWaveformCurves(to path: inout Path, points: [CGPoint]) {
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
            let sPrev: CGFloat
            if i > 0 {
                let p0 = points[i - 1]
                let dxPrev = max(0.001, p1.x - p0.x)
                sPrev = (p1.y - p0.y) / dxPrev
            } else {
                sPrev = s
            }

            let sNext: CGFloat
            if i + 2 < points.count {
                let p3 = points[i + 2]
                let dxNext = max(0.001, p3.x - p2.x)
                sNext = (p3.y - p2.y) / dxNext
            } else {
                sNext = 0
            }

            // 单调三次斜率控制：局部极值点切线置平，杜绝过冲与回卷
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

            // 控制点 x 严格保证在 p1.x 与 p2.x 之间且单调，绝不发生回环自相交
            let cp1 = CGPoint(
                x: p1.x + dx / 3.0,
                y: p1.y + m1 * (dx / 3.0)
            )
            let cp2 = CGPoint(
                x: p2.x - dx / 3.0,
                y: p2.y - m2 * (dx / 3.0)
            )

            path.addCurve(to: p2, control1: cp1, control2: cp2)
        }
    }

    fileprivate func smoothWaveformPath(points: [CGPoint], height: CGFloat) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }

        path.move(to: CGPoint(x: points[0].x, y: height))
        path.addLine(to: points[0])
        appendSmoothWaveformCurves(to: &path, points: points)
        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: height))
        path.closeSubpath()
        return path
    }

    fileprivate func smoothWaveformLine(points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }

        path.move(to: points[0])
        appendSmoothWaveformCurves(to: &path, points: points)
        return path
    }
}

// MARK: - Glass forms

/// Settings drawn like the rest of the app: each section a caption over a
/// glass card whose rows are divided by inset hairlines. The panes keep
/// ordinary `Form`, `Section`, `Toggle` and `LabeledContent` content.
struct AetherGlassFormStyle: FormStyle {
    @Environment(\.aetherWindowTransparency) private var windowTransparency
    var title: String?
    /// Sheets use the dialog margins instead of a page's.
    var isSheet = false

    func makeBody(configuration: Configuration) -> some View {
        ScrollView {
            let stack = VStack(alignment: .leading, spacing: isSheet ? AetherVisual.s4 : AetherVisual.s5) {
                if let title {
                    Text(title)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(sections: configuration.content) { section in
                    AetherGlassFormSection(section: section)
                }
            }
            if isSheet {
                stack.padding(AetherVisual.dialogPadding)
            } else {
                stack.aetherPageContent(.reading)
            }
        }
        .scrollIndicators(.hidden)
        .toggleStyle(AetherRowToggleStyle())
        .labeledContentStyle(AetherRowLabeledContentStyle())
        .environment(\.aetherWindowTransparency, isSheet ? min(windowTransparency, 0.70) : windowTransparency)
    }
}

private struct AetherGlassFormSection: View {
    let section: SectionConfiguration

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            if !section.header.isEmpty {
                HStack(spacing: AetherVisual.s2) {
                    section.header
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
                .padding(.horizontal, AetherVisual.sectionHeaderInset)
                .accessibilityAddTraits(.isHeader)
            }
            if !section.content.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(section.content) { row in
                        row
                            .frame(maxWidth: .infinity, minHeight: AetherVisual.rowHeight - AetherVisual.s3 * 2, alignment: .leading)
                            .padding(.horizontal, AetherVisual.s4)
                            .padding(.vertical, AetherVisual.s3)
                        if row.id != section.content.last?.id {
                            Divider()
                                .padding(.leading, AetherVisual.s4)
                        }
                    }
                }
                .aetherPanel()
            }
            if !section.footer.isEmpty {
                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    section.footer
                }
                // 11 pt, not caption: on a 1x display 10 pt strokes never
                // reach their colour and the notes measured under 4.5:1.
                .font(.subheadline)
                .foregroundStyle(AetherVisual.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, AetherVisual.sectionHeaderInset)
            }
        }
    }
}

/// The label leading and a switch trailing, as in System Settings. The
/// accessibility representation keeps it one native switch, so identifiers
/// and VoiceOver land on the control.
struct AetherRowToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration)
    }

    private struct RowBody: View {
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.labelsVisibility) private var labelsVisibility
        let configuration: Configuration

        var body: some View {
            if labelsVisibility != .hidden {
                HStack(spacing: AetherVisual.s3) {
                    configuration.label
                        .foregroundStyle(isEnabled ? AnyShapeStyle(.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                        .opacity(isEnabled ? 1 : 0.5)
                    Spacer(minLength: AetherVisual.s3)
                    AetherRowLiquidSwitchVisual(isOn: configuration.$isOn, isEnabled: isEnabled)
                        .accessibilityHidden(true)
                }
                // The whole row toggles, so a click on the label works too (and the
                // accessibility element, which spans the row, presses the switch).
                .contentShape(Rectangle())
                .onTapGesture {
                    guard isEnabled else { return }
                    configuration.isOn.toggle()
                }
                .accessibilityRepresentation {
                    // A hidden label becomes the switch's own name instead of a
                    // separate text element it merely points to.
                    Toggle(isOn: configuration.$isOn) { configuration.label }
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            } else {
                AetherRowLiquidSwitchVisual(isOn: configuration.$isOn, isEnabled: isEnabled)
                    .accessibilityRepresentation {
                        Toggle(isOn: configuration.$isOn) { configuration.label }
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
            }
        }
    }
}

/// Compact Liquid Glass switch used inside Settings/Form rows with an ON-state
/// hairline indicator and optical refraction lens knob on press.
private struct AetherRowLiquidSwitchVisual: View {
    @Binding var isOn: Bool
    let isEnabled: Bool

    var body: some View {
        Button {
            guard isEnabled else { return }
            isOn.toggle()
        } label: {
            EmptyView()
        }
        .buttonStyle(LiquidSwitchButtonStyle(isOn: isOn, isEnabled: isEnabled))
        .disabled(!isEnabled)
    }

    private struct LiquidSwitchButtonStyle: ButtonStyle {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @Environment(\.colorSchemeContrast) private var contrast
        @Environment(\.aetherColorStudy) private var colorStudy
        @Environment(\.colorScheme) private var colorScheme
        let isOn: Bool
        let isEnabled: Bool

        private static let trackWidth: CGFloat = 38
        private static let trackHeight: CGFloat = 22
        private static let knobDiameter: CGFloat = 18

        func makeBody(configuration: Configuration) -> some View {
            let shouldReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
            let pressed = configuration.isPressed && isEnabled
            let activeLens = pressed && !shouldReduceMotion && !reduceTransparency
            let knobWidth: CGFloat = activeLens ? Self.knobDiameter + 4 : Self.knobDiameter
            let trackInset = (Self.trackHeight - Self.knobDiameter) * 0.5
            let knobOffsetX = (Self.trackWidth - Self.knobDiameter - trackInset * 2) * 0.5
            let activeTrackStyle = AnyShapeStyle(
                AetherVisual.activeThemeAccentColor(for: colorStudy, colorScheme: colorScheme)
            )
            let offTrackOpacity = contrast == .increased ? 0.36 : 0.24
            let borderWidth: CGFloat = contrast == .increased ? 1.0 : 0.75

            ZStack {
                Capsule()
                    .fill(isOn ? activeTrackStyle : AnyShapeStyle(Color.secondary.opacity(offTrackOpacity)))
                    .overlay {
                        Capsule()
                            .strokeBorder(
                                isOn ? AnyShapeStyle(AetherVisual.glassSpecularStroke) : AnyShapeStyle(AetherVisual.controlGlassOuterStroke),
                                lineWidth: borderWidth
                            )
                    }

                if isOn {
                    Capsule()
                        .fill(AetherVisual.switchOnIndicator)
                        .frame(width: 1.5, height: Self.trackHeight * 0.34)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, AetherVisual.s2 + 1)
                        .allowsHitTesting(false)
                }

                Capsule()
                    .fill(activeLens ? AetherVisual.switchPressedLensFill : AetherVisual.sliderThumbRestFill)
                    .overlay {
                        Capsule()
                            .strokeBorder(
                                activeLens ? AnyShapeStyle(AetherVisual.glassSpecularStroke) : AnyShapeStyle(AetherVisual.switchKnobEdge),
                                lineWidth: activeLens ? 0.75 : 0.5
                            )
                    }
                    .frame(width: knobWidth, height: Self.knobDiameter)
                    .offset(x: isOn ? knobOffsetX : -knobOffsetX)
            }
            .frame(width: Self.trackWidth, height: Self.trackHeight)
            .opacity(isEnabled ? 1.0 : 0.5)
            .animation(AetherVisual.animation(AetherVisual.switchToggle, reduceMotion: reduceMotion), value: isOn)
            .animation(AetherVisual.animation(AetherVisual.liquidPressSpring, reduceMotion: reduceMotion), value: pressed)
        }
    }
}

/// Standalone compact Liquid Glass switch style for inline toggles (custom rules,
/// presets, updater options) so no visible AppKit system switch remains in UI.
struct AetherCompactLiquidSwitchToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        CompactSwitchBody(configuration: configuration)
    }

    private struct CompactSwitchBody: View {
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.labelsVisibility) private var labelsVisibility
        let configuration: Configuration

        var body: some View {
            if labelsVisibility != .hidden {
                HStack(spacing: AetherVisual.s2) {
                    AetherRowLiquidSwitchVisual(isOn: configuration.$isOn, isEnabled: isEnabled)
                        .accessibilityHidden(true)
                    configuration.label
                        .foregroundStyle(isEnabled ? AnyShapeStyle(.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                        .opacity(isEnabled ? 1 : 0.5)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    guard isEnabled else { return }
                    configuration.isOn.toggle()
                }
                .accessibilityRepresentation {
                    Toggle(isOn: configuration.$isOn) { configuration.label }
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            } else {
                AetherRowLiquidSwitchVisual(isOn: configuration.$isOn, isEnabled: isEnabled)
                    .accessibilityRepresentation {
                        Toggle(isOn: configuration.$isOn) { configuration.label }
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
            }
        }
    }
}

/// The label leading and the value or control trailing.
struct AetherRowLabeledContentStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: AetherVisual.s3) {
            configuration.label
            Spacer(minLength: AetherVisual.s3)
            configuration.content
                .multilineTextAlignment(.trailing)
        }
    }
}


/// A coloured label that stays readable: system greens, blues and indigos
/// measured 2–3.7:1 on cards, so they move toward black in light mode and
/// toward white in dark mode.
struct AetherReadableTint: ShapeStyle {
    let color: Color

    func resolve(in environment: EnvironmentValues) -> Color {
        let increased = environment.colorSchemeContrast == .increased
        return environment.colorScheme == .dark
            ? color.mix(with: .white, by: increased ? 0.72 : 0.6)
            : color.mix(with: .black, by: increased ? 0.68 : 0.55)
    }
}

private struct AetherWindowTransparencyEnvironmentKey: EnvironmentKey {
    static var defaultValue: Double { AetherWindowTransparencyRuntimeState.current }
}

private struct AetherColorStudyEnvironmentKey: EnvironmentKey {
    static var defaultValue: AetherColorStudySnapshot { AetherColorStudyRuntimeState.current }
}

extension EnvironmentValues {
    var aetherWindowTransparency: Double {
        get { self[AetherWindowTransparencyEnvironmentKey.self] }
        set { self[AetherWindowTransparencyEnvironmentKey.self] = newValue }
    }

    var aetherColorStudy: AetherColorStudySnapshot {
        get { self[AetherColorStudyEnvironmentKey.self] }
        set { self[AetherColorStudyEnvironmentKey.self] = newValue }
    }

    var aetherEffectiveWindowTransparency: Double {
        accessibilityReduceTransparency ? 0.0 : AppWindowTransparencyController.clamped(aetherWindowTransparency)
    }
}

private struct AetherWindowTransparencyRootModifier: ViewModifier {
    @ObservedObject private var controller = AppWindowTransparencyController.shared
    @ObservedObject private var atmosphere = AppAtmosphereController.shared
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        let snap = atmosphere.snapshot
        let base = content
            .environment(\.aetherWindowTransparency, controller.transparency)
            .environment(\.aetherColorStudy, snap)
        if snap.style == .classic {
            base
        } else {
            base.tint(AetherVisual.activeThemeAccentColor(for: snap, colorScheme: colorScheme))
        }
    }
}

/// Environment-aware surface `ShapeStyle` driving panels, hover states, popover cards,
/// control pills, stage canvas, and backdrop tints from `aetherEffectiveWindowTransparency` and `aetherColorStudy`.
struct AetherDynamicSurfaceStyle: ShapeStyle, Equatable {
    enum Role: Sendable, Equatable {
        case stageCanvas
        case panel
        case panelHover
        case popoverCard
        case controlGlass
        case popoverControl
        case windowBackdropTint
    }

    let role: Role
    var colorStudy: AetherColorStudySnapshot? = nil
    var transparency: Double? = nil

    func resolve(in environment: EnvironmentValues) -> Color {
        let isDark = environment.colorScheme == .dark
        let t = environment.accessibilityReduceTransparency
            ? 0.0
            : AppWindowTransparencyController.clamped(transparency ?? environment.aetherEffectiveWindowTransparency)
        let study = colorStudy ?? environment.aetherColorStudy
        let sample = AetherColorStudySpectrum.sample(
            style: study.style,
            position: study.position,
            isDark: isDark
        )
        switch role {
        case .stageCanvas:
            return sample.stageRGB.color(opacity: 1.0)
        case .panel:
            if t <= 0.001 {
                return sample.panelSolidRGB.color(opacity: 1.0)
            }
            let alpha = AetherWindowTransparencyMetrics.panelFillAlpha(for: t, isDark: isDark)
            return sample.panelSolidRGB.color(opacity: alpha)
        case .panelHover:
            if t <= 0.001 {
                return sample.panelHoverRGB.color(opacity: 1.0)
            }
            let alpha = AetherWindowTransparencyMetrics.panelHoverFillAlpha(for: t, isDark: isDark)
            return sample.panelHoverRGB.color(opacity: alpha)
        case .popoverCard:
            if t <= 0.001 {
                return sample.popoverCardRGB.color(opacity: 1.0)
            }
            let alpha = AetherWindowTransparencyMetrics.popoverCardFillAlpha(for: t, isDark: isDark)
            return sample.popoverCardRGB.color(opacity: alpha)
        case .controlGlass:
            if t <= 0.001 {
                return sample.panelHoverRGB.color(opacity: 1.0)
            }
            let alpha = AetherWindowTransparencyMetrics.controlGlassFillAlpha(for: t, isDark: isDark)
            return isDark
                ? sample.t1.color(opacity: min(0.22, alpha * 0.30))
                : sample.panelHoverRGB.color(opacity: alpha)
        case .popoverControl:
            if t <= 0.001 {
                return sample.panelHoverRGB.color(opacity: 1.0)
            }
            let alpha = AetherWindowTransparencyMetrics.popoverControlFillAlpha(for: t, isDark: isDark)
            return sample.t1.color(opacity: alpha)
        case .windowBackdropTint:
            return Color(nsColor: AetherVisual.windowBackdropTintNSColor(for: t, colorStudy: study, isDark: isDark))
        }
    }
}

struct AetherGlassSpecularStrokeStyle: ShapeStyle {
    private static let darkStandard = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.16), location: 0.0),
            .init(color: Color.white.opacity(0.06), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let darkIncreased = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.34), location: 0.0),
            .init(color: Color.white.opacity(0.16), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let lightStandard = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.88), location: 0.0),
            .init(color: Color.black.opacity(0.06), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let lightIncreased = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.96), location: 0.0),
            .init(color: Color.black.opacity(0.18), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    func resolve(in environment: EnvironmentValues) -> LinearGradient {
        let increased = environment.colorSchemeContrast == .increased
        let boost = AetherWindowTransparencyMetrics.panelStrokeBoost(for: environment.aetherEffectiveWindowTransparency)
        if boost > 0.001 && !increased {
            if environment.colorScheme == .dark {
                return LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(min(0.45, 0.16 + boost)), location: 0.0),
                        .init(color: Color.white.opacity(min(0.22, 0.06 + boost * 0.55)), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(min(0.98, 0.88 + boost * 0.5)), location: 0.0),
                    .init(color: Color.black.opacity(min(0.18, 0.06 + boost * 0.45)), location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        switch (environment.colorScheme == .dark, increased) {
        case (true, true): return Self.darkIncreased
        case (true, false): return Self.darkStandard
        case (false, true): return Self.lightIncreased
        case (false, false): return Self.lightStandard
        }
    }
}

struct AetherPanelStrokeStyle: ShapeStyle, Equatable {
    var colorStudy: AetherColorStudySnapshot? = nil
    var transparency: Double? = nil

    private static let darkStandard = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.085), location: 0.0),
            .init(color: Color.white.opacity(0.085), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let darkIncreased = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.32), location: 0.0),
            .init(color: Color.white.opacity(0.24), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let lightStandard = LinearGradient(
        stops: [
            .init(color: Color.black.opacity(0.08), location: 0.0),
            .init(color: Color.black.opacity(0.08), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let lightIncreased = LinearGradient(
        stops: [
            .init(color: Color.primary.opacity(0.18), location: 0.0),
            .init(color: Color.primary.opacity(0.22), location: 0.5),
            .init(color: Color.primary.opacity(0.26), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    func resolve(in environment: EnvironmentValues) -> LinearGradient {
        let effectiveT = environment.accessibilityReduceTransparency
            ? 0.0
            : AppWindowTransparencyController.clamped(transparency ?? environment.aetherEffectiveWindowTransparency)
        let boost = AetherWindowTransparencyMetrics.panelStrokeBoost(for: effectiveT)
        return resolveGradient(
            colorScheme: environment.colorScheme,
            contrast: environment.colorSchemeContrast,
            transparencyBoost: boost,
            colorStudy: colorStudy ?? environment.aetherColorStudy
        )
    }

    func resolve(colorScheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        let increased = contrast == .increased
        if colorScheme == .dark {
            return Color.white.opacity(increased ? 0.24 : 0.09)
        }
        return Color.primary.opacity(increased ? 0.22 : 0.08)
    }

    func resolveGradient(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast,
        transparencyBoost: Double = 0.0,
        colorStudy: AetherColorStudySnapshot? = nil
    ) -> LinearGradient {
        let increased = contrast == .increased
        if let study = colorStudy, study.style.isSpectrumTheme, study.style != .silverNoir, !increased {
            let isDark = colorScheme == .dark
            let sample = AetherColorStudySpectrum.sample(style: study.style, position: study.position, isDark: isDark)
            if isDark {
                let topEdge = sample.t1.mixed(with: sample.t2, by: 0.32)
                let midEdge = sample.t2.mixed(with: sample.t3, by: 0.45)
                return LinearGradient(
                    stops: [
                        .init(color: topEdge.color(opacity: min(0.46, 0.26 + transparencyBoost)), location: 0.0),
                        .init(color: midEdge.color(opacity: min(0.24, 0.11 + transparencyBoost * 0.6)), location: 0.28),
                        .init(color: sample.t3.color(opacity: min(0.18, 0.06 + transparencyBoost * 0.45)), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                let botEdge = sample.t3.mixed(with: sample.t4, by: 0.35)
                return LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(0.96), location: 0.0),
                        .init(color: botEdge.color(opacity: min(0.18, 0.08 + transparencyBoost * 0.4)), location: 0.26),
                        .init(color: botEdge.color(opacity: min(0.24, 0.13 + transparencyBoost * 0.45)), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        if transparencyBoost > 0.001 && !increased {
            if colorScheme == .dark {
                return LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(min(0.48, 0.28 + transparencyBoost)), location: 0.0),
                        .init(color: Color.white.opacity(min(0.24, 0.11 + transparencyBoost * 0.6)), location: 0.30),
                        .init(color: Color.white.opacity(min(0.20, 0.065 + transparencyBoost * 0.5)), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.98), location: 0.0),
                    .init(color: Color.black.opacity(min(0.18, 0.06 + transparencyBoost * 0.4)), location: 0.22),
                    .init(color: Color.black.opacity(min(0.24, 0.13 + transparencyBoost * 0.45)), location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        switch (colorScheme == .dark, increased) {
        case (true, true): return Self.darkIncreased
        case (true, false): return Self.darkStandard
        case (false, true): return Self.lightIncreased
        case (false, false): return Self.lightStandard
        }
    }
}

/// A grey resolved from the view's own colour scheme when it renders. A
/// plain colour is never drawn vibrantly, and unlike a dynamic `NSColor`
/// accessibility reports the grey that is on screen even when the app's
/// appearance differs from the system's.
struct AetherTextStyle: ShapeStyle {
    let light: Double
    let dark: Double

    func resolve(in environment: EnvironmentValues) -> Color {
        let boost = AetherWindowTransparencyMetrics.secondaryTextContrastBoost(
            for: environment.aetherEffectiveWindowTransparency
        )
        return resolve(
            colorScheme: environment.colorScheme,
            contrast: environment.colorSchemeContrast,
            transparencyBoost: boost
        )
    }

    func resolve(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast,
        transparencyBoost: Double = 0.0
    ) -> Color {
        let increased = contrast == .increased
        if colorScheme == .dark {
            return Color(white: min(1.0, dark + (increased ? 0.12 : 0.0) + transparencyBoost))
        }
        return Color(white: max(0.0, light - (increased ? 0.14 : 0.0) - transparencyBoost))
    }
}

// MARK: - Liquid Glass AppKit Segmented Cell

/// Custom `NSSegmentedCell` rendering a frosted capsule track and a floating
/// Liquid Glass selected pill thumb while preserving 100% native `NSSegmentedControl`
/// storage, keyboard navigation, and accessibility (`radioGroup`).
final class AetherLiquidGlassSegmentedCell: NSSegmentedCell {
    private static let trackFillLight = NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.055)
    private static let trackFillDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.055)
    private static let trackStrokeLight = NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.06)
    private static let trackStrokeDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.075)
    private static let thumbFillLight = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
    private static let thumbStrokeLight = NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.14)
    private static let thumbTopDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.28)
    private static let thumbBottomDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.20)
    private static let thumbRimTopDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.34)
    private static let thumbRimBotDark = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.10)

    private var animatedThumbRect: NSRect?
    private var startThumbRect: NSRect?
    private var targetThumbRect: NSRect?
    private var animationStartTime: TimeInterval = 0
    private var lastObservedSegment: Int = -1
    nonisolated(unsafe) private var slideTimer: Timer?
    nonisolated(unsafe) private weak var hostControlView: NSView?

    deinit {
        slideTimer?.invalidate()
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        let count = segmentCount
        guard count > 0, cellFrame.width >= 8, cellFrame.height >= 8 else { return }
        let isDark = controlView.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let increasedContrast = AetherVisual.AccessibilityDisplayCache.shared.increaseContrast
        let radius: CGFloat = min(7.5, cellFrame.height * 0.34)
        let trackRect = cellFrame.insetBy(dx: 0.5, dy: 0.5)
        let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: radius, yRadius: radius)

        (isDark ? Self.trackFillDark : Self.trackFillLight).setFill()
        trackPath.fill()
        let trackStroke: NSColor = {
            if increasedContrast {
                return isDark
                    ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.26)
                    : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.24)
            }
            return isDark ? Self.trackStrokeDark : Self.trackStrokeLight
        }()
        trackStroke.setStroke()
        trackPath.lineWidth = increasedContrast ? 1.0 : 0.75
        trackPath.stroke()

        var accumulatedX = cellFrame.minX
        let equalW = cellFrame.width / CGFloat(count)
        var rects: [NSRect] = []
        rects.reserveCapacity(count)
        for index in 0..<count {
            let explicitW = width(forSegment: index)
            let w = explicitW > 0 ? explicitW : equalW
            let r = NSRect(x: accumulatedX, y: cellFrame.minY, width: w, height: cellFrame.height)
            rects.append(r)
            accumulatedX += w
        }
        let totalExplicitWidth = accumulatedX - cellFrame.minX
        if count > 0, totalExplicitWidth > 0, totalExplicitWidth < cellFrame.width - 2.0 {
            let scale = cellFrame.width / totalExplicitWidth
            var cursorX = cellFrame.minX
            for index in 0..<count {
                let scaledW = index == count - 1
                    ? max(0, cellFrame.maxX - cursorX)
                    : rects[index].width * scale
                rects[index] = NSRect(x: cursorX, y: cellFrame.minY, width: scaledW, height: cellFrame.height)
                cursorX += scaledW
            }
        } else if let last = rects.last {
            let remaining = cellFrame.maxX - last.minX
            if abs(remaining - last.width) > 0.5 && width(forSegment: count - 1) <= 0 {
                rects[count - 1].size.width = max(0, remaining)
            }
        }

        let currentTargetRect: NSRect? = rects.indices.contains(selectedSegment) ? rects[selectedSegment] : nil
        if selectedSegment != lastObservedSegment {
            if lastObservedSegment >= 0,
               let target = currentTargetRect,
               !AetherVisual.isReduceMotionForced {
                let start = animatedThumbRect ?? (rects.indices.contains(lastObservedSegment) ? rects[lastObservedSegment] : target)
                startThumbRect = start
                targetThumbRect = target
                animatedThumbRect = start
                animationStartTime = ProcessInfo.processInfo.systemUptime
                hostControlView = controlView
                slideTimer?.invalidate()
                let timer = Timer(
                    timeInterval: 1.0 / 60.0,
                    target: self,
                    selector: #selector(stepSlideAnimation(_:)),
                    userInfo: nil,
                    repeats: true
                )
                slideTimer = timer
                RunLoop.main.add(timer, forMode: .common)
            } else {
                slideTimer?.invalidate()
                slideTimer = nil
                startThumbRect = nil
                targetThumbRect = nil
                animatedThumbRect = currentTargetRect
            }
            lastObservedSegment = selectedSegment
        } else if let target = currentTargetRect {
            if slideTimer == nil {
                animatedThumbRect = target
            } else {
                targetThumbRect = target
            }
        }

        if let thumbFrame = animatedThumbRect ?? currentTargetRect,
           thumbFrame.width >= 10,
           thumbFrame.height >= 10 {
            drawFloatingThumb(in: thumbFrame, cellHeight: cellFrame.height, isDark: isDark)
        }

        for index in 0..<count {
            drawSegment(index, inFrame: rects[index], with: controlView)
        }
    }

    @objc private func stepSlideAnimation(_ timer: Timer) {
        let omega = 15.0
        let zeta = 0.72
        let duration = 0.34
        let elapsed = ProcessInfo.processInfo.systemUptime - animationStartTime
        guard let start = startThumbRect,
              let target = targetThumbRect,
              let view = hostControlView,
              view.window != nil else {
            timer.invalidate()
            if slideTimer === timer { slideTimer = nil }
            return
        }
        if elapsed >= duration {
            animatedThumbRect = target
            startThumbRect = nil
            targetThumbRect = nil
            timer.invalidate()
            if slideTimer === timer { slideTimer = nil }
        } else {
            let root = sqrt(1.0 - zeta * zeta)
            let omegaD = omega * root
            let decay = exp(-zeta * omega * elapsed)
            let progress = CGFloat(1.0 - decay * (cos(omegaD * elapsed) + (zeta / root) * sin(omegaD * elapsed)))
            animatedThumbRect = NSRect(
                x: start.origin.x + (target.origin.x - start.origin.x) * progress,
                y: start.origin.y + (target.origin.y - start.origin.y) * progress,
                width: start.size.width + (target.size.width - start.size.width) * progress,
                height: start.size.height + (target.size.height - start.size.height) * progress
            )
        }
        MainActor.assumeIsolated {
            view.needsDisplay = true
        }
    }

    private func drawFloatingThumb(in frame: NSRect, cellHeight: CGFloat, isDark: Bool) {
        let inset: CGFloat = cellHeight < 28 ? 2.0 : 2.5
        let pillRect = frame.insetBy(dx: inset, dy: inset)
        guard pillRect.width >= 6, pillRect.height >= 6 else { return }
        let pillRadius: CGFloat = min(6.0, pillRect.height * 0.30)
        let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillRadius, yRadius: pillRadius)

        let snap = AetherColorStudyRuntimeState.current
        let reduceTrans = AetherVisual.AccessibilityDisplayCache.shared.reduceTransparency
        let increasedContrast = AetherVisual.AccessibilityDisplayCache.shared.increaseContrast
        let useSpectrumThumb = snap.style.isSpectrumTheme && snap.style != .silverNoir
        let sample = AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)

        if isDark {
            if reduceTrans {
                let solidFill = useSpectrumThumb
                    ? sample.prominentAccentRGB.nsColor(alpha: 0.92)
                    : sample.panelHoverRGB.nsColor(alpha: 1.0)
                solidFill.setFill()
                pillPath.fill()
            } else {
                let topC = useSpectrumThumb
                    ? sample.prominentAccentRGB.mixed(with: sample.t2, by: 0.25).nsColor(alpha: 0.78)
                    : Self.thumbTopDark
                let botC = useSpectrumThumb
                    ? sample.prominentAccentRGB.nsColor(alpha: 0.62)
                    : Self.thumbBottomDark
                if let grad = NSGradient(starting: topC, ending: botC) {
                    grad.draw(in: pillPath, angle: 90)
                }
            }
            if let rim = NSGradient(starting: Self.thumbRimTopDark, ending: Self.thumbRimBotDark) {
                NSGraphicsContext.saveGraphicsState()
                pillPath.addClip()
                rim.draw(in: NSRect(x: pillRect.minX, y: pillRect.minY, width: pillRect.width, height: 1.2), angle: 90)
                NSGraphicsContext.restoreGraphicsState()
            }
            let strokeC = increasedContrast
                ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.36)
                : (useSpectrumThumb
                    ? sample.t1.nsColor(alpha: 0.36)
                    : NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.32))
            strokeC.setStroke()
            pillPath.lineWidth = increasedContrast ? 1.0 : 0.75
            pillPath.stroke()
        } else {
            let fillC = useSpectrumThumb
                ? sample.panelHoverRGB.mixed(with: AetherSRGB(r: 1, g: 1, b: 1), by: 0.50).nsColor(alpha: 1.0)
                : Self.thumbFillLight
            fillC.setFill()
            pillPath.fill()
            let strokeC = increasedContrast
                ? NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.28)
                : (useSpectrumThumb
                    ? sample.prominentAccentRGB.nsColor(alpha: 0.38)
                    : Self.thumbStrokeLight)
            strokeC.setStroke()
            pillPath.lineWidth = increasedContrast ? 1.0 : 0.85
            pillPath.stroke()
        }
    }

    override func drawSegment(_ segment: Int, inFrame frame: NSRect, with controlView: NSView) {
        let isSelected = (segment == selectedSegment)
        let isSegEnabled = isEnabled && isEnabled(forSegment: segment)

        let isDark = controlView.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let fontSize = max(9.5, NSFont.systemFontSize(for: controlSize) - 0.5)
        let font = NSFont.systemFont(ofSize: fontSize, weight: isSelected ? .semibold : .medium)
        let textColor: NSColor = {
            if !isSegEnabled {
                return isDark
                    ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.42)
                    : NSColor(srgbRed: 0.14, green: 0.14, blue: 0.17, alpha: 0.44)
            }
            if isSelected {
                return isDark
                    ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
                    : NSColor.labelColor
            }
            return isDark
                ? NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.66)
                : NSColor(srgbRed: 0.22, green: 0.22, blue: 0.26, alpha: 0.78)
        }()

        let titleText = label(forSegment: segment) ?? ""
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
        ]
        let attrStr = NSAttributedString(string: titleText, attributes: attrs)
        let textSize = attrStr.size()
        let img = image(forSegment: segment)
        let imgGap: CGFloat = (img != nil && !titleText.isEmpty) ? 5 : 0
        let imgW = img?.size.width ?? 0
        let totalW = min(frame.width - 10, imgW + imgGap + textSize.width)
        var cursorX = frame.minX + (frame.width - totalW) * 0.5

        if let img {
            let imgY = frame.minY + (frame.height - img.size.height) * 0.5
            img.draw(in: NSRect(x: cursorX, y: imgY, width: imgW, height: img.size.height))
            cursorX += imgW + imgGap
        }

        let textRect = NSRect(
            x: cursorX,
            y: frame.minY + (frame.height - textSize.height) * 0.5 - 0.5,
            width: max(0, frame.maxX - cursorX - 4),
            height: textSize.height + 1
        )
        attrStr.draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}

extension NSSegmentedControl {
    /// Installs `AetherLiquidGlassSegmentedCell` while preserving every segment,
    /// binding target/action, and accessibility attribute on the existing `NSSegmentedControl`.
    func installLiquidGlassCell() {
        guard !(cell is AetherLiquidGlassSegmentedCell) else { return }
        let savedDistribution = segmentDistribution
        let glassCell = AetherLiquidGlassSegmentedCell()
        glassCell.segmentCount = segmentCount
        glassCell.trackingMode = trackingMode
        glassCell.controlSize = controlSize
        glassCell.isEnabled = isEnabled
        glassCell.target = target
        glassCell.action = action
        for index in 0..<segmentCount {
            glassCell.setLabel(label(forSegment: index) ?? "", forSegment: index)
            glassCell.setWidth(width(forSegment: index), forSegment: index)
            glassCell.setImage(image(forSegment: index), forSegment: index)
            glassCell.setImageScaling(imageScaling(forSegment: index), forSegment: index)
            glassCell.setToolTip(toolTip(forSegment: index), forSegment: index)
            glassCell.setEnabled(isEnabled(forSegment: index), forSegment: index)
        }
        glassCell.selectedSegment = selectedSegment
        cell = glassCell
        segmentDistribution = savedDistribution
    }
}

// MARK: - Ambient Atmosphere Palettes

extension AetherVisual {
    private static func dynamicNSColor(
        name: String,
        light: (CGFloat, CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> NSColor {
        let l = NSColor(srgbRed: light.0, green: light.1, blue: light.2, alpha: light.3)
        let d = NSColor(srgbRed: dark.0, green: dark.1, blue: dark.2, alpha: dark.3)
        return NSColor(name: NSColor.Name(name)) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? d : l
        }
    }

    private static func dynamicSRGB(
        name: String,
        light: (CGFloat, CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(nsColor: dynamicNSColor(name: name, light: light, dark: dark))
    }

    static func atmosphereRippleStroke(_ base: Color) -> Color {
        base.opacity(0.65)
    }

    static func atmosphereSpecHighlight(_ base: Color) -> Color {
        base.opacity(0.85)
    }

    static let atmosphereSoftClear = Color.clear

    struct AtmospherePalette: Sendable {
        let skyTopNS: NSColor
        let skyMidNS: NSColor
        let particlePrimaryNS: NSColor
        let particleSecondaryNS: NSColor
        let particleTertiaryNS: NSColor
        let particleQuaternaryNS: NSColor
        let groundTopNS: NSColor
        let groundMidNS: NSColor
        let groundBottomNS: NSColor
        let groundRimNS: NSColor
        let cornerSpecularNS: NSColor

        var particlePrimary: Color { Color(nsColor: particlePrimaryNS) }
        var particleSecondary: Color { Color(nsColor: particleSecondaryNS) }
        var particleTertiary: Color { Color(nsColor: particleTertiaryNS) }
        var particleQuaternary: Color { Color(nsColor: particleQuaternaryNS) }
        var groundTop: Color { Color(nsColor: groundTopNS) }
        var groundMid: Color { Color(nsColor: groundMidNS) }
        var groundBottom: Color { Color(nsColor: groundBottomNS) }
        var groundRim: Color { Color(nsColor: groundRimNS) }
        let cornerMist: Color
        let cornerMistSecondary: Color
        let cornerStroke: Color
        var cornerSpecular: Color { Color(nsColor: cornerSpecularNS) }
        let swatchTop: Color
        let swatchBottom: Color

        static let winter = AtmospherePalette(
            skyTopNS: dynamicNSColor(name: "AtmWinterSkyT", light: (0.76, 0.87, 1.0, 0.24), dark: (0.28, 0.50, 0.85, 0.18)),
            skyMidNS: dynamicNSColor(name: "AtmWinterSkyM", light: (0.86, 0.93, 1.0, 0.10), dark: (0.22, 0.42, 0.72, 0.07)),
            particlePrimaryNS: dynamicNSColor(name: "AtmWinterP1", light: (0.40, 0.65, 0.96, 0.82), dark: (0.64, 0.83, 1.0, 0.78)),
            particleSecondaryNS: dynamicNSColor(name: "AtmWinterP2", light: (0.58, 0.78, 0.99, 0.88), dark: (0.88, 0.94, 1.0, 0.85)),
            particleTertiaryNS: dynamicNSColor(name: "AtmWinterP3", light: (0.82, 0.91, 1.0, 0.94), dark: (1.0, 1.0, 1.0, 0.76)),
            particleQuaternaryNS: dynamicNSColor(name: "AtmWinterP4", light: (0.72, 0.86, 1.0, 0.62), dark: (0.82, 0.92, 1.0, 0.56)),
            groundTopNS: dynamicNSColor(name: "AtmWinterGT", light: (0.62, 0.79, 0.98, 0.56), dark: (0.56, 0.80, 1.0, 0.54)),
            groundMidNS: dynamicNSColor(name: "AtmWinterGM", light: (0.80, 0.90, 1.0, 0.34), dark: (0.42, 0.70, 0.98, 0.24)),
            groundBottomNS: dynamicNSColor(name: "AtmWinterGB", light: (0.94, 0.97, 1.0, 0.10), dark: (0.26, 0.62, 0.94, 0.04)),
            groundRimNS: dynamicNSColor(name: "AtmWinterGR", light: (0.46, 0.69, 0.95, 0.62), dark: (0.69, 0.85, 1.0, 0.74)),
            cornerSpecularNS: NSColor.white.withAlphaComponent(0.85),
            cornerMist: dynamicSRGB(name: "AtmWinterCM1", light: (0.64, 0.81, 0.99, 0.22), dark: (0.56, 0.78, 1.0, 0.22)),
            cornerMistSecondary: dynamicSRGB(name: "AtmWinterCM2", light: (0.84, 0.92, 1.0, 0.09), dark: (0.56, 0.78, 1.0, 0.08)),
            cornerStroke: dynamicSRGB(name: "AtmWinterCS", light: (0.45, 0.68, 0.94, 0.42), dark: (0.68, 0.85, 1.0, 0.56)),
            swatchTop: dynamicSRGB(name: "AtmWinterSwT", light: (0.91, 0.95, 1.0, 1.0), dark: (0.11, 0.16, 0.24, 1.0)),
            swatchBottom: dynamicSRGB(name: "AtmWinterSwB", light: (0.76, 0.87, 0.99, 1.0), dark: (0.15, 0.24, 0.36, 1.0))
        )

        static let prism = AtmospherePalette(
            skyTopNS: dynamicNSColor(name: "AtmPrismSkyT", light: (0.38, 0.56, 0.98, 0.14), dark: (0.22, 0.42, 0.92, 0.18)),
            skyMidNS: dynamicNSColor(name: "AtmPrismSkyM", light: (0.68, 0.46, 0.96, 0.08), dark: (0.48, 0.24, 0.78, 0.09)),
            particlePrimaryNS: dynamicNSColor(name: "AtmPrismP1", light: (0.00, 0.56, 0.92, 0.42), dark: (0.22, 0.80, 1.00, 0.34)),
            particleSecondaryNS: dynamicNSColor(name: "AtmPrismP2", light: (0.46, 0.28, 0.94, 0.36), dark: (0.58, 0.46, 1.00, 0.30)),
            particleTertiaryNS: dynamicNSColor(name: "AtmPrismP3", light: (0.86, 0.24, 0.62, 0.30), dark: (0.96, 0.44, 0.78, 0.26)),
            particleQuaternaryNS: dynamicNSColor(name: "AtmPrismP4", light: (0.22, 0.46, 0.94, 0.82), dark: (0.92, 0.97, 1.00, 0.90)),
            groundTopNS: dynamicNSColor(name: "AtmPrismGT", light: (0.04, 0.56, 0.92, 0.22), dark: (0.22, 0.80, 1.00, 0.22)),
            groundMidNS: dynamicNSColor(name: "AtmPrismGM", light: (0.46, 0.28, 0.94, 0.24), dark: (0.58, 0.46, 1.00, 0.24)),
            groundBottomNS: dynamicNSColor(name: "AtmPrismGB", light: (0.86, 0.24, 0.62, 0.20), dark: (0.96, 0.44, 0.78, 0.20)),
            groundRimNS: dynamicNSColor(name: "AtmPrismGR", light: (0.34, 0.38, 0.94, 0.66), dark: (0.66, 0.82, 1.00, 0.72)),
            cornerSpecularNS: dynamicNSColor(name: "AtmPrismCSpec", light: (0.28, 0.48, 0.96, 0.82), dark: (1.0, 1.0, 1.0, 0.92)),
            cornerMist: dynamicSRGB(name: "AtmPrismCM1", light: (0.28, 0.56, 0.96, 0.24), dark: (0.28, 0.72, 1.00, 0.22)),
            cornerMistSecondary: dynamicSRGB(name: "AtmPrismCM2", light: (0.76, 0.36, 0.84, 0.14), dark: (0.72, 0.38, 0.94, 0.14)),
            cornerStroke: dynamicSRGB(name: "AtmPrismCS", light: (0.26, 0.42, 0.92, 0.64), dark: (0.72, 0.86, 1.00, 0.66)),
            swatchTop: dynamicSRGB(name: "AtmPrismSwT", light: (0.92, 0.95, 1.00, 1.0), dark: (0.09, 0.13, 0.22, 1.0)),
            swatchBottom: dynamicSRGB(name: "AtmPrismSwB", light: (0.90, 0.85, 0.99, 1.0), dark: (0.17, 0.11, 0.26, 1.0))
        )

        static let caustics = AtmospherePalette(
            skyTopNS: dynamicNSColor(name: "AtmCausticsSkyT", light: (0.06, 0.66, 0.88, 0.15), dark: (0.04, 0.44, 0.66, 0.20)),
            skyMidNS: dynamicNSColor(name: "AtmCausticsSkyM", light: (0.26, 0.78, 0.96, 0.07), dark: (0.06, 0.30, 0.50, 0.08)),
            particlePrimaryNS: dynamicNSColor(name: "AtmCausticsP1", light: (0.02, 0.54, 0.82, 0.46), dark: (0.16, 0.84, 0.96, 0.42)),
            particleSecondaryNS: dynamicNSColor(name: "AtmCausticsP2", light: (0.08, 0.48, 0.90, 0.38), dark: (0.26, 0.74, 0.98, 0.36)),
            particleTertiaryNS: dynamicNSColor(name: "AtmCausticsP3", light: (0.04, 0.64, 0.74, 0.32), dark: (0.58, 0.94, 0.98, 0.34)),
            particleQuaternaryNS: dynamicNSColor(name: "AtmCausticsP4", light: (0.04, 0.50, 0.84, 0.72), dark: (0.70, 0.96, 1.00, 0.78)),
            groundTopNS: dynamicNSColor(name: "AtmCausticsGT", light: (0.06, 0.58, 0.86, 0.20), dark: (0.06, 0.66, 0.84, 0.18)),
            groundMidNS: dynamicNSColor(name: "AtmCausticsGM", light: (0.14, 0.66, 0.92, 0.28), dark: (0.16, 0.80, 0.94, 0.26)),
            groundBottomNS: dynamicNSColor(name: "AtmCausticsGB", light: (0.04, 0.52, 0.84, 0.34), dark: (0.64, 0.95, 1.00, 0.34)),
            groundRimNS: dynamicNSColor(name: "AtmCausticsGR", light: (0.04, 0.54, 0.86, 0.64), dark: (0.48, 0.93, 0.99, 0.66)),
            cornerSpecularNS: dynamicNSColor(name: "AtmCausticsCSpec", light: (0.06, 0.52, 0.86, 0.76), dark: (0.90, 0.99, 1.00, 0.88)),
            cornerMist: dynamicSRGB(name: "AtmCausticsCM1", light: (0.06, 0.62, 0.88, 0.24), dark: (0.12, 0.80, 0.94, 0.22)),
            cornerMistSecondary: dynamicSRGB(name: "AtmCausticsCM2", light: (0.24, 0.76, 0.96, 0.13), dark: (0.20, 0.68, 0.96, 0.12)),
            cornerStroke: dynamicSRGB(name: "AtmCausticsCS", light: (0.04, 0.52, 0.84, 0.60), dark: (0.60, 0.94, 0.99, 0.62)),
            swatchTop: dynamicSRGB(name: "AtmCausticsSwT", light: (0.89, 0.97, 0.99, 1.0), dark: (0.07, 0.15, 0.22, 1.0)),
            swatchBottom: dynamicSRGB(name: "AtmCausticsSwB", light: (0.75, 0.91, 0.98, 1.0), dark: (0.09, 0.24, 0.31, 1.0))
        )

        static let aurora = AtmospherePalette(
            skyTopNS: dynamicNSColor(name: "AtmAuroraSkyT", light: (0.04, 0.64, 0.52, 0.14), dark: (0.06, 0.54, 0.48, 0.20)),
            skyMidNS: dynamicNSColor(name: "AtmAuroraSkyM", light: (0.46, 0.34, 0.92, 0.08), dark: (0.34, 0.22, 0.72, 0.10)),
            particlePrimaryNS: dynamicNSColor(name: "AtmAuroraP1", light: (0.02, 0.60, 0.46, 0.36), dark: (0.18, 0.86, 0.64, 0.38)),
            particleSecondaryNS: dynamicNSColor(name: "AtmAuroraP2", light: (0.04, 0.54, 0.86, 0.34), dark: (0.22, 0.78, 0.98, 0.36)),
            particleTertiaryNS: dynamicNSColor(name: "AtmAuroraP3", light: (0.46, 0.28, 0.90, 0.28), dark: (0.66, 0.52, 0.99, 0.32)),
            particleQuaternaryNS: dynamicNSColor(name: "AtmAuroraP4", light: (0.10, 0.46, 0.80, 0.78), dark: (0.90, 0.97, 1.00, 0.88)),
            groundTopNS: dynamicNSColor(name: "AtmAuroraGT", light: (0.02, 0.62, 0.48, 0.26), dark: (0.18, 0.86, 0.64, 0.28)),
            groundMidNS: dynamicNSColor(name: "AtmAuroraGM", light: (0.04, 0.54, 0.86, 0.30), dark: (0.22, 0.78, 0.98, 0.32)),
            groundBottomNS: dynamicNSColor(name: "AtmAuroraGB", light: (0.46, 0.28, 0.90, 0.24), dark: (0.66, 0.52, 0.99, 0.26)),
            groundRimNS: dynamicNSColor(name: "AtmAuroraGR", light: (0.04, 0.56, 0.76, 0.68), dark: (0.32, 0.88, 0.86, 0.72)),
            cornerSpecularNS: dynamicNSColor(name: "AtmAuroraCSpec", light: (0.06, 0.56, 0.72, 0.78), dark: (0.90, 1.00, 0.98, 0.88)),
            cornerMist: dynamicSRGB(name: "AtmAuroraCM1", light: (0.04, 0.64, 0.52, 0.22), dark: (0.18, 0.84, 0.64, 0.24)),
            cornerMistSecondary: dynamicSRGB(name: "AtmAuroraCM2", light: (0.46, 0.30, 0.90, 0.14), dark: (0.64, 0.48, 0.98, 0.16)),
            cornerStroke: dynamicSRGB(name: "AtmAuroraCS", light: (0.04, 0.52, 0.76, 0.60), dark: (0.36, 0.88, 0.96, 0.62)),
            swatchTop: dynamicSRGB(name: "AtmAuroraSwT", light: (0.88, 0.97, 0.94, 1.0), dark: (0.06, 0.18, 0.17, 1.0)),
            swatchBottom: dynamicSRGB(name: "AtmAuroraSwB", light: (0.86, 0.88, 0.99, 1.0), dark: (0.14, 0.13, 0.27, 1.0))
        )

        static let rain = AtmospherePalette(
            skyTopNS: dynamicNSColor(name: "AtmRainSkyT", light: (0.34, 0.54, 0.84, 0.16), dark: (0.16, 0.30, 0.52, 0.22)),
            skyMidNS: dynamicNSColor(name: "AtmRainSkyM", light: (0.52, 0.68, 0.90, 0.08), dark: (0.12, 0.22, 0.38, 0.09)),
            particlePrimaryNS: dynamicNSColor(name: "AtmRainP1", light: (0.20, 0.44, 0.76, 0.64), dark: (0.76, 0.88, 1.00, 0.66)),
            particleSecondaryNS: dynamicNSColor(name: "AtmRainP2", light: (0.28, 0.52, 0.82, 0.48), dark: (0.62, 0.78, 0.96, 0.50)),
            particleTertiaryNS: dynamicNSColor(name: "AtmRainP3", light: (0.38, 0.60, 0.88, 0.32), dark: (0.52, 0.68, 0.88, 0.32)),
            particleQuaternaryNS: dynamicNSColor(name: "AtmRainP4", light: (0.18, 0.42, 0.74, 0.72), dark: (0.82, 0.92, 1.00, 0.76)),
            groundTopNS: dynamicNSColor(name: "AtmRainGT", light: (0.28, 0.52, 0.82, 0.18), dark: (0.26, 0.46, 0.72, 0.20)),
            groundMidNS: dynamicNSColor(name: "AtmRainGM", light: (0.38, 0.60, 0.88, 0.26), dark: (0.34, 0.54, 0.80, 0.26)),
            groundBottomNS: dynamicNSColor(name: "AtmRainGB", light: (0.52, 0.70, 0.94, 0.14), dark: (0.20, 0.36, 0.58, 0.10)),
            groundRimNS: dynamicNSColor(name: "AtmRainGR", light: (0.20, 0.46, 0.78, 0.64), dark: (0.74, 0.88, 1.00, 0.66)),
            cornerSpecularNS: dynamicNSColor(name: "AtmRainCSpec", light: (1.00, 1.00, 1.00, 0.96), dark: (1.00, 1.00, 1.00, 0.92)),
            cornerMist: dynamicSRGB(name: "AtmRainCM1", light: (0.30, 0.54, 0.84, 0.24), dark: (0.30, 0.50, 0.78, 0.22)),
            cornerMistSecondary: dynamicSRGB(name: "AtmRainCM2", light: (0.52, 0.70, 0.92, 0.12), dark: (0.24, 0.42, 0.68, 0.10)),
            cornerStroke: dynamicSRGB(name: "AtmRainCS", light: (0.18, 0.42, 0.74, 0.66), dark: (0.76, 0.89, 1.00, 0.64)),
            swatchTop: dynamicSRGB(name: "AtmRainSwT", light: (0.90, 0.94, 0.98, 1.0), dark: (0.09, 0.13, 0.20, 1.0)),
            swatchBottom: dynamicSRGB(name: "AtmRainSwB", light: (0.78, 0.86, 0.95, 1.0), dark: (0.14, 0.20, 0.30, 1.0))
        )

        static let aether = AtmospherePalette(
            skyTopNS: dynamicNSColor(name: "AtmAetherSkyT", light: (0.14, 0.48, 0.96, 0.14), dark: (0.08, 0.28, 0.68, 0.20)),
            skyMidNS: dynamicNSColor(name: "AtmAetherSkyM", light: (0.38, 0.68, 0.98, 0.07), dark: (0.06, 0.18, 0.46, 0.08)),
            particlePrimaryNS: dynamicNSColor(name: "AtmAetherP1", light: (0.08, 0.44, 0.96, 0.80), dark: (0.24, 0.78, 1.00, 0.86)),
            particleSecondaryNS: dynamicNSColor(name: "AtmAetherP2", light: (0.02, 0.58, 0.86, 0.74), dark: (0.42, 0.66, 1.00, 0.80)),
            particleTertiaryNS: dynamicNSColor(name: "AtmAetherP3", light: (0.10, 0.46, 0.92, 0.24), dark: (0.40, 0.72, 1.00, 0.26)),
            particleQuaternaryNS: dynamicNSColor(name: "AtmAetherP4", light: (0.08, 0.44, 0.96, 0.62), dark: (0.62, 0.88, 1.00, 0.74)),
            groundTopNS: dynamicNSColor(name: "AtmAetherGT", light: (0.10, 0.48, 0.94, 0.18), dark: (0.18, 0.68, 0.96, 0.18)),
            groundMidNS: dynamicNSColor(name: "AtmAetherGM", light: (0.26, 0.62, 0.98, 0.26), dark: (0.22, 0.50, 0.96, 0.26)),
            groundBottomNS: dynamicNSColor(name: "AtmAetherGB", light: (0.58, 0.78, 1.00, 0.14), dark: (0.10, 0.24, 0.52, 0.16)),
            groundRimNS: dynamicNSColor(name: "AtmAetherGR", light: (0.08, 0.44, 0.94, 0.64), dark: (0.44, 0.78, 1.00, 0.68)),
            cornerSpecularNS: dynamicNSColor(name: "AtmAetherCSpec", light: (0.08, 0.44, 0.96, 0.86), dark: (0.92, 0.98, 1.00, 0.94)),
            cornerMist: dynamicSRGB(name: "AtmAetherCM1", light: (0.12, 0.48, 0.96, 0.22), dark: (0.18, 0.64, 0.98, 0.22)),
            cornerMistSecondary: dynamicSRGB(name: "AtmAetherCM2", light: (0.38, 0.68, 0.98, 0.12), dark: (0.30, 0.56, 0.98, 0.12)),
            cornerStroke: dynamicSRGB(name: "AtmAetherCS", light: (0.08, 0.44, 0.94, 0.60), dark: (0.52, 0.84, 1.00, 0.64)),
            swatchTop: dynamicSRGB(name: "AtmAetherSwT", light: (0.90, 0.94, 1.00, 1.0), dark: (0.08, 0.12, 0.21, 1.0)),
            swatchBottom: dynamicSRGB(name: "AtmAetherSwB", light: (0.78, 0.88, 0.99, 1.0), dark: (0.09, 0.19, 0.34, 1.0))
        )

        static let amber = AtmospherePalette(
            skyTopNS: dynamicNSColor(name: "AtmAmberSkyT", light: (0.94, 0.66, 0.24, 0.16), dark: (0.56, 0.32, 0.10, 0.20)),
            skyMidNS: dynamicNSColor(name: "AtmAmberSkyM", light: (0.96, 0.76, 0.44, 0.08), dark: (0.38, 0.22, 0.08, 0.09)),
            particlePrimaryNS: dynamicNSColor(name: "AtmAmberP1", light: (0.84, 0.48, 0.06, 0.54), dark: (0.99, 0.76, 0.34, 0.62)),
            particleSecondaryNS: dynamicNSColor(name: "AtmAmberP2", light: (0.88, 0.40, 0.16, 0.46), dark: (0.98, 0.60, 0.36, 0.54)),
            particleTertiaryNS: dynamicNSColor(name: "AtmAmberP3", light: (0.82, 0.58, 0.14, 0.34), dark: (1.00, 0.86, 0.58, 0.38)),
            particleQuaternaryNS: dynamicNSColor(name: "AtmAmberP4", light: (0.76, 0.42, 0.04, 0.76), dark: (1.00, 0.92, 0.72, 0.86)),
            groundTopNS: dynamicNSColor(name: "AtmAmberGT", light: (0.88, 0.58, 0.16, 0.22), dark: (0.94, 0.66, 0.26, 0.22)),
            groundMidNS: dynamicNSColor(name: "AtmAmberGM", light: (0.94, 0.70, 0.32, 0.26), dark: (0.86, 0.52, 0.20, 0.24)),
            groundBottomNS: dynamicNSColor(name: "AtmAmberGB", light: (0.98, 0.84, 0.58, 0.14), dark: (0.48, 0.24, 0.08, 0.08)),
            groundRimNS: dynamicNSColor(name: "AtmAmberGR", light: (0.78, 0.46, 0.06, 0.66), dark: (1.00, 0.82, 0.44, 0.70)),
            cornerSpecularNS: dynamicNSColor(name: "AtmAmberCSpec", light: (0.78, 0.46, 0.06, 0.80), dark: (1.00, 0.94, 0.80, 0.90)),
            cornerMist: dynamicSRGB(name: "AtmAmberCM1", light: (0.90, 0.60, 0.18, 0.24), dark: (0.96, 0.68, 0.28, 0.22)),
            cornerMistSecondary: dynamicSRGB(name: "AtmAmberCM2", light: (0.94, 0.74, 0.42, 0.14), dark: (0.94, 0.54, 0.26, 0.12)),
            cornerStroke: dynamicSRGB(name: "AtmAmberCS", light: (0.76, 0.44, 0.06, 0.62), dark: (1.00, 0.84, 0.48, 0.64)),
            swatchTop: dynamicSRGB(name: "AtmAmberSwT", light: (0.99, 0.95, 0.89, 1.0), dark: (0.17, 0.13, 0.09, 1.0)),
            swatchBottom: dynamicSRGB(name: "AtmAmberSwB", light: (0.97, 0.87, 0.73, 1.0), dark: (0.26, 0.18, 0.11, 1.0))
        )

        static let none = AtmospherePalette(
            skyTopNS: .clear,
            skyMidNS: .clear,
            particlePrimaryNS: .clear,
            particleSecondaryNS: .clear,
            particleTertiaryNS: .clear,
            particleQuaternaryNS: .clear,
            groundTopNS: .clear,
            groundMidNS: .clear,
            groundBottomNS: .clear,
            groundRimNS: .clear,
            cornerSpecularNS: .clear,
            cornerMist: Color.clear,
            cornerMistSecondary: Color.clear,
            cornerStroke: Color.clear,
            swatchTop: stageCanvasBackground,
            swatchBottom: panelFill
        )

        static func forStyle(_ style: AppAtmosphereStyle) -> AtmospherePalette {
            switch style {
            case .classic, .silverNoir: .none
            case .cashmereSand, .amberDusk, .champagneSlate, .venetianClay: .amber
            case .velvetBordeaux, .smokedIris: .prism
            case .nordicFjord: .winter
            case .obsidianPine, .kyotoMatcha: .aurora
            }
        }
    }
}

// Repeatedly mounting SwiftUI text fields on macOS 27 retains notification
// observers. Keep the native field for editing and keyboard/assistive input.
private struct DeferredPageControlsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var deferPageControls: Bool {
        get { self[DeferredPageControlsKey.self] }
        set { self[DeferredPageControlsKey.self] = newValue }
    }
}

struct PageEntryField: View {
    let prompt: String
    @Binding var text: String
    let bordered: Bool
    @Environment(\.deferPageControls) private var deferred
    @State private var mounted = false
    @FocusState private var focused: Bool

    init(_ prompt: String, text: Binding<String>, bordered: Bool = true) {
        self.prompt = prompt
        self._text = text
        self.bordered = bordered
    }

    var body: some View {
        if mounted || !deferred {
            TextField(prompt, text: $text)
                .focused($focused)
        } else {
            Text(verbatim: text.isEmpty ? prompt : text)
                .foregroundStyle(text.isEmpty ? .tertiary : .primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, bordered ? AetherVisual.sCompact : 0)
                .frame(minHeight: bordered ? 22 : 16)
                .background {
                    if bordered {
                        RoundedRectangle(cornerRadius: AetherVisual.insetRadius)
                            .fill(.background)
                            .strokeBorder(.quaternary)
                    }
                }
                .contentShape(Rectangle())
                .focusable()
                .focusEffectDisabled()
                .focused($focused)
                .onChange(of: focused) { _, active in
                    if active { edit() }
                }
                .onHover { inside in if inside { mounted = true } }
                .onTapGesture { edit() }
                .accessibilityLabel(prompt)
                .accessibilityValue(text)
                .accessibilityAction { edit() }
        }
    }

    private func edit() {
        mounted = true
        Task { @MainActor in
            await Task.yield()
            focused = true
        }
    }
}
