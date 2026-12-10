import AppKit
import Combine
import Foundation
import SwiftUI

enum AppAppearancePreference: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: Self { self }

    var appearanceName: NSAppearance.Name? {
        switch self {
        case .system: nil
        case .light: .aqua
        case .dark: .darkAqua
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

@MainActor
final class AppAppearanceController: ObservableObject {
    static let shared = AppAppearanceController()

    private static let storageKey = "AetherRouteAppearance"
    @Published private(set) var preference: AppAppearancePreference
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preference = defaults.string(forKey: Self.storageKey)
            .flatMap(AppAppearancePreference.init(rawValue:)) ?? .system
        apply()
    }

    var resolvedNSAppearance: NSAppearance? {
        preference.appearanceName.flatMap(NSAppearance.init(named:))
    }

    func select(_ preference: AppAppearancePreference) {
        guard self.preference != preference else { return }
        self.preference = preference
        defaults.set(preference.rawValue, forKey: Self.storageKey)
        apply()
    }

    func apply(to window: NSWindow) {
        window.appearance = resolvedNSAppearance
    }

    private func apply() {
        // App-wide appearance also covers Settings, sheets, title bars,
        // the menu-bar popover, and detached panels. nil restores live system
        // appearance changes.
        let resolved = resolvedNSAppearance
        NSApplication.shared.appearance = resolved
        for window in NSApplication.shared.windows {
            let className = String(describing: type(of: window))
            if className.contains("StatusBar") { continue }
            window.appearance = resolved
        }
    }
}
