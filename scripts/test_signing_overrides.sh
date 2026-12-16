#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TEST_DIRECTORY=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-signing-overrides.XXXXXX")
cleanup() {
  if [ -d "$TEST_DIRECTORY" ]; then
    find "$TEST_DIRECTORY" -depth -delete
  fi
}
trap cleanup EXIT HUP INT TERM

CONFIG="$TEST_DIRECTORY/Signing.json"
OUTPUT="$TEST_DIRECTORY/AetherRouteSigning.xcconfig"
sed \
  -e 's/TEAMID1234/ABCDE12345/g' \
  -e 's/com\.yourcompany\.aetherroute/com.acme.aetherroute/g' \
  "$ROOT/Config/Signing.example.json" >"$CONFIG"

"$ROOT/scripts/generate_signing_overrides.sh" "$CONFIG" "$OUTPUT" >/dev/null
test "$(stat -f '%Lp' "$OUTPUT")" = 600
grep -qx 'AETHERROUTE_DEVELOPMENT_TEAM = ABCDE12345' "$OUTPUT"
grep -qx 'AETHERROUTE_BUNDLE_ID = com.acme.aetherroute' "$OUTPUT"
grep -qx 'AETHERROUTE_APP_GROUP = group.com.acme.aetherroute' "$OUTPUT"
grep -qx 'AETHERROUTE_KEYCHAIN_GROUP_SUFFIX = com.acme.aetherroute.shared' "$OUTPUT"
if grep -Eq 'SHA1|provision|/absolute/path' "$OUTPUT"; then
  echo "generated xcconfig leaked signing material" >&2
  exit 1
fi

if command -v xcodebuild >/dev/null 2>&1 && \
  xcodebuild -version >/dev/null 2>&1 && \
  [ -d "$ROOT/AetherRoute.xcodeproj" ]; then
  settings="$TEST_DIRECTORY/build-settings.json"
  mkdir -p "$TEST_DIRECTORY/DerivedData"
  if [ -d "$ROOT/build/DerivedData/SourcePackages" ]; then
    ditto "$ROOT/build/DerivedData/SourcePackages" "$TEST_DIRECTORY/DerivedData/SourcePackages"
  fi
  xcodebuild \
    -quiet \
    -project "$ROOT/AetherRoute.xcodeproj" \
    -scheme AetherRoute \
    -configuration Release \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$TEST_DIRECTORY/DerivedData" \
    -xcconfig "$OUTPUT" \
    -showBuildSettings \
    -json >"$settings"

  verify_target() {
    target=$1
    expected_bundle=$2
    jq -e \
      --arg target "$target" \
      --arg bundle "$expected_bundle" '
        [.[] | select(.target == $target) | .buildSettings] as $matches
        | ($matches | length) == 1
        and $matches[0].PRODUCT_BUNDLE_IDENTIFIER == $bundle
        and $matches[0].AETHERROUTE_APP_GROUP == "group.com.acme.aetherroute"
        and $matches[0].AETHERROUTE_KEYCHAIN_GROUP_SUFFIX == "com.acme.aetherroute.shared"
        and $matches[0].DEVELOPMENT_TEAM == "ABCDE12345"
      ' "$settings" >/dev/null
  }
  verify_target AetherRoute com.acme.aetherroute
  verify_target AetherRouteTransparentProxy \
    com.acme.aetherroute.transparent-proxy
  verify_target AetherRoutePacketTunnel com.acme.aetherroute.tunnel
fi

invalid="$TEST_DIRECTORY/Invalid.json"
sed 's/com\.acme\.aetherroute\.tunnel/com.acme.aetherroute.wrong/' \
  "$CONFIG" >"$invalid"
if "$ROOT/scripts/generate_signing_overrides.sh" "$invalid" \
  "$TEST_DIRECTORY/invalid.xcconfig" >/dev/null 2>&1; then
  echo "mismatched extension identifier was accepted" >&2
  exit 1
fi

# v3.9.4: signing_preflight.sh must verify that each provisioning profile's
# DeveloperCertificates embeds the configured developerIDIdentitySHA1 (prevents
# G1/G2 Developer ID certificate mismatch on identically named certificates).
if ! grep -Fq 'DeveloperCertificates' "$ROOT/scripts/signing_preflight.sh"; then
  echo "FAIL: signing_preflight.sh does not verify provisioning profile DeveloperCertificates against developerIDIdentitySHA1" >&2
  exit 1
fi

# Deterministic end-to-end negative/positive check of signing_preflight.sh
# DeveloperCertificates SHA-1 matching using a stub `security` binary in PATH.
PREFLIGHT_BIN="$TEST_DIRECTORY/bin"
mkdir -p "$PREFLIGHT_BIN"
PROFILE_DIR="$TEST_DIRECTORY/profiles"
mkdir -p "$PROFILE_DIR"

python3 - "$PROFILE_DIR" <<'PY'
import hashlib, os, plistlib, sys

out_dir = sys.argv[1]
cert_old = b"AETHERROUTE-TEST-FAKE-CERT-G1"
cert_new = b"AETHERROUTE-TEST-FAKE-CERT-G2"
old_sha1 = hashlib.sha1(cert_old).hexdigest().upper()
new_sha1 = hashlib.sha1(cert_new).hexdigest().upper()

