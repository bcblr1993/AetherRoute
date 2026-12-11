import AppKit
import SwiftUI

/// Hosts a detachable, floating utility panel mirroring the menu bar control
/// center so users can pin live traffic, routing, and exit controls on screen
/// without activating or switching away from their current app.
@MainActor
final class DetachedMenuPanelController: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = DetachedMenuPanelController()

    @Published private(set) var isPinned = false
    private var panel: NSPanel?

    override private init() {
        super.init()
    }

    func toggle<Content: View>(@ViewBuilder makeContent: () -> Content) {
        if isPinned {
            close()
        } else {
            present(makeContent: makeContent)
        }
    }

    func present<Content: View>(@ViewBuilder makeContent: () -> Content) {
        let hostingController = NSHostingController(
            rootView: DetachedMenuPanelSurface {
                makeContent()
            }
            .aetherWindowTransparencyRoot()
        )
        let targetPanel: NSPanel
        if let existing = panel {
            targetPanel = existing
        } else {
            let created = NSPanel(
                contentRect: NSRect(
                    x: 0,
                    y: 0,
                    width: AetherVisual.menuBarPopoverWidth,
                    height: AetherVisual.menuNodePaneDefaultHeight
                ),
                styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            created.title = "AetherRoute"
            created.titleVisibility = .hidden
            created.titlebarAppearsTransparent = true
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = true
            created.standardWindowButton(.miniaturizeButton)?.isHidden = true
            created.standardWindowButton(.zoomButton)?.isHidden = true
            created.isFloatingPanel = true
            created.level = .floating
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            created.isMovableByWindowBackground = true
            created.hidesOnDeactivate = false
            created.isReleasedWhenClosed = false
            created.delegate = self
            created.setFrameAutosaveName("AetherRouteDetachedMenuPanel")
            panel = created
            targetPanel = created
        }

        targetPanel.contentViewController = hostingController
        let fitting = hostingController.view.fittingSize
        let width = AetherVisual.menuBarPopoverWidth
        let height = max(AetherVisual.menuNodePaneMinHeight, fitting.height)
        if !targetPanel.frameAutosaveName.isEmpty,
           targetPanel.setFrameUsingName(targetPanel.frameAutosaveName) {
            var frame = targetPanel.frame
            let deltaHeight = height - frame.height
            frame.size = NSSize(width: width, height: height)
            frame.origin.y -= deltaHeight
            targetPanel.setFrame(clampedFrame(frame, on: targetPanel.screen ?? NSScreen.main), display: true)
        } else if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let origin = NSPoint(
                x: visible.maxX - width - AetherVisual.s4,
                y: visible.maxY - height - AetherVisual.s4
            )
            targetPanel.setFrame(
                clampedFrame(NSRect(origin: origin, size: NSSize(width: width, height: height)), on: screen),
                display: true
            )
        }

        AppAppearanceController.shared.apply(to: targetPanel)
        targetPanel.orderFront(nil)
        isPinned = true
    }

    func close() {
        isPinned = false
        guard let panel else { return }
        panel.orderOut(nil)
        panel.contentViewController = nil
    }

    func windowWillClose(_ notification: Notification) {
        guard let closedWindow = notification.object as? NSWindow,
              closedWindow === panel else { return }
        isPinned = false
        panel?.contentViewController = nil
    }

    private func clampedFrame(_ frame: NSRect, on screen: NSScreen?) -> NSRect {
        guard let visible = screen?.visibleFrame else { return frame }
        var adjusted = frame
        adjusted.size.width = min(adjusted.width, visible.width)
        adjusted.size.height = min(adjusted.height, visible.height)
        if adjusted.maxX > visible.maxX {
            adjusted.origin.x = visible.maxX - adjusted.width
        }
        if adjusted.minX < visible.minX {
            adjusted.origin.x = visible.minX
        }
        if adjusted.maxY > visible.maxY {
            adjusted.origin.y = visible.maxY - adjusted.height
        }
        if adjusted.minY < visible.minY {
            adjusted.origin.y = visible.minY
        }
        return adjusted
    }
}

/// Hosts detached popover content inside a cohesive Liquid Glass capsule/panel
/// surface with a clean Reduce Transparency fallback.
private struct DetachedMenuPanelSurface<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.aetherEffectiveWindowTransparency) private var effectiveTransparency
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AetherVisual.compactPanelRadius, style: .continuous)
        let isSolid = reduceTransparency || effectiveTransparency <= 0.001
        content
            .padding(.top, AetherVisual.s5)
            .frame(width: AetherVisual.menuBarPopoverWidth)
            .background {
                if isSolid {
                    shape.fill(AetherVisual.stageCanvasBackground)
                } else {
                    Color.clear
                        .aetherGlass(
                            in: shape,
                            prefersClear: effectiveTransparency >= 0.65,
                            transparency: effectiveTransparency
                        )
                }
            }
            .overlay {
                if isSolid {
                    shape.strokeBorder(
                        AetherVisual.panelStroke,
                        lineWidth: AetherVisual.glassFallbackHairlineWidth
                    )
                } else {
                    shape.strokeBorder(
                        AetherVisual.glassSpecularStroke,
                        lineWidth: AetherVisual.glassFallbackHairlineWidth
                    )
                }
            }
            .clipShape(shape)
    }
}
