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

echo "release bundle hygiene passed: $app_path"
