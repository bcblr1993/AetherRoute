import AetherRouteKit
import SwiftUI

enum AetherVisual {
    // Brand colors are identity-only. Runtime state always uses system
    // semantic colors so accessibility and accent-color preferences win.
    // The palette shares a family with the system accent so the app reads as a
    // native network tool; the known cost is that brand and selection sit close
    // together, which is why brand color appears only in the sidebar header and
    // never carries state.
    static let portalLight = Color(red: 0.298, green: 0.659, blue: 1.0)
    static let portalMid = Color(red: 0.039, green: 0.431, blue: 0.980)
    static let portalDark = Color(red: 0.035, green: 0.259, blue: 0.659)
    // Four-point spacing grid from the final design handoff.
    static let sMicro: CGFloat = 2
    static let s1: CGFloat = 4
    static let sCompact: CGFloat = 6
    static let s2: CGFloat = 8
    static let sRow: CGFloat = 10
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24

    // Strict Liquid Glass control height tiers and minimum glass spacing.
    static let controlHeightCompact: CGFloat = 32
    static let controlHeightRegular: CGFloat = 40
    static let controlHeightProminent: CGFloat = 48
    /// Adjacent independent Liquid Glass controls must maintain >= 8pt spacing.
    static let glassMinimumSpacing: CGFloat = s2

    // Radii, smallest to largest. A card is always a `panelRadius` surface
    // (`aetherPanel()`); anything drawn inside a card uses `cardRadius` or
    // smaller so nested corners stay concentric.
    /// Badges and tags.
    static let badgeRadius: CGFloat = 4
    /// Controls, search fields and hover highlights.
    static let controlRadius: CGFloat = 6
    /// Small filled wells inside a row.
    static let insetRadius: CGFloat = 8
    /// Rounded selection pill in the sidebar navigation list.
    static let sidebarSelectionRadius: CGFloat = 8
    /// Compact pills inside the single-row Overview Hero strip.
    static let heroPillRadius: CGFloat = 8
    /// A surface nested in a card: a selectable group row, a placeholder,
    /// a status callout.
    static let cardRadius: CGFloat = 10
    /// Flat node card corner radius on the Proxies canvas.
    static let proxyNodeCardRadius: CGFloat = 10
    /// Selected border width for an active proxy node card.
    static let proxyNodeSelectedBorderWidth: CGFloat = 1.5
    /// Selected border width for an active proxy group tab in the inset dock.
    static let groupTabSelectedBorderWidth: CGFloat = 1
    /// Every top-level card.
    static let panelRadius: CGFloat = 18
    /// Glass groups on compact surfaces: the menu bar panel and the
    /// Connections session bar, where 18 pt reads as a capsule.
    static let compactPanelRadius: CGFloat = 14
    static let sidebarRadius: CGFloat = 16

    /// Tile colours of the three kinds of profile, shared by the profile
    /// list, the onboarding cards and the sheets that create each kind.
    static let subscriptionTint = Color.teal
    static let manualNodesTint = Color.indigo
    static let localProfileTint = Color.orange
    static let iCloudTint = Color.blue

