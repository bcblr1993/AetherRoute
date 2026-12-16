#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP="$ROOT/Sources/AetherRouteApp"

# Verify no indeterminate .mini ProgressView() remains in AetherRouteApp.
# On macOS 27, AppKitProgressView at .mini controlSize produces fractional
# fittingSize (~10.496491pt) that violates SwiftUI AppKitPlatformViewHost
# min <= max constraints, spamming os_log_fault and driving ~50% main-thread CPU.
if rg -n -U 'ProgressView\(\)[[:space:]]*\n?[[:space:]]*\.controlSize\(\.mini\)' "$APP" -g '*.swift'; then
  echo "FAIL: Indeterminate ProgressView().controlSize(.mini) is forbidden; use AetherMiniSpinner" >&2
  exit 1
fi

# Verify AetherMiniSpinner exists with integer frame bounds and pauses on reduceMotion + inactive controlActiveState.
VISUAL="$APP/AetherRouteVisualSystem.swift"
grep -Fq 'struct AetherMiniSpinner: View' "$VISUAL" || {
  echo "FAIL: AetherMiniSpinner missing from AetherRouteVisualSystem.swift" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq '.frame(width: size, height: size)' || {
  echo "FAIL: AetherMiniSpinner must declare explicit integer frame bounds" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq 'controlActiveState == .inactive' || {
  echo "FAIL: AetherMiniSpinner must pause animation when controlActiveState == .inactive" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq 'pausesWhenInactive' || {
  echo "FAIL: AetherMiniSpinner must support pausesWhenInactive for non-activating menu/detached panels" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq 'minimumInterval:' || {
  echo "FAIL: AetherMiniSpinner must throttle TimelineView via minimumInterval" >&2
  exit 1
}
awk '/struct AetherMiniSpinner: View/,/^}/' "$VISUAL" | grep -Fq '.inset(by: lineWidth / 2)' || {
  echo "FAIL: AetherMiniSpinner must inset stroke by lineWidth / 2 to avoid clipping" >&2
  exit 1
}

# Verify P0-1 CPU spin & P2-6 animation freeze regression guards:
# - OverviewTrafficAreaChart must gate tipPulse on controlActiveState != .inactive && isMainWindowVisible && isLive,
#   pass isLive: false from LiveTrafficHistoryGraphFrozen, and NEVER attach attentionPulse to the outer chart ZStack.
# - `controlActiveState == .active` is FORBIDDEN anywhere in AetherRouteApp (macOS focused windows are `.key`, not `.active`).
if rg -n 'controlActiveState[[:space:]]*==[[:space:]]*\.active\b' "$APP" -g '*.swift'; then
  echo "FAIL: controlActiveState == .active freezes animations on focused .key windows; use controlActiveState != .inactive" >&2
  exit 1
fi

CONTENT="$APP/ContentView.swift"
APP_FILE="$APP/AetherRouteApp.swift"
WINDOW_MGR="$APP/AppWindowManager.swift"
LIVE_LOGS="$APP/LiveLogsPageView.swift"

awk '/private struct LiveTrafficHistoryGraphFrozen: View/,/^}/' "$CONTENT" | grep -Fq 'isLive: false' || {
  echo "FAIL: LiveTrafficHistoryGraphFrozen must pass isLive: false to OverviewTrafficAreaChart" >&2
  exit 1
}
awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq 'isLive: Bool' || {
  echo "FAIL: OverviewTrafficAreaChart must declare isLive: Bool" >&2
  exit 1
}
awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq 'controlActiveState != .inactive' || {
  echo "FAIL: OverviewTrafficAreaChart must gate tipPulse on controlActiveState != .inactive" >&2
  exit 1
}
awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq 'isMainWindowVisible' || {
  echo "FAIL: OverviewTrafficAreaChart must gate tipPulse on isMainWindowVisible" >&2
  exit 1
}
if awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq 'attentionPulse'; then
  echo "FAIL: OverviewTrafficAreaChart must NEVER attach attentionPulse to the outer chart ZStack (causes 52% non-frontmost CPU spin)" >&2
  exit 1
fi
awk '/private func liveTipBeacon\(/,/^    }/' "$CONTENT" | grep -Fq 'attentionPulse' || {
  echo "FAIL: OverviewTrafficAreaChart must scope attentionPulse strictly to the inner halo Circle inside liveTipBeacon" >&2
  exit 1
}

# Verify secondary continuous animations pause when inactive/hidden.
awk '/public struct AetherStatusBeacon: View/,/^}/' "$VISUAL" | grep -Fq 'controlActiveState' || {
  echo "FAIL: AetherStatusBeacon must guard TimelineView against inactive state" >&2
  exit 1
}
awk '/struct ConnectionLuminousBar: View/,/^}/' "$VISUAL" | grep -Fq 'controlActiveState != .inactive' || {
  echo "FAIL: ConnectionLuminousBar must guard repeatForever with controlActiveState != .inactive" >&2
  exit 1
}
awk '/^struct ConnectionMedallion: View/,/^}/' "$CONTENT" | grep -Fq 'controlActiveState' || {
  echo "FAIL: ConnectionMedallion must guard TimelineView against inactive/hidden state" >&2
  exit 1
}

# Verify P2-5 SwiftUI "Publishing changes from within view updates" guards:
# (a) WindowChromeView must NOT synchronously call registerMainWindow in update() or viewDidMoveToWindow()
if awk '/func update\(title:/,/^    }/' "$APP_FILE" | grep -Fq 'registerMainWindow('; then
  echo "FAIL: WindowChromeView.update must defer AppWindowManager.shared.registerMainWindow onto DispatchQueue.main.async" >&2
  exit 1
fi
if awk '/override func viewDidMoveToWindow\(\)/,/^    }/' "$APP_FILE" | grep -Fq 'registerMainWindow('; then
  echo "FAIL: WindowChromeView.viewDidMoveToWindow must defer AppWindowManager.shared.registerMainWindow onto DispatchQueue.main.async" >&2
  exit 1
fi
awk '/final class WindowChromeView: NSView/,/^}/' "$APP_FILE" | grep -Fq 'DispatchQueue.main.async' || {
  echo "FAIL: WindowChromeView must defer registerMainWindow using DispatchQueue.main.async" >&2
  exit 1
}

# (b) AppWindowManager.shared is observed ONLY at ContentView root and propagated via @Environment(\.aetherMainWindowVisible)
grep -Fq 'var aetherMainWindowVisible: Bool' "$WINDOW_MGR" || {
  echo "FAIL: AppWindowManager.swift must define EnvironmentValues.aetherMainWindowVisible" >&2
  exit 1
}
grep -Fq '.environment(\.aetherMainWindowVisible, windowManager.isMainWindowVisible)' "$CONTENT" || {
  echo "FAIL: ContentView must inject .environment(\\.aetherMainWindowVisible, windowManager.isMainWindowVisible)" >&2
  exit 1
}
if awk '/^struct ConnectionMedallion: View/,/^}/' "$CONTENT" | grep -Fq 'AppWindowManager.shared'; then
  echo "FAIL: ConnectionMedallion must use @Environment(\\.aetherMainWindowVisible), not @ObservedObject AppWindowManager.shared" >&2
  exit 1
fi
if awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq 'AppWindowManager.shared'; then
  echo "FAIL: OverviewTrafficAreaChart must use @Environment(\\.aetherMainWindowVisible), not @ObservedObject AppWindowManager.shared" >&2
  exit 1
fi
if grep -Fq 'AppWindowManager.shared' "$LIVE_LOGS"; then
  echo "FAIL: LiveLogsPageView must use @Environment(\\.aetherMainWindowVisible), not @ObservedObject AppWindowManager.shared" >&2
  exit 1
fi
awk '/^struct ConnectionMedallion: View/,/^}/' "$CONTENT" | grep -Fq '@Environment(\.aetherMainWindowVisible)' || {
  echo "FAIL: ConnectionMedallion must read @Environment(\\.aetherMainWindowVisible)" >&2
  exit 1
}
awk '/private struct OverviewTrafficAreaChart: View/,/private func scaleTickOverlay/' "$CONTENT" | grep -Fq '@Environment(\.aetherMainWindowVisible)' || {
  echo "FAIL: OverviewTrafficAreaChart must read @Environment(\\.aetherMainWindowVisible)" >&2
  exit 1
}

# (d) v3.9.4 guards:
# - AppWindowManager.pendingSettingsTab must NOT be @Published (otherwise SettingsView.init -> consumePendingSettingsTab
#   publishes objectWillChange synchronously during App.body view updates).
# - MenuBarVisibilityTrackerView.notifyVisibility must defer asynchronously onto DispatchQueue.main.async.
# - AetherWindowFrostedBackdropView and AetherAtmosphere* views must honor aetherMainWindowVisible to stop off-screen compositing.
# - TransparentProxyProvider & PacketTunnelProvider must gate path/recovery during sleep via providerSleeping.
if grep -Eq '@Published[[:space:]].*var pendingSettingsTab' "$WINDOW_MGR"; then
  echo "FAIL: AppWindowManager.pendingSettingsTab must not be @Published (triggers Publishing changes from within view updates)" >&2
  exit 1
fi
awk '/private final class MenuBarVisibilityTrackerView: NSView/,/^}/' "$APP_FILE" | grep -Fq 'DispatchQueue.main.async' || {
  echo "FAIL: MenuBarVisibilityTrackerView.viewDidMoveToWindow must defer initial visibility check on DispatchQueue.main.async" >&2
  exit 1
}
awk '/struct AetherWindowFrostedBackdropView: View/,/^}/' "$VISUAL" | grep -Fq '@Environment(\.aetherMainWindowVisible)' || {
  echo "FAIL: AetherWindowFrostedBackdropView must read @Environment(\\.aetherMainWindowVisible) to pause behind-window compositing when hidden" >&2
  exit 1
}
ATMO="$APP/AetherAtmosphereView.swift"
awk '/struct AetherAtmosphereBackdropView: View/,/^}/' "$ATMO" | grep -Fq '@Environment(\.aetherMainWindowVisible)' || {
  echo "FAIL: AetherAtmosphereBackdropView must pause when !isMainWindowVisible" >&2
  exit 1
}
awk '/struct AetherAtmosphereGroundView: View/,/^}/' "$ATMO" | grep -Fq '@Environment(\.aetherMainWindowVisible)' || {
  echo "FAIL: AetherAtmosphereGroundView must pause when !isMainWindowVisible" >&2
  exit 1
}
awk '/struct AetherHeroTopSnowRidgeView: View/,/^}/' "$ATMO" | grep -Fq '@Environment(\.aetherMainWindowVisible)' || {
  echo "FAIL: AetherHeroTopSnowRidgeView must pause when !isMainWindowVisible" >&2
  exit 1
}
grep -Fq 'providerSleeping' "$ROOT/Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift" || {
  echo "FAIL: TransparentProxyProvider must gate path/recovery triggers with providerSleeping during sleep/DarkWake" >&2
  exit 1
}
grep -Fq 'providerSleeping' "$ROOT/Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift" || {
  echo "FAIL: PacketTunnelProvider must gate path/recovery triggers with providerSleeping during sleep/DarkWake" >&2
  exit 1
}
if awk '/struct AetherRouteApp: App/,/^}/' "$APP_FILE" | grep -Eq '@StateObject[[:space:]]+private[[:space:]]+var[[:space:]]+tunnel:'; then
  echo "FAIL: AetherRouteApp must not subscribe directly to TunnelManager via @StateObject (causes global scene fan-out on every telemetry/subscription tick)" >&2
  exit 1
fi

# (c) Runtime regression check for EnvironmentValues.aetherMainWindowVisible and deferred registration
GUARD_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-spinner-guard.XXXXXX")
trap 'find "$GUARD_TEMP" -depth -delete 2>/dev/null || true' EXIT HUP INT TERM

cat > "$GUARD_TEMP/stubs.swift" <<'EOF'
import Foundation
import OSLog
import SwiftUI

enum AppLog {
    enum Category {
        static let appLifecycle = "app-lifecycle"
    }
    static func logger(category: String) -> Logger {
        Logger(subsystem: "com.aetherroute.test", category: category)
    }
}

@MainActor
final class AppDockVisibilityController {
    static let shared = AppDockVisibilityController()
    func apply() {}
}
EOF

cat > "$GUARD_TEMP/main.swift" <<'EOF'
import AppKit
import Combine
import Foundation
import SwiftUI

@main
struct WindowVisibilityEnvironmentCheck {
    @MainActor
    static func main() {
        var env = EnvironmentValues()
        precondition(env.aetherMainWindowVisible == true, "aetherMainWindowVisible must default to true")
        env.aetherMainWindowVisible = false
        precondition(env.aetherMainWindowVisible == false, "aetherMainWindowVisible must be writable")

        let manager = AppWindowManager.shared
        var syncPublishes = 0
        var totalPublishes = 0
        var inSyncUpdate = true
        let cancellable = manager.objectWillChange.sink { _ in
            totalPublishes += 1
            if inSyncUpdate {
                syncPublishes += 1
            }
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
            styleMask: [.titled],
            backing: .buffered,
            defer: true
        )
        // Simulate deferred registration as performed by WindowChromeView
        DispatchQueue.main.async {
            manager.registerMainWindow(window)
        }
        inSyncUpdate = false
        precondition(syncPublishes == 0, "Deferred registration must never publish synchronously during view updates")

        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        precondition(manager.mainWindow === window, "Deferred registration must register mainWindow once main queue drains")
        precondition(totalPublishes >= 1 || manager.isMainWindowVisible == false, "Visibility must refresh after registration")

        // v3.9.4: consumePendingSettingsTab() must NEVER trigger objectWillChange (neither when nil nor when populated)
        let publishesBeforeConsume = totalPublishes
        _ = manager.consumePendingSettingsTab()
        manager.requestSettingsTab("network")
        let consumed = manager.consumePendingSettingsTab()
        precondition(consumed == "network", "consumePendingSettingsTab must still return the requested tab")
        precondition(manager.consumePendingSettingsTab() == nil, "Second consume must return nil")
        precondition(totalPublishes == publishesBeforeConsume, "pendingSettingsTab request/consume must NEVER publish objectWillChange")
        _ = cancellable
    }
}
EOF

# Strip `import AetherRouteKit` for standalone runtime harness compilation
sed '/^import AetherRouteKit$/d' "$WINDOW_MGR" > "$GUARD_TEMP/AppWindowManager.swift"
swiftc -swift-version 6 -warnings-as-errors -parse-as-library \
  "$GUARD_TEMP/stubs.swift" \
  "$GUARD_TEMP/AppWindowManager.swift" \
  "$GUARD_TEMP/main.swift" \
  -o "$GUARD_TEMP/window-env-check"
"$GUARD_TEMP/window-env-check"

echo "Mini spinner, window visibility, & animation guards passed."
