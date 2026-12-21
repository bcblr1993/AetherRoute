import AetherRouteKit
import AppKit
import SwiftUI

// MARK: - v4.0 Fanito-Inspired Precision Micro-Visualizations
//
// Zero-allocation single-pass `Canvas` micro-instruments designed for the
// unified smoked-slate glass sheet. Every component renders in tonal
// silver-white / pure-ink (`AetherVisual.instrumentInk*`), respects
// `accessibilityReduceMotion`, and isolates high-frequency telemetry to leaf
// views so page-level redraws remain zero.

/// Concentric dashed monochrome rotor with directional throughput arrow (`↓` / `↑`),
/// flanking the mirrored Hero RX / TX readouts.
struct AetherInstrumentRotorBadge: View {
    enum Direction {
        case down
        case up
    }

    let direction: Direction
    var size: CGFloat = AetherVisual.cardTileSize
    var isActive: Bool = true

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let r = min(w, h) * 0.5
            let center = CGPoint(x: w * 0.5, y: h * 0.5)
            guard r > 4 else { return }

            let outerRect = CGRect(
                x: center.x - r + 1,
                y: center.y - r + 1,
                width: (r - 1) * 2,
                height: (r - 1) * 2
            )
            context.stroke(
                Path(ellipseIn: outerRect),
                with: .color(AetherVisual.instrumentInkDim),
                lineWidth: 1.15
            )

            let innerR = r * 0.69
            let innerRect = CGRect(
                x: center.x - innerR,
                y: center.y - innerR,
                width: innerR * 2,
                height: innerR * 2
            )
            context.stroke(
                Path(ellipseIn: innerRect),
                with: .color(isActive ? AetherVisual.instrumentInkMid : AetherVisual.instrumentInkDim),
                style: StrokeStyle(lineWidth: 1.15, dash: [3.2, 2.6])
            )

            let arm = r * 0.34
            let tip = r * 0.19
            var arrow = Path()
            switch direction {
            case .down:
                let startY = center.y - arm
                let endY = center.y + arm
                arrow.move(to: CGPoint(x: center.x, y: startY))
                arrow.addLine(to: CGPoint(x: center.x, y: endY))
                arrow.move(to: CGPoint(x: center.x - tip, y: endY - tip))
                arrow.addLine(to: CGPoint(x: center.x, y: endY))
                arrow.addLine(to: CGPoint(x: center.x + tip, y: endY - tip))
            case .up:
                let startY = center.y + arm
                let endY = center.y - arm
                arrow.move(to: CGPoint(x: center.x, y: startY))
                arrow.addLine(to: CGPoint(x: center.x, y: endY))
                arrow.move(to: CGPoint(x: center.x - tip, y: endY + tip))
                arrow.addLine(to: CGPoint(x: center.x, y: endY))
                arrow.addLine(to: CGPoint(x: center.x + tip, y: endY + tip))
            }
            context.stroke(
                arrow,
                with: .color(isActive ? AetherVisual.instrumentInkPrimary : AetherVisual.instrumentInkMid),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Razor-thin 4pt monochrome horizontal load gauge with a vertical peak/target needle (`|`).
struct AetherInstrumentTargetGauge: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    /// Current normalized fill (`0...1`).
    let progress: Double
    /// Normalized peak/target marker position (`0...1`).
    let targetMarker: Double
    var usesSecondaryTone: Bool = false

    var body: some View {
        let isDark = colorScheme == .dark
        let sample = AetherColorStudySpectrum.sample(
            style: colorStudy.style,
            position: colorStudy.position,
            isDark: isDark
        )
        let primaryFill: Color = (!colorStudy.style.isSpectrumTheme || colorStudy.style == .silverNoir)
            ? AetherVisual.instrumentInkPrimary
            : sample.pulsePrimaryRGB.color(opacity: isDark ? 0.92 : 0.88)
        let secondaryFill: Color = (!colorStudy.style.isSpectrumTheme || colorStudy.style == .silverNoir)
            ? AetherVisual.instrumentInkMid
            : sample.pulseSecondaryRGB.color(opacity: isDark ? 0.76 : 0.72)

        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 4, h > 2 else { return }

            let trackH: CGFloat = 4
            let trackY = (h - trackH) * 0.5
            let trackRect = CGRect(x: 0, y: trackY, width: w, height: trackH)
            context.fill(
                Path(roundedRect: trackRect, cornerRadius: trackH * 0.5),
                with: .color(AetherVisual.instrumentInkDim)
            )

            let clamped = CGFloat(max(0, min(1, progress)))
            if clamped > 0.008 {
                let fillW = max(trackH, w * clamped)
                let fillRect = CGRect(x: 0, y: trackY, width: min(w, fillW), height: trackH)
                context.fill(
                    Path(roundedRect: fillRect, cornerRadius: trackH * 0.5),
                    with: .color(usesSecondaryTone ? secondaryFill : primaryFill)
                )
            }

            let needleRatio = CGFloat(max(0.03, min(0.97, targetMarker)))
            if targetMarker > 0.02 {
                let needleX = w * needleRatio
                let needleRect = CGRect(x: needleX - 0.75, y: max(0, trackY - 3), width: 1.5, height: min(h, trackH + 6))
                context.fill(
                    Path(roundedRect: needleRect, cornerRadius: AetherVisual.instrumentBarRadius),
                    with: .color(primaryFill)
                )
            }
        }
        .frame(height: AetherVisual.sRow)
        .accessibilityHidden(true)
    }
}

/// Leaf gauge observer driving `AetherInstrumentTargetGauge` from live telemetry without
/// invalidating parent views.
struct AetherLiveThroughputGaugeLeaf: View {
    let isDownload: Bool
    let isConnected: Bool
    let isLive: Bool
    @ObservedObject var model: NetworkTelemetryViewModel