    private static let stageCanvasLight = NSColor(srgbRed: 239.0 / 255.0, green: 239.0 / 255.0, blue: 244.0 / 255.0, alpha: 1.0)
    private static let stageCanvasDark = NSColor(srgbRed: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0, alpha: 1.0)
    private static let liquidAccentBlueLight = NSColor(srgbRed: 50.0 / 255.0, green: 145.0 / 255.0, blue: 1.0, alpha: 1.0)
    private static let liquidAccentBlueDark = NSColor(srgbRed: 10.0 / 255.0, green: 132.0 / 255.0, blue: 1.0, alpha: 1.0)
    private static let liquidConnectedGreenLight = NSColor(srgbRed: 52.0 / 255.0, green: 199.0 / 255.0, blue: 89.0 / 255.0, alpha: 1.0)
    private static let liquidConnectedGreenDark = NSColor(srgbRed: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0, alpha: 1.0)
    private static let panelFillLight = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
    private static let panelFillDark = NSColor(srgbRed: 44.0 / 255.0, green: 44.0 / 255.0, blue: 46.0 / 255.0, alpha: 1.0)
    private static let controlGlassFillLight = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.78)
    private static let controlGlassFillDark = NSColor(srgbRed: 58.0 / 255.0, green: 58.0 / 255.0, blue: 60.0 / 255.0, alpha: 0.78)

    /// Matte stage canvas behind content cards (`#EFEFF4` in Light Mode,
    /// `#1C1C1E` grouped dark canvas in Dark Mode). Shared directly with
    /// `NSWindow.backgroundColor` so primary and settings windows avoid a
    /// full-window SwiftUI Retina backing layer.
    static let stageCanvasNSColor = NSColor(name: NSColor.Name("AetherStageCanvasBackground")) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? stageCanvasDark : stageCanvasLight
    }

    static let stageCanvasBackground = Color(nsColor: stageCanvasNSColor)

    /// Primary interactive Liquid Glass accent (`#3291FF` Light, `#0A84FF` Dark).
    static let liquidAccentBlue = Color(
        nsColor: NSColor(name: NSColor.Name("AetherLiquidAccentBlue")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? liquidAccentBlueDark : liquidAccentBlueLight
        }
    )

    /// Connected semantic accent (`#34C759` Light, `#30D158` Dark).
    static let liquidConnectedGreen = Color(
        nsColor: NSColor(name: NSColor.Name("AetherLiquidConnectedGreen")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? liquidConnectedGreenDark : liquidConnectedGreenLight
        }
    )

    /// The outer surface of every top-level panel (`.aetherPanel()`). Content
    /// does not sit on Liquid Glass: Apple reserves glass for the navigation and
    /// control layer (sidebar, toolbars, floating panels), and glass cards with
    /// glass buttons on them stacked glass on glass (1.5.1). Crisp `#FFFFFF`
    /// in Light Mode and elevated `#2C2C2E` in Dark Mode, with Increase Contrast
    /// enforced by `AetherPanelStrokeStyle`.
    static let panelFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherPanelFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? panelFillDark : panelFillLight
        }
    )
    /// 1pt inner specular hairline on `.aetherPanel()`.
    static let panelStroke = AetherPanelStrokeStyle()
    /// Specular top highlight hairline for Liquid Glass fallbacks on macOS 15.
    static let glassSpecularStroke = AetherGlassSpecularStrokeStyle()
    /// Zero-backdrop-capture translucent surface fill for page-embedded Liquid Glass
    /// controls (`rgba(255, 255, 255, 0.78)` Light, `rgba(58, 58, 60, 0.78)` Dark).
    static let controlGlassFill = Color(
        nsColor: NSColor(name: NSColor.Name("AetherControlGlassFill")) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? controlGlassFillDark : controlGlassFillLight
        }
    )
    /// Crisp outer hairline for zero-backdrop-capture control glass surfaces.
    static let controlGlassOuterStroke = Color(nsColor: .separatorColor)
    /// Nested card surface inside `.aetherPanel()` (or standalone compact
    /// bars), differentiated from `panelFill` so nested cards pop cleanly.
    static let cardFill = Color(nsColor: .tertiarySystemFill)
    /// 0.5pt hairline border for nested cards (`cardFill`).
    static let cardStroke = Color(nsColor: .separatorColor)

    /// Inner specular edge on `ConnectionMedallion`.
    static let medallionInnerRing = LinearGradient(
        colors: [Color.white.opacity(0.45), Color.white.opacity(0.08)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Localized soft ambient radial halo drawn behind `ConnectionMedallion`
    /// to anchor status color without drop-shadow blur.
    static func medallionHaloGradient(for color: Color) -> RadialGradient {
        medallionHaloGradient(for: color, radius: 34)
    }

    static func medallionHaloGradient(for color: Color, radius: CGFloat) -> RadialGradient {
        RadialGradient(
            stops: [
                .init(color: color.opacity(0.24), location: 0.0),
                .init(color: color.opacity(0.08), location: 0.58),
                .init(color: Color.clear, location: 1.0),
            ],
            center: .center,
            startRadius: 2,
            endRadius: radius
        )
    }

    /// Restrained state-driven top-leading ambient sheen for `ConnectionHero`
    /// (Proposal 1: Surge 6 × OrbStack). Keeps the card neutral beyond the
    /// leading medallion instead of washing the entire rectangle.
    static let heroConnectedWash = LinearGradient(
        stops: [
            .init(color: Color.green.opacity(0.07), location: 0.0),
            .init(color: Color.green.opacity(0.015), location: 0.36),
            .init(color: Color.clear, location: 0.72),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let heroRecoveringWash = LinearGradient(
        stops: [
            .init(color: Color.orange.opacity(0.075), location: 0.0),
            .init(color: Color.orange.opacity(0.015), location: 0.36),
            .init(color: Color.clear, location: 0.72),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let heroFailedWash = LinearGradient(
        stops: [
            .init(color: Color.red.opacity(0.08), location: 0.0),
            .init(color: Color.red.opacity(0.018), location: 0.38),
            .init(color: Color.clear, location: 0.74),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let heroDisconnectedWash = LinearGradient(
        stops: [
            .init(color: Color.secondary.opacity(0.03), location: 0.0),
            .init(color: Color.clear, location: 0.55),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Vertical cyan/teal area fill for the live RX (download) traffic curve.
    static let trafficDownloadAreaGradient = LinearGradient(
        stops: [
            .init(color: Color.cyan.opacity(0.28), location: 0.0),
            .init(color: Color.teal.opacity(0.10), location: 0.58),
            .init(color: Color.cyan.opacity(0.0), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Vertical indigo/purple area fill for the live TX (upload) traffic curve.
    static let trafficUploadAreaGradient = LinearGradient(
        stops: [
            .init(color: Color.purple.opacity(0.22), location: 0.0),
            .init(color: Color.indigo.opacity(0.08), location: 0.58),
            .init(color: Color.purple.opacity(0.0), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Subtle horizontal dashed reference line color in live traffic charts.
    static let trafficGridLine = Color(nsColor: .separatorColor).opacity(0.55)
    /// Crisp vertical hover crosshair line color in live traffic charts.
    static let trafficCrosshair = Color.primary.opacity(0.28)

    // Fills, weakest to strongest. Every drawn background picks one of
    // these instead of its own opacity.
    /// A quiet well behind grouped text (status lists, code samples).
    static let subtleFill = Color.secondary.opacity(0.06)
    /// Background of a hovered row or button that draws its own fill.
    static let hoverFill = Color.secondary.opacity(0.12)
    /// Neutral badges, tags, chips and count capsules.
    static let neutralFill = Color.secondary.opacity(0.12)
    /// The selected row in a list the app draws itself.
    static let selectionFill = Color.accentColor.opacity(0.16)
    /// A badge, pill or round icon button tinted by what it marks.
    static func tintFill(_ color: Color) -> Color { color.opacity(0.12) }
    /// A restrained low-saturation well behind subtle row icons.
    static func subtleTintFill(_ color: Color) -> Color { color.opacity(0.10) }
    /// A faint wash of colour behind a whole message, row or drop target.
    static func tintWash(_ color: Color) -> Color { color.opacity(0.08) }
    /// The edge of a card or callout that a state colours.
    static func tintBorder(_ color: Color) -> Color { color.opacity(0.4) }
    /// Behind a floating overlay (command palette).
    static let scrimFill = Color.black.opacity(0.20)
    /// Secondary text on a row drawn with the accent selection.
    static let selectedSecondaryText = Color.white.opacity(0.82)
    /// The drawn connection switch: its track when off, its knob's edge.
    static let switchOffTrack = Color.secondary.opacity(0.32)
    static let switchKnobEdge = Color.black.opacity(0.12)

    /// Liquid Glass control surface opacities, strokes, and `AetherLensSlider` geometry.
    static func prominentGlassFill(_ tint: Color) -> Color { tint.opacity(0.84) }
    static let sliderTrackHeight: CGFloat = 6
    static let sliderThumbRestWidth: CGFloat = 22
    static let sliderThumbRestHeight: CGFloat = 18
    static let sliderThumbLensWidth: CGFloat = 36
    static let sliderThumbLensHeight: CGFloat = 26
    static let sliderThumbRestFill = Color.white.opacity(0.92)
    static let sliderLensTint = Color.white.opacity(0.28)
    static let prominentGlassPressedOpacity: Double = 0.88
    static let glassPressedOpacity: Double = 0.85
    static let disabledControlOpacity: Double = 0.45
    static let focusRingOpacity: Double = 0.65
    static let glassFallbackHairlineWidth: CGFloat = 0.75
    static let focusRingWidth: CGFloat = 1.5

    // MARK: - Motion
    //
    // A shared motion vocabulary so state changes read as one system instead
    // of each view inventing its own timing. Durations stay short because this
    // is a utility app: motion should explain what changed, never make the
    // user wait for it. All of these respect Reduce Motion through
    // `AetherVisual.animation(_:)`.

    /// Status changes, badges, and inline text swaps.
    static let quickFade = Animation.easeOut(duration: 0.18)
    /// A page arriving after sidebar navigation: opacity only, so the page
    /// is laid out once and only composited during the fade.
    static let pageFade = Animation.easeOut(duration: 0.16)
    /// Default for layout and value changes that should feel physical.
    static let gentleSpring = Animation.spring(response: 0.32, dampingFraction: 0.86)
    /// Larger surfaces: panel swaps, list reflow, section reveals.
    static let panelSpring = Animation.spring(response: 0.42, dampingFraction: 0.88)

    /// Whether reduced motion is forced via the UI review environment or the
    /// system accessibility display preference.
    static var isReduceMotionForced: Bool {
#if DEBUG
        if ProcessInfo.processInfo.environment["AETHERROUTE_UI_REVIEW_REDUCE_MOTION"] == "1" {
            return true
        }
#endif
        return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Returns `animation` unless the user asked for reduced motion, in which
    /// case state still changes but does so without travel.
    static func animation(_ animation: Animation) -> Animation? {
        isReduceMotionForced ? nil : animation
    }

    /// Variant that also respects SwiftUI's reactive `accessibilityReduceMotion`
    /// environment alongside `AETHERROUTE_UI_REVIEW_REDUCE_MOTION` and AppKit's setting.
    static func animation(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : Self.animation(animation)
    }

    static let pageHorizontalPadding = s5
    static let pageTopPadding = s5
    static let pageBottomPadding = s6
    /// Space between top-level blocks of a page, including after its header.
    static let sectionSpacing = s4
    // Card insets, one per kind of card:
    /// A card of content: text, controls, a graph.
    static let cardPadding = s4
    /// A welcome or onboarding card that stands alone on a page.
    static let heroCardPadding = s5
    /// A card that holds a list whose rows carry their own padding.
    static let listCardInset = s2
    /// How far a group's heading and footnote sit in from its card's edge,
    /// on pages and in Settings alike.
    static let sectionHeaderInset = s2
    /// Reading width for forms and settings-like pages.
    static let contentMaxWidth: CGFloat = 720
    /// Secondary and tertiary text as plain greys. Liquid Glass renders the
    /// hierarchical `.secondary`/`.tertiary` styles — and AppKit's label
    /// colours — vibrantly, which on a glass card measured about 3:1, under
    /// the 4.5:1 small text needs. These keep about 6:1 in both appearances.
    static let secondaryText = AetherTextStyle(light: 0.28, dark: 0.80)
    static let tertiaryText = AetherTextStyle(light: 0.36, dark: 0.72)
    /// Secondary text on a tinted card, such as the Overview hero.
    static let strongSecondaryText = AetherTextStyle(light: 0.18, dark: 0.86)
    static let formMaxWidth: CGFloat = 720
    /// Dashboard and list pages use more of a large window before centering,
    /// so a maximized window does not read as half-loaded.
    static let wideContentMaxWidth: CGFloat = 960
    static let sidebarWidth: CGFloat = 200
    static let sidebarMinWidth: CGFloat = 180
    static let sidebarMaxWidth: CGFloat = 260
    static let windowWidth: CGFloat = 960
    static let windowHeight: CGFloat = 680
    /// The smallest main and Settings window; every page is reviewed at it.
    static let windowMinWidth: CGFloat = 780
    static let windowMinHeight: CGFloat = 560
    static let popoverWidth: CGFloat = 380
    /// Floating profile picker popover width on Overview (`0` layout shift).
    static let overviewPopoverWidth: CGFloat = 320
    /// Floating profile switcher popover width from the page toolbar pill.
    static let toolbarPopoverWidth: CGFloat = 340
    /// Maximum text column width inside a proxy group dock tab.
    static let groupTabTextMaxWidth: CGFloat = 176
    /// Floating exit-node picker popover width on Overview (`0` layout shift).
    static let exitNodePopoverWidth: CGFloat = 380
    /// Maximum scroll viewport height for the floating exit-node popover list.
    static let exitNodePopoverListMaxHeight: CGFloat = 240
    /// Compact Control Center-style menu bar popover width (Proposal 1).
    static let menuBarPopoverWidth: CGFloat = 344
    /// Minimum available width to switch Overview into the 2-column 42/58 Bento layout.
    static let overviewBentoMinWidth: CGFloat = 740
    /// Height of the Overview live RX/TX area waveform chart.
    static let trafficChartHeight: CGFloat = 110
    /// Medallion diameter in the single-row Overview Hero strip.
    static let overviewHeroMedallionSize: CGFloat = 48
    /// Medallion diameter in the compact Menu Bar popover header.
    static let menuBarPopoverMedallionSize: CGFloat = 40
    /// Linked brand badge diameter in the sidebar header.
    static let sidebarBrandBadgeSize: CGFloat = 28
    static let helpPopoverMaxHeight: CGFloat = 360
    static let menuNodePaneDefaultHeight: CGFloat = 396
    static let menuNodePaneMinHeight: CGFloat = 340
    /// Sheet content follows the final dialog handoff rather than the page
    /// spacing grid.
    static let dialogPadding: CGFloat = 26
    /// Every capsule (status, count, latency) shares these insets so pills
    /// line up wherever they sit side by side.
    static let pillHorizontalPadding = s2
    static let pillVerticalPadding = s1
    // Icon tiles come in five sizes and no others:
    /// Sidebar rows and tiles inline with text (table cells).
    static let iconTileSize: CGFloat = 22
    /// Colour tile leading a System Settings-style row (Overview route
    /// group, DNS settings, menu bar rows). Row dividers start after it.
    static let rowTileSize: CGFloat = 26
    /// Leading tile of a card or a two-line list row.
    static let cardTileSize: CGFloat = 34
    /// Symbol tile at the top of every sheet and onboarding card.
    static let sheetIconSize: CGFloat = 44
    /// The single tile above a centred empty or welcome state.
    static let heroTileSize: CGFloat = 56
    /// A search field in a page header or toolbar. On a row of its own it
    /// fills the column instead.
    static let searchFieldWidth: CGFloat = 220
    /// The narrowest a search field shrinks to beside a filter.
    static let searchFieldMinWidth: CGFloat = 140
    /// A vertical separator between groups of values on one line.
    static let inlineSeparatorHeight: CGFloat = 18
    /// The brand mark: beside the app name in the sidebar, and large on
    /// About and network setup.
    static let brandMarkSize: CGFloat = 28
    static let brandHeroSize: CGFloat = 72
    /// An icon-only button inside a row (edit, delete, copy, more).
    static let iconButtonSize: CGFloat = 24
    /// An app's own icon beside its name in a list or table.
    static let appIconSize: CGFloat = 20
    // Row heights, one per kind of row:
    /// A System Settings row in a card: Overview route rows, DNS policy
    /// rows and every Settings form row.
    static let rowHeight: CGFloat = 52
    /// A row on a compact surface: the menu bar panel, the session bar.
    static let compactRowHeight: CGFloat = 44
    /// A row in a dense list: rules, proxy nodes.
    static let listRowHeight: CGFloat = 40
    /// A table cell or an inline input bar.
    static let tableRowHeight: CGFloat = 36
    /// A two-line row led by a `cardTileSize` tile: profiles.
    static let twoLineRowHeight: CGFloat = 60
    /// An inline placeholder where content appears later (traffic graph).
    static let placeholderMinHeight: CGFloat = 96
    /// The empty-state card that stands in for a whole page or section.
    static let emptyStateMinHeight: CGFloat = 210
    /// Where a divider between rows that lead with a `rowTileSize` tile
    /// starts: past the row inset, the tile and the gap after it.
    static let rowDividerInset = s4 + rowTileSize + s3
    /// Gap between the drawn connection switch's track and its knob.
    static let switchKnobInset: CGFloat = 3
    /// Status dots beside a row title or in a pill.
    static let statusDotSize: CGFloat = 6
    /// Width shared by the small single-purpose sheets (rename, subscription,
    /// archive password, iCloud, custom rule, connection details).
    static let sheetMinWidth: CGFloat = 460
    static let sheetIdealWidth: CGFloat = 520
    static let sheetMaxWidth: CGFloat = 680
    /// Sheets that hold a list, a long form or a document: node editors,
    /// the node inventory, network setup, privacy commitments, licenses.
    static let largeSheetMinWidth: CGFloat = 560
    static let largeSheetIdealWidth: CGFloat = 680
    static let largeSheetMaxWidth: CGFloat = 900
    static let largeSheetMinHeight: CGFloat = 480
    static let largeSheetIdealHeight: CGFloat = 600
    static let largeSheetMaxHeight: CGFloat = 760
    /// The scrolling form of a detail sheet whose actions stay pinned below
    /// it, so the sheet fits the smallest window under the toolbar.
    static let sheetFormMinHeight: CGFloat = 240
    static let sheetFormIdealHeight: CGFloat = 420
    static let sheetFormMaxHeight: CGFloat = 520
    static let codeEditorMinHeight: CGFloat = 152
    /// A large sheet with a sidebar and a detail pane (licenses).
    static let splitSheetMinWidth: CGFloat = 760
    static let onboardingTopPadding = s6 + s5
    /// First-run pages: the card of what is granted, its row hairline inset
    /// (past the leading icon), the primary button and the illustration band.
    static let onboardingCardWidth: CGFloat = 520
    static let onboardingRowDividerInset = s4 + rowTileSize + s3
    static let onboardingButtonWidth: CGFloat = 240
    static let onboardingIllustrationHeight: CGFloat = 128
    /// Distance from the window top to floating overlays (command palette).
    static let overlayTopInset = s6 * 3
    static let tableContentIndent = s6 * 3

    static let brandGradient = LinearGradient(
        colors: [portalLight, portalMid, portalDark],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

}

struct AetherRouteBrandTile: View {
    var size: CGFloat = 32
    var isActive = false

    var body: some View {
        Image("AetherSapphireEmblem")
            .resizable()
            .renderingMode(.original)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .accessibilityLabel(Text(verbatim: "AetherRoute"))
    }
}

/// Indeterminate progress sweep shown while connecting. It is an overlay
/// strip, so the card height never changes when it appears.
struct ConnectionLuminousBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -0.5

    private var effectiveReduceMotion: Bool {
        reduceMotion || AetherVisual.isReduceMotionForced
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            Rectangle()
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: Color.accentColor.opacity(0.3), location: 0.2),
                            .init(color: Color.accentColor, location: 0.5),
                            .init(color: Color.accentColor.opacity(0.3), location: 0.8),
                            .init(color: .clear, location: 1.0),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: max(width * 0.45, 120), height: 2.5)
                .offset(x: phase * width)
        }
        .frame(height: 2.5)
        .clipped()
        .onAppear {
            updateAnimation(for: effectiveReduceMotion)
        }
        .onChange(of: reduceMotion) { _, _ in
            updateAnimation(for: effectiveReduceMotion)
        }
    }

    private func updateAnimation(for reduceMotion: Bool) {
        // Reduce Motion keeps the strip as a static progress cue and stops ongoing repeats dynamically.
        if reduceMotion {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                phase = 0.275
            }
            return
        }
        phase = -0.5
        withAnimation(
            .linear(duration: 1.3)
                .repeatForever(autoreverses: false)
        ) {
            phase = 1.1
        }
    }
}

private struct AetherPanelModifier: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.panelRadius, style: .continuous)
        content
            .background(AetherVisual.panelFill, in: shape)
            .overlay {
                shape.strokeBorder(AetherVisual.panelStroke, lineWidth: 1)
            }
    }
}

struct AetherStageBackgroundModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(AetherVisual.stageCanvasBackground)
    }
}

extension View {
    /// Applies the matte stage canvas background (`#EFEFF4` in Light Mode,
    /// grouped dark canvas in Dark Mode) beneath content cards.
    func aetherStageBackground() -> some View {
        modifier(AetherStageBackgroundModifier())
    }

    /// System Liquid Glass from macOS 26, so floating chrome (`DetachedMenuPanelSurface`,
    /// `CommandPaletteView`, active `AetherLensSlider` lens) follows the person's
    /// Liquid Glass setting and Reduce Transparency. Earlier systems get the
    /// closest material with a specular top highlight hairline.
    @ViewBuilder
    func aetherGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(macOS 26, *) {
            glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            background {
                ZStack {
                    shape.fill(.regularMaterial)
                    if let tint {
                        shape.fill(AetherVisual.tintFill(tint))
                    }
                }
            }
            .overlay {
                shape.stroke(
                    AetherVisual.glassSpecularStroke,
                    lineWidth: AetherVisual.glassFallbackHairlineWidth
                )
            }
        }
    }

    /// Zero-backdrop-capture specular control surface for page-embedded Liquid Glass
    /// controls (buttons, search fields, docks, session bars, filter chips) so
    /// switching pages never triggers CoreAnimation backdrop-capture allocations.
    @ViewBuilder
    func aetherControlGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        prominent: Bool = false
    ) -> some View {
        let resolvedFill: Color = {
            if let tint {
                return prominent ? AetherVisual.prominentGlassFill(tint) : AetherVisual.tintFill(tint)
            }
            return AetherVisual.controlGlassFill
        }()
        background(resolvedFill, in: shape)
            .overlay {
                shape.strokeBorder(
                    prominent ? AnyShapeStyle(AetherVisual.glassSpecularStroke) : AnyShapeStyle(AetherVisual.controlGlassOuterStroke),
                    lineWidth: 0.5
                )
            }
    }

    /// A button in page or sheet content: the system bordered styles, which
    /// macOS 26 already draws in its new shape. Glass buttons are for the
    /// control layer; on a card they stacked glass on glass (1.5.1).
    @ViewBuilder
    func aetherButton(prominent: Bool = false) -> some View {
        if prominent {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }
}


// MARK: - Page skeleton
//
// Every primary page uses the same grammar: a header naming the page (the
// same word as its sidebar row) with page-level actions on the trailing edge,
// followed by content constrained by one of three width classes. Deciding the
// width here instead of per page is what keeps navigation from visibly
// reflowing the window.

enum AetherPageWidth {
    /// Forms and configuration: a comfortable reading measure.
    case reading
    /// Dashboards and card lists.
    case wide
    /// Tables that benefit from every available column.
    case full

    var maxWidth: CGFloat? {
        switch self {
        case .reading: AetherVisual.contentMaxWidth
        case .wide: AetherVisual.wideContentMaxWidth
        case .full: nil
        }
    }

    /// The centered column that holds the page. Reading content sits at the
    /// leading edge of the same column a wide page uses.
    var columnWidth: CGFloat? {
        switch self {
        case .reading, .wide: AetherVisual.wideContentMaxWidth
        case .full: nil
        }
    }
}

/// A white symbol on a rounded colour tile, as in System Settings' sidebar
/// and rows. The colour identifies the item; it never carries state.
struct AetherIconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = AetherVisual.iconTileSize

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Monochrome/hierarchical SF Symbol for sidebar navigation (Proposal 1:
/// Surge 6 × OrbStack), replacing saturated multi-color sidebar tiles.
/// Uses a fixed uniform optical frame so every sidebar label aligns evenly.
struct AetherSidebarSymbol: View {
    let symbol: String
    var isSelected: Bool = false
    var size: CGFloat = AetherVisual.iconTileSize

    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.hierarchical)
            .font(.body)
            .fontWeight(isSelected ? .medium : .regular)
            .foregroundStyle(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
            .frame(width: size, height: size, alignment: .center)
            .accessibilityHidden(true)
    }
}

/// Restrained low-saturation icon well for Overview control rows, Health/AI
/// cards and Menu Bar Popover rows. Replaces solid colour tiles with a subtle
/// 10% tinted rounded square and a contrast-safe readable glyph.
struct AetherSubtleRowIcon: View {
    let symbol: String
    let color: Color
    var size: CGFloat = AetherVisual.iconTileSize

    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.hierarchical)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(foregroundStyle)
            .frame(width: size, height: size)
            .background(
                backgroundFill,
                in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            )
            .accessibilityHidden(true)
    }

    private var foregroundStyle: AnyShapeStyle {
        color == .secondary
            ? AnyShapeStyle(AetherVisual.secondaryText)
            : AnyShapeStyle(AetherReadableTint(color: color))
    }

    private var backgroundFill: Color {
        color == .secondary
            ? AetherVisual.subtleFill
            : AetherVisual.subtleTintFill(color)
    }
}

/// Tiny semantic status dot paired with a tabular latency readout (`● 64 ms`).
/// Uses `AetherReadableTint` for contrast-safe semantic colors and
/// `.aetherLiveValue()` with `.monospacedDigit()` so live updates swap cleanly
/// without CoreGraphics glyph-cache growth.
struct AetherLatencyDot: View {
    let text: String
    let color: Color
    var isHollow: Bool = false
    var font: Font = .caption

    var body: some View {
        HStack(spacing: AetherVisual.s1) {
            if isHollow {
                Circle()
                    .strokeBorder(dotStyle, lineWidth: 1.25)
                    .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    .accessibilityHidden(true)
            } else {
                Circle()
                    .fill(dotStyle)
                    .frame(width: AetherVisual.statusDotSize, height: AetherVisual.statusDotSize)
                    .accessibilityHidden(true)
            }

            Text(verbatim: text)
                .font(font.weight(isNeutral ? .regular : .medium).monospacedDigit())
                .foregroundStyle(textStyle)
                .lineLimit(1)
                .aetherLiveValue()
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var isNeutral: Bool {
        color == .secondary
    }

    private var dotStyle: AnyShapeStyle {
        isNeutral
            ? AnyShapeStyle(AetherVisual.tertiaryText)
            : AnyShapeStyle(color)
    }

    private var textStyle: AnyShapeStyle {
        isNeutral
            ? AnyShapeStyle(AetherVisual.secondaryText)
            : AnyShapeStyle(AetherReadableTint(color: color))
    }
}

/// The label of an icon-only button in a row: the symbol in a small circle,
/// tinted by what the button does (accent to run, red to delete) or neutral.
struct AetherRowIconLabel: View {
    let symbol: String
    var tint: Color?

    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline)
            .foregroundStyle(foreground)
            .frame(width: AetherVisual.iconButtonSize, height: AetherVisual.iconButtonSize)
            .background(background, in: Circle())
    }

    private var foreground: AnyShapeStyle {
        if let tint { return AnyShapeStyle(AetherReadableTint(color: tint)) }
        return AnyShapeStyle(Color.primary)
    }

    private var background: Color {
        if let tint { return AetherVisual.tintFill(tint) }
        return AetherVisual.neutralFill
    }
}

/// A one-line message about an action or a field: red with a circle when
/// something failed (saving, importing), orange with a triangle when
/// something needs attention (a weakened setting, an invalid value). The
/// colour is the readable variant so it passes the contrast audit.
struct AetherInlineMessage: View {
    enum Kind {
        case failure
        case warning
        case success
        case info
    }

    let text: String
    var kind: Kind = .failure
    /// Overrides the kind's symbol when it says more (an hourglass).
    var systemImage: String?
    /// Field notes inside a form use caption; sheet and page messages callout.
    var isCompact = false

    var body: some View {
        Label(text, systemImage: systemImage ?? defaultSymbol)
            .font(isCompact ? .caption : .callout)
            .foregroundStyle(AetherReadableTint(color: tintColor))
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private var tintColor: Color {
        switch kind {
        case .failure: .red
        case .warning: .orange
        case .success: .green
        case .info: .accentColor
        }
    }

    private var defaultSymbol: String {
        switch kind {
        case .failure: "exclamationmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .success: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        }
    }
}

/// `AetherIconTile` with a letter instead of a symbol (a node's protocol).
struct AetherMonogramTile: View {
    let text: String
    let color: Color
    var size: CGFloat = AetherVisual.cardTileSize

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A state symbol in the column where rows put their tile: green ready,
/// orange stale or restricted, red failed, grey absent. It has no tile on
/// purpose; a coloured tile names a thing and must never carry state.
struct AetherStatusSymbol: View {
    let symbol: String
    let color: Color
    var size: CGFloat = AetherVisual.cardTileSize

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.6, weight: .semibold))
            .foregroundStyle(style)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private var style: AnyShapeStyle {
        color == .secondary
            ? AnyShapeStyle(AetherVisual.secondaryText)
            : AnyShapeStyle(AetherReadableTint(color: color))
    }
}

/// The page's large title with its actions on the same line, aligned to the
/// content's margins, as in App Store and Music on macOS 26. The window's
/// glass toolbar keeps only the sidebar button; the page scrolls beneath it.
/// The title and the actions are each built once and placed by
/// `AetherPageHeaderLayout`: the `ViewThatFits` this replaced built every
/// action twice on each page visit and measured them again on every layout,
/// the largest fixed cost of a page switch (1.5.2).
struct AetherPageHeader<Accessory: View>: View {
    let section: AppSection
    @ViewBuilder var accessory: Accessory

    init(
        _ section: AppSection,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.section = section
        self.accessory = accessory()
    }

    var body: some View {
        AetherPageHeaderLayout {
            Text(section.title)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint(Text(section.subtitle))
                .accessibilityIdentifier("page-header-title-\(section.rawValue)")
            // Wraps onto further lines rather than widening the page when
            // long translations or a narrow window leave too little room.
            AetherFlowLayout(spacing: AetherVisual.s2) {
                accessory
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

/// Lays its subviews out left to right at their ideal sizes and starts a
/// new line when the next one would pass the proposed width.
struct AetherFlowLayout: Layout {
    var spacing: CGFloat

    private func lines(width: CGFloat, subviews: Subviews) -> [[(index: Int, size: CGSize)]] {
        var result: [[(index: Int, size: CGSize)]] = [[]]
        var lineWidth: CGFloat = 0
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = result[result.count - 1].isEmpty ? size.width : lineWidth + spacing + size.width
            if needed > width, !result[result.count - 1].isEmpty {
                result.append([(index, size)])
                lineWidth = size.width
            } else {
                result[result.count - 1].append((index, size))
                lineWidth = needed
            }
        }
        return result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // A zero-width probe asks for a minimum; one line answers it.
        let proposedWidth = proposal.width ?? .infinity
        let all = lines(width: proposedWidth >= 1 ? proposedWidth : .infinity, subviews: subviews)
        // Spelled out with explicit types: as one chained expression it
        // exceeded the type checker's time limit on slower Macs (1.5.2).
        var width: CGFloat = 0
        var height: CGFloat = 0
        for (lineIndex, line) in all.enumerated() {
            var lineWidth: CGFloat = 0
            var lineHeight: CGFloat = 0
            for (itemIndex, item) in line.enumerated() {
                lineWidth += item.size.width
                if itemIndex > 0 { lineWidth += spacing }
                lineHeight = max(lineHeight, item.size.height)
            }
            width = max(width, lineWidth)
            height += lineHeight
            if lineIndex > 0 { height += spacing }
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(width: bounds.width, subviews: subviews) {
            var lineHeight: CGFloat = 0
            for item in line { lineHeight = max(lineHeight, item.size.height) }
            var x = bounds.minX
            for item in line {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + lineHeight / 2),
                    anchor: .leading,
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + spacing
            }
            y += lineHeight + spacing
        }
    }
}

/// Title leading and actions trailing on one line when both fit; otherwise
/// the actions move below the title, leading-aligned.
private struct AetherPageHeaderLayout: Layout {
    private static let gap = AetherVisual.s3
    private static let stackedSpacing = AetherVisual.s2

    private func fitsOnOneLine(width: CGFloat, subviews: Subviews) -> Bool {
        let title = subviews[0].sizeThatFits(.unspecified).width
        let actions = subviews[1].sizeThatFits(.unspecified).width
        return actions == 0 || title + Self.gap + actions <= width
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let title = subviews[0].sizeThatFits(.unspecified)
        let actions = subviews[1].sizeThatFits(.unspecified)
        // Stacks probe their children with a zero width for a minimum size;
        // wrapping the title to zero width answered with one letter per
        // line, a page taller than the window (1.5.2). Answer such probes
        // with the one-line size; only a real width wraps.
        guard let proposedWidth = proposal.width, proposedWidth >= 1, proposedWidth.isFinite else {
            return CGSize(width: 0, height: max(title.height, actions.height))
        }
        let width = proposedWidth
        if fitsOnOneLine(width: width, subviews: subviews) {
            return CGSize(width: width, height: max(title.height, actions.height))
        }
        let wrapped = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let wrappedActions = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: width, height: wrapped.height + Self.stackedSpacing + wrappedActions.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if fitsOnOneLine(width: bounds.width, subviews: subviews) {
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else {
            let wrapped = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: nil)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + wrapped.height + Self.stackedSpacing),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: nil)
            )
        }
    }
}

/// A filter row: the filter leading, the search field trailing (1.5.2).
/// The search gets its width first, from 140 up to 220 pt; the filter is
/// offered what is left. One measurement of each per pass: an `HStack`
/// with a flexible search field probed the filter's `ViewThatFits` (and
/// its native segmented control) many times per layout, which made
/// switching to Connections about 70 ms slower.
struct AetherFilterBarLayout: Layout {
    private static let gap = AetherVisual.s3

    private func widths(for width: CGFloat, subviews: Subviews) -> (filter: CGFloat, search: CGFloat) {
        let filterIdeal = subviews[0].sizeThatFits(.unspecified).width
        let room = width - filterIdeal - Self.gap
        let search = min(AetherVisual.searchFieldWidth, max(AetherVisual.searchFieldMinWidth, room))
        return (max(0, width - search - Self.gap), search)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let filterHeight = subviews[0].sizeThatFits(.unspecified).height
        let searchHeight = subviews[1].sizeThatFits(.unspecified).height
        let height = max(filterHeight, searchHeight)
        // Zero-width and unspecified probes get the row's height without
        // measuring the filter again.
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let split = widths(for: bounds.width, subviews: subviews)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: split.filter, height: nil)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.midY),
            anchor: .trailing,
            proposal: ProposedViewSize(width: split.search, height: nil)
        )
    }
}

/// Two-item footer layout (leading button, trailing badge/version): keeps both
/// on one line when they fit, or stacks vertically without `ViewThatFits` duplication.
struct AetherWrapPairLayout: Layout {
    var horizontalGap: CGFloat = AetherVisual.s2
    var verticalGap: CGFloat = AetherVisual.s1

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 2 else {
            return subviews.first?.sizeThatFits(proposal) ?? .zero
        }
        let first = subviews[0].sizeThatFits(.unspecified)
        let second = subviews[1].sizeThatFits(.unspecified)
        let inlineHeight = max(first.height, second.height)
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: inlineHeight)
        }
        if first.width + horizontalGap + second.width <= width {
            return CGSize(width: width, height: inlineHeight)
        }
        return CGSize(width: width, height: first.height + verticalGap + second.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else {
            subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
            return
        }
        let first = subviews[0].sizeThatFits(.unspecified)
        let second = subviews[1].sizeThatFits(.unspecified)
        if first.width + horizontalGap + second.width <= bounds.width {
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else {
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: .unspecified)
            subviews[1].place(
                at: CGPoint(x: bounds.minX + AetherVisual.sCompact, y: bounds.minY + first.height + verticalGap),
                anchor: .topLeading,
                proposal: .unspecified
            )
        }
    }
}

