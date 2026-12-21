import AetherRouteKit
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Guided Root CA onboarding sheet:
/// 1. One-click Keychain Access installation & trust check for this Mac;
/// 2. LAN mobile device `/ca.crt` download URL & QR code when LAN Proxy is enabled.
struct MITMCertificateOnboardingSheet: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @ObservedObject private var lanProxy = LANProxyServerController.shared
    @Environment(\.dismiss) private var dismiss

    @State private var isRootCATrusted = false
    @State private var isCheckingTrust = false
    @State private var isInstalling = false
    @State private var qrImage: NSImage?

    private static let qrCIContext = CIContext()

    private var lanDownloadURL: String? {
        guard lanProxy.isRunning, !lanProxy.isLoopbackOnly else { return nil }
        let ip = lanProxy.currentLANIP.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ip.isEmpty, ip != "127.0.0.1", lanProxy.activeHTTPPort > 0 else { return nil }
        return "http://\(ip):\(lanProxy.activeHTTPPort)/ca.crt"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s4) {
            AetherSheetHeader(
                symbol: "checkmark.shield.fill",
                title: AppLocalization.string("MITM Root CA Setup Guide"),
                subtitle: AppLocalization.string("Install and trust the local ECDSA P-256 Root CA on this Mac or mobile devices on your LAN."),
                tint: AppSection.connections.tileColor
            ) {
                Button(AppLocalization.string("Done")) {
                    dismiss()
                }
                .buttonStyle(.aetherGlassProminent(tier: .compact))
                .keyboardShortcut(.defaultAction)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: AetherVisual.s4) {
                    macInstallationCard
                    lanMobileDownloadCard
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(
                minHeight: AetherVisual.sheetFormMinHeight,
                idealHeight: AetherVisual.sheetFormIdealHeight,
                maxHeight: AetherVisual.sheetFormMaxHeight
            )
        }
        .padding(AetherVisual.dialogPadding)
        .aetherSheetFrame()
        .onExitCommand { dismiss() }
        .task(id: tunnel.mitmCAFingerprint) {
            await refreshTrustStatus()
        }
        .task(id: lanDownloadURL) {
            qrImage = lanDownloadURL.flatMap { Self.makeQRCodeImage(from: $0) }
        }
        .onDisappear {
            qrImage = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refreshTrustStatus() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mitm-ca-onboarding-sheet")
    }

    private var macInstallationCard: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            HStack(spacing: AetherVisual.s2) {
                Text(AppLocalization.string("1. Install & Trust on This Mac"))
                    .font(.headline)
                Spacer(minLength: AetherVisual.s2)
                if isRootCATrusted {
                    Label(AppLocalization.string("Trusted in Keychain"), systemImage: "checkmark.seal.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AetherReadableTint(color: .green))
                        .padding(.horizontal, AetherVisual.pillHorizontalPadding)
                        .padding(.vertical, AetherVisual.pillVerticalPadding)
                        .background(AetherVisual.tintFill(.green), in: Capsule())
                } else {
                    Label(AppLocalization.string("Not Yet Trusted"), systemImage: "exclamationmark.shield.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AetherReadableTint(color: .orange))
                        .padding(.horizontal, AetherVisual.pillHorizontalPadding)
                        .padding(.vertical, AetherVisual.pillVerticalPadding)
                        .background(AetherVisual.tintFill(.orange), in: Capsule())
                }
            }

            Text(AppLocalization.string("Click Install in Keychain to open the public Root CA certificate directly in Keychain Access. Then double-click AetherRoute MITM Root CA, expand Trust, and set When using this certificate to Always Trust."))
                .font(.callout)
                .foregroundStyle(AetherVisual.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if let fp = tunnel.mitmCAFingerprint, !fp.isEmpty {
                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    Text(AppLocalization.string("SHA-256 Fingerprint"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AetherVisual.secondaryText)
                    Text(verbatim: fp)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(AetherVisual.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    AetherVisual.subtleFill,
                    in: RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
                )
            }

            AetherFlowLayout(spacing: AetherVisual.s2) {
                Button {
                    isInstalling = true
                    Task {
                        await tunnel.installMITMRootCAInKeychain()
                        isInstalling = false
                        await refreshTrustStatus()
                    }
                } label: {
                    AetherProgressButtonLabel(
                        AppLocalization.string("Install in Keychain…"),
                        isWorking: isInstalling
                    )
                }
                .aetherButton(prominent: true)
                .disabled(isInstalling)
                .accessibilityIdentifier("mitm-onboarding-install-keychain")

                Button(AppLocalization.string("Open Keychain Access")) {
                    tunnel.openKeychainAccess()
                }
                .aetherButton()

                Button(AppLocalization.string("Export PEM...")) {
                    Task { await tunnel.exportMITMCACertificatePEM() }
                }
                .aetherButton()

                Button(AppLocalization.string("Recheck")) {
                    Task { await refreshTrustStatus() }
                }
                .buttonStyle(.link)
                .disabled(isCheckingTrust)
            }
        }
        .padding(AetherVisual.cardPadding)
        .aetherPanel()
    }

    private var lanMobileDownloadCard: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            Text(AppLocalization.string("2. Install on iOS / Android via LAN Proxy"))
                .font(.headline)

            if let urlString = lanDownloadURL {
                HStack(alignment: .top, spacing: AetherVisual.s4) {
                    if let qrImage {
                        Image(nsImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 132, height: 132)
                            .padding(AetherVisual.s2)
                            .background(
                                Color.white,
                                in: RoundedRectangle(cornerRadius: AetherVisual.insetRadius, style: .continuous)
                            )
                    }

                    VStack(alignment: .leading, spacing: AetherVisual.s2) {
                        Text(AppLocalization.string("Scan the QR code or open this URL on a mobile device connected to the same Wi-Fi network:"))
                            .font(.callout)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: AetherVisual.s2) {
                            Text(verbatim: urlString)
                                .font(.system(.callout, design: .monospaced))
                                .textSelection(.enabled)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            AetherCopyButton(
                                title: Text(AppLocalization.string("Copy URL")),
                                systemImage: "doc.on.doc",
                                copiedTitle: Text(AppLocalization.string("Copied")),
                                action: {
                                    NSPasteboard.general.clearContents()
                                    return NSPasteboard.general.setString(urlString, forType: .string)
                                }
                            )
                            .aetherButton()
                            .controlSize(.small)
                        }

                        Text(AppLocalization.string("On iOS: install the downloaded profile in Settings → General → VPN & Device Management, then enable full trust under Settings → General → About → Certificate Trust Settings."))
                            .font(.caption)
                            .foregroundStyle(AetherVisual.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                AetherInlineMessage(
                    text: AppLocalization.string("Enable Allow LAN in Settings → Network and connect the tunnel to expose the local /ca.crt download endpoint and QR code for mobile devices."),
                    kind: .warning,
                    isCompact: true
                )
            }
        }
        .padding(AetherVisual.cardPadding)
        .aetherPanel()
    }

    private func refreshTrustStatus() async {
        guard tunnel.mitmCAFingerprint != nil else {
            isRootCATrusted = false
            return
        }
        isCheckingTrust = true
        isRootCATrusted = await tunnel.checkMITMRootCATrust()
        isCheckingTrust = false
    }

    private static func makeQRCodeImage(from text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let transformed = output.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        guard let cgImage = Self.qrCIContext.createCGImage(transformed, from: transformed.extent) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: 132, height: 132))
    }
}
