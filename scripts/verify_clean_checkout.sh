#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(git rev-parse --show-toplevel)"
ARCHIVE_REF="${ARCHIVE_REF:-HEAD}"
TEMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/lexical-clean-checkout.XXXXXX")"
CHECKOUT_DIR="$TEMP_ROOT/checkout"
DERIVED_DATA_PATH="$TEMP_ROOT/DerivedData"
SWIFT_SCRATCH_PATH="$TEMP_ROOT/swift-build"

cleanup() {
  rm -rf "$TEMP_ROOT"
}
trap cleanup EXIT

select_simulator() {
  if [[ -n "${SIM_ID:-}" ]]; then
    printf '%s\n' "$SIM_ID"
    return
  fi

  xcrun simctl list devices available |
    awk -F '[()]' '/iPhone/ && $2 ~ /^[0-9A-F-]+$/ { print $2; exit }'
}

SIMULATOR_ID="$(select_simulator)"
if [[ -z "$SIMULATOR_ID" ]]; then
  echo "No available iPhone simulator was found. Set SIM_ID to override." >&2
  exit 2
fi

mkdir -p "$CHECKOUT_DIR"
git -C "$ROOT_DIR" archive "$ARCHIVE_REF" | tar -x -C "$CHECKOUT_DIR"

PROJECT="$CHECKOUT_DIR/Lexical.xcodeproj"
SCHEME="Lexical"
DESTINATION="platform=iOS Simulator,id=$SIMULATOR_ID"

echo "Verifying archived source at $ARCHIVE_REF with simulator $SIMULATOR_ID"

swift test \
  --package-path "$CHECKOUT_DIR" \
  --scratch-path "$SWIFT_SCRATCH_PATH"

(
  cd "$CHECKOUT_DIR"
  python3 -m unittest discover -s scripts/tests -p 'test_*.py'
  PYTHONPATH=scripts/db python3 -m unittest discover -s scripts/db -p 'test_*.py'
  python3 scripts/validate_seed.py
  python3 scripts/db/validate_seed_safety.py --seed-path Lexical/Resources/Seeds/seed_data.json
  python3 scripts/audit_ui_metrics.py
  find scripts -name '*.sh' -print0 | xargs -0 shellcheck --severity=warning
)

xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  build-for-testing

xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  test-without-building

xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Debug \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  build

# String Catalogs must match what this checkout's compiler extracts.
DERIVED_DATA_PATH="$DERIVED_DATA_PATH" \
  bash "$CHECKOUT_DIR/scripts/verify_localization.sh" check --no-build

xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination "generic/platform=iOS Simulator" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  build

BUILD_SETTINGS="$(
  xcodebuild \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination "generic/platform=iOS Simulator" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    -showBuildSettings
)"
TARGET_BUILD_DIR="$(
  awk -F ' = ' '/^[[:space:]]*TARGET_BUILD_DIR = / { print $2; exit }' <<<"$BUILD_SETTINGS"
)"
WRAPPER_NAME="$(
  awk -F ' = ' '/^[[:space:]]*WRAPPER_NAME = / { print $2; exit }' <<<"$BUILD_SETTINGS"
)"
APP_BUNDLE="$TARGET_BUILD_DIR/$WRAPPER_NAME"

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "Release app was not found at $APP_BUNDLE" >&2
  exit 1
fi

EXPECT_PRODUCTION_ENTITLEMENTS=0 \
  EXPECT_WIDGET=1 \
  "$CHECKOUT_DIR/scripts/verify_release_bundle.sh" "$APP_BUNDLE"

echo "Clean-checkout verification passed."
