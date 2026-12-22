import AppKit
import Combine
import Foundation
import SwiftUI

/// Discrete optical presets shown along the Window Transparency slider.
enum AppWindowTransparencyTier: String, CaseIterable, Identifiable, Sendable {
    case solid
    case frosted
    case clear
    case ultraClear

    var id: Self { self }

    var presetValue: Double {
        switch self {
        case .solid: 0.0
        case .frosted: 0.35
        case .clear: 0.70
        case .ultraClear: 1.0
        }
    }

    var localizedTitle: String {
        switch self {
        case .solid: AppLocalization.string("Solid")
        case .frosted: AppLocalization.string("Frosted")
        case .clear: AppLocalization.string("Clear glass")
        case .ultraClear: AppLocalization.string("Crystal")
        }
    }

    static func tier(for transparency: Double) -> AppWindowTransparencyTier {
        let clamped = AppWindowTransparencyController.clamped(transparency)
        if clamped < 0.08 {
            return .solid
        }
        if clamped < 0.58 {
            return .frosted
        }
        if clamped < 0.88 {
            return .clear
        }
        return .ultraClear
    }
}

/// Piecewise-linear optical attenuation curves mapping normalized window
/// transparency (`0.0 = Solid` ... `1.0 = Crystal`) across background blur,
/// tint veil, panel fill, specular stroke boost, and secondary text contrast.
/// Values at `0.35` match AetherRoute's baseline frosted Liquid Glass palette.
enum AetherWindowTransparencyMetrics: Sendable {
    private static func interpolate(_ value: Double, anchors: [(Double, Double)]) -> Double {
        let t = AppWindowTransparencyController.clamped(value)
        guard let first = anchors.first else { return 0 }
        if t <= first.0 {
            return first.1
        }
        for index in 1..<anchors.count {
            let prev = anchors[index - 1]
            let next = anchors[index]
            if t <= next.0 {
                let span = next.0 - prev.0
                guard span > 0 else { return next.1 }
                let fraction = (t - prev.0) / span
                return prev.1 + (next.1 - prev.1) * fraction
            }
        }
        return anchors.last?.1 ?? first.1
    }

    static func backdropBlurAlpha(for transparency: Double) -> Double {
        let t = AppWindowTransparencyController.clamped(transparency)
        if t <= 0.001 {
            return 0.0
        }
        if t <= 0.35 {
            return 1.0
        }
        return interpolate(t, anchors: [(0.35, 1.0), (0.70, 0.56), (1.0, 0.30)])
    }

    static func sidebarBlurAlpha(for transparency: Double) -> Double {
        let t = AppWindowTransparencyController.clamped(transparency)
        if t <= 0.35 {
            return 1.0
        }
        return interpolate(t, anchors: [(0.35, 1.0), (0.70, 0.55), (1.0, 0.20)])
    }

    static func floatingMaterialOpacity(for transparency: Double) -> Double {
        interpolate(
            transparency,
            anchors: [(0.0, 1.0), (0.35, 1.0), (0.70, 0.55), (1.0, 0.28)]
        )
    }

    static func backdropMaterial(for transparency: Double) -> NSVisualEffectView.Material {
        let t = AppWindowTransparencyController.clamped(transparency)
        return t < 0.60 ? .underWindowBackground : .popover
    }

    static func windowBackdropTintAlpha(for transparency: Double, isDark: Bool) -> Double {
        let anchors: [(Double, Double)] = isDark
            ? [(0.0, 1.00), (0.35, 0.48), (0.70, 0.18), (1.0, 0.06)]
            : [(0.0, 1.00), (0.35, 0.44), (0.70, 0.14), (1.0, 0.04)]
        return interpolate(transparency, anchors: anchors)
    }

    static func panelFillAlpha(for transparency: Double, isDark: Bool) -> Double {
        let anchors: [(Double, Double)] = isDark
            ? [(0.0, 1.00), (0.35, 0.46), (0.70, 0.32), (1.0, 0.24)]
            : [(0.0, 1.00), (0.35, 0.64), (0.70, 0.40), (1.0, 0.28)]
        return interpolate(transparency, anchors: anchors)
    }

    static func panelHoverFillAlpha(for transparency: Double, isDark: Bool) -> Double {
        let anchors: [(Double, Double)] = isDark
            ? [(0.0, 1.00), (0.35, 0.60), (0.70, 0.36), (1.0, 0.22)]
            : [(0.0, 1.00), (0.35, 0.78), (0.70, 0.42), (1.0, 0.24)]
        return interpolate(transparency, anchors: anchors)
    }

