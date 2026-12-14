import AppKit
import Combine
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

private func nsFontWeight(from weight: Font.Weight) -> NSFont.Weight {
    switch weight {
    case .ultraLight: .ultraLight
    case .thin: .thin
    case .light: .light
    case .regular: .regular
    case .medium: .medium
    case .semibold: .semibold
    case .bold: .bold
    case .heavy: .heavy
    case .black: .black
    default: .semibold
    }
}

private struct GlyphOpticalMetrics {
    let radialCoverage: CGFloat
    let bboxCoverage: CGFloat
    let touchesEdge: Bool
    let inkWidth: CGFloat
    let inkHeight: CGFloat
    let inkPixelCount: Int
}

@MainActor
private func measureInAppGlyphOpticalMetrics(
    symbol: String,
    pointSize: CGFloat,
    weight: Font.Weight,
    opticalOffset: CGSize,
    containerSize: CGFloat
) -> GlyphOpticalMetrics {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: nsFontWeight(from: weight))
    guard let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(config) else {
        fatalError("Missing system symbol for in-app rendering: \(symbol)")
    }

    let scale = 2
    let pixelsWide = Int(round(containerSize)) * scale
    let pixelsHigh = Int(round(containerSize)) * scale
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelsWide,
        pixelsHigh: pixelsHigh,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: containerSize, height: containerSize)

    let drawX = (containerSize - glyph.size.width) / 2.0 + containerSize * opticalOffset.width
    // AppKit bitmap context origin is bottom-left; SwiftUI opticalOffset.height > 0 nudges downward.
    let drawY = (containerSize - glyph.size.height) / 2.0 - containerSize * opticalOffset.height
    let drawRect = NSRect(x: drawX, y: drawY, width: glyph.size.width, height: glyph.size.height)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current!.cgContext.clear(CGRect(origin: .zero, size: rep.size))
    NSGraphicsContext.current!.imageInterpolation = .high
    glyph.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
    NSGraphicsContext.restoreGraphicsState()

    var minX = pixelsWide
    var maxX = -1
    var minY = pixelsHigh
    var maxY = -1
    var maxRadiusPx: Double = 0
    var inkPixelCount = 0

    let centerX = Double(pixelsWide) / 2.0
    let centerY = Double(pixelsHigh) / 2.0
    let containerRadiusPx = Double(pixelsWide) / 2.0

    for y in 0..<pixelsHigh {
        for x in 0..<pixelsWide {
            guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
            if color.alphaComponent > 0.05 {
                inkPixelCount += 1
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
                let r = hypot(Double(x) + 0.5 - centerX, Double(y) + 0.5 - centerY)
                if r > maxRadiusPx {
                    maxRadiusPx = r
                }
            }
        }
    }

    guard inkPixelCount > 0 else {
        return GlyphOpticalMetrics(
            radialCoverage: 0,
            bboxCoverage: 0,
            touchesEdge: true,
            inkWidth: 0,
            inkHeight: 0,
            inkPixelCount: 0
        )
    }

    let inkWidth = CGFloat(maxX - minX + 1) / CGFloat(scale)
    let inkHeight = CGFloat(maxY - minY + 1) / CGFloat(scale)
    let radialCoverage = CGFloat(maxRadiusPx / containerRadiusPx)
    let bboxCoverage = max(inkWidth, inkHeight) / containerSize
    let touchesEdge = (minX <= 0 || maxX >= pixelsWide - 1 || minY <= 0 || maxY >= pixelsHigh - 1)

    return GlyphOpticalMetrics(
        radialCoverage: radialCoverage,
        bboxCoverage: bboxCoverage,
        touchesEdge: touchesEdge,
        inkWidth: inkWidth,
        inkHeight: inkHeight,
        inkPixelCount: inkPixelCount
    )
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
        let suiteName = "com.aetherroute.test.menubaricon"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        testDefaults.removePersistentDomain(forName: suiteName)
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

        // 4. Verify syncInAppIcons storage key, default true, persistence across instances, and controller inAppSymbol
        precondition(
            AppMenuBarIconController.syncInAppIconsStorageKey == "AetherRouteSyncInAppIcons",
            "Expected syncInAppIconsStorageKey to be 'AetherRouteSyncInAppIcons', got '\(AppMenuBarIconController.syncInAppIconsStorageKey)'"
        )

        let syncSuiteName = "com.aetherroute.test.menubaricon.sync"
        let syncDefaults = UserDefaults(suiteName: syncSuiteName)!
        syncDefaults.removePersistentDomain(forName: syncSuiteName)
        defer {
            syncDefaults.removePersistentDomain(forName: syncSuiteName)
            let plistURL = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Preferences/\(syncSuiteName).plist")
            try? FileManager.default.removeItem(at: plistURL)
        }

        let defaultSyncController = AppMenuBarIconController(defaults: syncDefaults)
        precondition(defaultSyncController.syncInAppIcons == true, "syncInAppIcons must default to true when unset")

        var observedSyncValues: [Bool] = []
        let syncCancellable = defaultSyncController.$syncInAppIcons.sink { value in
            observedSyncValues.append(value)
        }
        defer { syncCancellable.cancel() }

        // Idempotent call should not emit duplicate change
        defaultSyncController.setSyncInAppIcons(true)
        precondition(observedSyncValues == [true], "Idempotent setSyncInAppIcons(true) must not emit redundant updates")

        defaultSyncController.setSyncInAppIcons(false)
        precondition(defaultSyncController.syncInAppIcons == false, "setSyncInAppIcons(false) must update state")
        precondition(observedSyncValues == [true, false], "setSyncInAppIcons(false) must publish updated state")
        precondition(
            syncDefaults.object(forKey: AppMenuBarIconController.syncInAppIconsStorageKey) as? Bool == false,
            "setSyncInAppIcons(false) must persist false to UserDefaults"
        )

        let reloadedFalseController = AppMenuBarIconController(defaults: syncDefaults)
        precondition(reloadedFalseController.syncInAppIcons == false, "Persisted false must survive fresh AppMenuBarIconController(defaults:)")

        reloadedFalseController.setSyncInAppIcons(true)
        precondition(reloadedFalseController.syncInAppIcons == true, "setSyncInAppIcons(true) must update state")
        precondition(
            syncDefaults.object(forKey: AppMenuBarIconController.syncInAppIconsStorageKey) as? Bool == true,
            "setSyncInAppIcons(true) must persist true to UserDefaults"
        )

        let reloadedTrueController = AppMenuBarIconController(defaults: syncDefaults)
        precondition(reloadedTrueController.syncInAppIcons == true, "Persisted true must survive fresh AppMenuBarIconController(defaults:)")

        // Corrupt non-boolean value must safely fall back to true
        syncDefaults.set("corrupt_non_bool", forKey: AppMenuBarIconController.syncInAppIconsStorageKey)
        let corruptSyncController = AppMenuBarIconController(defaults: syncDefaults)
        precondition(corruptSyncController.syncInAppIcons == true, "Corrupt syncInAppIcons value must safely fall back to true")

        // Controller inAppSymbol must follow currentIcon while menu bar currentSymbol stays unchanged
        corruptSyncController.select(.snowflake)
        precondition(corruptSyncController.currentSymbol(isConnected: true) == "snowflake.circle.fill", "Menu bar snowflake connected symbol must remain unchanged")
        precondition(corruptSyncController.inAppSymbol(isConnected: false) == "snowflake", "Controller inAppSymbol(false) for snowflake must be 'snowflake'")
        precondition(corruptSyncController.inAppSymbol(isConnected: true) == "snowflake", "Controller inAppSymbol(true) for snowflake must unwrap to 'snowflake'")
        corruptSyncController.select(.circle)
        precondition(corruptSyncController.currentSymbol(isConnected: true) == "circle.fill", "Menu bar circle connected symbol must remain unchanged")
        precondition(corruptSyncController.inAppSymbol(isConnected: false) == "circle", "Controller inAppSymbol(false) for circle must be 'circle'")
        precondition(corruptSyncController.inAppSymbol(isConnected: true) == "circle.inset.filled", "Controller inAppSymbol(true) for circle must be 'circle.inset.filled'")

        // 5. Verify all 41x2 inAppSymbol mappings, double-circle stripping, opticalScale/offset/weight, and 2x Retina optical coverage
        let unwrappedBareExpectations: [(AppMenuBarIconOption, String)] = [
            (.snowflake, "snowflake"),
            (.infinity, "infinity"),
            (.command, "command"),
            (.waveform, "waveform"),
            (.headphones, "headphones"),
            (.ellipsis, "ellipsis"),
        ]
        for (option, expectedBare) in unwrappedBareExpectations {
            precondition(
                option.inAppSymbol(isConnected: false) == expectedBare,
                "\(option.rawValue) inAppSymbol(false) must be bare '\(expectedBare)', got '\(option.inAppSymbol(isConnected: false))'"
            )
            precondition(
                option.inAppSymbol(isConnected: true) == expectedBare,
                "\(option.rawValue) inAppSymbol(true) must strip .circle.fill to bare '\(expectedBare)', got '\(option.inAppSymbol(isConnected: true))'"
            )
            let wOff = option.inAppSymbolWeight(isConnected: false, containerSize: 52)
            let wOn = option.inAppSymbolWeight(isConnected: true, containerSize: 52)
            precondition(
                wOff != wOn,
                "\(option.rawValue) shares bare glyph across states and must differentiate connected vs disconnected via inAppSymbolWeight"
            )
        }

        precondition(AppMenuBarIconOption.circle.inAppSymbol(isConnected: false) == "circle", "circle inAppSymbol(false) must be 'circle'")
        precondition(AppMenuBarIconOption.circle.inAppSymbol(isConnected: true) == "circle.inset.filled", "circle inAppSymbol(true) must be 'circle.inset.filled'")

        let halfMoonOff = AppMenuBarIconOption.halfMoon.inAppSymbol(isConnected: false)
        let halfMoonOn = AppMenuBarIconOption.halfMoon.inAppSymbol(isConnected: true)
        precondition(halfMoonOff != halfMoonOn, "halfMoon must have distinct connected/disconnected inAppSymbol values")
        precondition(
            halfMoonOff != "circle.fill" && halfMoonOn != "circle.fill"
                && !halfMoonOff.hasSuffix(".circle") && !halfMoonOff.hasSuffix(".circle.fill")
                && !halfMoonOn.hasSuffix(".circle") && !halfMoonOn.hasSuffix(".circle.fill"),
            "halfMoon must not use a double-circle shell wrapper"
        )

        let thinDetailOptions: [AppMenuBarIconOption] = [.magicWand, .sparkles, .sun, .honeycomb]
        for option in thinDetailOptions {
            precondition(
                option.inAppSymbolWeight(isConnected: false, containerSize: 28) == .bold
                    && option.inAppSymbolWeight(isConnected: true, containerSize: 28) == .bold,
                "Thin-ink icon \(option.rawValue) must use .bold weight at <= 28pt container size"
            )
        }

        let medallionCanvasSize: CGFloat = 52.0
        let sidebarCanvasSize: CGFloat = 28.0
        var minRadialCoverage: CGFloat = .greatestFiniteMagnitude
        var maxRadialCoverage: CGFloat = 0
        var minRadialLabel = ""
        var maxRadialLabel = ""
        var minBboxCoverage: CGFloat = .greatestFiniteMagnitude
        var maxBboxCoverage: CGFloat = 0

        for option in allCases {
            precondition(
                (0.60...1.0).contains(option.opticalScale),
                "\(option.rawValue) opticalScale \(option.opticalScale) must be within 0.60...1.0"
            )
            let offset = option.opticalOffset
            precondition(
                abs(offset.width) <= 0.08 && abs(offset.height) <= 0.08,
                "\(option.rawValue) opticalOffset \(offset) exceeds safe normalized bounds"
            )

            for isConnected in [false, true] {
                let stateLabel = isConnected ? "connected" : "disconnected"
                let symbol = option.inAppSymbol(isConnected: isConnected)
                precondition(!symbol.isEmpty, "\(option.rawValue) (\(stateLabel)) inAppSymbol must not be empty")
                precondition(
                    !symbol.hasSuffix(".circle.fill") && !symbol.hasSuffix(".circle") && symbol != "circle.fill",
                    "\(option.rawValue) (\(stateLabel)) inAppSymbol '\(symbol)' must never use a double-shell circle wrapper"
                )
                precondition(
                    NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil,
                    "Missing macOS SF Symbol for \(option.rawValue) (\(stateLabel)) inAppSymbol '\(symbol)'"
                )

                let medallionWeight = option.inAppSymbolWeight(isConnected: isConnected, containerSize: medallionCanvasSize)
                let medallionPointSize = medallionCanvasSize * 0.44 * option.opticalScale
                let metrics = measureInAppGlyphOpticalMetrics(
                    symbol: symbol,
                    pointSize: medallionPointSize,
                    weight: medallionWeight,
                    opticalOffset: offset,
                    containerSize: medallionCanvasSize
                )
                precondition(
                    metrics.inkPixelCount > 0,
                    "\(option.rawValue) (\(stateLabel), '\(symbol)') rendered zero ink pixels"
                )
                precondition(
                    !metrics.touchesEdge,
                    "\(option.rawValue) (\(stateLabel), '\(symbol)') clipped the 52x52pt canvas edge (ink \(metrics.inkWidth)x\(metrics.inkHeight)pt)"
                )
                precondition(
                    metrics.radialCoverage >= 0.34 && metrics.radialCoverage <= 0.72,
                    "\(option.rawValue) (\(stateLabel), '\(symbol)') radialCoverage \(String(format: "%.3f", metrics.radialCoverage)) out of balanced [0.34, 0.72] range (scale=\(option.opticalScale), ink=\(String(format: "%.1f", metrics.inkWidth))x\(String(format: "%.1f", metrics.inkHeight))pt)"
                )
                precondition(
                    metrics.bboxCoverage >= 0.34 && metrics.bboxCoverage <= 0.72,
                    "\(option.rawValue) (\(stateLabel), '\(symbol)') bboxCoverage \(String(format: "%.3f", metrics.bboxCoverage)) out of balanced [0.34, 0.72] range (scale=\(option.opticalScale), ink=\(String(format: "%.1f", metrics.inkWidth))x\(String(format: "%.1f", metrics.inkHeight))pt)"
                )

                if metrics.radialCoverage < minRadialCoverage {
                    minRadialCoverage = metrics.radialCoverage
                    minRadialLabel = "\(option.rawValue)(\(stateLabel):\(symbol))"
                }
                if metrics.radialCoverage > maxRadialCoverage {
                    maxRadialCoverage = metrics.radialCoverage
                    maxRadialLabel = "\(option.rawValue)(\(stateLabel):\(symbol))"
                }
                if metrics.bboxCoverage < minBboxCoverage {
                    minBboxCoverage = metrics.bboxCoverage
                }
                if metrics.bboxCoverage > maxBboxCoverage {
                    maxBboxCoverage = metrics.bboxCoverage
                }

                // Also verify zero clipping inside the 28pt sidebar rounded-square brand tile
                let sidebarWeight = option.inAppSymbolWeight(isConnected: isConnected, containerSize: sidebarCanvasSize)
                let sidebarPointSize = sidebarCanvasSize * 0.50 * option.opticalScale
                let sidebarMetrics = measureInAppGlyphOpticalMetrics(
                    symbol: symbol,
                    pointSize: sidebarPointSize,
                    weight: sidebarWeight,
                    opticalOffset: offset,
                    containerSize: sidebarCanvasSize
                )
                precondition(
                    sidebarMetrics.inkPixelCount > 0 && !sidebarMetrics.touchesEdge,
                    "\(option.rawValue) (\(stateLabel), '\(symbol)') clipped the 28x28pt sidebar tile (ink \(sidebarMetrics.inkWidth)x\(sidebarMetrics.inkHeight)pt)"
                )
            }
        }

        print(
            String(
                format: "Menu bar icon tests passed: 41 paired SF Symbols verified, badge rendering passed, persistence and safe fallback verified, syncInAppIcons verified, 41x2 in-app optical coverage radial=[%.3f (%@) .. %.3f (%@)] bbox=[%.3f .. %.3f] with 0 edge clipping.",
                minRadialCoverage, minRadialLabel, maxRadialCoverage, maxRadialLabel, minBboxCoverage, maxBboxCoverage
            )
        )
    }
}
