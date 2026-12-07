#!/bin/sh
set -eu

# NaiveProxy, Juicity, and MASQUE loopback interoperability gates.

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
TEST_BIN=${AETHER_TEST_BIN:-$ROOT/clash-lib-tests}
EXPECTED_TEST_SHA256=${AETHER_TEST_SHA256:?set AETHER_TEST_SHA256 to the transferred test artifact checksum}

actual=$(shasum -a 256 "$TEST_BIN" | awk '{print $1}')
if [ "$actual" != "$EXPECTED_TEST_SHA256" ]; then
  echo "checksum mismatch for $TEST_BIN: $actual" >&2
  exit 1
fi

"$TEST_BIN" --nocapture \
  proxy::interop_tests::interoperates_naive_loopback \
  proxy::interop_tests::interoperates_juicity_loopback \
  proxy::interop_tests::interoperates_masque_loopback
