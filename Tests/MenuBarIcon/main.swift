import AppKit
import Foundation
import SwiftUI

enum AppLocalization {
    static func string(_ value: String) -> String { value }
}

@MainActor
private func rasterizeIcon(_ image: NSImage) -> NSBitmapImageRep {
    let pixels = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(image.size.width * 2),
        pixelsHigh: Int(image.size.height * 2),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    pixels.size = image.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: pixels)!
    NSGraphicsContext.current!.cgContext.clear(CGRect(origin: .zero, size: image.size))
    image.draw(in: NSRect(origin: .zero, size: image.size), from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    return pixels
}

private func differingPixelCount(_ lhs: NSBitmapImageRep, _ rhs: NSBitmapImageRep) -> Int {
    precondition(lhs.pixelsWide == rhs.pixelsWide && lhs.pixelsHigh == rhs.pixelsHigh)
    var diff = 0
    for y in 0..<lhs.pixelsHigh {
        for x in 0..<lhs.pixelsWide {
            let lc = lhs.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
            let rc = rhs.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
            if abs(lc.alphaComponent - rc.alphaComponent) > 0.05
                || abs(lc.redComponent - rc.redComponent) > 0.05
                || abs(lc.greenComponent - rc.greenComponent) > 0.05
                || abs(lc.blueComponent - rc.blueComponent) > 0.05 {
                diff += 1
            }
        }
    }
    return diff
}

private func countRedBadgePixels(_ rep: NSBitmapImageRep) -> Int {
    var count = 0
    for y in 0..<rep.pixelsHigh {
        for x in 0..<rep.pixelsWide {
            let c = rep.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
            if c.alphaComponent > 0.8 && c.redComponent > 0.75 && c.greenComponent < 0.45 && c.blueComponent < 0.45 {
                count += 1
            }
        }
    }
    return count
}