/// Single-instantiation 4-child memory status strip (`[heading, coreWell, appWell, totalFooter]`):
/// avoids `ViewThatFits` instantiating duplicate `@ObservedObject` telemetry leaves.
struct AetherMemoryStripLayout: Layout {
    var forceStacked: Bool = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 4 else { return .zero }
        let heading = subviews[0].sizeThatFits(.unspecified)
        let core = subviews[1].sizeThatFits(.unspecified)
        let app = subviews[2].sizeThatFits(.unspecified)
        let total = subviews[3].sizeThatFits(.unspecified)
        let inlineHeight = max(heading.height, core.height, app.height, total.height)
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: inlineHeight)
        }
        let neededInline = heading.width + AetherVisual.s4 + core.width + AetherVisual.s4 + app.width + AetherVisual.s2 + total.width
        if !forceStacked && neededInline <= width {
            return CGSize(width: width, height: inlineHeight)
        }
        let row1Height = max(heading.height, total.height)
        if core.width + AetherVisual.s4 + app.width > width {
            return CGSize(
                width: width,
                height: row1Height + AetherVisual.s2 + core.height + AetherVisual.s2 + app.height
            )
        }
        let row2Height = max(core.height, app.height)
        return CGSize(width: width, height: row1Height + AetherVisual.s2 + row2Height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 4 else { return }
        let heading = subviews[0].sizeThatFits(.unspecified)
        let core = subviews[1].sizeThatFits(.unspecified)
        let app = subviews[2].sizeThatFits(.unspecified)
        let total = subviews[3].sizeThatFits(.unspecified)
        let neededInline = heading.width + AetherVisual.s4 + core.width + AetherVisual.s4 + app.width + AetherVisual.s2 + total.width
        if !forceStacked && neededInline <= bounds.width {
            var x = bounds.minX
            subviews[0].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            x += heading.width + AetherVisual.s4
            subviews[1].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            x += core.width + AetherVisual.s4
            subviews[2].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[3].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else if core.width + AetherVisual.s4 + app.width > bounds.width {
            let row1Height = max(heading.height, total.height)
            let row2Y = bounds.minY + row1Height + AetherVisual.s2
            let row3Y = row2Y + core.height + AetherVisual.s2
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + row1Height * 0.5), anchor: .leading, proposal: .unspecified)
            subviews[3].place(at: CGPoint(x: bounds.maxX, y: bounds.minY + row1Height * 0.5), anchor: .trailing, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.minX, y: row2Y + core.height * 0.5), anchor: .leading, proposal: .unspecified)
            subviews[2].place(at: CGPoint(x: bounds.minX, y: row3Y + app.height * 0.5), anchor: .leading, proposal: .unspecified)
        } else {
            let row1Height = max(heading.height, total.height)
            let row2Y = bounds.minY + row1Height + AetherVisual.s2
            let row2Height = max(core.height, app.height)
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + row1Height * 0.5), anchor: .leading, proposal: .unspecified)
            subviews[3].place(at: CGPoint(x: bounds.maxX, y: bounds.minY + row1Height * 0.5), anchor: .trailing, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.minX, y: row2Y + row2Height * 0.5), anchor: .leading, proposal: .unspecified)
            subviews[2].place(at: CGPoint(x: bounds.minX + core.width + AetherVisual.s4, y: row2Y + row2Height * 0.5), anchor: .leading, proposal: .unspecified)
        }
    }
}

