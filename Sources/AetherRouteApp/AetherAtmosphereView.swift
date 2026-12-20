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

/// Interactive Quiet Luxury "Color Study · Light in a Line" refractive glass preview card
/// matching the video reference. Supports direct horizontal drag-scrubbing (`0%...100%`)
/// to sweep the fluted S-curve wave front and continuously shift the 4-tier color study.
struct AetherColorStudyPreviewCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let style: AppAtmosphereStyle
    let position: Double
    let onScrubPosition: ((Double) -> Void)?

    init(
        style: AppAtmosphereStyle,
        position: Double,
        onScrubPosition: ((Double) -> Void)? = nil
    ) {
        self.style = style
        self.position = min(max(position, 0.0), 1.0)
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
        let isDark = colorScheme == .dark
        let p = clampedPosition
        let sample = AetherColorStudySpectrum.sample(style: style, position: p, isDark: isDark)
        let cardShape = RoundedRectangle(cornerRadius: AetherVisual.compactPanelRadius, style: .continuous)

        let stop1 = min(0.84, max(0.06, sample.waveFrontRatio - 0.16))
        let stop2 = min(0.95, max(stop1 + 0.06, sample.waveFrontRatio + 0.12))
        let obsidianRamp = min(1.0, max(0.0, p / 0.34))
        let topLeadingColor = sample.t3.mixed(with: sample.t4, by: 0.38)
            .mixed(with: sample.t1, by: obsidianRamp)
        let midLeadingColor = sample.t3.mixed(with: sample.t4, by: 0.52)
            .mixed(with: sample.t2.mixed(with: sample.t1, by: 0.35 * p), by: obsidianRamp)
        let deepRight = AetherSRGB(r: 12.0 / 255.0, g: 12.0 / 255.0, b: 15.0 / 255.0)
            .mixed(with: sample.t4, by: 0.84)

        let leftIsLuminous = p >= 0.25
        let leadingInk = leftIsLuminous
            ? AetherSRGB(r: 15.0 / 255.0, g: 16.0 / 255.0, b: 19.0 / 255.0)
                .mixed(with: sample.t4, by: 0.70)
                .color(opacity: 0.94)
            : sample.t1.color(opacity: 0.96)
        let leadingSecondaryInk = leftIsLuminous
            ? AetherSRGB(r: 24.0 / 255.0, g: 25.0 / 255.0, b: 29.0 / 255.0)
                .mixed(with: sample.t4, by: 0.65)
                .color(opacity: 0.78)
            : sample.t1.mixed(with: sample.t2, by: 0.35).color(opacity: 0.88)
        let englishFullTitle = "\(style.englishLead) \(style.englishAccent)"
        let showsDistinctLocalizedName = style.localizedTitle != englishFullTitle

        GeometryReader { proxy in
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

                ForEach(0..<7, id: \.self) { ribIndex in
                    let ribShape = AetherColorStudyFlutedRibShape(
                        ribIndex: ribIndex,
                        position: p,
                        waveFrontRatio: sample.waveFrontRatio
                    )
                    ribShape
                        .stroke(
                            sample.t4.color(opacity: 0.12),
                            lineWidth: 11
                        )
                    ribShape
                        .stroke(
                            sample.t1.color(opacity: max(0.14, 0.56 - Double(abs(ribIndex - 3)) * 0.10)),
                            lineWidth: ribIndex == 3 ? 1.25 : 0.80
                        )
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
