#!/bin/sh
# Executed inside the test VM after the performance profiles have finished.
set -eu
cd /tmp/aetherroute-ui-tests.performance
home="$PWD/KeyboardFixture"
test ! -e "$home"
mkdir -p "$home/tmp"
pid=""
cleanup() {
  if [ -n "$pid" ] && ps -p "$pid" -o comm= | grep -Fq "$PWD/AetherRoute.app/Contents/MacOS/AetherRoute"; then
    kill -TERM "$pid" 2>/dev/null || true
  fi
  defaults delete com.aetherroute.desktop.ui-review >/dev/null 2>&1 || true
}
trap cleanup EXIT HUP INT TERM
swiftc main.swift -o keyboard-test
open -n -F --stdout "$home/app.log" --stderr "$home/app.log" \
  --env HOME="$home" --env CFFIXED_USER_HOME="$home" --env TMPDIR="$home/tmp" \
  --env AETHERROUTE_UI_TEST_ISOLATED_HOME="$home" --env AETHERROUTE_UI_REVIEW=connected \
  --env AETHERROUTE_UI_REVIEW_PROFILE=large --env AETHERROUTE_UI_REVIEW_LIVE=1 \
  --env AETHERROUTE_UI_REVIEW_LANGUAGE=zh-Hans --env AETHERROUTE_UI_REVIEW_APPEARANCE=light \
  --env AETHERROUTE_UI_REVIEW_WINDOW=1050x700 --env AETHERROUTE_UI_REVIEW_SETTINGS_TAB=- \
  --env AETHERROUTE_UI_REVIEW_SECTION=rules \
  "$PWD/AetherRoute.app" --args -ApplePersistenceIgnoreState YES -SUEnableAutomaticChecks NO
sleep 4
pid=$(pgrep -f '^(/private)?/tmp/aetherroute-ui-tests[.]performance/AetherRoute[.]app/Contents/MacOS/AetherRoute' | head -1)
./keyboard-test "$pid"
