import AppKit
import SwiftUI

/// Diagonal 28-degree architectural sunbeam polygon ("Light in a Line") rendered via pure
/// CoreAnimation-compatible vector `Path` without offscreen bitmap allocations.
private struct AetherColorStudySunbeamShape: Shape {
    let waveFrontRatio: Double

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        guard w > 4, h > 4 else { return path }
        let waveX = w * CGFloat(waveFrontRatio)
        let halfTopSpan = max(36, w * 0.22)
        let slant = max(44, h * 0.58)
        path.move(to: CGPoint(x: waveX - halfTopSpan * 0.65, y: 0))
        path.addLine(to: CGPoint(x: waveX + halfTopSpan, y: 0))
        path.addLine(to: CGPoint(x: waveX + halfTopSpan - slant, y: h))
        path.addLine(to: CGPoint(x: waveX - halfTopSpan * 0.65 - slant, y: h))
        path.closeSubpath()
        return path
    }
}

/// Single fluted S-curve refractive glass contour rib whose horizontal anchor and curvature
/// evolve smoothly as the spectrum position `p` scrubs from `0%` to `100%`.
private struct AetherColorStudyFlutedRibShape: Shape {
    let ribIndex: Int
    let position: Double
    let waveFrontRatio: Double

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        guard w > 8, h > 8 else { return path }
        let p = min(max(position, 0.0), 1.0)
        let waveX = w * CGFloat(waveFrontRatio)
        let spacing = max(16.0, min(36.0, w * 0.058)) * CGFloat(0.84 + 0.32 * p)
        let offset = (CGFloat(ribIndex) - 2.6) * spacing
        let xTop = waveX + offset + h * 0.18
        let xBot = waveX + offset - h * 0.15
        let bend = CGFloat(22.0 * sin(p * .pi + Double(ribIndex) * 0.36))

        path.move(to: CGPoint(x: xTop, y: -6))
        path.addCurve(
            to: CGPoint(x: xBot, y: h + 6),
            control1: CGPoint(x: xTop - bend, y: h * 0.36),
            control2: CGPoint(x: xBot + bend, y: h * 0.66)
        )
        return path
    }
}

/// Zero-CPU WindowServer GPU-composited CoreAnimation living caustic shimmer layer mounted
/// inside `AetherColorStudyPreviewCard` when a spectrum theme and Living Motion are active.
private struct AetherLivingCausticOverlayRepresentable: NSViewRepresentable, Equatable {
    let style: AppAtmosphereStyle
    let position: Double
    let isAnimating: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.style == rhs.style
            && abs(lhs.position - rhs.position) < 0.001
            && lhs.isAnimating == rhs.isAnimating
    }

    func makeNSView(context: Context) -> AetherLivingCausticNSView {
        let view = AetherLivingCausticNSView()
        view.configure(style: style, position: position, isAnimating: isAnimating)
        return view
    }

    func updateNSView(_ nsView: AetherLivingCausticNSView, context: Context) {
        nsView.configure(style: style, position: position, isAnimating: isAnimating)
    }
}

private final class AetherLivingCausticNSView: NSView {
    private var style: AppAtmosphereStyle = .nordicFjord
    private var position: Double = AppAtmosphereController.defaultIntensity
    private var isAnimating: Bool = true
    private var animSignature: String = ""
    private let sheenLayer = CAGradientLayer()
    private var causticRibs: [CAShapeLayer] = []

    override var wantsUpdateLayer: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func makeBackingLayer() -> CALayer {
        let root = CALayer()
        let noAnim: [String: CAAction] = [
            "bounds": NSNull(),
            "position": NSNull(),
            "hidden": NSNull(),
            "colors": NSNull(),
            "locations": NSNull(),
            "startPoint": NSNull(),
            "endPoint": NSNull(),
            "path": NSNull(),
            "strokeColor": NSNull(),
            "opacity": NSNull(),
            "transform": NSNull(),
        ]
        root.actions = noAnim
        sheenLayer.actions = noAnim
        root.addSublayer(sheenLayer)

        var ribs: [CAShapeLayer] = []
        ribs.reserveCapacity(5)
        for idx in 0..<5 {
            let rib = CAShapeLayer()
            rib.fillColor = nil
            rib.lineWidth = idx == 2 ? 1.35 : 0.85
            rib.actions = noAnim
            root.addSublayer(rib)
            ribs.append(rib)
        }
        causticRibs = ribs
        return root
    }

