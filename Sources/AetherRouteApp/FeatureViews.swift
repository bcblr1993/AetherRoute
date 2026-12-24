import AetherRouteKit
import SwiftUI

struct FeatureSection<Content: View, Accessory: View>: View {
    let title: String
    var count: Int?
    let accessory: Accessory
    let content: Content

    init(
        title: String,
        count: Int? = nil,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.count = count
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            AetherSectionHeader(title: title, count: count) { accessory }
            content
        }
    }
}

extension FeatureSection where Accessory == EmptyView {
    init(title: String, count: Int? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, count: count, accessory: { EmptyView() }, content: content)
    }
}

struct ProviderRow: View {
    let provider: ProviderConfigurationSummary
    /// The tile colour of the page the provider feeds (Proxies or Rules).
    var tint: Color = AppSection.proxies.tileColor

    var body: some View {
        HStack(spacing: AetherVisual.s3) {
            AetherSubtleRowIcon(symbol: "shippingbox", color: tint, size: AetherVisual.rowTileSize)
            VStack(alignment: .leading, spacing: AetherVisual.s1) {
                Text(provider.name).fontWeight(.medium)
                Text(subtitle)
                    .font(.caption.monospaced())
                    .foregroundStyle(AetherVisual.secondaryText)
            }
            Spacer(minLength: AetherVisual.s2)
            if !provider.referencedTargets.isEmpty {
                HStack(spacing: AetherVisual.s2) {
                    ForEach(Array(provider.referencedTargets.prefix(3)), id: \.self) { target in
                        RuleTargetLabel(target: target)
                    }
                    if provider.referencedTargets.count > 3 {
                        Text(verbatim: "+\(provider.referencedTargets.count - 3)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AetherVisual.secondaryText)
                    }
                }
            }
        }
        .padding(.horizontal, AetherVisual.s4)
        .padding(.vertical, AetherVisual.s3)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var parts = [provider.sourceType.uppercased()]
        if let behavior = provider.behavior, !behavior.isEmpty {
            parts.append(behavior.uppercased())
        }
        if let format = provider.format, !format.isEmpty {
            parts.append(format.uppercased())
        }
        if let interval = provider.intervalSeconds, interval > 0 {
            parts.append(AppLocalization.duration(TimeInterval(interval), includesSeconds: false))
        }
        if provider.referencedRuleCount > 0 {
            parts.append(
                AppLocalization.format(
                    "Referenced by %lld rules",
                    Int64(provider.referencedRuleCount)
                )
            )
        }
        return parts.joined(separator: " · ")
    }
}

func formattedRate(_ bytes: UInt64) -> String {
    if bytes < 1024 {
        return "\(bytes) B/s"
    } else if bytes < 1024 * 1024 {
        let kb = Double(bytes) / 1024.0
        return String(format: "%.1f KB/s", kb).replacingOccurrences(of: ".0 ", with: " ")
    } else if bytes < 1024 * 1024 * 1024 {
        let mb = Double(bytes) / (1024.0 * 1024.0)
        return String(format: "%.1f MB/s", mb).replacingOccurrences(of: ".0 ", with: " ")
    } else {
        let gb = Double(bytes) / (1024.0 * 1024.0 * 1024.0)
        return String(format: "%.2f GB/s", gb)
    }
}

func formattedBytes(_ bytes: UInt64) -> String {
    if bytes < 1024 {
        return "\(bytes) B"
    } else if bytes < 1024 * 1024 {
        let kb = Double(bytes) / 1024.0
        return String(format: "%.1f KB", kb).replacingOccurrences(of: ".0 ", with: " ")
    } else if bytes < 1024 * 1024 * 1024 {
        let mb = Double(bytes) / (1024.0 * 1024.0)
        return String(format: "%.1f MB", mb).replacingOccurrences(of: ".0 ", with: " ")
    } else {
        let gb = Double(bytes) / (1024.0 * 1024.0 * 1024.0)
        return String(format: "%.2f GB", gb)
    }
}

struct StatePill: View {
    let title: String
    let color: Color
    let symbol: String

    var body: some View {
        HStack(spacing: AetherVisual.s1) {
            Image(systemName: symbol)
                .foregroundStyle(AetherReadableTint(color: color))
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(.primary)
        }
        .accessibilityElement(children: .contain)
        .font(.caption.weight(.semibold))
        .padding(.horizontal, AetherVisual.pillHorizontalPadding)
        .padding(.vertical, AetherVisual.pillVerticalPadding)
        .background(
            AetherVisual.tintFill(color),
            in: Capsule()
        )
    }
}

struct FeatureEmptyState: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(detail)
        }
        .frame(maxWidth: .infinity, minHeight: AetherVisual.emptyStateMinHeight)
        .aetherPanel()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(detail))
    }
}

struct TruncationNotice: View {
    let visibleCount: Int
    let totalCount: Int

    var body: some View {
        if visibleCount < totalCount {
            Label(
                AppLocalization.format(
                    "Showing %lld of %lld items",
                    Int64(visibleCount),
                    Int64(totalCount)
                ),
                systemImage: "info.circle"
            )
            .font(.caption.monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)
        }
    }
}

