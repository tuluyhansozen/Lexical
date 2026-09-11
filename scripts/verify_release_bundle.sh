#!/usr/bin/env bash

set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "usage: $0 <path-to-app-or-xcarchive>" >&2
    exit 2
fi

input_path=$1

if [[ ! -e "$input_path" ]]; then
    echo "bundle input does not exist: $input_path" >&2
    exit 2
fi

if [[ "$input_path" == *.app && -d "$input_path" ]]; then
    app_path=$input_path
elif [[ "$input_path" == *.xcarchive && -d "$input_path" ]]; then
    applications_path="$input_path/Products/Applications"
    if [[ ! -d "$applications_path" ]]; then
        echo "archive has no Products/Applications directory: $input_path" >&2
        exit 2
    fi

    app_paths=()
    while IFS= read -r candidate; do
        app_paths+=("$candidate")
    done < <(
        find "$applications_path" -mindepth 1 -maxdepth 1 \
            -type d -name '*.app' -print
    )

    if [[ ${#app_paths[@]} -ne 1 ]]; then
        echo "archive must contain exactly one application: $input_path" >&2
        exit 2
    fi
    app_path=${app_paths[0]}
else
    echo "expected an .app or .xcarchive directory: $input_path" >&2
    exit 2
fi

forbidden_artifacts=()
while IFS= read -r artifact; do
    forbidden_artifacts+=("$artifact")
done < <(
    find "$app_path" \
        \( \
            \( \
                -type f \
                \( \
                    -iname '*.p12' -o \
                    -iname '*.jsonl' -o \
                    -iname '*.log' -o \
                    -iname '*backup*.json' -o \
                    -iname 'seed_data_*.json' -o \
                    -iname 'roots_*.json' -o \
                    -iname '*.storekit' \
                \) \
            \) -o \
            \( -path "$app_path/tmp/*" \) -o \
            \( -path "$app_path/*/tmp/*" \) -o \
            \( -path "$app_path/.tmp/*" \) -o \
            \( -path "$app_path/*/.tmp/*" \) \
        \) \
        -print
)

if [[ ${#forbidden_artifacts[@]} -gt 0 ]]; then
    echo "forbidden release artifacts found:" >&2
    for artifact in "${forbidden_artifacts[@]}"; do
        echo "  ${artifact#"$app_path"/}" >&2
    done
    exit 1
fi

for canonical_resource in seed_data.json roots.json; do
    resource_count=$(
        find "$app_path" -type f -name "$canonical_resource" -print |
            wc -l |
            tr -d '[:space:]'
    )

    if [[ "$resource_count" != "1" ]]; then
        echo \
            "expected exactly one $canonical_resource, found $resource_count" \
            >&2
        exit 1
    fi
done

info_plist="$app_path/Info.plist"
privacy_manifest="$app_path/PrivacyInfo.xcprivacy"

if [[ ! -f "$info_plist" ]]; then
    echo "application Info.plist is missing" >&2
    exit 1
fi

if [[ ! -f "$privacy_manifest" ]]; then
    echo "privacy manifest is missing from the application bundle" >&2
    exit 1
fi

entitlements_plist=$(mktemp)
widget_entitlements_plist=$(mktemp)
trap 'rm -f "$entitlements_plist" "$widget_entitlements_plist"' EXIT

if ! /usr/bin/codesign -d --entitlements :- "$app_path" \
    >"$entitlements_plist" 2>/dev/null; then
    echo "unable to read application entitlements" >&2
    exit 1
fi

widget_info_plist=""
if [[ "${EXPECT_WIDGET:-0}" == "1" ]]; then
    widget_paths=()
    while IFS= read -r candidate; do
        widget_paths+=("$candidate")
    done < <(
        find "$app_path/PlugIns" -mindepth 1 -maxdepth 1 \
            -type d -name '*.appex' -print 2>/dev/null
    )

    if [[ ${#widget_paths[@]} -ne 1 ]]; then
        echo "expected exactly one embedded widget extension" >&2
        exit 1
    fi

    widget_path=${widget_paths[0]}
    widget_info_plist="$widget_path/Info.plist"
    if ! /usr/bin/codesign -d --entitlements :- "$widget_path" \
        >"$widget_entitlements_plist" 2>/dev/null; then
        echo "unable to read widget entitlements" >&2
        exit 1
    fi
fi

python3 - \
    "$info_plist" \
    "$privacy_manifest" \
    "$entitlements_plist" \
    "$widget_info_plist" \
    "$widget_entitlements_plist" \
    "${EXPECT_PRODUCTION_ENTITLEMENTS:-1}" <<'PY'
from __future__ import annotations

import plistlib
import sys
from pathlib import Path
from typing import Any


def fail(message: str) -> None:
    print(message, file=sys.stderr)
    raise SystemExit(1)


def read_plist(path: str, label: str) -> dict[str, Any]:
    try:
        with Path(path).open("rb") as file:
            value = plistlib.load(file)
    except (OSError, plistlib.InvalidFileException) as error:
        fail(f"{label} is unreadable: {error}")
    if not isinstance(value, dict):
        fail(f"{label} must contain a dictionary")
    return value


def version_tuple(raw_value: object) -> tuple[int, ...]:
    try:
        return tuple(int(part) for part in str(raw_value).split("."))
    except ValueError:
        fail(f"MinimumOSVersion is invalid: {raw_value}")


info_path, privacy_path, entitlements_path, widget_info_path, \
    widget_entitlements_path, expect_production_entitlements = sys.argv[1:]

info = read_plist(info_path, "application Info.plist")
ats = info.get("NSAppTransportSecurity", {})
if ats.get("NSAllowsLocalNetworking") or ats.get("NSAllowsArbitraryLoads"):
    fail("Release must not allow local networking or arbitrary loads")

# Scan the app and embedded framework executables, including Swift type
# metadata that survives optimized Release builds. Never scan source files.
for binary_info in Path(info_path).parent.rglob("Info.plist"):
    metadata = read_plist(str(binary_info), "bundle Info.plist")
    executable = metadata.get("CFBundleExecutable")
    if not isinstance(executable, str):
        continue
    binary = binary_info.parent / executable
    if binary.is_file() and b"MockLLMProvider" in binary.read_bytes():
        fail(f"Release contains MockLLMProvider: {binary.name}")

url_types = info.get("CFBundleURLTypes", [])
schemes = {
    scheme
    for item in url_types
    if isinstance(item, dict)
    for scheme in item.get("CFBundleURLSchemes", [])
    if isinstance(scheme, str)
}
if "lexical" not in schemes:
    fail("application Info.plist is missing the lexical URL scheme")

icons = info.get("CFBundleIcons")
if not isinstance(icons, dict) or not isinstance(
    icons.get("CFBundlePrimaryIcon"),
    dict,
):
    fail("application Info.plist is missing primary app icon metadata")

minimum_os = info.get("MinimumOSVersion")
if minimum_os is None or version_tuple(minimum_os) < (17, 0):
    fail(f"MinimumOSVersion must be at least 17.0; found {minimum_os}")

privacy = read_plist(privacy_path, "privacy manifest")
if privacy.get("NSPrivacyTracking") is not False:
    fail("privacy manifest must set NSPrivacyTracking to false")

collected_data = privacy.get("NSPrivacyCollectedDataTypes")
if not isinstance(collected_data, list) or not collected_data:
    fail("privacy manifest must declare collected data types")

declared_data_types = {
    item.get("NSPrivacyCollectedDataType")
    for item in collected_data
    if isinstance(item, dict)
}
required_data_types = {
    "NSPrivacyCollectedDataTypeOtherUserContent",
    "NSPrivacyCollectedDataTypeProductInteraction",
    "NSPrivacyCollectedDataTypePurchaseHistory",
    "NSPrivacyCollectedDataTypeUserID",
}
missing_data_types = required_data_types - declared_data_types
if missing_data_types:
    fail(
        "privacy manifest is missing collected data types: "
        + ", ".join(sorted(missing_data_types))
    )

accessed_apis = privacy.get("NSPrivacyAccessedAPITypes")
if not isinstance(accessed_apis, list) or not accessed_apis:
    fail("privacy manifest must declare required-reason API use")

user_defaults_reasons: set[str] = set()
for item in accessed_apis:
    if not isinstance(item, dict):
        continue
    if (
        item.get("NSPrivacyAccessedAPIType")
        == "NSPrivacyAccessedAPICategoryUserDefaults"
    ):
        user_defaults_reasons.update(
            reason
            for reason in item.get("NSPrivacyAccessedAPITypeReasons", [])
            if isinstance(reason, str)
        )

required_reasons = {"CA92.1", "1C8F.1"}
if not required_reasons.issubset(user_defaults_reasons):
    fail(
        "privacy manifest must declare UserDefaults reasons "
        "CA92.1 and 1C8F.1"
    )

if expect_production_entitlements == "1":
    entitlements = read_plist(
        entitlements_path,
        "application entitlements",
    )
    required_entitlements: dict[str, object] = {
        "com.apple.security.application-groups": [
            "group.com.lexical.Lexical"
        ],
        "com.apple.developer.icloud-services": ["CloudKit"],
        "com.apple.developer.icloud-container-identifiers": [
            "iCloud.com.lexical.app"
        ],
        "com.apple.developer.icloud-container-environment": "Production",
        "com.apple.developer.applesignin": ["Default"],
        "com.apple.developer.devicecheck.appattest-environment":
            "production",
        "aps-environment": "production",
    }
    for key, expected_value in required_entitlements.items():
        if entitlements.get(key) != expected_value:
            fail(
                f"application entitlement {key} must be "
                f"{expected_value!r}; found {entitlements.get(key)!r}"
            )

if widget_info_path:
    widget_info = read_plist(widget_info_path, "widget Info.plist")
    extension = widget_info.get("NSExtension")
    extension_point = (
        extension.get("NSExtensionPointIdentifier")
        if isinstance(extension, dict)
        else None
    )
    if extension_point != "com.apple.widgetkit-extension":
        fail("widget must declare com.apple.widgetkit-extension")

    widget_minimum_os = widget_info.get("MinimumOSVersion")
    if (
        widget_minimum_os is None
        or version_tuple(widget_minimum_os) < (17, 0)
    ):
        fail(
            "widget MinimumOSVersion must be at least 17.0; "
            f"found {widget_minimum_os}"
        )

    # Simulator signatures carry no entitlements; only a signed archive
    # proves them, so the widget app-group check follows the same flag as
    # the app entitlement check.
    if expect_production_entitlements == "1":
        widget_entitlements = read_plist(
            widget_entitlements_path,
            "widget entitlements",
        )
        if widget_entitlements.get(
            "com.apple.security.application-groups"
        ) != ["group.com.lexical.Lexical"]:
            fail(
                "widget entitlement com.apple.security.application-groups "
                "must contain group.com.lexical.Lexical"
            )
PY

echo "release bundle hygiene passed: $app_path"
