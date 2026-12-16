#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TEST_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-atmosphere.XXXXXX")
cleanup() {
  find "$TEST_TEMP" -depth -delete 2>/dev/null || true
  for suite in com.aetherroute.test.atmosphere com.aetherroute.test.window-transparency; do
    defaults delete "$suite" >/dev/null 2>&1 || true
    rm -f "$HOME/Library/Preferences/$suite.plist" 2>/dev/null || true
  done
}
trap cleanup EXIT HUP INT TERM

SDK_PATH=$(xcrun --sdk macosx --show-sdk-path)
ARCH=$(uname -m)

FW="$TEST_TEMP/AetherRouteKit.framework"
mkdir -p "$FW/Versions/A/Modules/AetherRouteKit.swiftmodule" "$FW/Versions/A/Resources"
cat > "$FW/Versions/A/Resources/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key>
  <string>com.aetherroute.desktop.kit</string>
  <key>CFBundlePackageType</key>
  <string>FMWK</string>
  <key>CFBundleShortVersionString</key>
  <string>3.7.0</string>
  <key>CFBundleVersion</key>
  <string>2026120901</string>
  <key>AetherRouteAppGroup</key>
  <string>group.com.aetherroute.desktop</string>
  <key>AetherRouteKeychainAccessGroupSuffix</key>
  <string>com.aetherroute.desktop.shared</string>
  <key>AetherRouteTunnelBundleIdentifier</key>
  <string>com.aetherroute.desktop.tunnel</string>
  <key>AetherRouteTransparentProxyBundleIdentifier</key>
  <string>com.aetherroute.desktop.transparent-proxy</string>
  <key>AetherRouteProfileArchiveTypeIdentifier</key>
  <string>com.aetherroute.desktop.profile-archive</string>
</dict>
</plist>
EOF
ln -s A "$FW/Versions/Current"
ln -s Versions/Current/AetherRouteKit "$FW/AetherRouteKit"
ln -s Versions/Current/Modules "$FW/Modules"
ln -s Versions/Current/Resources "$FW/Resources"

xcrun --sdk macosx swiftc -sdk "$SDK_PATH" -swift-version 6 -warnings-as-errors \
  -emit-library -emit-module -module-name AetherRouteKit \
  -Xlinker -install_name -Xlinker "@rpath/AetherRouteKit.framework/Versions/A/AetherRouteKit" \
  "$ROOT"/Sources/AetherRouteKit/*.swift \
  -emit-module-path "$FW/Versions/A/Modules/AetherRouteKit.swiftmodule/$ARCH-apple-macos.swiftmodule" \
  -o "$FW/Versions/A/AetherRouteKit"

cat > "$TEST_TEMP/WindowVisibilityShim.swift" << 'EOF'
import SwiftUI

private struct AetherMainWindowVisibleKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

extension EnvironmentValues {
    var aetherMainWindowVisible: Bool {
        get { self[AetherMainWindowVisibleKey.self] }
        set { self[AetherMainWindowVisibleKey.self] = newValue }
    }
}
EOF

xcrun --sdk macosx swiftc -sdk "$SDK_PATH" -swift-version 6 -warnings-as-errors \
  -D DEBUG -D AETHERROUTE_INDEPENDENT -parse-as-library \
  -F "$TEST_TEMP" -Xlinker -rpath -Xlinker "$TEST_TEMP" -framework AetherRouteKit \
  "$TEST_TEMP/WindowVisibilityShim.swift" \
  "$ROOT/Sources/AetherRouteApp/AetherRouteVisualSystem.swift" \
  "$ROOT/Sources/AetherRouteApp/AetherMotion.swift" \
  "$ROOT/Sources/AetherRouteApp/HelpTopics.swift" \
  "$ROOT/Sources/AetherRouteApp/AppAtmosphereController.swift" \
  "$ROOT/Sources/AetherRouteApp/AppWindowTransparencyController.swift" \
  "$ROOT/Sources/AetherRouteApp/AetherAtmosphereView.swift" \
  "$ROOT/Tests/Atmosphere/main.swift" \
  -o "$TEST_TEMP/atmosphere-tests"

AETHERROUTE_REPO_ROOT="$ROOT" "$TEST_TEMP/atmosphere-tests"
