import AppKit
import Combine
import Foundation
import SwiftUI

/// Pre-validated SF Symbols available for menu bar customization.
/// Every case provides paired symbols: an outline glyph for disconnected
/// and a solid fill glyph for connected.
enum AppMenuBarIconOption: String, CaseIterable, Identifiable {
    // Default
    case paperplane
    // Nature & Celestial
    case bolt
    case star
    case heart
    case flame
    case sparkles
    case leaf
    case drop
    case snowflake
    case sun
    case moon
    case cloud
    case mountain
    // Geometry & Patterns
    case circle
    case square
    case triangle
    case diamond
    case hexagon
    case seal
    case halfMoon
    case honeycomb
    case infinity
    // Geek & Hardware
    case command
    case cpu
    case memorychip
    case gauge
    case fanblades
    case gearshape
    case terminal
    case waveform
    case magicWand
    case key
    case crown
    // Lifestyle & Mascot
    case gamecontroller
    case headphones
    case musicNote
    case pawprint
    case cat
    case hare
    case tortoise
    case ellipsis

    var id: String { rawValue }

    var unconnectedSymbol: String {
        switch self {
        case .paperplane: "paperplane"
        case .bolt: "bolt"
        case .star: "star"
        case .heart: "heart"
        case .flame: "flame"
        case .sparkles: "sparkle"
        case .leaf: "leaf"
        case .drop: "drop"
        case .snowflake: "snowflake"
        case .sun: "sun.max"
        case .moon: "moon"
        case .cloud: "cloud"
        case .mountain: "mountain.2"
        case .circle: "circle"
        case .square: "square"
        case .triangle: "triangle"
        case .diamond: "diamond"
        case .hexagon: "hexagon"
        case .seal: "seal"
        case .halfMoon: "circle.lefthalf.filled"
        case .honeycomb: "circle.hexagongrid"
        case .infinity: "infinity"
        case .command: "command"
        case .cpu: "cpu"
        case .memorychip: "memorychip"
        case .gauge: "gauge.with.needle"
        case .fanblades: "fanblades"
        case .gearshape: "gearshape"
        case .terminal: "terminal"
        case .waveform: "waveform"
        case .magicWand: "wand.and.stars"
        case .key: "key"
        case .crown: "crown"
        case .gamecontroller: "gamecontroller"
        case .headphones: "headphones"
        case .musicNote: "music.note"
        case .pawprint: "pawprint"
        case .cat: "cat"
        case .hare: "hare"
        case .tortoise: "tortoise"
        case .ellipsis: "ellipsis.circle"
        }
    }

    var connectedSymbol: String {
        switch self {
        case .paperplane: "paperplane.fill"
        case .bolt: "bolt.fill"
        case .star: "star.fill"
        case .heart: "heart.fill"
        case .flame: "flame.fill"
        case .sparkles: "sparkles"
        case .leaf: "leaf.fill"
        case .drop: "drop.fill"
        case .snowflake: "snowflake.circle.fill"
        case .sun: "sun.max.fill"
        case .moon: "moon.fill"
        case .cloud: "cloud.fill"
        case .mountain: "mountain.2.fill"
        case .circle: "circle.fill"
        case .square: "square.fill"
        case .triangle: "triangle.fill"
        case .diamond: "diamond.fill"
        case .hexagon: "hexagon.fill"
        case .seal: "seal.fill"
        case .halfMoon: "circle.inset.filled"
        case .honeycomb: "circle.hexagongrid.fill"
        case .infinity: "infinity.circle.fill"
        case .command: "command.circle.fill"
        case .cpu: "cpu.fill"
        case .memorychip: "memorychip.fill"
        case .gauge: "gauge.with.needle.fill"
        case .fanblades: "fanblades.fill"
        case .gearshape: "gearshape.fill"
        case .terminal: "terminal.fill"
        case .waveform: "waveform.circle.fill"
        case .magicWand: "wand.and.stars.inverse"
        case .key: "key.fill"
        case .crown: "crown.fill"
        case .gamecontroller: "gamecontroller.fill"
        case .headphones: "headphones.circle.fill"
        case .musicNote: "music.quarternote.3"
        case .pawprint: "pawprint.fill"
        case .cat: "cat.fill"
        case .hare: "hare.fill"
        case .tortoise: "tortoise.fill"
        case .ellipsis: "ellipsis.circle.fill"
        }
    }

