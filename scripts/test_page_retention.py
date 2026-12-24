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
require("ContentView", "accessibilityEnabled || voiceOver || switchControl", "NSApp.isFullKeyboardAccessEnabled",
        ".focusEffectDisabled(!nativeControls && !keyboardNavigation)")
require("AetherRouteVisualSystem", ".onChange(of: focused)", ".accessibilityAction { edit() }")
require("AetherSegmentedPicker", ".accessibilityAddTraits(selected ? .isSelected : [])")
print("Retained page identity and hidden work guards passed")
