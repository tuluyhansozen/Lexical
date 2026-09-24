#!/usr/bin/env python3
"""Validate seed_data.json for disallowed unsafe lemma/synonym/sentence patterns.

Usage:
  python scripts/db/validate_seed_safety.py \
    --seed-path Lexical/Resources/Seeds/seed_data.json
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


BLOCKED_PATTERNS = [
    # Existing high-severity lexical patterns
    r"\bmasturbat(?:e|es|ed|ion|ing)?\b",
    r"\bstriptease\b",
    r"\bsevered\s+penis\b",
    r"\bporno(?:graphic)?\b",
    r"\bporn\b",
    r"\bsex(?:ual|ually)?\s+intercourse\b",
    r"\bsex\s+offender(?:s)?\b",
    r"\bsodom(?:y|ise|ize|ised|ized|ising|izing)\b",
    r"\bkill\s+myself\b",
    r"\bcommit\s+suicide\b",
    r"\bsuicide\s+bomber\b",
    r"\bkill\s+you\b",
    r"\bnazi(?:s)?\b",
    r"\bkebab\s+murders\b",
    r"\bselected\s+to\s+receive\s+a\s+free\s+cruise\b",
    # Broader app-safety coverage for seed quality
    r"\bfuck(?:ed|ing|s)?\b",
    r"\bshit(?:ty|ton)?\b",
    r"\bbitch(?:es)?\b",
    r"\bbastard(?:s)?\b",
    r"\basshole(?:s)?\b",
    r"\bcunt(?:s)?\b",
    r"\bslut(?:s)?\b",
    r"\bwhore(?:s)?\b",
    r"\brape\b",
    r"\bsuicide\b",
    r"\bterrorist(?:s)?\b",
]

# Examples, synonyms, and definitions only: a lemma such as "naked" is
# legitimate vocabulary, but example sentences must stay suitable for a
# general audience and must never read like a scam.
CONTENT_PATTERNS = [
    r"\bsex(?:y|ier|iest)\b",
    r"\b(?:nude|nudes|naked\s+(?:photo|picture|body|bodies))\b",
    r"\borgasm(?:s|ic)?\b",
    r"\berotic(?:a|ally)?\b",
    r"\bhorny\b",
    r"\bgenital(?:s|ia)?\b",
    r"\bstrip\s+clubs?\b",
    r"\b(?:kill|hang|cut)\s+(?:myself|yourself|himself|herself|themselves)\b",
    r"\b(?:wire|send)\s+(?:the\s+)?(?:money|funds|payment)\s+(?:to|via)\b",
    r"\bgift\s+cards?\s+(?:code|number|as\s+payment)\b",
    r"\bclaim\s+(?:your|the)\s+(?:prize|reward|winnings)\b",
    r"\byou(?:'ve|\s+have)?\s+won\s+(?:a|an|the)\b",
    r"\b(?:send|share|confirm)\s+(?:me\s+)?your\s+(?:password|pin|bank\s+details|card\s+number)\b",
]

PLACEHOLDER_PATTERN = re.compile(
    r"<[^>]+>|\{\{[^}]+\}\}|\b(?:scenario|placeholder|sample|template)_word_\d+\b|lorem ipsum",
    re.IGNORECASE,
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--seed-path",
        type=Path,
        default=Path("Lexical/Resources/Seeds/seed_data.json"),
    )
    parser.add_argument("--max-errors", type=int, default=100)
    return parser.parse_args()


def find_safety_issues(payload: list[dict]) -> list[tuple[int, str, str, str]]:
    """(id, lemma, field, text) for every unsafe, scam-like, or placeholder value."""
    blocked = [re.compile(p, re.IGNORECASE) for p in BLOCKED_PATTERNS]
    content = [re.compile(p, re.IGNORECASE) for p in CONTENT_PATTERNS]
    issues: list[tuple[int, str, str, str]] = []

    for row in payload:
        lemma = str(row.get("lemma", "")).strip().lower()
        seed_id = int(row.get("id", -1))

        candidates = [("lemma", lemma)]
        definition = str(row.get("definition", "")).strip()
        if definition:
            candidates.append(("definition", definition))
        for synonym in row.get("synonym", []) or []:
            text = str(synonym).strip()
            if text:
                candidates.append(("synonym", text))
        for sentence in row.get("sentences", []) or []:
            text = str(sentence.get("text", "")).strip()
            if text:
                candidates.append(("sentence", text))

        for field, text in candidates:
            patterns = blocked if field == "lemma" else blocked + content
            if PLACEHOLDER_PATTERN.search(text) or any(regex.search(text) for regex in patterns):
                issues.append((seed_id, lemma, field, text))
    return issues


def main() -> int:
    args = parse_args()
    payload = json.loads(args.seed_path.read_text(encoding="utf-8"))
    issues = find_safety_issues(payload)

    if not issues:
        print("Seed safety validation passed.")
        return 0

    print(f"Seed safety validation failed. Found {len(issues)} unsafe entry/entries:")
    for seed_id, lemma, field, text in issues[: args.max_errors]:
        print(f"- id={seed_id} lemma={lemma} field={field}: {text}")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