/// Single-instantiation 3-child Rules filter row (`[actionFilter, distributionBar, searchField]`):
/// avoids `ViewThatFits` duplicating `AetherSegmentedPicker` and `RuleDistributionBar`.
struct AetherRulesFilterBarLayout: Layout {
    private static let minBarWidth: CGFloat = 80

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 3 else { return .zero }
        let filter = subviews[0].sizeThatFits(.unspecified)
        let bar = subviews[1].sizeThatFits(.unspecified)
        let search = subviews[2].sizeThatFits(ProposedViewSize(width: AetherVisual.searchFieldWidth, height: nil))
        let inlineHeight = max(filter.height, bar.height, search.height)
        guard let width = proposal.width, width >= 1, width.isFinite else {
            return CGSize(width: 0, height: inlineHeight)
        }
        let inlineNeeded = filter.width + AetherVisual.s3 + Self.minBarWidth + AetherVisual.s3 + AetherVisual.searchFieldWidth
        if inlineNeeded <= width {
            return CGSize(width: width, height: inlineHeight)
        }
        let twoRowNeeded = filter.width + AetherVisual.s3 + AetherVisual.searchFieldMinWidth
        if twoRowNeeded <= width {
            let row1Height = max(filter.height, search.height)
            return CGSize(width: width, height: row1Height + AetherVisual.s2 + bar.height)
        }
        return CGSize(
            width: width,
            height: filter.height + AetherVisual.s2 + search.height + AetherVisual.s2 + bar.height
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 3 else { return }
        let filter = subviews[0].sizeThatFits(.unspecified)
        let bar = subviews[1].sizeThatFits(.unspecified)
        let search = subviews[2].sizeThatFits(ProposedViewSize(width: AetherVisual.searchFieldWidth, height: nil))
        let inlineNeeded = filter.width + AetherVisual.s3 + Self.minBarWidth + AetherVisual.s3 + AetherVisual.searchFieldWidth
        let twoRowNeeded = filter.width + AetherVisual.s3 + AetherVisual.searchFieldMinWidth
        if inlineNeeded <= bounds.width {
            let barWidth = max(Self.minBarWidth, bounds.width - filter.width - AetherVisual.searchFieldWidth - AetherVisual.s3 * 2)
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[1].place(
                at: CGPoint(x: bounds.minX + filter.width + AetherVisual.s3, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(width: barWidth, height: bar.height)
            )
            subviews[2].place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY),
                anchor: .trailing,
                proposal: ProposedViewSize(width: AetherVisual.searchFieldWidth, height: search.height)
            )
        } else if twoRowNeeded <= bounds.width {
            let row1Height = max(filter.height, search.height)
            let searchWidth = max(AetherVisual.searchFieldMinWidth, bounds.width - filter.width - AetherVisual.s3)
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + row1Height * 0.5),
                anchor: .leading,
                proposal: .unspecified
            )
            subviews[2].place(
                at: CGPoint(x: bounds.maxX, y: bounds.minY + row1Height * 0.5),
                anchor: .trailing,
                proposal: ProposedViewSize(width: min(AetherVisual.searchFieldWidth, searchWidth), height: search.height)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + row1Height + AetherVisual.s2),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: bar.height)
            )
        } else {
            let row2Y = bounds.minY + filter.height + AetherVisual.s2
            let row3Y = row2Y + search.height + AetherVisual.s2
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + filter.height * 0.5),
                anchor: .leading,
                proposal: ProposedViewSize(width: min(filter.width, bounds.width), height: filter.height)
            )
            subviews[2].place(
                at: CGPoint(x: bounds.minX, y: row2Y + search.height * 0.5),
                anchor: .leading,
                proposal: ProposedViewSize(width: bounds.width, height: search.height)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: row3Y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: bar.height)
            )
        }
    }
}