    var body: some View {
        let rate = isConnected
            ? Double(isDownload ? model.snapshot.downloadBytesPerSecond : model.snapshot.uploadBytesPerSecond)
            : 0
        let samples = model.history.samples
        let peakSample = samples.reduce(0.0) { acc, sample in
            max(acc, isDownload ? sample.download : sample.upload)
        }
        let peak = max(rate, peakSample)
        // Smooth log-normalized 100 MB/s instrument scale so both 80 KB/s and 50 MB/s read clearly.
        let ceiling = max(peak * 1.32, 4_000_000.0)
        let normRate = rate > 0 ? min(1.0, log10(1 + rate / 16_384) / log10(1 + ceiling / 16_384)) : 0
        let normPeak = peak > 0 ? min(0.96, log10(1 + peak / 16_384) / log10(1 + ceiling / 16_384)) : 0
        AetherInstrumentTargetGauge(
            progress: isLive || isConnected ? normRate : 0,
            targetMarker: isConnected ? normPeak : 0,
            usesSecondaryTone: !isDownload
        )
    }
}

/// Synchronized row of vertical rounded micro-bars beneath the monochrome waveform chart
/// (Fanito's signature dual-layer chart rhythm).
struct AetherSynchronizedPulseBars: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    let samples: [TrafficHistory.Sample]
    let windowEnd: Date
    var windowDuration: TimeInterval = TrafficHistory.window
    var barCount: Int = 52
    var barHeight: CGFloat = 13

    var body: some View {
        let isDark = colorScheme == .dark
        let studySample = AetherColorStudySpectrum.sample(
            style: colorStudy.style,
            position: colorStudy.position,
            isDark: isDark
        )
        let isCustomTone = colorStudy.style.isSpectrumTheme && colorStudy.style != .silverNoir
        let waveIdx = Double(max(1, barCount - 1)) * studySample.waveFrontRatio

        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 12, h > 3, barCount > 4 else { return }

            let gap: CGFloat = barCount > 48 ? 2.6 : 2.4
            let rawBarW = (w - CGFloat(barCount - 1) * gap) / CGFloat(barCount)
            let barW = max(1.8, min(4.2, rawBarW))
            let step = barCount > 1 ? (w - barW) / CGFloat(barCount - 1) : 0

            var maxTraffic: Double = 65_536
            for sample in samples {
                let age = windowEnd.timeIntervalSince(sample.date)
                if age >= 0, age <= windowDuration {
                    let combined = sample.download + sample.upload
                    if combined > maxTraffic { maxTraffic = combined }
                }
            }

            let sliceDuration = windowDuration / Double(barCount)
            for idx in 0..<barCount {
                let sliceAgeCenter = windowDuration - (Double(idx) + 0.5) * sliceDuration
                var bestVal: Double = 0
                var minDist = sliceDuration * 1.35
                for sample in samples {
                    let age = windowEnd.timeIntervalSince(sample.date)
                    let dist = abs(age - sliceAgeCenter)
                    if dist <= minDist {
                        minDist = dist
                        bestVal = sample.download + sample.upload
                    }
                }
                let ratio = bestVal > 0
                    ? CGFloat(min(1.0, 0.18 + 0.82 * sqrt(min(1.0, bestVal / maxTraffic))))
                    : 0.18
                let bh = max(2.2, h * ratio)
                let x = CGFloat(idx) * step
                let rect = CGRect(x: x, y: h - bh, width: barW, height: bh)
                let tone: Color
                if isCustomTone && ratio > 0.24 {
                    let nearBoost = max(0.0, 1.0 - abs(Double(idx) - waveIdx) / 14.0)
                    let barRGB = studySample.pulseSecondaryRGB.mixed(
                        with: studySample.pulsePrimaryRGB,
                        by: 0.35 + 0.65 * nearBoost
                    )
                    tone = barRGB.color(opacity: (isDark ? 0.68 : 0.64) + 0.24 * nearBoost)
                } else {
                    tone = ratio > 0.28
                        ? AetherVisual.instrumentInkMid
                        : AetherVisual.instrumentInkDim
                }
                context.fill(
                    Path(roundedRect: rect, cornerRadius: min(1.5, barW * 0.5)),
                    with: .color(tone)
                )
            }
        }
        .frame(height: barHeight)
        .accessibilityHidden(true)
    }
}

/// Leaf wrapper observing `NetworkTelemetryViewModel` for `AetherSynchronizedPulseBars`.
struct AetherLivePulseBarsLeaf: View {
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool
    var barCount: Int = 52
    var barHeight: CGFloat = 13

    var body: some View {
        let samples = isConnected ? model.history.samples : []
        let end = samples.last?.date ?? .now
        AetherSynchronizedPulseBars(
            samples: samples,
            windowEnd: end,
            barCount: barCount,
            barHeight: barHeight
        )
    }
}

