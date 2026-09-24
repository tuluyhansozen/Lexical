#!/bin/bash
# Localization gate.
#   scripts/verify_localization.sh [check|update] [--no-build]
#   check  (default): fail if a String Catalog is out of date with the strings
#                     the compiler extracted, if user-facing prose is not
#                     localized, or if LexicalCore localizes without its bundle.
#   update:           rewrite the catalogs from the compiler output first.
#   --no-build:       reuse stringsdata already in $DERIVED_DATA_PATH.
#   --write-allowlist: record current audit findings (keeping justifications).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-/tmp/LexicalCodexTask9}"
MODE="check"
BUILD=1
AUDIT_ARGS=()
for arg in "$@"; do
  case "$arg" in
    check|update) MODE="$arg" ;;
    --no-build) BUILD=0 ;;
    --write-allowlist) AUDIT_ARGS+=("$arg") ;;
    *) echo "usage: $0 [check|update] [--no-build] [--write-allowlist]" >&2; exit 2 ;;
  esac
done
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if (( BUILD )); then
  # SWIFT_EMIT_LOC_STRINGS makes swiftc write one .stringsdata per source file.
  xcodebuild -project "$ROOT_DIR/Lexical.xcodeproj" -scheme Lexical \
    -destination "generic/platform=iOS Simulator" -derivedDataPath "$DERIVED_DATA_PATH" \
    build >"$WORK/build.log" 2>&1 || { tail -n 60 "$WORK/build.log"; echo "localization: build failed" >&2; exit 1; }
fi

INTERMEDIATES="$DERIVED_DATA_PATH/Build/Intermediates.noindex/Lexical.build/Debug-iphonesimulator"

sync_catalog() {
  local target="$1" folder="$2" catalog="$3"
  local stringsdata_dir="$INTERMEDIATES/$target.build/Objects-normal/arm64"
  compgen -G "$stringsdata_dir/*.stringsdata" >/dev/null || { echo "localization: no stringsdata for $target in $stringsdata_dir" >&2; exit 1; }
  # xcstringstool syncs the table named after the file, so keep the name.
  mkdir -p "$WORK/$target/synced" "$WORK/$target/potential" "$WORK/$target/compiled"
  cp "$stringsdata_dir"/*.stringsdata "$WORK/$target/compiled/"
  cp "$ROOT_DIR/$catalog" "$WORK/$target/synced/Localizable.xcstrings"
  xcrun xcstringstool sync "$WORK/$target/synced/Localizable.xcstrings" --stringsdata "$stringsdata_dir"/*.stringsdata
  if [[ "$MODE" == "update" ]]; then
    cp "$WORK/$target/synced/Localizable.xcstrings" "$ROOT_DIR/$catalog"
  elif ! cmp -s "$WORK/$target/synced/Localizable.xcstrings" "$ROOT_DIR/$catalog"; then
    echo "localization: $catalog is out of date; run scripts/verify_localization.sh update" >&2
    diff "$ROOT_DIR/$catalog" "$WORK/$target/synced/Localizable.xcstrings" | head -n 40 >&2 || true
    exit 1
  fi
  # Every literal that could be a key, for the unlocalized-prose audit.
  find "$ROOT_DIR/$folder" -name '*.swift' -print0 |
    xargs -0 xcrun xcstringstool extract --SwiftUI --modern-localizable-strings --all-potential-swift-keys -o "$WORK/$target/potential" >/dev/null 2>&1
}

sync_catalog Lexical Lexical Lexical/Resources/Localizable.xcstrings
sync_catalog LexicalCore LexicalCore LexicalCore/Resources/Localizable.xcstrings
sync_catalog LexicalWidget LexicalWidget LexicalWidget/Localizable.xcstrings

python3 "$ROOT_DIR/scripts/audit_localization.py" "$WORK" "${AUDIT_ARGS[@]+"${AUDIT_ARGS[@]}"}"
echo "localization: catalogs in sync, no unlocalized prose, LexicalCore bundles named"
