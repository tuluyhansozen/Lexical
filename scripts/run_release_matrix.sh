#!/bin/bash
# Runs every automated release gate for the current commit and writes
# $OUT/summary.tsv (gate, status, seconds, log). It keeps going after a
# failure so every gate gets a status, and exits non-zero unless all PASS.
#
#   SIM_ID       iPhone simulator for tests, e2e, and true UI (required)
#   IPAD_SIM_ID  iPad simulator for the adaptive true-UI pass (optional)
#   OUT          evidence directory (default /tmp/LexicalRelease-<sha>)
#   SIGNED=1     also build and verify a signed archive (needs the team's
#                signing assets); otherwise that gate is recorded BLOCKED
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR" || exit 2
SHA="$(git rev-parse HEAD)"
OUT="${OUT:-/tmp/LexicalRelease-${SHA:0:7}}"
SIM_ID="${SIM_ID:?set SIM_ID to an iPhone simulator id}"
DERIVED="$OUT/DerivedData"
ARCHIVE="$OUT/unsigned/Lexical.xcarchive"
SIGNED_ARCHIVE="$OUT/signed/Lexical.xcarchive"
mkdir -p "$OUT"
SUMMARY="$OUT/summary.tsv"
printf 'gate\tstatus\tseconds\tlog\n' >"$SUMMARY"
echo "$SHA" >"$OUT/sha.txt"
FAILED=0

# gate <name> <command...>: run, time, and record one gate.
gate() {
  local name="$1"
  shift
  local log="$OUT/$name.log" start status
  start=$(date +%s)
  echo "== $name"
  if "$@" >"$log" 2>&1; then status=PASS; else status=FAIL; FAILED=1; fi
  printf '%s\t%s\t%s\t%s\n' "$name" "$status" "$(($(date +%s) - start))" "$log" | tee -a "$SUMMARY"
}

blocked() {
  printf '%s\tBLOCKED\t0\t%s\n' "$1" "$2" | tee -a "$SUMMARY"
  FAILED=1
}

swift_test_clean() {
  swift test --scratch-path "$OUT/swift" || return 1
  ! grep -qi "unhandled" "$OUT/swift-test.log"
}

xcode() {
  xcodebuild -project Lexical.xcodeproj -scheme Lexical "$@"
}

gate swift-test swift_test_clean
gate swiftformat swiftformat --lint .
gate swiftlint python3 scripts/run_swiftlint.py
gate shellcheck bash -c "find scripts -name '*.sh' -print0 | xargs -0 shellcheck --severity=warning"
gate python-tests python3 -m unittest discover -s scripts/tests -p 'test_*.py'
gate python-db-tests env PYTHONPATH=scripts/db python3 -m unittest discover -s scripts/db -p 'test_*.py'
gate seed-gate python3 scripts/validate_seed.py
gate seed-safety python3 scripts/db/validate_seed_safety.py --seed-path Lexical/Resources/Seeds/seed_data.json
gate ui-metrics python3 scripts/audit_ui_metrics.py
gate localization env DERIVED_DATA_PATH="$DERIVED" bash scripts/verify_localization.sh check
gate xcode-test xcode -destination "platform=iOS Simulator,id=$SIM_ID" -derivedDataPath "$DERIVED" clean test
gate analyze xcode -configuration Debug -destination "generic/platform=iOS Simulator" -derivedDataPath "$DERIVED" analyze
gate unsigned-archive xcode -configuration Release -destination "generic/platform=iOS" -derivedDataPath "$OUT/archive-dd" \
  CODE_SIGNING_ALLOWED=NO archive -archivePath "$ARCHIVE"
gate unsigned-archive-bundle env EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0 bash scripts/verify_release_bundle.sh "$ARCHIVE"

if [[ "${SIGNED:-0}" == "1" ]]; then
  gate signed-archive xcode -configuration Release -destination "generic/platform=iOS" -derivedDataPath "$OUT/signed-dd" \
    -allowProvisioningUpdates archive -archivePath "$SIGNED_ARCHIVE"
  gate signed-archive-bundle env EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=1 bash scripts/verify_release_bundle.sh "$SIGNED_ARCHIVE"
else
  blocked signed-archive "no signing assets on this machine (set SIGNED=1 on a release machine)"
  blocked signed-archive-bundle "requires the signed archive"
fi

gate e2e env SIM_ID="$SIM_ID" DERIVED_DATA_PATH="$OUT/e2e-dd" ARTIFACT_DIR="$OUT/e2e" bash scripts/e2e/run.sh
gate true-ui env SIM_ID="$SIM_ID" IPAD_SIM_ID="${IPAD_SIM_ID:-}" DERIVED_DATA_PATH="$OUT/true-ui-dd" \
  ARTIFACT_DIR="$OUT/true-ui" bash scripts/ui_automation/run_true_ui.sh
gate clean-checkout env SIM_ID="$SIM_ID" bash scripts/verify_clean_checkout.sh

echo "summary: $SUMMARY"
exit "$FAILED"
