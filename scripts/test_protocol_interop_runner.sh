#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
RUNNER="$ROOT/scripts/test_protocol_interop.sh"

sh -n "$RUNNER"

require_line() {
  grep -F "$1" "$RUNNER" >/dev/null || {
    echo "protocol interop runner is missing required guard: $1" >&2
    exit 1
  }
}

require_line 'SHADOW_TLS_BIN=${SHADOW_TLS_BIN:?set SHADOW_TLS_BIN to shadow-tls 0.2.25 darwin arm64}'
require_line 'EXPECTED_SHADOW_TLS_SHA256=${SHADOW_TLS_SHA256:-a7c39d70cfc5868f654b19766b768518413ac4ffd9532ea8534a36a1d447b5b1}'
require_line 'verify_sha256 "$EXPECTED_SHADOW_TLS_SHA256" "$SHADOW_TLS_BIN"'
require_line '"$SHADOW_TLS_BIN" --version | grep -F "shadow-tls 0.2.25" >/dev/null'
require_line 'RUST_LOG=error "$SHADOW_TLS_BIN" --v3 server \'
require_line '    --listen 127.0.0.1:49021 \'
require_line '    --server 127.0.0.1:49002 \'
require_line '    --tls www.feishu.cn:443 \'
require_line 'lsof -nP -a -p "$SHADOW_TLS_PID" -iTCP:49021 -sTCP:LISTEN'
require_line "grep -Eq '\\*:49021|0\\.0\\.0\\.0:49021|\\[::\\]:49021'"
require_line 'kill "$SHADOW_TLS_PID"'

# The fetch script downloads exactly what the prebuilt runners pin.
FETCH="$ROOT/scripts/fetch_interop_tools.sh"
RUN_ALL="$ROOT/scripts/test_protocol_interop_all.sh"
sh -n "$FETCH"
sh -n "$RUN_ALL"
fetch_pin() {
  value=$(sed -n "s/^$1=//p" "$FETCH")
  test -n "$value" || {
    echo "fetch_interop_tools.sh is missing $1" >&2
    exit 1
  }
  printf '%s\n' "$value"
}
require_pin() {
  grep -F -- "$2" "$1" >/dev/null || {
    echo "$(basename "$1") is missing required value $2" >&2
    exit 1
  }
}
INTEROP="$ROOT/Tests/Interop"
require_pin "$INTEROP/run-prebuilt-matrix.sh" "$(fetch_pin SING_BOX_SHA256)"
require_pin "$INTEROP/run-prebuilt-matrix.sh" "sing-box version $(fetch_pin SING_BOX_VERSION)"
require_pin "$INTEROP/run-prebuilt-matrix.sh" "$(fetch_pin SHADOW_TLS_SHA256)"
require_pin "$INTEROP/run-prebuilt-matrix.sh" "shadow-tls $(fetch_pin SHADOW_TLS_VERSION)"
require_pin "$INTEROP/run-prebuilt-reality.sh" "$(fetch_pin XRAY_SHA256)"
require_pin "$INTEROP/run-prebuilt-reality.sh" "Xray $(fetch_pin XRAY_VERSION)"
require_pin "$INTEROP/run-prebuilt-xhttp.sh" "$(fetch_pin XRAY_SHA256)"
require_pin "$INTEROP/run-prebuilt-xhttp.sh" "Xray $(fetch_pin XRAY_VERSION)"
require_pin "$INTEROP/run-prebuilt-vless-enc.sh" "$(fetch_pin XRAY_SHA256)"
require_pin "$INTEROP/run-prebuilt-vless-enc.sh" "Xray $(fetch_pin XRAY_VERSION)"
require_pin "$INTEROP/run-prebuilt-shadowquic.sh" "$(fetch_pin MIHOMO_SHA256)"
require_pin "$INTEROP/run-prebuilt-shadowquic.sh" "v$(fetch_pin MIHOMO_VERSION).gz"
require_pin "$INTEROP/run-prebuilt-snell.sh" "$(fetch_pin MIHOMO_SHA256)"
require_pin "$INTEROP/run-prebuilt-snell.sh" "v$(fetch_pin MIHOMO_VERSION).gz"
require_pin "$INTEROP/run-prebuilt-tuic-v4.sh" "$(fetch_pin TUIC_V4_SHA256)"
require_pin "$INTEROP/run-prebuilt-tuic-v4.sh" "$(fetch_pin TUIC_V4_VERSION)"
require_pin "$RUN_ALL" "mihomo-darwin-arm64-v$(fetch_pin MIHOMO_VERSION).gz"
require_pin "$RUNNER" "$(fetch_pin SING_BOX_SHA256)"
require_pin "$RUNNER" "$(fetch_pin SHADOW_TLS_SHA256)"


# Keep the entire sing-box matrix outside macOS's default ephemeral range.
python3 - "$ROOT" <<'PYTEST'
from pathlib import Path
import re, sys
root = Path(sys.argv[1])
server = (root / "Tests/Interop/sing-box-server.json.template").read_text()
ports = set(map(int, re.findall(r'"listen_port":\s*(\d+)', server)))
assert len(ports) == 30 and max(ports) < 49152, "matrix listeners must avoid ephemeral ports"
client = (root / "Core/Engine/clash-lib/src/proxy/interop_tests.rs").read_text()
cases = client.split("fn protocol_cases()", 1)[1].split("///", 1)[0]
assert set(map(int, re.findall(r"^    port: (\d+)", cases, re.M))) == ports | {49021}
for name in ("Tests/Interop/run-prebuilt-matrix.sh", "scripts/test_protocol_interop.sh"):
    runner = (root / name).read_text()
    for port in (49000, 49002, 49021):
        assert str(port) in runner, (name, port)
preflight = (root / "scripts/test_protocol_interop_all.sh").read_text()
for protocol in ("TCP", "UDP"):
    ranges = re.search(r"-i" + protocol + r":([0-9,-]+)", preflight).group(1)
    checked = set()
    for item in ranges.split(","):
        bounds = list(map(int, item.split("-")))
        checked.update(range(bounds[0], bounds[-1] + 1))
    assert ports | {49021} <= checked, "preflight misses a matrix port"
PYTEST

# Cargo can emit the unit binary before a different test target fails.
# Exercise the actual build block with that ordering. The stale executable
# must never reach the interop gates.
(
  tmp=$(mktemp -d)
  trap 'rm -f "$tmp/build.log" "$tmp/build.json" "$tmp/build-block.sh"; rmdir "$tmp"' EXIT HUP INT TERM
  OUTPUT=$tmp
  CORE_ROOT=$tmp
  TARGET_DIR=$tmp
  PROFILE=release
  PROFILE_FLAG=--release
  FEATURES=fixture
  cargo() {
    printf '%s\n' '{"profile":{"test":true},"target":{"name":"clash_lib"},"executable":"/usr/bin/true"}'
    return "$cargo_status"
  }
  sed -n '/^echo "Building clash-lib interop tests/,/^TEST_SHA256=/ { /^TEST_SHA256=/!p; }' "$RUN_ALL" > "$tmp/build-block.sh"
  test -s "$tmp/build-block.sh"
  cargo_status=0
  ( . "$tmp/build-block.sh" ) >/dev/null
  cargo_status=101
  if ( . "$tmp/build-block.sh" ) >/dev/null 2>&1; then
    echo "FAIL: failed Cargo build yielded a usable interop binary" >&2
    exit 1
  fi
)

echo "Protocol interoperability runner guards verified"