    func configure(style: AppAtmosphereStyle, position: Double, isAnimating: Bool) {
        self.style = style
        self.position = min(max(position, 0.0), 1.0)
        self.isAnimating = isAnimating
        refreshLayers()
    }

    override func layout() {
        super.layout()
        refreshLayers()
    }

    override func updateLayer() {
        refreshLayers()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopAnimations()
        } else {
            refreshLayers()
        }
    }

    private func stopAnimations() {
        guard !animSignature.isEmpty else { return }
        animSignature = ""
        sheenLayer.removeAllAnimations()
        for rib in causticRibs {
            rib.removeAllAnimations()
        }
    }

    private func refreshLayers() {
        let w = bounds.width
        let h = bounds.height
        guard w > 16, h > 16, style.isSpectrumTheme else {
            stopAnimations()
            sheenLayer.isHidden = true
            for rib in causticRibs { rib.isHidden = true }
            return
        }

        let tiers = style.tiers
        let p = position
        let waveRatio = CGFloat(0.14 + 0.72 * p)

        sheenLayer.isHidden = false
        sheenLayer.frame = bounds
        let sPoint = CGPoint(x: max(0.0, waveRatio - 0.22), y: 1.0)
        let ePoint = CGPoint(x: min(1.0, waveRatio + 0.20), y: 0.0)
        sheenLayer.startPoint = sPoint
        sheenLayer.endPoint = ePoint
        sheenLayer.colors = [
            NSColor.clear.cgColor,
            tiers.t1.nsColor(alpha: 0.22).cgColor,
            tiers.t2.nsColor(alpha: 0.12).cgColor,
            NSColor.clear.cgColor,
        ]
        sheenLayer.locations = [0.0, 0.48, 0.72, 1.0]

        let waveX = w * waveRatio
        let spacing = max(16.0, min(36.0, w * 0.058)) * CGFloat(0.84 + 0.32 * p)
        for (idx, rib) in causticRibs.enumerated() {
            rib.isHidden = false
            rib.frame = bounds
            let offset = (CGFloat(idx) - 1.8) * spacing
            let xTop = waveX + offset + h * 0.18
            let xBot = waveX + offset - h * 0.15
            let bend = CGFloat(22.0 * sin(p * .pi + Double(idx + 1) * 0.38))

            let path = CGMutablePath()
            let topY = isFlipped ? -6.0 : h + 6.0
            let botY = isFlipped ? h + 6.0 : -6.0
            let c1Y = isFlipped ? h * 0.36 : h * 0.64
            let c2Y = isFlipped ? h * 0.66 : h * 0.34
            path.move(to: CGPoint(x: xTop, y: topY))
            path.addCurve(
                to: CGPoint(x: xBot, y: botY),
                control1: CGPoint(x: xTop - bend, y: c1Y),
                control2: CGPoint(x: xBot + bend, y: c2Y)
            )
            rib.path = path
            rib.strokeColor = tiers.t1.nsColor(alpha: idx == 2 ? 0.42 : 0.26).cgColor
        }

        let shouldRun = isAnimating
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && !AetherVisual.isReduceMotionForced
        guard shouldRun else {
            stopAnimations()
            return
        }

        let sig = "\(Int((p * 100.0).rounded()))"
        guard sig != animSignature || sheenLayer.animation(forKey: "previewSweepStart") == nil else { return }
        animSignature = sig

        let ease = CAMediaTimingFunction(name: .easeInEaseOut)

        let sweepStart = CABasicAnimation(keyPath: "startPoint")
        sweepStart.fromValue = CGPoint(x: max(0.0, sPoint.x - 0.11), y: sPoint.y)
        sweepStart.toValue = CGPoint(x: min(1.0, sPoint.x + 0.11), y: sPoint.y)
        sweepStart.duration = 6.4
        sweepStart.autoreverses = true
        sweepStart.repeatCount = .infinity
        sweepStart.isRemovedOnCompletion = false
        sweepStart.timingFunction = ease

        let sweepEnd = CABasicAnimation(keyPath: "endPoint")
        sweepEnd.fromValue = CGPoint(x: max(0.0, ePoint.x - 0.11), y: ePoint.y)
        sweepEnd.toValue = CGPoint(x: min(1.0, ePoint.x + 0.11), y: ePoint.y)
        sweepEnd.duration = 6.4
        sweepEnd.autoreverses = true
        sweepEnd.repeatCount = .infinity
        sweepEnd.isRemovedOnCompletion = false
        sweepEnd.timingFunction = ease

        sheenLayer.add(sweepStart, forKey: "previewSweepStart")
        sheenLayer.add(sweepEnd, forKey: "previewSweepEnd")

        for (idx, rib) in causticRibs.enumerated() {
            let amp = CGFloat(10.0 + Double(idx % 3) * 4.0)
            let drift = CABasicAnimation(keyPath: "transform.translation.x")
            drift.fromValue = -amp
            drift.toValue = amp
            drift.duration = 5.2 + Double(idx) * 0.55
            drift.timeOffset = Double(idx) * 0.75
            drift.autoreverses = true
            drift.repeatCount = .infinity
            drift.isRemovedOnCompletion = false
            drift.timingFunction = ease

            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 0.45
            pulse.toValue = 1.0
            pulse.duration = 3.8 + Double(idx) * 0.45
            pulse.timeOffset = Double(idx) * 0.6
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.isRemovedOnCompletion = false
            pulse.timingFunction = ease

            rib.add(drift, forKey: "previewRibDrift")
            rib.add(pulse, forKey: "previewRibPulse")
        }
    }
}

