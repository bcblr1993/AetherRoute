import Combine
import Foundation
import SwiftUI

/// v4.0 Unified Smoked-Slate & Gallery-Silver Design System:
/// All legacy decorative window wallpaper themes (`winter`, `prism`, `caustics`, `aurora`,
/// `rain`, `aether`, `amber`) have been retired in favor of a single pure architectural
/// glass canvas. Legacy stored UserDefaults values automatically normalize to `.none`.
enum AppAtmosphereStyle: String, CaseIterable, Identifiable, Sendable {
    case none

    static let defaultStyle: AppAtmosphereStyle = .none

    var id: String { rawValue }

    var isVisible: Bool { false }

    static func decode(rawValue: String) -> AppAtmosphereStyle? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return AppAtmosphereStyle.none
    }

    var symbolName: String { "circle.slash" }

    var localizedTitle: String { AppLocalization.string("Off") }

    var localizedSubtitle: String {
        AppLocalization.string("Pure clean canvas without ambient backdrop effects")
    }
}

@MainActor
final class AppAtmosphereController: ObservableObject {
    static let shared = AppAtmosphereController()
    static let storageKey = "AetherRouteAtmosphereStyle"
    static let intensityStorageKey = "AetherRouteAtmosphereIntensity"
    static let intensityRange: ClosedRange<Double> = 0.35...1.0

    @Published private(set) var style: AppAtmosphereStyle = .none
    @Published private(set) var intensity: Double
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let raw = defaults.object(forKey: Self.intensityStorageKey) as? Double, raw.isFinite {
            self.intensity = Self.clampedIntensity(raw)
        } else {
            self.intensity = 1.0
        }
        self.style = .none
        if defaults.string(forKey: Self.storageKey) != AppAtmosphereStyle.none.rawValue {
            defaults.set(AppAtmosphereStyle.none.rawValue, forKey: Self.storageKey)
        }
    }

    func select(_ style: AppAtmosphereStyle) {
        self.style = .none
        defaults.set(AppAtmosphereStyle.none.rawValue, forKey: Self.storageKey)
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
