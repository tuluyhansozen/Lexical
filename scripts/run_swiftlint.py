#!/usr/bin/env python3
"""Run SwiftLint with a checkout-portable baseline."""

from __future__ import annotations

import json
import os
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
BASELINE = ROOT / ".swiftlint-baseline.json"
PLACEHOLDER = "file:///__LEXICAL_ROOT__/"


def materialize_baseline(destination: Path) -> None:
    violations = json.loads(BASELINE.read_text(encoding="utf-8"))
    root_uri = f"{ROOT.as_uri()}/"

    for entry in violations:
        location = entry["violation"]["location"]
        file_uri = location.get("file", "")
        if not file_uri.startswith(PLACEHOLDER):
            raise ValueError(
                "SwiftLint baseline contains a machine-specific path: "
                f"{file_uri}"
            )
        location["file"] = file_uri.replace(PLACEHOLDER, root_uri, 1)

    destination.write_text(
        json.dumps(violations, separators=(",", ":")),
        encoding="utf-8",
    )


def main() -> int:
    with tempfile.NamedTemporaryFile(suffix=".json") as temporary_baseline:
        materialize_baseline(Path(temporary_baseline.name))
        command = [
            os.environ.get("SWIFTLINT", "swiftlint"),
            "lint",
            "--strict",
            "--baseline",
            temporary_baseline.name,
            "--config",
            str(ROOT / ".swiftlint.yml"),
        ]
        return subprocess.run(command, cwd=ROOT, check=False).returncode


if __name__ == "__main__":
    raise SystemExit(main())