/// Sorted vertical rounded pillars visualizing proxy node responsiveness across the active group
/// (inspired by Fanito's `CoreBarsGraphic`).
struct AetherNodeSpectrumPillars: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    let groupName: String?
    let members: [String]
    @ObservedObject var latencyStore: ProxyLatencyStore
    var pillarCount: Int = 20
    var height: CGFloat = 24

    var body: some View {
        let isDark = colorScheme == .dark
        let useSpectrum = colorStudy.style.isSpectrumTheme && colorStudy.style != .silverNoir
        let sample = AetherColorStudySpectrum.sample(style: colorStudy.style, position: colorStudy.position, isDark: isDark)
        let primaryTone = useSpectrum ? sample.pulsePrimaryRGB.color(opacity: isDark ? 0.92 : 0.88) : AetherVisual.instrumentInkPrimary
        let secondaryTone = useSpectrum ? sample.pulseSecondaryRGB.color(opacity: isDark ? 0.68 : 0.64) : AetherVisual.instrumentInkMid
        let bars = resolvedBarRatios()
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let count = bars.count
            guard w > 12, h > 4, count > 0 else { return }

            let gap: CGFloat = 2.5
            let rawW = (w - CGFloat(count - 1) * gap) / CGFloat(count)
            let barW = max(2.5, min(7.5, rawW))
            let totalUsed = CGFloat(count) * barW + CGFloat(count - 1) * gap
            let actualGap = totalUsed > w && count > 1 ? max(1.2, (w - CGFloat(count) * barW) / CGFloat(count - 1)) : gap

            for (idx, item) in bars.enumerated() {
                let x = CGFloat(idx) * (barW + actualGap)
                if x + barW > w + 0.5 { break }
                let bh = max(3.5, h * item.heightRatio)
                let rect = CGRect(x: x, y: h - bh, width: barW, height: bh)
                let fill: Color = if !item.isTested {
                    AetherVisual.instrumentInkDim
                } else if item.isFast {
                    primaryTone
                } else {
                    secondaryTone
                }
                context.fill(
                    Path(roundedRect: rect, cornerRadius: min(2.0, barW * 0.42)),
                    with: .color(fill)
                )
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private struct BarMetric {
        let heightRatio: CGFloat
        let isTested: Bool
        let isFast: Bool
    }

    private func resolvedBarRatios() -> [BarMetric] {
        let count = max(6, pillarCount)
        let filtered = members.filter {
            let upper = $0.uppercased()
            return upper != "DIRECT" && upper != "REJECT" && upper != "REJECT-DROP"
                && !InitialProxySelectionPolicy.isSubscriptionMetadata($0)
        }
        guard !filtered.isEmpty else {
            return (0..<count).map { idx in
                let falloff = max(0.20, 0.88 - Double(idx) * 0.032)
                return BarMetric(heightRatio: CGFloat(falloff), isTested: false, isFast: false)
            }
        }

        let groupMap = groupName.flatMap { latencyStore.proxyLatencies[$0]?.resultsByMember } ?? [:]
        var measuredMs: [Int] = []
        var untestedCount = 0
        for member in filtered {
            if let result = groupMap[member], let ms = result.delayMilliseconds, ms > 0 {
                measuredMs.append(Int(ms))
            } else {
                untestedCount += 1
            }
        }
        measuredMs.sort()

        if measuredMs.isEmpty {
            let capped = min(count, max(8, filtered.count))
            return (0..<capped).map { idx in
                let wave = max(0.26, 0.90 - Double(idx) * (0.62 / Double(max(1, capped - 1))))
                return BarMetric(heightRatio: CGFloat(wave), isTested: true, isFast: idx < capped / 2)
            }
        }

        var result: [BarMetric] = []
        result.reserveCapacity(count)
        for ms in measuredMs.prefix(count) {
            // Lower latency => taller crisp bar (20ms -> 0.96, 350ms -> 0.28).
            let clamped = Double(max(12, min(450, ms)))
            let score = max(0.24, min(0.96, 1.04 - (clamped / 520.0)))
            result.append(BarMetric(heightRatio: CGFloat(score), isTested: true, isFast: ms <= 120))
        }
        while result.count < min(count, filtered.count) && untestedCount > 0 {
            result.append(BarMetric(heightRatio: 0.20, isTested: false, isFast: false))
            untestedCount -= 1
        }
        return result
    }
}

/// 2-row rounded crystal cell matrix visualizing AI & Streaming availability
/// (inspired by Fanito's `MemoryCellsGraphic`).
struct AetherAvailabilityCellMatrix: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    let report: EgressProbeReport?
    let isConnected: Bool
    var columns: Int = 8
    var height: CGFloat = 22

    var body: some View {
        let isDark = colorScheme == .dark
        let useSpectrum = colorStudy.style.isSpectrumTheme && colorStudy.style != .silverNoir
        let sample = AetherColorStudySpectrum.sample(style: colorStudy.style, position: colorStudy.position, isDark: isDark)
        let readyTone = useSpectrum ? sample.pulsePrimaryRGB.color(opacity: isDark ? 0.92 : 0.88) : AetherVisual.instrumentInkPrimary
        let total = columns * 2
        let states = resolvedCellStates(total: total)
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 12, h > 6, columns > 1 else { return }

            let gap: CGFloat = 3.0
            let cellW = max(4, (w - CGFloat(columns - 1) * gap) / CGFloat(columns))
            let cellH = max(4, (h - gap) * 0.5)

            for idx in 0..<total {
                let row = idx / columns
                let col = idx % columns
                let x = CGFloat(col) * (cellW + gap)
                let y = CGFloat(row) * (cellH + gap)
                let rect = CGRect(x: x, y: y, width: cellW, height: cellH)
                let color: Color = switch states[idx] {
                case .ready: readyTone
                case .limited: AetherVisual.instrumentAmberCell
                case .idle: AetherVisual.instrumentInkDim
                }
                context.fill(
                    Path(roundedRect: rect, cornerRadius: AetherVisual.instrumentCellRadius),
                    with: .color(color)
                )
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private enum CellTone {
        case ready
        case limited
        case idle
    }

    private func resolvedCellStates(total: Int) -> [CellTone] {
        guard isConnected else {
            return Array(repeating: .idle, count: total)
        }
        guard let report else {
            // Subtle half-lit standby cadence before first probe completes.
            return (0..<total).map { $0 < total / 2 ? .ready : .idle }
        }
        let combined = report.aiServices + report.streamingServices
        guard !combined.isEmpty else {
            return Array(repeating: .idle, count: total)
        }
        var tones: [CellTone] = []
        tones.reserveCapacity(total)
        for idx in 0..<total {
            let item = combined[idx % combined.count]
            switch item.status {
            case .available:
                tones.append(.ready)
            case .limited:
                tones.append(.limited)
            case .unavailable, .unknown:
                tones.append(.idle)
            }
        }
        return tones
    }
}

/// Dual-row micro-dot matrix visualizing live Proxied (top row) vs Direct (bottom row) packet share
/// (inspired by Fanito's `Network` dot matrix).
struct AetherTrafficSplitDotMatrix: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool
    var columns: Int = 22
    var height: CGFloat = 16

    var body: some View {
        let isDark = colorScheme == .dark
        let useSpectrum = colorStudy.style.isSpectrumTheme && colorStudy.style != .silverNoir
        let sample = AetherColorStudySpectrum.sample(style: colorStudy.style, position: colorStudy.position, isDark: isDark)
        let primaryTone = useSpectrum ? sample.pulsePrimaryRGB.color(opacity: isDark ? 0.92 : 0.88) : AetherVisual.instrumentInkPrimary
        let secondaryTone = useSpectrum ? sample.pulseSecondaryRGB.color(opacity: isDark ? 0.68 : 0.64) : AetherVisual.instrumentInkMid
        let counts = model.snapshotOutletCounts()
        let total = max(1, counts.proxied + counts.direct + counts.rejected)
        let proxiedDots = isConnected
            ? (counts.proxied + counts.direct == 0 ? Int(Double(columns) * 0.75) : Int(round(Double(counts.proxied) / Double(total) * Double(columns))))
            : 0
        let directDots = isConnected
            ? (counts.proxied + counts.direct == 0 ? Int(Double(columns) * 0.25) : Int(round(Double(counts.direct) / Double(total) * Double(columns))))
            : 0

        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 12, h > 6, columns > 2 else { return }

            let dotD: CGFloat = 3.4
            let stepX = (w - dotD) / CGFloat(columns - 1)
            let topY: CGFloat = 1.5
            let botY: CGFloat = max(topY + dotD + 2, h - dotD - 1.5)

            for col in 0..<columns {
                let x = CGFloat(col) * stepX
                let topRect = CGRect(x: x, y: topY, width: dotD, height: dotD)
                let botRect = CGRect(x: x, y: botY, width: dotD, height: dotD)
                context.fill(
                    Path(ellipseIn: topRect),
                    with: .color(col < proxiedDots ? primaryTone : AetherVisual.instrumentInkDim)
                )
                context.fill(
                    Path(ellipseIn: botRect),
                    with: .color(col < directDots ? secondaryTone : AetherVisual.instrumentInkDim)
                )
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Signature Schwarzschild-inspired optical route lens (`Mac ──◉── Exit`) paying homage to
/// Fanito's `BlackHoleLens` while visualizing tunnel routing clarity.
struct AetherOpticalEgressLens: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    let sourceLabel: String
    let targetLabel: String
    let isConnected: Bool

    var body: some View {
        let isDark = colorScheme == .dark
        let useSpectrum = colorStudy.style.isSpectrumTheme && colorStudy.style != .silverNoir
        let sample = AetherColorStudySpectrum.sample(style: colorStudy.style, position: colorStudy.position, isDark: isDark)
        let primaryTone = useSpectrum ? sample.pulsePrimaryRGB.color(opacity: isDark ? 0.92 : 0.88) : AetherVisual.instrumentInkPrimary
        let secondaryTone = useSpectrum ? sample.pulseSecondaryRGB.color(opacity: isDark ? 0.68 : 0.64) : AetherVisual.instrumentInkMid
        HStack(spacing: AetherVisual.s2) {
            Text(verbatim: sourceLabel)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(AetherVisual.tertiaryText)
                .lineLimit(1)

            Canvas { context, size in
                let w = size.width
                let h = size.height
                let cx = w * 0.5
                let cy = h * 0.5
                guard w > 24, h > 10 else { return }

                let outerRx = min(w * 0.44, 46)
                let outerRy = min(h * 0.24, 6.2)
                let outerRect = CGRect(x: cx - outerRx, y: cy - outerRy, width: outerRx * 2, height: outerRy * 2)
                context.stroke(
                    Path(ellipseIn: outerRect),
                    with: .color(AetherVisual.instrumentInkDim),
                    lineWidth: 0.9
                )

                let midRx = outerRx * 0.65
                let midRy = outerRy * 0.62
                let midRect = CGRect(x: cx - midRx, y: cy - midRy, width: midRx * 2, height: midRy * 2)
                context.stroke(
                    Path(ellipseIn: midRect),
                    with: .color(isConnected ? secondaryTone : AetherVisual.instrumentInkDim),
                    lineWidth: 1.05
                )

                var upperArc = Path()
                upperArc.move(to: CGPoint(x: cx - outerRx * 0.74, y: cy))
                upperArc.addQuadCurve(
                    to: CGPoint(x: cx + outerRx * 0.74, y: cy),
                    control: CGPoint(x: cx, y: cy - h * 0.44)
                )
                context.stroke(
                    upperArc,
                    with: .color(isConnected ? primaryTone : AetherVisual.instrumentInkDim),
                    lineWidth: 1.2
                )

                var lowerArc = Path()
                lowerArc.move(to: CGPoint(x: cx - outerRx * 0.56, y: cy))
                lowerArc.addQuadCurve(
                    to: CGPoint(x: cx + outerRx * 0.56, y: cy),
                    control: CGPoint(x: cx, y: cy + h * 0.36)
                )
                context.stroke(
                    lowerArc,
                    with: .color(secondaryTone),
                    lineWidth: 0.9
                )

                let coreR: CGFloat = 4.6
                let coreRect = CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2)
                context.fill(Path(ellipseIn: coreRect), with: .color(AetherVisual.stageCanvasBackground))
                context.stroke(
                    Path(ellipseIn: coreRect),
                    with: .color(isConnected ? primaryTone : secondaryTone),
                    lineWidth: 1.35
                )
            }
            .frame(maxWidth: .infinity)
            .frame(height: AetherVisual.rowTileSize)

            Text(verbatim: targetLabel)
                .font(.caption2.weight(.medium).monospacedDigit())
                .foregroundStyle(isConnected ? AetherVisual.secondaryText : AetherVisual.tertiaryText)
                .lineLimit(1)
        }
        .accessibilityHidden(true)
    }
}

/// Precision 24-tick monochrome ruler visualizing NE Core + App physical footprint
/// against the memory budget.
struct AetherMemoryTickRuler: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool

    var body: some View {
        let isDark = colorScheme == .dark
        let useSpectrum = colorStudy.style.isSpectrumTheme && colorStudy.style != .silverNoir
        let sample = AetherColorStudySpectrum.sample(style: colorStudy.style, position: colorStudy.position, isDark: isDark)
        let primaryTone = useSpectrum ? sample.pulsePrimaryRGB.color(opacity: isDark ? 0.92 : 0.88) : AetherVisual.instrumentInkPrimary
        let secondaryTone = useSpectrum ? sample.pulseSecondaryRGB.color(opacity: isDark ? 0.68 : 0.64) : AetherVisual.instrumentInkMid
        let coreBytes = isConnected ? model.snapshot.memoryBytes : 0
        let totalBytes = coreBytes + model.appMemoryBytes
        // Normalized against the 117 MB peak UI performance budget.
        let ratio = min(1.0, Double(totalBytes) / (117.0 * 1_048_576.0))
        let tickCount = 24
        let activeTicks = Int(round(ratio * Double(tickCount)))

        VStack(spacing: AetherVisual.s1) {
            Canvas { context, size in
                let w = size.width
                let h = size.height
                guard w > 12, h >= 3 else { return }
                let trackRect = CGRect(x: 0, y: 0, width: w, height: 3.5)
                context.fill(
                    Path(roundedRect: trackRect, cornerRadius: AetherVisual.instrumentTrackRadius),
                    with: .color(AetherVisual.instrumentInkDim)
                )
                let fillW = max(3.5, w * CGFloat(ratio))
                context.fill(
                    Path(roundedRect: CGRect(x: 0, y: 0, width: min(w, fillW), height: 3.5), cornerRadius: AetherVisual.instrumentTrackRadius),
                    with: .color(primaryTone)
                )

                let step = w / CGFloat(tickCount - 1)
                for i in 0..<tickCount {
                    let x = min(w - 1, CGFloat(i) * step)
                    let tickH: CGFloat = (i % 4 == 0) ? 6.5 : 3.8
                    let rect = CGRect(x: x, y: 6.5, width: 1.0, height: tickH)
                    context.fill(
                        Path(rect),
                        with: .color(i <= activeTicks ? secondaryTone : AetherVisual.instrumentInkDim)
                    )
                }
            }
            .frame(height: AetherVisual.s4)
        }
        .accessibilityHidden(true)
    }
}

/// Inline 7-bar monochrome latency quality micro-histogram (`|||||||`) inside every proxy node card.
struct AetherNodeMiniLatencyHistogram: View {
    let groupName: String
    let member: String
    let isHighlighted: Bool
    @ObservedObject var latencyStore: ProxyLatencyStore

    var body: some View {
        let delayMs = latencyStore.proxyLatencies[groupName]?.resultsByMember[member]?.delayMilliseconds
        let ratios = barRatios(delayMilliseconds: delayMs)
        let isMeasured = (delayMs ?? 0) > 0

        Canvas { context, size in
            let w = size.width
            let h = size.height
            let count = ratios.count
            guard w > 8, h > 4, count > 0 else { return }

            let barW: CGFloat = 2.2
            let gap: CGFloat = max(1.4, (w - CGFloat(count) * barW) / CGFloat(max(1, count - 1)))

            for (idx, r) in ratios.enumerated() {
                let bh = max(2.5, h * r)
                let x = CGFloat(idx) * (barW + gap)
                let rect = CGRect(x: x, y: h - bh, width: barW, height: bh)
                let tone: Color = if !isMeasured {
                    AetherVisual.instrumentInkDim
                } else if isHighlighted {
                    AetherVisual.instrumentInkPrimary
                } else {
                    AetherVisual.instrumentInkMid
                }
                context.fill(
                    Path(roundedRect: rect, cornerRadius: AetherVisual.instrumentBarRadius),
                    with: .color(tone)
                )
            }
        }
        .frame(width: AetherVisual.rowTileSize, height: AetherVisual.s3)
        .accessibilityHidden(true)
    }

    private func barRatios(delayMilliseconds: UInt32?) -> [CGFloat] {
        guard let rawMs = delayMilliseconds, rawMs > 0 else {
            return [0.24, 0.24, 0.24, 0.24, 0.24, 0.24, 0.24]
        }
        let ms = Int(rawMs)
        let base = CGFloat(max(0.28, min(0.95, 1.04 - Double(min(ms, 420)) / 480.0)))
        // Deterministic micro-variance seeded from member hash so each node shows a stable pulse signature.
        let seed = abs(member.hashValue)
        return (0..<7).map { i in
            let delta = CGFloat(((seed >> (i * 2)) & 0x3) - 1) * 0.045
            return max(0.22, min(0.98, base + delta))
        }
    }
}

/// Fanito-style monochrome segmented Top Active Apps traffic bar for the 368pt Menu Bar Panel.
struct AetherTopAppsProportionStrip: View {
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool
    var showsTopHairline = false

    private struct AppSlice: Identifiable {
        let id: String
        let name: String
        let bytes: UInt64
        let fraction: CGFloat
    }

    var body: some View {
        let slices = computeTopApps()
        if isConnected, !slices.isEmpty {
            if showsTopHairline {
                AetherInstrumentHairline()
            }
            VStack(alignment: .leading, spacing: AetherVisual.sCompact) {
                HStack(spacing: AetherVisual.s2) {
                    Text(AppLocalization.string("Active App Traffic"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer(minLength: AetherVisual.s2)
                    Text(
                        AppLocalization.format(
                            "%lld active",
                            Int64(model.snapshot.connections.count)
                        )
                    )
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AetherVisual.secondaryText)
                    .aetherLiveValue()
                }

                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    guard w > 12, h >= 3 else { return }
                    context.fill(
                        Path(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: h * 0.5),
                        with: .color(AetherVisual.instrumentInkDim)
                    )
                    var cursorX: CGFloat = 0
                    let tones: [Color] = [
                        AetherVisual.instrumentInkPrimary,
                        AetherVisual.instrumentInkMid,
                        AetherVisual.instrumentInkDim
                    ]
                    for (idx, slice) in slices.enumerated() {
                        let segW = max(6, (w - CGFloat(slices.count) * 1.5) * slice.fraction)
                        let clampedW = min(segW, max(0, w - cursorX))
                        guard clampedW > 1 else { break }
                        let rect = CGRect(x: cursorX, y: 0, width: clampedW, height: h)
                        context.fill(
                            Path(roundedRect: rect, cornerRadius: h * 0.5),
                            with: .color(tones[min(idx, tones.count - 1)])
                        )
                        cursorX += clampedW + 1.5
                    }
                }
                .frame(height: AetherVisual.sCompact)

                HStack(spacing: AetherVisual.s2) {
                    ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                        HStack(spacing: AetherVisual.s1) {
                            RoundedRectangle(cornerRadius: AetherVisual.instrumentMicroRadius, style: .continuous)
                                .fill(idx == 0 ? AetherVisual.instrumentInkPrimary : AetherVisual.instrumentInkMid)
                                .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                            Text(verbatim: slice.name)
                                .font(.caption2)
                                .foregroundStyle(AetherVisual.secondaryText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text(verbatim: Self.compactBytesString(slice.bytes))
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .layoutPriority(1)
                                .aetherLiveValue()
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private static func compactBytesString(_ bytes: UInt64) -> String {
        let mb = Double(bytes) / 1_048_576.0
        if mb >= 1024 {
            return String(format: "%.1f GB", mb / 1024.0)
        }
        if mb >= 10 {
            return String(format: "%.0f MB", mb)
        }
        if mb >= 1 {
            return String(format: "%.1f MB", mb)
        }
        return String(format: "%.0f KB", max(1, Double(bytes) / 1024.0))
    }

    private func computeTopApps() -> [AppSlice] {
        var totalsByApp: [String: UInt64] = [:]
        var totalAll: UInt64 = 0
        for conn in model.snapshot.connections {
            let presentation = SourceAppDirectory.shared.presentation(for: conn)
            let fallbackHost = conn.destination.split(separator: ".").suffix(2).joined(separator: ".")
            let name = presentation.isUnknown
                ? (fallbackHost.isEmpty ? "Network" : fallbackHost)
                : presentation.displayName
            let sum = conn.downloadTotal + conn.uploadTotal
            totalsByApp[name, default: 0] += max(sum, 1024)
            totalAll += max(sum, 1024)
        }
        guard totalAll > 0 else { return [] }
        let sorted = totalsByApp.sorted { $0.value > $1.value }.prefix(3)
        return sorted.map { key, val in
            AppSlice(
                id: key,
                name: key,
                bytes: val,
                fraction: CGFloat(max(0.08, min(0.88, Double(val) / Double(totalAll))))
            )
        }
    }
}

/// Interactive wrapper for drilldown micro-instrument cells (`Idle` -> `Hover` -> `Pressed`)
/// with subtle `↗` indicator that illuminates and lifts on hover.
private struct AetherInteractiveInstrumentCell<Header: View, Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let action: () -> Void
    @ViewBuilder let header: (_ isHovered: Bool) -> Header
    @ViewBuilder let content: () -> Content
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.controlRadius, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                header(isHovered)
                content()
            }
            .padding(.horizontal, AetherVisual.s2)
            .padding(.vertical, AetherVisual.sCompact)
            .background(isHovered ? AetherVisual.interactiveRowHoverFill : Color.clear, in: shape)
            .overlay {
                shape.strokeBorder(isHovered ? AetherVisual.interactiveRowHoverStroke : Color.clear, lineWidth: 0.5)
            }
            .contentShape(shape)
        }
        .buttonStyle(.aetherPressable)
        .onHover { hovering in
            withAnimation(AetherVisual.animation(AetherVisual.pressFeedback, reduceMotion: reduceMotion)) {
                isHovered = hovering
            }
        }
    }
}

/// v4.0 Fanito-style 2×3 borderless micro-instrument grid for `OverviewView`.
struct AetherOverviewInstrumentMatrixView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @ObservedObject var egressStore: EgressProbeStore
    let telemetry: NetworkTelemetryViewModel
    let openProxies: () -> Void
    let openConnections: () -> Void
    var openRules: () -> Void = {}
    var expandEgress: () -> Void = {}

    var body: some View {
        let primaryGroup = tunnel.resolvedPrimaryNodeSelectionGroup()
        let members = primaryGroup.map { group in
            tunnel.proxySelections[group.name]?.members ?? group.members
        } ?? (tunnel.activeProfileSummary?.proxies.map(\.name) ?? [])
        let report = tunnel.latestEgressReportForCurrentNode()
        let exitCode = report?.identity?.countryCode?.uppercased()
            ?? (tunnel.isConnected ? "EXIT" : "—")
        let purityText = report?.identity.map { "\($0.purity.score)/100" } ?? "—"

        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: AetherVisual.s4),
                GridItem(.flexible(), spacing: AetherVisual.s4),
                GridItem(.flexible(), spacing: AetherVisual.s4),
            ],
            alignment: .leading,
            spacing: AetherVisual.s3
        ) {
            // 1. Node Spectrum Pillars -> Open Proxies
            AetherInteractiveInstrumentCell(action: openProxies) { isHovered in
                HStack(spacing: AetherVisual.s1) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.caption2)
                        .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                    Text(AppLocalization.string("Node Spectrum"))
                        .font(.caption.weight(isHovered ? .medium : .regular))
                        .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                        .lineLimit(1)
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .opacity(isHovered ? 0.85 : 0)
                        .offset(x: isHovered ? 1 : 0, y: isHovered ? -1 : 0)
                    Spacer(minLength: AetherVisual.s1)
                    Text(verbatim: "\(members.count)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
            } content: {
                AetherNodeSpectrumPillars(
                    groupName: primaryGroup?.name,
                    members: members,
                    latencyStore: tunnel.latencyStore,
                    pillarCount: 20,
                    height: AetherVisual.rowTileSize
                )
            }

            // 2. AI & Streaming Matrix -> Expand Egress Drawer
            AetherInteractiveInstrumentCell(action: expandEgress) { isHovered in
                HStack(spacing: AetherVisual.s1) {
                    Image(systemName: "square.grid.3x2")
                        .font(.caption2)
                        .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                    Text(AppLocalization.string("AI & Media Matrix"))
                        .font(.caption.weight(isHovered ? .medium : .regular))
                        .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                        .lineLimit(1)
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .opacity(isHovered ? 0.85 : 0)
                        .offset(x: isHovered ? 1 : 0, y: isHovered ? -1 : 0)
                    Spacer(minLength: AetherVisual.s1)
                    Text(verbatim: availableCountText(report: report))
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
            } content: {
                AetherAvailabilityCellMatrix(
                    report: report,
                    isConnected: tunnel.isConnected,
                    columns: 10,
                    height: AetherVisual.iconTileSize
                )
            }

            // 3. Egress Optical Lens (Readout Cell)
            VStack(alignment: .leading, spacing: AetherVisual.s1) {
                HStack(spacing: AetherVisual.s1) {
                    Image(systemName: "circle.circle")
                        .font(.caption2)
                        .foregroundStyle(AetherVisual.secondaryText)
                    Text(AppLocalization.string("Optical Egress"))
                        .font(.caption)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .lineLimit(1)
                    Spacer(minLength: AetherVisual.s1)
                    Text(verbatim: purityText)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
                AetherOpticalEgressLens(
                    sourceLabel: ":\(tunnel.localProxySettings.httpPort)",
                    targetLabel: exitCode,
                    isConnected: tunnel.isConnected
                )
            }
            .padding(.horizontal, AetherVisual.s2)
            .padding(.vertical, AetherVisual.sCompact)

            // 4. Traffic Split Pulse Dots -> Open Connections
            AetherInteractiveInstrumentCell(action: openConnections) { isHovered in
                AetherTrafficSplitHeaderLeaf(
                    model: telemetry,
                    isConnected: tunnel.isConnected,
                    showsDrilldownArrow: true,
                    isHovered: isHovered
                )
            } content: {
                AetherTrafficSplitDotMatrix(
                    model: telemetry,
                    isConnected: tunnel.isConnected,
                    columns: 22,
                    height: AetherVisual.s4
                )
            }

            // 5. Rule Engine Coverage -> Open Rules
            AetherInteractiveInstrumentCell(action: openRules) { isHovered in
                HStack(spacing: AetherVisual.s1) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.caption2)
                        .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                    Text(AppLocalization.string("Routing Rules"))
                        .font(.caption.weight(isHovered ? .medium : .regular))
                        .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                        .lineLimit(1)
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .opacity(isHovered ? 0.85 : 0)
                        .offset(x: isHovered ? 1 : 0, y: isHovered ? -1 : 0)
                    Spacer(minLength: AetherVisual.s1)
                    Text(verbatim: "\(tunnel.activeProfileSummary?.ruleCount ?? 0)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
            } content: {
                AetherInstrumentTargetGauge(
                    progress: tunnel.isConnected ? 0.82 : 0,
                    targetMarker: tunnel.isConnected ? 0.90 : 0,
                    usesSecondaryTone: true
                )
            }

            // 6. Memory & Jetsam Tick Ruler (Readout Cell)
            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                AetherMemoryRulerHeaderLeaf(model: telemetry, isConnected: tunnel.isConnected)
                AetherMemoryTickRuler(model: telemetry, isConnected: tunnel.isConnected)
            }
            .padding(.horizontal, AetherVisual.s2)
            .padding(.vertical, AetherVisual.sCompact)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppLocalization.string("Overview"))
        .accessibilityIdentifier("overview-instrument-matrix")
    }

    private func availableCountText(report: EgressProbeReport?) -> String {
        guard let report else { return tunnel.isConnected ? "—" : "0/8" }
        let all = report.aiServices + report.streamingServices
        let ok = all.filter {
            if case .available = $0.status { return true }
            return false
        }.count
        return "\(ok)/\(all.count)"
    }
}

