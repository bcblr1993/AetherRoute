import AppKit
import Combine
import Foundation
import SwiftUI

enum AppLocalization {
    static func string(_ value: String) -> String { value }
}

@main struct MenuBarTrafficTests {
    @MainActor
    static func retinaPixels(_ image: NSImage) -> NSBitmapImageRep {
        let pixels = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(image.size.width * 2),
            pixelsHigh: Int(image.size.height * 2), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        pixels.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: pixels)!
        NSGraphicsContext.current!.cgContext.clear(CGRect(origin: .zero, size: image.size))
        image.draw(in: NSRect(origin: .zero, size: image.size), from: .zero,
                   operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return pixels
    }

    @MainActor
    static func main() {
        // Match the production app's initialized AppKit/font environment.
        NSApplication.shared.finishLaunching()
        print("Running menu bar real-time traffic gate tests...")

        // ---------------------------------------------------------
        // 1. Verify MenuBarTrafficFormatter rate formatting
        // ---------------------------------------------------------
        print("1. Testing MenuBarTrafficFormatter...")
        precondition(MenuBarTrafficFormatter.formatRate(0) == "0 B/s", "0 bytes must format to 0 B/s")
        precondition(MenuBarTrafficFormatter.formatRate(512) == "512 B/s", "512 bytes must format to 512 B/s")
        precondition(MenuBarTrafficFormatter.formatRate(1023) == "1023 B/s", "1023 bytes must format to 1023 B/s")
        precondition(MenuBarTrafficFormatter.formatRate(1024) == "1.0 KB/s", "1024 bytes must format to 1.0 KB/s")
        precondition(MenuBarTrafficFormatter.formatRate(1536) == "1.5 KB/s", "1536 bytes must format to 1.5 KB/s")
        precondition(MenuBarTrafficFormatter.formatRate(100 * 1024) == "100.0 KB/s" || MenuBarTrafficFormatter.formatRate(100 * 1024) == "100 KB/s", "100 KB formatting")
        precondition(MenuBarTrafficFormatter.formatRate(1024 * 1024) == "1.0 MB/s", "1 MB must format to 1.0 MB/s")
        precondition(MenuBarTrafficFormatter.formatRate(UInt64(15.4 * 1024 * 1024)) == "15.4 MB/s", "15.4 MB formatting")
        precondition(MenuBarTrafficFormatter.formatRate(1024 * 1024 * 1024) == "1.00 GB/s", "1 GB must format to 1.00 GB/s")
        precondition(MenuBarTrafficFormatter.formatRate(UInt64(2.5 * 1024 * 1024 * 1024)) == "2.50 GB/s", "2.5 GB formatting")

        let zeroComponents = MenuBarTrafficFormatter.rateComponents(0)
        precondition(zeroComponents.value == "0" && zeroComponents.unit == "B/s", "0 bytes components must be ('0', 'B/s')")
        let kbComponents = MenuBarTrafficFormatter.rateComponents(1024)
        precondition(kbComponents.value == "1.0" && kbComponents.unit == "KB/s", "1024 bytes components must be ('1.0', 'KB/s')")
        let mbComponents = MenuBarTrafficFormatter.rateComponents(UInt64(15.4 * 1024 * 1024))
        precondition(mbComponents.value == "15.4" && mbComponents.unit == "MB/s", "15.4 MB components must be ('15.4', 'MB/s')")
        let gbComponents = MenuBarTrafficFormatter.rateComponents(UInt64(2.5 * 1024 * 1024 * 1024))
        precondition(gbComponents.value == "2.50" && gbComponents.unit == "GB/s", "2.5 GB components must be ('2.50', 'GB/s')")

        precondition(MenuBarTrafficFormatter.uploadRateString(0) == "↑ 0 B/s", "Upload string for 0 B/s")
        precondition(MenuBarTrafficFormatter.downloadRateString(0) == "↓ 0 B/s", "Download string for 0 B/s")
        precondition(MenuBarTrafficFormatter.uploadRateString(1024) == "↑ 1.0 KB/s", "Upload string for 1.0 KB/s")
        precondition(MenuBarTrafficFormatter.downloadRateString(1024 * 1024) == "↓ 1.0 MB/s", "Download string for 1.0 MB/s")

        // Boundary tests: prevent "1024.0" / "1000.0" / "100.00" width clipping (> 28.0 pt)
        let trafficFont = NSFont.monospacedSystemFont(ofSize: 8.0, weight: .semibold)
        let boundaryExpectations: [(UInt64, String, String)] = [
            (1_048_525, "1.0", "MB/s"),
            (1_048_575, "1.0", "MB/s"),
            (1_073_689_396, "1.00", "GB/s"),
            (100 * 1024 * 1024 * 1024, "100", "GB/s"),
        ]
        for (bytes, expectedValue, expectedUnit) in boundaryExpectations {
            let c = MenuBarTrafficFormatter.rateComponents(bytes)
            precondition(c.value == expectedValue && c.unit == expectedUnit,
                         "Boundary \(bytes) must format to (\(expectedValue), \(expectedUnit)), got (\(c.value), \(c.unit))")
        }

        let boundaryWidthsToCheck: [UInt64] = [
            0, 512, 1023, 1024,
            1_023_948, 1_023_949, 1_024_000, 1_048_525, 1_048_575, 1_048_576,
            1_048_523_776, 1_048_524_800, 1_073_689_396, 1_073_741_823, 1_073_741_824,
            10 * 1024 * 1024 * 1024 - 1,
            10 * 1024 * 1024 * 1024,
            UInt64(99.995 * 1024 * 1024 * 1024),
            100 * 1024 * 1024 * 1024,
            999 * 1024 * 1024 * 1024,
            1024 * 1024 * 1024 * 1024,
        ]
        for bytes in boundaryWidthsToCheck {
            let c = MenuBarTrafficFormatter.rateComponents(bytes)
            precondition(c.value.count <= 5, "Value '\(c.value)' for \(bytes) exceeds 5 characters")
            let measuredWidth = NSAttributedString(
                string: c.value,
                attributes: [.font: trafficFont]
            ).size().width
            precondition(measuredWidth <= 28.0,
                         "Value '\(c.value)' (\(c.unit)) for \(bytes) measures \(measuredWidth) pt > 28.0 pt")
        }

        // ---------------------------------------------------------
        // 2. Verify MenuBarTrafficController persistence & defaults
        // ---------------------------------------------------------
        print("2. Testing MenuBarTrafficController persistence...")
        let suiteName = "com.aetherroute.test.menubartraffic"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        testDefaults.removePersistentDomain(forName: suiteName)
        defer {
            testDefaults.removePersistentDomain(forName: suiteName)
            let plistURL = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Preferences/\(suiteName).plist")
            try? FileManager.default.removeItem(at: plistURL)
        }

        // Test default: must be disabled (false)
        let controller = MenuBarTrafficController(defaults: testDefaults)
        precondition(!controller.isEnabled, "Default state of menu bar traffic must be false (disabled)")

        var observedEnabledChanges: [Bool] = []
        controller.onEnabledChanged = { enabled in
            observedEnabledChanges.append(enabled)
        }

        // Test enabling
        controller.setEnabled(true)
        precondition(controller.isEnabled, "Controller must reflect enabled state")
        precondition(testDefaults.bool(forKey: MenuBarTrafficController.storageKey) == true, "UserDefaults must persist true")
        precondition(observedEnabledChanges == [true], "onEnabledChanged must fire when enabling menu bar traffic")

        // Test disabling
        controller.setEnabled(false)
        precondition(!controller.isEnabled, "Controller must reflect disabled state")
        precondition(testDefaults.bool(forKey: MenuBarTrafficController.storageKey) == false, "UserDefaults must persist false")
        precondition(observedEnabledChanges == [true, false], "onEnabledChanged must fire when disabling menu bar traffic")

        // Test corrupt / missing key fallback
        testDefaults.removeObject(forKey: MenuBarTrafficController.storageKey)
        let restoredController = MenuBarTrafficController(defaults: testDefaults)
        precondition(!restoredController.isEnabled, "Restored controller without key must default safely to false")

        // ---------------------------------------------------------
        // 3. Verify MenuBarTrafficRenderer output & dimensions
        // ---------------------------------------------------------
        print("3. Testing MenuBarTrafficRenderer dimensions and appearance...")

        let sampleSymbol = "paperplane.fill"

        // 3a. When disabled: output must match MenuBarBadgedIcon EXACTLY
        let disabledStandard = MenuBarTrafficRenderer.image(
            symbol: sampleSymbol,
            isConnected: true,
            hasUpdate: false,
            isTrafficEnabled: false,
            uploadBytesPerSecond: 1024,
            downloadBytesPerSecond: 2048
        )
        precondition(disabledStandard.size == MenuBarBadgedIcon.standardCanvasSize,
                     "Disabled traffic must return standard canvas size \(MenuBarBadgedIcon.standardCanvasSize), got \(disabledStandard.size)")
        precondition(disabledStandard.isTemplate, "Standard disabled traffic icon must be template")

        let disabledBadged = MenuBarTrafficRenderer.image(
            symbol: sampleSymbol,
            isConnected: true,
            hasUpdate: true,
            isTrafficEnabled: false,
            uploadBytesPerSecond: 1024,
            downloadBytesPerSecond: 2048
        )
        precondition(disabledBadged.size == MenuBarBadgedIcon.badgedCanvasSize,
                     "Disabled badged traffic must return badged canvas size \(MenuBarBadgedIcon.badgedCanvasSize), got \(disabledBadged.size)")
        precondition(!disabledBadged.isTemplate, "Badged disabled traffic icon must not be template")

        // 3b. When enabled: output must be extended canvas size
        let enabledStandard = MenuBarTrafficRenderer.image(
            symbol: sampleSymbol,
            isConnected: true,
            hasUpdate: false,
            isTrafficEnabled: true,
            uploadBytesPerSecond: 512_000,
            downloadBytesPerSecond: 15_400_000
        )
        precondition(enabledStandard.size == MenuBarTrafficRenderer.trafficCanvasSize,
                     "Enabled traffic must return trafficCanvasSize \(MenuBarTrafficRenderer.trafficCanvasSize), got \(enabledStandard.size)")
        precondition(enabledStandard.isTemplate, "Enabled traffic without update badge must be template for native vibrancy")

        let enabledBadged = MenuBarTrafficRenderer.image(
            symbol: sampleSymbol,
            isConnected: true,
            hasUpdate: true,
            isTrafficEnabled: true,
            uploadBytesPerSecond: 512_000,
            downloadBytesPerSecond: 15_400_000
        )
        precondition(enabledBadged.size == MenuBarTrafficRenderer.badgedTrafficCanvasSize,
                     "Enabled badged traffic must return badgedTrafficCanvasSize \(MenuBarTrafficRenderer.badgedTrafficCanvasSize), got \(enabledBadged.size)")
        precondition(!enabledBadged.isTemplate, "Enabled badged traffic must not be template to preserve red badge dot")

        // Check actual Retina output independently of the image's backing type.
        for image in [enabledStandard, enabledBadged] {
            let pixels = retinaPixels(image)
            var visible = 0
            for y in 0..<pixels.pixelsHigh {
                for x in 0..<pixels.pixelsWide {
                    let alpha = pixels.colorAt(x: x, y: y)!.alphaComponent
                    if alpha > 0.01 { visible += 1 }
                    if x >= pixels.pixelsWide - 4 {
                        precondition(alpha < 0.01, "Traffic text must fit without clipping at the right edge")
                    }
                }
            }
            precondition(visible > 100, "Traffic icon pixels must contain visible content")
        }

        // A menu-bar label may be created in one appearance and drawn in
        // another. Colored badges must not freeze the text's contrast.
        for drawingName in [NSAppearance.Name.aqua, .darkAqua] {
            var expected: Data!
            var actual: Data!
            var createdInLight: NSImage!
            NSAppearance(named: .aqua)!.performAsCurrentDrawingAppearance {
                createdInLight = MenuBarTrafficRenderer.image(
                    symbol: sampleSymbol, isConnected: true, hasUpdate: true,
                    isTrafficEnabled: true, uploadBytesPerSecond: 512_000,
                    downloadBytesPerSecond: 15_400_000)
            }
            NSAppearance(named: drawingName)!.performAsCurrentDrawingAppearance {
                let matching = MenuBarTrafficRenderer.image(
                    symbol: sampleSymbol, isConnected: true, hasUpdate: true,
                    isTrafficEnabled: true, uploadBytesPerSecond: 512_000,
                    downloadBytesPerSecond: 15_400_000)
                let reference = retinaPixels(matching)
                let switched = retinaPixels(createdInLight)
                expected = Data(bytes: reference.bitmapData!, count: reference.bytesPerRow * reference.pixelsHigh)
                actual = Data(bytes: switched.bitmapData!, count: switched.bytesPerRow * switched.pixelsHigh)
            }
            precondition(actual == expected, "Badged traffic contrast must follow the drawing appearance")
        }

        // 3c. Disconnected state: rates must clamp to 0 B/s
        let disconnectedImage = MenuBarTrafficRenderer.image(
            symbol: "paperplane",
            isConnected: false,
            hasUpdate: false,
            isTrafficEnabled: true,
            uploadBytesPerSecond: 999_999,
            downloadBytesPerSecond: 999_999
        )
        precondition(disconnectedImage.size == MenuBarTrafficRenderer.trafficCanvasSize, "Disconnected enabled traffic canvas size match")

        // ---------------------------------------------------------
        // 4. Verify all 41 SF Symbols render cleanly with traffic
        // ---------------------------------------------------------
        print("4. Testing all 41 SF Symbols in traffic mode...")
        for option in AppMenuBarIconOption.allCases {
            for isConnected in [true, false] {
                let symbol = option.symbol(isConnected: isConnected)
                for hasUpdate in [false, true] {
                    let img = MenuBarTrafficRenderer.image(
                        symbol: symbol,
                        isConnected: isConnected,
                        hasUpdate: hasUpdate,
                        isTrafficEnabled: true,
                        uploadBytesPerSecond: 120_000,
                        downloadBytesPerSecond: 1_500_000
                    )
                    precondition(img.size.width > 0 && img.size.height > 0, "Image for \(symbol) must have non-zero dimensions")
                    let expectedSize = hasUpdate ? MenuBarTrafficRenderer.badgedTrafficCanvasSize : MenuBarTrafficRenderer.trafficCanvasSize
                    precondition(img.size == expectedSize, "Image size mismatch for \(symbol): expected \(expectedSize), got \(img.size)")
                }
            }
        }

        // ---------------------------------------------------------
        // 5. Verify Controller telemetry update & image integration
        // ---------------------------------------------------------
        print("5. Testing Controller telemetry update...")
        controller.setEnabled(true)
        controller.updateTelemetry(upload: 1024, download: 2048)
        precondition(controller.uploadBytesPerSecond == 1024, "Controller upload rate updated")
        precondition(controller.downloadBytesPerSecond == 2048, "Controller download rate updated")

        let currentImg = controller.menuBarImage(symbol: "paperplane.fill", isConnected: true, hasUpdate: false)
        precondition(currentImg.size == MenuBarTrafficRenderer.trafficCanvasSize, "Controller returns traffic canvas")

        controller.reset()
        precondition(controller.uploadBytesPerSecond == 0, "Controller reset upload")
        precondition(controller.downloadBytesPerSecond == 0, "Controller reset download")

        // ---------------------------------------------------------
        // 6. Suppress redundant objectWillChange when formatted rate text is unchanged
        // ---------------------------------------------------------
        print("6. Testing objectWillChange suppression for unchanged formatted rates...")
        var changeCount = 0
        let cancellable = controller.objectWillChange.sink { _ in
            changeCount += 1
        }
        controller.updateTelemetry(upload: 1024, download: 2048) // 1.0 KB/s, 2.0 KB/s
        precondition(changeCount == 1, "Initial displayable change must emit objectWillChange once (got \(changeCount))")
        controller.updateTelemetry(upload: 1040, download: 2060) // still 1.0 KB/s, 2.0 KB/s
        precondition(controller.uploadBytesPerSecond == 1040 && controller.downloadBytesPerSecond == 2060, "Raw byte rates should still update")
        precondition(changeCount == 1, "Same formatted rate text must suppress objectWillChange (got \(changeCount))")
        controller.updateTelemetry(upload: 1536, download: 2060) // 1.5 KB/s
        precondition(changeCount == 2, "Visible rate text change must emit objectWillChange (got \(changeCount))")
        _ = cancellable

        print("All menu bar real-time traffic gate tests passed successfully! 🚀")
    }
}
