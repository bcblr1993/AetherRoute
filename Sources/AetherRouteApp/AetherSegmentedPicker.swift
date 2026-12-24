import AppKit
import SwiftUI

final class AetherSegmentedControl: NSSegmentedControl {
    private var lastAppliedTotalWidth: CGFloat = -1
    private var lastAppliedFills: Bool?
    private var lastAppliedSegmentCount: Int = -1
    private var lastAppliedNaturalWidths: [CGFloat] = []

    var naturalSegmentWidths: [CGFloat] = []
    var fillsAvailableWidth: Bool = false {
        didSet {
            if oldValue != fillsAvailableWidth {
                invalidateIntrinsicContentSize()
            }
        }
    }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        if fillsAvailableWidth {
            return NSSize(width: NSView.noIntrinsicMetric, height: base.height)
        }
        return base
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if newSize.width > 1 {
            applyEqualOrFittedWidths(totalWidth: floor(newSize.width))
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, bounds.width > 1 {
            applyEqualOrFittedWidths(totalWidth: floor(bounds.width))
        }
    }

    func applyEqualOrFittedWidths(totalWidth: CGFloat) {
        guard segmentCount > 0, totalWidth > 1 else { return }
        if fillsAvailableWidth {
            if lastAppliedFills == true,
               lastAppliedSegmentCount == segmentCount,
               abs(lastAppliedTotalWidth - totalWidth) < 0.5 {
                return
            }
            lastAppliedFills = true
            lastAppliedSegmentCount = segmentCount
            lastAppliedTotalWidth = totalWidth
            lastAppliedNaturalWidths = []
            let baseWidth = max(34, floor(totalWidth / CGFloat(segmentCount)))
            for index in 0..<segmentCount {
                let targetWidth = index == segmentCount - 1
                    ? max(34, totalWidth - baseWidth * CGFloat(segmentCount - 1))
                    : baseWidth
                if abs(width(forSegment: index) - targetWidth) > 0.5 {
                    setWidth(targetWidth, forSegment: index)
                }
            }
            return
        }
        guard naturalSegmentWidths.count == segmentCount else { return }
        if lastAppliedFills == false,
           lastAppliedSegmentCount == segmentCount,
           abs(lastAppliedTotalWidth - totalWidth) < 0.5,
           lastAppliedNaturalWidths == naturalSegmentWidths {
            return
        }
        lastAppliedFills = false
        lastAppliedSegmentCount = segmentCount
        lastAppliedTotalWidth = totalWidth
        lastAppliedNaturalWidths = naturalSegmentWidths
        let applied = AetherSegmentedPicker<Int>.computeFittedWidths(
            naturalWidths: naturalSegmentWidths,
            proposedWidth: totalWidth
        )
        for (index, segmentWidth) in applied.enumerated()
        where index < segmentCount && abs(width(forSegment: index) - segmentWidth) > 0.5 {
            setWidth(segmentWidth, forSegment: index)
        }
    }

    func applyNaturalWidthsIfUnset(_ widths: [CGFloat]) {
        guard !fillsAvailableWidth, widths.count == segmentCount else { return }
        let naturalTotal = floor(widths.reduce(CGFloat.zero, +))
        if lastAppliedFills == false,
           lastAppliedSegmentCount == segmentCount,
           abs(lastAppliedTotalWidth - naturalTotal) < 0.5,
           lastAppliedNaturalWidths == widths {
            return
        }
        lastAppliedFills = false
        lastAppliedSegmentCount = segmentCount
        lastAppliedTotalWidth = naturalTotal
        lastAppliedNaturalWidths = widths
        for (index, segmentWidth) in widths.enumerated()
        where index < segmentCount && abs(width(forSegment: index) - segmentWidth) > 0.5 {
            setWidth(segmentWidth, forSegment: index)
        }
    }
}

