"""Baseline & regression guards for App Shell, Telemetry Coalescing, and Memory."""
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[2]
app = root / "Sources/AetherRouteApp"
kit = root / "Sources/AetherRouteKit"

failures = []

app_swift = (app / "AetherRouteApp.swift").read_text()
if "NSWindow.allowsAutomaticWindowTabbing = false" not in app_swift:
    failures.append("AetherRouteApp must disable NSWindow.allowsAutomaticWindowTabbing at launch")
if "window.isRestorable = false" not in app_swift:
    failures.append("WindowChromeView must set window.isRestorable = false to prevent 5-minute NSPersistentUIManager memory spikes")
if "window.tabbingMode = .disallowed" not in app_swift:
    failures.append("WindowChromeView must set window.tabbingMode = .disallowed to prevent WindowTab/CoreSpotlight XPC churn")

tunnel_swift = (app / "TunnelManager.swift").read_text()
if "@Published var isRealtimeTelemetryPreferred" in tunnel_swift:
    failures.append("TunnelManager.isRealtimeTelemetryPreferred must not be @Published (invalidates whole ContentView on page switch)")
if "@Published var isBackgroundTelemetryPreferred" in tunnel_swift:
    failures.append("TunnelManager.isBackgroundTelemetryPreferred must not be @Published (invalidates whole ContentView on page switch)")

telemetry_swift = (app / "TunnelManager+Telemetry.swift").read_text()
content_swift = (app / "ContentView.swift").read_text()
if "beginSectionTransition" not in content_swift:
    failures.append("ContentView.selectSection must notify TunnelManager.beginSectionTransition() to coalesce mid-switch telemetry/table updates")
if ".navigationTitle(section.title)" in content_swift:
    failures.append("ContentView.detail must not mutate window.title on every page switch (.navigationTitle(section.title) triggers CoreSpotlight WindowTab indexing)")
if "TelemetrySnapshotProcessor" not in tunnel_swift and "TelemetrySnapshotProcessor" not in telemetry_swift:
    failures.append("Telemetry pipeline must prepare 2,000-flow snapshots off @MainActor via TelemetrySnapshotProcessor")
if "cachedAutomaticGroupNames" not in tunnel_swift and "cachedAutomaticGroupNames" not in telemetry_swift:
    failures.append("publishTelemetry must cache automatic group names instead of rescanning proxyGroups every tick")

profiles_swift = (app / "ProfilesPageView.swift").read_text()
reload_key_block = profiles_swift.split("private struct ExternalProvidersReloadKey: Equatable {")[1].split("}")[0]
if "activeYAML: String?" in reload_key_block:
    failures.append("ProfilesView.ExternalProvidersReloadKey must not retain/compare full activeYAML string")
if "loadedExternalProvidersKey" not in profiles_swift:
    failures.append("ProfilesView must skip redundant loadAllExternalProviders() when revisiting with unchanged profile")
row_task_block = profiles_swift.split(".task(id: ProfileNodeCountCache.key(for: managed)) {")[1].split(".contextMenu {")[0]
if "tunnel.activeProfileSummary" not in row_task_block:
    failures.append("ManagedProfileRow.task must reuse tunnel.activeProfileSummary for active profile instead of re-parsing 10k-rule YAML")

resolved_group_sig = content_swift.split("static func resolvedActiveGroup(")[1].split(") -> ProxyGroupConfigurationSummary?")[0]
if "@autoclosure" not in resolved_group_sig:
    failures.append("OverviewExitDrawerPolicy.resolvedActiveGroup must accept @autoclosure globalGroup to avoid 500-node allocation in Rule mode")

schedule_swift = (kit / "TelemetryPollingSchedule.swift").read_text()
if "public final class SectionTransitionCoalescer" not in schedule_swift:
    failures.append("AetherRouteKit must provide SectionTransitionCoalescer for navigation/table update coalescing")

if failures:
    for item in failures:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1)

print("Shell, telemetry coalescing, and memory guards passed.")