    static func popoverCardFillAlpha(for transparency: Double, isDark: Bool) -> Double {
        let anchors: [(Double, Double)] = isDark
            ? [(0.0, 1.00), (0.35, 0.44), (0.70, 0.22), (1.0, 0.11)]
            : [(0.0, 1.00), (0.35, 0.64), (0.70, 0.28), (1.0, 0.13)]
        return interpolate(transparency, anchors: anchors)
    }

    static func controlGlassFillAlpha(for transparency: Double, isDark: Bool) -> Double {
        let anchors: [(Double, Double)] = isDark
            ? [(0.0, 1.00), (0.35, 0.52), (0.70, 0.30), (1.0, 0.18)]
            : [(0.0, 1.00), (0.35, 0.76), (0.70, 0.40), (1.0, 0.22)]
        return interpolate(transparency, anchors: anchors)
    }

    static func popoverControlFillAlpha(for transparency: Double, isDark: Bool) -> Double {
        let anchors: [(Double, Double)] = isDark
            ? [(0.0, 0.24), (0.35, 0.14), (0.70, 0.12), (1.0, 0.10)]
            : [(0.0, 0.96), (0.35, 0.72), (0.70, 0.36), (1.0, 0.20)]
        return interpolate(transparency, anchors: anchors)
    }

    static func panelStrokeBoost(for transparency: Double) -> Double {
        interpolate(
            transparency,
            anchors: [(0.0, 0.00), (0.35, 0.00), (0.70, 0.08), (1.0, 0.18)]
        )
    }

    static func secondaryTextContrastBoost(for transparency: Double) -> Double {
        interpolate(
            transparency,
            anchors: [(0.0, 0.00), (0.60, 0.00), (0.70, 0.04), (1.0, 0.12)]
        )
    }
}

/// Thread-safe mirror of the active Window Transparency value so child/nested
/// SwiftUI sheets and popovers never fall back to a stale hardcoded constant.
enum AetherWindowTransparencyRuntimeState {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var storage: Double = AppWindowTransparencyController.defaultTransparency

    static var current: Double {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    static func update(_ value: Double) {
        lock.lock()
        storage = value
        lock.unlock()
    }
}

/// Manages global window translucency independently of Window Atmosphere.
@MainActor
final class AppWindowTransparencyController: ObservableObject {
    static let shared: AppWindowTransparencyController = {
        let instance = AppWindowTransparencyController(defaults: .standard)
        instance.isSharedInstance = true
        AetherWindowTransparencyRuntimeState.update(instance.transparency)
        instance.startObservingAccessibility()
        return instance
    }()

    nonisolated static let storageKey = "AetherRouteWindowTransparency"
    nonisolated static let range: ClosedRange<Double> = 0.0...1.0
    nonisolated static let defaultTransparency: Double = 0.35

    @Published private(set) var transparency: Double

    private let defaults: UserDefaults
    private var isSharedInstance = false
    private var cachedReduceTransparency: Bool
    private var pendingPersistTask: Task<Void, Never>?
    private var windowSyncScheduled = false
    nonisolated(unsafe) private var accessibilityObserver: NSObjectProtocol?
    private let trackedSidebarViews = NSHashTable<NSVisualEffectView>.weakObjects()
    private let trackedPopoverViews = NSHashTable<NSVisualEffectView>.weakObjects()
    private let knownFrostedWindows = NSHashTable<NSWindow>.weakObjects()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.cachedReduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS
        if let envRaw = ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_TRANSPARENCY"],
           let parsed = Double(envRaw), parsed.isFinite {
            self.transparency = Self.clamped(parsed)
            return
        }
#endif
        if let raw = defaults.object(forKey: Self.storageKey) as? Double, raw.isFinite {
            self.transparency = Self.clamped(raw)
        } else {
            self.transparency = Self.defaultTransparency
        }
    }

