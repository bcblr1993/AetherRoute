import AppKit
import Combine
import Foundation
import SwiftUI

/// Clamped sRGB color triplet (`0...1`) used by the v4.0 Quiet Luxury
/// "Color Study · Living Light in a Line" continuous chromatic interpolation engine.
struct AetherSRGB: Equatable, Sendable {
    let r: Double
    let g: Double
    let b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = min(max(r, 0.0), 1.0)
        self.g = min(max(g, 0.0), 1.0)
        self.b = min(max(b, 0.0), 1.0)
    }

    init(hex: UInt32) {
        self.init(
            r: Double((hex >> 16) & 0xFF) / 255.0,
            g: Double((hex >> 8) & 0xFF) / 255.0,
            b: Double(hex & 0xFF) / 255.0
        )
    }

    func mixed(with other: AetherSRGB, by amount: Double) -> AetherSRGB {
        let t = min(max(amount, 0.0), 1.0)
        return AetherSRGB(
            r: r + (other.r - r) * t,
            g: g + (other.g - g) * t,
            b: b + (other.b - b) * t
        )
    }

    var relativeLuminance: Double {
        func linear(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrastRatio(against other: AetherSRGB) -> Double {
        let l1 = relativeLuminance
        let l2 = other.relativeLuminance
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// Clamps luminance smoothly toward `anchor` so white foreground labels on prominent
    /// CTA buttons and active switches always maintain >= 4.8:1 WCAG contrast.
    func clampedMaxLuminance(_ maxLum: Double, toward anchor: AetherSRGB) -> AetherSRGB {
        guard relativeLuminance > maxLum else { return self }
        var lo = 0.0
        var hi = 1.0
        var best = anchor
        for _ in 0..<12 {
            let mid = (lo + hi) * 0.5
            let candidate = self.mixed(with: anchor, by: mid)
            if candidate.relativeLuminance <= maxLum {
                best = candidate
                hi = mid
            } else {
                lo = mid
            }
        }
        return best
    }

    var hexString: String {
        let ri = Int((r * 255.0).rounded())
        let gi = Int((g * 255.0).rounded())
        let bi = Int((b * 255.0).rounded())
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }

    func color(opacity: Double = 1.0) -> Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }

    func nsColor(alpha: Double = 1.0) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

/// Three characteristic chromatic stops along the continuous `0%...100%` Color Study spectrum.
enum AppColorStudySpectrumPhase: String, CaseIterable, Identifiable, Sendable {
    case obsidian
    case pigment
    case silk

    var id: Self { self }

    var presetPosition: Double {
        switch self {
        case .obsidian: 0.15
        case .pigment: 0.50
        case .silk: 0.82
        }
    }

    var localizedTitle: String {
        switch self {
        case .obsidian: AppLocalization.string("Obsidian")
        case .pigment: AppLocalization.string("Core Pigment")
        case .silk: AppLocalization.string("Silk Light")
        }
    }

    var localizedDetail: String {
        switch self {
        case .obsidian: AppLocalization.string("Deep mineral base")
        case .pigment: AppLocalization.string("Saturated core tone")
        case .silk: AppLocalization.string("Luminous fluted mist")
        }
    }

    static func phase(for position: Double) -> AppColorStudySpectrumPhase {
        let p = min(max(position, 0.0), 1.0)
        if p < 0.32 {
            return .obsidian
        }
        if p < 0.68 {
            return .pigment
        }
        return .silk
    }
}

/// v4.0 Theme Catalog:
/// - `.classic` (`Pure Default` / `纯净默认`): preserves the untouched pure Gallery White &
///   Smoked Obsidian Black baseline with classic Apple Liquid Blue accents and zero ambient color wash.
/// - Plus 10 Quiet Luxury "Color Study · Living Light in a Line" 4-tier mineral/textile spectrum themes
///   with GPU-composited living fluted refraction and continuous `0%...100%` drag-to-shift interpolation.
enum AppAtmosphereStyle: String, CaseIterable, Identifiable, Sendable {
    case classic
    case cashmereSand
    case velvetBordeaux
    case nordicFjord
    case smokedIris
    case amberDusk
    case champagneSlate
    case venetianClay
    case silverNoir
    case obsidianPine
    case kyotoMatcha

    static let defaultStyle: AppAtmosphereStyle = .classic

    static let spectrumStudies: [AppAtmosphereStyle] = [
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

    var id: String { rawValue }

    var isDefaultStyle: Bool { self == .classic }

    var isSpectrumTheme: Bool { self != .classic }

    /// Catalog number (`00` for Pure Default, `01` ... `10` for the 10 Color Studies).
    var studyNumber: String {
        switch self {
        case .classic: "00"
        case .cashmereSand: "01"
        case .velvetBordeaux: "02"
        case .nordicFjord: "03"
        case .smokedIris: "04"
        case .amberDusk: "05"
        case .champagneSlate: "06"
        case .venetianClay: "07"
        case .silverNoir: "08"
        case .obsidianPine: "09"
        case .kyotoMatcha: "10"
        }
    }

    var englishLead: String {
        switch self {
        case .classic: "Pure"
        case .cashmereSand: "Cashmere"
        case .velvetBordeaux: "Velvet"
        case .nordicFjord: "Nordic"
        case .smokedIris: "Smoked"
        case .amberDusk: "Amber"
        case .champagneSlate: "Champagne"
        case .venetianClay: "Venetian"
        case .silverNoir: "Silver"
        case .obsidianPine: "Obsidian"
        case .kyotoMatcha: "Kyoto"
        }
    }

    var englishAccent: String {
        switch self {
        case .classic: "Monochrome"
        case .cashmereSand: "Sand"
        case .velvetBordeaux: "Bordeaux"
        case .nordicFjord: "Fjord"
        case .smokedIris: "Iris"
        case .amberDusk: "Dusk"
        case .champagneSlate: "Slate"
        case .venetianClay: "Clay"
        case .silverNoir: "Noir"
        case .obsidianPine: "Pine"
        case .kyotoMatcha: "Matcha"
        }
    }

    /// Four calibrated tiers (`[T1, T2, T3, T4]`).
    var tiers: (t1: AetherSRGB, t2: AetherSRGB, t3: AetherSRGB, t4: AetherSRGB) {
        switch self {
        case .classic:
            (AetherSRGB(hex: 0xFFFFFF), AetherSRGB(hex: 0xEFEFF4), AetherSRGB(hex: 0x2C2C32), AetherSRGB(hex: 0x101013))
        case .cashmereSand:
            (AetherSRGB(hex: 0xF6F1E9), AetherSRGB(hex: 0xDFD1BF), AetherSRGB(hex: 0x9D8C7A), AetherSRGB(hex: 0x2F2721))
        case .velvetBordeaux:
            (AetherSRGB(hex: 0xF6ECEE), AetherSRGB(hex: 0xD5A7B1), AetherSRGB(hex: 0x7E3546), AetherSRGB(hex: 0x2A0E16))
        case .nordicFjord:
            (AetherSRGB(hex: 0xEDF3F7), AetherSRGB(hex: 0xA3BED0), AetherSRGB(hex: 0x3A617E), AetherSRGB(hex: 0x0F1F2E))
        case .smokedIris:
            (AetherSRGB(hex: 0xF2EEF6), AetherSRGB(hex: 0xC8BCD6), AetherSRGB(hex: 0x6D5B7E), AetherSRGB(hex: 0x22192B))
        case .amberDusk:
            (AetherSRGB(hex: 0xFAF2E2), AetherSRGB(hex: 0xE4BE82), AetherSRGB(hex: 0xA66332), AetherSRGB(hex: 0x2C170C))
        case .champagneSlate:
            (AetherSRGB(hex: 0xF9F5EB), AetherSRGB(hex: 0xE2D4B7), AetherSRGB(hex: 0x8B8780), AetherSRGB(hex: 0x242321))
        case .venetianClay:
            (AetherSRGB(hex: 0xF8ECE4), AetherSRGB(hex: 0xDFB39E), AetherSRGB(hex: 0xA85848), AetherSRGB(hex: 0x3B1E1B))
        case .silverNoir:
            (AetherSRGB(hex: 0xF5F5F3), AetherSRGB(hex: 0xC4C5C1), AetherSRGB(hex: 0x5A5C60), AetherSRGB(hex: 0x131416))
        case .obsidianPine:
            (AetherSRGB(hex: 0xE8EFEA), AetherSRGB(hex: 0x8FA89B), AetherSRGB(hex: 0x1E4D45), AetherSRGB(hex: 0x0B1F1C))
        case .kyotoMatcha:
            (AetherSRGB(hex: 0xF5F3E8), AetherSRGB(hex: 0xC9CFAF), AetherSRGB(hex: 0x68734A), AetherSRGB(hex: 0x252A18))
        }
    }

    var tierList: [AetherSRGB] {
        let t = tiers
        return [t.t1, t.t2, t.t3, t.t4]
    }

    var tierHexStrings: [String] {
        tierList.map(\.hexString)
    }

    static func decode(rawValue: String) -> AppAtmosphereStyle? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let direct = AppAtmosphereStyle(rawValue: trimmed) {
            return direct
        }
        switch trimmed.lowercased() {
        case "none", "off", "classic", "default", "pure":
            return .classic
        case "aether", "silver", "silvernoir", "silver-noir":
            return .silverNoir
        case "amber", "firefly", "amberdusk", "amber-dusk":
            return .amberDusk
        case "winter", "caustics", "rain", "nordicfjord", "nordic-fjord":
            return .nordicFjord
        case "aurora", "obsidianpine", "obsidian-pine":
            return .obsidianPine
        case "prism", "smokediris", "smoked-iris":
            return .smokedIris
        case "cashmere", "cashmeresand", "cashmere-sand":
            return .cashmereSand
        case "bordeaux", "velvetbordeaux", "velvet-bordeaux":
            return .velvetBordeaux
        case "champagne", "champagneslate", "champagne-slate":
            return .champagneSlate
        case "clay", "venetianclay", "venetian-clay":
            return .venetianClay
        case "matcha", "kyotomatcha", "kyoto-matcha":
            return .kyotoMatcha
        default:
            return nil
        }
    }

    var symbolName: String {
        switch self {
        case .classic: "circle.righthalf.filled.inverse"
        case .silverNoir: "circle.lefthalf.filled"
        case .cashmereSand: "sun.horizon"
        case .velvetBordeaux: "drop.halffull"
        case .nordicFjord: "water.waves"
        case .smokedIris: "sparkles"
        case .amberDusk: "sun.haze"
        case .champagneSlate: "rhombus"
        case .venetianClay: "seal"
        case .obsidianPine: "leaf"
        case .kyotoMatcha: "camera.macro"
        }
    }

    var localizedTitle: String {
        switch self {
        case .classic: AppLocalization.string("Pure Default")
        case .silverNoir: AppLocalization.string("Silver Noir")
        case .cashmereSand: AppLocalization.string("Cashmere Sand")
        case .velvetBordeaux: AppLocalization.string("Velvet Bordeaux")
        case .nordicFjord: AppLocalization.string("Nordic Fjord")
        case .smokedIris: AppLocalization.string("Smoked Iris")
        case .amberDusk: AppLocalization.string("Amber Dusk")
        case .champagneSlate: AppLocalization.string("Champagne Slate")
        case .venetianClay: AppLocalization.string("Venetian Clay")
        case .obsidianPine: AppLocalization.string("Obsidian Pine")
        case .kyotoMatcha: AppLocalization.string("Kyoto Matcha")
        }
    }

    var localizedSubtitle: String {
        switch self {
        case .classic:
            AppLocalization.string("Pure gallery white and obsidian black without color tinting (Default)")
        case .silverNoir:
            AppLocalization.string("Smoked mineral slate and gallery silver mist")
        case .cashmereSand:
            AppLocalization.string("Warm unbleached cashmere wool and travertine sand")
        case .velvetBordeaux:
            AppLocalization.string("Deep vintage claret silk and soft rose mist")
        case .nordicFjord:
            AppLocalization.string("Glacial slate water and crisp fjord mist")
        case .smokedIris:
            AppLocalization.string("Muted twilight iris silk and charcoal plum")
        case .amberDusk:
            AppLocalization.string("Burnished resin amber and warm evening parchment")
        case .champagneSlate:
            AppLocalization.string("Brushed champagne titanium and warm limestone")
        case .venetianClay:
            AppLocalization.string("Sun-baked terracotta plaster and linen mist")
        case .obsidianPine:
            AppLocalization.string("Nocturnal alpine pine needle and celadon fog")
        case .kyotoMatcha:
            AppLocalization.string("Stone-milled uji matcha and warm washi paper")
        }
    }
}

/// Immutable value snapshot injected through `EnvironmentValues.aetherColorStudy`
/// and mirrored atomically for dynamic AppKit `NSColor` surface providers.
struct AetherColorStudySnapshot: Equatable, Sendable {
    var style: AppAtmosphereStyle
    var position: Double
    var isMotionEnabled: Bool = AppAtmosphereController.defaultMotionEnabled

    static let `default` = AetherColorStudySnapshot(
        style: AppAtmosphereStyle.defaultStyle,
        position: AppAtmosphereController.defaultIntensity,
        isMotionEnabled: AppAtmosphereController.defaultMotionEnabled
    )
}

enum AetherColorStudyRuntimeState {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var storage: AetherColorStudySnapshot = .default

    static var current: AetherColorStudySnapshot {
        get {
            lock.lock()
            defer { lock.unlock() }
            return storage
        }
        set {
            lock.lock()
            storage = newValue
            lock.unlock()
        }
    }
}

/// Resolved sRGB tokens at a continuous slider/drag position `p in 0...1`.
struct AetherColorStudySample: Equatable, Sendable {
    let style: AppAtmosphereStyle
    let position: Double
    let isDark: Bool
    /// Normalized horizontal anchor (`0.14 ... 0.86`) of the fluted S-curve refractive wave front.
    let waveFrontRatio: Double
    /// Optical intensity (`0` for `.classic`, `> 0` for the 10 living spectrum themes).
    let opticsIntensity: Double
    let t1: AetherSRGB
    let t2: AetherSRGB
    let t3: AetherSRGB
    let t4: AetherSRGB
    let stageRGB: AetherSRGB
    let panelSolidRGB: AetherSRGB
    let panelHoverRGB: AetherSRGB
    let popoverCardRGB: AetherSRGB
    let backdropVeilRGB: AetherSRGB
    let chipSelectedRGB: AetherSRGB
    let chipSelectedOpacity: Double
    let chipStrokeRGB: AetherSRGB
    let chipStrokeOpacity: Double
    /// Contrast-clamped (`>= 4.8:1` vs white text) accent for prominent CTA buttons, switches & sliders.
    let prominentAccentRGB: AetherSRGB
    let pulsePrimaryRGB: AetherSRGB
    let pulseSecondaryRGB: AetherSRGB
    let primaryInkRGB: AetherSRGB
}

enum AetherColorStudySpectrum {
    static func sample(
        style: AppAtmosphereStyle,
        position: Double,
        isDark: Bool
    ) -> AetherColorStudySample {
        let p = min(max(position.isFinite ? position : AppAtmosphereController.defaultIntensity, 0.0), 1.0)
        let (t1, t2, t3, t4) = style.tiers
        let waveFrontRatio = 0.14 + 0.72 * p

        if style == .classic {
            if isDark {
                let stage = AetherSRGB(r: 16.0 / 255.0, g: 16.0 / 255.0, b: 19.0 / 255.0)
                let panel = AetherSRGB(r: 23.0 / 255.0, g: 26.0 / 255.0, b: 33.0 / 255.0)
                let hover = AetherSRGB(r: 36.0 / 255.0, g: 40.0 / 255.0, b: 49.0 / 255.0)
                let popover = AetherSRGB(r: 20.0 / 255.0, g: 23.0 / 255.0, b: 30.0 / 255.0)
                let veil = AetherSRGB(r: 10.0 / 255.0, g: 12.0 / 255.0, b: 16.0 / 255.0)
                let white = AetherSRGB(r: 1.0, g: 1.0, b: 1.0)
                let blue = AetherSRGB(r: 10.0 / 255.0, g: 132.0 / 255.0, b: 1.0)
                return AetherColorStudySample(
                    style: .classic,
                    position: p,
                    isDark: true,
                    waveFrontRatio: waveFrontRatio,
                    opticsIntensity: 0.0,
                    t1: t1, t2: t2, t3: t3, t4: t4,
                    stageRGB: stage,
                    panelSolidRGB: panel,
                    panelHoverRGB: hover,
                    popoverCardRGB: popover,
                    backdropVeilRGB: veil,
                    chipSelectedRGB: white,
                    chipSelectedOpacity: 0.19,
                    chipStrokeRGB: white,
                    chipStrokeOpacity: 0.22,
                    prominentAccentRGB: blue,
                    pulsePrimaryRGB: white,
                    pulseSecondaryRGB: AetherSRGB(r: 0.56, g: 0.56, b: 0.58),
                    primaryInkRGB: AetherSRGB(r: 0.96, g: 0.96, b: 0.97)
                )
            } else {
                let stage = AetherSRGB(r: 243.0 / 255.0, g: 243.0 / 255.0, b: 246.0 / 255.0)
                let white = AetherSRGB(r: 1.0, g: 1.0, b: 1.0)
                let popover = AetherSRGB(r: 248.0 / 255.0, g: 248.0 / 255.0, b: 251.0 / 255.0)
                let veil = AetherSRGB(r: 246.0 / 255.0, g: 247.0 / 255.0, b: 250.0 / 255.0)
                let ink = AetherSRGB(r: 22.0 / 255.0, g: 22.0 / 255.0, b: 26.0 / 255.0)
                let blue = AetherSRGB(r: 50.0 / 255.0, g: 145.0 / 255.0, b: 1.0)
                return AetherColorStudySample(
                    style: .classic,
                    position: p,
                    isDark: false,
                    waveFrontRatio: waveFrontRatio,
                    opticsIntensity: 0.0,
                    t1: t1, t2: t2, t3: t3, t4: t4,
                    stageRGB: stage,
                    panelSolidRGB: white,
                    panelHoverRGB: white,
                    popoverCardRGB: popover,
                    backdropVeilRGB: veil,
                    chipSelectedRGB: white,
                    chipSelectedOpacity: 1.0,
                    chipStrokeRGB: AetherSRGB(r: 0, g: 0, b: 0),
                    chipStrokeOpacity: 0.075,
                    prominentAccentRGB: blue,
                    pulsePrimaryRGB: ink,
                    pulseSecondaryRGB: AetherSRGB(r: 0.45, g: 0.45, b: 0.48),
                    primaryInkRGB: ink
                )
            }
        }

        // Spectrum themes (01 ... 10): piecewise 4-tier chromatic spline + contrast-safe prominent CTA pigment.
        let rawProminentCandidate = p <= 0.5
            ? t4.mixed(with: t3, by: 0.55 + 0.45 * (p / 0.5))
            : t3.mixed(with: t2, by: 0.28 * ((p - 0.5) / 0.5))
        let prominentAccentRGB = rawProminentCandidate.clampedMaxLuminance(0.165, toward: t4)
        let opticsIntensity = p <= 0.005 ? 0.0 : (0.34 + 0.66 * p)

        if isDark {
            let baseCharcoal = AetherSRGB(r: 13.0 / 255.0, g: 13.0 / 255.0, b: 16.0 / 255.0)
            let basePanel = AetherSRGB(r: 23.0 / 255.0, g: 25.0 / 255.0, b: 30.0 / 255.0)
            let baseHover = AetherSRGB(r: 34.0 / 255.0, g: 37.0 / 255.0, b: 44.0 / 255.0)
            let basePopover = AetherSRGB(r: 21.0 / 255.0, g: 23.0 / 255.0, b: 28.0 / 255.0)

            let stageTintTarget: AetherSRGB
            let panelTintTarget: AetherSRGB
            let chipRGB: AetherSRGB
            let pulsePrimary: AetherSRGB
            let pulseSecondary: AetherSRGB

            if p <= 0.5 {
                let u = p / 0.5
                stageTintTarget = t4.mixed(with: t3, by: 0.16 * u)
                panelTintTarget = t4.mixed(with: t3, by: 0.36 * u)
                chipRGB = t4.mixed(with: t3, by: 0.30 + 0.40 * u)
                pulsePrimary = t4.mixed(with: t3, by: 0.65 + 0.35 * u)
                pulseSecondary = t4.mixed(with: t3, by: 0.45 + 0.34 * u)
            } else {
                let u = (p - 0.5) / 0.5
                stageTintTarget = t4.mixed(with: t3, by: 0.16 + 0.16 * u)
                panelTintTarget = t4.mixed(with: t3, by: 0.36).mixed(with: t4.mixed(with: t2, by: 0.32), by: u)
                chipRGB = t4.mixed(with: t3, by: 0.70).mixed(with: t3.mixed(with: t2, by: 0.50), by: u)
                pulsePrimary = t3.mixed(with: t2.mixed(with: t1, by: 0.44), by: u)
                pulseSecondary = t4.mixed(with: t3, by: 0.79).mixed(with: t3.mixed(with: t2, by: 0.48), by: u)
            }

            let rawStageRGB = baseCharcoal.mixed(
                with: stageTintTarget,
                by: style == .silverNoir ? (0.16 + 0.12 * p) : (0.46 + 0.34 * p)
            )
            let stageRGB = rawStageRGB.clampedMaxLuminance(0.032, toward: baseCharcoal)
            let rawPanelRGB = basePanel.mixed(with: panelTintTarget, by: 0.48 + 0.38 * p)
            let panelSolidRGB = rawPanelRGB.clampedMaxLuminance(0.058, toward: basePanel)
            let panelHoverRGB = baseHover.mixed(with: panelTintTarget.mixed(with: t2, by: 0.16), by: 0.42 + 0.36 * p)
                .clampedMaxLuminance(0.076, toward: baseHover)
            let popoverCardRGB = basePopover.mixed(with: panelTintTarget, by: 0.46 + 0.36 * p)
                .clampedMaxLuminance(0.056, toward: basePopover)
            let backdropVeilRGB = AetherSRGB(r: 10.0 / 255.0, g: 12.0 / 255.0, b: 16.0 / 255.0)
                .mixed(with: stageTintTarget, by: 0.58 + 0.32 * p)
                .clampedMaxLuminance(0.038, toward: baseCharcoal)
            let chipStrokeRGB = chipRGB.mixed(with: t1, by: 0.46 + 0.22 * p)
            let primaryInkRGB = AetherSRGB(r: 245.0 / 255.0, g: 246.0 / 255.0, b: 248.0 / 255.0)
                .mixed(with: t1, by: 0.48)

            return AetherColorStudySample(
                style: style,
                position: p,
                isDark: true,
                waveFrontRatio: waveFrontRatio,
                opticsIntensity: opticsIntensity,
                t1: t1, t2: t2, t3: t3, t4: t4,
                stageRGB: stageRGB,
                panelSolidRGB: panelSolidRGB,
                panelHoverRGB: panelHoverRGB,
                popoverCardRGB: popoverCardRGB,
                backdropVeilRGB: backdropVeilRGB,
                chipSelectedRGB: chipRGB,
                chipSelectedOpacity: style == .silverNoir ? (0.20 + 0.06 * p) : (0.34 + 0.12 * p),
                chipStrokeRGB: chipStrokeRGB,
                chipStrokeOpacity: style == .silverNoir ? (0.24 + 0.06 * p) : (0.34 + 0.12 * p),
                prominentAccentRGB: prominentAccentRGB,
                pulsePrimaryRGB: pulsePrimary,
                pulseSecondaryRGB: pulseSecondary,
                primaryInkRGB: primaryInkRGB
            )
        } else {
            let basePaper = AetherSRGB(r: 243.0 / 255.0, g: 243.0 / 255.0, b: 246.0 / 255.0)
            let pureWhite = AetherSRGB(r: 1.0, g: 1.0, b: 1.0)
            let basePopover = AetherSRGB(r: 248.0 / 255.0, g: 248.0 / 255.0, b: 251.0 / 255.0)

            let stageRGB: AetherSRGB
            let panelSolidRGB: AetherSRGB
            let chipRGB: AetherSRGB
            let pulsePrimary: AetherSRGB
            let pulseSecondary: AetherSRGB

            if p <= 0.5 {
                let u = p / 0.5
                let lightTint = t1.mixed(with: t2, by: 0.08 * u)
                stageRGB = basePaper.mixed(with: lightTint, by: style == .silverNoir ? (0.25 + 0.25 * u) : (0.42 + 0.46 * u))
                panelSolidRGB = pureWhite.mixed(with: t1, by: 0.18 + 0.28 * u)
                chipRGB = pureWhite.mixed(with: t1, by: 0.35).mixed(with: t1.mixed(with: t2, by: 0.52), by: u)
                pulsePrimary = t4.mixed(with: t3, by: 0.25 + 0.75 * u)
                pulseSecondary = t3.mixed(with: t2, by: 0.58 - 0.18 * u)
            } else {
                let u = (p - 0.5) / 0.5
                let lightTint = t1.mixed(with: t2, by: 0.08 + 0.12 * u)
                stageRGB = basePaper.mixed(with: lightTint, by: style == .silverNoir ? (0.50 - 0.06 * u) : 0.88)
                panelSolidRGB = pureWhite.mixed(with: t1, by: 0.46).mixed(with: pureWhite.mixed(with: t1.mixed(with: t2, by: 0.26), by: 0.54), by: u)
                chipRGB = t1.mixed(with: t2, by: 0.52).mixed(with: t2.mixed(with: t3, by: 0.22), by: u)
                pulsePrimary = t3.mixed(with: t3.mixed(with: t2, by: 0.38), by: u)
                pulseSecondary = t3.mixed(with: t2, by: 0.40 + 0.26 * u)
            }

            let panelHoverRGB = panelSolidRGB.mixed(with: pureWhite, by: 0.55)
            let popoverCardRGB = basePopover.mixed(with: panelSolidRGB, by: 0.68)
            let backdropVeilRGB = AetherSRGB(r: 246.0 / 255.0, g: 247.0 / 255.0, b: 250.0 / 255.0)
                .mixed(with: stageRGB, by: 0.74)
            let chipStrokeRGB = t3.mixed(with: t4, by: 0.28)
            let primaryInkRGB = AetherSRGB(r: 19.0 / 255.0, g: 20.0 / 255.0, b: 23.0 / 255.0)
                .mixed(with: t4, by: 0.42)

            return AetherColorStudySample(
                style: style,
                position: p,
                isDark: false,
                waveFrontRatio: waveFrontRatio,
                opticsIntensity: opticsIntensity,
                t1: t1, t2: t2, t3: t3, t4: t4,
                stageRGB: stageRGB,
                panelSolidRGB: panelSolidRGB,
                panelHoverRGB: panelHoverRGB,
                popoverCardRGB: popoverCardRGB,
                backdropVeilRGB: backdropVeilRGB,
                chipSelectedRGB: chipRGB,
                chipSelectedOpacity: style == .silverNoir ? 0.94 : 0.88,
                chipStrokeRGB: chipStrokeRGB,
                chipStrokeOpacity: style == .silverNoir ? 0.14 : (0.18 + 0.10 * p),
                prominentAccentRGB: prominentAccentRGB,
                pulsePrimaryRGB: pulsePrimary,
                pulseSecondaryRGB: pulseSecondary,
                primaryInkRGB: primaryInkRGB
            )
        }
    }
}

/// Centralized theme-adaptive chromatic palette for Overview and Menu Bar micro-instruments.
/// Ensures every gauge, rotor, matrix, dot row, lens, memory ruler, and app strip displays
/// crisp color differentiation in both `.classic` and all 10 Color Study themes (Light & Dark),
/// picking complementary/contrasting companion hues per theme family.
struct AetherInstrumentPalette: Equatable, Sendable {
    let downloadRGB: AetherSRGB
    let uploadRGB: AetherSRGB
    let primaryRGB: AetherSRGB
    let secondaryRGB: AetherSRGB
    let tertiaryRGB: AetherSRGB
    let healthyRGB: AetherSRGB
    let cautionRGB: AetherSRGB

    var download: Color { downloadRGB.color() }
    var upload: Color { uploadRGB.color() }
    var primary: Color { primaryRGB.color() }
    var secondary: Color { secondaryRGB.color() }
    var tertiary: Color { tertiaryRGB.color() }
    var healthy: Color { healthyRGB.color() }
    var caution: Color { cautionRGB.color() }
    var memoryCore: Color { primary }
    var memoryApp: Color { secondary }

    static func resolve(colorStudy: AetherColorStudySnapshot, colorScheme: ColorScheme) -> Self {
        let isDark = colorScheme == .dark
        let downloadRGB = isDark
            ? AetherSRGB(r: 56.0 / 255.0, g: 189.0 / 255.0, b: 248.0 / 255.0)
            : AetherSRGB(r: 2.0 / 255.0, g: 132.0 / 255.0, b: 199.0 / 255.0)
        let uploadRGB = isDark
            ? AetherSRGB(r: 245.0 / 255.0, g: 158.0 / 255.0, b: 11.0 / 255.0)
            : AetherSRGB(r: 217.0 / 255.0, g: 119.0 / 255.0, b: 6.0 / 255.0)
        let cautionRGB = isDark
            ? AetherSRGB(r: 245.0 / 255.0, g: 158.0 / 255.0, b: 11.0 / 255.0)
            : AetherSRGB(r: 217.0 / 255.0, g: 119.0 / 255.0, b: 6.0 / 255.0)
        let defaultHealthyRGB = isDark
            ? AetherSRGB(r: 52.0 / 255.0, g: 211.0 / 255.0, b: 153.0 / 255.0)
            : AetherSRGB(r: 5.0 / 255.0, g: 150.0 / 255.0, b: 105.0 / 255.0)

        let style = colorStudy.style
        guard style.isSpectrumTheme && style != .silverNoir else {
            return Self(
                downloadRGB: downloadRGB,
                uploadRGB: uploadRGB,
                primaryRGB: downloadRGB,
                secondaryRGB: isDark
                    ? AetherSRGB(r: 129.0 / 255.0, g: 140.0 / 255.0, b: 248.0 / 255.0)
                    : AetherSRGB(r: 99.0 / 255.0, g: 102.0 / 255.0, b: 241.0 / 255.0),
                tertiaryRGB: defaultHealthyRGB,
                healthyRGB: defaultHealthyRGB,
                cautionRGB: cautionRGB
            )
        }

        let sample = AetherColorStudySpectrum.sample(
            style: style,
            position: colorStudy.position,
            isDark: isDark
        )
        // Preserve the theme's exact hue while dynamically boosting chroma so even muted
        // mineral studies (e.g. smokedIris, cashmereSand, champagneSlate) stay crisp and colorful.
        let basePrimary = isDark
            ? sample.pulsePrimaryRGB
            : sample.pulsePrimaryRGB.mixed(with: sample.t4, by: 0.06)
        let mean = (basePrimary.r + basePrimary.g + basePrimary.b) / 3.0
        let rawChroma = max(basePrimary.r, basePrimary.g, basePrimary.b) - min(basePrimary.r, basePrimary.g, basePrimary.b)
        let targetMinChroma = isDark ? 0.28 : 0.24
        let boost = rawChroma > 0.005 ? max(1.35, min(3.2, targetMinChroma / rawChroma)) : 1.0
        let primaryRGB = AetherSRGB(
            r: min(1.0, max(0.0, mean + (basePrimary.r - mean) * boost)),
            g: min(1.0, max(0.0, mean + (basePrimary.g - mean) * boost)),
            b: min(1.0, max(0.0, mean + (basePrimary.b - mean) * boost))
        )

        let secondaryRGB: AetherSRGB
        let tertiaryRGB: AetherSRGB
        let healthyRGB: AetherSRGB

        switch style {
        case .cashmereSand, .velvetBordeaux, .amberDusk, .champagneSlate, .venetianClay:
            // Warm studies -> Cool Sky/Teal contrast + Indigo third accent.
            secondaryRGB = isDark
                ? AetherSRGB(r: 45.0 / 255.0, g: 212.0 / 255.0, b: 191.0 / 255.0)
                : AetherSRGB(r: 13.0 / 255.0, g: 148.0 / 255.0, b: 136.0 / 255.0)
            tertiaryRGB = isDark
                ? AetherSRGB(r: 129.0 / 255.0, g: 140.0 / 255.0, b: 248.0 / 255.0)
                : AetherSRGB(r: 99.0 / 255.0, g: 102.0 / 255.0, b: 241.0 / 255.0)
            healthyRGB = defaultHealthyRGB
        case .nordicFjord:
            // Cool blue study -> Warm Amber contrast + Coral-Rose third accent.
            secondaryRGB = uploadRGB
            tertiaryRGB = isDark
                ? AetherSRGB(r: 251.0 / 255.0, g: 113.0 / 255.0, b: 133.0 / 255.0)
                : AetherSRGB(r: 225.0 / 255.0, g: 29.0 / 255.0, b: 72.0 / 255.0)
            healthyRGB = defaultHealthyRGB
        case .obsidianPine, .kyotoMatcha:
            // Green-tinted cool studies -> Warm Amber contrast + Coral third + bright Mint healthy.
            secondaryRGB = uploadRGB
            tertiaryRGB = isDark
                ? AetherSRGB(r: 251.0 / 255.0, g: 113.0 / 255.0, b: 133.0 / 255.0)
                : AetherSRGB(r: 225.0 / 255.0, g: 29.0 / 255.0, b: 72.0 / 255.0)
            healthyRGB = isDark
                ? AetherSRGB(r: 74.0 / 255.0, g: 222.0 / 255.0, b: 128.0 / 255.0)
                : AetherSRGB(r: 16.0 / 255.0, g: 185.0 / 255.0, b: 129.0 / 255.0)
        case .smokedIris:
            // Violet study -> Cool Mint-Teal contrast + Warm Amber third accent.
            secondaryRGB = isDark
                ? AetherSRGB(r: 45.0 / 255.0, g: 212.0 / 255.0, b: 191.0 / 255.0)
                : AetherSRGB(r: 13.0 / 255.0, g: 148.0 / 255.0, b: 136.0 / 255.0)
            tertiaryRGB = uploadRGB
            healthyRGB = defaultHealthyRGB
        case .classic, .silverNoir:
            secondaryRGB = downloadRGB
            tertiaryRGB = defaultHealthyRGB
            healthyRGB = defaultHealthyRGB
        }

        return Self(
            downloadRGB: downloadRGB,
            uploadRGB: uploadRGB,
            primaryRGB: primaryRGB,
            secondaryRGB: secondaryRGB,
            tertiaryRGB: tertiaryRGB,
            healthyRGB: healthyRGB,
            cautionRGB: cautionRGB
        )
    }
}

@MainActor
final class AppAtmosphereController: ObservableObject {
    static let shared: AppAtmosphereController = {
        let instance = AppAtmosphereController(defaults: .standard, isSharedInstance: true)
        return instance
    }()

    nonisolated static let storageKey = "AetherRouteAtmosphereStyle"
    nonisolated static let intensityStorageKey = "AetherRouteAtmosphereIntensity"
    nonisolated static let motionStorageKey = "AetherRouteAtmosphereMotionEnabled"
    nonisolated static let intensityRange: ClosedRange<Double> = 0.0...1.0
    nonisolated static let defaultIntensity: Double = 0.78
    nonisolated static let defaultMotionEnabled: Bool = true

    @Published private(set) var style: AppAtmosphereStyle
    @Published private(set) var intensity: Double
    @Published private(set) var isMotionEnabled: Bool

    private let defaults: UserDefaults
    private let isSharedInstance: Bool

    init(defaults: UserDefaults = .standard, isSharedInstance: Bool = false) {
        self.defaults = defaults
        self.isSharedInstance = isSharedInstance

        var resolvedStyle = AppAtmosphereStyle.defaultStyle
        var shouldPersistStyle = false
        if let rawStyle = defaults.string(forKey: Self.storageKey) {
            if let decoded = AppAtmosphereStyle.decode(rawValue: rawStyle) {
                resolvedStyle = decoded
                if rawStyle != decoded.rawValue {
                    shouldPersistStyle = true
                }
            } else {
                shouldPersistStyle = true
            }
        }

        var resolvedIntensity = Self.defaultIntensity
        if let rawObj = defaults.object(forKey: Self.intensityStorageKey) {
            if let num = rawObj as? Double, num.isFinite {
                resolvedIntensity = Self.clampedIntensity(num)
            } else if let num = rawObj as? NSNumber {
                let d = num.doubleValue
                resolvedIntensity = d.isFinite ? Self.clampedIntensity(d) : Self.defaultIntensity
            }
        }

        var resolvedMotion = Self.defaultMotionEnabled
        if let rawMotion = defaults.object(forKey: Self.motionStorageKey) as? Bool {
            resolvedMotion = rawMotion
        }

#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        if isSharedInstance {
            let env = ProcessInfo.processInfo.environment
            if env["AETHERROUTE_UI_REVIEW"] != nil {
                resolvedStyle = AppAtmosphereStyle.defaultStyle
                resolvedIntensity = Self.defaultIntensity
                resolvedMotion = Self.defaultMotionEnabled
                shouldPersistStyle = false
            }
            if let envStyle = env["AETHERROUTE_UI_REVIEW_ATMOSPHERE"] ?? env["AETHERROUTE_UI_REVIEW_COLOR_STUDY"],
               let decoded = AppAtmosphereStyle.decode(rawValue: envStyle) {
                resolvedStyle = decoded
                shouldPersistStyle = false
            }
            if let envPos = env["AETHERROUTE_UI_REVIEW_ATMOSPHERE_INTENSITY"] ?? env["AETHERROUTE_UI_REVIEW_COLOR_POSITION"],
               let parsed = Double(envPos), parsed.isFinite {
                resolvedIntensity = Self.clampedIntensity(parsed)
            }
        }
#endif

        self.style = resolvedStyle
        self.intensity = resolvedIntensity
        self.isMotionEnabled = resolvedMotion

        if shouldPersistStyle {
            defaults.set(resolvedStyle.rawValue, forKey: Self.storageKey)
        }
        if isSharedInstance {
            AetherColorStudyRuntimeState.current = AetherColorStudySnapshot(
                style: resolvedStyle,
                position: resolvedIntensity,
                isMotionEnabled: resolvedMotion
            )
        }
    }

    var snapshot: AetherColorStudySnapshot {
        AetherColorStudySnapshot(style: style, position: intensity, isMotionEnabled: isMotionEnabled)
    }

    var phase: AppColorStudySpectrumPhase {
        AppColorStudySpectrumPhase.phase(for: intensity)
    }

    var isDefault: Bool {
        style == AppAtmosphereStyle.defaultStyle
            && abs(intensity - Self.defaultIntensity) < 0.005
            && isMotionEnabled == Self.defaultMotionEnabled
    }

    private var skipsDefaultsPersistenceInReview: Bool {
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        return isSharedInstance && ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW"] != nil
#else
        return false
#endif
    }

    func select(_ newStyle: AppAtmosphereStyle) {
        if style != newStyle {
            style = newStyle
        }
        if !skipsDefaultsPersistenceInReview {
            defaults.set(newStyle.rawValue, forKey: Self.storageKey)
        }
        syncRuntimeStateIfNeeded()
    }

    func setIntensity(_ value: Double) {
        let clamped = Self.clampedIntensity(value)
        if abs(intensity - clamped) > 0.0005 {
            intensity = clamped
        }
        if !skipsDefaultsPersistenceInReview {
            defaults.set(clamped, forKey: Self.intensityStorageKey)
        }
        syncRuntimeStateIfNeeded()
    }

    func setMotionEnabled(_ enabled: Bool) {
        if isMotionEnabled != enabled {
            isMotionEnabled = enabled
        }
        if !skipsDefaultsPersistenceInReview {
            defaults.set(enabled, forKey: Self.motionStorageKey)
        }
        syncRuntimeStateIfNeeded()
    }

    func selectPhase(_ phase: AppColorStudySpectrumPhase) {
        setIntensity(phase.presetPosition)
    }

    func resetToDefault() {
        select(AppAtmosphereStyle.defaultStyle)
        setIntensity(Self.defaultIntensity)
        setMotionEnabled(Self.defaultMotionEnabled)
    }

    private func syncRuntimeStateIfNeeded() {
        guard isSharedInstance else { return }
        AetherColorStudyRuntimeState.current = snapshot
        AppWindowTransparencyController.shared.refreshColorStudyWindowSurfaces()
    }

    nonisolated static func clampedIntensity(_ value: Double) -> Double {
        guard value.isFinite else { return defaultIntensity }
        return min(max(value, intensityRange.lowerBound), intensityRange.upperBound)
    }
}
