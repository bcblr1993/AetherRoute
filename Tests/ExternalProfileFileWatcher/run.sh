#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-ext-watcher.XXXXXX")
trap 'find "$TEST_TEMP" -depth -delete 2>/dev/null || true' EXIT HUP INT TERM

swiftc -swift-version 6 -warnings-as-errors -parse-as-library \
  "$ROOT/Sources/AetherRouteApp/ExternalProfileFileWatcher.swift" \
  "$ROOT/Tests/ExternalProfileFileWatcher/main.swift" \
  -o "$TEST_TEMP/ext-watcher-test"

"$TEST_TEMP/ext-watcher-test"
