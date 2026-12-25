#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/Tests/ShellTelemetryCoalescing/guards.py"

TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-shell-coalescing.XXXXXX")
trap 'find "$TEST_TEMP" -depth -delete 2>/dev/null || true' EXIT HUP INT TERM

swiftc -swift-version 6 -warnings-as-errors -emit-library -emit-module \
  -module-name AetherRouteKit \
  "$ROOT/Sources/AetherRouteKit/NetworkTelemetry.swift" \
  "$ROOT/Sources/AetherRouteKit/TunnelStartupTimingPolicy.swift" \
  "$ROOT/Sources/AetherRouteKit/TelemetryPollingSchedule.swift" \
  -emit-module-path "$TEST_TEMP/AetherRouteKit.swiftmodule" \
  -o "$TEST_TEMP/libAetherRouteKit.dylib"

swiftc -swift-version 6 -warnings-as-errors -parse-as-library \
  -I "$TEST_TEMP" -L "$TEST_TEMP" -lAetherRouteKit \
  -Xlinker -rpath -Xlinker "$TEST_TEMP" \
  "$ROOT/Sources/AetherRouteApp/ConnectionTableItem.swift" \
  "$ROOT/Tests/ShellTelemetryCoalescing/main.swift" \
  -o "$TEST_TEMP/shell-coalescing-tests"

"$TEST_TEMP/shell-coalescing-tests"