/// A native segmented control with equal segments sized up front, which
/// SwiftUI's segmented Picker does not offer. It draws exactly as the system
/// does, Liquid Glass included. `.disabled` and `.controlSize` apply through
/// the environment, as they do for a Picker.
struct AetherSegmentedPicker<Value: Hashable>: NSViewRepresentable {
    struct Option {
        let value: Value
        let title: String
    }

    @Binding var selection: Value
    let options: [Option]
    var accessibilityLabel: String? = nil
    var accessibilityIdentifier: String? = nil
    var fillsWidth = false
    var equalSegmentWidths = true

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection, options: options)
    }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = AetherSegmentedControl(
            labels: options.map(\.title),
            trackingMode: .selectOne,
            target: context.coordinator,
            action: #selector(Coordinator.selectionChanged(_:))
        )
        control.installLiquidGlassCell()
        configure(control, context: context)
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.selection = $selection
        context.coordinator.options = options
        control.installLiquidGlassCell()
        configure(control, context: context)
    }

    /// Pure geometry query from cached segment widths; never mutates `control`
    /// segment widths during SwiftUI min/ideal/max layout probes so a narrow probe
    /// can never leave segments crushed inside a wider final frame.
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView control: NSSegmentedControl,
        context: Context
    ) -> CGSize? {
        let targetControlSize = Self.resolvedControlSize(context.environment.controlSize)
        let intrinsicHeight = Self.cachedControlHeight(for: targetControlSize, fallback: control)
        let isCompactControl = context.environment.controlSize == .mini || context.environment.controlSize == .small
        let height = isCompactControl ? intrinsicHeight : max(intrinsicHeight, AetherVisual.controlHeightCompact)
        guard fillsWidth else {
            let naturalWidths = context.coordinator.naturalSegmentWidths(
                for: options.map(\.title),
                equalSegmentWidths: equalSegmentWidths,
                controlSize: targetControlSize,
                dynamicTypeSize: context.environment.dynamicTypeSize
            )
            let appliedWidths = Self.computeFittedWidths(
                naturalWidths: naturalWidths,
                proposedWidth: proposal.width
            )
            let width = appliedWidths.reduce(CGFloat.zero, +)
            return CGSize(width: width, height: height)
        }
        let minimumFlexibleWidth = CGFloat(max(options.count, 1)) * 34
        guard let width = proposal.width, width >= 0, width.isFinite else {
            return CGSize(width: minimumFlexibleWidth, height: height)
        }
        return CGSize(width: width, height: height)
    }

    private func configure(_ control: NSSegmentedControl, context: Context) {
        if control.segmentCount != options.count {
            control.segmentCount = options.count
        }
        for (index, option) in options.enumerated()
        where control.label(forSegment: index) != option.title {
            control.setLabel(option.title, forSegment: index)
        }
        let targetSegment = options.firstIndex { $0.value == selection } ?? -1
        if control.selectedSegment != targetSegment {
            control.selectedSegment = targetSegment
        }
        let isEnabled = context.environment.isEnabled
        if control.isEnabled != isEnabled {
            control.isEnabled = isEnabled
        }
        let targetControlSize = Self.resolvedControlSize(context.environment.controlSize)
        if control.controlSize != targetControlSize {
            control.controlSize = targetControlSize
        }
        // Never use AppKit's `.fillEqually`: it installs an internal Auto Layout
        // minimum-width constraint equal to `segmentCount * widestLabel`, blowing
        // 5-segment full-width bars out to ~1015 pt in 2x expanded localizations.
        // Instead keep `.fit` and divide concrete widths equally in `AetherSegmentedControl`.
        if control.segmentDistribution != .fit {
            control.segmentDistribution = .fit
        }
        if let aetherControl = control as? AetherSegmentedControl {
            aetherControl.fillsAvailableWidth = fillsWidth
            if fillsWidth {
                aetherControl.naturalSegmentWidths = []
                if aetherControl.bounds.width > 1 {
                    aetherControl.applyEqualOrFittedWidths(totalWidth: floor(aetherControl.bounds.width))
                }
            } else {
                let naturalWidths = context.coordinator.naturalSegmentWidths(
                    for: options.map(\.title),
                    equalSegmentWidths: equalSegmentWidths,
                    controlSize: targetControlSize,
                    dynamicTypeSize: context.environment.dynamicTypeSize
                )
                aetherControl.naturalSegmentWidths = naturalWidths
                if aetherControl.bounds.width > 1 {
                    aetherControl.applyEqualOrFittedWidths(totalWidth: floor(aetherControl.bounds.width))
                } else {
                    aetherControl.applyNaturalWidthsIfUnset(naturalWidths)
                }
            }
        } else if fillsWidth {
            for index in 0..<options.count
            where control.width(forSegment: index) != 0 {
                control.setWidth(0, forSegment: index)
            }
        } else {
            let naturalWidths = context.coordinator.naturalSegmentWidths(
                for: options.map(\.title),
                equalSegmentWidths: equalSegmentWidths,
                controlSize: targetControlSize,
                dynamicTypeSize: context.environment.dynamicTypeSize
            )
            for (index, segmentWidth) in naturalWidths.enumerated()
            where control.width(forSegment: index) != segmentWidth {
                control.setWidth(segmentWidth, forSegment: index)
            }
        }
        let visualSig = SegmentVisualSignature(
            style: context.environment.aetherColorStudy.style,
            posPermille: Int((context.environment.aetherColorStudy.position * 1000).rounded()),
            colorScheme: context.environment.colorScheme,
            contrast: context.environment.colorSchemeContrast,
            reduceTransparency: context.environment.accessibilityReduceTransparency
        )
        if context.coordinator.lastVisualSignature != visualSig {
            context.coordinator.lastVisualSignature = visualSig
            control.needsDisplay = true
        }
        let targetHugging: NSLayoutConstraint.Priority = fillsWidth ? .defaultLow : .defaultHigh
        if control.contentHuggingPriority(for: .horizontal) != targetHugging {
            control.setContentHuggingPriority(targetHugging, for: .horizontal)
        }
        if control.contentCompressionResistancePriority(for: .horizontal) != .defaultLow {
            control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        if let accessibilityIdentifier, control.accessibilityIdentifier() != accessibilityIdentifier {
            control.setAccessibilityIdentifier(accessibilityIdentifier)
        }
        if let accessibilityLabel, control.accessibilityLabel() != accessibilityLabel {
            control.setAccessibilityLabel(accessibilityLabel)
        }
    }

    @MainActor
    private static func cachedControlHeight(for controlSize: NSControl.ControlSize, fallback control: NSSegmentedControl) -> CGFloat {
        if let h = SegmentTitleWidthCache.heights[controlSize.rawValue] {
            return h
        }
        let probe = NSSegmentedControl(labels: ["M"], trackingMode: .selectOne, target: nil, action: nil)
        probe.installLiquidGlassCell()
        probe.controlSize = controlSize
        let h = probe.intrinsicContentSize.height > 0 ? probe.intrinsicContentSize.height : control.intrinsicContentSize.height
        SegmentTitleWidthCache.heights[controlSize.rawValue] = h
        return h
    }

    private static func resolvedControlSize(_ controlSize: ControlSize) -> NSControl.ControlSize {
        switch controlSize {
        case .mini: .mini
        case .small: .small
        case .large, .extraLarge: .large
        default: .regular
        }
    }

    static func computeFittedWidths(
        naturalWidths: [CGFloat],
        proposedWidth: CGFloat?
    ) -> [CGFloat] {
        guard !naturalWidths.isEmpty else { return [] }
        let naturalTotal = naturalWidths.reduce(CGFloat.zero, +)
        guard let proposedWidth,
              proposedWidth.isFinite,
              proposedWidth > 0,
              naturalTotal > proposedWidth,
              naturalTotal > 0 else {
            return naturalWidths
        }
        let minimumPerSegment: CGFloat = 34
        let targetTotal = max(CGFloat(naturalWidths.count) * minimumPerSegment, floor(proposedWidth))
        guard targetTotal < naturalTotal else {
            return naturalWidths
        }
        let scale = targetTotal / naturalTotal
        var scaled: [CGFloat] = []
        scaled.reserveCapacity(naturalWidths.count)
        var used: CGFloat = 0
        for index in 0..<naturalWidths.count {
            if index == naturalWidths.count - 1 {
                scaled.append(max(minimumPerSegment, targetTotal - used))
            } else {
                let w = max(minimumPerSegment, floor(naturalWidths[index] * scale))
                scaled.append(w)
                used += w
            }
        }
        return scaled
    }

    /// Total width needed across segments for a given title set and size.
    @MainActor
    static func measureTotalWidth(
        for titles: [String],
        equalSegmentWidths: Bool = true,
        controlSize: NSControl.ControlSize = .regular,
        dynamicTypeSize: DynamicTypeSize = .large
    ) -> CGFloat {
        guard !titles.isEmpty else { return 0 }
        let widest = titles.map(segmentTitleWithWidestDigits)
        if equalSegmentWidths {
            return measureSegmentWidth(
                for: widest,
                controlSize: controlSize,
                dynamicTypeSize: dynamicTypeSize
            ) * CGFloat(titles.count)
        }
        return widest.reduce(CGFloat.zero) { total, label in
            total + measureSegmentWidth(
                for: [label],
                controlSize: controlSize,
                dynamicTypeSize: dynamicTypeSize
            )
        }
    }

    /// The width AppKit itself gives the widest label, measured on a
    /// one-segment control of the same size with `AetherLiquidGlassSegmentedCell`.
    @MainActor
    static func measureSegmentWidth(
        for titles: [String],
        controlSize: NSControl.ControlSize,
        dynamicTypeSize: DynamicTypeSize = .large
    ) -> CGFloat {
        let controlFont = NSFont.systemFont(ofSize: NSFont.systemFontSize(for: controlSize))
        let fontKey = "\(controlFont.fontName):\(controlFont.pointSize):\(dynamicTypeSize)"
        // One probe per title: relabelling a probe does not refresh its
        // intrinsic width, which then stayed at the first label's size.
        return titles.map { title in
            let key = "\(controlSize.rawValue)|\(fontKey)|\(title)"
            if let width = SegmentTitleWidthCache.widths[key] { return width }
            let probe = NSSegmentedControl(
                labels: [title],
                trackingMode: .selectOne,
                target: nil,
                action: nil
            )
            probe.installLiquidGlassCell()
            probe.controlSize = controlSize
            probe.segmentDistribution = .fit
            probe.selectedSegment = 0
            let width = probe.intrinsicContentSize.width
            SegmentTitleWidthCache.widths[key] = width
            return width
        }.max().map(ceil) ?? 0
    }

    final class Coordinator: NSObject {
        var selection: Binding<Value>
        var options: [Option]
        fileprivate var lastVisualSignature: SegmentVisualSignature? = nil
        /// Labels such as "All 12" refresh with live counts; measure only
        /// when the text (digits aside), equal/proportional mode, font/type size, or control size changes.
        private var measuredKey: ([String], Bool, NSControl.ControlSize, DynamicTypeSize)?
        private var measuredWidths: [CGFloat] = []

        @MainActor
        func naturalSegmentWidths(
            for titles: [String],
            equalSegmentWidths: Bool,
            controlSize: NSControl.ControlSize,
            dynamicTypeSize: DynamicTypeSize = .large
        ) -> [CGFloat] {
            guard !titles.isEmpty else { return [] }
            // Live counts ("All 1,204") change every sample. Measuring with
            // each digit as "8", the widest, keeps the width for as long as
            // the number of digits holds, so the control neither re-measures
            // nor jitters on every tick.
            let widest = titles.map(segmentTitleWithWidestDigits)
            if let measuredKey,
               measuredKey.0 == widest,
               measuredKey.1 == equalSegmentWidths,
               measuredKey.2 == controlSize,
               measuredKey.3 == dynamicTypeSize {
                return measuredWidths
            }
            if equalSegmentWidths {
                let width = AetherSegmentedPicker.measureSegmentWidth(
                    for: widest,
                    controlSize: controlSize,
                    dynamicTypeSize: dynamicTypeSize
                )
                measuredWidths = Array(repeating: width, count: widest.count)
            } else {
                measuredWidths = widest.map { label in
                    AetherSegmentedPicker.measureSegmentWidth(
                        for: [label],
                        controlSize: controlSize,
                        dynamicTypeSize: dynamicTypeSize
                    )
                }
            }
            measuredKey = (widest, equalSegmentWidths, controlSize, dynamicTypeSize)
            return measuredWidths
        }

        init(selection: Binding<Value>, options: [Option]) {
            self.selection = selection
            self.options = options
        }

        @MainActor @objc func selectionChanged(_ sender: NSSegmentedControl) {
            guard options.indices.contains(sender.selectedSegment) else { return }
            selection.wrappedValue = options[sender.selectedSegment].value
        }
    }
}

