#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUNDLE_ID="${BUNDLE_ID:-com.lexical.Lexical}"
SCHEME="${SCHEME:-Lexical}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/derived_data}"
APP_BUNDLE_DIR=""
RUN_ID="$(date +%Y%m%d-%H%M%S)"
ARTIFACT_DIR="${ARTIFACT_DIR:-$ROOT_DIR/build/ui_automation_artifacts/$RUN_ID}"
BUILD_LOG="$ARTIFACT_DIR/build.log"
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

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "Missing required command: $1"
}

boot_simulator() {
  log "Booting simulator $SIM_ID"
  open -a Simulator >/dev/null 2>&1 || true
  xcrun simctl boot "$SIM_ID" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$SIM_ID" -b
}

build_app() {
  log "Building app (scheme=$SCHEME)"
  (
    cd "$ROOT_DIR"
    xcodebuild \
      -project "$ROOT_DIR/Lexical.xcodeproj" \
      -scheme "$SCHEME" \
      -destination "platform=iOS Simulator,id=$SIM_ID" \
      -derivedDataPath "$DERIVED_DATA_PATH" \
      build
  ) >"$BUILD_LOG" 2>&1 || {
    tail -n 120 "$BUILD_LOG"
    fail "Build failed. Full log: $BUILD_LOG"
  }
  log "[PASS] Build succeeded"
}

package_app_bundle() {
  local build_settings
  local target_build_dir
  local wrapper_name

  build_settings="$(
    cd "$ROOT_DIR"
    xcodebuild \
      -project "$ROOT_DIR/Lexical.xcodeproj" \
      -scheme "$SCHEME" \
      -configuration Debug \
      -destination "platform=iOS Simulator,id=$SIM_ID" \
      -derivedDataPath "$DERIVED_DATA_PATH" \
      -showBuildSettings
  )"
  target_build_dir="$(
    awk -F ' = ' '/^[[:space:]]*TARGET_BUILD_DIR = / { print $2; exit }' <<<"$build_settings"
  )"
  wrapper_name="$(
    awk -F ' = ' '/^[[:space:]]*WRAPPER_NAME = / { print $2; exit }' <<<"$build_settings"
  )"
  APP_BUNDLE_DIR="$target_build_dir/$wrapper_name"

  [[ -d "$APP_BUNDLE_DIR" ]] || fail "Missing built app at $APP_BUNDLE_DIR"
  log "[PASS] Using built app bundle at $APP_BUNDLE_DIR"
}

install_fresh() {
  log "Installing fresh app state"
  idb terminate --udid "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  xcrun simctl uninstall "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  xcrun simctl install "$SIM_ID" "$APP_BUNDLE_DIR" >/dev/null
  log "[PASS] Fresh install complete"
}

launch_app() {
  local args=("$@")
  idb terminate --udid "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  idb launch --udid "$SIM_ID" "$BUNDLE_ID" \
    --lexical-ui-tests \
    --lexical-e2e-no-bootstrap \
    "${args[@]}" >/dev/null
}

terminate_app() {
  idb terminate --udid "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
}

screenshot() {
  local name="$1"
  local path="$ARTIFACT_DIR/${name}.png"
  xcrun simctl io "$SIM_ID" screenshot "$path" >/dev/null
  log "Screenshot: $path"
}

ui_dump() {
  idb ui describe-all --udid "$SIM_ID" --json
}

id_exists() {
  local id="$1"
  ui_dump | jq -e --arg id "$id" 'any(.[]; (.AXUniqueId // "") == $id)' >/dev/null
}

wait_for_id() {
  local id="$1"
  local timeout="${2:-12}"
  local start
  start="$(date +%s)"
  while true; do
    if id_exists "$id"; then
      log "[PASS] Found accessibility id: $id"
      return 0
    fi
    if (( $(date +%s) - start >= timeout )); then
      fail "Timed out waiting for accessibility id: $id"
    fi
    sleep 1
  done
}