@main struct MenuBarIconTests {
    @MainActor
    static func main() {
        NSApplication.shared.finishLaunching()
        print("Running menu bar icon tests...")

        // 1. Verify all 41 icon options and their SF Symbols in AppKit
        let allCases = AppMenuBarIconOption.allCases
        precondition(allCases.count == 41, "Expected exactly 41 menu bar icon options, got \(allCases.count)")

        for option in allCases {
            let unconnected = option.unconnectedSymbol
            let connected = option.connectedSymbol
            precondition(!unconnected.isEmpty, "\(option.rawValue) unconnectedSymbol must not be empty")
            precondition(!connected.isEmpty, "\(option.rawValue) connectedSymbol must not be empty")
            precondition(unconnected != connected, "\(option.rawValue) must have distinct unconnected and connected symbols (both were '\(unconnected)')")

            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            guard let unImg = NSImage(systemSymbolName: unconnected, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else {
                fatalError("Missing system symbol for unconnected: \(unconnected) (option: \(option.rawValue))")
            }
            precondition(unImg.size.width > 0 && unImg.size.height > 0)

            guard let connImg = NSImage(systemSymbolName: connected, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else {
                fatalError("Missing system symbol for connected: \(connected) (option: \(option.rawValue))")
            }
            precondition(connImg.size.width > 0 && connImg.size.height > 0)

            precondition(option.symbol(isConnected: false) == unconnected)
            precondition(option.symbol(isConnected: true) == connected)
            precondition(!option.localizedTitle.isEmpty, "\(option.rawValue) localized title must not be empty")
        }

        // 2. Verify MenuBarBadgedIcon generation, dual-state pixel distinction, and red badge rendering
        for option in allCases {
            let unconnectedImage = MenuBarBadgedIcon.image(symbol: option.unconnectedSymbol, hasUpdate: false)
            let standardImage = MenuBarBadgedIcon.image(symbol: option.connectedSymbol, hasUpdate: false)
            precondition(unconnectedImage.size == MenuBarBadgedIcon.standardCanvasSize, "Unconnected image size must be \(MenuBarBadgedIcon.standardCanvasSize), got \(unconnectedImage.size) for \(option.unconnectedSymbol)")
            precondition(standardImage.size == MenuBarBadgedIcon.standardCanvasSize, "Standard image size must be \(MenuBarBadgedIcon.standardCanvasSize), got \(standardImage.size) for \(option.connectedSymbol)")
            precondition(unconnectedImage.isTemplate && standardImage.isTemplate, "Standard images must be templates for vector sharpness")

            let unRep = rasterizeIcon(unconnectedImage)
            let connRep = rasterizeIcon(standardImage)
            let diffPixels = differingPixelCount(unRep, connRep)
            precondition(diffPixels > 0, "\(option.rawValue) (\(option.unconnectedSymbol) vs \(option.connectedSymbol)) must produce distinct rasterized pixels")

            let badgedImage = MenuBarBadgedIcon.image(symbol: option.connectedSymbol, hasUpdate: true)
            precondition(badgedImage.size == MenuBarBadgedIcon.badgedCanvasSize, "Badged image size must be \(MenuBarBadgedIcon.badgedCanvasSize), got \(badgedImage.size) for \(option.connectedSymbol)")
            precondition(!badgedImage.isTemplate, "Badged image must not be a template to display the colored update dot")
        }

        for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
            NSAppearance(named: appearanceName)!.performAsCurrentDrawingAppearance {
                let noBadgeRep = rasterizeIcon(MenuBarBadgedIcon.image(symbol: "paperplane.fill", hasUpdate: false))
                precondition(countRedBadgePixels(noBadgeRep) == 0, "Unbadged icon must not contain red badge pixels")

                let badgedRep = rasterizeIcon(MenuBarBadgedIcon.image(symbol: "paperplane.fill", hasUpdate: true))
                let redPixels = countRedBadgePixels(badgedRep)
                precondition(redPixels >= 15, "Badged icon must render a distinct red update dot in \(appearanceName.rawValue) (got \(redPixels) red pixels)")
            }
        }

        // 3. Verify AppMenuBarIconController persistence and fallback isolation
        let suiteName = "com.aetherroute.test.menubaricon.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer {
            testDefaults.removePersistentDomain(forName: suiteName)
            let plistURL = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Preferences/\(suiteName).plist")
            try? FileManager.default.removeItem(at: plistURL)
        }

        // Test default value
        let controller = AppMenuBarIconController(defaults: testDefaults)
        precondition(controller.currentIcon == .paperplane, "Default icon must be .paperplane")
        precondition(controller.currentSymbol(isConnected: false) == "paperplane")
        precondition(controller.currentSymbol(isConnected: true) == "paperplane.fill")

        // Test switching to flame
        controller.select(.flame)
        precondition(controller.currentIcon == .flame)
        precondition(testDefaults.string(forKey: AppMenuBarIconController.storageKey) == "flame")
        precondition(controller.currentSymbol(isConnected: false) == "flame")
        precondition(controller.currentSymbol(isConnected: true) == "flame.fill")

        // Test switching to cpu
        controller.select(.cpu)
        precondition(controller.currentIcon == .cpu)
        precondition(testDefaults.string(forKey: AppMenuBarIconController.storageKey) == "cpu")
        precondition(controller.currentSymbol(isConnected: false) == "cpu")
        precondition(controller.currentSymbol(isConnected: true) == "cpu.fill")

        // Test fallback on corrupt / unknown key
        testDefaults.set("unknown_corrupted_symbol_key", forKey: AppMenuBarIconController.storageKey)
        let restoredController = AppMenuBarIconController(defaults: testDefaults)
        precondition(restoredController.currentIcon == .paperplane, "Corrupt key must safely fall back to .paperplane")

        print("Menu bar icon tests passed: 41 paired SF Symbols verified, badge rendering passed, persistence and safe fallback verified.")
    }
}
