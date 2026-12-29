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

/// Minimal Apple-native directional indicator (`↓` / `↑`) flanking the Hero RX / TX readouts.
/// Replaces decorative concentric dashed rings with a single quiet hairline well and crisp arrow.
struct AetherInstrumentRotorBadge: View {
    enum Direction {
        case down
        case up
    }

    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    let direction: Direction
    var size: CGFloat = AetherVisual.cardTileSize
    var isActive: Bool = true

    var body: some View {
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        let accent = direction == .down ? palette.download : palette.upload
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let r = min(w, h) * 0.5
            let center = CGPoint(x: w * 0.5, y: h * 0.5)
            guard r > 4 else { return }

            let wellRect = CGRect(
                x: center.x - r + 1.5,
                y: center.y - r + 1.5,
                width: (r - 1.5) * 2,
                height: (r - 1.5) * 2
            )
            let wellPath = Path(ellipseIn: wellRect)
            context.fill(
                wellPath,
                with: .color(isActive ? accent.opacity(direction == .down ? 0.10 : 0.08) : AetherVisual.instrumentInkDim)
            )
            context.stroke(
                wellPath,
                with: .color(AetherVisual.subtleHairlineStroke),
                lineWidth: 0.75
            )

            let arm = r * 0.30
            let tip = r * 0.18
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
                with: .color(isActive ? accent : AetherVisual.instrumentInkMid),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One column per eligible node, in profile order.
struct AetherNodeSpectrumPillars: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    let groupName: String?
    let members: [String]
    @ObservedObject var latencyStore: ProxyLatencyStore
    var pillarCount: Int = 20
    var height: CGFloat = 24

    var body: some View {
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        let primaryTone = palette.healthy
        let secondaryTone = palette.caution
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
                let fill: Color = switch item.status {
                case .unknown: AetherVisual.instrumentInkDim
                case .failed: .red
                case .measured(let ms): ms <= 120 ? primaryTone : secondaryTone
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
        let status: InstrumentMetrics.Latency
    }

    static func eligible(_ members: [String]) -> [String] {
        members.filter {
            let upper = $0.uppercased()
            return upper != "DIRECT" && upper != "REJECT" && upper != "REJECT-DROP"
                && !InitialProxySelectionPolicy.isSubscriptionMetadata($0)
        }
    }

    private func resolvedBarRatios() -> [BarMetric] {
        let count = max(0, pillarCount)
        let map = groupName.flatMap { latencyStore.proxyLatencies[$0]?.resultsByMember } ?? [:]
        return members.prefix(count).map { name in
            let item = map[name]
            let status = InstrumentMetrics.latency(tested: item != nil, delay: item?.delayMilliseconds)
            guard case let .measured(ms) = status else {
                return BarMetric(heightRatio: 0.18, status: status)
            }
            let height = max(0.24, min(0.96, 1.04 - Double(ms) / 520))
            return BarMetric(heightRatio: height, status: status)
        }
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
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        let readyTone = palette.healthy
        let states = resolvedCellStates()
        let columns = max(self.columns, (states.count + 1) / 2)
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 12, h > 6, columns > 1 else { return }

            let gap: CGFloat = 3.0
            let cellW = max(4, (w - CGFloat(columns - 1) * gap) / CGFloat(columns))
            let cellH = max(4, (h - gap) * 0.5)

            for idx in states.indices {
                let row = idx / columns
                let col = idx % columns
                let x = CGFloat(col) * (cellW + gap)
                let y = CGFloat(row) * (cellH + gap)
                let rect = CGRect(x: x, y: y, width: cellW, height: cellH)
                let color: Color = switch states[idx] {
                case .ready: readyTone
                case .limited: palette.caution
                case .unavailable: .red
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
        case unavailable
    }

    private func resolvedCellStates() -> [CellTone] {
        guard isConnected, let report else {
            return Array(repeating: .idle, count: columns * 2)
        }
        return (report.aiServices + report.streamingServices).map { item in
            switch item.status {
            case .available: .ready
            case .limited: .limited
            case .unavailable: .unavailable
            case .unknown: .idle
            }
        }
    }
}

/// Proxied and direct shares of sampled connections, including rejections in the denominator.
/// (inspired by Fanito's `Network` dot matrix).
struct AetherTrafficSplitDotMatrix: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool
    var columns: Int = 22
    var height: CGFloat = 16

    var body: some View {
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        let primaryTone = palette.primary
        let secondaryTone = palette.secondary
        let counts = model.snapshotOutletCounts()
        let split = InstrumentMetrics.Split(proxied: counts.proxied, direct: counts.direct, rejected: counts.rejected)
        let (proxiedDots, directDots) = isConnected ? split.dots(columns: columns) : (0, 0)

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
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        let primaryTone = palette.primary
        let secondaryTone = palette.secondary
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
                context.fill(
                    Path(ellipseIn: coreRect),
                    with: .color(isConnected ? primaryTone.opacity(0.18) : AetherVisual.stageCanvasBackground)
                )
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

/// Relative share of the two processes, independent of QA performance budgets.
struct AetherMemoryTickRuler: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool

    var body: some View {
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        let coreBytes = isConnected ? model.snapshot.memoryBytes : 0
        let totalBytes = coreBytes + model.appMemoryBytes
        let ratio = totalBytes == 0 ? 0 : Double(coreBytes) / Double(totalBytes)
        let primaryTone = palette.memoryCore
        let secondaryTone = palette.memoryApp


        VStack(spacing: AetherVisual.s1) {
            Canvas { context, size in
                let w = size.width
                let h = size.height
                guard w > 12, h >= 3 else { return }
                let trackRect = CGRect(x: 0, y: 0, width: w, height: 3.5)
                context.fill(
                    Path(roundedRect: trackRect, cornerRadius: AetherVisual.instrumentTrackRadius),
                    with: .color(totalBytes == 0 ? AetherVisual.instrumentInkDim : secondaryTone)
                )
                if ratio > 0 {
                    context.fill(
                        Path(roundedRect: CGRect(x: 0, y: 0, width: w * ratio, height: 3.5), cornerRadius: AetherVisual.instrumentTrackRadius),
                        with: .color(primaryTone)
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
        return Array(repeating: base, count: 7)
    }
}

/// Theme-adaptive segmented Top Active Apps traffic bar for the 368pt Menu Bar Panel.
struct AetherTopAppsProportionStrip: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool
    var showsTopHairline = false



    var body: some View {
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        let sliceTones: [Color] = [palette.primary, palette.secondary, palette.tertiary, .secondary]
        let traffic = computeTopApps()
        let slices = traffic.slices
        if isConnected, !slices.isEmpty {
            if showsTopHairline {
                AetherInstrumentHairline()
            }
            VStack(alignment: .leading, spacing: AetherVisual.s1) {
                HStack(spacing: AetherVisual.s2) {
                    Text(AppLocalization.string("Active App Traffic"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer(minLength: AetherVisual.s2)
                    Text(
                        AppLocalization.format(
                            "%1$lld apps · %2$lld connections",
                            Int64(traffic.appCount), Int64(model.snapshot.connections.count)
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
                    for (idx, slice) in slices.enumerated() {
                        let clampedW = min(w * slice.fraction, max(0, w - cursorX))
                        guard clampedW > 0 else { continue }
                        let rect = CGRect(x: cursorX, y: 0, width: clampedW, height: h)
                        context.fill(
                            Path(rect),
                            with: .color(sliceTones[idx])
                        )
                        cursorX += clampedW
                    }
                }
                .frame(height: AetherVisual.sCompact)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AetherVisual.s1) {
                    ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                        HStack(spacing: AetherVisual.s1) {
                            RoundedRectangle(cornerRadius: AetherVisual.instrumentMicroRadius, style: .continuous)
                                .fill(sliceTones[min(idx, sliceTones.count - 1)])
                                .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                            Text(verbatim: slice.name ?? AppLocalization.string("Other"))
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
        if bytes < 1024 { return "\(bytes) B" }
        return String(format: "%.1f KB", Double(bytes) / 1024.0)
    }

    private func computeTopApps() -> InstrumentMetrics.Traffic {
        var result = InstrumentMetrics.Traffic()
        guard isConnected else { return result }
        for conn in model.snapshot.connections where conn.downloadTotal > 0 || conn.uploadTotal > 0 {
            let app = SourceAppDirectory.shared.presentation(for: conn)
            result.add(app.displayName, key: app.groupingKey, download: conn.downloadTotal, upload: conn.uploadTotal)
        }
        return result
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
        let shape = RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                header(isHovered)
                content()
            }
            .padding(AetherVisual.s3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(isHovered ? AetherVisual.interactiveRowHoverFill : AetherVisual.insetTrayFill, in: shape)
            .overlay {
                shape.strokeBorder(
                    isHovered ? AetherVisual.interactiveRowHoverStroke : AetherVisual.subtleHairlineStroke,
                    lineWidth: 0.5
                )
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

/// Minimalist 4-card Overview Network Details matrix (Node Latency, Proxied Share,
/// Routing Rules, Core / App Memory) — adapts cleanly from 1×4 on standard/wide
/// windows to 2×2 at 780pt without duplicating the Egress & AI card below.
struct AetherOverviewInstrumentMatrixView: View {
    @EnvironmentObject private var tunnel: TunnelManager
    let egressStore: EgressProbeStore
    let telemetry: NetworkTelemetryViewModel
    let openProxies: () -> Void
    let openConnections: () -> Void
    var openRules: () -> Void = {}
    var expandEgress: () -> Void = {}

    var body: some View {
        let primaryGroup = tunnel.resolvedPrimaryNodeSelectionGroup()
        let members = AetherNodeSpectrumPillars.eligible(primaryGroup.map { group in
            tunnel.proxySelections[group.name]?.members ?? group.members
        } ?? (tunnel.activeProfileSummary?.proxies.map(\.name) ?? []))
        let readoutShape = RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)

        LazyVGrid(
            columns: [
                GridItem(.adaptive(minimum: 176), spacing: AetherVisual.s3),
            ],
            alignment: .leading,
            spacing: AetherVisual.s3
        ) {
            // 1. Node Latency -> Open Proxies
            AetherInteractiveInstrumentCell(action: openProxies) { isHovered in
                HStack(spacing: AetherVisual.s1) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.caption2)
                        .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                    Text(AppLocalization.string("Node Latency"))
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
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    AetherNodeSpectrumPillars(
                        groupName: primaryGroup?.name,
                        members: members,
                        latencyStore: tunnel.latencyStore,
                        pillarCount: 16,
                        height: AetherVisual.rowTileSize
                    )
                    AetherNodeLatencySummaryLeaf(
                        groupName: primaryGroup?.name,
                        members: members,
                        latencyStore: tunnel.latencyStore
                    )
                }
            }

            // 2. Proxied Share -> Open Connections
            AetherInteractiveInstrumentCell(action: openConnections) { isHovered in
                AetherTrafficSplitHeaderLeaf(
                    model: telemetry,
                    isConnected: tunnel.isConnected,
                    showsDrilldownArrow: true,
                    isHovered: isHovered
                )
            } content: {
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    AetherTrafficSplitBarLeaf(
                        model: telemetry,
                        isConnected: tunnel.isConnected
                    )
                    .frame(height: AetherVisual.rowTileSize, alignment: .center)
                    AetherTrafficSplitFooterLeaf(
                        model: telemetry,
                        isConnected: tunnel.isConnected
                    )
                }
            }

            // 3. Routing Rules -> Open Rules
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
                VStack(alignment: .leading, spacing: AetherVisual.s2) {
                    Group {
                        if let summary = tunnel.activeProfileSummary {
                            RuleDistributionBar(
                                directCount: summary.directRuleCount,
                                proxyCount: summary.proxyRuleCount,
                                rejectCount: summary.rejectRuleCount,
                                totalCount: summary.ruleCount,
                                routingMode: tunnel.effectiveRoutingMode
                            )
                        } else {
                            Capsule(style: .continuous)
                                .fill(AetherVisual.instrumentInkDim)
                                .frame(height: AetherVisual.s1)
                        }
                    }
                    .frame(height: AetherVisual.rowTileSize, alignment: .center)

                    HStack(spacing: AetherVisual.s1) {
                        if let summary = tunnel.activeProfileSummary {
                            Text(verbatim: "\(AppLocalization.string("Proxy")) \(summary.proxyRuleCount) · \(AppLocalization.string("Direct")) \(summary.directRuleCount)")
                                .lineLimit(1)
                            Spacer(minLength: AetherVisual.s1)
                            if summary.rejectRuleCount > 0 {
                                Text(verbatim: "\(AppLocalization.string("Reject")) \(summary.rejectRuleCount)")
                                    .lineLimit(1)
                            }
                        } else {
                            Text(AppLocalization.string("No profile loaded"))
                                .lineLimit(1)
                        }
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AetherVisual.tertiaryText)
                }
            }

            // 4. Core / App Memory (Readout Tray)
            VStack(alignment: .leading, spacing: AetherVisual.s2) {
                AetherMemoryRulerHeaderLeaf(model: telemetry, isConnected: tunnel.isConnected)
                AetherMemoryTickRuler(model: telemetry, isConnected: tunnel.isConnected)
                    .frame(height: AetherVisual.rowTileSize, alignment: .center)
                AetherMemoryFooterLeaf(model: telemetry, isConnected: tunnel.isConnected)
            }
            .padding(AetherVisual.s3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AetherVisual.insetTrayFill, in: readoutShape)
            .overlay {
                readoutShape.strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.5)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppLocalization.string("Overview"))
        .accessibilityIdentifier("overview-instrument-matrix")
    }
}

private struct AetherNodeLatencySummaryLeaf: View {
    let groupName: String?
    let members: [String]
    @ObservedObject var latencyStore: ProxyLatencyStore

    var body: some View {
        let map = groupName.flatMap { latencyStore.proxyLatencies[$0]?.resultsByMember } ?? [:]
        var fast = 0
        var moderate = 0
        var bestMs: UInt32?
        for name in members {
            guard let item = map[name], let ms = item.delayMilliseconds, ms > 0 else { continue }
            if ms <= 120 {
                fast += 1
            } else {
                moderate += 1
            }
            if let currentBest = bestMs {
                bestMs = min(currentBest, ms)
            } else {
                bestMs = ms
            }
        }
        return HStack(spacing: AetherVisual.s1) {
            if fast > 0 || moderate > 0 {
                if fast > 0 && moderate > 0 {
                    Text(verbatim: "\(fast) \(AppLocalization.string("fast")) · \(moderate) \(AppLocalization.string("ok"))")
                        .lineLimit(1)
                } else if fast > 0 {
                    Text(verbatim: "\(fast) \(AppLocalization.string("fast"))")
                        .lineLimit(1)
                } else {
                    Text(verbatim: "\(moderate) \(AppLocalization.string("measured"))")
                        .lineLimit(1)
                }
                Spacer(minLength: AetherVisual.s1)
                if let bestMs {
                    Text(verbatim: "\(AppLocalization.string("Best")) \(bestMs) ms")
                        .lineLimit(1)
                }
            } else {
                Text(AppLocalization.string("Click to test nodes"))
                    .lineLimit(1)
            }
        }
        .font(.caption2.monospacedDigit())
        .foregroundStyle(AetherVisual.tertiaryText)
    }
}

private struct AetherTrafficSplitFooterLeaf: View {
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool

    var body: some View {
        let counts = model.snapshotOutletCounts()
        let routed = counts.proxied + counts.direct
        let proxyPct = (isConnected && routed > 0) ? Int((Double(counts.proxied) / Double(routed) * 100).rounded()) : nil
        return HStack(spacing: AetherVisual.s1) {
            if let proxyPct {
                Text(verbatim: "\(AppLocalization.string("Proxied")) \(proxyPct)%")
                    .lineLimit(1)
                Spacer(minLength: AetherVisual.s1)
                Text(verbatim: "\(AppLocalization.string("Direct")) \(100 - proxyPct)%")
                    .lineLimit(1)
            } else {
                Text(isConnected
                     ? AppLocalization.string("No active traffic")
                     : AppLocalization.string("Not connected"))
                    .lineLimit(1)
            }
        }
        .font(.caption2.monospacedDigit())
        .foregroundStyle(AetherVisual.tertiaryText)
        .aetherLiveValue()
    }
}

private struct AetherTrafficSplitBarLeaf: View {
    @Environment(\.aetherColorStudy) private var colorStudy
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool

    var body: some View {
        let palette = AetherInstrumentPalette.resolve(colorStudy: colorStudy, colorScheme: colorScheme)
        let counts = model.snapshotOutletCounts()
        let routed = counts.proxied + counts.direct
        let proxyFraction: CGFloat = (isConnected && routed > 0)
            ? CGFloat(counts.proxied) / CGFloat(routed)
            : 0
        let directFraction: CGFloat = (isConnected && routed > 0)
            ? CGFloat(counts.direct) / CGFloat(routed)
            : 0

        GeometryReader { proxy in
            let w = max(0, proxy.size.width)
            let h = AetherVisual.s1
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(AetherVisual.instrumentInkDim)
                    .frame(height: h)
                if isConnected && routed > 0 {
                    HStack(spacing: 0) {
                        if proxyFraction > 0 {
                            Rectangle()
                                .fill(palette.primary)
                                .frame(width: w * proxyFraction, height: h)
                        }
                        if directFraction > 0 {
                            Rectangle()
                                .fill(palette.secondary)
                                .frame(width: w * directFraction, height: h)
                        }
                    }
                    .clipShape(Capsule(style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .frame(height: AetherVisual.s1)
        .accessibilityHidden(true)
    }
}

private struct AetherMemoryFooterLeaf: View {
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool

    var body: some View {
        let coreMB = Double(isConnected ? model.snapshot.memoryBytes : 0) / 1_048_576.0
        let appMB = Double(model.appMemoryBytes) / 1_048_576.0
        return HStack(spacing: AetherVisual.s1) {
            Text(verbatim: "\(AppLocalization.string("Core")) \(String(format: "%.1f MB", coreMB))")
                .lineLimit(1)
            Spacer(minLength: AetherVisual.s1)
            Text(verbatim: "\(AppLocalization.string("App")) \(String(format: "%.1f MB", appMB))")
                .lineLimit(1)
        }
        .font(.caption2.monospacedDigit())
        .foregroundStyle(AetherVisual.tertiaryText)
        .aetherLiveValue()
    }
}

private struct AetherTrafficSplitHeaderLeaf: View {
    @ObservedObject var model: NetworkTelemetryViewModel
    let isConnected: Bool
    var showsDrilldownArrow = false
    var isHovered = false

    var body: some View {
        let counts = model.snapshotOutletCounts()
        let split = InstrumentMetrics.Split(proxied: counts.proxied, direct: counts.direct, rejected: counts.rejected)
        let pct = isConnected ? split.proxyPercent : nil
        HStack(spacing: AetherVisual.s1) {
            Image(systemName: "arrow.up.arrow.down")
                .font(.caption2)
                .foregroundStyle(isHovered ? AnyShapeStyle(Color.primary) : AnyShapeStyle(AetherVisual.secondaryText))
            Text(AppLocalization.string("Proxied share"))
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
            Text(verbatim: pct.map { "\($0)%" } ?? (isConnected && counts.rejected > 0 ? AppLocalization.string("All rejected") : "—"))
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
        let appMB = Double(model.appMemoryBytes) / 1_048_576.0
        let totalMB = coreMB + appMB
        HStack(spacing: AetherVisual.s1) {
            Image(systemName: "memorychip")
                .font(.caption2)
                .foregroundStyle(AetherVisual.secondaryText)
            Text(AppLocalization.string("Memory"))
                .font(.caption)
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
            Spacer(minLength: AetherVisual.s1)
            Text(verbatim: String(format: "%.1f MB", totalMB))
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
        let members = AetherNodeSpectrumPillars.eligible(primaryGroup.map { group in
            tunnel.proxySelections[group.name]?.members ?? group.members
        } ?? (tunnel.activeProfileSummary?.proxies.map(\.name) ?? []))
        let report = tunnel.isConnected && !egressStore.isProbing ? tunnel.latestEgressReportForCurrentNode() : nil
        let exitCode = report?.identity?.countryCode?.uppercased() ?? "—"
        let purityScore = report?.identity.map { "\($0.purity.score)%" } ?? "—"

        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: AetherVisual.s4),
                    GridItem(.flexible(), spacing: AetherVisual.s4),
                ],
                alignment: .leading,
                spacing: AetherVisual.s2
            ) {
                VStack(alignment: .leading, spacing: AetherVisual.s1) {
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
                        height: AetherVisual.s4
                    )
                }

                VStack(alignment: .leading, spacing: AetherVisual.s1) {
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
                        height: AetherVisual.s4
                    )
                }

                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    AetherTrafficSplitHeaderLeaf(model: telemetry, isConnected: tunnel.isConnected)
                    AetherTrafficSplitDotMatrix(
                        model: telemetry,
                        isConnected: tunnel.isConnected,
                        columns: 20,
                        height: AetherVisual.s3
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
                    if tunnel.isConnected && report == nil {
                        Text(egressStore.isProbing ? AppLocalization.string("Checking…") : AppLocalization.string("Not checked yet"))
                            .font(.caption2)
                            .foregroundStyle(AetherVisual.tertiaryText)
                            .frame(height: AetherVisual.rowTileSize)
                    } else {
                        AetherOpticalEgressLens(
                            sourceLabel: "Mac",
                            targetLabel: exitCode,
                            isConnected: tunnel.isConnected
                        )
                    }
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
        if egressStore.isProbing { return AppLocalization.string("Checking…") }
        guard let report else { return "—" }
        let all = report.aiServices + report.streamingServices
        guard tunnel.isConnected, !all.isEmpty else { return "—" }
        let ok = all.filter {
            if case .available = $0.status { return true }
            return false
        }.count
        return "\(ok)/\(all.count)"
    }
}
