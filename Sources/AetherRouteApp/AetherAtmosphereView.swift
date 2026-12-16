import AppKit
import QuartzCore
import SwiftUI

// MARK: - Ambient Backdrop View (Detail ZStack & Menu Bar Popover)

/// Native CoreAnimation `CALayer` + `CABasicAnimation` ambient backdrop.
/// Uses `wantsUpdateLayer = true`, `makeBackingLayer()`, and `layerContentsRedrawPolicy = .never`
/// so AppKit never allocates an `_NSBackingLayer` Retina bitmap surface.
struct AetherAtmosphereBackdropView: View {
    @ObservedObject private var controller: AppAtmosphereController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible

    var overrideStyle: AppAtmosphereStyle? = nil
    var isLive: Bool = true
    var isCompact: Bool = false

    init(
        overrideStyle: AppAtmosphereStyle? = nil,
        isLive: Bool = true,
        isCompact: Bool = false,
        controller: AppAtmosphereController = .shared
    ) {
        self.overrideStyle = overrideStyle
        self.isLive = isLive
        self.isCompact = isCompact
        self._controller = ObservedObject(wrappedValue: controller)
    }

    private var activeStyle: AppAtmosphereStyle {
        overrideStyle ?? controller.style
    }

    var body: some View {
        let style = activeStyle
        if style.isVisible {
            let isPaused = AetherVisual.isReduceMotionEffective(reduceMotion)
                || !isLive
                || !isMainWindowVisible
                || controlActiveState == .inactive
            AtmosphereBackdropRepresentable(
                style: style,
                isPaused: isPaused,
                isCompact: isCompact
            )
            .equatable()
            .opacity(overrideStyle == nil ? controller.intensity : 1.0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct AtmosphereBackdropRepresentable: NSViewRepresentable, Equatable {
    let style: AppAtmosphereStyle
    let isPaused: Bool
    let isCompact: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.style == rhs.style && lhs.isPaused == rhs.isPaused && lhs.isCompact == rhs.isCompact
    }

    func makeNSView(context: Context) -> AtmosphereBackdropNSView {
        let view = AtmosphereBackdropNSView()
        view.configure(style: style, isPaused: isPaused, isCompact: isCompact)
        return view
    }

    func updateNSView(_ nsView: AtmosphereBackdropNSView, context: Context) {
        nsView.configure(style: style, isPaused: isPaused, isCompact: isCompact)
    }
}

private final class AtmosphereBackdropNSView: NSView {
    private var currentStyle: AppAtmosphereStyle?
    private var currentCompact: Bool?
    private var currentPaused: Bool = false
    private var lastLayoutSize: CGSize = .zero
    private var lastAppearanceName: NSAppearance.Name?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {}

    override func makeBackingLayer() -> CALayer {
        let layer = CALayer()
        layer.masksToBounds = true
        layer.isOpaque = false
        return layer
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rebuildIfNeeded(force: true)
    }

    override func layout() {
        super.layout()
        rebuildIfNeeded(force: false)
    }

    func configure(style: AppAtmosphereStyle, isPaused: Bool, isCompact: Bool) {
        let styleChanged = currentStyle != style || currentCompact != isCompact
        currentStyle = style
        currentCompact = isCompact
        currentPaused = isPaused

        if styleChanged {
            rebuildIfNeeded(force: true)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.speed = currentPaused ? 0 : 1
        CATransaction.commit()
    }

    private func rebuildIfNeeded(force: Bool) {
        guard let root = layer, let style = currentStyle else { return }
        let size = bounds.size
        guard size.width >= 4, size.height >= 4 else { return }
        let appearanceMatch = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        if !force,
           lastLayoutSize == size,
           lastAppearanceName == appearanceMatch {
            return
        }
        lastLayoutSize = size
        lastAppearanceName = appearanceMatch

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        AtmosphereLayerBuilder.populateBackdrop(
            root: root,
            size: size,
            style: style,
            appearance: effectiveAppearance,
            isCompact: currentCompact ?? false,
            isPaused: currentPaused
        )
        CATransaction.commit()
    }
}

// MARK: - Bottom Edge Horizon / Ground Accumulation View (Menu Bar & Swatches)

struct AetherAtmosphereGroundView: View {
    @ObservedObject private var controller: AppAtmosphereController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible

    var overrideStyle: AppAtmosphereStyle? = nil
    var isLive: Bool = true
    var isCompact: Bool = false
    var showForWinter: Bool = false

    init(
        overrideStyle: AppAtmosphereStyle? = nil,
        isLive: Bool = true,
        isCompact: Bool = false,
        showForWinter: Bool = false,
        controller: AppAtmosphereController = .shared
    ) {
        self.overrideStyle = overrideStyle
        self.isLive = isLive
        self.isCompact = isCompact
        self.showForWinter = showForWinter
        self._controller = ObservedObject(wrappedValue: controller)
    }

    private var activeStyle: AppAtmosphereStyle {
        overrideStyle ?? controller.style
    }

    var body: some View {
        let style = activeStyle
        if style.isVisible && (style != .winter || showForWinter) {
            let isPaused = AetherVisual.isReduceMotionEffective(reduceMotion)
                || !isLive
                || !isMainWindowVisible
                || controlActiveState == .inactive
            AtmosphereGroundRepresentable(style: style, isPaused: isPaused)
                .equatable()
                .opacity(overrideStyle == nil ? controller.intensity : 1.0)
                .frame(maxWidth: .infinity)
                .frame(height: isCompact ? AetherVisual.atmosphereMenuBarGroundHeight : AetherVisual.atmosphereGroundHeight)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Hero Top-Edge Optical Accents (Winter Snow Default 1:1 + 6 Optical Edge Styles)

/// Organic multi-octave tapered snowbank or `@VaneAILab` Liquid Glass optical accent
/// resting cleanly along `ConnectionHero`'s rounded upper edge without ever overlapping
/// lower list copy.
struct AetherHeroTopSnowRidgeView: View {
    @ObservedObject private var controller: AppAtmosphereController
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    var overrideStyle: AppAtmosphereStyle? = nil

    init(
        overrideStyle: AppAtmosphereStyle? = nil,
        controller: AppAtmosphereController = .shared
    ) {
        self.overrideStyle = overrideStyle
        self._controller = ObservedObject(wrappedValue: controller)
    }

    private var activeStyle: AppAtmosphereStyle {
        overrideStyle ?? controller.style
    }

    var body: some View {
        let style = activeStyle
        if style.isVisible {
            let isDark = colorScheme == .dark
            Group {
                if style == .winter {
                    Image(decorative: AtmosphereSpriteCache.heroSnowbank(isDark: isDark), scale: 2.0)
                        .resizable()
                } else {
                    let isPaused = AetherVisual.isReduceMotionEffective(reduceMotion)
                        || !isMainWindowVisible
                        || controlActiveState == .inactive
                    AtmosphereHeroTopRepresentable(style: style, isPaused: isPaused)
                        .equatable()
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: AetherVisual.atmosphereHeroSnowHeight)
            .padding(.horizontal, AetherVisual.panelRadius)
            .opacity(overrideStyle == nil ? controller.intensity : 1.0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct AtmosphereHeroTopRepresentable: NSViewRepresentable, Equatable {
    let style: AppAtmosphereStyle
    let isPaused: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.style == rhs.style && lhs.isPaused == rhs.isPaused
    }

    func makeNSView(context: Context) -> AtmosphereHeroTopNSView {
        let view = AtmosphereHeroTopNSView()
        view.configure(style: style, isPaused: isPaused)
        return view
    }

    func updateNSView(_ nsView: AtmosphereHeroTopNSView, context: Context) {
        nsView.configure(style: style, isPaused: isPaused)
    }
}

private final class AtmosphereHeroTopNSView: NSView {
    private var currentStyle: AppAtmosphereStyle?
    private var currentPaused: Bool = false
    private var lastLayoutSize: CGSize = .zero
    private var lastAppearanceName: NSAppearance.Name?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {}

    override func makeBackingLayer() -> CALayer {
        let layer = CALayer()
        layer.masksToBounds = false
        layer.isOpaque = false
        return layer
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rebuildIfNeeded(force: true)
    }

    override func layout() {
        super.layout()
        rebuildIfNeeded(force: false)
    }

    func configure(style: AppAtmosphereStyle, isPaused: Bool) {
        let changed = currentStyle != style
        currentStyle = style
        currentPaused = isPaused
        if changed {
            rebuildIfNeeded(force: true)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.speed = currentPaused ? 0 : 1
        CATransaction.commit()
    }

    private func rebuildIfNeeded(force: Bool) {
        guard let root = layer, let style = currentStyle else { return }
        let size = bounds.size
        guard size.width >= 8, size.height >= 2 else { return }
        let appearanceMatch = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        if !force,
           lastLayoutSize == size,
           lastAppearanceName == appearanceMatch {
            return
        }
        lastLayoutSize = size
        lastAppearanceName = appearanceMatch

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        AtmosphereLayerBuilder.populateHeroTop(
            root: root,
            size: size,
            style: style,
            appearance: effectiveAppearance,
            isPaused: currentPaused
        )
        CATransaction.commit()
    }
}

private struct AtmosphereGroundRepresentable: NSViewRepresentable, Equatable {
    let style: AppAtmosphereStyle
    let isPaused: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.style == rhs.style && lhs.isPaused == rhs.isPaused
    }

    func makeNSView(context: Context) -> AtmosphereGroundNSView {
        let view = AtmosphereGroundNSView()
        view.configure(style: style, isPaused: isPaused)
        return view
    }

    func updateNSView(_ nsView: AtmosphereGroundNSView, context: Context) {
        nsView.configure(style: style, isPaused: isPaused)
    }
}

private final class AtmosphereGroundNSView: NSView {
    private var currentStyle: AppAtmosphereStyle?
    private var currentPaused: Bool = false
    private var lastLayoutSize: CGSize = .zero
    private var lastAppearanceName: NSAppearance.Name?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {}

    override func makeBackingLayer() -> CALayer {
        let layer = CALayer()
        layer.masksToBounds = true
        layer.isOpaque = false
        return layer
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rebuildIfNeeded(force: true)
    }

    override func layout() {
        super.layout()
        rebuildIfNeeded(force: false)
    }

    func configure(style: AppAtmosphereStyle, isPaused: Bool) {
        let changed = currentStyle != style
        currentStyle = style
        currentPaused = isPaused
        if changed {
            rebuildIfNeeded(force: true)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.speed = currentPaused ? 0 : 1
        CATransaction.commit()
    }

    private func rebuildIfNeeded(force: Bool) {
        guard let root = layer, let style = currentStyle else { return }
        let size = bounds.size
        guard size.width >= 4, size.height >= 2 else { return }
        let appearanceMatch = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        if !force,
           lastLayoutSize == size,
           lastAppearanceName == appearanceMatch {
            return
        }
        lastLayoutSize = size
        lastAppearanceName = appearanceMatch

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        AtmosphereLayerBuilder.populateGround(
            root: root,
            size: size,
            style: style,
            appearance: effectiveAppearance,
            isPaused: currentPaused
        )
        CATransaction.commit()
    }
}

// MARK: - Shared Pure GPU CoreAnimation Layer Builders

@MainActor
private enum AtmosphereLayerBuilder {
    static func populateBackdrop(
        root: CALayer,
        size: CGSize,
        style: AppAtmosphereStyle,
        appearance: NSAppearance,
        isCompact: Bool,
        isPaused: Bool
    ) {
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        let pal = AetherVisual.AtmospherePalette.forStyle(style)
        let appKey = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? "dark" : "light"

        var skyTop = NSColor.clear.cgColor
        var skyMid = NSColor.clear.cgColor
        var p1 = NSColor.clear.cgColor
        var p2 = NSColor.clear.cgColor
        var p3 = NSColor.clear.cgColor
        var p4 = NSColor.clear.cgColor
        appearance.performAsCurrentDrawingAppearance {
            skyTop = pal.skyTopNS.cgColor
            skyMid = pal.skyMidNS.cgColor
            p1 = pal.particlePrimaryNS.cgColor
            p2 = pal.particleSecondaryNS.cgColor
            p3 = pal.particleTertiaryNS.cgColor
            p4 = pal.particleQuaternaryNS.cgColor
        }

        if style.isVisible {
            let skyWash = CALayer()
            skyWash.frame = CGRect(x: 0, y: size.height * 0.34, width: size.width, height: size.height * 0.66)
            skyWash.contents = AtmosphereSpriteCache.verticalSkyGradient(
                key: "sky-\(style.rawValue)-\(appKey)",
                topColor: skyTop,
                midColor: skyMid
            )
            skyWash.contentsGravity = .resize
            root.addSublayer(skyWash)
        }

        switch style {
        case .winter:
            buildWinterSnow(in: root, size: size, colors: [p1, p2, p3], appKey: appKey, isCompact: isCompact)
        case .prism:
            buildPrismRefraction(in: root, size: size, rays: [p1, p2, p3], glintColor: p4, appKey: appKey, isCompact: isCompact)
        case .caustics:
            buildLiquidCaustics(in: root, size: size, bands: [p1, p2, p3], bubbleColor: p4, appKey: appKey, isCompact: isCompact)
        case .aurora:
            buildSilkAurora(in: root, size: size, ribbons: [p1, p2, p3], starColor: p4, appKey: appKey, isCompact: isCompact)
        case .rain:
            buildGlassRain(in: root, size: size, streaks: [p1, p2, p3], headColor: p4, appKey: appKey, isCompact: isCompact)
        case .aether:
            buildOrbitalPulse(in: root, size: size, packets: [p1, p2], orbitColor: p3, nodeColor: p4, appKey: appKey, isCompact: isCompact)
        case .amber:
            buildWarmAmber(in: root, size: size, colors: [p1, p2, p3, p4], appKey: appKey, isCompact: isCompact)
        case .none:
            break
        }
        root.speed = isPaused ? 0 : 1
    }

    static func populateHeroTop(
        root: CALayer,
        size: CGSize,
        style: AppAtmosphereStyle,
        appearance: NSAppearance,
        isPaused: Bool
    ) {
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard style.isVisible, style != .winter else {
            root.speed = 0
            return
        }

        let pal = AetherVisual.AtmospherePalette.forStyle(style)
        let appKey = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? "dark" : "light"
        var p1 = NSColor.clear.cgColor
        var p2 = NSColor.clear.cgColor
        var p3 = NSColor.clear.cgColor
        var gTop = NSColor.clear.cgColor
        var gRim = NSColor.clear.cgColor
        var spec = NSColor.clear.cgColor
        appearance.performAsCurrentDrawingAppearance {
            p1 = pal.particlePrimaryNS.cgColor
            p2 = pal.particleSecondaryNS.cgColor
            p3 = pal.particleTertiaryNS.cgColor
            gTop = pal.groundTopNS.cgColor
            gRim = pal.groundRimNS.cgColor
            spec = pal.cornerSpecularNS.cgColor
        }
        let clear = NSColor.clear.cgColor
        let rimY: CGFloat = 2.4

        switch style {
        case .prism:
            let baseRim = CAGradientLayer()
            baseRim.frame = CGRect(x: 0, y: rimY, width: size.width, height: 1.5)
            baseRim.colors = [clear, p1, p2, p3, clear]
            baseRim.locations = [0.0, 0.22, 0.50, 0.78, 1.0]
            baseRim.startPoint = CGPoint(x: 0, y: 0.5)
            baseRim.endPoint = CGPoint(x: 1, y: 0.5)
            root.addSublayer(baseRim)

            let sweepHolder = CALayer()
            sweepHolder.frame = CGRect(x: 0, y: rimY - 0.5, width: size.width, height: 8)
            sweepHolder.masksToBounds = true
            let w = max(90, size.width * 0.40)
            let sweep = CAGradientLayer()
            sweep.frame = CGRect(x: -w, y: 0, width: w, height: 4)
            sweep.colors = [clear, p1, spec, p3, clear]
            sweep.locations = [0.0, 0.28, 0.52, 0.76, 1.0]
            sweep.startPoint = CGPoint(x: 0, y: 0.5)
            sweep.endPoint = CGPoint(x: 1, y: 0.5)
            let anim = CABasicAnimation(keyPath: "position.x")
            anim.fromValue = -w * 0.5
            anim.toValue = size.width + w * 0.5
            anim.duration = 7.4
            anim.repeatCount = .infinity
            anim.isRemovedOnCompletion = false
            anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            sweep.add(anim, forKey: "prismTopSweep")
            sweepHolder.addSublayer(sweep)
            root.addSublayer(sweepHolder)

        case .caustics:
            let meniscus = CALayer()
            meniscus.frame = CGRect(origin: .zero, size: size)
            meniscus.contentsScale = 2.0
            meniscus.contents = AtmosphereSpriteCache.heroMeniscusCGImage(
                key: "hero-meniscus-\(appKey)-\(Int(size.width))",
                size: size,
                fillColor: gTop,
                rimColor: gRim,
                specColor: spec
            )
            root.addSublayer(meniscus)

            let gleamW = max(64, size.width * 0.24)
            let gleam = CAGradientLayer()
            gleam.frame = CGRect(x: size.width * 0.18, y: rimY + 0.5, width: gleamW, height: 3.5)
            gleam.colors = [clear, gRim, spec, gRim, clear]
            gleam.startPoint = CGPoint(x: 0, y: 0.5)
            gleam.endPoint = CGPoint(x: 1, y: 0.5)
            let sway = CABasicAnimation(keyPath: "position.x")
            sway.fromValue = size.width * 0.24
            sway.toValue = size.width * 0.76
            sway.duration = 6.2
            sway.autoreverses = true
            sway.repeatCount = .infinity
            sway.isRemovedOnCompletion = false
            sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            gleam.add(sway, forKey: "causticTopGleam")
            root.addSublayer(gleam)

        case .aurora:
            let aura = CAGradientLayer()
            aura.frame = CGRect(x: size.width * 0.04, y: rimY, width: size.width * 0.92, height: size.height - rimY)
            aura.colors = [gTop, gRim, clear]
            aura.locations = [0.0, 0.35, 1.0]
            aura.startPoint = CGPoint(x: 0.5, y: 0.0)
            aura.endPoint = CGPoint(x: 0.5, y: 1.0)
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 0.55
            breathe.toValue = 0.95
            breathe.duration = 5.4
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.isRemovedOnCompletion = false
            aura.add(breathe, forKey: "auroraTopBreathe")
            root.addSublayer(aura)

            let ridge = CAGradientLayer()
            ridge.frame = CGRect(x: 0, y: rimY, width: size.width, height: 1.5)
            ridge.colors = [clear, p1, p2, p3, clear]
            ridge.locations = [0.0, 0.20, 0.52, 0.82, 1.0]
            ridge.startPoint = CGPoint(x: 0, y: 0.5)
            ridge.endPoint = CGPoint(x: 1, y: 0.5)
            root.addSublayer(ridge)

        case .rain:
            let beads = CALayer()
            beads.frame = CGRect(origin: .zero, size: size)
            beads.contentsScale = 2.0
            beads.contents = AtmosphereSpriteCache.heroRainBeadsCGImage(
                key: "hero-rainbeads-\(appKey)-\(Int(size.width))",
                size: size,
                rimColor: gRim,
                fillColor: gTop,
                specColor: spec
            )
            root.addSublayer(beads)

        case .aether:
            let rail = CAGradientLayer()
            rail.frame = CGRect(x: 0, y: rimY, width: size.width, height: 1.1)
            rail.colors = [clear, p1, p2, p1, clear]
            rail.locations = [0.0, 0.16, 0.5, 0.84, 1.0]
            rail.startPoint = CGPoint(x: 0, y: 0.5)
            rail.endPoint = CGPoint(x: 1, y: 0.5)
            root.addSublayer(rail)

            let railClip = CALayer()
            railClip.frame = CGRect(x: 0, y: rimY - 0.5, width: size.width, height: 3.0)
            railClip.masksToBounds = true
            for offset in [0.0, 1.9] {
                let pkt = CAGradientLayer()
                pkt.frame = CGRect(x: -44, y: 0.3, width: 42, height: 2.2)
                pkt.colors = [clear, p1, spec]
                pkt.startPoint = CGPoint(x: 0, y: 0.5)
                pkt.endPoint = CGPoint(x: 1, y: 0.5)
                let anim = CABasicAnimation(keyPath: "position.x")
                anim.fromValue = -22
                anim.toValue = size.width + 22
                anim.duration = 3.8
                anim.beginTime = CACurrentMediaTime() + offset
                anim.repeatCount = .infinity
                anim.isRemovedOnCompletion = false
                pkt.add(anim, forKey: "heroFiber")
                railClip.addSublayer(pkt)
            }
            root.addSublayer(railClip)

        case .amber:
            let glow = CAGradientLayer()
            glow.frame = CGRect(x: size.width * 0.06, y: rimY, width: size.width * 0.88, height: size.height - rimY - 1)
            glow.colors = [gTop, gRim.copy(alpha: 0.25) ?? gTop, clear]
            glow.locations = [0.0, 0.42, 1.0]
            glow.startPoint = CGPoint(x: 0.5, y: 0.0)
            glow.endPoint = CGPoint(x: 0.5, y: 1.0)
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 0.72
            breathe.toValue = 1.0
            breathe.duration = 6.0
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.isRemovedOnCompletion = false
            glow.add(breathe, forKey: "amberTopGlow")
            root.addSublayer(glow)

            let rim = CAGradientLayer()
            rim.frame = CGRect(x: 0, y: rimY, width: size.width, height: 1.3)
            rim.colors = [clear, gRim, spec, gRim, clear]
            rim.locations = [0.0, 0.24, 0.5, 0.76, 1.0]
            rim.startPoint = CGPoint(x: 0, y: 0.5)
            rim.endPoint = CGPoint(x: 1, y: 0.5)
            root.addSublayer(rim)

        case .winter, .none:
            break
        }
        root.speed = isPaused ? 0 : 1
    }

    static func populateGround(
        root: CALayer,
        size: CGSize,
        style: AppAtmosphereStyle,
        appearance: NSAppearance,
        isPaused: Bool
    ) {
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        let pal = AetherVisual.AtmospherePalette.forStyle(style)
        var gTop = NSColor.clear.cgColor
        var gMid = NSColor.clear.cgColor
        var gBot = NSColor.clear.cgColor
        var gRim = NSColor.clear.cgColor
        var spec = NSColor.clear.cgColor
        appearance.performAsCurrentDrawingAppearance {
            gTop = pal.groundTopNS.cgColor
            gMid = pal.groundMidNS.cgColor
            gBot = pal.groundBottomNS.cgColor
            gRim = pal.groundRimNS.cgColor
            spec = pal.cornerSpecularNS.cgColor
        }
        let clear = NSColor.clear.cgColor

        switch style {
        case .winter:
            let appKey = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? "dark" : "light"
            let snowLayer = CALayer()
            snowLayer.frame = CGRect(origin: .zero, size: size)
            snowLayer.contentsScale = 2.0
            snowLayer.contents = AtmosphereSpriteCache.winterSnowbankCGImage(
                key: "ground-snow-\(appKey)-\(Int(size.width))x\(Int(size.height))",
                size: size,
                taperEdges: false,
                topColor: gTop,
                midColor: gMid,
                botColor: gBot,
                rimColor: gRim
            )
            root.addSublayer(snowLayer)

        case .prism:
            let wash = CAGradientLayer()
            wash.frame = CGRect(origin: .zero, size: size)
            wash.colors = [clear, gTop, gMid]
            wash.startPoint = CGPoint(x: 0.5, y: 1.0)
            wash.endPoint = CGPoint(x: 0.5, y: 0.0)
            root.addSublayer(wash)

            let hairline = CAGradientLayer()
            hairline.frame = CGRect(x: 0, y: size.height * 0.34, width: size.width, height: 1.2)
            hairline.colors = [clear, gTop, gRim, gBot, clear]
            hairline.locations = [0.0, 0.22, 0.5, 0.78, 1.0]
            hairline.startPoint = CGPoint(x: 0, y: 0.5)
            hairline.endPoint = CGPoint(x: 1, y: 0.5)
            root.addSublayer(hairline)

        case .aurora:
            let wash = CAGradientLayer()
            wash.frame = CGRect(origin: .zero, size: size)
            wash.colors = [clear, gTop, gMid]
            wash.startPoint = CGPoint(x: 0.5, y: 1.0)
            wash.endPoint = CGPoint(x: 0.5, y: 0.0)
            root.addSublayer(wash)

            let horizon = CAGradientLayer()
            horizon.frame = CGRect(x: 0, y: size.height * 0.36, width: size.width, height: 1.1)
            horizon.colors = [clear, gTop, gRim, gBot, clear]
            horizon.startPoint = CGPoint(x: 0, y: 0.5)
            horizon.endPoint = CGPoint(x: 1, y: 0.5)
            root.addSublayer(horizon)

        case .caustics:
            let wash = CAGradientLayer()
            wash.frame = CGRect(origin: .zero, size: size)
            wash.colors = [clear, gTop, gMid]
            wash.startPoint = CGPoint(x: 0.5, y: 1.0)
            wash.endPoint = CGPoint(x: 0.5, y: 0.0)
            root.addSublayer(wash)

            let horizon = CAGradientLayer()
            horizon.frame = CGRect(x: 0, y: size.height * 0.30, width: size.width, height: AetherVisual.atmosphereHairlineWidth)
            horizon.colors = [clear, gRim, spec, gRim, clear]
            horizon.startPoint = CGPoint(x: 0, y: 0.5)
            horizon.endPoint = CGPoint(x: 1, y: 0.5)
            root.addSublayer(horizon)

            for i in 0..<5 {
                let rx: CGFloat = 24 + CGFloat(i % 3) * 8
                let ry: CGFloat = 5
                let cx = ((CGFloat(i) + 0.5) / 5.0) * size.width
                let pool = CAGradientLayer()
                pool.type = .radial
                pool.frame = CGRect(x: cx - rx, y: 2, width: rx * 2, height: ry * 2)
                pool.colors = [gBot, gMid, clear]
                pool.startPoint = CGPoint(x: 0.5, y: 0.5)
                pool.endPoint = CGPoint(x: 1.0, y: 1.0)

                let anim = CABasicAnimation(keyPath: "position.x")
                anim.fromValue = pool.position.x - 10
                anim.toValue = pool.position.x + 10
                anim.duration = 4.2 + Double(i) * 0.7
                anim.autoreverses = true
                anim.repeatCount = .infinity
                anim.isRemovedOnCompletion = false
                anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                pool.add(anim, forKey: "causticPool")
                root.addSublayer(pool)
            }

        case .rain:
            let wash = CAGradientLayer()
            wash.frame = CGRect(origin: .zero, size: size)
            wash.colors = [clear, gTop, gMid]
            wash.startPoint = CGPoint(x: 0.5, y: 1.0)
            wash.endPoint = CGPoint(x: 0.5, y: 0.0)
            root.addSublayer(wash)

            for i in 0..<4 {
                let cx = (0.16 + seededUnit(i, salt: 71) * 0.68) * size.width
                let cy = size.height * 0.28
                let rw: CGFloat = 26
                let rh: CGFloat = 6
                let ripple = CAShapeLayer()
                ripple.bounds = CGRect(x: 0, y: 0, width: rw, height: rh)
                ripple.position = CGPoint(x: cx, y: cy)
                ripple.path = CGPath(ellipseIn: ripple.bounds, transform: nil)
                ripple.fillColor = nil
                ripple.strokeColor = gRim
                ripple.lineWidth = 0.9

                let scale = CABasicAnimation(keyPath: "transform.scale")
                scale.fromValue = 0.35
                scale.toValue = 1.45
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0.70
                fade.toValue = 0.0
                let group = CAAnimationGroup()
                group.animations = [scale, fade]
                group.duration = 2.6 + Double(i % 2) * 0.6
                group.timeOffset = Double(i) * 0.85
                group.repeatCount = .infinity
                group.isRemovedOnCompletion = false
                ripple.add(group, forKey: "rainSillRipple")
                root.addSublayer(ripple)
            }

        case .aether:
            let wash = CAGradientLayer()
            wash.frame = CGRect(origin: .zero, size: size)
            wash.colors = [clear, gTop, gMid]
            wash.startPoint = CGPoint(x: 0.5, y: 1.0)
            wash.endPoint = CGPoint(x: 0.5, y: 0.0)
            root.addSublayer(wash)

            let railY = size.height * 0.38
            let rail = CAGradientLayer()
            rail.frame = CGRect(x: 0, y: railY, width: size.width, height: AetherVisual.atmosphereHairlineWidth)
            rail.colors = [clear, gRim, gRim, clear]
            rail.startPoint = CGPoint(x: 0, y: 0.5)
            rail.endPoint = CGPoint(x: 1, y: 0.5)
            root.addSublayer(rail)

            for offset in [0.0, 2.2] {
                let packet = CAGradientLayer()
                packet.frame = CGRect(x: -36, y: railY - 0.5, width: 32, height: 1.8)
                packet.colors = [clear, gRim, spec]
                packet.startPoint = CGPoint(x: 0, y: 0.5)
                packet.endPoint = CGPoint(x: 1, y: 0.5)

                let anim = CABasicAnimation(keyPath: "position.x")
                anim.fromValue = -20
                anim.toValue = size.width + 20
                anim.duration = 4.2
                anim.beginTime = CACurrentMediaTime() + offset
                anim.repeatCount = .infinity
                anim.isRemovedOnCompletion = false
                packet.add(anim, forKey: "aetherPacket")
                root.addSublayer(packet)
            }

        case .amber:
            let wash = CAGradientLayer()
            wash.frame = CGRect(origin: .zero, size: size)
            wash.colors = [clear, gTop, gMid]
            wash.startPoint = CGPoint(x: 0.5, y: 1.0)
            wash.endPoint = CGPoint(x: 0.5, y: 0.0)
            root.addSublayer(wash)

            let rim = CAGradientLayer()
            rim.frame = CGRect(x: 0, y: size.height * 0.36, width: size.width, height: 1.0)
            rim.colors = [clear, gRim, spec, gRim, clear]
            rim.startPoint = CGPoint(x: 0, y: 0.5)
            rim.endPoint = CGPoint(x: 1, y: 0.5)
            root.addSublayer(rim)

        case .none:
            break
        }
        root.speed = isPaused ? 0 : 1
    }

    private static func buildWinterSnow(in root: CALayer, size: CGSize, colors: [CGColor], appKey: String, isCompact: Bool) {
        let count = isCompact ? 12 : 22
        let sharpSprites = colors.enumerated().map { idx, cgColor in
            AtmosphereSpriteCache.radialCircle(key: "winter-\(appKey)-\(idx)", size: 16, innerStop: 0.22, cgColor: cgColor)
        }
        let softSprite = AtmosphereSpriteCache.radialCircle(key: "winter-bokeh-\(appKey)", size: 24, innerStop: 0.04, cgColor: colors[1 % colors.count])

        for i in 0..<count {
            let phaseY = seededUnit(i, salt: 1)
            let baseX = seededUnit(i, salt: 2) * size.width
            let isFar = i < (isCompact ? 4 : 7)
            let isNear = !isCompact && i >= 18

            let dia: CGFloat
            let fallDur: Double
            let alpha: Float
            let drift: CGFloat
            if isFar {
                dia = CGFloat(1.6 + seededUnit(i, salt: 3) * 0.7)
                fallDur = 20.0 + seededUnit(i, salt: 4) * 8.0
                alpha = Float(0.42 + seededUnit(i, salt: 6) * 0.18)
                drift = 0
            } else if isNear {
                dia = CGFloat(4.4 + seededUnit(i, salt: 3) * 1.4)
                fallDur = 9.0 + seededUnit(i, salt: 4) * 4.0
                alpha = Float(0.48 + seededUnit(i, salt: 6) * 0.24)
                drift = CGFloat(10 + seededUnit(i, salt: 7) * 12) * (i % 2 == 0 ? 1 : -1)
            } else {
                dia = CGFloat(2.6 + seededUnit(i, salt: 3) * 1.2)
                fallDur = 13.0 + seededUnit(i, salt: 4) * 6.0
                alpha = Float(0.68 + seededUnit(i, salt: 6) * 0.22)
                drift = CGFloat(8 + seededUnit(i, salt: 7) * 10) * (i % 2 == 0 ? 1 : -1)
            }

            let flake = CALayer()
            flake.bounds = CGRect(x: 0, y: 0, width: dia, height: dia)
            flake.position = CGPoint(x: baseX, y: size.height * phaseY)
            flake.contents = isNear ? softSprite : sharpSprites[i % sharpSprites.count]
            flake.opacity = alpha

            let fall = CABasicAnimation(keyPath: "position")
            fall.fromValue = NSValue(point: CGPoint(x: baseX - drift, y: size.height + 8))
            fall.toValue = NSValue(point: CGPoint(x: baseX + drift, y: -8))
            fall.duration = fallDur
            fall.timeOffset = fallDur * phaseY
            fall.repeatCount = .infinity
            fall.isRemovedOnCompletion = false
            flake.add(fall, forKey: "snowFall")
            root.addSublayer(flake)
        }
    }

    private static func buildPrismRefraction(in root: CALayer, size: CGSize, rays: [CGColor], glintColor: CGColor, appKey: String, isCompact: Bool) {
        let clear = NSColor.clear.cgColor
        let rayConfigs: [(xFrac: CGFloat, yFrac: CGFloat, wFrac: CGFloat, hFrac: CGFloat, dur: CFTimeInterval, drift: CGFloat)] = [
            (0.24, 0.56, 0.24, 1.35, 13.5, size.width * 0.08),
            (0.54, 0.48, 0.28, 1.40, 16.5, -size.width * 0.09),
            (0.80, 0.52, 0.22, 1.35, 14.8, size.width * 0.07),
        ]
        for (idx, cfg) in rayConfigs.enumerated() {
            let beam = CAGradientLayer()
            let w = max(28, size.width * cfg.wFrac)
            let h = max(size.height * cfg.hFrac, 120)
            beam.bounds = CGRect(x: 0, y: 0, width: w, height: h)
            beam.position = CGPoint(x: size.width * cfg.xFrac, y: size.height * cfg.yFrac)
            let c = rays[idx % rays.count]
            beam.colors = [clear, c.copy(alpha: c.alpha * 0.55) ?? c, c, c.copy(alpha: c.alpha * 0.55) ?? c, clear]
            beam.locations = [0.0, 0.30, 0.50, 0.70, 1.0]
            beam.startPoint = CGPoint(x: 0.0, y: 0.5)
            beam.endPoint = CGPoint(x: 1.0, y: 0.5)
            beam.transform = CATransform3DMakeRotation(-.pi * 0.145, 0, 0, 1)

            let drift = CABasicAnimation(keyPath: "position.x")
            drift.fromValue = beam.position.x - cfg.drift
            drift.toValue = beam.position.x + cfg.drift
            drift.duration = cfg.dur
            drift.autoreverses = true
            drift.repeatCount = .infinity
            drift.isRemovedOnCompletion = false
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            beam.add(drift, forKey: "prismBeamDrift")
            root.addSublayer(beam)
        }

        let glintSprite = AtmosphereSpriteCache.fourPointStar(key: "prism-glint-\(appKey)", size: 28, cgColor: glintColor)
        let count = isCompact ? 5 : 14
        for i in 0..<count {
            let dia = CGFloat((isCompact ? 4.5 : 7.0) + seededUnit(i, salt: 51) * (isCompact ? 3.0 : 5.5))
            let glint = CALayer()
            glint.bounds = CGRect(x: 0, y: 0, width: dia, height: dia)
            glint.position = CGPoint(
                x: (0.08 + seededUnit(i, salt: 52) * 0.84) * size.width,
                y: (0.14 + seededUnit(i, salt: 53) * 0.74) * size.height
            )
            glint.contents = glintSprite

            let twinkle = CABasicAnimation(keyPath: "opacity")
            twinkle.fromValue = 0.22
            twinkle.toValue = 0.92
            twinkle.duration = 2.8 + seededUnit(i, salt: 54) * 2.4
            twinkle.timeOffset = seededUnit(i, salt: 55) * 4.0
            twinkle.autoreverses = true
            twinkle.repeatCount = .infinity
            twinkle.isRemovedOnCompletion = false
            glint.add(twinkle, forKey: "prismGlintOpacity")

            let pulse = CABasicAnimation(keyPath: "transform.scale")
            pulse.fromValue = 0.78
            pulse.toValue = 1.15
            pulse.duration = twinkle.duration
            pulse.timeOffset = twinkle.timeOffset
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.isRemovedOnCompletion = false
            glint.add(pulse, forKey: "prismGlintScale")

            root.addSublayer(glint)
        }
    }

    private static func buildSilkAurora(in root: CALayer, size: CGSize, ribbons: [CGColor], starColor: CGColor, appKey: String, isCompact: Bool) {
        let configs: [(xFrac: CGFloat, yFrac: CGFloat, wFrac: CGFloat, dur: CFTimeInterval, drift: CGFloat)] = [
            (0.28, 0.56, 0.56, 7.6, size.width * 0.06),
            (0.56, 0.62, 0.60, 9.4, -size.width * 0.07),
            (0.80, 0.50, 0.50, 8.2, size.width * 0.05),
        ]
        for (idx, cfg) in configs.enumerated() {
            let ribbon = CALayer()
            let w = max(96, size.width * cfg.wFrac)
            let h = max(36, size.height * 0.76)
            ribbon.bounds = CGRect(x: 0, y: 0, width: w, height: h)
            ribbon.position = CGPoint(x: size.width * cfg.xFrac, y: size.height * cfg.yFrac)
            ribbon.contents = AtmosphereSpriteCache.silkAuroraRibbon(
                key: "silk-aurora-\(appKey)-\(idx)",
                cgColor: ribbons[idx % ribbons.count],
                ridgeColor: ribbons[(idx + 1) % ribbons.count]
            )
            ribbon.contentsGravity = .resize

            let sway = CABasicAnimation(keyPath: "position.x")
            sway.fromValue = ribbon.position.x - cfg.drift
            sway.toValue = ribbon.position.x + cfg.drift
            sway.duration = cfg.dur
            sway.autoreverses = true
            sway.repeatCount = .infinity
            sway.isRemovedOnCompletion = false
            sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            ribbon.add(sway, forKey: "auroraSway")

            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 0.68
            breathe.toValue = 1.0
            breathe.duration = cfg.dur * 0.85
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.isRemovedOnCompletion = false
            ribbon.add(breathe, forKey: "auroraOpacity")

            root.addSublayer(ribbon)
        }

        let dotSprite = AtmosphereSpriteCache.radialCircle(key: "aurora-star-\(appKey)", size: 12, innerStop: 0.18, cgColor: starColor)
        let sparkSprite = AtmosphereSpriteCache.fourPointStar(key: "aurora-spark-\(appKey)", size: 22, cgColor: starColor)
        let starCount = isCompact ? 6 : 15
        for i in 0..<starCount {
            let isFourPoint = (i % 4 == 0)
            let dia = CGFloat(isFourPoint ? (isCompact ? 5.0 : 8.0) : (2.2 + seededUnit(i, salt: 11) * 1.4))
            let star = CALayer()
            star.bounds = CGRect(x: 0, y: 0, width: dia, height: dia)
            star.position = CGPoint(x: seededUnit(i, salt: 12) * size.width, y: (0.24 + seededUnit(i, salt: 13) * 0.70) * size.height)
            star.contents = isFourPoint ? sparkSprite : dotSprite

            let twinkle = CABasicAnimation(keyPath: "opacity")
            twinkle.fromValue = 0.25
            twinkle.toValue = 0.95
            twinkle.duration = 2.6 + seededUnit(i, salt: 14) * 2.2
            twinkle.timeOffset = seededUnit(i, salt: 15) * 4.0
            twinkle.autoreverses = true
            twinkle.repeatCount = .infinity
            twinkle.isRemovedOnCompletion = false
            star.add(twinkle, forKey: "starTwinkle")
            root.addSublayer(star)
        }
    }

    private static func buildLiquidCaustics(in root: CALayer, size: CGSize, bands: [CGColor], bubbleColor: CGColor, appKey: String, isCompact: Bool) {
        let bandFracs: [CGFloat] = [0.28, 0.64]
        let clear = NSColor.clear.cgColor
        for (idx, frac) in bandFracs.enumerated() {
            let bandH = max(28, size.height * 0.14)
            let band = CAGradientLayer()
            band.bounds = CGRect(x: 0, y: 0, width: size.width * 1.25, height: bandH)
            band.position = CGPoint(x: size.width * 0.5, y: size.height * frac)
            let c = bands[idx % bands.count]
            band.colors = [clear, c.copy(alpha: c.alpha * 0.45) ?? c, clear]
            band.locations = [0.0, 0.5, 1.0]
            band.startPoint = CGPoint(x: 0.0, y: 1.0)
            band.endPoint = CGPoint(x: 0.25, y: 0.0)
            band.transform = CATransform3DMakeRotation(-.pi * 0.08, 0, 0, 1)

            let drift = CABasicAnimation(keyPath: "position.y")
            drift.fromValue = band.position.y - 10
            drift.toValue = band.position.y + 10
            drift.duration = 6.0 + Double(idx) * 1.6
            drift.autoreverses = true
            drift.repeatCount = .infinity
            drift.isRemovedOnCompletion = false
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            band.add(drift, forKey: "causticDrift")
            root.addSublayer(band)
        }

        let rippleCount = isCompact ? 3 : 5
        for i in 0..<rippleCount {
            let dia: CGFloat = isCompact ? 28 : 68
            let ring = CAShapeLayer()
            ring.bounds = CGRect(x: 0, y: 0, width: dia, height: dia)
            ring.position = CGPoint(
                x: (0.16 + seededUnit(i, salt: 26) * 0.68) * size.width,
                y: (0.20 + seededUnit(i, salt: 27) * 0.62) * size.height
            )
            ring.path = CGPath(ellipseIn: ring.bounds, transform: nil)
            ring.fillColor = nil
            ring.strokeColor = bands[i % bands.count]
            ring.lineWidth = 1.0

            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.20
            scale.toValue = 1.85
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.62
            fade.toValue = 0.0
            let group = CAAnimationGroup()
            group.animations = [scale, fade]
            group.duration = 7.5 + seededUnit(i, salt: 28) * 3.0
            group.timeOffset = seededUnit(i, salt: 29) * 8.0
            group.repeatCount = .infinity
            group.isRemovedOnCompletion = false
            ring.add(group, forKey: "causticRippleRing")
            root.addSublayer(ring)
        }

        let bubbleSprite = AtmosphereSpriteCache.bubbleRing(key: "caustics-bubble-\(appKey)", size: 22, cgColor: bubbleColor)
        let count = isCompact ? 5 : 12
        for i in 0..<count {
            let phase = seededUnit(i, salt: 21)
            let bx = (0.08 + seededUnit(i, salt: 22) * 0.84) * size.width
            let dia = CGFloat((isCompact ? 3.5 : 4.5) + seededUnit(i, salt: 23) * (isCompact ? 2.5 : 3.5))
            let dur = 11.5 + seededUnit(i, salt: 24) * 7.5

            let bubble = CALayer()
            bubble.bounds = CGRect(x: 0, y: 0, width: dia, height: dia)
            bubble.position = CGPoint(x: bx, y: size.height * phase)
            bubble.contents = bubbleSprite
            bubble.opacity = Float(0.60 + seededUnit(i, salt: 25) * 0.35)

            let rise = CABasicAnimation(keyPath: "position.y")
            rise.fromValue = -6
            rise.toValue = size.height + 6
            rise.duration = dur
            rise.timeOffset = dur * phase
            rise.repeatCount = .infinity
            rise.isRemovedOnCompletion = false
            bubble.add(rise, forKey: "bubbleRise")

            let sway = CABasicAnimation(keyPath: "position.x")
            let span: CGFloat = isCompact ? 4 : 8
            sway.fromValue = bx - span
            sway.toValue = bx + span
            sway.duration = 3.6 + seededUnit(i, salt: 30) * 2.0
            sway.timeOffset = seededUnit(i, salt: 21) * 3.0
            sway.autoreverses = true
            sway.repeatCount = .infinity
            sway.isRemovedOnCompletion = false
            sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            bubble.add(sway, forKey: "bubbleSway")

            root.addSublayer(bubble)
        }
    }

    private static func buildGlassRain(in root: CALayer, size: CGSize, streaks: [CGColor], headColor: CGColor, appKey: String, isCompact: Bool) {
        let count = isCompact ? 12 : 28
        let sprites = streaks.enumerated().map { idx, cgColor in
            AtmosphereSpriteCache.rainStreak(key: "rain-\(appKey)-\(idx)", width: 4, height: 64, cgColor: cgColor, headColor: headColor)
        }
        let tilt = CGFloat(-.pi * 0.072)
        let xDrift = tan(-tilt) * (size.height + 64)

        for i in 0..<count {
            let tier = i % 3
            let len: CGFloat = (isCompact ? 14 : 24) + CGFloat(tier) * (isCompact ? 5 : 12)
            let thickness: CGFloat = tier == 2 ? 1.5 : (tier == 1 ? 1.2 : 0.95)
            let dur = (tier == 2 ? 1.55 : (tier == 1 ? 2.25 : 3.25)) + seededUnit(i, salt: 61) * 0.6
            let phase = seededUnit(i, salt: 62)
            let startX = (-0.08 + seededUnit(i, salt: 63) * 1.16) * size.width

            let drop = CALayer()
            drop.bounds = CGRect(x: 0, y: 0, width: thickness, height: len)
            drop.position = CGPoint(x: startX, y: size.height * 0.5)
            drop.contents = sprites[tier]
            drop.transform = CATransform3DMakeRotation(tilt, 0, 0, 1)

            let fall = CABasicAnimation(keyPath: "position")
            fall.fromValue = NSValue(point: CGPoint(x: startX + xDrift * 0.5, y: size.height + len))
            fall.toValue = NSValue(point: CGPoint(x: startX - xDrift * 0.5, y: -len))
            fall.duration = dur
            fall.timeOffset = dur * phase
            fall.repeatCount = .infinity
            fall.isRemovedOnCompletion = false
            drop.add(fall, forKey: "rainFall")

            root.addSublayer(drop)
        }
    }

    private static func buildOrbitalPulse(in root: CALayer, size: CGSize, packets: [CGColor], orbitColor: CGColor, nodeColor: CGColor, appKey: String, isCompact: Bool) {
        let diag = hypot(size.width, size.height)
        for arcIdx in 0..<2 {
            let arc = CAShapeLayer()
            let r = diag * (arcIdx == 0 ? 0.58 : 0.44)
            let center = arcIdx == 0
                ? CGPoint(x: size.width * 0.92, y: -size.height * 0.14)
                : CGPoint(x: size.width * 0.08, y: size.height * 1.16)
            arc.frame = CGRect(origin: .zero, size: size)
            arc.path = CGPath(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2), transform: nil)
            arc.fillColor = nil
            arc.strokeColor = orbitColor
            arc.lineWidth = 0.85
            root.addSublayer(arc)
        }

        let hSprite = AtmosphereSpriteCache.fiberStreak(key: "orbital-h-\(appKey)", width: 48, height: 4, horizontal: true, cgColor: packets[0])
        let altSprite = AtmosphereSpriteCache.fiberStreak(key: "orbital-a-\(appKey)", width: 48, height: 4, horizontal: true, cgColor: packets[1 % packets.count])
        let packetCount = isCompact ? 4 : 7
        for i in 0..<packetCount {
            let len: CGFloat = (isCompact ? 24 : 38) + CGFloat(i % 3) * 10
            let dur = 4.6 + Double(i % 3) * 1.2
            let phase = seededUnit(i, salt: 41)
            let yFrac = 0.14 + seededUnit(i, salt: 42) * 0.72
            let angle: CGFloat = (i % 2 == 0) ? -0.14 : 0.12
            let yDelta = tan(angle) * (size.width + len * 2)

            let pkt = CALayer()
            pkt.bounds = CGRect(x: 0, y: 0, width: len, height: 2.0)
            pkt.position = CGPoint(x: size.width * 0.5, y: size.height * yFrac)
            pkt.contents = (i % 2 == 0) ? hSprite : altSprite
            pkt.transform = CATransform3DMakeRotation(angle, 0, 0, 1)

            let glide = CABasicAnimation(keyPath: "position")
            glide.fromValue = NSValue(point: CGPoint(x: -len, y: size.height * yFrac))
            glide.toValue = NSValue(point: CGPoint(x: size.width + len, y: size.height * yFrac + yDelta))
            glide.duration = dur
            glide.timeOffset = dur * phase
            glide.repeatCount = .infinity
            glide.isRemovedOnCompletion = false
            pkt.add(glide, forKey: "orbitalComet")
            root.addSublayer(pkt)
        }

        let nodeSprite = AtmosphereSpriteCache.radialCircle(key: "orbital-node-\(appKey)", size: 16, innerStop: 0.15, cgColor: nodeColor)
        let nodeCount = isCompact ? 3 : 6
        for i in 0..<nodeCount {
            let dia = CGFloat(isCompact ? 4.0 : 6.0)
            let node = CALayer()
            node.bounds = CGRect(x: 0, y: 0, width: dia, height: dia)
            node.position = CGPoint(
                x: (0.14 + seededUnit(i, salt: 45) * 0.72) * size.width,
                y: (0.20 + seededUnit(i, salt: 46) * 0.62) * size.height
            )
            node.contents = nodeSprite
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 0.24
            pulse.toValue = 0.90
            pulse.duration = 2.8 + seededUnit(i, salt: 47) * 1.8
            pulse.timeOffset = seededUnit(i, salt: 48) * 3.0
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.isRemovedOnCompletion = false
            node.add(pulse, forKey: "orbitalNodePulse")
            root.addSublayer(node)
        }
    }

    private static func buildWarmAmber(in root: CALayer, size: CGSize, colors: [CGColor], appKey: String, isCompact: Bool) {
        let washSprites = [
            AtmosphereSpriteCache.radialCircle(key: "amber-wash0-\(appKey)", size: 48, innerStop: 0.0, cgColor: colors[0]),
            AtmosphereSpriteCache.radialCircle(key: "amber-wash1-\(appKey)", size: 48, innerStop: 0.0, cgColor: colors[1]),
        ]
        let discSprites = [
            AtmosphereSpriteCache.bokehDisc(key: "amber-disc0-\(appKey)", size: 32, cgColor: colors[0]),
            AtmosphereSpriteCache.bokehDisc(key: "amber-disc1-\(appKey)", size: 32, cgColor: colors[1]),
        ]
        let dustSprite = AtmosphereSpriteCache.radialCircle(key: "amber-dust-\(appKey)", size: 14, innerStop: 0.18, cgColor: colors[3])

        let washCount = isCompact ? 2 : 4
        for i in 0..<washCount {
            let dia = CGFloat(isCompact ? 22 : (42 + seededUnit(i, salt: 81) * 26))
            let ax = (0.14 + seededUnit(i, salt: 82) * 0.72) * size.width
            let ay = (0.18 + seededUnit(i, salt: 83) * 0.64) * size.height
            let wash = CALayer()
            wash.bounds = CGRect(x: 0, y: 0, width: dia, height: dia)
            wash.position = CGPoint(x: ax, y: ay)
            wash.contents = washSprites[i % washSprites.count]
            wash.opacity = Float(0.32 + seededUnit(i, salt: 84) * 0.18)

            let dx = CABasicAnimation(keyPath: "position.x")
            let span: CGFloat = isCompact ? 6 : 16
            dx.fromValue = ax - span
            dx.toValue = ax + span
            dx.duration = 11.0 + seededUnit(i, salt: 85) * 5.0
            dx.autoreverses = true
            dx.repeatCount = .infinity
            dx.isRemovedOnCompletion = false
            dx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            wash.add(dx, forKey: "amberWashX")
            root.addSublayer(wash)
        }

        let discCount = isCompact ? 3 : 7
        for i in 0..<discCount {
            let dia = CGFloat(isCompact ? 8 : (13 + seededUnit(i, salt: 86) * 11))
            let ax = (0.10 + seededUnit(i, salt: 87) * 0.80) * size.width
            let ay = (0.14 + seededUnit(i, salt: 88) * 0.72) * size.height
            let disc = CALayer()
            disc.bounds = CGRect(x: 0, y: 0, width: dia, height: dia)
            disc.position = CGPoint(x: ax, y: ay)
            disc.contents = discSprites[i % discSprites.count]

            let dy = CABasicAnimation(keyPath: "position.y")
            let rise: CGFloat = isCompact ? 5 : 14
            dy.fromValue = ay - rise
            dy.toValue = ay + rise
            dy.duration = 6.5 + seededUnit(i, salt: 89) * 3.5
            dy.timeOffset = seededUnit(i, salt: 90) * 5.0
            dy.autoreverses = true
            dy.repeatCount = .infinity
            dy.isRemovedOnCompletion = false
            dy.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            disc.add(dy, forKey: "amberDiscY")

            let glow = CABasicAnimation(keyPath: "opacity")
            glow.fromValue = 0.28
            glow.toValue = 0.84
            glow.duration = 4.0 + seededUnit(i, salt: 91) * 2.5
            glow.timeOffset = seededUnit(i, salt: 86) * 4.0
            glow.autoreverses = true
            glow.repeatCount = .infinity
            glow.isRemovedOnCompletion = false
            disc.add(glow, forKey: "amberDiscGlow")

            root.addSublayer(disc)
        }

        let dustCount = isCompact ? 3 : 7
        for i in 0..<dustCount {
            let dia = CGFloat(2.5 + seededUnit(i, salt: 92) * 2.2)
            let dust = CALayer()
            dust.bounds = CGRect(x: 0, y: 0, width: dia, height: dia)
            dust.position = CGPoint(
                x: (0.08 + seededUnit(i, salt: 93) * 0.84) * size.width,
                y: (0.12 + seededUnit(i, salt: 94) * 0.76) * size.height
            )
            dust.contents = dustSprite
            let shimmer = CABasicAnimation(keyPath: "opacity")
            shimmer.fromValue = 0.20
            shimmer.toValue = 0.90
            shimmer.duration = 2.8 + seededUnit(i, salt: 95) * 2.2
            shimmer.timeOffset = seededUnit(i, salt: 96) * 3.5
            shimmer.autoreverses = true
            shimmer.repeatCount = .infinity
            shimmer.isRemovedOnCompletion = false
            dust.add(shimmer, forKey: "amberDust")
            root.addSublayer(dust)
        }
    }
}

// MARK: - Deterministic Pseudorandom Helper & Shared Pre-Tinted Sprite Cache

private func seededUnit(_ index: Int, salt: Int) -> Double {
    let x = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43758.5453
    return x - floor(x)
}

@MainActor
private enum AtmosphereSpriteCache {
    private static var cache: [String: CGImage] = [:]

    static func radialCircle(key: String, size: Int, innerStop: CGFloat, cgColor: CGColor) -> CGImage {
        if let hit = cache[key] { return hit }
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let c = CGFloat(size) * 0.5
        let transparent = cgColor.copy(alpha: 0.0) ?? NSColor.clear.cgColor
        let grad = CGGradient(colorsSpace: cs, colors: [cgColor, transparent] as CFArray, locations: [innerStop, 1.0])!
        ctx.drawRadialGradient(grad, startCenter: CGPoint(x: c, y: c), startRadius: 0, endCenter: CGPoint(x: c, y: c), endRadius: c, options: [])
        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func bubbleRing(key: String, size: Int, cgColor: CGColor) -> CGImage {
        if let hit = cache[key] { return hit }
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let r = CGFloat(size) * 0.5 - 2
        ctx.setFillColor((cgColor.copy(alpha: 0.16) ?? cgColor))
        ctx.fillEllipse(in: CGRect(x: 2, y: 2, width: r * 2, height: r * 2))
        ctx.setStrokeColor(cgColor)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: CGRect(x: 2, y: 2, width: r * 2, height: r * 2))
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.88).cgColor)
        ctx.fillEllipse(in: CGRect(x: CGFloat(size) * 0.28, y: CGFloat(size) * 0.58, width: 3, height: 3))
        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func fiberStreak(key: String, width: Int, height: Int, horizontal: Bool, cgColor: CGColor) -> CGImage {
        if let hit = cache[key] { return hit }
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let clear = NSColor.clear.cgColor
        let tip = NSColor.white.withAlphaComponent(0.92).cgColor
        let grad = CGGradient(colorsSpace: cs, colors: [clear, cgColor, tip] as CFArray, locations: [0.0, 0.72, 1.0])!
        if horizontal {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: CGFloat(height) * 0.5),
                end: CGPoint(x: CGFloat(width), y: CGFloat(height) * 0.5),
                options: []
            )
        } else {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: CGFloat(width) * 0.5, y: CGFloat(height)),
                end: CGPoint(x: CGFloat(width) * 0.5, y: 0),
                options: []
            )
        }
        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func softAuroraCurtain(key: String, cgColor: CGColor) -> CGImage {
        if let hit = cache[key] { return hit }
        let w = 96
        let h = 160
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let transparent = cgColor.copy(alpha: 0.0) ?? NSColor.clear.cgColor
        let mid = cgColor.copy(alpha: cgColor.alpha * 0.55) ?? cgColor
        let grad = CGGradient(
            colorsSpace: cs,
            colors: [cgColor, mid, transparent] as CFArray,
            locations: [0.0, 0.45, 1.0]
        )!
        ctx.saveGState()
        ctx.translateBy(x: CGFloat(w) * 0.5, y: CGFloat(h) * 0.52)
        ctx.scaleBy(x: 1.0, y: CGFloat(h) / CGFloat(w))
        ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: CGFloat(w) * 0.48, options: [])
        ctx.restoreGState()
        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func verticalSkyGradient(key: String, topColor: CGColor, midColor: CGColor) -> CGImage {
        if let hit = cache[key] { return hit }
        let w = 4
        let h = 64
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let grad = CGGradient(
            colorsSpace: cs,
            colors: [topColor, midColor, NSColor.clear.cgColor] as CFArray,
            locations: [0.0, 0.45, 1.0]
        )!
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: 0, y: CGFloat(h)),
            end: CGPoint(x: 0, y: 0),
            options: []
        )
        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func fourPointStar(key: String, size: Int, cgColor: CGColor) -> CGImage {
        if let hit = cache[key] { return hit }
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let c = CGFloat(size) * 0.5
        let haloGrad = CGGradient(
            colorsSpace: cs,
            colors: [cgColor.copy(alpha: 0.42) ?? cgColor, NSColor.clear.cgColor] as CFArray,
            locations: [0.0, 1.0]
        )!
        ctx.drawRadialGradient(haloGrad, startCenter: CGPoint(x: c, y: c), startRadius: 0, endCenter: CGPoint(x: c, y: c), endRadius: c * 0.9, options: [])

        let outer = c * 0.84
        let inner = c * 0.18
        let starPath = CGMutablePath()
        starPath.move(to: CGPoint(x: c, y: c - outer))
        starPath.addQuadCurve(to: CGPoint(x: c + outer, y: c), control: CGPoint(x: c + inner, y: c - inner))
        starPath.addQuadCurve(to: CGPoint(x: c, y: c + outer), control: CGPoint(x: c + inner, y: c + inner))
        starPath.addQuadCurve(to: CGPoint(x: c - outer, y: c), control: CGPoint(x: c - inner, y: c + inner))
        starPath.addQuadCurve(to: CGPoint(x: c, y: c - outer), control: CGPoint(x: c - inner, y: c - inner))
        starPath.closeSubpath()
        ctx.addPath(starPath)
        ctx.setFillColor(cgColor)
        ctx.fillPath()

        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func silkAuroraRibbon(key: String, cgColor: CGColor, ridgeColor: CGColor) -> CGImage {
        if let hit = cache[key] { return hit }
        let w = 160
        let h = 160
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let fw = CGFloat(w)
        let fh = CGFloat(h)
        let veilPath = CGMutablePath()
        veilPath.move(to: CGPoint(x: fw * 0.08, y: fh * 0.22))
        veilPath.addCurve(
            to: CGPoint(x: fw * 0.92, y: fh * 0.44),
            control1: CGPoint(x: fw * 0.36, y: fh * 0.62),
            control2: CGPoint(x: fw * 0.68, y: fh * 0.12)
        )
        veilPath.addLine(to: CGPoint(x: fw * 0.92, y: fh * 0.88))
        veilPath.addCurve(
            to: CGPoint(x: fw * 0.08, y: fh * 0.68),
            control1: CGPoint(x: fw * 0.68, y: fh * 0.60),
            control2: CGPoint(x: fw * 0.34, y: fh * 0.96)
        )
        veilPath.closeSubpath()
        ctx.saveGState()
        ctx.addPath(veilPath)
        ctx.clip()
        let clear = NSColor.clear.cgColor
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: [clear, cgColor, ridgeColor, clear] as CFArray,
            locations: [0.0, 0.35, 0.72, 1.0]
        ) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: fh * 0.16), end: CGPoint(x: 0, y: fh * 0.88), options: [])
        }
        ctx.restoreGState()

        ctx.move(to: CGPoint(x: fw * 0.08, y: fh * 0.68))
        ctx.addCurve(
            to: CGPoint(x: fw * 0.92, y: fh * 0.88),
            control1: CGPoint(x: fw * 0.34, y: fh * 0.96),
            control2: CGPoint(x: fw * 0.68, y: fh * 0.60)
        )
        ctx.setStrokeColor(ridgeColor.copy(alpha: min(0.95, ridgeColor.alpha * 1.9)) ?? ridgeColor)
        ctx.setLineWidth(2.2)
        ctx.setLineCap(.round)
        ctx.strokePath()

        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func rainStreak(key: String, width: Int, height: Int, cgColor: CGColor, headColor: CGColor) -> CGImage {
        if let hit = cache[key] { return hit }
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let clear = NSColor.clear.cgColor
        let grad = CGGradient(colorsSpace: cs, colors: [clear, cgColor, headColor] as CFArray, locations: [0.0, 0.76, 1.0])!
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: CGFloat(width) * 0.5, y: CGFloat(height)),
            end: CGPoint(x: CGFloat(width) * 0.5, y: 0),
            options: []
        )
        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func bokehDisc(key: String, size: Int, cgColor: CGColor) -> CGImage {
        if let hit = cache[key] { return hit }
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let s = CGFloat(size)
        let inset: CGFloat = 2
        let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
        ctx.setFillColor(cgColor.copy(alpha: cgColor.alpha * 0.42) ?? cgColor)
        ctx.fillEllipse(in: rect)
        ctx.setStrokeColor(cgColor.copy(alpha: min(0.95, cgColor.alpha * 1.15)) ?? cgColor)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: rect)
        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func heroMeniscusCGImage(
        key: String,
        size: CGSize,
        fillColor: CGColor,
        rimColor: CGColor,
        specColor: CGColor
    ) -> CGImage {
        if let hit = cache[key] { return hit }
        let scale = 2
        let pxW = max(8, Int(size.width) * scale)
        let pxH = max(4, Int(size.height) * scale)
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        func topY(_ nx: Double) -> CGFloat {
            let lead = min(1.0, nx / 0.12)
            let trail = min(1.0, (1.0 - nx) / 0.12)
            let edge = 0.5 - 0.5 * cos(.pi * min(lead, trail))
            let wave = sin(nx * .pi * 4.0 + 0.3) * 1.2 + cos(nx * .pi * 9.0) * 0.65
            return max(1.8, CGFloat(2.2 + edge * (4.4 + wave)))
        }

        let fill = CGMutablePath()
        fill.move(to: CGPoint(x: 0, y: 1.5))
        var x: CGFloat = 0
        while x <= size.width {
            fill.addLine(to: CGPoint(x: x, y: topY(Double(x / max(1, size.width)))))
            x += 3
        }
        fill.addLine(to: CGPoint(x: size.width, y: 1.5))
        fill.closeSubpath()
        ctx.saveGState()
        ctx.addPath(fill)
        ctx.clip()
        if let grad = CGGradient(colorsSpace: cs, colors: [fillColor, NSColor.clear.cgColor] as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: size.height * 0.65), end: CGPoint(x: 0, y: 1.0), options: [])
        }
        ctx.restoreGState()

        ctx.move(to: CGPoint(x: size.width * 0.04, y: topY(0.04)))
        x = size.width * 0.04
        while x <= size.width * 0.96 {
            ctx.addLine(to: CGPoint(x: x, y: topY(Double(x / max(1, size.width)))))
            x += 3
        }
        ctx.setStrokeColor(rimColor)
        ctx.setLineWidth(1.25)
        ctx.setLineCap(.round)
        ctx.strokePath()

        ctx.move(to: CGPoint(x: size.width * 0.20, y: topY(0.20) - 0.5))
        ctx.addCurve(
            to: CGPoint(x: size.width * 0.54, y: topY(0.54) - 0.5),
            control1: CGPoint(x: size.width * 0.32, y: topY(0.32) - 0.3),
            control2: CGPoint(x: size.width * 0.42, y: topY(0.42) - 0.3)
        )
        ctx.setStrokeColor(specColor)
        ctx.setLineWidth(0.9)
        ctx.strokePath()

        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func heroRainBeadsCGImage(
        key: String,
        size: CGSize,
        rimColor: CGColor,
        fillColor: CGColor,
        specColor: CGColor
    ) -> CGImage {
        if let hit = cache[key] { return hit }
        let scale = 2
        let pxW = max(8, Int(size.width) * scale)
        let pxH = max(4, Int(size.height) * scale)
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        if let film = CGGradient(colorsSpace: cs, colors: [NSColor.clear.cgColor, rimColor, NSColor.clear.cgColor] as CFArray, locations: [0.0, 0.5, 1.0]) {
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 0, y: 2.2, width: size.width, height: 1.1))
            ctx.drawLinearGradient(film, start: CGPoint(x: 0, y: 2.5), end: CGPoint(x: size.width, y: 2.5), options: [])
            ctx.restoreGState()
        }

        let beadPositions: [(xFrac: CGFloat, rx: CGFloat, ry: CGFloat)] = [
            (0.09, 2.2, 1.6), (0.17, 3.0, 2.1), (0.26, 2.0, 1.5), (0.35, 3.4, 2.4),
            (0.44, 2.4, 1.7), (0.53, 2.8, 2.0), (0.61, 3.6, 2.5), (0.71, 2.2, 1.5),
            (0.80, 3.1, 2.2), (0.89, 2.4, 1.7), (0.94, 1.8, 1.3),
        ]
        for b in beadPositions {
            let cx = size.width * b.xFrac
            let cy: CGFloat = 2.8
            let rect = CGRect(x: cx - b.rx, y: cy, width: b.rx * 2, height: b.ry * 2)
            ctx.setFillColor(fillColor)
            ctx.fillEllipse(in: rect)
            ctx.setStrokeColor(rimColor)
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: rect)
            let dot = CGRect(x: cx - b.rx * 0.45, y: cy + b.ry * 1.1, width: max(1.2, b.rx * 0.48), height: max(1.0, b.ry * 0.42))
            ctx.setFillColor(specColor)
            ctx.fillEllipse(in: dot)
        }

        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }

    static func heroSnowbank(isDark: Bool) -> CGImage {
        let key = "hero-snow-\(isDark ? "dark" : "light")"
        if let hit = cache[key] { return hit }
        let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        let pal = AetherVisual.AtmospherePalette.winter
        var gTop = NSColor.clear.cgColor
        var gMid = NSColor.clear.cgColor
        var gBot = NSColor.clear.cgColor
        var gRim = NSColor.clear.cgColor
        appearance?.performAsCurrentDrawingAppearance {
            gTop = pal.groundTopNS.cgColor
            gMid = pal.groundMidNS.cgColor
            gBot = pal.groundBottomNS.cgColor
            gRim = pal.groundRimNS.cgColor
        }
        return winterSnowbankCGImage(
            key: key,
            size: CGSize(width: 480, height: AetherVisual.atmosphereHeroSnowHeight),
            taperEdges: true,
            topColor: gTop,
            midColor: gMid,
            botColor: gBot,
            rimColor: gRim
        )
    }

    static func winterSnowbankCGImage(
        key: String,
        size: CGSize,
        taperEdges: Bool,
        topColor: CGColor,
        midColor: CGColor,
        botColor: CGColor,
        rimColor: CGColor
    ) -> CGImage {
        if let hit = cache[key] { return hit }
        let scale = 2
        let pxW = max(8, Int(size.width) * scale)
        let pxH = max(4, Int(size.height) * scale)
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        func ridgeY(_ nx: Double) -> CGFloat {
            let edgeFactor: Double
            if taperEdges {
                let lead = min(1.0, nx / 0.14)
                let trail = min(1.0, (1.0 - nx) / 0.14)
                let t = min(lead, trail)
                edgeFactor = 0.5 - 0.5 * cos(.pi * t)
            } else {
                edgeFactor = 1.0
            }
            let base = Double(size.height) * (taperEdges ? 0.42 : 0.44) * edgeFactor
            let amp = Double(size.height) * (taperEdges ? 0.36 : 0.28) * edgeFactor
            let wave = sin(nx * .pi * 5.0 + 0.4) * 0.36
                + sin(nx * .pi * 13.0 + 1.9) * 0.26
                + cos(nx * .pi * 23.0 + 0.7) * 0.20
                + sin(nx * .pi * 41.0 + 2.6) * 0.14
            return max(0.5, CGFloat(base + amp * wave))
        }

        let fillPath = CGMutablePath()
        fillPath.move(to: CGPoint(x: 0, y: 0))
        var x: CGFloat = 0
        let step: CGFloat = 2
        while x <= size.width {
            fillPath.addLine(to: CGPoint(x: x, y: ridgeY(Double(x / max(1, size.width)))))
            x += step
        }
        fillPath.addLine(to: CGPoint(x: size.width, y: ridgeY(1.0)))
        fillPath.addLine(to: CGPoint(x: size.width, y: 0))
        fillPath.closeSubpath()

        ctx.saveGState()
        ctx.addPath(fillPath)
        ctx.clip()
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: [topColor, midColor, botColor] as CFArray,
            locations: [0.0, 0.48, 1.0]
        ) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: size.height),
                end: CGPoint(x: 0, y: 0),
                options: []
            )
        }
        ctx.restoreGState()

        let rimPath = CGMutablePath()
        x = taperEdges ? size.width * 0.04 : 0
        let maxX = taperEdges ? size.width * 0.96 : size.width
        var first = true
        while x <= maxX {
            let pt = CGPoint(x: x, y: ridgeY(Double(x / max(1, size.width))))
            if first {
                rimPath.move(to: pt)
                first = false
            } else {
                rimPath.addLine(to: pt)
            }
            x += step
        }
        if !first {
            ctx.addPath(rimPath)
            ctx.setStrokeColor(rimColor)
            ctx.setLineWidth(AetherVisual.atmosphereFrostRimWidth)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.strokePath()
        }

        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }
}

