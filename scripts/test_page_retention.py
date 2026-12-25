"""Guard bounded page identities and the lifecycle of offscreen work."""
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "Sources/AetherRouteApp"
def require(file, *fragments):
    source = (root / (file + ".swift")).read_text()
    for fragment in fragments:
        if fragment not in source:
            raise SystemExit(f"{file}: missing page lifecycle guard {fragment}")

require("ContentView", "ForEach(AppSection.allCases)", "visitedSections.insert(",
        ".allowsHitTesting(active)", ".disabled(!active)", ".accessibilityHidden(!active)",
        r".environment(\.aetherPageActive, active)")
require("LiveLogsPageView", "isMainWindowVisible && pageActive")
require("FeatureViews", "guard pageActive else")
require("DNSPageView", "if pageActive { startTailscalePathMonitor() }", "stopTailscalePathMonitor()")
require("RulesPageView", "if !active { finishRuleEditing() }")
require("ConnectionsPageView", "guard pageActive else { return }", "if active { refreshRows() }")
require("ProxiesPageView", "if !active { stopLatencyTasks() }", "guard pageActive else { return }")
require("ProfilesPageView", "pageActive ? externalProvidersReloadKey : nil")
require("ContentView", "pageActive ? exitRefreshTaskID : nil")
require("ContentView", "accessibilityEnabled || voiceOver || switchControl", "NSApp.isFullKeyboardAccessEnabled")
require("AetherRouteVisualSystem", ".onChange(of: focused)", ".accessibilityAction { edit() }")
for name in ("RulesPageView", "DNSPageView", "LiveLogsPageView"):
    require(name, "PageSegmentPicker(")
require("AetherSegmentedPicker", ".accessibilityAddTraits(selected ? .isSelected : [])", "if !deferred {", "AetherSegmentedPicker(")
require("ContentView", ".focusEffectDisabled(!nativeControls && !keyboardNavigation)")
require("AetherRouteApp", "NotificationCenter.default.post(name: .pageKeyboardNavigation")

connections = (root / "ConnectionsPageView.swift").read_text().split("private struct ConnectionsListSection: View {")[1].split("private struct SessionBar: View")[0]
if "@ObservedObject var telemetry" in connections:
    raise SystemExit("Hidden connection table still observes each telemetry tick")
require("ConnectionsPageView", ".modifier(ConnectionRowsObserver(", "paused: !pageActive || drafts.pausedConnections != nil",
        ".onChange(of: telemetry.snapshotRevision)", ".onChange(of: telemetry.recentlyClosed.connections)")
require("RulesPageView", "LazyVStack(alignment: .leading, spacing: AetherVisual.sectionSpacing + AetherVisual.s1)")
require("AetherRouteApp", "window.addTitlebarAccessoryViewController(", "toolbar.isVisible = false", "toggle-page-sidebar")
print("Retained page identity and hidden work guards passed")
