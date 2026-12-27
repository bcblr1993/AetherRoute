#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TEMP=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-large-import.XXXXXX")
cleanup() {
  find "$TEMP" -depth -delete 2>/dev/null || true
}
trap cleanup EXIT HUP INT TERM

if [ "$(uname -m)" != arm64 ]; then
  echo "Large import performance gate requires Apple silicon" >&2
  exit 1
fi

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "xcodebuild is not functional (requires full Xcode, skipping test_large_import_performance.sh)"
  exit 0
fi

if [ "${AETHERROUTE_SKIP_BOOTSTRAP:-0}" != "1" ]; then
  "$ROOT/scripts/bootstrap.sh" >/dev/null
fi
RELEASE_DERIVED_DATA=${AETHERROUTE_RELEASE_DERIVED_DATA_PATH:-"$TEMP/DerivedData"}
mkdir -p "$RELEASE_DERIVED_DATA"
if [ ! -d "$RELEASE_DERIVED_DATA/SourcePackages" ]; then
  if [ -d "$ROOT/build/DerivedData/SourcePackages" ]; then
    ditto "$ROOT/build/DerivedData/SourcePackages" "$RELEASE_DERIVED_DATA/SourcePackages"
  elif [ -d "$ROOT/.build/DerivedData/SourcePackages" ]; then
    ditto "$ROOT/.build/DerivedData/SourcePackages" "$RELEASE_DERIVED_DATA/SourcePackages"
  fi
fi
xcodebuild -quiet \
  -project "$ROOT/AetherRoute.xcodeproj" \
  -scheme AetherRouteUnitTests \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$RELEASE_DERIVED_DATA" \
  AETHERROUTE_ALLOW_ISOLATED_RELEASE_TEST_BUILD=YES \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_ENTITLEMENTS= \
  CODE_SIGN_IDENTITY=- \
  AD_HOC_CODE_SIGNING_ALLOWED=YES \
  ENABLE_TESTABILITY=YES \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) AETHERROUTE_DEVELOPMENT_PREVIEW' \
  build-for-testing

bundle="$RELEASE_DERIVED_DATA/Build/Products/Release/AetherRouteTests.xctest"
test -d "$bundle" || {
  echo "Release AetherRouteTests bundle is missing" >&2
  exit 1
}
codesign --verify --deep --strict "$bundle"

env -u HTTP_PROXY -u HTTPS_PROXY -u ALL_PROXY \
  xcrun xctest -XCTest \
  'ProfileFileImporterTests/testCancellationBeforeValidationDoesNotCommitProfile,ProfileFileImporterTests/testFiveThousandNodeImportMeetsReleaseBudget,ProfileImportValidatorTests/testLargeValidationHonorsCancellationDuringLineScan' \
  "$bundle"

echo 'Large import release performance and cancellation gate passed.'
