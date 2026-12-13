#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-allow-lan.XXXXXX")
trap 'find "$TEST_TEMP" -depth -delete 2>/dev/null || true' EXIT HUP INT TERM

swiftc -swift-version 6 -warnings-as-errors -parse-as-library \
  "$ROOT/Sources/AetherRouteKit/LocalProxySettings.swift" \
  "$ROOT/Sources/AetherRouteKit/LANAddressResolver.swift" \
  "$ROOT/Sources/AetherRouteApp/LANProxyServer.swift" \
  "$ROOT/Tests/AllowLAN/main.swift" \
  "$ROOT/Tests/AllowLAN/ProductionProxyFixture.swift" \
  -o "$TEST_TEMP/allow-lan-test"

"$TEST_TEMP/allow-lan-test"

PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/Tests/AllowLAN/test_production_proxy.py" "$TEST_TEMP/allow-lan-test"

# Host wiring regression guards (MITM /ca.crt provider & TUN reconnect port race)
grep -Fq 'LANProxyServerController.shared.caCertificateProvider =' "$ROOT/Sources/AetherRouteApp/TunnelManager.swift" || {
  echo "FAIL: TunnelManager.swift must wire LANProxyServerController.shared.caCertificateProvider" >&2
  exit 1
}
grep -Fq 'isTunnelConnected: isConnected && !needsTUNReconnect' "$ROOT/Sources/AetherRouteApp/TunnelManager+ProviderManagement.swift" || {
  echo "FAIL: updateLocalProxySettings must keep host LAN listener stopped while needsTUNReconnect is true" >&2
  exit 1
}
