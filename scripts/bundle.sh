#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCHEME="${SCHEME:-Lexical}"
BUNDLE_ID="${BUNDLE_ID:-com.lexical.Lexical}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/derived_data}"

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

DESTINATION="platform=iOS Simulator,id=$SIMULATOR_ID"

xcrun simctl boot "$SIMULATOR_ID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$SIMULATOR_ID" -b

xcodebuild \
  -project "$ROOT_DIR/Lexical.xcodeproj" \
  -scheme "$SCHEME" \
  -configuration Debug \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  build

BUILD_SETTINGS="$(
  xcodebuild \
    -project "$ROOT_DIR/Lexical.xcodeproj" \
    -scheme "$SCHEME" \
    -configuration Debug \
    -destination "$DESTINATION" \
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
  echo "Built app was not found at $APP_BUNDLE" >&2
  exit 1
fi

xcrun simctl terminate "$SIMULATOR_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl install "$SIMULATOR_ID" "$APP_BUNDLE"
xcrun simctl launch "$SIMULATOR_ID" "$BUNDLE_ID"

echo "Installed and launched $APP_BUNDLE"
