#!/usr/bin/env python3
"""Localization audit, driven by scripts/verify_localization.sh.

Reads the `__PotentialKeys` tables xcstringstool extracted for each target,
keeps the literals that read like user-facing prose, drops the ones that
sit in logs, previews, tests, or data that never reaches the screen, and
fails on anything left that is not justified in
scripts/localization_allowlist.json. Also fails when LexicalCore localizes
without naming its bundle, and when a catalog carries stale entries.

Usage: audit_localization.py <work-dir> [--write-allowlist]
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ALLOWLIST = ROOT / "scripts" / "localization_allowlist.json"
CATALOGS = [
    ROOT / "Lexical" / "Resources" / "Localizable.xcstrings",
    ROOT / "LexicalCore" / "Resources" / "Localizable.xcstrings",
    ROOT / "LexicalWidget" / "Localizable.xcstrings",
]
# Whole files whose literals never reach the screen: model prompts, test
# scaffolding, generation heuristics.
NON_UI_FILES = {
    "Lexical/App/E2ETestLaunchConfigurator.swift",
    "LexicalCore/Services/Articles/ArticlePromptPlanner.swift",
    "LexicalCore/Services/Articles/ArticleGenerator.swift",
    "LexicalCore/Services/Articles/MockLLMProvider.swift",
    "LexicalCore/Services/Learning/OnboardingRankAssessmentService.swift",
    "LexicalCore/Services/Articles/ArticleConstraintsEvaluator.swift",
    "LexicalCore/Services/Articles/AdaptivePromptBuilder.swift",
}
# A literal whose call site matches one of these is not shown to the learner.
NON_UI_CONTEXT = re.compile(
    r"\bprint\(|\bdebugPrint\(|\bNSLog\(|\blogger\b|\bLogger\(|\bos_log|\bassert(?:ionFailure)?\(|\bprecondition|\bfatalError\(|"
    r"accessibilityIdentifier\(|\bXCT|sqlite3_|NSRegularExpression\(|\bRegex\(|pattern:|\bURL\(string:|forKey:|"
    r"\.rawValue|LocalizedStringResource\b|IntentDescription\(|TypeDisplayRepresentation\(|\bcomment:|CFBundle|"
    r"userInfo\[|\bformat\b|DateFormatter|dateFormat|\bkeyPath\b|Notification\.Name|CKRecord|\.stringsdata|xcstrings|"
    r"subdirectory:|appendingPathComponent|forHTTPHeaderField|\"Authorization\"|query:|\bstatic let key\b|method:|forResource:"
)
PROSE = re.compile(r"[a-z]")
LOCALIZING_CALL = re.compile(
    r"\bText\(\s*\"|\bString\(localized:|\bAttributedString\(localized:|\bLocalizedStringResource\(|"
    r"\bIntentDialog\(\s*\"|\.result\(dialog:\s*\"|\bLabel\(\s*\"|\bButton\(\s*\"|\bToggle\(\s*\"|"
    r"\.navigationTitle\(\s*\"|\.accessibilityLabel\(\s*\"|\.accessibilityHint\(\s*\"|\.accessibilityValue\(\s*\""
)


# One capitalised word ("Learn", "Selected", "Restoring...") is UI copy just as
# often as a sentence is; identifiers are lower-case, dotted, or snake_case.
SINGLE_WORD = re.compile(r"^[A-Z][a-z]+[.!?…]*$")
# Upper-case headings ("NEXT UP") are copy too; short upper-case tokens are codes.
SHOUTED = re.compile(r"^[A-Z]{3,}(?: [A-Z]+)*[.!?…]*$")
HEX_COLOR = re.compile(r"^[0-9A-F]{6}(?:[0-9A-F]{2})?$")


def prose_like(key: str) -> bool:
    stripped = key.strip()
    if SINGLE_WORD.match(stripped) or (SHOUTED.match(stripped) and not HEX_COLOR.match(stripped)):
        return True
    words = stripped.replace("%arg", "").strip()
    return bool(PROSE.search(words)) and " " in words and not stripped.startswith(("http", "-", "\\"))


def preview_ranges(lines: list[str]) -> list[tuple[int, int]]:
    """Line ranges (0-based, inclusive) of `#Preview` and `*Previews` blocks."""
    ranges: list[tuple[int, int]] = []
    for index, line in enumerate(lines):
        if not (line.lstrip().startswith("#Preview") or re.match(r"\s*(?:private )?struct \w*Preview", line)):
            continue
        depth = 0
        for cursor in range(index, len(lines)):
            depth += lines[cursor].count("{") - lines[cursor].count("}")
            if depth <= 0 and cursor > index:
                ranges.append((index, cursor))
                break
    return ranges


CONTINUES = ("(", ",", "+", "?", ":", "=", "[", "??")


def call_context(lines: list[str], index: int) -> str:
    """The statement a literal belongs to: its line plus the lines it continues."""
    start = index
    while start > 0:
        above = lines[start - 1].rstrip()
        here = lines[start].lstrip()
        if above.endswith(CONTINUES) or here.startswith(("+", "?", ":", ".", ")")):
            start -= 1
        else:
            break
    return "\n".join(lines[start:index + 1])


def compiled_locations(work: Path) -> set[tuple[str, int]]:
    """(file, line) of every literal the compiler extracted as localizable."""
    locations: set[tuple[str, int]] = set()
    for stringsdata in work.glob("*/compiled/*.stringsdata"):
        data = json.loads(stringsdata.read_text())
        source = Path(data["source"]).resolve()
        if not source.is_relative_to(ROOT):
            continue  # generated sources in DerivedData
        source = source.relative_to(ROOT).as_posix()
        for entries in data["tables"].values():
            for entry in entries:
                locations.add((source, entry["location"]["startingLine"]))
    return locations


def potential_findings(work: Path) -> list[dict]:
    findings: list[dict] = []
    localized = compiled_locations(work)
    for stringsdata in sorted(work.glob("*/potential/*.stringsdata")):
        data = json.loads(stringsdata.read_text())
        # Resolve symlinks (/var -> /private/var) so paths compare with ROOT.
        source = Path(data["source"]).resolve()
        relative = source.relative_to(ROOT).as_posix()
        if relative in NON_UI_FILES:
            continue
        lines = source.read_text(encoding="utf-8").split("\n")
        previews = preview_ranges(lines)
        for entry in data["tables"].get("__PotentialKeys", []):
            key = entry["key"]
            index = entry["location"]["startingLine"] - 1
            if not prose_like(key) or (relative, index + 1) in localized:
                continue
            if any(start <= index <= end for start, end in previews):
                continue
            context = call_context(lines, index)
            if NON_UI_CONTEXT.search(context) or context.lstrip().startswith("//"):
                continue
            findings.append({"kind": "unlocalized", "file": relative, "line": index + 1, "text": key})
    return findings


def bundle_findings() -> list[dict]:
    """LexicalCore localization calls that do not name `bundle:`."""
    findings: list[dict] = []
    for path in sorted((ROOT / "LexicalCore").rglob("*.swift")):
        lines = path.read_text(encoding="utf-8").split("\n")
        relative = path.relative_to(ROOT).as_posix()
        previews = preview_ranges(lines)
        for index, line in enumerate(lines):
            if not LOCALIZING_CALL.search(line) or any(start <= index <= end for start, end in previews):
                continue
            statement = "\n".join(lines[index:index + 3])
            if "bundle:" in statement:
                continue
            findings.append({"kind": "missing-bundle", "file": relative, "line": index + 1, "text": line.strip()})
    return findings


def stale_findings() -> list[dict]:
    findings: list[dict] = []
    for catalog in CATALOGS:
        strings = json.loads(catalog.read_text()).get("strings", {})
        for key, entry in strings.items():
            if entry.get("extractionState") == "stale":
                findings.append({"kind": "stale-catalog-entry", "file": catalog.relative_to(ROOT).as_posix(), "line": 0, "text": key})
    return findings


def identity(finding: dict) -> tuple:
    return (finding["kind"], finding["file"], finding["text"])


def main() -> int:
    work = Path(sys.argv[1])
    write = "--write-allowlist" in sys.argv[2:]
    findings = potential_findings(work) + bundle_findings() + stale_findings()
    allowlist = json.loads(ALLOWLIST.read_text()) if ALLOWLIST.exists() else []
    allowed = {identity(entry): entry for entry in allowlist}
    found = {identity(finding) for finding in findings}

    problems = 0
    for finding in findings:
        entry = allowed.get(identity(finding))
        if entry is None:
            problems += 1
            print(f"UNLISTED {finding['kind']} {finding['file']}:{finding['line']} {finding['text'][:100]!r}")
        elif not entry.get("justification", "").strip():
            problems += 1
            print(f"UNJUSTIFIED {finding['kind']} {finding['file']}:{finding['line']} {finding['text'][:100]!r}")
    for key in allowed:
        if key not in found:
            problems += 1
            print(f"STALE allowlist entry {key[0]} {key[1]} {key[2][:100]!r}")

    if write:
        merged = []
        for finding in findings:
            entry = allowed.get(identity(finding), {})
            merged.append({**{k: finding[k] for k in ("kind", "file", "line", "text")}, "justification": entry.get("justification", "")})
        ALLOWLIST.write_text(json.dumps(merged, indent=2, ensure_ascii=False) + "\n")
        print(f"wrote {ALLOWLIST.relative_to(ROOT)} ({len(merged)} entries)")
        return 0

    print(f"localization audit: {len(findings)} findings, {len(findings) - problems} allowlisted, {problems} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