    var localizedTitle: String {
        switch self {
        case .paperplane: AppLocalization.string("Paperplane (Default)")
        case .bolt: AppLocalization.string("Lightning")
        case .star: AppLocalization.string("Star")
        case .heart: AppLocalization.string("Heart")
        case .flame: AppLocalization.string("Flame")
        case .sparkles: AppLocalization.string("Sparkles")
        case .leaf: AppLocalization.string("Leaf")
        case .drop: AppLocalization.string("Drop")
        case .snowflake: AppLocalization.string("Snowflake")
        case .sun: AppLocalization.string("Sun")
        case .moon: AppLocalization.string("Moon")
        case .cloud: AppLocalization.string("Cloud")
        case .mountain: AppLocalization.string("Mountain")
        case .circle: AppLocalization.string("Circle")
        case .square: AppLocalization.string("Square")
        case .triangle: AppLocalization.string("Triangle")
        case .diamond: AppLocalization.string("Diamond")
        case .hexagon: AppLocalization.string("Hexagon")
        case .seal: AppLocalization.string("Seal")
        case .halfMoon: AppLocalization.string("Half Moon")
        case .honeycomb: AppLocalization.string("Honeycomb")
        case .infinity: AppLocalization.string("Infinity")
        case .command: AppLocalization.string("Command")
        case .cpu: AppLocalization.string("CPU")
        case .memorychip: AppLocalization.string("Memory")
        case .gauge: AppLocalization.string("Gauge")
        case .fanblades: AppLocalization.string("Fan")
        case .gearshape: AppLocalization.string("Gear")
        case .terminal: AppLocalization.string("Terminal")
        case .waveform: AppLocalization.string("Waveform")
        case .magicWand: AppLocalization.string("Magic Wand")
        case .key: AppLocalization.string("Key")
        case .crown: AppLocalization.string("Crown")
        case .gamecontroller: AppLocalization.string("Gamepad")
        case .headphones: AppLocalization.string("Headphones")
        case .musicNote: AppLocalization.string("Music")
        case .pawprint: AppLocalization.string("Paw")
        case .cat: AppLocalization.string("Cat")
        case .hare: AppLocalization.string("Rabbit")
        case .tortoise: AppLocalization.string("Turtle")
        case .ellipsis: AppLocalization.string("Ellipsis")
        }
    }

    func symbol(isConnected: Bool) -> String {
        isConnected ? connectedSymbol : unconnectedSymbol
    }

    /// Returns the SF Symbol name tuned for in-app filled circular/squircle containers
    /// (sidebar brand badge, overview hero medallion, menu bar popover medallion).
    /// Strips `.circle` / `.circle.fill` outer wrappers so glyphs never render as a
    /// double-circle white coin inside colored status medallions.
    func inAppSymbol(isConnected: Bool) -> String {
        switch self {
        case .snowflake:
            "snowflake"
        case .infinity:
            "infinity"
        case .command:
            "command"
        case .waveform:
            "waveform"
        case .headphones:
            "headphones"
        case .ellipsis:
            "ellipsis"
        case .circle:
            isConnected ? "circle.inset.filled" : "circle"
        case .halfMoon:
            isConnected ? "circle.righthalf.filled" : "circle.lefthalf.filled"
        default:
            symbol(isConnected: isConnected)
        }
    }

    /// Per-glyph optical scale multiplier (applied on top of container base factor)
    /// so all 41 SF Symbols maintain balanced visual weight with zero edge clipping
    /// across 28pt sidebar tiles, 40pt popover medallions, and 48–64pt hero medallions.
    var opticalScale: CGFloat {
        switch self {
        // Ultra-wide glyphs (AR ~1.96–2.11)
        case .mountain: 0.68
        case .tortoise: 0.72
        case .infinity: 0.84
        // Wide mascots & hardware (AR ~1.17–1.56)
        case .hare: 0.74
        case .cat: 0.78
        case .gamecontroller: 0.80
        case .crown: 0.84
        case .cloud: 0.86
        // Tall / narrow glyphs (AR ~0.54–0.70)
        case .key: 0.82
        case .bolt: 0.88
        case .musicNote: 0.90
        // Heavy solid-mass shapes
        case .square: 0.88
        case .terminal: 0.88
        case .memorychip: 0.88
        case .diamond: 0.90
        case .hexagon: 0.90
        // Thin-ink / fine-detail glyphs
        case .magicWand: 0.92
        case .sparkles: 0.94
        case .sun: 0.94
        case .honeycomb: 0.94
        // Compact / balanced glyphs
        case .paperplane: 0.94
        case .star: 0.94
        case .heart: 0.94
        case .flame: 0.94
        case .leaf: 0.94
        case .drop: 0.94
        case .snowflake: 0.92
        case .moon: 0.94
        case .circle: 0.94
        case .triangle: 0.92
        case .seal: 0.92
        case .halfMoon: 0.94
        case .command: 0.92
        case .cpu: 0.92
        case .gauge: 0.94
        case .fanblades: 0.92
        case .gearshape: 0.94
        case .waveform: 0.94
        case .headphones: 0.92
        case .pawprint: 0.92
        case .ellipsis: 0.96
        }
    }

