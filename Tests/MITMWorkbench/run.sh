#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-mitm-workbench.XXXXXX")
trap 'find "$TEST_TEMP" -depth -delete 2>/dev/null || true' EXIT HUP INT TERM

# Guard checks on truthful MITM Watchpoints UX, JSON memoization, static DateFormatter, and QR caching
WORKBENCH_VIEW="$ROOT/Sources/AetherRouteApp/MITMHTTPWorkbenchSheet.swift"
RULES_VIEW="$ROOT/Sources/AetherRouteApp/MITMRulesSheet.swift"
CERT_VIEW="$ROOT/Sources/AetherRouteApp/MITMCertificateOnboardingSheet.swift"

if grep -Fq 'Live Interception Breakpoints' "$RULES_VIEW"; then
  echo "FAIL: MITMRulesSheet must not use misleading 'Live Interception Breakpoints' copy" >&2
  exit 1
fi
if grep -Fq 'Released breakpoint %@.' "$WORKBENCH_VIEW"; then
  echo "FAIL: MITMHTTPWorkbenchSheet must not use misleading 'Released breakpoint' copy" >&2
  exit 1
fi
if grep -Fq 'No Paused Breakpoints' "$WORKBENCH_VIEW"; then
  echo "FAIL: MITMHTTPWorkbenchSheet must not use misleading 'No Paused Breakpoints' copy" >&2
  exit 1
fi
if grep -Fq 'date.formatted(date: .omitted, time: .standard)' "$WORKBENCH_VIEW"; then
  echo "FAIL: MITMHTTPWorkbenchSheet must use a cached DateFormatter instead of Date.formatted inside ForEach" >&2
  exit 1
fi
grep -Fq 'private var qrImage: NSImage?' "$CERT_VIEW" || {
  echo "FAIL: MITMCertificateOnboardingSheet must cache qrImage in @State" >&2
  exit 1
}
grep -Fq 'static let qrCIContext' "$CERT_VIEW" || {
  echo "FAIL: MITMCertificateOnboardingSheet must reuse a shared static CIContext" >&2
  exit 1
}
if awk '/private static func makeQRCodeImage/,/^    }/' "$CERT_VIEW" | grep -Fq 'CIContext()'; then
  echo "FAIL: MITMCertificateOnboardingSheet must not allocate CIContext() per render" >&2
  exit 1
fi

# Verify P1-4 App half: syncMITMConfigToProvider builds corePayloadData inside Task.detached, never on @MainActor
TUNNEL_MITM="$ROOT/Sources/AetherRouteApp/TunnelManager+MITM.swift"
if ! awk '/func syncMITMConfigToProvider\(/,/^\    }/' "$TUNNEL_MITM" \
  | awk '/Task\.detached/,/}\.value/' \
  | grep -Fq 'config.corePayloadData('; then
  echo "FAIL: TunnelManager+MITM.swift must run config.corePayloadData(...) inside Task.detached off @MainActor" >&2
  exit 1
fi
if awk '/func syncMITMConfigToProvider\(/,/^\    }/' "$TUNNEL_MITM" \
  | awk '/}\.value/,0' \
  | grep -Fq 'corePayloadData('; then
  echo "FAIL: TunnelManager+MITM.swift must not call corePayloadData(...) on @MainActor after Task.detached" >&2
  exit 1
fi

swiftc -swift-version 6 -warnings-as-errors -emit-library -emit-module \
  -module-name AetherRouteKit \
  "$ROOT/Sources/AetherRouteKit/MITMConfiguration.swift" \
  -emit-module-path "$TEST_TEMP/AetherRouteKit.swiftmodule" \
  -o "$TEST_TEMP/libAetherRouteKit.dylib"

swiftc -swift-version 6 -warnings-as-errors -parse-as-library \
  -I "$TEST_TEMP" -L "$TEST_TEMP" -lAetherRouteKit \
  -Xlinker -rpath -Xlinker "$TEST_TEMP" \
  "$ROOT/Sources/AetherRouteApp/MITMWorkbenchController.swift" \
  "$ROOT/Tests/MITMWorkbench/main.swift" \
  -o "$TEST_TEMP/mitm-workbench-tests"

"$TEST_TEMP/mitm-workbench-tests"