struct DiscardChangesModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let isDirty: Bool
    let isSaving: Bool
    @Binding var requested: Bool

    func body(content: Content) -> some View {
        content
            .interactiveDismissDisabled(isDirty || isSaving)
            .confirmationDialog(AppLocalization.string("Discard unsaved changes?"), isPresented: Binding(
                get: { requested && isDirty && !isSaving },
                set: { requested = $0 }
            ), titleVisibility: .visible) {
                Button(AppLocalization.string("Discard Changes"), role: .destructive) {
                    requested = false
                    dismiss()
                }
                Button(AppLocalization.string("Keep Editing"), role: .cancel) { requested = false }
            }
            .onChange(of: requested) { _, value in
                guard value else { return }
                if isSaving {
                    requested = false
                } else if !isDirty {
                    requested = false
                    dismiss()
                }
            }
    }
}

@MainActor
private final class WeakHostWindowBox {
    weak var window: NSWindow?
}

private struct HostWindowProbeView: NSViewRepresentable {
    let onWindowChanged: @MainActor (NSWindow?) -> Void

    final class ProbeNSView: NSView {
        var onWindowChanged: (@MainActor (NSWindow?) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let current = window
            onWindowChanged?(current)
        }
    }

    func makeNSView(context: Context) -> ProbeNSView {
        let view = ProbeNSView(frame: .zero)
        view.onWindowChanged = onWindowChanged
        return view
    }

    func updateNSView(_ nsView: ProbeNSView, context: Context) {
        nsView.onWindowChanged = onWindowChanged
        if nsView.window != nil {
            onWindowChanged(nsView.window)
        }
    }
}

/// Keeps the host's traffic polling matched to what the person can actually
/// see: every 3 s while this surface is in a frontmost visible window, every
/// 10 s while it is visible behind another app, and not at all once its own
/// host window is closed (`orderOut`), minimized, hidden, covered or navigated away from.
private struct TelemetryDemandModifier: ViewModifier {
    @Environment(\.aetherPageActive) private var pageActive
    @EnvironmentObject private var tunnel: TunnelManager
    let source: String
    /// The strongest demand this surface may ask for.
    var ceiling: TunnelManager.TelemetryDemand = .realtime
    var onDemandChanged: ((TunnelManager.TelemetryDemand) -> Void)? = nil
    @State private var isPresented = false
    @State private var isDisplayOrSessionAsleep = false
    @State private var hostWindowBox = WeakHostWindowBox()

    func body(content: Content) -> some View {
        content
            .background {
                HostWindowProbeView { resolvedWindow in
                    if hostWindowBox.window !== resolvedWindow {
                        hostWindowBox.window = resolvedWindow
                        update()
                    }
                }
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
            }
            .onAppear {
                isPresented = true
                update()
            }
            .onChange(of: pageActive) { _, _ in update() }
            .onDisappear {
                isPresented = false
                onDemandChanged?(.none)
                tunnel.setTelemetryDemand(.none, for: source)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didDeminiaturizeNotification)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didHideNotification)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didUnhideNotification)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in update() }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidSleepNotification)) { _ in
                isDisplayOrSessionAsleep = true
                update()
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidWakeNotification)) { _ in
                isDisplayOrSessionAsleep = false
                update()
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidResignActiveNotification)) { _ in
                isDisplayOrSessionAsleep = true
                update()
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification)) { _ in
                isDisplayOrSessionAsleep = false
                update()
            }
    }

    private func update() {
        // Window and occlusion state settle after the notification that
        // reported them, so read them on the next turn of the run loop.
        DispatchQueue.main.async {
            guard isPresented else { return }
            guard pageActive else {
                onDemandChanged?(.none)
                tunnel.setTelemetryDemand(.none, for: source)
                return
            }
            let app = NSApplication.shared
            let isOwnWindowVisible: Bool
            if let window = hostWindowBox.window {
                isOwnWindowVisible = !isDisplayOrSessionAsleep
                    && !app.isHidden
                    && window.isVisible
                    && !window.isMiniaturized
                    && !(window is NSPanel)
                    && window.occlusionState.contains(.visible)
            } else {
                isOwnWindowVisible = false
            }
            var demand: TunnelManager.TelemetryDemand =
                !isOwnWindowVisible ? .none : (app.isActive ? .realtime : .background)
            if ceiling == .background && demand == .realtime { demand = .background }
            onDemandChanged?(demand)
            tunnel.setTelemetryDemand(demand, for: source)
        }
    }
}

extension View {
    /// Declares that this surface shows live traffic, identified by `source`.
    func telemetryDemand(
        source: String,
        onDemandChanged: ((TunnelManager.TelemetryDemand) -> Void)? = nil
    ) -> some View {
        modifier(TelemetryDemandModifier(source: source, onDemandChanged: onDemandChanged))
    }

    /// Keeps a slow (10 s) traffic history while this surface is visible,
    /// without asking for the 3 s live cadence.
    func backgroundTelemetryDemand(source: String) -> some View {
        modifier(TelemetryDemandModifier(source: source, ceiling: .background))
    }
}
