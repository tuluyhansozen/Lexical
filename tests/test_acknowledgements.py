#!/usr/bin/env python3
"""Every data source whose licence requires attribution ships in Acknowledgements.plist."""

from __future__ import annotations

import plistlib
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPORT = ROOT / "docs" / "word_db_quality_report.md"
ACKNOWLEDGEMENTS = ROOT / "Lexical" / "Resources" / "Acknowledgements.plist"


def provenance_rows() -> list[dict[str, str]]:
    lines = REPORT.read_text(encoding="utf-8").splitlines()
    start = lines.index("## Provenance inventory")
    header: list[str] = []
    rows: list[dict[str, str]] = []
    for line in lines[start + 1:]:
        if line.startswith("## "):
            break
        if not line.startswith("|") or set(line.replace("|", "").strip()) <= {"-", " "}:
            continue
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if not header:
            header = cells
        else:
            rows.append(dict(zip(header, cells)))
    return rows


class AcknowledgementsTests(unittest.TestCase):
    def test_attribution_required_sources_are_acknowledged(self) -> None:
        rows = provenance_rows()
        self.assertGreater(len(rows), 5, "the provenance table was not found")
        required = {
            re.sub(r"[`\s]", "", row["id"])
            for row in rows
            if row["Attribution required"].lower().startswith("yes") and "covered by" not in row["Attribution required"]
        }
        shipped = {entry["id"] for entry in plistlib.loads(ACKNOWLEDGEMENTS.read_bytes())}
        self.assertTrue(required, "no source is marked as requiring attribution")
        self.assertEqual(required - shipped, set(), "sources needing attribution missing from Acknowledgements.plist")

    def test_every_acknowledgement_has_a_notice_and_licence_link(self) -> None:
        for entry in plistlib.loads(ACKNOWLEDGEMENTS.read_bytes()):
            with self.subTest(source=entry.get("id")):
                self.assertTrue(entry["notice"].strip())
                self.assertTrue(entry["license"].strip())
                self.assertTrue(entry["licenseURL"].startswith("https://"))


if __name__ == "__main__":
    unittest.main()