/// Optional trailing/inline strip that expands to its natural width when room
/// allows and collapses cleanly to zero when tight, without `ViewThatFits`.
struct AetherSessionOptionalSlotLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let ideal = child.sizeThatFits(.unspecified)
        guard let width = proposal.width else {
            return ideal
        }
        guard width.isFinite else {
            return ideal
        }
        guard width >= 1, width + 0.5 >= ideal.width else {
            return .zero
        }
        return ideal
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let ideal = child.sizeThatFits(.unspecified)
        if bounds.width >= 1 && bounds.width + 0.5 >= ideal.width {
            child.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        } else {
            child.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: 0, height: 0))
        }
    }
}

/// Two-child horizontal dock (`[scrollableContent, trailingAccessory]`): hugs the
/// scroll content when it fits, and caps it at the remaining width when wider so
/// the trailing control stays tucked beside the items instead of stranded across
/// the window.
struct AetherScrollableDockLayout: Layout {
    var spacing: CGFloat = AetherVisual.s2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 2 else {
            return subviews.first?.sizeThatFits(proposal) ?? .zero
        }
        let scrollIdeal = subviews[0].sizeThatFits(.unspecified)
        let trailingSize = subviews[1].sizeThatFits(.unspecified)
        let height = max(scrollIdeal.height, trailingSize.height)
        guard let width = proposal.width else {
            return CGSize(width: scrollIdeal.width + spacing + trailingSize.width, height: height)
        }
        guard width.isFinite, width >= 1 else {
            return CGSize(width: 0, height: height)
        }
        let availableScroll = max(0, width - trailingSize.width - spacing)
        let scrollWidth = min(scrollIdeal.width, availableScroll)
        return CGSize(width: scrollWidth + spacing + trailingSize.width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else {
            subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
            return
        }
        let trailingSize = subviews[1].sizeThatFits(.unspecified)
        let scrollWidth = max(0, bounds.width - trailingSize.width - spacing)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: scrollWidth, height: bounds.height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.midY),
            anchor: .trailing,
            proposal: ProposedViewSize(trailingSize)
        )
    }
}

extension AetherPageHeader where Accessory == EmptyView {
    init(_ section: AppSection) {
        self.init(section) { EmptyView() }
    }
}

private struct AetherPageContentModifier: ViewModifier {
    let width: AetherPageWidth
    var sharesGlassContainer = false

    func body(content: Content) -> some View {
        glassContainer(
            content
                .padding(.horizontal, AetherVisual.pageHorizontalPadding)
                .padding(.top, AetherVisual.pageTopPadding)
                .padding(.bottom, AetherVisual.pageBottomPadding)
                .frame(maxWidth: width.maxWidth, alignment: .leading)
                // Reading pages narrow only their trailing edge: every page
                // title starts on the same leading line, so switching pages
                // never shifts the header sideways.
                .frame(maxWidth: width.columnWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
        )
    }

    /// All of a page's glass renders in one container, as Apple recommends
    /// for several glass shapes: one pass instead of one per card. Zero
    /// spacing keeps neighbouring cards from merging into each other.
    @ViewBuilder
    private func glassContainer<V: View>(_ view: V) -> some View {
        if sharesGlassContainer, #available(macOS 26, *) {
            GlassEffectContainer(spacing: 0) { view }
        } else {
            view
        }
    }
}

extension View {
    /// Applies the shared page margins and width class to a page's scroll
    /// content. Use exactly once per primary page.
    func aetherPageContent(_ width: AetherPageWidth, sharesGlassContainer: Bool = false) -> some View {
        modifier(AetherPageContentModifier(width: width, sharesGlassContainer: sharesGlassContainer))
    }
}

extension View {
    /// Applies `.accessibilityIdentifier` only when a non-empty identifier is provided.
    @ViewBuilder
    func aetherAccessibilityIdentifier(_ identifier: String?) -> some View {
        if let identifier, !identifier.isEmpty {
            accessibilityIdentifier(identifier)
        } else {
            self
        }
    }
}

/// The one search field style used by every page: magnifier, pinch-out clear
/// button, and Escape to clear. Pages previously mixed a toolbar `.searchable`
/// (which was invisible because the window hides its toolbar) with plain text
/// fields.
struct AetherSearchField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var text: String
    let prompt: String
    var accessibilityIdentifier: String?
    @FocusState private var isFocused: Bool

    init(
        text: Binding<String>,
        prompt: String,
        accessibilityIdentifier: String? = nil
    ) {
        self._text = text
        self.prompt = prompt
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    var body: some View {
        searchRow
            .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isFocused)
            .animation(AetherVisual.animation(AetherVisual.liquidPinchSpring, reduceMotion: reduceMotion), value: text.isEmpty)
    }

    private var searchRow: some View {
        let shouldReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        return HStack(spacing: AetherVisual.glassMinimumSpacing) {
            fieldCapsule
            if !text.isEmpty {
                clearButton
                    .transition(
                        shouldReduceMotion
                            ? .opacity
                            : .scale(scale: 0.45).combined(with: .opacity)
                    )
            }
        }
    }

    private var fieldCapsule: some View {
        HStack(spacing: AetherVisual.sCompact) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(AetherVisual.secondaryText)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onExitCommand { text = "" }
                // The prompt is only a placeholder; give the field its name.
                .accessibilityLabel(prompt)
                .aetherAccessibilityIdentifier(accessibilityIdentifier)
        }
        .padding(.horizontal, AetherVisual.s3)
        .frame(minHeight: AetherVisual.controlHeightCompact)
        .contentShape(Capsule())
        .background(AetherVisual.controlGlassFill, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(
                    isFocused
                        ? AnyShapeStyle(AetherVisual.liquidAccentBlue.opacity(AetherVisual.focusRingOpacity))
                        : AnyShapeStyle(AetherVisual.controlGlassOuterStroke),
                    lineWidth: isFocused ? AetherVisual.focusRingWidth : 0.5
                )
        }
    }

    private var clearButton: some View {
        Button {
            text = ""
        } label: {
            Image(systemName: "xmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
                .frame(width: AetherVisual.controlHeightCompact, height: AetherVisual.controlHeightCompact)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .aetherControlGlass(in: Circle())
        .help(AppLocalization.string("Clear"))
        .accessibilityLabel(AppLocalization.string("Clear"))
    }
}

/// Pure SwiftUI capsule slider with a `#3291FF` / `#0A84FF` filled track and a
/// white specular glass thumb that expands into a translucent optical lens
/// capsule while held or dragged. Zero Metal or Canvas allocation.
struct AetherLensSlider: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var accessibilityLabel: String? = nil
    var accessibilityIdentifier: String? = nil

    @State private var isDragging = false
    @State private var isHovered = false

    init(
        value: Binding<Double>,
        in range: ClosedRange<Double> = 0...1,
        step: Double? = nil,
        accessibilityLabel: String? = nil,
        accessibilityIdentifier: String? = nil
    ) {
        self._value = value
        self.range = range
        self.step = step
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    private var normalizedFraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return (clamped - range.lowerBound) / span
    }

    var body: some View {
        let shouldReduceMotion = AetherVisual.isReduceMotionEffective(reduceMotion)
        let activeLens = isEnabled && isDragging && !shouldReduceMotion
        let thumbWidth = activeLens ? AetherVisual.sliderThumbLensWidth : AetherVisual.sliderThumbRestWidth
        let thumbHeight = activeLens ? AetherVisual.sliderThumbLensHeight : AetherVisual.sliderThumbRestHeight

        GeometryReader { proxy in
            let totalWidth = max(proxy.size.width, thumbWidth)
            let travelWidth = max(0, totalWidth - thumbWidth)
            let thumbOffset = CGFloat(normalizedFraction) * travelWidth
            let fillWidth = min(totalWidth, thumbOffset + thumbWidth * 0.5)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AetherVisual.neutralFill)
                    .frame(height: AetherVisual.sliderTrackHeight)

                Capsule()
                    .fill(AetherVisual.liquidAccentBlue)
                    .frame(width: max(AetherVisual.sliderTrackHeight, fillWidth), height: AetherVisual.sliderTrackHeight)

                thumbView(width: thumbWidth, height: thumbHeight, activeLens: activeLens)
                    .offset(x: thumbOffset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        if !isDragging {
                            isDragging = true
                        }
                        updateValue(for: gesture.location.x, totalWidth: totalWidth, thumbWidth: thumbWidth)
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
        }
        .frame(height: AetherVisual.controlHeightCompact)
        .onHover { isHovered = $0 }
        .opacity(isEnabled ? 1 : AetherVisual.disabledControlOpacity)
        .animation(AetherVisual.animation(AetherVisual.liquidPinchSpring, reduceMotion: reduceMotion), value: isDragging)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityLabel ?? ""))
        .accessibilityValue(Text(verbatim: "\(Int((normalizedFraction * 100).rounded()))%"))
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            let span = range.upperBound - range.lowerBound
            let delta = step ?? max(span / 20, 0.01)
            switch direction {
            case .increment:
                value = clampedAndStepped(value + delta)
            case .decrement:
                value = clampedAndStepped(value - delta)
            @unknown default:
                break
            }
        }
        .aetherAccessibilityIdentifier(accessibilityIdentifier)
    }

    @ViewBuilder
    private func thumbView(width: CGFloat, height: CGFloat, activeLens: Bool) -> some View {
        let shape = Capsule()
        Group {
            if activeLens {
                shape
                    .fill(Color.clear)
                    .aetherGlass(in: shape, tint: AetherVisual.sliderLensTint, interactive: true)
                    .overlay {
                        shape.stroke(AetherVisual.glassSpecularStroke, lineWidth: AetherVisual.glassFallbackHairlineWidth)
                    }
            } else {
                shape
                    .fill(AetherVisual.sliderThumbRestFill)
                    .aetherControlGlass(in: shape, tint: AetherVisual.sliderLensTint)
                    .overlay {
                        shape.stroke(AetherVisual.switchKnobEdge, lineWidth: AetherVisual.glassFallbackHairlineWidth)
                    }
            }
        }
        .frame(width: width, height: height)
        .aetherLiquidSpring(isPressed: false, isHovered: isHovered && !isDragging)
    }

    private func updateValue(for locationX: CGFloat, totalWidth: CGFloat, thumbWidth: CGFloat) {
        let travelWidth = max(1, totalWidth - thumbWidth)
        let rawFraction = (locationX - thumbWidth * 0.5) / travelWidth
        let clampedFraction = min(max(Double(rawFraction), 0), 1)
        let rawValue = range.lowerBound + clampedFraction * (range.upperBound - range.lowerBound)
        value = clampedAndStepped(rawValue)
    }

    private func clampedAndStepped(_ candidate: Double) -> Double {
        let clamped = min(max(candidate, range.lowerBound), range.upperBound)
        guard let step, step > 0 else { return clamped }
        let steps = ((clamped - range.lowerBound) / step).rounded()
        return min(max(range.lowerBound + steps * step, range.lowerBound), range.upperBound)
    }
}