private struct AetherTrafficSplitHeaderLeaf: View {
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool
    var showsDrilldownArrow = false
    var isHovered = false

    var body: some View {
        let counts = model.snapshotOutletCounts()
        let total = max(1, counts.proxied + counts.direct)
        let pct = isConnected
            ? (counts.proxied + counts.direct == 0 ? 100 : Int(round(Double(counts.proxied) / Double(total) * 100)))
            : 0
        HStack(spacing: AetherVisual.s1) {
            Image(systemName: "arrow.up.arrow.down")
                .font(.caption2)
                .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
            Text(AppLocalization.string("Split Pulse"))
                .font(.caption.weight(isHovered ? .medium : .regular))
                .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                .lineLimit(1)
            if showsDrilldownArrow {
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .opacity(isHovered ? 0.85 : 0)
                    .offset(x: isHovered ? 1 : 0, y: isHovered ? -1 : 0)
            }
            Spacer(minLength: AetherVisual.s1)
            Text(verbatim: "\(pct)%")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .aetherLiveValue()
        }
    }
}

private struct AetherMemoryRulerHeaderLeaf: View {
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool

    var body: some View {
        let coreMB = Double(isConnected ? model.snapshot.memoryBytes : 0) / 1_048_576.0
        let totalMB = coreMB + Double(model.appMemoryBytes) / 1_048_576.0
        HStack(spacing: AetherVisual.s1) {
            Image(systemName: "memorychip")
                .font(.caption2)
                .foregroundStyle(AetherVisual.secondaryText)
            Text(AppLocalization.string("Footprint"))
                .font(.caption)
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
            Spacer(minLength: AetherVisual.s1)
            Text(verbatim: String(format: "%.1f / %.0f MB", coreMB, totalMB))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .aetherLiveValue()
        }
    }
}