    /// Normalized optical center-of-mass nudge (fraction of container diameter;
    /// positive width moves right, positive height moves down in SwiftUI).
    var opticalOffset: CGSize {
        switch self {
        case .paperplane: CGSize(width: -0.02, height: 0.02)
        case .mountain: CGSize(width: 0, height: -0.02)
        case .tortoise: CGSize(width: 0.01, height: 0)
        case .hare: CGSize(width: 0, height: -0.01)
        case .crown: CGSize(width: 0, height: -0.015)
        case .cloud: CGSize(width: 0, height: -0.01)
        case .key: CGSize(width: 0, height: 0.015)
        case .musicNote: CGSize(width: -0.01, height: -0.02)
        case .triangle: CGSize(width: 0, height: -0.025)
        case .heart: CGSize(width: 0, height: 0.015)
        case .moon: CGSize(width: 0.015, height: -0.015)
        case .star: CGSize(width: 0, height: -0.015)
        default: .zero
        }
    }

    /// Returns the optical SF Symbol font weight for in-app containers.
    /// - Bare unwrapped symbols (which share one glyph across states) differentiate
    ///   connected vs disconnected via `.bold` vs `.medium`.
    /// - Fine-detail thin-ink symbols lock to `.bold` at compact sizes (`<= 28pt`)
    ///   so intricate strokes stay crisp in the sidebar brand tile.
    func inAppSymbolWeight(isConnected: Bool, containerSize: CGFloat) -> Font.Weight {
        switch self {
        case .snowflake, .infinity, .command, .waveform, .headphones, .ellipsis:
            return isConnected ? .bold : .medium
        case .magicWand, .sparkles, .sun, .honeycomb:
            if containerSize <= 28 {
                return .bold
            }
            return isConnected ? .semibold : .medium
        default:
            return isConnected ? .semibold : .medium
        }
    }
}

@MainActor
final class AppMenuBarIconController: ObservableObject {
    static let shared = AppMenuBarIconController()
    static let storageKey = "AetherRouteMenuBarIcon"
    static let syncInAppIconsStorageKey = "AetherRouteSyncInAppIcons"

    @Published private(set) var currentIcon: AppMenuBarIconOption
    @Published private(set) var syncInAppIcons: Bool
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let raw = defaults.string(forKey: Self.storageKey),
           let option = AppMenuBarIconOption(rawValue: raw) {
            self.currentIcon = option
        } else {
            self.currentIcon = .paperplane
        }
        if let storedSync = defaults.object(forKey: Self.syncInAppIconsStorageKey) as? Bool {
            self.syncInAppIcons = storedSync
        } else {
            self.syncInAppIcons = true
        }
    }

    func select(_ icon: AppMenuBarIconOption) {
        guard currentIcon != icon else { return }
        currentIcon = icon
        defaults.set(icon.rawValue, forKey: Self.storageKey)
    }

    func setSyncInAppIcons(_ enabled: Bool) {
        guard syncInAppIcons != enabled else { return }
        syncInAppIcons = enabled
        defaults.set(enabled, forKey: Self.syncInAppIconsStorageKey)
    }

    func currentSymbol(isConnected: Bool) -> String {
        currentIcon.symbol(isConnected: isConnected)
    }

    func inAppSymbol(isConnected: Bool) -> String {
        currentIcon.inAppSymbol(isConnected: isConnected)
    }

    func menuBarImage(isConnected: Bool, hasUpdate: Bool = false) -> NSImage {
        let symbol = currentSymbol(isConnected: isConnected)
        return MenuBarBadgedIcon.image(symbol: symbol, hasUpdate: hasUpdate)
    }
}

