#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-live-log-persistence.XXXXXX")
trap 'find "$TEST_TEMP" -depth -delete 2>/dev/null || true' EXIT HUP INT TERM

# Guard checks on host wiring
grep -Fq 'isMainWindowVisible' "$ROOT/Sources/AetherRouteApp/AppWindowManager.swift" || {
  echo "FAIL: AppWindowManager.swift must publish isMainWindowVisible" >&2
  exit 1
}
grep -Fq 'didChangeOcclusionStateNotification' "$ROOT/Sources/AetherRouteApp/AppWindowManager.swift" || {
  echo "FAIL: AppWindowManager.swift must observe NSWindow.didChangeOcclusionStateNotification" >&2
  exit 1
}
grep -Fq 'didHideNotification' "$ROOT/Sources/AetherRouteApp/AppWindowManager.swift" || {
  echo "FAIL: AppWindowManager.swift must observe NSApplication.didHideNotification" >&2
  exit 1
}
grep -Fq 'setWindowVisible' "$ROOT/Sources/AetherRouteApp/LiveLogsPageView.swift" || {
  echo "FAIL: LiveLogsPageView.swift must bind window visibility to LiveLogStore.setWindowVisible" >&2
  exit 1
}
if grep -Fq 'static var cachedExtensionDiagnosticLogURL' "$ROOT/Sources/AetherRouteApp/TunnelManager+Logs.swift"; then
  echo "FAIL: TunnelManager+Logs.swift must cache container URL once instead of recomputing via static var" >&2
  exit 1
fi

swiftc -swift-version 6 -warnings-as-errors -emit-library -emit-module \
  -module-name AetherRouteKit \
  "$ROOT/Sources/AetherRouteKit/LiveLogRingBuffer.swift" \
  "$ROOT/Sources/AetherRouteKit/DiagnosticLogLine.swift" \
  -emit-module-path "$TEST_TEMP/AetherRouteKit.swiftmodule" \
  -o "$TEST_TEMP/libAetherRouteKit.dylib"

swiftc -swift-version 6 -warnings-as-errors -parse-as-library \
  -I "$TEST_TEMP" -L "$TEST_TEMP" -lAetherRouteKit \
  -Xlinker -rpath -Xlinker "$TEST_TEMP" \
  "$ROOT/Sources/AetherRouteApp/LiveLogCursor.swift" \
  "$ROOT/Sources/AetherRouteApp/LiveLogStore.swift" \
  "$ROOT/Sources/AetherRouteApp/ExtensionDiagnosticLogCache.swift" \
  "$ROOT/Tests/LiveLogPersistence/main.swift" \
  -o "$TEST_TEMP/live-log-persistence"

"$TEST_TEMP/live-log-persistence"