// MARK: - Card Corner Filigree / Optical Bloom Overlay (Concrete @2x CGImage Cache)

enum AetherCornerPlacement: Sendable {
    case topTrailing
    case bottomLeading
    case all
}

/// Static pre-rasterized concrete `@2x` `CGImage` corner filigree / optical bloom inside
/// `ConnectionHero`, Menu Bar popover, and Settings preview swatches. Zero lazy `NSImage`
/// handlers, zero `.clipShape` masks, and ~0.01 ms mount cost.
struct AetherHeroCornerAccentView: View {
    @ObservedObject private var controller: AppAtmosphereController
    @Environment(\.colorScheme) private var colorScheme
    var overrideStyle: AppAtmosphereStyle? = nil
    var placement: AetherCornerPlacement = .all

    init(
        overrideStyle: AppAtmosphereStyle? = nil,
        placement: AetherCornerPlacement = .all,
        controller: AppAtmosphereController = .shared
    ) {
        self.overrideStyle = overrideStyle
        self.placement = placement
        self._controller = ObservedObject(wrappedValue: controller)
    }

    private var activeStyle: AppAtmosphereStyle {
        overrideStyle ?? controller.style
    }

    var body: some View {
        let style = activeStyle
        if style.isVisible {
            let isDark = colorScheme == .dark
            cornerView(for: style, isDark: isDark)
                .opacity(overrideStyle == nil ? controller.intensity : 1.0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func cornerView(for style: AppAtmosphereStyle, isDark: Bool) -> some View {
        switch placement {
        case .all:
            ZStack {
                Image(decorative: AtmosphereCornerImageCache.cgImage(style: style, isTopTrailing: true, isDark: isDark), scale: 2.0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                Image(decorative: AtmosphereCornerImageCache.cgImage(style: style, isTopTrailing: false, isDark: isDark), scale: 2.0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        case .topTrailing:
            Image(decorative: AtmosphereCornerImageCache.cgImage(style: style, isTopTrailing: true, isDark: isDark), scale: 2.0)
        case .bottomLeading:
            Image(decorative: AtmosphereCornerImageCache.cgImage(style: style, isTopTrailing: false, isDark: isDark), scale: 2.0)
        }
    }
}

@MainActor
private enum AtmosphereCornerImageCache {
    private static var cache: [String: CGImage] = [:]

    static func cgImage(style: AppAtmosphereStyle, isTopTrailing: Bool, isDark: Bool) -> CGImage {
        let key = "\(style.rawValue)-\(isTopTrailing ? "tr" : "bl")-\(isDark ? "dark" : "light")"
        if let hit = cache[key] { return hit }

        let size = CGSize(width: AetherVisual.atmosphereWinterCornerSize, height: AetherVisual.atmosphereWinterCornerSize)

        let scale = 2
        let pxW = Int(size.width) * scale
        let pxH = Int(size.height) * scale
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!

        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)

        let r = AetherVisual.panelRadius
        let clipPath = CGMutablePath()
        if isTopTrailing {
            clipPath.move(to: CGPoint(x: 0, y: 0))
            clipPath.addLine(to: CGPoint(x: size.width - r, y: 0))
            clipPath.addCurve(
                to: CGPoint(x: size.width, y: r),
                control1: CGPoint(x: size.width, y: 0),
                control2: CGPoint(x: size.width, y: 0)
            )
            clipPath.addLine(to: CGPoint(x: size.width, y: size.height))
            clipPath.addLine(to: CGPoint(x: 0, y: size.height))
            clipPath.closeSubpath()
        } else {
            clipPath.move(to: CGPoint(x: 0, y: 0))
            clipPath.addLine(to: CGPoint(x: size.width, y: 0))
            clipPath.addLine(to: CGPoint(x: size.width, y: size.height))
            clipPath.addLine(to: CGPoint(x: r, y: size.height))
            clipPath.addCurve(
                to: CGPoint(x: 0, y: size.height - r),
                control1: CGPoint(x: 0, y: size.height),
                control2: CGPoint(x: 0, y: size.height)
            )
            clipPath.closeSubpath()
        }
        ctx.addPath(clipPath)
        ctx.clip()

        let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        let pal = AetherVisual.AtmospherePalette.forStyle(style)
        var c1 = NSColor.clear.cgColor
        var c2 = NSColor.clear.cgColor
        var strokeCG = NSColor.clear.cgColor
        var p1 = NSColor.clear.cgColor
        var p2 = NSColor.clear.cgColor
        var p3 = NSColor.clear.cgColor
        var cornerSpec = NSColor.clear.cgColor
        appearance?.performAsCurrentDrawingAppearance {
            c1 = NSColor(pal.cornerMist).cgColor
            c2 = NSColor(pal.cornerMistSecondary).cgColor
            strokeCG = NSColor(pal.cornerStroke).cgColor
            p1 = pal.particlePrimaryNS.cgColor
            p2 = pal.particleSecondaryNS.cgColor
            p3 = pal.particleTertiaryNS.cgColor
            cornerSpec = pal.cornerSpecularNS.cgColor
        }

        let center = isTopTrailing ? CGPoint(x: size.width, y: 0) : CGPoint(x: 0, y: size.height)
        if let grad = CGGradient(colorsSpace: cs, colors: [c1, c2, NSColor.clear.cgColor] as CFArray, locations: [0.0, 0.48, 1.0]) {
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: 1, endCenter: center, endRadius: min(size.width, size.height) * 0.96, options: [])
        }

        let s = min(size.width, size.height) / 96.0
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let sx = x * s
            let sy = y * s
            return isTopTrailing ? CGPoint(x: size.width - sx, y: sy) : CGPoint(x: sx, y: size.height - sy)
        }
        func drawCornerBevel(color: CGColor, lineWidth: CGFloat) {
            ctx.setStrokeColor(color)
            ctx.setLineWidth(lineWidth)
            if isTopTrailing {
                ctx.move(to: CGPoint(x: size.width * 0.36, y: 1.0))
                ctx.addLine(to: CGPoint(x: size.width - r, y: 1.0))
                ctx.addQuadCurve(to: CGPoint(x: size.width - 1.0, y: r), control: CGPoint(x: size.width - 1.0, y: 1.0))
                ctx.addLine(to: CGPoint(x: size.width - 1.0, y: size.height * 0.56))
            } else {
                ctx.move(to: CGPoint(x: 1.0, y: size.height * 0.44))
                ctx.addLine(to: CGPoint(x: 1.0, y: size.height - r))
                ctx.addQuadCurve(to: CGPoint(x: r, y: size.height - 1.0), control: CGPoint(x: 1.0, y: size.height - 1.0))
                ctx.addLine(to: CGPoint(x: size.width * 0.64, y: size.height - 1.0))
            }
            ctx.strokePath()
        }
        func drawDiamondStar(at c: CGPoint, outer: CGFloat) {
            let inner = outer * 0.24
            ctx.move(to: CGPoint(x: c.x, y: c.y - outer))
            ctx.addQuadCurve(to: CGPoint(x: c.x + outer, y: c.y), control: CGPoint(x: c.x + inner, y: c.y - inner))
            ctx.addQuadCurve(to: CGPoint(x: c.x, y: c.y + outer), control: CGPoint(x: c.x + inner, y: c.y + inner))
            ctx.addQuadCurve(to: CGPoint(x: c.x - outer, y: c.y), control: CGPoint(x: c.x - inner, y: c.y + inner))
            ctx.addQuadCurve(to: CGPoint(x: c.x, y: c.y - outer), control: CGPoint(x: c.x - inner, y: c.y - inner))
            ctx.closePath()
            ctx.fillPath()
        }

        ctx.setStrokeColor(strokeCG)
        ctx.setLineCap(.round)
        switch style {
        case .winter:
            func drawBranch(_ origin: CGPoint, angleDeg: CGFloat, length: CGFloat, depth: Int, width: CGFloat, alphaScale: CGFloat) {
                let rad = angleDeg * .pi / 180.0
                let dirX = cos(rad)
                let dirY = sin(rad)
                let p0 = pt(origin.x, origin.y)
                let p1 = pt(origin.x + dirX * length, origin.y + dirY * length)
                ctx.setStrokeColor(strokeCG.copy(alpha: strokeCG.alpha * alphaScale) ?? strokeCG)
                ctx.setLineWidth(width)
                ctx.move(to: p0)
                ctx.addLine(to: p1)
                ctx.strokePath()
                guard depth > 0 else { return }
                for frac in [0.42, 0.74] {
                    let branchOrigin = CGPoint(x: origin.x + dirX * length * frac, y: origin.y + dirY * length * frac)
                    let subLen = length * (depth == 2 ? 0.38 : 0.34) * (1.0 - frac * 0.25)
                    drawBranch(branchOrigin, angleDeg: angleDeg + 56, length: subLen, depth: depth - 1, width: width * 0.68, alphaScale: alphaScale * 0.78)
                    drawBranch(branchOrigin, angleDeg: angleDeg - 56, length: subLen, depth: depth - 1, width: width * 0.68, alphaScale: alphaScale * 0.78)
                }
            }

            drawBranch(CGPoint(x: 4, y: 4), angleDeg: 42, length: 48, depth: 2, width: 0.92, alphaScale: 0.92)
            drawBranch(CGPoint(x: 16, y: 2), angleDeg: 22, length: 38, depth: 2, width: 0.78, alphaScale: 0.78)
            drawBranch(CGPoint(x: 2, y: 16), angleDeg: 66, length: 36, depth: 2, width: 0.78, alphaScale: 0.78)
            drawBranch(CGPoint(x: 34, y: 1), angleDeg: 14, length: 24, depth: 1, width: 0.62, alphaScale: 0.62)
            drawBranch(CGPoint(x: 1, y: 34), angleDeg: 76, length: 24, depth: 1, width: 0.62, alphaScale: 0.62)

            let spec = NSColor.white.withAlphaComponent(isDark ? 0.72 : 0.92).cgColor
            for i in 0..<55 {
                let d1 = sin(Double(i) * 12.9898 + 1.7) * 43758.5453
                let u1 = d1 - floor(d1)
                let d2 = sin(Double(i) * 78.233 + 3.1) * 43758.5453
                let u2 = d2 - floor(d2)
                let d3 = sin(Double(i) * 41.17 + 7.3) * 43758.5453
                let u3 = d3 - floor(d3)
                let dist = pow(u1, 1.35) * 68.0
                let ang = (0.08 + u2 * 0.84) * (.pi * 0.5)
                let dotPt = pt(CGFloat(cos(ang) * dist), CGFloat(sin(ang) * dist))
                let dotR = CGFloat(0.45 + u3 * 0.95) * s
                let dotAlpha = CGFloat(max(0.10, (1.0 - dist / 74.0) * (0.45 + u3 * 0.45)))
                ctx.setFillColor((spec.copy(alpha: dotAlpha) ?? spec))
                ctx.fillEllipse(in: CGRect(x: dotPt.x - dotR, y: dotPt.y - dotR, width: dotR * 2, height: dotR * 2))
            }

            drawCornerBevel(color: spec.copy(alpha: isDark ? 0.34 : 0.68) ?? spec, lineWidth: 1.0)

        case .prism:
            let rayPalette = [p1, p2, p3]
            let rays: [(CGFloat, CGFloat, CGFloat)] = [
                (16, 62, 0.95), (28, 56, 0.85), (41, 66, 1.05), (54, 52, 0.85), (67, 58, 0.90), (77, 42, 0.75)
            ]
            for (idx, ray) in rays.enumerated() {
                let rad = ray.0 * .pi / 180.0
                let c = rayPalette[idx % rayPalette.count]
                ctx.setStrokeColor(c.copy(alpha: min(0.90, c.alpha * 1.45)) ?? c)
                ctx.setLineWidth(ray.2)
                ctx.move(to: pt(2, 2))
                ctx.addLine(to: pt(2 + cos(rad) * ray.1, 2 + sin(rad) * ray.1))
                ctx.strokePath()
            }
            ctx.setFillColor(cornerSpec)
            drawDiamondStar(at: pt(18, 16), outer: 4.5)
            drawDiamondStar(at: pt(36, 11), outer: 3.4)
            drawDiamondStar(at: pt(12, 34), outer: 3.4)
            drawDiamondStar(at: pt(29, 28), outer: 3.0)
            drawCornerBevel(color: strokeCG, lineWidth: 1.15)

        case .caustics:
            for (idx, radius) in [24.0, 38.0, 52.0, 66.0].enumerated() {
                ctx.setStrokeColor(strokeCG.copy(alpha: strokeCG.alpha * CGFloat(0.95 - Double(idx) * 0.16)) ?? strokeCG)
                ctx.setLineWidth(0.9)
                ctx.move(to: pt(CGFloat(radius), 2))
                ctx.addQuadCurve(to: pt(2, CGFloat(radius)), control: pt(CGFloat(radius) * 0.56, CGFloat(radius) * 0.56))
                ctx.strokePath()
            }
            let beads: [(CGFloat, CGFloat, CGFloat)] = [
                (10, 14, 3.0), (22, 10, 2.4), (14, 28, 2.2), (34, 18, 3.2),
                (22, 42, 2.0), (46, 12, 2.0), (30, 31, 2.6), (52, 26, 1.8)
            ]
            for b in beads {
                let cp = pt(b.0, b.1)
                let rect = CGRect(x: cp.x - b.2, y: cp.y - b.2, width: b.2 * 2, height: b.2 * 2)
                ctx.setFillColor(c1)
                ctx.fillEllipse(in: rect)
                ctx.setStrokeColor(strokeCG)
                ctx.setLineWidth(0.8)
                ctx.strokeEllipse(in: rect)
                ctx.setFillColor(NSColor.white.withAlphaComponent(0.90).cgColor)
                ctx.fillEllipse(in: CGRect(x: cp.x - b.2 * 0.45, y: cp.y - b.2 * 0.45, width: max(1.2, b.2 * 0.5), height: max(1.2, b.2 * 0.5)))
            }
            drawCornerBevel(color: cornerSpec.copy(alpha: 0.72) ?? cornerSpec, lineWidth: 1.0)

        case .aurora:
            for radius in [28.0, 48.0] {
                ctx.setStrokeColor(strokeCG.copy(alpha: strokeCG.alpha * 0.55) ?? strokeCG)
                ctx.setLineWidth(0.7)
                ctx.move(to: pt(CGFloat(radius), 2))
                ctx.addQuadCurve(to: pt(2, CGFloat(radius)), control: pt(CGFloat(radius) * 0.58, CGFloat(radius) * 0.58))
                ctx.strokePath()
            }
            ctx.setFillColor(cornerSpec)
            drawDiamondStar(at: pt(16, 18), outer: 4.2)
            drawDiamondStar(at: pt(34, 12), outer: 3.0)
            drawDiamondStar(at: pt(12, 36), outer: 3.0)
            drawDiamondStar(at: pt(42, 30), outer: 2.6)
            for i in 0..<14 {
                let dist = 12.0 + seededUnit(i, salt: 97) * 46.0
                let ang = (0.10 + seededUnit(i, salt: 98) * 0.80) * (.pi * 0.5)
                let dp = pt(CGFloat(cos(ang) * dist), CGFloat(sin(ang) * dist))
                let dr = CGFloat(0.6 + seededUnit(i, salt: 99) * 0.8)
                ctx.setFillColor(strokeCG.copy(alpha: 0.72) ?? strokeCG)
                ctx.fillEllipse(in: CGRect(x: dp.x - dr, y: dp.y - dr, width: dr * 2, height: dr * 2))
            }
            drawCornerBevel(color: strokeCG, lineWidth: 1.0)

        case .rain:
            let drops: [(CGFloat, CGFloat, CGFloat)] = [
                (10, 12, 3.8), (22, 8, 2.6), (8, 25, 2.8), (20, 22, 4.2), (34, 12, 3.2),
                (15, 38, 2.4), (32, 28, 3.0), (46, 15, 2.2), (24, 48, 2.0), (42, 38, 2.5),
                (54, 10, 1.8), (10, 52, 1.9), (38, 52, 1.8)
            ]
            for d in drops {
                let cp = pt(d.0, d.1)
                let rect = CGRect(x: cp.x - d.2, y: cp.y - d.2 * 0.88, width: d.2 * 2, height: d.2 * 1.82)
                ctx.setFillColor(c1)
                ctx.fillEllipse(in: rect)
                ctx.setStrokeColor(strokeCG)
                ctx.setLineWidth(0.95)
                ctx.strokeEllipse(in: rect)
                ctx.setFillColor(cornerSpec)
                ctx.fillEllipse(in: CGRect(x: cp.x - d.2 * 0.45, y: cp.y - d.2 * 0.48, width: max(1.2, d.2 * 0.52), height: max(1.0, d.2 * 0.44)))
            }
            drawCornerBevel(color: strokeCG, lineWidth: 1.0)

        case .aether:
            for (idx, radius) in [22.0, 38.0, 56.0].enumerated() {
                ctx.setStrokeColor(strokeCG.copy(alpha: strokeCG.alpha * CGFloat(0.95 - Double(idx) * 0.18)) ?? strokeCG)
                ctx.setLineWidth(0.75)
                ctx.move(to: pt(CGFloat(radius), 2))
                ctx.addQuadCurve(to: pt(2, CGFloat(radius)), control: pt(CGFloat(radius) * 0.55, CGFloat(radius) * 0.55))
                ctx.strokePath()
            }
            for step in 0..<6 {
                let ang = CGFloat(10 + step * 14) * .pi / 180.0
                ctx.setStrokeColor(strokeCG.copy(alpha: 0.55) ?? strokeCG)
                ctx.setLineWidth(0.7)
                ctx.move(to: pt(cos(ang) * 34, sin(ang) * 34))
                ctx.addLine(to: pt(cos(ang) * 41, sin(ang) * 41))
                ctx.strokePath()
            }
            for node in [(22.0, 12.0), (14.0, 26.0), (36.0, 22.0), (48.0, 10.0)] {
                let np = pt(CGFloat(node.0), CGFloat(node.1))
                ctx.setFillColor(cornerSpec)
                ctx.fillEllipse(in: CGRect(x: np.x - 1.8, y: np.y - 1.8, width: 3.6, height: 3.6))
            }
            drawCornerBevel(color: cornerSpec, lineWidth: AetherVisual.atmosphereFrostRimWidth)

        case .amber:
            for i in 0..<24 {
                let dist = 8.0 + seededUnit(i, salt: 101) * 52.0
                let ang = (0.08 + seededUnit(i, salt: 102) * 0.84) * (.pi * 0.5)
                let dp = pt(CGFloat(cos(ang) * dist), CGFloat(sin(ang) * dist))
                let dr = CGFloat(0.9 + seededUnit(i, salt: 103) * 1.9)
                let alpha = CGFloat(max(0.18, (1.0 - dist / 62.0) * 0.75))
                ctx.setFillColor(strokeCG.copy(alpha: alpha) ?? strokeCG)
                ctx.fillEllipse(in: CGRect(x: dp.x - dr, y: dp.y - dr, width: dr * 2, height: dr * 2))
            }
            drawCornerBevel(color: cornerSpec.copy(alpha: 0.78) ?? cornerSpec, lineWidth: 1.1)

        case .none:
            break
        }

        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }
}

// MARK: - Settings Swatch Preview Card

/// Static vector scenery. Motion stays in the existing pausable layer tree.
/// The same geometry is used for the overview, the inspector and the swatches.
struct AtmosphereLandscape: View {
    let style: AppAtmosphereStyle
    let intensity: Double
    let compact: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if style.isVisible {
            let palette = AetherVisual.AtmospherePalette.forStyle(style)
            let tint = LinearGradient(
                colors: [palette.particlePrimary, palette.particleSecondary, palette.particleQuaternary],
                startPoint: .bottomLeading, endPoint: .topTrailing
            )
            ZStack(alignment: .trailing) {
                LinearGradient(colors: [palette.swatchTop, palette.swatchBottom],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                ZStack {
                    LandscapePath(style: style, detail: false)
                        .fill(tint)
                        .opacity(0.38)
                    LandscapePath(style: style, detail: true)
                        .stroke(tint, lineWidth: compact ? 0.8 : 1.1)
                }
                .frame(maxWidth: compact ? 320 : 440)
                .frame(maxHeight: 120, alignment: .bottom)
            }
            .clipped()
            .opacity(intensity * (compact ? 1 : contrast == .increased ? 0.16 : 0.48))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct LandscapePath: Shape {
    let style: AppAtmosphereStyle
    let detail: Bool

    func path(in rect: CGRect) -> Path {
        // Compose in a 320 × 100 space. Keep the left side quiet for labels.
        var p = Path()
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func line(_ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat) {
            p.move(to: point(x, y))
            p.addLine(to: point(u, v))
        }
        func ribbon(_ offset: CGFloat) {
            p.move(to: point(0, 112))
            p.addCurve(to: point(212, 47 + offset), control1: point(112, 24 + offset),
                       control2: point(128, 134 + offset))
            p.addQuadCurve(to: point(330, 32 + offset), control: point(270, -12 + offset))
        }
        switch style {
        case .winter:
            p.addLines([point(0, 103), point(68, 77), point(97, 84), point(166, 36),
                        point(187, 54), point(207, 46), point(259, 73), point(300, 58), point(330, 75)])
            if detail {
                p.addLines([point(146, 50), point(159, 48), point(166, 55), point(170, 45), point(181, 49)])
                p.addLines([point(98, 101), point(178, 72), point(216, 85), point(260, 73)])
            } else {
                p.addLine(to: point(330, 105))
                p.closeSubpath()
            }
        case .prism:
            for n in 0..<(detail ? 9 : 3) {
                let x = CGFloat(n) * (detail ? 13 : 45)
                p.addLines([point(32+x, 108), point(142+x, 43), point(112+x*1.8, -8)])
                if !detail {
                    p.addLine(to: point(158+x*1.8, -8))
                    p.addLine(to: point(158+x, 43))
                    p.closeSubpath()
                }
            }
        case .caustics, .aether:
            let orbit = style == .aether
            for n in 1...(detail ? 7 : 1) {
                let r = CGFloat(n) * (orbit ? 23 : 20)
                let oval = CGRect(x: -r, y: -r*0.26, width: 2*r, height: r*0.52)
                let transform = CGAffineTransform(translationX: 192, y: orbit ? 52 : 82)
                    .rotated(by: orbit ? -0.28 : 0)
                p.addEllipse(in: oval, transform: transform)
            }
        case .aurora:
            if detail {
                for n in 0..<9 { ribbon(CGFloat(n*n) * 0.55 - 14) }
            } else {
                ribbon(-14)
                p.addLine(to: point(330, 85))
                p.addCurve(to: point(0, 112), control1: point(218, 1), control2: point(216, 153))
                p.closeSubpath()
            }
        case .rain, .amber:
            break
        case .none:
            return p
        }
        // Fixed positions prevent the specks from jumping on redraw.
        for index in 0..<(style == .amber ? 19 : 32) {
            let x = CGFloat((index * 113 + 41) % 279 + 41)
            let y = CGFloat((index * 79 + index * index * 7) % 97)
            if style == .rain && detail {
                line(x, y, x + 5, y - CGFloat(9 + index % 15))
            } else if style == .amber || (style == .caustics && detail) || (!detail && style != .prism) {
                let radius: CGFloat
                switch style {
                case .amber: radius = detail ? 1 : CGFloat(3 + index % 11)
                case .caustics: radius = CGFloat(1 + index % 4)
                default: radius = CGFloat(1 + index % 3) * 0.65
                }
                p.addEllipse(in: CGRect(x: x, y: y, width: radius*2, height: radius*2))
            }
        }
        return p.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 320, y: rect.height / 100))
    }
}

struct AetherAtmosphereSwatchCard: View {
    let style: AppAtmosphereStyle
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let pal = AetherVisual.AtmospherePalette.forStyle(style)
        Button(action: action) {
            VStack(alignment: .leading, spacing: AetherVisual.sCompact) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [pal.swatchTop, pal.swatchBottom],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(height: AetherVisual.atmosphereSwatchHeight)
                        .overlay {
                            AtmosphereLandscape(style: style, intensity: 1, compact: true)
                            AetherAtmosphereBackdropView(overrideStyle: style, isLive: isHovered || isSelected, isCompact: true)
                        }
                        .overlay(alignment: .bottom) {
                            AetherAtmosphereGroundView(overrideStyle: style, isLive: isHovered || isSelected, isCompact: true, showForWinter: true)
                        }
                        .overlay {
                            AetherHeroCornerAccentView(overrideStyle: style)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                                .strokeBorder(AetherVisual.cardStroke, lineWidth: 0.5)
                        }

                    Image(systemName: style.symbolName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? AnyShapeStyle(AetherVisual.liquidAccentBlue) : AnyShapeStyle(AetherVisual.strongSecondaryText))
                        .padding(AetherVisual.sCompact)
                }

                HStack(spacing: AetherVisual.s1) {
                    Text(style.localizedTitle)
                        .font(.caption.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: AetherVisual.s1)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AetherVisual.liquidAccentBlue)
                    }
                }
            }
            .padding(AetherVisual.s2)
            .background(
                isSelected ? AetherVisual.selectionFill : (isHovered ? AetherVisual.hoverFill : AetherVisual.subtleFill),
                in: RoundedRectangle(cornerRadius: AetherVisual.atmosphereSwatchRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AetherVisual.atmosphereSwatchRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? AetherVisual.liquidAccentBlue : AetherVisual.cardStroke,
                        lineWidth: isSelected ? AetherVisual.atmosphereSwatchBorderWidth : 0.5
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: AetherVisual.atmosphereSwatchRadius, style: .continuous))
        }
        .buttonStyle(.aetherPressable)
        .onHover { isHovered = $0 }
        .help(style.localizedSubtitle)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("atmosphere-style-\(style.rawValue)")
    }
}