wait_for_label_contains() {
  local snippet="$1"
  local timeout="${2:-12}"
  local start
  start="$(date +%s)"
  while true; do
    if ui_dump | jq -e --arg snippet "$snippet" 'any(.[]; ((.AXLabel // "") | contains($snippet)))' >/dev/null; then
      log "[PASS] Found label containing: $snippet"
      return 0
    fi
    if (( $(date +%s) - start >= timeout )); then
      fail "Timed out waiting for label containing: $snippet"
    fi
    sleep 1
  done
}

label_for_id() {
  local id="$1"
  ui_dump | jq -r --arg id "$id" 'first(.[] | select((.AXUniqueId // "") == $id) | (.AXLabel // "")) // ""'
}

assert_id_absent() {
  local id="$1"
  if id_exists "$id"; then
    fail "Expected accessibility id to be absent: $id"
  fi
  log "[PASS] Accessibility id absent as expected: $id"
}

assert_label_for_id_contains() {
  local id="$1"
  local snippet="$2"
  local label
  label="$(label_for_id "$id")"
  [[ "$label" == *"$snippet"* ]] || fail "Expected '$id' label to contain '$snippet' but got '$label'"
  log "[PASS] $id label contains '$snippet'"
}

center_for_id() {
  local id="$1"
  ui_dump | jq -r --arg id "$id" '
    first(.[] | select((.AXUniqueId // "") == $id)) as $e
    | if $e == null then "" else "\((($e.frame.x + ($e.frame.width / 2))|floor)) \((($e.frame.y + ($e.frame.height / 2))|floor))" end
  '
}

center_for_label_contains() {
  local snippet="$1"
  ui_dump | jq -r --arg snippet "$snippet" '
    first(.[] | select(((.AXLabel // "") | contains($snippet)))) as $e
    | if $e == null then "" else "\((($e.frame.x + ($e.frame.width / 2))|floor)) \((($e.frame.y + ($e.frame.height / 2))|floor))" end
  '
}

tap_id() {
  local id="$1"
  local coords
  local x
  local y

  wait_for_id "$id" 12
  coords="$(center_for_id "$id")"
  [[ -n "$coords" ]] || fail "Unable to resolve coordinates for id: $id"
  x="${coords%% *}"
  y="${coords##* }"

  idb ui tap --udid "$SIM_ID" "$x" "$y" >/dev/null
  log "Tapped id=$id at ($x,$y)"
  sleep 1
}

tap_label_contains() {
  local snippet="$1"
  local coords
  local x
  local y

  wait_for_label_contains "$snippet" 12
  coords="$(center_for_label_contains "$snippet")"
  [[ -n "$coords" ]] || fail "Unable to resolve coordinates for label containing: $snippet"
  x="${coords%% *}"
  y="${coords##* }"

  idb ui tap --udid "$SIM_ID" "$x" "$y" >/dev/null
  log "Tapped label~='$snippet' at ($x,$y)"
  sleep 1
}

test_onboarding_visible() {
  log "Running test_onboarding_visible"
  launch_app --lexical-e2e-reset-state --lexical-e2e-show-onboarding

  wait_for_id onboarding.title
  wait_for_id onboarding.welcomeHeadline
  wait_for_id onboarding.primaryButton
  assert_label_for_id_contains onboarding.primaryButton "Get Started"
  assert_id_absent onboarding.skipButton

  screenshot "01_onboarding_visible"
  terminate_app
}

test_onboarding_primary_progress() {
  log "Running test_onboarding_primary_progress"
  launch_app --lexical-e2e-reset-state --lexical-e2e-show-onboarding

  wait_for_id onboarding.primaryButton
  assert_label_for_id_contains onboarding.primaryButton "Get Started"
  tap_id onboarding.primaryButton
  wait_for_id onboarding.primaryButton
  assert_id_absent onboarding.welcomeHeadline

  wait_for_id onboarding.fsrsGoodButton
  tap_id onboarding.fsrsGoodButton

  tap_id onboarding.primaryButton
  wait_for_id onboarding.calibrationHeadline
  wait_for_id onboarding.primaryButton
  assert_label_for_id_contains onboarding.primaryButton "Continue"
  assert_id_absent onboarding.skipButton

  screenshot "02_onboarding_primary_progress"
  terminate_app
}

test_onboarding_swipe_cannot_bypass_gates() {
  log "Running test_onboarding_swipe_cannot_bypass_gates"
  launch_app --lexical-e2e-reset-state --lexical-e2e-show-onboarding

  wait_for_id onboarding.welcomeHeadline
  idb ui swipe --udid "$SIM_ID" 360 500 40 500 >/dev/null
  sleep 1
  wait_for_id onboarding.welcomeHeadline 3
  assert_id_absent onboarding.fsrsHeadline

  tap_id onboarding.primaryButton
  wait_for_id onboarding.fsrsGoodButton
  idb ui swipe --udid "$SIM_ID" 360 500 40 500 >/dev/null
  sleep 1
  wait_for_id onboarding.fsrsGoodButton 3
  assert_id_absent onboarding.calibrationHeadline

  screenshot "02b_onboarding_swipe_blocked"
  terminate_app
}

test_onboarding_premium_step_free_path() {
  log "Running test_onboarding_premium_step_free_path"
  launch_app --lexical-e2e-reset-state --lexical-e2e-onboarding-premium-step

  wait_for_id onboarding.premiumHeadline
  wait_for_id onboarding.continueFreeButton
  assert_label_for_id_contains onboarding.continueFreeButton "Continue with Free"
  screenshot "03_onboarding_premium_step"

  tap_id onboarding.continueFreeButton
  wait_for_id onboarding.completionHeadline
  wait_for_id onboarding.primaryButton
  assert_label_for_id_contains onboarding.primaryButton "Start Learning"
  screenshot "04_onboarding_completion_after_free_path"

  terminate_app
}

test_free_limit_state() {
  log "Running test_free_limit_state"
  launch_app --lexical-e2e-reset-state --lexical-e2e-complete-onboarding --lexical-e2e-free-limit

  wait_for_id reading.headerTitle
  wait_for_id reading.quotaLabel
  wait_for_id reading.upgradeButton
  assert_label_for_id_contains reading.quotaLabel "Free: 0/1"
  assert_id_absent reading.generateButton

  screenshot "05_free_limit_state"
  terminate_app
}

test_premium_state() {
  log "Running test_premium_state"
  launch_app --lexical-e2e-reset-state --lexical-e2e-complete-onboarding --lexical-e2e-premium

  wait_for_id reading.headerTitle
  wait_for_id reading.quotaLabel
  wait_for_id reading.generateButton
  assert_label_for_id_contains reading.quotaLabel "Premium: Unlimited"
  assert_id_absent reading.upgradeButton

  screenshot "06_premium_unlimited_state"
  terminate_app
}

test_explore_screen_and_sheet() {
  log "Running test_explore_screen_and_sheet"
  launch_app --lexical-e2e-reset-state --lexical-e2e-complete-onboarding --lexical-debug-open-explore

  wait_for_id explore.headerTitle
  wait_for_id explore.subtitle
  wait_for_id explore.emptyState
  assert_id_absent explore.node.root
  screenshot "07_explore_empty_state"
  terminate_app

  launch_app --lexical-e2e-reset-state --lexical-e2e-complete-onboarding --lexical-e2e-explore-fixture --lexical-debug-open-explore
  wait_for_id explore.node.root
  wait_for_id explore.node.leaf.3
  assert_id_absent explore.node.leaf.4
  screenshot "07b_explore_family"

  tap_id explore.node.root
  wait_for_id wordinfo.title
  assert_id_absent wordinfo.addToDeckButton
  screenshot "08_explore_root_sheet"

  terminate_app
}

test_reader_open_and_close() {
  log "Running test_reader_open_and_close"
  launch_app --lexical-e2e-reset-state --lexical-e2e-complete-onboarding --lexical-e2e-free-limit

  wait_for_id reading.headerTitle
  tap_label_contains "Continue reading"

  wait_for_id reader.title
  wait_for_id reader.closeButton
  screenshot "09_reader_open"

  tap_id reader.closeButton
  wait_for_id reading.headerTitle
  screenshot "10_reader_closed_to_reading"

  terminate_app
}

test_prompt_route_open_and_close() {
  log "Running test_prompt_route_open_and_close"
  launch_app --lexical-e2e-reset-state --lexical-e2e-complete-onboarding --lexical-e2e-pending-prompt

  wait_for_id prompt.title
  wait_for_id prompt.closeButton
  screenshot "11_prompt_open"

  tap_id prompt.closeButton
  wait_for_id review.headerTitle
  screenshot "12_prompt_closed_to_review"

  terminate_app
}

# Largest accessibility text plus increased contrast: primary actions must
# still exist and keep a 44pt minimum height. simctl has no Reduce Motion
# switch, so that path is covered by MotionTokenTests instead.
frame_height_for_id() {
  local id="$1"
  ui_dump | jq -r --arg id "$id" 'first(.[] | select((.AXUniqueId // "") == $id) | .frame.height) // 0'
}

assert_min_height_for_id() {
  local id="$1"
  local minimum="${2:-44}"
  local height
  wait_for_id "$id" 12
  height="$(frame_height_for_id "$id")"
  (( ${height%.*} >= minimum )) || fail "Expected '$id' height >= $minimum but got $height"
  log "[PASS] $id height $height >= $minimum"
}

test_accessibility_largest_text_and_contrast() {
  log "Running test_accessibility_largest_text_and_contrast"
  xcrun simctl ui "$SIM_ID" content_size accessibility-extra-extra-extra-large
  xcrun simctl ui "$SIM_ID" increase_contrast enabled
  launch_app --lexical-e2e-reset-state --lexical-e2e-complete-onboarding --lexical-e2e-pending-prompt

  assert_min_height_for_id prompt.checkButton
  assert_min_height_for_id prompt.revealButton
  screenshot "13_prompt_accessibility_xxxl"

  tap_id prompt.closeButton
  wait_for_id review.headerTitle
  for tab in tab.learn tab.explore tab.review tab.stats tab.profile; do
    assert_min_height_for_id "$tab"
  done
  screenshot "14_tabs_accessibility_xxxl"

  terminate_app
  xcrun simctl ui "$SIM_ID" increase_contrast disabled
  xcrun simctl ui "$SIM_ID" content_size large
}

# iPad layouts: width bounds, card columns, and rotation keeping state. Runs
# the XCUITest suite on a second simulator when IPAD_SIM_ID is set.
test_adaptive_layout_ipad() {
  if [[ -z "${IPAD_SIM_ID:-}" ]]; then
    log "Skipping test_adaptive_layout_ipad (set IPAD_SIM_ID to an iPad simulator)"
    return
  fi
  log "Running test_adaptive_layout_ipad on $IPAD_SIM_ID"
  xcrun simctl boot "$IPAD_SIM_ID" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$IPAD_SIM_ID" -b
  (
    cd "$ROOT_DIR"
    xcodebuild \
      -project "$ROOT_DIR/Lexical.xcodeproj" \
      -scheme "$SCHEME" \
      -destination "platform=iOS Simulator,id=$IPAD_SIM_ID" \
      -derivedDataPath "$DERIVED_DATA_PATH" \
      -only-testing:LexicalUITests/AdaptiveLayoutUITests \
      test
  ) >"$ARTIFACT_DIR/adaptive_ipad.log" 2>&1 || {
    tail -n 60 "$ARTIFACT_DIR/adaptive_ipad.log"
    fail "Adaptive iPad layout tests failed. Full log: $ARTIFACT_DIR/adaptive_ipad.log"
  }
  log "[PASS] Adaptive iPad layout tests"
}

main() {
  log "Artifacts directory: $ARTIFACT_DIR"
  require_cmd xcodebuild
  require_cmd xcrun
  require_cmd idb
  require_cmd jq

  boot_simulator
  build_app
  package_app_bundle
  install_fresh

  test_onboarding_visible
  test_onboarding_primary_progress
  test_onboarding_swipe_cannot_bypass_gates
  test_onboarding_premium_step_free_path
  test_free_limit_state
  test_premium_state
  test_explore_screen_and_sheet
  test_reader_open_and_close
  test_prompt_route_open_and_close
  test_accessibility_largest_text_and_contrast
  test_adaptive_layout_ipad

  log "All true UI automation tests passed"
}

main "$@"
