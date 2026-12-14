#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP="$ROOT/Sources/AetherRouteApp"

# Verify no indeterminate .mini ProgressView() remains in AetherRouteApp.
# On macOS 27, AppKitProgressView at .mini controlSize produces fractional
# fittingSize (~10.496491pt) that violates SwiftUI AppKitPlatformViewHost
# min <= max constraints, spamming os_log_fault and driving ~50% main-thread CPU.
if rg -n -U 'ProgressView\(\)[[:space:]]*\n?[[:space:]]*\.controlSize\(\.mini\)' "$APP" -g '*.swift'; then
  echo "FAIL: Indeterminate ProgressView().controlSize(.mini) is forbidden; use AetherMiniSpinner" >&2
  exit 1
fi

# Verify AetherMiniSpinner exists with integer frame bounds and pauses on reduceMotion + inactive controlActiveState.
VISUAL="$APP/AetherRouteVisualSystem.swift"
grep -Fq 'struct AetherMiniSpinner: View' "$VISUAL" || {
  echo "FAIL: AetherMiniSpinner missing from AetherRouteVisualSystem.swift" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq '.frame(width: size, height: size)' || {
  echo "FAIL: AetherMiniSpinner must declare explicit integer frame bounds" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq 'controlActiveState == .inactive' || {
  echo "FAIL: AetherMiniSpinner must pause animation when controlActiveState == .inactive" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq 'pausesWhenInactive' || {
  echo "FAIL: AetherMiniSpinner must support pausesWhenInactive for non-activating menu/detached panels" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq 'minimumInterval:' || {
  echo "FAIL: AetherMiniSpinner must throttle TimelineView via minimumInterval" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq '.inset(by: lineWidth / 2)' || {
  echo "FAIL: AetherMiniSpinner must inset stroke by lineWidth / 2 to avoid clipping" >&2
  exit 1
}

# Verify P0-1 CPU spin regression guard: OverviewTrafficAreaChart must gate tipPulse on
# controlActiveState == .active && windowManager.isMainWindowVisible && isLive, pass isLive: false
# from LiveTrafficHistoryGraphFrozen, and NEVER attach attentionPulse to the outer chart ZStack.
CONTENT="$APP/ContentView.swift"
awk '/private struct LiveTrafficHistoryGraphFrozen: View/,/^}/' "$CONTENT" | grep -Fq 'isLive: false' || {
  echo "FAIL: LiveTrafficHistoryGraphFrozen must pass isLive: false to OverviewTrafficAreaChart" >&2
  exit 1
}
awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq 'isLive: Bool' || {
  echo "FAIL: OverviewTrafficAreaChart must declare isLive: Bool" >&2
  exit 1
}
awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq 'controlActiveState == .active' || {
  echo "FAIL: OverviewTrafficAreaChart must gate tipPulse on controlActiveState == .active" >&2
  exit 1
}
awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq 'isMainWindowVisible' || {
  echo "FAIL: OverviewTrafficAreaChart must gate tipPulse on windowManager.isMainWindowVisible" >&2
  exit 1
}
if awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq 'attentionPulse'; then
  echo "FAIL: OverviewTrafficAreaChart must NEVER attach attentionPulse to the outer chart ZStack (causes 52% non-frontmost CPU spin)" >&2
  exit 1
fi
awk '/private func liveTipBeacon\(/,/^    }/' "$CONTENT" | grep -Fq 'attentionPulse' || {
  echo "FAIL: OverviewTrafficAreaChart must scope attentionPulse strictly to the inner halo Circle inside liveTipBeacon" >&2
  exit 1
}

# Verify secondary continuous animations pause when inactive/hidden.
awk '/public struct AetherStatusBeacon: View/,/^}/' "$VISUAL" | grep -Fq 'controlActiveState' || {
  echo "FAIL: AetherStatusBeacon must guard TimelineView against inactive state" >&2
  exit 1
}
awk '/struct ConnectionLuminousBar: View/,/^}/' "$VISUAL" | grep -Fq 'controlActiveState' || {
  echo "FAIL: ConnectionLuminousBar must guard repeatForever against inactive/hidden state" >&2
  exit 1
}
awk '/^struct ConnectionMedallion: View/,/^}/' "$CONTENT" | grep -Fq 'controlActiveState' || {
  echo "FAIL: ConnectionMedallion must guard TimelineView against inactive/hidden state" >&2
  exit 1
}

echo "Mini spinner & P0 animation CPU spin guards passed."
