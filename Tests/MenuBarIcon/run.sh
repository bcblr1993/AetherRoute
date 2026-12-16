#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-menubar-icon.XXXXXX")
cleanup() {
  find "$TEST_TEMP" -depth -delete 2>/dev/null || true
  for suite in com.aetherroute.test.menubaricon com.aetherroute.test.menubaricon.sync; do
    defaults delete "$suite" >/dev/null 2>&1 || true
    rm -f "$HOME/Library/Preferences/$suite.plist" 2>/dev/null || true
  done
}
trap cleanup EXIT HUP INT TERM
swiftc -swift-version 6 -warnings-as-errors -parse-as-library \
  "$ROOT/Sources/AetherRouteApp/AppMenuBarIconController.swift" \
  "$ROOT/Tests/MenuBarIcon/main.swift" -o "$TEST_TEMP/test"
"$TEST_TEMP/test"