/// Generates standardized, uniform-sized, pixel-aligned crisp menu bar status item images.
enum MenuBarBadgedIcon {
    /// Standard canvas size for menu bar icon (width: 18, height: 18) ensuring identical footprint.
    static let standardCanvasSize = NSSize(width: 18, height: 18)
    /// Canvas with notification badge dot (width: 22, height: 18).
    static let badgedCanvasSize = NSSize(width: 22, height: 18)

    private struct BadgedIconKey: Hashable {
        let symbol: String
        let hasUpdate: Bool
    }

    private final class BoundedIconCache: @unchecked Sendable {
        private let lock = NSLock()
        private let capacity = 8
        private var entries: [BadgedIconKey: NSImage] = [:]
        private var order: [BadgedIconKey] = []

        func get(_ key: BadgedIconKey) -> NSImage? {
            lock.lock()
            defer { lock.unlock() }
            return entries[key]
        }

        func set(_ image: NSImage, for key: BadgedIconKey) {
            lock.lock()
            defer { lock.unlock() }
            entries[key] = image
            if let index = order.firstIndex(of: key) {
                order.remove(at: index)
            }
            order.append(key)
            while order.count > capacity {
                let evicted = order.removeFirst()
                entries.removeValue(forKey: evicted)
            }
        }
    }

    private static let cache = BoundedIconCache()

    static func image(symbol: String, hasUpdate: Bool = true) -> NSImage {
        let key = BadgedIconKey(symbol: symbol, hasUpdate: hasUpdate)
        if let cached = cache.get(key) {
            return cached
        }

        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        guard let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        else {
            return NSImage(size: hasUpdate ? badgedCanvasSize : standardCanvasSize)
        }

        let canvas = hasUpdate ? badgedCanvasSize : standardCanvasSize
        let maxGlyphWidth: CGFloat = hasUpdate ? 16.0 : 17.0
        let maxGlyphHeight: CGFloat = 15.0

        let widthRatio = maxGlyphWidth / glyph.size.width
        let heightRatio = maxGlyphHeight / glyph.size.height
        let scale = min(widthRatio, heightRatio, 1.0)

        let drawWidth = round(glyph.size.width * scale)
        let drawHeight = round(glyph.size.height * scale)

        let iconAreaWidth: CGFloat = hasUpdate ? 17.0 : canvas.width
        let drawX = round((iconAreaWidth - drawWidth) / 2.0)
        let drawY = round((canvas.height - drawHeight) / 2.0)
        let drawRect = NSRect(x: drawX, y: drawY, width: drawWidth, height: drawHeight)

        let image = NSImage(size: canvas, flipped: false) { _ in
            guard let context = NSGraphicsContext.current else { return false }
            context.imageInterpolation = .high

            if hasUpdate {
                // Isolate sourceAtop/clear compositing from any underlying canvas background
                // and render the high-contrast red dot in concrete sRGB regardless of Accent Color.
                context.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
                glyph.draw(in: drawRect)
                NSColor.labelColor.set()
                drawRect.fill(using: .sourceAtop)

                // High-contrast red update dot with thin transparent gap around it
                let dotSize: CGFloat = 5.0
                let dotX = canvas.width - dotSize - 0.5
                let dotY = canvas.height - dotSize - 1.0
                let dotRect = NSRect(x: dotX, y: dotY, width: dotSize, height: dotSize)

                context.compositingOperation = .clear
                NSBezierPath(ovalIn: dotRect.insetBy(dx: -1.0, dy: -1.0)).fill()

                context.compositingOperation = .sourceOver
                let badgeColor = NSColor.systemRed.usingColorSpace(.sRGB) ?? NSColor.systemRed
                badgeColor.set()
                NSBezierPath(ovalIn: dotRect).fill()
                context.cgContext.endTransparencyLayer()
            } else {
                // Pure template: drawn directly, AppKit applies system vector template caching & vibrancy
                glyph.draw(in: drawRect)
            }
            return true
        }

        image.isTemplate = !hasUpdate
        cache.set(image, for: key)
        return image
    }
}

