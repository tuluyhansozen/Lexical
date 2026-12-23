#!/usr/bin/env python3
"""Inventory fixed UI fonts and small interactive hit targets.

Findings must either be fixed or carry a justified allowlist entry in
scripts/ui_metrics_allowlist.json. Unlisted findings and stale allowlist
entries both fail, so the allowlist can only shrink or be re-justified.

Finding kinds:
  fixed-font   `.font(.system(size: N…))` – does not follow Dynamic Type.
  small-target `.frame(width|height|minWidth|minHeight: N)` with N < 44
               inside a declaration that contains an interactive element.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ALLOWLIST = ROOT / "scripts" / "ui_metrics_allowlist.json"
SCAN_DIRS = [ROOT / "Lexical" / "Features", ROOT / "LexicalCore" / "DesignSystem", ROOT / "LexicalWidget"]
MINIMUM_TARGET = 44.0

# Any fixed-size font construction: .font(.system(size:)), Font.system(size:)
# inside helpers or attributed strings, and the retired .display(size:).
FIXED_FONT = re.compile(r"\.system\(size:\s*([0-9.]+|[A-Za-z_][\w.* ]*)|\.display\(size:")
SMALL_FRAME = re.compile(r"\.frame\((?:width|height|minWidth|minHeight):\s*([0-9.]+)")
INTERACTIVE = re.compile(r"\b(Button|NavigationLink|Toggle|Slider|Stepper)\s*[({]|\.onTapGesture")
DECLARATION = re.compile(r"^\s*(?:@\w+\s+)*(?:public |private |fileprivate |internal )?(?:static )?(?:var|func|struct|init|let)\b|^\s*var body\b")


def indentation(line: str) -> int:
    return len(line) - len(line.lstrip(" "))


def enclosing_declaration(lines: list[str], index: int) -> tuple[int, str]:
    """Start line (0-based) and name of the declaration containing `index`."""
    depth = indentation(lines[index])
    for cursor in range(index, -1, -1):
        line = lines[cursor]
        if line.strip() and indentation(line) < depth and DECLARATION.match(line):
            return cursor, line.strip()
    return 0, "<file>"


def scan_file(path: Path) -> list[dict]:
    findings: list[dict] = []
    lines = path.read_text(encoding="utf-8").split("\n")
    relative = path.relative_to(ROOT).as_posix()
    for number, line in enumerate(lines):
        if FIXED_FONT.search(line):
            start, symbol = enclosing_declaration(lines, number)
            findings.append({"kind": "fixed-font", "file": relative, "symbol": symbol, "line": number + 1, "text": line.strip()})
        for match in SMALL_FRAME.finditer(line):
            if float(match.group(1)) >= MINIMUM_TARGET:
                continue
            start, symbol = enclosing_declaration(lines, number)
            block = "\n".join(lines[start:number + 1])
            if INTERACTIVE.search(block):
                findings.append({"kind": "small-target", "file": relative, "symbol": symbol, "line": number + 1, "text": line.strip()})
    return findings


def key(entry: dict) -> tuple[str, str, str, str]:
    return (entry["kind"], entry["file"], entry["symbol"], entry["text"])


def main() -> int:
    findings: list[dict] = []
    for directory in SCAN_DIRS:
        for path in sorted(directory.rglob("*.swift")):
            findings.extend(scan_file(path))

    allowlist = json.loads(ALLOWLIST.read_text(encoding="utf-8")) if ALLOWLIST.exists() else []
    allowed = {key(entry): entry for entry in allowlist}
    found = {key(entry): entry for entry in findings}

    unlisted = [entry for k, entry in found.items() if k not in allowed]
    stale = [entry for k, entry in allowed.items() if k not in found]
    missing_justification = [entry for entry in allowlist if not entry.get("justification", "").strip()]

    for entry in unlisted:
        print(f"UNLISTED {entry['kind']} {entry['file']}:{entry['line']} [{entry['symbol']}] {entry['text']}")
    for entry in stale:
        print(f"STALE    {entry['kind']} {entry['file']} [{entry['symbol']}] {entry['text']}")
    for entry in missing_justification:
        print(f"UNJUSTIFIED {entry['kind']} {entry['file']} [{entry['symbol']}]")

    print(
        f"ui metrics: {len(findings)} findings, {len(allowed)} allowlisted, "
        f"{len(unlisted)} unlisted, {len(stale)} stale, {len(missing_justification)} unjustified"
    )
    if "--write-allowlist" in sys.argv:
        merged = [
            {**entry, "justification": allowed.get(key(entry), {}).get("justification", "")}
            for entry in findings
        ]
        ALLOWLIST.write_text(json.dumps(merged, indent=2) + "\n", encoding="utf-8")
        print(f"wrote {ALLOWLIST.relative_to(ROOT)} ({len(merged)} entries)")
        return 0
    return 1 if unlisted or stale or missing_justification else 0


if __name__ == "__main__":
    sys.exit(main())