    deinit {
        pendingPersistTask?.cancel()
        if let accessibilityObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver)
        }
    }

    var tier: AppWindowTransparencyTier {
        AppWindowTransparencyTier.tier(for: transparency)
    }

    var isDefault: Bool {
        abs(transparency - Self.defaultTransparency) < 0.005
    }

    var effectiveTransparency: Double {
        effectiveTransparency(reduceTransparency: cachedReduceTransparency)
    }

    func effectiveTransparency(reduceTransparency: Bool) -> Double {
        reduceTransparency ? 0.0 : transparency
    }

    func setTransparency(_ value: Double) {
        let clampedValue = Self.clamped(value)
        pendingPersistTask?.cancel()
        pendingPersistTask = nil
        let didChange = abs(transparency - clampedValue) > 0.0005
        guard didChange else { return }
        transparency = clampedValue
        defaults.set(clampedValue, forKey: Self.storageKey)
        if isSharedInstance {
            AetherWindowTransparencyRuntimeState.update(clampedValue)
            syncOpenWindows()
        }
    }

    /// Updates live translucency during continuous slider dragging without hitting
    /// `UserDefaults` (`cfprefsd`) synchronously on every drag tick.
    func setTransparencyInteractive(_ value: Double) {
        let clampedValue = Self.clamped(value)
        guard abs(transparency - clampedValue) > 0.0005 else { return }
        transparency = clampedValue
        if isSharedInstance {
            AetherWindowTransparencyRuntimeState.update(clampedValue)
            scheduleSyncOpenWindows()
        }
        scheduleDebouncedPersist()
    }

    /// Flushes the current transparency value to `UserDefaults` immediately when
    /// an interactive drag ends.
    func commitTransparency() {
        pendingPersistTask?.cancel()
        pendingPersistTask = nil
        defaults.set(transparency, forKey: Self.storageKey)
    }

    private func scheduleDebouncedPersist() {
        pendingPersistTask?.cancel()
        pendingPersistTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(200))
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.pendingPersistTask = nil
            self.defaults.set(self.transparency, forKey: Self.storageKey)
        }
    }

    private func scheduleSyncOpenWindows() {
        guard !windowSyncScheduled else { return }
        windowSyncScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.windowSyncScheduled = false
            self.syncOpenWindows()
        }
    }

    func selectTier(_ tier: AppWindowTransparencyTier) {
        setTransparency(tier.presetValue)
    }

    func resetToDefault() {
        setTransparency(Self.defaultTransparency)
    }

    nonisolated static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return defaultTransparency }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    func applyWindowBacking(to window: NSWindow, opaqueBackgroundColor: NSColor) {
        guard !(window is NSPanel) else { return }
        let className = NSStringFromClass(type(of: window))
        if className.contains("StatusBar") || className.contains("Popover") {
            return
        }

        let effective = effectiveTransparency
        let shouldBeOpaque = effective <= 0.001
            || AetherWindowTransparencyMetrics.backdropBlurAlpha(for: effective) >= 0.999
        let targetBackground = shouldBeOpaque ? opaqueBackgroundColor : .clear
        let wasOpaque = window.isOpaque

        if window.isOpaque != shouldBeOpaque {
            window.isOpaque = shouldBeOpaque
        }
        if window.backgroundColor != targetBackground {
            window.backgroundColor = targetBackground
        }
        if wasOpaque != shouldBeOpaque {
            window.invalidateShadow()
        }
    }

    private static let sidebarTintLayerName = "AetherColorStudySidebarTintLayer"

    func syncSidebarBackdrop(in window: NSWindow) {
        let root = window.contentView?.superview ?? window.contentView
        guard let root else { return }
        let effective = effectiveTransparency
        let snap = AetherColorStudyRuntimeState.current
        let isDark = window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let sample = AetherColorStudySpectrum.sample(style: snap.style, position: snap.position, isDark: isDark)

        var effectViews = trackedSidebarViews.allObjects.filter { $0.window === window }
        if effectViews.isEmpty {
            collectVisualEffectViews(in: root, into: &effectViews)
        }
        for view in effectViews {
            let isSidebar = trackedSidebarViews.contains(view) || view.material == .sidebar
            guard isSidebar else { continue }
            trackedSidebarViews.add(view)

            let targetMaterial: NSVisualEffectView.Material
            if effective <= 0.001 {
                targetMaterial = .windowBackground
            } else if effective < 0.65 {
                targetMaterial = .sidebar
            } else {
                targetMaterial = .popover
            }
            if view.material != targetMaterial {
                view.material = targetMaterial
            }

            let targetAlpha: CGFloat = view.subviews.isEmpty
                ? CGFloat(AetherWindowTransparencyMetrics.sidebarBlurAlpha(for: effective))
                : 1.0
            if abs(view.alphaValue - targetAlpha) > 0.001 {
                view.alphaValue = targetAlpha
            }

            // Gently infuse the sidebar glass backdrop with the active Color Study's mineral
            // stage palette so Sidebar and Detail stage read as one unified architectural window.
            view.wantsLayer = true
            if let backingLayer = view.layer {
                let existing = backingLayer.sublayers?.first(where: { $0.name == Self.sidebarTintLayerName })
                if snap.style.isSpectrumTheme {
                    let tintLayer = existing ?? {
                        let created = CALayer()
                        created.name = Self.sidebarTintLayerName
                        created.actions = [
                            "backgroundColor": NSNull(),
                            "bounds": NSNull(),
                            "position": NSNull(),
                            "hidden": NSNull(),
                        ]
                        created.zPosition = -1
                        backingLayer.insertSublayer(created, at: 0)
                        return created
                    }()
                    tintLayer.isHidden = false
                    tintLayer.frame = view.bounds
                    let tintAlpha: Double = effective <= 0.001 ? 0.94 : (isDark ? 0.44 : 0.48)
                    tintLayer.backgroundColor = sample.stageRGB.nsColor(alpha: tintAlpha).cgColor
                } else if let existing {
                    existing.isHidden = true
                }
            }
        }
    }

    func syncMenuBarPopoverBackdrop(in window: NSWindow) {
        let root = window.contentView?.superview ?? window.contentView
        guard let root else { return }
        let effective = effectiveTransparency

        var effectViews = trackedPopoverViews.allObjects.filter { $0.window === window }
        if effectViews.isEmpty {
            collectVisualEffectViews(in: root, into: &effectViews)
        }
        for view in effectViews {
            let isPopoverBacking = trackedPopoverViews.contains(view) || view.blendingMode == .behindWindow
            guard isPopoverBacking else { continue }
            trackedPopoverViews.add(view)

            let targetMaterial: NSVisualEffectView.Material = effective <= 0.001
                ? .windowBackground
                : AetherWindowTransparencyMetrics.backdropMaterial(for: effective)
            if view.material != targetMaterial {
                view.material = targetMaterial
            }

            let targetAlpha: CGFloat = view.subviews.isEmpty
                ? CGFloat(effective <= 0.001 ? 1.0 : AetherWindowTransparencyMetrics.backdropBlurAlpha(for: effective))
                : 1.0
            if abs(view.alphaValue - targetAlpha) > 0.001 {
                view.alphaValue = targetAlpha
            }
        }
    }

    func refreshColorStudyWindowSurfaces() {
        syncOpenWindows()
        for window in NSApplication.shared.windows {
            guard let root = window.contentView else { continue }
            var stack: [NSView] = [root]
            while let current = stack.popLast() {
                if let frosted = current as? AetherFrostedBackdropNSView {
                    frosted.updateBackdropTint(
                        transparency: effectiveTransparency,
                        colorStudy: AetherColorStudyRuntimeState.current
                    )
                } else if let solidOptics = current as? AetherSolidStageOpticsNSView {
                    solidOptics.updateOptics(colorStudy: AetherColorStudyRuntimeState.current)
                }
                if current is NSSegmentedControl {
                    current.needsDisplay = true
                }
                stack.append(contentsOf: current.subviews)
            }
        }
    }

    private func syncOpenWindows() {
        for window in NSApplication.shared.windows {
            let className = NSStringFromClass(type(of: window))
            if className.contains("StatusBar") {
                continue
            }
            if className.contains("Popover") {
                syncMenuBarPopoverBackdrop(in: window)
                continue
            }
            guard !(window is NSPanel) else { continue }
            let identifier = window.identifier?.rawValue ?? ""
            let isManagedChromeWindow = identifier == "main"
                || identifier.hasPrefix("main-")
                || className.localizedCaseInsensitiveContains("Settings")
                || knownFrostedWindows.contains(window)
                || {
                    let found = windowHasFrostedBackdrop(window)
                    if found {
                        knownFrostedWindows.add(window)
                    }
                    return found
                }()
            guard isManagedChromeWindow else { continue }

            applyWindowBacking(to: window, opaqueBackgroundColor: AetherVisual.stageCanvasNSColor)
            syncSidebarBackdrop(in: window)
        }
    }

    private func windowHasFrostedBackdrop(_ window: NSWindow) -> Bool {
        guard let root = window.contentView else { return false }
        var stack: [NSView] = [root]
        while let current = stack.popLast() {
            if current is AetherFrostedBackdropNSView {
                return true
            }
            stack.append(contentsOf: current.subviews)
        }
        return false
    }

    private func collectVisualEffectViews(in view: NSView, into result: inout [NSVisualEffectView]) {
        if let effectView = view as? NSVisualEffectView, !(effectView is AetherFrostedBackdropNSView) {
            result.append(effectView)
        }
        for subview in view.subviews {
            collectVisualEffectViews(in: subview, into: &result)
        }
    }

    private func startObservingAccessibility() {
        guard accessibilityObserver == nil else { return }
        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.cachedReduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
                self.refreshColorStudyWindowSurfaces()
            }
        }
    }
}
