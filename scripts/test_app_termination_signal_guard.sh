#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP="$ROOT/Sources/AetherRouteApp/AetherRouteApp.swift"
TUNNEL="$ROOT/Sources/AetherRouteApp/TunnelManager.swift"

require_literal() {
  file=$1
  literal=$2
  grep -F "$literal" "$file" >/dev/null || {
    echo "missing application termination guard: $literal" >&2
    exit 1
  }
}

# SIGTERM must be converted into the normal AppKit termination request. That
# path is allowed to defer process exit until NetworkExtension has restored
# system routes and DNS state.
require_literal "$APP" 'Darwin.signal(SIGTERM, SIG_IGN)'
require_literal "$APP" 'DispatchSource.makeSignalSource('
require_literal "$APP" 'signal: SIGTERM'
require_literal "$APP" 'await self?.handleTerminationSignal()'
require_literal "$APP" 'private func handleTerminationSignal() async'
require_literal "$APP" 'await tunnel.disconnectForApplicationTermination()'
require_literal "$APP" 'Darwin.exit(EXIT_SUCCESS)'
awk '/private func handleTerminationSignal\(\) async/,/^    }/' "$APP" | grep -Fq 'resumeAfterCancelledApplicationTermination()' || {
  echo "missing application termination guard: handleTerminationSignal must call resumeAfterCancelledApplicationTermination() when disconnect fails" >&2
  exit 1
}
awk '/func resumeAfterCancelledApplicationTermination\(\)/,/^    }/' "$TUNNEL" | grep -Fq 'syncExternalControllerLifecycle()' || {
  echo "missing application termination guard: resumeAfterCancelledApplicationTermination must restore syncExternalControllerLifecycle()" >&2
  exit 1
}
require_literal "$APP" 'func applicationShouldTerminate('
require_literal "$APP" '.disconnectForApplicationTermination()'
require_literal "$TUNNEL" 'func disconnectForApplicationTermination() async -> Bool'
require_literal "$TUNNEL" 'await setEnabled(false)'
require_literal "$TUNNEL" 'waitForProviderToBecomeInactive('

# SwiftUI quit controls must not call terminate from a main-queue block or a
# main-actor task. While connected the delegate answers .terminateLater, and
# the disconnect that replies is main-actor work queued behind that block, so
# the app would hang in its termination run loop and ignore every later quit.
# (The quit Apple Event handler may call terminate directly: Apple Events are
# dispatched by the event loop, not from the main queue.)
require_literal "$APP" 'enum AppTermination {'
require_literal "$APP" '#selector(NSApplication.terminate(_:))'
if grep -rnE 'DispatchQueue\.main\.async.*terminate\(|Task.*terminate\(|NSApp\.terminate\(nil\)' \
  "$ROOT/Sources/AetherRouteApp" >&2; then
  echo "quit must go through AppTermination.request(), not a main-queue terminate" >&2
  exit 1
fi

UNINSTALL_PERFORMER="$ROOT/Sources/AetherRouteApp/AppUninstallPerformer.swift"
UNINSTALL_VIEW="$ROOT/Sources/AetherRouteApp/AppUninstallView.swift"
if grep -F 'AppTermination.request()' "$UNINSTALL_PERFORMER" >/dev/null; then
  echo "AppUninstallPerformer must exit directly via Darwin.exit(EXIT_SUCCESS), not AppTermination.request() (which re-enters applicationShouldTerminate and hangs on .terminateLater)" >&2
  exit 1
fi
require_literal "$UNINSTALL_PERFORMER" 'AppUninstaller.finalizeUninstall('
require_literal "$UNINSTALL_PERFORMER" 'Darwin.exit(EXIT_SUCCESS)'
require_literal "$UNINSTALL_PERFORMER" 'await tunnel.tearDownForUninstall()'
require_literal "$TUNNEL" 'func tearDownForUninstall() async'
require_literal "$UNINSTALL_VIEW" 'AppUninstallPerformer.removeAppAndTerminate(deletingUserData: deletesUserData)'

echo "application termination signal guard passed"