/// Compact 2×2 borderless micro-instrument grid for the 368pt Menu Bar Panel.
struct AetherMenuInstrumentMatrixView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    @ObservedObject var egressStore: EgressProbeStore
    let telemetry: NetworkTelemetryViewModel

    var body: some View {
        let primaryGroup = tunnel.resolvedPrimaryNodeSelectionGroup()
        let members = primaryGroup.map { group in
            tunnel.proxySelections[group.name]?.members ?? group.members
        } ?? (tunnel.activeProfileSummary?.proxies.map(\.name) ?? [])
        let report = tunnel.latestEgressReportForCurrentNode()
        let exitCode = report?.identity?.countryCode?.uppercased() ?? "EXIT"
        let purityScore = report?.identity.map { "\($0.purity.score)%" } ?? "—"

        VStack(alignment: .leading, spacing: AetherVisual.s3) {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: AetherVisual.s4),
                    GridItem(.flexible(), spacing: AetherVisual.s4),
                ],
                alignment: .leading,
                spacing: AetherVisual.s3
            ) {
                VStack(alignment: .leading, spacing: AetherVisual.sCompact) {
                    HStack(spacing: AetherVisual.s1) {
                        Text(AppLocalization.string("Node Spectrum"))
                            .font(.caption2)
                            .foregroundStyle(AetherVisual.secondaryText)
                        Spacer(minLength: AetherVisual.s1)
                        Text(verbatim: "\(members.count)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    AetherNodeSpectrumPillars(
                        groupName: primaryGroup?.name,
                        members: members,
                        latencyStore: tunnel.latencyStore,
                        pillarCount: 15,
                        height: AetherVisual.s5
                    )
                }

                VStack(alignment: .leading, spacing: AetherVisual.sCompact) {
                    HStack(spacing: AetherVisual.s1) {
                        Text(AppLocalization.string("AI & Media"))
                            .font(.caption2)
                            .foregroundStyle(AetherVisual.secondaryText)
                        Spacer(minLength: AetherVisual.s1)
                        Text(verbatim: menuAvailableCount(report: report))
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    AetherAvailabilityCellMatrix(
                        report: report,
                        isConnected: tunnel.isConnected,
                        columns: 8,
                        height: AetherVisual.s5
                    )
                }

                VStack(alignment: .leading, spacing: AetherVisual.sCompact) {
                    AetherTrafficSplitHeaderLeaf(model: telemetry, isConnected: tunnel.isConnected)
                    AetherTrafficSplitDotMatrix(
                        model: telemetry,
                        isConnected: tunnel.isConnected,
                        columns: 20,
                        height: AetherVisual.s3 + AetherVisual.sMicro
                    )
                }

                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    HStack(spacing: AetherVisual.s1) {
                        Text(AppLocalization.string("Optical Egress"))
                            .font(.caption2)
                            .foregroundStyle(AetherVisual.secondaryText)
                        Spacer(minLength: AetherVisual.s1)
                        Text(verbatim: purityScore)
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    AetherOpticalEgressLens(
                        sourceLabel: "Mac",
                        targetLabel: exitCode,
                        isConnected: tunnel.isConnected
                    )
                }
            }

            AetherTopAppsProportionStrip(
                model: telemetry,
                isConnected: tunnel.isConnected,
                showsTopHairline: true
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("menu-instrument-matrix")
    }

    private func menuAvailableCount(report: EgressProbeReport?) -> String {
        guard let report else { return "—" }
        let all = report.aiServices + report.streamingServices
        let ok = all.filter {
            if case .available = $0.status { return true }
            return false
        }.count
        return "\(ok)/\(all.count)"
    }
}