/// Interactive Quiet Luxury "Color Study · Living Light in a Line" refractive glass preview card.
/// Supports both `.classic` (Pure Default White & Black) and the 10 GPU-animated 4-tier
/// spectrum themes with direct horizontal drag-scrubbing (`0%...100%`).
struct AetherColorStudyPreviewCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: AppAtmosphereStyle
    let position: Double
    let isMotionEnabled: Bool
    let onScrubPosition: ((Double) -> Void)?

    init(
        style: AppAtmosphereStyle,
        position: Double,
        isMotionEnabled: Bool = true,
        onScrubPosition: ((Double) -> Void)? = nil
    ) {
        self.style = style
        self.position = min(max(position, 0.0), 1.0)
        self.isMotionEnabled = isMotionEnabled
        self.onScrubPosition = onScrubPosition
    }

    private var clampedPosition: Double {
        min(max(position, 0.0), 1.0)
    }

    private var percentValue: Int {
        Int((clampedPosition * 100.0).rounded())
    }

    private var phase: AppColorStudySpectrumPhase {
        AppColorStudySpectrumPhase.phase(for: clampedPosition)
    }

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: AetherVisual.compactPanelRadius, style: .continuous)
        if style == .classic {
            classicMonochromePreview(in: cardShape)
        } else {
            spectrumPreview(in: cardShape)
        }
    }

    private func classicMonochromePreview(in cardShape: RoundedRectangle) -> some View {
        let galleryWhite = AetherSRGB(hex: 0xF5F5F7)
        let softSilver = AetherSRGB(hex: 0xE6E6EB)
        let smokedSlate = AetherSRGB(hex: 0x1D1E24)
        let obsidianBlack = AetherSRGB(hex: 0x101013)
        let darkInk = AetherSRGB(hex: 0x141518).color(opacity: 0.94)
        let mutedInk = AetherSRGB(hex: 0x3A3C42).color(opacity: 0.80)
        let lightInk = AetherSRGB(hex: 0xF5F5F7).color(opacity: 0.95)
        let englishFullTitle = "\(style.englishLead) \(style.englishAccent)"
        let showsDistinctLocalizedName = style.localizedTitle != englishFullTitle

        return ZStack {
            LinearGradient(
                stops: [
                    .init(color: galleryWhite.color(), location: 0.0),
                    .init(color: softSilver.color(), location: 0.50),
                    .init(color: smokedSlate.color(), location: 0.505),
                    .init(color: obsidianBlack.color(), location: 1.0),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HStack(alignment: .center, spacing: AetherVisual.s3) {
                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    HStack(spacing: AetherVisual.sCompact) {
                        Circle()
                            .fill(darkInk)
                            .frame(width: AetherVisual.sCompact, height: AetherVisual.sCompact)
                        Text(verbatim: "DEFAULT THEME · 00")
                            .font(.caption2.weight(.semibold))
                            .tracking(1.4)
                            .foregroundStyle(mutedInk)
                            .lineLimit(1)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: AetherVisual.sCompact) {
                        Text(verbatim: style.englishLead)
                            .font(.title.weight(.regular))
                            .fontDesign(.serif)
                        Text(verbatim: style.englishAccent)
                            .font(.title.weight(.regular).italic())
                            .fontDesign(.serif)
                    }
                    .foregroundStyle(darkInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                    HStack(spacing: AetherVisual.sCompact) {
                        if showsDistinctLocalizedName {
                            Text(verbatim: style.localizedTitle)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(mutedInk)
                                .lineLimit(1)
                        }
                        HStack(spacing: AetherVisual.s1) {
                            ForEach(Array(style.tierList.enumerated()), id: \.offset) { _, tierRGB in
                                Circle()
                                    .fill(tierRGB.color())
                                    .frame(width: AetherVisual.s2, height: AetherVisual.s2)
                                    .overlay {
                                        Circle()
                                            .strokeBorder(
                                                AetherSRGB(r: 0, g: 0, b: 0).color(opacity: 0.18),
                                                lineWidth: 0.5
                                            )
                                    }
                            }
                        }
                    }
                }

                Spacer(minLength: AetherVisual.s2)

                VStack(alignment: .trailing, spacing: AetherVisual.s1) {
                    Text(AppLocalization.string("White & Black"))
                        .font(.title3.weight(.medium))
                        .fontDesign(.serif)
                        .foregroundStyle(lightInk)
                        .lineLimit(1)
                    Text(AppLocalization.string("Original clean canvas"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(softSilver.color(opacity: 0.82))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, AetherVisual.s5)
            .padding(.vertical, AetherVisual.s3)
        }
        .clipShape(cardShape)
        .overlay {
            cardShape.strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 1)
        }
        .frame(height: AetherVisual.colorStudyPreviewHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(AppLocalization.string("Color study preview"))
        .accessibilityValue(Text(verbatim: style.localizedTitle))
        .accessibilityIdentifier("color-study-preview-card")
    }

    @ViewBuilder
    private func spectrumFlutedRibs(sample: AetherColorStudySample, position: Double) -> some View {
        ForEach(0..<7, id: \.self) { ribIndex in
            let ribShape = AetherColorStudyFlutedRibShape(
                ribIndex: ribIndex,
                position: position,
                waveFrontRatio: sample.waveFrontRatio
            )
            let highlightOpacity = max(0.14, 0.56 - Double(abs(ribIndex - 3)) * 0.10)
            let highlightWidth: CGFloat = ribIndex == 3 ? 1.25 : 0.80
            ribShape.stroke(sample.t4.color(opacity: 0.12), lineWidth: 11)
            ribShape.stroke(sample.t1.color(opacity: highlightOpacity), lineWidth: highlightWidth)
        }
    }

    private func spectrumPreview(in cardShape: RoundedRectangle) -> some View {
        let isDark = colorScheme == .dark
        let p = clampedPosition
        let sample = AetherColorStudySpectrum.sample(style: style, position: p, isDark: isDark)

        let stop1 = min(0.84, max(0.06, sample.waveFrontRatio - 0.16))
        let stop2 = min(0.95, max(stop1 + 0.06, sample.waveFrontRatio + 0.12))
        let obsidianRamp = min(1.0, max(0.0, (p - 0.16) / 0.26))
        let topLeadingColor = sample.t3.mixed(with: sample.t4, by: 0.46)
            .mixed(with: sample.t1, by: obsidianRamp)
        let midLeadingColor = sample.t3.mixed(with: sample.t4, by: 0.56)
            .mixed(with: sample.t2.mixed(with: sample.t1, by: 0.35 * p), by: obsidianRamp)
        let deepRight = AetherSRGB(r: 12.0 / 255.0, g: 12.0 / 255.0, b: 15.0 / 255.0)
            .mixed(with: sample.t4, by: 0.84)

        let leadingBackdrop = topLeadingColor.mixed(with: midLeadingColor, by: 0.35)
        let darkInkCandidate = AetherSRGB(r: 15.0 / 255.0, g: 16.0 / 255.0, b: 19.0 / 255.0)
            .mixed(with: sample.t4, by: 0.68)
        let lightInkCandidate = sample.t1
        let leftIsLuminous = darkInkCandidate.contrastRatio(against: leadingBackdrop)
            >= lightInkCandidate.contrastRatio(against: leadingBackdrop)
        let leadingInk = leftIsLuminous
            ? darkInkCandidate.color(opacity: 0.94)
            : lightInkCandidate.color(opacity: 0.96)
        let leadingSecondaryInk = leftIsLuminous
            ? AetherSRGB(r: 24.0 / 255.0, g: 25.0 / 255.0, b: 29.0 / 255.0)
                .mixed(with: sample.t4, by: 0.62)
                .color(opacity: 0.80)
            : sample.t1.mixed(with: sample.t2, by: 0.28).color(opacity: 0.90)
        let englishFullTitle = "\(style.englishLead) \(style.englishAccent)"
        let showsDistinctLocalizedName = style.localizedTitle != englishFullTitle
        let shouldAnimatePreview = isMotionEnabled && !AetherVisual.isReduceMotionEffective(reduceMotion)

        return GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            ZStack {
                LinearGradient(
                    stops: [
                        .init(color: topLeadingColor.color(), location: 0.0),
                        .init(color: midLeadingColor.color(), location: stop1),
                        .init(color: sample.t3.mixed(with: sample.t2, by: 0.25 * p).color(), location: stop2),
                        .init(color: deepRight.color(), location: 1.0),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                AetherColorStudySunbeamShape(waveFrontRatio: sample.waveFrontRatio)
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: sample.t1.color(opacity: 0.0), location: 0.0),
                                .init(color: sample.t1.color(opacity: 0.20 + 0.14 * sin(p * .pi)), location: 0.46),
                                .init(color: sample.t2.color(opacity: 0.11), location: 0.70),
                                .init(color: sample.t4.color(opacity: 0.0), location: 1.0),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                spectrumFlutedRibs(sample: sample, position: p)

                if onScrubPosition != nil {
                    AetherLivingCausticOverlayRepresentable(
                        style: style,
                        position: p,
                        isAnimating: shouldAnimatePreview
                    )
                    .equatable()
                    .allowsHitTesting(false)
                }

                HStack(alignment: .center, spacing: AetherVisual.s3) {
                    VStack(alignment: .leading, spacing: AetherVisual.s1) {
                        HStack(spacing: AetherVisual.sCompact) {
                            Circle()
                                .fill(leadingInk)
                                .frame(width: AetherVisual.sCompact, height: AetherVisual.sCompact)
                            Text(verbatim: "COLOR STUDY · \(style.studyNumber)")
                                .font(.caption2.weight(.semibold))
                                .tracking(1.4)
                                .foregroundStyle(leadingSecondaryInk)
                                .lineLimit(1)
                        }

                        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.sCompact) {
                            Text(verbatim: style.englishLead)
                                .font(.title.weight(.regular))
                                .fontDesign(.serif)
                            Text(verbatim: style.englishAccent)
                                .font(.title.weight(.regular).italic())
                                .fontDesign(.serif)
                        }
                        .foregroundStyle(leadingInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)

                        HStack(spacing: AetherVisual.sCompact) {
                            if showsDistinctLocalizedName {
                                Text(verbatim: style.localizedTitle)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(leadingSecondaryInk)
                                    .lineLimit(1)
                            }
                            HStack(spacing: AetherVisual.s1) {
                                ForEach(Array(style.tierList.enumerated()), id: \.offset) { _, tierRGB in
                                    Circle()
                                        .fill(tierRGB.color())
                                        .frame(width: AetherVisual.s2, height: AetherVisual.s2)
                                        .overlay {
                                            Circle()
                                                .strokeBorder(
                                                    AetherSRGB(r: 0, g: 0, b: 0).color(opacity: 0.18),
                                                    lineWidth: 0.5
                                                )
                                        }
                                }
                            }
                        }
                    }

                    Spacer(minLength: AetherVisual.s2)

                    VStack(alignment: .trailing, spacing: AetherVisual.s1) {
                        HStack(alignment: .top, spacing: AetherVisual.sMicro) {
                            Text(verbatim: "\(percentValue)")
                                .font(.largeTitle.weight(.regular).monospacedDigit())
                                .fontDesign(.serif)
                                .aetherLiveValue()
                            Text(verbatim: "%")
                                .font(.callout.weight(.medium))
                                .fontDesign(.serif)
                        }
                        .foregroundStyle(sample.t1.color(opacity: 0.96))

                        Text(verbatim: phase.localizedTitle)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(sample.t2.color(opacity: 0.90))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, AetherVisual.s5)
                .padding(.vertical, AetherVisual.s3)
            }
            .clipShape(cardShape)
            .overlay {
                cardShape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: AetherSRGB(r: 1, g: 1, b: 1).color(opacity: 0.62), location: 0.0),
                            .init(color: sample.t2.color(opacity: 0.42), location: 0.55),
                            .init(color: AetherSRGB(r: 1, g: 1, b: 1).color(opacity: 0.16), location: 1.0),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .contentShape(cardShape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard let onScrubPosition else { return }
                        let ratio = min(max(Double(value.location.x / width), 0.0), 1.0)
                        onScrubPosition((ratio * 100.0).rounded() / 100.0)
                    }
            )
        }
        .frame(height: AetherVisual.colorStudyPreviewHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(AppLocalization.string("Color study preview"))
        .accessibilityValue(Text(verbatim: "\(style.localizedTitle), \(percentValue)%"))
        .accessibilityHint(AppLocalization.string("Drag horizontally to shift color across the four-tier spectrum"))
        .accessibilityIdentifier("color-study-preview-card")
    }
}

/// Legacy compatibility backdrop views preserved as zero-allocation no-ops because
/// window-level "Light in a Line" fluted optics run inside `AetherBackdropTintNSView`'s
/// hardware-composited `CAGradientLayer` + `CAShapeLayer` sublayers.
struct AetherAtmosphereBackdropView: View {
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    var overrideStyle: AppAtmosphereStyle? = nil
    var isLive: Bool = true
    var isCompact: Bool = false

    init(
        overrideStyle: AppAtmosphereStyle? = nil,
        isLive: Bool = true,
        isCompact: Bool = false,
        controller _: AppAtmosphereController = .shared
    ) {
        self.overrideStyle = overrideStyle
        self.isLive = isLive
        self.isCompact = isCompact
    }

    var body: some View {
        EmptyView()
    }
}

struct AetherAtmosphereGroundView: View {
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    var showForWinter: Bool = true

    init(
        overrideStyle _: AppAtmosphereStyle? = nil,
        isLive _: Bool = true,
        isMenuBar _: Bool = false,
        showForWinter: Bool = true,
        controller _: AppAtmosphereController = .shared
    ) {
        self.showForWinter = showForWinter
    }

    var body: some View {
        EmptyView()
    }
}

struct AetherHeroTopSnowRidgeView: View {
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    init(
        overrideStyle _: AppAtmosphereStyle? = nil,
        isLive _: Bool = true,
        controller _: AppAtmosphereController = .shared
    ) {}

    var body: some View {
        EmptyView()
    }
}

struct AetherHeroCornerAccentView: View {
    init(
        overrideStyle _: AppAtmosphereStyle? = nil,
        controller _: AppAtmosphereController = .shared
    ) {}

    var body: some View {
        EmptyView()
    }
}
