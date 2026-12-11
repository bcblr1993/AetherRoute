import Combine
import Foundation
import SwiftUI

/// Ambient window atmosphere styles available in General -> Appearance.
/// Default is `.none` (clean canvas with zero ambient effect overlay); users can
/// freely enable any of the 7 optical styles (including `.winter` 1:1 Antigravity
/// snow dust, bottom snowbank ridge, and corner frost crystal filigree).
enum AppAtmosphereStyle: String, CaseIterable, Identifiable, Sendable {
    case winter
    case prism
    case caustics
    case aurora
    case rain
    case aether
    case amber
    case none

    static let defaultStyle: AppAtmosphereStyle = .none

    var id: String { rawValue }

    var isVisible: Bool { self != .none }

    static func decode(rawValue: String) -> AppAtmosphereStyle? {
        if rawValue == "firefly" {
            return .amber
        }
        return AppAtmosphereStyle(rawValue: rawValue)
    }

    var symbolName: String {
        switch self {
        case .winter: "snowflake"
        case .prism: "diamond"
        case .caustics: "drop.halffull"
        case .aurora: "sparkles"
        case .rain: "cloud.drizzle"
        case .aether: "dot.radiowaves.left.and.right"
        case .amber: "sun.max"
        case .none: "circle.slash"
        }
    }

    var localizedTitle: String {
        switch self {
        case .winter: AppLocalization.string("Winter Snow")
        case .prism: AppLocalization.string("Prism Glass")
        case .caustics: AppLocalization.string("Liquid Ripple")
        case .aurora: AppLocalization.string("Silk Aurora")
        case .rain: AppLocalization.string("Glass Rain")
        case .aether: AppLocalization.string("Orbital Pulse")
        case .amber: AppLocalization.string("Warm Amber")
        case .none: AppLocalization.string("Off")
        }
    }

    var localizedSubtitle: String {
        switch self {
        case .winter: AppLocalization.string("Pale-blue snow dust, bottom drift ridge, and corner frost needles")
        case .prism: AppLocalization.string("Chromatic glass bevels, sweeping refractive rays, and diamond light glints")
        case .caustics: AppLocalization.string("Liquid glass meniscus, expanding ripple rings, and rising micro-bubbles")
        case .aurora: AppLocalization.string("Luminous silk aurora ribbons, glowing ridge edges, and polar starlight")
        case .rain: AppLocalization.string("Fine oblique glass rain streaks, subtle sill ripples, and corner dew beads")
        case .aether: AppLocalization.string("Delicate orbital guide arcs, telemetry comet pulses, and optical corner dials")
        case .amber: AppLocalization.string("Warm champagne depth bokeh, soft golden edge sheen, and fine dust filigree")
        case .none: AppLocalization.string("Pure clean canvas without ambient backdrop effects")
        }
    }
}

@MainActor
final class AppAtmosphereController: ObservableObject {
    static let shared = AppAtmosphereController()
    static let storageKey = "AetherRouteAtmosphereStyle"
    static let intensityStorageKey = "AetherRouteAtmosphereIntensity"
    static let intensityRange: ClosedRange<Double> = 0.35...1.0

    @Published private(set) var style: AppAtmosphereStyle
    @Published private(set) var intensity: Double
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let loadedIntensity: Double
        if let raw = defaults.object(forKey: Self.intensityStorageKey) as? Double, raw.isFinite {
            loadedIntensity = Self.clampedIntensity(raw)
        } else {
            loadedIntensity = 1.0
        }
        self.intensity = loadedIntensity
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        if let envStyle = ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_ATMOSPHERE"]
            .flatMap(AppAtmosphereStyle.decode(rawValue:)) {
            self.style = envStyle
            return
        }
#endif
        self.style = defaults.string(forKey: Self.storageKey)
            .flatMap(AppAtmosphereStyle.decode(rawValue:)) ?? .defaultStyle
    }

    func select(_ style: AppAtmosphereStyle) {
        guard self.style != style else { return }
        self.style = style
        defaults.set(style.rawValue, forKey: Self.storageKey)
    }

    func setIntensity(_ value: Double) {
        let clamped = Self.clampedIntensity(value)
        guard abs(self.intensity - clamped) > 0.001 else { return }
        self.intensity = clamped
        defaults.set(clamped, forKey: Self.intensityStorageKey)
    }

    private static func clampedIntensity(_ value: Double) -> Double {
        guard value.isFinite else { return 1.0 }
        return min(max(value, intensityRange.lowerBound), intensityRange.upperBound)
    }
}