/// The title with every digit replaced by "8", the widest digit. Outside the
/// generic picker so no closure captures its `Value` type, which Xcode 26's
/// concurrency checking rejects in a main-actor method.
private func segmentTitleWithWidestDigits(_ title: String) -> String {
    String(title.map { $0.isNumber ? "8" : $0 })
}

/// Segment widths already measured, by control size and title. A picker is
/// rebuilt on every visit to its page, so a per-instance cache measured the
/// same labels again on each page switch (1.5.1). The set of titles is small
/// and fixed by the interface language. Outside the generic picker because a
/// generic type cannot hold static storage.
fileprivate struct SegmentVisualSignature: Equatable {
    let style: AppAtmosphereStyle
    let posPermille: Int
    let colorScheme: ColorScheme
    let contrast: ColorSchemeContrast
    let reduceTransparency: Bool
}

@MainActor
private enum SegmentTitleWidthCache {
    static var widths: [String: CGFloat] = [:]
    static var heights: [UInt: CGFloat] = [:]
}

struct PageSegmentPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [AetherSegmentedPicker<Value>.Option]
    var accessibilityLabel: String? = nil
    var accessibilityIdentifier: String? = nil
    var fillsWidth = false
    var equalSegmentWidths = true
    @Environment(\.deferPageControls) private var deferred
    @Environment(\.controlSize) private var size

    var body: some View {
        if !deferred {
            AetherSegmentedPicker(
                selection: $selection, options: options,
                accessibilityLabel: accessibilityLabel,
                accessibilityIdentifier: accessibilityIdentifier,
                fillsWidth: fillsWidth, equalSegmentWidths: equalSegmentWidths
            )
        } else {
            HStack(spacing: AetherVisual.sMicro) {
                ForEach(options, id: \.value) { option in
                    let selected = selection == option.value
                    Button { selection = option.value } label: {
                        Text(option.title)
                            .lineLimit(1)
                            .font(size == .small ? .caption : .callout)
                            .fontWeight(selected ? .semibold : .regular)
                            .padding(.horizontal, AetherVisual.s2)
                            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: size == .small ? 18 : 22)
                            .background {
                                if selected {
                                    Capsule().fill(.background)
                                        .strokeBorder(AetherVisual.subtleHairlineStroke, lineWidth: 0.5)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(AetherVisual.sMicro)
            .background(.quaternary, in: Capsule())
            .accessibilityElement(children: .contain)
            .accessibilityLabel(accessibilityLabel ?? "")
            .aetherAccessibilityIdentifier(accessibilityIdentifier)
        }
    }
}
