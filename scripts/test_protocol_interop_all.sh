#!/bin/sh
# Builds the engine's interoperability test binary and runs every protocol
# interop gate against real third-party servers on loopback: the sing-box
# matrix (24 cases), VLESS REALITY (Xray), WireGuard (wireguard-go), ShadowQUIC
# (Mihomo) and SSH (OpenSSH). Each gate runs even if an earlier one fails; the
# summary and per-gate logs land in the output directory.
#
# Usage: test_protocol_interop_all.sh [/absolute/output-directory]
# Tools come from scripts/fetch_interop_tools.sh (AETHER_INTEROP_TOOLS to use
# another directory). The engine is built optimized like the shipped one;
# AETHER_INTEROP_PROFILE=debug builds faster for local iteration. The
# runners' own knobs (AETHER_INTEROP_CYCLES, AETHER_INTEROP_IDLE_SECS,
# AETHER_INTEROP_CASES) pass through.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
CORE_ROOT=${AETHER_CORE_ROOT:-"$ROOT/Core/Engine"}
TOOLS=${AETHER_INTEROP_TOOLS:-"$ROOT/build/interop-tools"}
TARGET_DIR=${AETHER_INTEROP_TARGET_DIR:-"$ROOT/build/interop-target"}
OUTPUT=${1:-"$ROOT/outputs/interop-$(date -u +%Y%m%dT%H%M%SZ)"}
FEATURES=aether-tuic,aws-lc-rs,shadowquic,shadowsocks,ssh,tun,wireguard,zero_copy

