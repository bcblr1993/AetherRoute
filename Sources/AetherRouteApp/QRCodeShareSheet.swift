import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UniformTypeIdentifiers

/// Reusable sheet displaying a crisp nearest-neighbor QR code for a share URI
/// or subscription URL, with Copy Link and PNG export via NSSavePanel.
struct QRCodeShareSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let payload: String
    let subtitle: String?

    @State private var qrImage: NSImage?
    @State private var isPayloadTooLarge = false
    @State private var exportErrorMessage: String?

    init(title: String, payload: String, subtitle: String? = nil) {
        self.title = title
        self.payload = payload
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "qrcode",
                title: title.isEmpty ? AppLocalization.string("Share QR Code") : title,
                subtitle: subtitle ?? AppLocalization.string("Scan with another device or save as a PNG image."),
                tint: AppSection.profiles.tileColor
            )

            VStack(spacing: AetherVisual.s3) {
                if let qrImage {
                    Image(nsImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(AetherVisual.s3)
                        .background(
                            Color(nsColor: .white),
                            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                        }
                        .accessibilityLabel(AppLocalization.string("QR Code"))
                        .accessibilityIdentifier("qr-share-image")
                } else if isPayloadTooLarge {
                    AetherInlineMessage(
                        text: AppLocalization.string("This link is too long to encode into a QR code. Use Copy Link instead."),
                        kind: .warning,
                        isCompact: false
                    )
                    .accessibilityIdentifier("qr-share-too-large")
                } else {
                    ProgressView()
                        .controlSize(.regular)
                        .frame(width: 220, height: 220)
                }

                Text(verbatim: payload)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(AetherVisual.secondaryText)
                    .lineLimit(3)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AetherVisual.s3)
                    .background(
                        AetherVisual.subtleFill,
                        in: RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
                    )
                    .accessibilityIdentifier("qr-share-payload")
            }
            .frame(maxWidth: .infinity)

            if let exportErrorMessage {
                AetherInlineMessage(text: exportErrorMessage, kind: .warning, isCompact: true)
            }

            AetherWrapPairLayout(horizontalGap: AetherVisual.s2, verticalGap: AetherVisual.s2, trailingWhenStacked: true) {
                HStack(spacing: AetherVisual.s2) {
                    AetherCopyButton(
                        title: Text(AppLocalization.string("Copy Link")),
                        copiedTitle: Text(AppLocalization.string("Copied"))
                    ) {
                        NSPasteboard.general.clearContents()
                        return NSPasteboard.general.setString(payload, forType: .string)
                    }
                    .aetherButton()
                    .disabled(payload.isEmpty)
                    .accessibilityIdentifier("qr-share-copy-link")

                    Button {
                        saveQRImage()
                    } label: {
                        Label(AppLocalization.string("Save QR Image…"), systemImage: "square.and.arrow.down")
                    }
                    .aetherButton()
                    .disabled(qrImage == nil)
                    .accessibilityIdentifier("qr-share-save-image")
                }

                HStack(spacing: AetherVisual.s2) {
                    Button(AppLocalization.string("Done")) {
                        dismiss()
                    }
                    .aetherButton(prominent: true)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("qr-share-done")
                }
            }
            .controlSize(.large)
        }
        .padding(AetherVisual.dialogPadding)
        .aetherSheetFrame()
        .onExitCommand {
            dismiss()
        }
        .task(id: payload) {
            generateQRCode()
        }
        .onDisappear {
            qrImage = nil
        }
    }

    private func generateQRCode() {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else {
            qrImage = nil
            isPayloadTooLarge = true
            return
        }
        // Standard QR version 40-M binary capacity is 2,331 bytes; anything
        // beyond ~2,953 bytes cannot fit in any QR symbol.
        guard data.count <= 2_953 else {
            qrImage = nil
            isPayloadTooLarge = true
            return
        }
        if let rendered = Self.renderCrispQRCode(data: data, targetSidePixels: 512) {
            qrImage = rendered
            isPayloadTooLarge = false
        } else {
            qrImage = nil
            isPayloadTooLarge = true
        }
    }

    private func saveQRImage() {
        exportErrorMessage = nil
        guard let qrImage,
              let pngData = Self.pngData(from: qrImage) else {
            exportErrorMessage = AppLocalization.string("Could not export the QR code image.")
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = Self.suggestedFileName(from: title)

        let handleResponse: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try pngData.write(to: url, options: .atomic)
            } catch {
                exportErrorMessage = error.localizedDescription
            }
        }

        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            handleResponse(panel.runModal())
        }
    }

    private static func suggestedFileName(from rawTitle: String) -> String {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = trimmed
            .components(separatedBy: invalid)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "AetherRoute-QR" : cleaned
        return "\(base).png"
    }

    private static func renderCrispQRCode(data: Data, targetSidePixels: Int) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let extent = outputImage.extent.integral
        guard extent.width > 0, extent.height > 0 else { return nil }

        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let cgModuleImage = context.createCGImage(outputImage, from: extent) else {
            return nil
        }

        let moduleWidth = Int(extent.width)
        let quietZoneModules = 2
        let totalModules = moduleWidth + quietZoneModules * 2
        let scale = max(1, targetSidePixels / totalModules)
        let pixelSide = totalModules * scale

        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelSide,
            pixelsHigh: pixelSide,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap) else {
            return nil
        }
        NSGraphicsContext.current = graphicsContext
        let cgContext = graphicsContext.cgContext
        cgContext.setFillColor(CGColor.white)
        cgContext.fill(CGRect(x: 0, y: 0, width: pixelSide, height: pixelSide))
        cgContext.interpolationQuality = .none
        cgContext.setShouldAntialias(false)

        let drawRect = CGRect(
            x: quietZoneModules * scale,
            y: quietZoneModules * scale,
            width: moduleWidth * scale,
            height: Int(extent.height) * scale
        )
        cgContext.draw(cgModuleImage, in: drawRect)

        let image = NSImage(size: NSSize(width: pixelSide, height: pixelSide))
        image.addRepresentation(bitmap)
        return image
    }

    private static func pngData(from image: NSImage) -> Data? {
        if let rep = image.representations.compactMap({ $0 as? NSBitmapImageRep }).first,
           let data = rep.representation(using: .png, properties: [:]) {
            return data
        }
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else {
            return nil
        }
        return rep.representation(using: .png, properties: [:])
    }
}