/// Keeps asynchronous actions visually stable while work is in progress.
/// The action title remains visible, so the control neither collapses to a
/// spinner nor makes people guess which operation is running.
struct AetherProgressButtonLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: Text
    var systemImage: String?
    let isWorking: Bool

    /// Takes an already-localized title. A `LocalizedStringKey` overload
    /// used to sit beside this one, but Swift resolves a bare literal to the
    /// `String` overload, so literal titles silently stayed in English.
    init(
        _ titleString: String,
        systemImage: String? = nil,
        isWorking: Bool
    ) {
        self.title = Text(titleString)
        self.systemImage = systemImage
        self.isWorking = isWorking
    }

    var body: some View {
        let shouldReduceMotion = reduceMotion || AetherVisual.isReduceMotionForced
        HStack(spacing: AetherVisual.s2) {
            if isWorking {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            } else if let systemImage {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
                    .transition(shouldReduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            }
            title
        }
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isWorking)
        .accessibilityElement(children: .combine)
    }
}

/// A number in a gray capsule: sidebar counts and section counts.
struct AetherCountBadge: View {
    let count: Int

    var body: some View {
        Text(verbatim: "\(count)")
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(AetherVisual.secondaryText)
            .padding(.horizontal, AetherVisual.sCompact)
            .padding(.vertical, AetherVisual.sMicro)
            .background(AetherVisual.neutralFill, in: Capsule())
            .aetherNumericValue(count)
    }
}

/// The quiet heading above a group of cards, as in System Settings: the
/// title in secondary semibold, an optional count and optional trailing
/// actions, inset like every other page heading and the Settings forms.
struct AetherSectionHeader<Accessory: View>: View {
    let title: String
    var count: Int?
    /// A quieter clause beside the title ("Checked before every other rule").
    var note: String?
    var help: HelpTopic?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherVisual.s2) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
            if let count {
                AetherCountBadge(count: count)
            }
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(AetherVisual.secondaryText)
            }
            if let help {
                AetherHelpButton(topic: help)
            }
            Spacer(minLength: AetherVisual.s2)
            accessory()
        }
        .padding(.horizontal, AetherVisual.sectionHeaderInset)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }
}

extension AetherSectionHeader where Accessory == EmptyView {
    init(title: String, count: Int? = nil, note: String? = nil, help: HelpTopic? = nil) {
        self.init(title: title, count: count, note: note, help: help) { EmptyView() }
    }
}

/// The one header every sheet uses: a tinted symbol tile, the title, and a
/// single sentence saying what the sheet is for. Sheets used to size their
/// tiles, titles and subtitles independently, so opening two in a row read
/// like two different apps.
struct AetherSheetHeader<Accessory: View>: View {
    let symbol: String
    let title: String
    var subtitle: String?
    /// The colour of what the sheet is about: the same colour its page,
    /// profile kind or Settings pane uses for its tile.
    var tint: Color = .blue
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .center, spacing: AetherVisual.s4) {
            // The same colour tile as the sidebar and rows, larger.
            AetherIconTile(symbol: symbol, color: tint, size: AetherVisual.sheetIconSize)
            VStack(alignment: .leading, spacing: AetherVisual.s1) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(AetherVisual.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: AetherVisual.s2)
            accessory()
        }
    }
}

extension AetherSheetHeader where Accessory == EmptyView {
    init(symbol: String, title: String, subtitle: String? = nil, tint: Color = .blue) {
        self.init(symbol: symbol, title: title, subtitle: subtitle, tint: tint) { EmptyView() }
    }
}

private struct AetherHoverHighlightModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isHovered: Bool
    let cornerRadius: CGFloat
    let hoverColor: Color

    func body(content: Content) -> some View {
        content
            .background(
                isHovered ? hoverColor : Color.clear,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isHovered)
    }
}

extension View {
    /// Every Settings pane and form sheet: sections as cards, the same as
    /// the main window's pages, with an optional large page title.
    func aetherSettingsForm(title: String? = nil, isSheet: Bool = false) -> some View {
        formStyle(AetherGlassFormStyle(title: title, isSheet: isSheet))
    }

    func aetherPanel() -> some View {
        modifier(AetherPanelModifier())
    }

    /// An inline message tinted by its meaning (green done, orange warning,
    /// red failed), drawn the same way wherever one appears.
    func aetherCallout(tint: Color) -> some View {
        background(
            AetherVisual.tintWash(tint),
            in: RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AetherVisual.cardRadius, style: .continuous)
                .strokeBorder(tint.opacity(0.2), lineWidth: 0.5)
        }
    }

    /// The width every small single-purpose sheet takes.
    func aetherSheetFrame() -> some View {
        frame(
            minWidth: AetherVisual.sheetMinWidth,
            idealWidth: AetherVisual.sheetIdealWidth,
            maxWidth: AetherVisual.sheetMaxWidth
        )
    }

    /// The size range every large sheet takes. A split sheet passes a wider
    /// minimum so its sidebar and detail pane both fit.
    func aetherLargeSheetFrame(minWidth: CGFloat = AetherVisual.largeSheetMinWidth) -> some View {
        frame(
            minWidth: minWidth,
            idealWidth: max(minWidth, AetherVisual.largeSheetIdealWidth),
            maxWidth: AetherVisual.largeSheetMaxWidth,
            minHeight: AetherVisual.largeSheetMinHeight,
            idealHeight: AetherVisual.largeSheetIdealHeight,
            maxHeight: AetherVisual.largeSheetMaxHeight
        )
    }

    func aetherHoverHighlight(
        _ isHovered: Bool,
        cornerRadius: CGFloat = AetherVisual.controlRadius,
        hoverColor: Color = AetherVisual.hoverFill
    ) -> some View {
        aetherHoverHighlight(isHovered: isHovered, cornerRadius: cornerRadius, hoverColor: hoverColor)
    }

    func aetherHoverHighlight(
        isHovered: Bool,
        cornerRadius: CGFloat = AetherVisual.controlRadius,
        hoverColor: Color = AetherVisual.hoverFill
    ) -> some View {
        modifier(AetherHoverHighlightModifier(isHovered: isHovered, cornerRadius: cornerRadius, hoverColor: hoverColor))
    }
}

/// Protocol label for a node (SS, VMess, VLESS, Trojan, Hysteria2, ...).
struct AetherProtocolBadge: View {
    let type: String
    var transport: String? = nil
    var canonicalKind: String? = nil

