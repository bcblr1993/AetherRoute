import AppKit
import SwiftUI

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
        let control = NSSegmentedControl(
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

    /// The control's size from the segment widths set in `configure`; a
    /// full-width control takes whatever width it is offered.
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView control: NSSegmentedControl,
        context: Context
    ) -> CGSize? {
        let intrinsicHeight = control.intrinsicContentSize.height
        let isCompactControl = context.environment.controlSize == .mini || context.environment.controlSize == .small
        let height = isCompactControl ? intrinsicHeight : max(intrinsicHeight, AetherVisual.controlHeightCompact)
        guard fillsWidth else {
            let targetControlSize = Self.resolvedControlSize(context.environment.controlSize)
            let naturalWidths = context.coordinator.naturalSegmentWidths(
                for: options.map(\.title),
                equalSegmentWidths: equalSegmentWidths,
                controlSize: targetControlSize,
                dynamicTypeSize: context.environment.dynamicTypeSize
            )
            let appliedWidths = Self.fittedSegmentWidths(
                naturalWidths: naturalWidths,
                proposedWidth: proposal.width
            )
            for (index, segmentWidth) in appliedWidths.enumerated()
            where index < control.segmentCount && control.width(forSegment: index) != segmentWidth {
                control.setWidth(segmentWidth, forSegment: index)
            }
            let width = appliedWidths.reduce(CGFloat.zero, +)
            return CGSize(width: width, height: height)
        }
        let natural = control.intrinsicContentSize.width
        guard let width = proposal.width, width.isFinite else {
            return CGSize(width: natural, height: height)
        }
        return CGSize(width: max(width, natural), height: height)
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
        // Equal segments, sized up front (or proportional per-label widths when
        // `equalSegmentWidths == false`). `.fillEqually` widens the segments
        // only after the first layout pass, so the width SwiftUI measured
        // first was wrong and a narrow DNS page overflowed its window.
        // A full-width control is sized by its container, so AppKit can
        // share that width out equally without the first-pass problem.
        let targetDistribution: NSSegmentedControl.Distribution = fillsWidth ? .fillEqually : .fit
        if control.segmentDistribution != targetDistribution {
            control.segmentDistribution = targetDistribution
        }
        if fillsWidth {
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

    private static func resolvedControlSize(_ controlSize: ControlSize) -> NSControl.ControlSize {
        switch controlSize {
        case .mini: .mini
        case .small: .small
        case .large, .extraLarge: .large
        default: .regular
        }
    }

    private static func fittedSegmentWidths(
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
@MainActor
private enum SegmentTitleWidthCache {
    static var widths: [String: CGFloat] = [:]
}