def write_profile(filename, app_id, ne_list, cert_bytes, include_sysext=False):
    ent = {
        "com.apple.application-identifier": f"ABCDE12345.{app_id}",
        "com.apple.developer.team-identifier": "ABCDE12345",
        "com.apple.security.application-groups": ["group.com.acme.aetherroute"],
        "keychain-access-groups": ["ABCDE12345.com.acme.aetherroute.shared"],
        "com.apple.developer.networking.networkextension": ne_list,
    }
    if include_sysext:
        ent["com.apple.developer.system-extension.install"] = True
    payload = {
        "TeamIdentifier": ["ABCDE12345"],
        "ApplicationIdentifierPrefix": ["ABCDE12345"],
        "ExpirationDate": "2040-01-01T00:00:00Z",
        "IsXcodeManaged": False,
        "ProvisionsAllDevices": True,
        "DeveloperCertificates": [cert_bytes],
        "Entitlements": ent,
    }
    with open(os.path.join(out_dir, filename), "wb") as f:
        plistlib.dump(payload, f)

write_profile("host-old.provisionprofile", "com.acme.aetherroute",
              ["app-proxy-provider-systemextension", "packet-tunnel-provider-systemextension"],
              cert_old, include_sysext=True)
write_profile("tp-old.provisionprofile", "com.acme.aetherroute.transparent-proxy",
              ["app-proxy-provider-systemextension"], cert_old)
write_profile("tun-old.provisionprofile", "com.acme.aetherroute.tunnel",
              ["packet-tunnel-provider-systemextension"], cert_old)
write_profile("host-new.provisionprofile", "com.acme.aetherroute",
              ["app-proxy-provider-systemextension", "packet-tunnel-provider-systemextension"],
              cert_new, include_sysext=True)
write_profile("tp-new.provisionprofile", "com.acme.aetherroute.transparent-proxy",
              ["app-proxy-provider-systemextension"], cert_new)
write_profile("tun-new.provisionprofile", "com.acme.aetherroute.tunnel",
              ["packet-tunnel-provider-systemextension"], cert_new)

with open(os.path.join(out_dir, "sha1.env"), "w") as f:
    f.write(f"OLD_SHA1={old_sha1}\nNEW_SHA1={new_sha1}\n")
PY

. "$PROFILE_DIR/sha1.env"

cat >"$PREFLIGHT_BIN/security" <<EOF
#!/bin/sh
if [ "\$1" = "find-identity" ]; then
  echo "  1) $OLD_SHA1 \"Developer ID Application: Test (ABCDE12345)\""
  echo "  2) $NEW_SHA1 \"Developer ID Application: Test (ABCDE12345)\""
  echo "     2 valid identities found"
  exit 0
fi
if [ "\$1" = "cms" ] && [ "\$2" = "-D" ] && [ "\$3" = "-i" ]; then
  cat "\$4"
  exit 0
fi
exec /usr/bin/security "\$@"
EOF
chmod +x "$PREFLIGHT_BIN/security"

write_signing_json() {
  target_json=$1
  sha1=$2
  suffix=$3
  cat >"$target_json" <<EOF
{
  "schemaVersion": 2,
  "teamID": "ABCDE12345",
  "applicationIdentifierPrefix": "ABCDE12345",
  "appGroup": "group.com.acme.aetherroute",
  "keychainAccessGroup": "ABCDE12345.com.acme.aetherroute.shared",
  "developerIDIdentitySHA1": "$sha1",
  "profiles": [
    {
      "role": "transparent-proxy",
      "bundleID": "com.acme.aetherroute.transparent-proxy",
      "path": "$PROFILE_DIR/tp-$suffix.provisionprofile",
      "networkExtensions": ["app-proxy-provider-systemextension"]
    },
    {
      "role": "direct-host",
      "bundleID": "com.acme.aetherroute",
      "path": "$PROFILE_DIR/host-$suffix.provisionprofile",
      "networkExtensions": [
        "app-proxy-provider-systemextension",
        "packet-tunnel-provider-systemextension"
      ]
    },
    {
      "role": "packet-tunnel",
      "bundleID": "com.acme.aetherroute.tunnel",
      "path": "$PROFILE_DIR/tun-$suffix.provisionprofile",
      "networkExtensions": ["packet-tunnel-provider-systemextension"]
    }
  ]
}
EOF
}

MISMATCH_JSON="$TEST_DIRECTORY/Mismatch.json"
MATCH_JSON="$TEST_DIRECTORY/Match.json"
write_signing_json "$MISMATCH_JSON" "$NEW_SHA1" "old"
write_signing_json "$MATCH_JSON" "$NEW_SHA1" "new"

if PATH="$PREFLIGHT_BIN:$PATH" "$ROOT/scripts/signing_preflight.sh" "$MISMATCH_JSON" >/dev/null 2>&1; then
  echo "FAIL: signing_preflight.sh accepted G1 profiles when developerIDIdentitySHA1 requested G2" >&2
  exit 1
fi
PATH="$PREFLIGHT_BIN:$PATH" "$ROOT/scripts/signing_preflight.sh" "$MATCH_JSON" >/dev/null

echo "Signing override generation tests passed."