case $OUTPUT in
  /*) ;;
  *)
    echo "output directory must be absolute: $OUTPUT" >&2
    exit 1
    ;;
esac
for tool in sing-box shadow-tls xray wireguard-go-loopback-server \
  mihomo-darwin-arm64-v1.19.29.gz tuic-server-v4; do
  if [ ! -f "$TOOLS/$tool" ]; then
    echo "missing $TOOLS/$tool; run scripts/fetch_interop_tools.sh first" >&2
    exit 1
  fi
done
for command in cargo jq lsof shasum; do
  if ! command -v "$command" >/dev/null 2>&1; then
    echo "protocol interop requires $command" >&2
    exit 1
  fi
done

# Every server binds a fixed loopback port; a leftover process would make a
# gate test the wrong server or fail for an unrelated reason. Ignore unrelated
# non-loopback interface ephemeral sockets (e.g. link-local IPv6 fe80::).
busy=$(lsof -nP -iTCP:49000-49019,49021-49023,49051-49052,49110-49115,59020,59024-59042 -sTCP:LISTEN 2>/dev/null | tail -n +2 | grep -E '(127\.0\.0\.1|\*|0\.0\.0\.0|\[::1\]|\[::\]):' || true)
busy_udp=$(lsof -nP -iUDP:49000-49019,49021-49023,49051-49052,49110-49115,59020,59024-59042 2>/dev/null | tail -n +2 | grep -E '(127\.0\.0\.1|\*|0\.0\.0\.0|\[::1\]|\[::\]):' || true)
if [ -n "$busy$busy_udp" ]; then
  echo "interop ports 49000-49019,49021-49023,49051-49052,49110-49115,59020,59024-59042 are in use:" >&2
  printf '%s\n%s\n' "$busy" "$busy_udp" >&2
  exit 1
fi

mkdir -p "$OUTPUT"
PROFILE=${AETHER_INTEROP_PROFILE:-release}
case $PROFILE in
  release) PROFILE_FLAG=--release ;;
  debug) PROFILE_FLAG= ;;
  *)
    echo "AETHER_INTEROP_PROFILE must be release or debug" >&2
    exit 1
    ;;
esac

echo "Building clash-lib interop tests ($PROFILE)"
if ! (
  cd "$CORE_ROOT" || exit 1
  CARGO_TARGET_DIR="$TARGET_DIR" cargo test --locked -p clash-lib $PROFILE_FLAG \
    --no-default-features --features "$FEATURES" --no-run \
    --message-format=json >"$OUTPUT/build.json" 2>"$OUTPUT/build.log"
); then
  jq -r 'select(.reason == "compiler-message") | .message.rendered // empty' \
    "$OUTPUT/build.json" >>"$OUTPUT/build.log" || true
  tail -n 40 "$OUTPUT/build.log" >&2
  echo "Cargo failed to build all interop test targets" >&2
  exit 1
fi
TEST_BIN=$(jq -r 'select(.profile.test == true and .target.name == "clash_lib")
  | .executable' "$OUTPUT/build.json" | tail -n 1)
rm -f "$OUTPUT/build.json"
if [ -z "$TEST_BIN" ] || [ ! -x "$TEST_BIN" ]; then
  tail -n 40 "$OUTPUT/build.log" >&2
  echo "clash-lib interop test binary did not build" >&2
  exit 1
fi
TEST_SHA256=$(shasum -a 256 "$TEST_BIN" | awk '{print $1}')
CORE_COMMIT=$(git -C "$CORE_ROOT" rev-parse HEAD)
CORE_DIRTY=$(git -C "$CORE_ROOT" status --porcelain | wc -l | tr -d ' ')

SUMMARY="$OUTPUT/summary.txt"
{
  echo "core commit: $CORE_COMMIT (uncommitted files: $CORE_DIRTY)"
  echo "profile: $PROFILE"
  echo "test binary sha256: $TEST_SHA256"
} >"$SUMMARY"

failures=0
run_gate() {
  name=$1
  shift
  echo "Running $name"
  started=$(date +%s)
  if env AETHER_TEST_BIN="$TEST_BIN" AETHER_TEST_SHA256="$TEST_SHA256" "$@" \
    >"$OUTPUT/$name.log" 2>&1; then
    result=PASS
  else
    result=FAIL
    failures=$((failures + 1))
  fi
  line="$result $name ($(( $(date +%s) - started ))s)"
  echo "$line"
  echo "$line" >>"$SUMMARY"
}

run_gate matrix \
  SING_BOX_BIN="$TOOLS/sing-box" SHADOW_TLS_BIN="$TOOLS/shadow-tls" \
  sh "$ROOT/Tests/Interop/run-prebuilt-matrix.sh"
run_gate reality \
  XRAY_BIN="$TOOLS/xray" \
  sh "$ROOT/Tests/Interop/run-prebuilt-reality.sh"
run_gate wireguard \
  WIREGUARD_GO_BIN="$TOOLS/wireguard-go-loopback-server" \
  WIREGUARD_GO_SHA256="$(shasum -a 256 "$TOOLS/wireguard-go-loopback-server" | awk '{print $1}')" \
  sh "$ROOT/Tests/Interop/run-prebuilt-wireguard.sh"
run_gate shadowquic \
  MIHOMO_ARCHIVE="$TOOLS/mihomo-darwin-arm64-v1.19.29.gz" \
  sh "$ROOT/Tests/Interop/run-prebuilt-shadowquic.sh"
run_gate ssh \
  sh "$ROOT/Tests/Interop/test-openssh.sh"
run_gate xhttp \
  XRAY_BIN="$TOOLS/xray" \
  sh "$ROOT/Tests/Interop/run-prebuilt-xhttp.sh"
run_gate vless-enc \
  XRAY_BIN="$TOOLS/xray" \
  sh "$ROOT/Tests/Interop/run-prebuilt-vless-enc.sh"
run_gate ssr \
  SSR_ARCHIVE="$TOOLS/shadowsocksr-b365980a82d7309f4ed368c6bd958ee080cdd37b.tar.gz" \
  sh "$ROOT/Tests/Interop/run-prebuilt-ssr.sh"
run_gate tuic-v4 \
  TUIC_V4_BIN="$TOOLS/tuic-server-v4" \
  sh "$ROOT/Tests/Interop/run-prebuilt-tuic-v4.sh"
run_gate snell \
  MIHOMO_ARCHIVE="$TOOLS/mihomo-darwin-arm64-v1.19.29.gz" \
  sh "$ROOT/Tests/Interop/run-prebuilt-snell.sh"
run_gate mieru \
  MIHOMO_ARCHIVE="$TOOLS/mihomo-darwin-arm64-v1.19.29.gz" \
  sh "$ROOT/Tests/Interop/run-prebuilt-mieru.sh"
run_gate phase3-protocols \
  sh "$ROOT/Tests/Interop/run-prebuilt-phase3-protocols.sh"

passed_cases=$(grep -c "interoperability and network reset passed" \
  "$OUTPUT/matrix.log" || true)
rejected=$(grep -c "rejects an untrusted certificate" "$OUTPUT/matrix.log" || true)
echo "matrix: $passed_cases case passes, $rejected certificate rejections" >>"$SUMMARY"

echo
cat "$SUMMARY"
if [ "$failures" -ne 0 ]; then
  echo "$failures protocol interop gate(s) failed; logs in $OUTPUT" >&2
  exit 1
fi
echo "All protocol interop gates passed; logs in $OUTPUT"