    var body: some View {
        Text(displayLabel)
            .font(.caption2.weight(.semibold).monospaced())
            .lineLimit(1)
            .foregroundStyle(
                badgeColor == .secondary
                    ? AnyShapeStyle(AetherVisual.secondaryText)
                    : AnyShapeStyle(AetherReadableTint(color: badgeColor))
            )
            .padding(.horizontal, AetherVisual.s1)
            .padding(.vertical, AetherVisual.sMicro)
            .background(AetherVisual.tintFill(badgeColor), in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
            .fixedSize()
    }

    private var resolvedKind: String {
        (canonicalKind ?? type).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    private var displayLabel: String {
        guard let transport,
              !transport.isEmpty,
              transport.lowercased() != "tcp",
              !["DIRECT", "REJECT", "REJECT-DROP"].contains(resolvedKind)
        else {
            return displayType
        }
        return "\(displayType) · \(transport.uppercased())"
    }

    private var displayType: String {
        let trimmed = type.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if trimmed.isEmpty { return "PROXY" }
        if trimmed == "HYSTERIA2" { return "HY2" }
        if trimmed == "HYSTERIA" { return "HY1" }
        if trimmed == "SHADOWSOCKS" { return "SS" }
        if trimmed == "SHADOWSOCKSR" { return "SSR" }
        return trimmed
    }

    /// A protocol is not a state, so protocols share one neutral badge and
    /// leave colour to latency and connection state. DIRECT and REJECT are
    /// routing outcomes and keep the same colours the rule targets use.
    private var badgeColor: Color {
        switch resolvedKind {
        case "DIRECT": return .green
        case "REJECT", "REJECT-DROP": return .red
        default: return .secondary
        }
    }
}

/// Connection state dot: steady when connected, a rotating ring while
/// connecting.
public struct AetherStatusBeacon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isConnected: Bool
    let isConnecting: Bool
    let isFailed: Bool
    var size: CGFloat = 10

    public init(isConnected: Bool, isConnecting: Bool = false, isFailed: Bool = false, size: CGFloat = 10) {
        self.isConnected = isConnected
        self.isConnecting = isConnecting
        self.isFailed = isFailed
        self.size = size
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || AetherVisual.isReduceMotionForced
        ZStack {
            if isConnected {
                Circle()
                    .fill(Color.green.opacity(0.22))
                    .frame(width: size * 1.8, height: size * 1.8)
                    .transition(effectiveReduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
            } else if isConnecting {
                // A partial arc, so the rotation is actually visible; a full
                // circle turning in place looks identical to a still one.
                TimelineView(.animation(paused: effectiveReduceMotion)) { context in
                    Circle()
                        .trim(from: 0, to: 0.3)
                        .stroke(Color.orange, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .frame(width: size * 1.8, height: size * 1.8)
                        .rotationEffect(.degrees(angle(at: context.date)))
                }
                .transition(.opacity)
            }

            Circle()
                .fill(statusColor)
                .frame(width: size, height: size)
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .animation(AetherVisual.animation(AetherVisual.gentleSpring, reduceMotion: reduceMotion), value: isConnected)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isConnecting)
        .animation(AetherVisual.animation(AetherVisual.quickFade, reduceMotion: reduceMotion), value: isFailed)
    }

    private func angle(at date: Date) -> Double {
        guard !reduceMotion && !AetherVisual.isReduceMotionForced else { return -90 }
        return date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360
    }

    private var statusColor: Color {
        if isConnected { return .green }
        if isConnecting { return .orange }
        // Red like the menu bar panel and the overview lens, so a failure
        // never reads as a plain "not connected".
        if isFailed { return .red }
        return .secondary.opacity(0.6)
    }
}

/// Region lookup for node names. The matching rules live in
/// `NodeRegion` so they can be unit tested; an unrecognized name yields `nil`
/// rather than a placeholder region.
enum AetherRegionFlag {
    static func region(for name: String) -> NodeRegion? {
        NodeRegion.resolve(from: name)
    }
}

/// The region a node's name states, as a short code such as "SG". Text,
/// not a flag, so it reads the same in every font and on every glass tint.
/// Rows reserve the slot for unrecognised names so the names line up.
struct AetherRegionCode: View {
    let name: String
    var reservesSlot = true

    var body: some View {
        Group {
            if let region = AetherRegionFlag.region(for: name) {
                Text(verbatim: region.code)
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(AetherVisual.secondaryText)
                    .frame(width: 26, height: 18)
                    .background(AetherVisual.neutralFill, in: RoundedRectangle(cornerRadius: AetherVisual.badgeRadius, style: .continuous))
            } else if reservesSlot {
                Color.clear.frame(width: 26, height: 18)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Strict Liquid Glass control height tiers (32 / 40 / 48pt).
enum AetherControlTier: Sendable {
    case compact
    case regular
    case prominent

    var height: CGFloat {
        switch self {
        case .compact: AetherVisual.controlHeightCompact
        case .regular: AetherVisual.controlHeightRegular
        case .prominent: AetherVisual.controlHeightProminent
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .compact: AetherVisual.s3 + AetherVisual.sMicro
        case .regular: AetherVisual.s4
        case .prominent: AetherVisual.s5
        }
    }
}

/// A capsule of system glass with full-contrast text. The menu bar panel
/// never activates the app, and AppKit draws its own buttons there as if
/// disabled; this keeps them reading as live controls.
struct AetherGlassCapsuleButtonStyle: ButtonStyle {
    var tier: AetherControlTier = .compact

    func makeBody(configuration: Configuration) -> some View {
        AetherGlassCapsuleLabel(configuration: configuration, tier: tier)
    }
}

private struct AetherGlassCapsuleLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    let tier: AetherControlTier

    var body: some View {
        let isPressed = isEnabled && configuration.isPressed
        configuration.label
            .font(tier == .prominent ? .body.weight(.medium) : .callout.weight(.medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, tier.horizontalPadding)
            .frame(minHeight: tier.height)
            .contentShape(Capsule())
            .aetherControlGlass(in: Capsule())
            .aetherLiquidSpring(isPressed: isPressed, isHovered: false, tracksHover: false)
            .opacity(isEnabled ? (isPressed ? AetherVisual.glassPressedOpacity : 1) : AetherVisual.disabledControlOpacity)
    }
}

extension ButtonStyle where Self == AetherGlassCapsuleButtonStyle {
    static var aetherGlassCapsule: AetherGlassCapsuleButtonStyle { AetherGlassCapsuleButtonStyle() }
    static func aetherGlassCapsule(tier: AetherControlTier) -> AetherGlassCapsuleButtonStyle {
        AetherGlassCapsuleButtonStyle(tier: tier)
    }
}

/// Translucent `#3291FF` / `#0A84FF` Liquid Glass primary CTA button supporting
/// 32 / 40 / 48pt height tiers and decoupled X/Y liquid spring physics.
struct AetherGlassProminentButtonStyle: ButtonStyle {
    var tier: AetherControlTier = .regular
    var tint: Color = AetherVisual.liquidAccentBlue

    func makeBody(configuration: Configuration) -> some View {
        AetherGlassProminentLabel(configuration: configuration, tier: tier, tint: tint)
    }
}

private struct AetherGlassProminentLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    let tier: AetherControlTier
    let tint: Color

    var body: some View {
        let isPressed = isEnabled && configuration.isPressed
        configuration.label
            .font(tier == .prominent ? .body.weight(.semibold) : .callout.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, tier.horizontalPadding)
            .frame(minHeight: tier.height)
            .contentShape(Capsule())
            .modifier(AetherProminentGlassSurfaceModifier(tint: tint))
            .aetherLiquidSpring(isPressed: isPressed, isHovered: false, tracksHover: false)
            .opacity(isEnabled ? (isPressed ? AetherVisual.prominentGlassPressedOpacity : 1) : AetherVisual.disabledControlOpacity)
    }
}

private struct AetherProminentGlassSurfaceModifier: ViewModifier {
    let tint: Color

    func body(content: Content) -> some View {
        content.aetherControlGlass(in: Capsule(), tint: tint, prominent: true)
    }
}

extension ButtonStyle where Self == AetherGlassProminentButtonStyle {
    static var aetherGlassProminent: AetherGlassProminentButtonStyle { AetherGlassProminentButtonStyle() }
    static func aetherGlassProminent(
        tier: AetherControlTier = .regular,
        tint: Color = AetherVisual.liquidAccentBlue
    ) -> AetherGlassProminentButtonStyle {
        AetherGlassProminentButtonStyle(tier: tier, tint: tint)
    }
}

/// Download and upload over the last 30 seconds.
public struct AetherTrafficMiniGraph: View {
    let downloadSamples: [Double]
    let uploadSamples: [Double]
    let samplePositions: [Double]
    private let directSampleCount: Int
    private let directWindowEnd: Date?
    private let directWindowDuration: TimeInterval
    private let directSampleAt: ((Int) -> (date: Date, download: Double, upload: Double))?
    var height: CGFloat = 46

    public init(downloadSamples: [Double], uploadSamples: [Double], samplePositions: [Double] = [], height: CGFloat = 46) {
        self.downloadSamples = downloadSamples
        self.uploadSamples = uploadSamples
        self.samplePositions = samplePositions
        self.directSampleCount = 0
        self.directWindowEnd = nil
        self.directWindowDuration = 30
        self.directSampleAt = nil
        self.height = height
    }

    init(
        sampleCount: Int,
        windowEnd: Date,
        windowDuration: TimeInterval = 30,
        height: CGFloat = 46,
        sampleAt: @escaping (Int) -> (date: Date, download: Double, upload: Double)
    ) {
        self.downloadSamples = []
        self.uploadSamples = []
        self.samplePositions = []
        self.directSampleCount = sampleCount
        self.directWindowEnd = windowEnd
        self.directWindowDuration = windowDuration
        self.directSampleAt = sampleAt
        self.height = height
    }

    public var body: some View {
        Canvas { context, size in
            let width = size.width
            let actualHeight = size.height
            guard width > 0, actualHeight > 0 else { return }

            let hairlineColor = Color(nsColor: .separatorColor)
            let dashedStyle = StrokeStyle(lineWidth: 0.5, dash: [3, 3])
            for y in [CGFloat(2), actualHeight * 0.5] {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: width, y: y))
                context.stroke(line, with: .color(hairlineColor.opacity(0.65)), style: dashedStyle)
            }
            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: actualHeight - 0.5))
            baseline.addLine(to: CGPoint(x: width, y: actualHeight - 0.5))
            context.stroke(baseline, with: .color(hairlineColor.opacity(0.8)), lineWidth: 0.5)

            if let directSampleAt, let directWindowEnd {
                drawDirectSamples(
                    count: directSampleCount,
                    windowEnd: directWindowEnd,
                    windowDuration: directWindowDuration,
                    sampleAt: directSampleAt,
                    in: &context,
                    width: width,
                    height: actualHeight
                )
                return
            }

            let maxDownload = downloadSamples.max() ?? 0
            let maxUpload = uploadSamples.max() ?? 0
            let maxVal = max(maxDownload, maxUpload, 1024)

            if downloadSamples.count > 1 {
                let downloadPoints = smoothPoints(
                    samples: downloadSamples,
                    width: width,
                    height: actualHeight,
                    maxVal: maxVal
                )
                drawSeries(points: downloadPoints, color: .cyan, fillTopOpacity: 0.24, in: &context, height: actualHeight)
            }

            if uploadSamples.count > 1 {
                let uploadPoints = smoothPoints(
                    samples: uploadSamples,
                    width: width,
                    height: actualHeight,
                    maxVal: maxVal
                )
                drawSeries(points: uploadPoints, color: .purple, fillTopOpacity: 0.18, in: &context, height: actualHeight)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private func drawSeries(
        points: [CGPoint],
        color: Color,
        fillTopOpacity: Double,
        in context: inout GraphicsContext,
        height: CGFloat
    ) {
        guard points.count > 1 else { return }
        let areaPath = smoothWaveformPath(points: points, height: height)
        context.fill(
            areaPath,
            with: .linearGradient(
                Gradient(colors: [color.opacity(fillTopOpacity), color.opacity(0.01)]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: height)
            )
        )
        let strokePath = smoothWaveformLine(points: points)
        context.stroke(
            strokePath,
            with: .color(color),
            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
        )
    }

    private func drawDirectSamples(
        count: Int,
        windowEnd: Date,
        windowDuration: TimeInterval,
        sampleAt: (Int) -> (date: Date, download: Double, upload: Double),
        in context: inout GraphicsContext,
        width: CGFloat,
        height: CGFloat
    ) {
        guard count > 1, windowDuration > 0 else { return }
        var visibleCount = 0
        var maxVal: Double = 1024
        for index in 0..<count {
            let sample = sampleAt(index)
            let age = windowEnd.timeIntervalSince(sample.date)
            guard age >= 0, age <= windowDuration else { continue }
            visibleCount += 1
            if sample.download > maxVal { maxVal = sample.download }
            if sample.upload > maxVal { maxVal = sample.upload }
        }
        guard visibleCount > 1 else { return }

        var downloadPoints: [CGPoint] = []
        var uploadPoints: [CGPoint] = []
        downloadPoints.reserveCapacity(visibleCount + 2)
        uploadPoints.reserveCapacity(visibleCount + 2)

        let usableHeight = height - 6
        var needsSort = false
        var lastX: CGFloat = -1

        for index in 0..<count {
            let sample = sampleAt(index)
            let age = windowEnd.timeIntervalSince(sample.date)
            guard age >= 0, age <= windowDuration else { continue }
            let pos = max(0, min(1, 1 - age / windowDuration))
            let x = max(0, min(width, CGFloat(pos) * width))
            if x < lastX { needsSort = true }
            lastX = x
            let dlY = height - CGFloat(min(sample.download / maxVal, 1.0)) * usableHeight - 3
            let ulY = height - CGFloat(min(sample.upload / maxVal, 1.0)) * usableHeight - 3
            downloadPoints.append(CGPoint(x: x, y: dlY))
            uploadPoints.append(CGPoint(x: x, y: ulY))
        }

        let normalizedDownload = finalizeWaveformPoints(&downloadPoints, width: width, needsSort: needsSort)
        let normalizedUpload = finalizeWaveformPoints(&uploadPoints, width: width, needsSort: needsSort)
        drawSeries(points: normalizedDownload, color: .cyan, fillTopOpacity: 0.24, in: &context, height: height)
        drawSeries(points: normalizedUpload, color: .purple, fillTopOpacity: 0.18, in: &context, height: height)
    }

    private func finalizeWaveformPoints(_ rawPoints: inout [CGPoint], width: CGFloat, needsSort: Bool) -> [CGPoint] {
        guard !rawPoints.isEmpty else { return [] }
        if needsSort {
            rawPoints.sort { $0.x < $1.x }
        }
        var result: [CGPoint] = []
        result.reserveCapacity(rawPoints.count + 2)
        for p in rawPoints {
            if result.isEmpty {
                if p.x > 0 {
                    result.append(CGPoint(x: 0, y: p.y))
                }
                result.append(p)
            } else if let last = result.last, p.x - last.x < 1.0 {
                if result.count == 1 && p.x > 0 {
                    result[0] = CGPoint(x: p.x, y: min(last.y, p.y))
                } else {
                    result[result.count - 1] = CGPoint(x: p.x, y: min(last.y, p.y))
                }
            } else {
                result.append(p)
            }
        }
        if let last = result.last, last.x < width {
            result.append(CGPoint(x: width, y: last.y))
        }
        return result
    }

    fileprivate func smoothPoints(samples: [Double], width: CGFloat, height: CGFloat, maxVal: Double) -> [CGPoint] {
        guard !samples.isEmpty else { return [] }
        let count = samples.count

        var rawPoints: [CGPoint] = []
        rawPoints.reserveCapacity(count)
        let hasPositions = samplePositions.count == count
        let step = count > 1 ? width / CGFloat(count - 1) : width
        var needsSort = false
        var lastX: CGFloat = -1

        for (i, val) in samples.enumerated() {
            let normalizedY = height - CGFloat(min(val / maxVal, 1.0)) * (height - 6) - 3
            let rawX = hasPositions ? CGFloat(samplePositions[i]) * width : CGFloat(i) * step
            let x = max(0, min(width, rawX))
            if x < lastX { needsSort = true }
            lastX = x
            rawPoints.append(CGPoint(x: x, y: normalizedY))
        }

        return finalizeWaveformPoints(&rawPoints, width: width, needsSort: needsSort)
    }

    private func appendSmoothWaveformCurves(to path: inout Path, points: [CGPoint]) {
        guard points.count > 1 else { return }

        for i in 0..<(points.count - 1) {
            let p1 = points[i]
            let p2 = points[i + 1]
            let dx = p2.x - p1.x
            guard dx > 0.001 else {
                path.addLine(to: p2)
                continue
            }

            let s = (p2.y - p1.y) / dx
            let sPrev: CGFloat
            if i > 0 {
                let p0 = points[i - 1]
                let dxPrev = max(0.001, p1.x - p0.x)
                sPrev = (p1.y - p0.y) / dxPrev
            } else {
                sPrev = s
            }

            let sNext: CGFloat
            if i + 2 < points.count {
                let p3 = points[i + 2]
                let dxNext = max(0.001, p3.x - p2.x)
                sNext = (p3.y - p2.y) / dxNext
            } else {
                sNext = 0
            }

            // 单调三次斜率控制：局部极值点切线置平，杜绝过冲与回卷
            let m1: CGFloat
            if sPrev * s <= 0 {
                m1 = 0
            } else {
                let avg = (sPrev + s) * 0.5
                let sign: CGFloat = avg >= 0 ? 1 : -1
                m1 = sign * min(abs(avg), 2 * min(abs(sPrev), abs(s)))
            }

            let m2: CGFloat
            if s * sNext <= 0 {
                m2 = 0
            } else {
                let avg = (s + sNext) * 0.5
                let sign: CGFloat = avg >= 0 ? 1 : -1
                m2 = sign * min(abs(avg), 2 * min(abs(s), abs(sNext)))
            }

            // 控制点 x 严格保证在 p1.x 与 p2.x 之间且单调，绝不发生回环自相交
            let cp1 = CGPoint(
                x: p1.x + dx / 3.0,
                y: p1.y + m1 * (dx / 3.0)
            )
            let cp2 = CGPoint(
                x: p2.x - dx / 3.0,
                y: p2.y - m2 * (dx / 3.0)
            )

            path.addCurve(to: p2, control1: cp1, control2: cp2)
        }
    }

    fileprivate func smoothWaveformPath(points: [CGPoint], height: CGFloat) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }

        path.move(to: CGPoint(x: points[0].x, y: height))
        path.addLine(to: points[0])
        appendSmoothWaveformCurves(to: &path, points: points)
        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: height))
        path.closeSubpath()
        return path
    }

    fileprivate func smoothWaveformLine(points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }

        path.move(to: points[0])
        appendSmoothWaveformCurves(to: &path, points: points)
        return path
    }
}

