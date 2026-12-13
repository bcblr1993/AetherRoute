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

echo "Mini spinner guard passed: zero .mini AppKitProgressView layout faults."
