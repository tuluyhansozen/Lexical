#!/bin/bash
# True UI matrix: the XCUITest suites drive the real app through the
# accessibility tree on each simulator configuration below. (The previous idb
# driver cannot read the accessibility tree on iOS 26 runtimes: idb_companion
# 1.1.8 returns an empty application element.)
#
#   SIM_ID       iPhone simulator (default: first available iPhone)
#   IPAD_SIM_ID  optional iPad simulator for adaptive layouts
#
# Reduce Motion and Differentiate Without Color have no simulator switch;
# MotionTokenTests and the colour-contrast tests cover them.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCHEME="${SCHEME:-Lexical}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/derived_data}"
RUN_ID="$(date +%Y%m%d-%H%M%S)"
ARTIFACT_DIR="${ARTIFACT_DIR:-$ROOT_DIR/build/ui_automation_artifacts/$RUN_ID}"
REPORT_FILE="$ARTIFACT_DIR/report.txt"

mkdir -p "$ARTIFACT_DIR"

log() {
  echo "[UI-AUTO] $*" | tee -a "$REPORT_FILE"
}

fail() {
  echo "[UI-AUTO][FAIL] $*" | tee -a "$REPORT_FILE"
  exit 1
}

select_simulator() {
  if [[ -n "${SIM_ID:-}" ]]; then
    printf '%s\n' "$SIM_ID"
    return
  fi
  xcrun simctl list devices available |
    awk -F '[()]' '/iPhone/ && $2 ~ /^[0-9A-F-]+$/ { print $2; exit }'
}

SIM_ID="$(select_simulator)"
[[ -n "$SIM_ID" ]] || fail "No available iPhone simulator was found. Set SIM_ID to override."

boot_simulator() {
  xcrun simctl boot "$1" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$1" -b >/dev/null
}

build_for_testing() {
  log "Building for testing (scheme=$SCHEME)"
  xcodebuild \
    -project "$ROOT_DIR/Lexical.xcodeproj" \
    -scheme "$SCHEME" \
    -destination "generic/platform=iOS Simulator" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    build-for-testing >"$ARTIFACT_DIR/build.log" 2>&1 || {
    tail -n 80 "$ARTIFACT_DIR/build.log"
    fail "Build failed. Full log: $ARTIFACT_DIR/build.log"
  }
  log "[PASS] Build succeeded"
}

# run_suite <name> <simulator> <only-testing>...
run_suite() {
  local name="$1" simulator="$2"
  shift 2
  local selectors=()
  for selector in "$@"; do
    selectors+=("-only-testing:$selector")
  done
  log "Running $name on $simulator"
  xcodebuild \
    -project "$ROOT_DIR/Lexical.xcodeproj" \
    -scheme "$SCHEME" \
    -destination "platform=iOS Simulator,id=$simulator" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    -resultBundlePath "$ARTIFACT_DIR/$name.xcresult" \
    "${selectors[@]}" \
    test-without-building >"$ARTIFACT_DIR/$name.log" 2>&1 || {
    grep -E "error: -\[|Executed [0-9]+ tests" "$ARTIFACT_DIR/$name.log" | tail -n 20
    fail "$name failed. Full log: $ARTIFACT_DIR/$name.log"
  }
  log "[PASS] $name — $(grep -E 'Executed [0-9]+ tests' "$ARTIFACT_DIR/$name.log" | tail -n 1 | sed 's/^[[:space:]]*//')"
}

set_display() {
  local simulator="$1" appearance="$2" contrast="$3"
  xcrun simctl ui "$simulator" appearance "$appearance"
  xcrun simctl ui "$simulator" increase_contrast "$contrast"
}

main() {
  log "Artifacts directory: $ARTIFACT_DIR"
  boot_simulator "$SIM_ID"
  build_for_testing

  set_display "$SIM_ID" light disabled
  run_suite "iphone-light" "$SIM_ID" LexicalUITests

  set_display "$SIM_ID" dark enabled
  run_suite "iphone-dark-increased-contrast" "$SIM_ID" LexicalUITests
  set_display "$SIM_ID" light disabled

  if [[ -n "${IPAD_SIM_ID:-}" ]]; then
    boot_simulator "$IPAD_SIM_ID"
    run_suite "ipad-adaptive" "$IPAD_SIM_ID" \
      LexicalUITests/AdaptiveLayoutUITests \
      LexicalUITests/AccessibilityUITests \
      LexicalUITests/StatsUITests \
      LexicalUITests/SettingsUITests
  else
    log "Skipping iPad pass (set IPAD_SIM_ID to an iPad simulator)"
  fi

  log "All true UI automation passes succeeded"
}

main "$@"