// MARK: - Glass forms

/// Settings drawn like the rest of the app: each section a caption over a
/// glass card whose rows are divided by inset hairlines. The panes keep
/// ordinary `Form`, `Section`, `Toggle` and `LabeledContent` content.
struct AetherGlassFormStyle: FormStyle {
    var title: String?
    /// Sheets use the dialog margins instead of a page's.
    var isSheet = false

    func makeBody(configuration: Configuration) -> some View {
        ScrollView {
            let stack = VStack(alignment: .leading, spacing: isSheet ? AetherVisual.s4 : AetherVisual.s5) {
                if let title {
                    Text(title)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(sections: configuration.content) { section in
                    AetherGlassFormSection(section: section)
                }
            }
            if isSheet {
                stack.padding(AetherVisual.dialogPadding)
            } else {
                stack.aetherPageContent(.reading)
            }
        }
        .toggleStyle(AetherRowToggleStyle())
        .labeledContentStyle(AetherRowLabeledContentStyle())
    }
}

private struct AetherGlassFormSection: View {
    let section: SectionConfiguration

    var body: some View {
        VStack(alignment: .leading, spacing: AetherVisual.s2) {
            if !section.header.isEmpty {
                HStack(spacing: AetherVisual.s2) {
                    section.header
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AetherVisual.secondaryText)
                .padding(.horizontal, AetherVisual.sectionHeaderInset)
                .accessibilityAddTraits(.isHeader)
            }
            if !section.content.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(section.content) { row in
                        row
                            .frame(maxWidth: .infinity, minHeight: AetherVisual.rowHeight - AetherVisual.s3 * 2, alignment: .leading)
                            .padding(.horizontal, AetherVisual.s4)
                            .padding(.vertical, AetherVisual.s3)
                        if row.id != section.content.last?.id {
                            Divider()
                                .padding(.leading, AetherVisual.s4)
                        }
                    }
                }
                .aetherPanel()
            }
            if !section.footer.isEmpty {
                VStack(alignment: .leading, spacing: AetherVisual.s1) {
                    section.footer
                }
                // 11 pt, not caption: on a 1x display 10 pt strokes never
                // reach their colour and the notes measured under 4.5:1.
                .font(.subheadline)
                .foregroundStyle(AetherVisual.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, AetherVisual.sectionHeaderInset)
            }
        }
    }
}

/// The label leading and a switch trailing, as in System Settings. The
/// accessibility representation keeps it one native switch, so identifiers
/// and VoiceOver land on the control.
struct AetherRowToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration)
    }

    private struct RowBody: View {
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.labelsVisibility) private var labelsVisibility
        let configuration: Configuration

        var body: some View {
            if labelsVisibility != .hidden {
                HStack(spacing: AetherVisual.s3) {
                    configuration.label
                        .foregroundStyle(isEnabled ? AnyShapeStyle(.primary) : AnyShapeStyle(AetherVisual.secondaryText))
                        .opacity(isEnabled ? 1 : 0.5)
                    Spacer(minLength: AetherVisual.s3)
                    Toggle(isOn: configuration.$isOn) { EmptyView() }
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .accessibilityHidden(true)
                }
                // The whole row toggles, so a click on the label works too (and the
                // accessibility element, which spans the row, presses the switch).
                .contentShape(Rectangle())
                .onTapGesture {
                    guard isEnabled else { return }
                    configuration.isOn.toggle()
                }
                .accessibilityRepresentation {
                    // A hidden label becomes the switch's own name instead of a
                    // separate text element it merely points to.
                    Toggle(isOn: configuration.$isOn) { configuration.label }
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            } else {
                Toggle(isOn: configuration.$isOn) { EmptyView() }
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityRepresentation {
                        Toggle(isOn: configuration.$isOn) { configuration.label }
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
            }
        }
    }
}

/// The label leading and the value or control trailing.
struct AetherRowLabeledContentStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: AetherVisual.s3) {
            configuration.label
            Spacer(minLength: AetherVisual.s3)
            configuration.content
                .multilineTextAlignment(.trailing)
        }
    }
}


/// A coloured label that stays readable: system greens, blues and indigos
/// measured 2–3.7:1 on cards, so they move toward black in light mode and
/// toward white in dark mode.
struct AetherReadableTint: ShapeStyle {
    let color: Color

    func resolve(in environment: EnvironmentValues) -> Color {
        let increased = environment.colorSchemeContrast == .increased
        return environment.colorScheme == .dark
            ? color.mix(with: .white, by: increased ? 0.72 : 0.6)
            : color.mix(with: .black, by: increased ? 0.68 : 0.55)
    }
}

struct AetherGlassSpecularStrokeStyle: ShapeStyle {
    private static let darkStandard = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.16), location: 0.0),
            .init(color: Color.white.opacity(0.06), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let darkIncreased = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.34), location: 0.0),
            .init(color: Color.white.opacity(0.16), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let lightStandard = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.88), location: 0.0),
            .init(color: Color.black.opacity(0.06), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let lightIncreased = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.96), location: 0.0),
            .init(color: Color.black.opacity(0.18), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    func resolve(in environment: EnvironmentValues) -> LinearGradient {
        let increased = environment.colorSchemeContrast == .increased
        switch (environment.colorScheme == .dark, increased) {
        case (true, true): return Self.darkIncreased
        case (true, false): return Self.darkStandard
        case (false, true): return Self.lightIncreased
        case (false, false): return Self.lightStandard
        }
    }
}

struct AetherPanelStrokeStyle: ShapeStyle {
    private static let darkStandard = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.14), location: 0.0),
            .init(color: Color.white.opacity(0.08), location: 0.35),
            .init(color: Color.white.opacity(0.055), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let darkIncreased = LinearGradient(
        stops: [
            .init(color: Color.white.opacity(0.30), location: 0.0),
            .init(color: Color.white.opacity(0.22), location: 0.35),
            .init(color: Color.white.opacity(0.18), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let lightStandard = LinearGradient(
        stops: [
            .init(color: Color.primary.opacity(0.06), location: 0.0),
            .init(color: Color.primary.opacity(0.08), location: 0.5),
            .init(color: Color.primary.opacity(0.105), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    private static let lightIncreased = LinearGradient(
        stops: [
            .init(color: Color.primary.opacity(0.18), location: 0.0),
            .init(color: Color.primary.opacity(0.22), location: 0.5),
            .init(color: Color.primary.opacity(0.26), location: 1.0),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    func resolve(in environment: EnvironmentValues) -> LinearGradient {
        resolveGradient(colorScheme: environment.colorScheme, contrast: environment.colorSchemeContrast)
    }

    func resolve(colorScheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        let increased = contrast == .increased
        if colorScheme == .dark {
            return Color.white.opacity(increased ? 0.24 : 0.09)
        }
        return Color.primary.opacity(increased ? 0.22 : 0.08)
    }

    func resolveGradient(colorScheme: ColorScheme, contrast: ColorSchemeContrast) -> LinearGradient {
        let increased = contrast == .increased
        switch (colorScheme == .dark, increased) {
        case (true, true): return Self.darkIncreased
        case (true, false): return Self.darkStandard
        case (false, true): return Self.lightIncreased
        case (false, false): return Self.lightStandard
        }
    }
}

/// A grey resolved from the view's own colour scheme when it renders. A
/// plain colour is never drawn vibrantly, and unlike a dynamic `NSColor`
/// accessibility reports the grey that is on screen even when the app's
/// appearance differs from the system's.
struct AetherTextStyle: ShapeStyle {
    let light: Double
    let dark: Double

    func resolve(in environment: EnvironmentValues) -> Color {
        resolve(colorScheme: environment.colorScheme, contrast: environment.colorSchemeContrast)
    }

    func resolve(colorScheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        let increased = contrast == .increased
        if colorScheme == .dark {
            return Color(white: min(1.0, dark + (increased ? 0.12 : 0.0)))
        }
        return Color(white: max(0.0, light - (increased ? 0.14 : 0.0)))
    }
}
