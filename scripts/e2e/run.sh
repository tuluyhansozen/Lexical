#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUNDLE_ID="${BUNDLE_ID:-com.lexical.Lexical}"
SCHEME="${SCHEME:-Lexical}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/derived_data}"
APP_BUNDLE_DIR=""
RUN_ID="$(date +%Y%m%d-%H%M%S)"
ARTIFACT_DIR="${ARTIFACT_DIR:-$ROOT_DIR/build/e2e_artifacts/$RUN_ID}"
BUILD_LOG="$ARTIFACT_DIR/build.log"
REPORT_FILE="$ARTIFACT_DIR/report.txt"

mkdir -p "$ARTIFACT_DIR"

log() {
  echo "[E2E] $*" | tee -a "$REPORT_FILE"
}

fail() {
  echo "[E2E][FAIL] $*" | tee -a "$REPORT_FILE"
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

assert_eq() {
  local expected="$1"
  local actual="$2"
  local label="$3"
  if [[ "$expected" != "$actual" ]]; then
    fail "$label (expected='$expected' actual='$actual')"
  fi
  log "[PASS] $label => $actual"
}

assert_empty() {
  local actual="$1"
  local label="$2"
  if [[ -n "$actual" ]]; then
    fail "$label (expected empty, actual='$actual')"
  fi
  log "[PASS] $label => empty"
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
  xcrun simctl terminate "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  xcrun simctl uninstall "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  xcrun simctl install "$SIM_ID" "$APP_BUNDLE_DIR"
  log "[PASS] Fresh install complete"
}

launch_app() {
  local base_args=("--lexical-ui-tests" "--lexical-e2e-no-bootstrap")
  xcrun simctl terminate "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  if (( $# > 0 )); then
    xcrun simctl launch "$SIM_ID" "$BUNDLE_ID" --args "${base_args[@]}" "$@" >/dev/null
  else
    xcrun simctl launch "$SIM_ID" "$BUNDLE_ID" --args "${base_args[@]}" >/dev/null
  fi
}

terminate_app() {
  xcrun simctl terminate "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
}

screenshot() {
  local name="$1"
  local path="$ARTIFACT_DIR/${name}.png"
  xcrun simctl io "$SIM_ID" screenshot "$path" >/dev/null
  log "Screenshot: $path"
}

data_dir() {
  xcrun simctl get_app_container "$SIM_ID" "$BUNDLE_ID" data
}

# The store lives in the app-group container (Persistence.storeURL); the
# app's Documents directory is only the fallback when the group is missing.
db_path() {
  local group
  group="$(app_group_dir)"
  if [[ -n "$group" && -f "$group/Lexical.sqlite" ]]; then
    echo "$group/Lexical.sqlite"
  else
    echo "$(data_dir)/Documents/Lexical.sqlite"
  fi
}

prefs_plist_path() {
  local d
  d="$(data_dir)"
  echo "$d/Library/Preferences/${BUNDLE_ID}.plist"
}

app_group_dir() {
  xcrun simctl get_app_container "$SIM_ID" "$BUNDLE_ID" groups | awk -F'\t' '$1=="group.com.lexical.Lexical"{print $2}'
}

pending_route_count() {
  local d
  d="$(app_group_dir)/pending-routes"
  find "$d" -name '*.json' 2>/dev/null | wc -l | tr -d ' '
}

sqlite_query() {
  local query="$1"
  sqlite3 "$(db_path)" "$query"
}

plist_read_key() {
  local key="$1"
  local plist
  plist="$(prefs_plist_path)"
  /usr/libexec/PlistBuddy -c "Print :$key" "$plist" 2>/dev/null || true
}

# cfprefsd flushes an exited app's defaults asynchronously; poll the plist.
wait_for_pref() {
  local key="$1"
  local expected="$2"
  local value=""
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    value="$(plist_read_key "$key")"
    [[ "$value" == "$expected" ]] && break
    sleep 0.5
  done
  printf '%s' "$value"
}

apple_epoch_now_sql() {
  echo "(strftime('%s','now') - strftime('%s','2001-01-01'))"
}

ensure_app_data_files() {
  local db
  local plist
  db="$(db_path)"
  plist="$(prefs_plist_path)"
  [[ -f "$db" ]] || fail "Expected DB at $db"
  [[ -f "$plist" ]] || fail "Expected preferences plist at $plist"
}

ensure_profile_and_ledger_exist() {
  local profile_count
  local ledger_count
  local now_expr
  now_expr="$(apple_epoch_now_sql)"

  profile_count="$(sqlite_query "SELECT COUNT(*) FROM ZUSERPROFILE;")"
  ledger_count="$(sqlite_query "SELECT COUNT(*) FROM ZUSAGELEDGER;")"

  if [[ "$profile_count" -lt 1 ]]; then
    local profile_pk
    profile_pk="$(sqlite_query "SELECT COALESCE(MAX(Z_PK),0)+1 FROM ZUSERPROFILE;")"
    sqlite_query "INSERT INTO ZUSERPROFILE (Z_PK,Z_ENT,Z_OPT,ZCYCLECOUNT,ZLEXICALRANK,ZCREATEDAT,ZEASYRATINGVELOCITY,ZENTITLEMENTUPDATEDAT,ZFSRSREQUESTRETENTION,ZSTATEUPDATEDAT,ZDISPLAYNAME,ZENTITLEMENTSOURCERAWVALUE,ZFSRSPARAMETERMODERAWVALUE,ZSUBSCRIPTIONTIERRAWVALUE,ZUSERID) VALUES ($profile_pk,8,1,0,2500,$now_expr,0,$now_expr,0.9,$now_expr,'Learner','local_cache','standard','free','local.default.user');"
    sqlite_query "UPDATE Z_PRIMARYKEY SET Z_MAX=(SELECT MAX(Z_PK) FROM ZUSERPROFILE) WHERE Z_NAME='UserProfile';"
    log "Bootstrapped missing UserProfile row"
  fi

  local user_id
  user_id="$(sqlite_query "SELECT ZUSERID FROM ZUSERPROFILE LIMIT 1;")"
  [[ -n "$user_id" ]] || fail "Unable to resolve user id for UsageLedger bootstrap"

  if [[ "$ledger_count" -lt 1 ]]; then
    local ledger_pk
    ledger_pk="$(sqlite_query "SELECT COALESCE(MAX(Z_PK),0)+1 FROM ZUSAGELEDGER;")"
    sqlite_query "INSERT INTO ZUSAGELEDGER (Z_PK,Z_ENT,Z_OPT,ZACTIVEWIDGETPROFILECOUNT,ZARTICLESGENERATEDINWINDOW,ZARTICLEWINDOWSTART,ZCREATEDAT,ZUPDATEDAT,ZUSERID) VALUES ($ledger_pk,7,1,0,0,$now_expr,$now_expr,$now_expr,'$user_id');"
    sqlite_query "UPDATE Z_PRIMARYKEY SET Z_MAX=(SELECT MAX(Z_PK) FROM ZUSAGELEDGER) WHERE Z_NAME='UsageLedger';"
    log "Bootstrapped missing UsageLedger row"
  fi
}

# Preferences are written by the app (E2E launch flags), never by editing the
# plist on disk: the simulator's cfprefsd caches the domain and overwrites
# out-of-process edits.
prepare_main_app_state() {
  launch_app --lexical-e2e-complete-onboarding
  sleep 3
  terminate_app
  ensure_app_data_files
  ensure_profile_and_ledger_exist
}

test_onboarding_gate() {
  log "Running test_onboarding_gate"
  install_fresh

  launch_app
  sleep 3
  screenshot "01_onboarding_first_launch"

  local onboarding_state
  onboarding_state="$(plist_read_key "lexical.onboarding.completed.v1")"
  if [[ "$onboarding_state" == "true" || "$onboarding_state" == "1" ]]; then
    fail "Onboarding should not be completed on fresh install"
  fi
  log "[PASS] Fresh install starts with onboarding incomplete"

  terminate_app
  launch_app --lexical-e2e-complete-onboarding
  sleep 3
  terminate_app
  launch_app
  sleep 3
  screenshot "02_main_after_onboarding_completed"
  terminate_app

  onboarding_state="$(wait_for_pref "lexical.onboarding.completed.v1" true)"
  assert_eq "true" "$onboarding_state" "Onboarding completion persisted"
}

test_free_and_premium_gate_state() {
  log "Running test_free_and_premium_gate_state"
  prepare_main_app_state

  local user_id
  local now_expr
  now_expr="$(apple_epoch_now_sql)"
  user_id="$(sqlite_query "SELECT ZUSERID FROM ZUSERPROFILE LIMIT 1;")"
  [[ -n "$user_id" ]] || fail "Unable to resolve active user id"

  sqlite_query "UPDATE ZUSERPROFILE SET ZSUBSCRIPTIONTIERRAWVALUE='free', ZFSRSPARAMETERMODERAWVALUE='standard', ZENTITLEMENTEXPIRESAT=NULL WHERE ZUSERID='$user_id';"
  sqlite_query "UPDATE ZUSAGELEDGER SET ZARTICLESGENERATEDINWINDOW=1, ZARTICLEWINDOWSTART=$now_expr, ZUPDATEDAT=$now_expr WHERE ZUSERID='$user_id';"

  launch_app
  sleep 3
  screenshot "03_free_limit_state"
  terminate_app

  local free_tier
  local free_mode
  local free_count
  free_tier="$(sqlite_query "SELECT ZSUBSCRIPTIONTIERRAWVALUE FROM ZUSERPROFILE WHERE ZUSERID='$user_id' LIMIT 1;")"
  free_mode="$(sqlite_query "SELECT ZFSRSPARAMETERMODERAWVALUE FROM ZUSERPROFILE WHERE ZUSERID='$user_id' LIMIT 1;")"
  free_count="$(sqlite_query "SELECT ZARTICLESGENERATEDINWINDOW FROM ZUSAGELEDGER WHERE ZUSERID='$user_id' LIMIT 1;")"
  assert_eq "free" "$free_tier" "Free tier state set"
  assert_eq "standard" "$free_mode" "Free FSRS mode set"
  assert_eq "1" "$free_count" "Free weekly article usage set"

  sqlite_query "UPDATE ZUSERPROFILE SET ZSUBSCRIPTIONTIERRAWVALUE='premium', ZFSRSPARAMETERMODERAWVALUE='personalized', ZENTITLEMENTEXPIRESAT=NULL WHERE ZUSERID='$user_id';"
  sqlite_query "UPDATE ZUSAGELEDGER SET ZARTICLESGENERATEDINWINDOW=999, ZUPDATEDAT=$now_expr WHERE ZUSERID='$user_id';"

  launch_app
  sleep 3
  screenshot "04_premium_unlimited_state"
  terminate_app

  local premium_tier
  local premium_mode
  premium_tier="$(sqlite_query "SELECT ZSUBSCRIPTIONTIERRAWVALUE FROM ZUSERPROFILE WHERE ZUSERID='$user_id' LIMIT 1;")"
  premium_mode="$(sqlite_query "SELECT ZFSRSPARAMETERMODERAWVALUE FROM ZUSERPROFILE WHERE ZUSERID='$user_id' LIMIT 1;")"
  assert_eq "premium" "$premium_tier" "Premium tier state set"
  assert_eq "personalized" "$premium_mode" "Premium FSRS mode set"
}

test_pending_prompt_route_consumption() {
  log "Running test_pending_prompt_route_consumption"
  launch_app --lexical-e2e-reset-state --lexical-e2e-complete-onboarding --lexical-e2e-pending-prompt
  sleep 3
  screenshot "05_prompt_route_consumed"
  terminate_app

  assert_eq "0" "$(pending_route_count)" "Staged prompt route consumed exactly once"
}

test_regular_usage_day28_burst_perspective() {
  log "Running test_regular_usage_day28_burst_perspective"
  install_fresh

  launch_app --lexical-e2e-reset-state --lexical-e2e-complete-onboarding --lexical-e2e-scenario-regular-2words-day28-articles4
  sleep 4
  screenshot "06_regular_usage_day28_reading"
  terminate_app

  ensure_app_data_files

  local articles
  local states
  local events
  local acquired_approx
  local unique_days

  articles="$(sqlite_query "SELECT COUNT(*) FROM ZGENERATEDCONTENT;")"
  states="$(sqlite_query "SELECT COUNT(*) FROM ZUSERWORDSTATE;")"
  events="$(sqlite_query "SELECT COUNT(*) FROM ZREVIEWEVENT;")"
  acquired_approx="$(sqlite_query "SELECT COUNT(DISTINCT ZLEMMA) FROM ZREVIEWEVENT WHERE ZGRADE >= 3 AND lower(ZREVIEWSTATE) IN ('again','hard','good','easy');")"
  unique_days="$(sqlite_query "SELECT COUNT(DISTINCT date(datetime(ZREVIEWDATE + 978307200, 'unixepoch', 'localtime'))) FROM ZREVIEWEVENT WHERE lower(ZREVIEWSTATE) LIKE 'session_%' OR lower(ZREVIEWSTATE) IN ('again','hard','good','easy');")"

  assert_eq "4" "$articles" "Day-28 burst articles"
  assert_eq "56" "$states" "Two-word-per-day state rows over 28 days"
  assert_eq "56" "$acquired_approx" "Acquired-word estimate for scenario"
  assert_eq "28" "$unique_days" "Active review days in scenario"
  if [[ "$events" -lt 56 ]]; then
    fail "Expected at least 56 review events, found $events"
  fi
  log "[PASS] Review event volume looks realistic => $events"

  launch_app --lexical-e2e-complete-onboarding --lexical-e2e-scenario-regular-2words-day28-articles4 --lexical-debug-open-stats
  sleep 4
  screenshot "07_regular_usage_day28_stats"
  terminate_app
}

main() {
  log "Artifacts directory: $ARTIFACT_DIR"
  boot_simulator
  build_app
  package_app_bundle

  test_onboarding_gate
  test_free_and_premium_gate_state
  test_pending_prompt_route_consumption
  test_regular_usage_day28_burst_perspective

  log "E2E run completed successfully"
  log "Report: $REPORT_FILE"
}

main "$@"
