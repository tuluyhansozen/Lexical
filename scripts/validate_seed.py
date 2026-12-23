#!/usr/bin/env python3
"""
Lexical Seed Database Release Gate
==================================
Fails when the canonical seed (seed_data.json + roots.json) has any
release-blocking finding. Every rule's threshold is zero.

The deterministic rules here are shared with scripts/db/clean_seed_quality.py,
which repairs what can be repaired without new content.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Sequence

sys.path.insert(0, str(Path(__file__).resolve().parent / "db"))
from validate_seed_safety import find_safety_issues  # noqa: E402

DEFAULT_SEED_FILE = Path("Lexical/Resources/Seeds/seed_data.json")
DEFAULT_ROOTS_FILE = Path("Lexical/Resources/Seeds/roots.json")
WORD_RE = re.compile(r"[A-Za-z]+(?:'[A-Za-z]+)?")
VOWELS = "aeiou"

# Production IPA schema: one phonemic transcription between slashes, no
# phonetic brackets, digits, or alternatives.
IPA_RE = re.compile(r"^/[^/\[\]\s,](?:[^/\[\],]*[^/\[\]\s,])?/$")

# Example sentences must be natural, lemma-specific text.
MIN_EXAMPLE_TOKENS = 6
MAX_EXAMPLE_TOKENS = 35
MAX_EXAMPLES = 3
# A sentence skeleton (the sentence with its target word blanked) reused by
# this many different words is a fill-in template, not an example.
TEMPLATE_MIN_ENTRIES = 3
KNOWN_TEMPLATE_PATTERNS = [
    re.compile(pattern, re.IGNORECASE)
    for pattern in (
        r"^In class today, we practiced the word .+ in a clear context\.$",
        r"^Students wrote one sentence with .+ to improve recall and accuracy\.$",
        r"^In review, I used .+ in a clear sentence\.$",
        r"^The final explanation felt .+ after careful revision\.$",
    )
]

# Dictionary quotations and dialogue transcripts are not learner examples:
# elided quotes, verse line breaks, non-Latin script, and "Speaker:" labels.
QUOTATION_ARTIFACT_PATTERNS = [
    re.compile(r"\[\s*(?:…|\.\.\.)\s*\]"),
    re.compile(r"\S\s?/\s+\w"),
    re.compile(r"[\u0370-\u03FF\u0400-\u04FF\u0590-\u05FF\u0600-\u06FF\u4E00-\u9FFF]"),
    re.compile(r"^[A-Z][\w-]*(?:\s[A-Z][\w-]*)?:\s"),
]

# Examples rejected in the 2026-09-25 manual review (song lyrics, a novel
# quotation, archaic text, innuendo, nonsense). They must never come back.
REVIEW_REJECTED_EXAMPLES = frozenset({
    "Which day do you prefer, the before or the after, when considering important decisions?",
    "In the clearing stands a boxer and a fighter by his trade",
    "it becommeth sweeter than it should be, and loseth the kind tast.",
    "\"Would you think it forward of me to kiss you?\" asked Tristran.",
    "And she said, \"We are all prisoners here, Of our own device\"",
    "I could care less how she perform when she in the bed",
})

GATE_RULES = (
    "duplicate_id",
    "duplicate_lemma",
    "missing_definition",
    "missing_rank",
    "missing_ipa",
    "malformed_ipa",
    "unsafe_content",
    "cloze_mismatch",
    "example_missing_target",
    "example_empty",
    "example_length",
    "example_template",
    "example_quotation",
    "example_rejected_in_review",
    "example_duplicate",
    "too_many_examples",
    "duplicate_root_id",
    "empty_root",
    "broken_root_reference",
)


@dataclass
class SeedFindings:
    total_entries: int = 0
    total_examples: int = 0
    entries_without_examples: int = 0
    proper_noun_pos_entries: int = 0
    counts: Counter = field(default_factory=Counter)
    samples: dict[str, list[str]] = field(default_factory=lambda: defaultdict(list))

    def add(self, rule: str, detail: str) -> None:
        self.counts[rule] += 1
        if len(self.samples[rule]) < 5:
            self.samples[rule].append(detail)

    @property
    def blocking(self) -> list[str]:
        return [rule for rule in GATE_RULES if self.counts[rule] > 0]


def parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Release gate for Lexical seed_data.json and roots.json")
    parser.add_argument("--seed-path", type=Path, default=DEFAULT_SEED_FILE)
    parser.add_argument("--roots-path", type=Path, default=DEFAULT_ROOTS_FILE)
    return parser.parse_args(argv)


def load_json_list(path: Path) -> list[dict[str, Any]]:
    if not path.exists():
        raise FileNotFoundError(f"File not found at {path}")
    raw = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(raw, list):
        raise ValueError(f"{path} root must be a JSON array")
    return [entry for entry in raw if isinstance(entry, dict)]


def tokenize_words(text: str) -> list[str]:
    return WORD_RE.findall(text)


def lemma_forms(lemma: str) -> set[str]:
    """The lemma and its regular inflections (plural, past, participle, comparative)."""
    base = lemma.lower()
    forms = {base, base + "s", base + "es", base + "ed", base + "d", base + "ing", base + "er", base + "est", base + "'s"}
    if base.endswith("y") and len(base) > 1 and base[-2] not in VOWELS:
        stem = base[:-1]
        forms |= {stem + "ies", stem + "ied", stem + "ier", stem + "iest"}
    if base.endswith("e"):
        forms |= {base[:-1] + "ing", base[:-1] + "ed"}
    if base.endswith("ie"):
        forms.add(base[:-2] + "ying")
    if len(base) >= 3 and base[-1] not in VOWELS + "wxy" and base[-2] in VOWELS and base[-3] not in VOWELS:
        forms |= {base + base[-1] + suffix for suffix in ("ed", "ing", "er", "est")}
    return forms


def find_cloze_index(lemma: str, text: str) -> int | None:
    """Index of the first word token that is the lemma or a regular inflection of it."""
    forms = lemma_forms(lemma.strip())
    for idx, token in enumerate(tokenize_words(text)):
        if token.lower() in forms:
            return idx
    return None


def sentence_skeleton(lemma: str, text: str) -> str:
    tokens = tokenize_words(text)
    target = find_cloze_index(lemma, text)
    return " ".join("_" if idx == target else token.lower() for idx, token in enumerate(tokens))


def template_skeletons(rows: Sequence[dict[str, Any]]) -> set[str]:
    """Skeletons shared by at least TEMPLATE_MIN_ENTRIES different words."""
    owners: dict[str, set[str]] = defaultdict(set)
    for entry in rows:
        lemma = str(entry.get("lemma") or "")
        for sentence in entry.get("sentences") or []:
            if isinstance(sentence, dict):
                owners[sentence_skeleton(lemma, str(sentence.get("text") or ""))].add(lemma)
    return {skeleton for skeleton, lemmas in owners.items() if len(lemmas) >= TEMPLATE_MIN_ENTRIES}


def is_template_sentence(lemma: str, text: str, templates: set[str]) -> bool:
    return sentence_skeleton(lemma, text) in templates or any(p.match(text) for p in KNOWN_TEMPLATE_PATTERNS)


def is_quotation_artifact(text: str) -> bool:
    return any(pattern.search(text) for pattern in QUOTATION_ARTIFACT_PATTERNS)


def ipa_is_valid(value: Any) -> bool:
    text = str(value or "").strip()
    return bool(IPA_RE.match(text)) and not re.search(r"\d", text)


def check_examples(entry: dict[str, Any], templates: set[str], findings: SeedFindings) -> None:
    lemma = str(entry.get("lemma") or "").strip()
    label = f"id={entry.get('id')} {lemma}"
    sentences = entry.get("sentences") or []
    if len(sentences) > MAX_EXAMPLES:
        findings.add("too_many_examples", f"{label}: {len(sentences)}")
    if not sentences:
        findings.entries_without_examples += 1

    seen: set[str] = set()
    for sentence in sentences:
        findings.total_examples += 1
        text = str(sentence.get("text") or "").strip() if isinstance(sentence, dict) else ""
        if not text:
            findings.add("example_empty", label)
            continue
        tokens = tokenize_words(text)
        expected = find_cloze_index(lemma, text)
        if expected is None:
            findings.add("example_missing_target", f"{label}: {text}")
        elif sentence.get("cloze_index") != expected:
            findings.add("cloze_mismatch", f"{label}: index {sentence.get('cloze_index')} but target at {expected}")
        if not MIN_EXAMPLE_TOKENS <= len(tokens) <= MAX_EXAMPLE_TOKENS:
            findings.add("example_length", f"{label}: {len(tokens)} words")
        if is_template_sentence(lemma, text, templates):
            findings.add("example_template", f"{label}: {text}")
        if is_quotation_artifact(text):
            findings.add("example_quotation", f"{label}: {text}")
        if text in REVIEW_REJECTED_EXAMPLES:
            findings.add("example_rejected_in_review", f"{label}: {text}")
        key = " ".join(tokens).lower()
        if key in seen:
            findings.add("example_duplicate", f"{label}: {text}")
        seen.add(key)


def check_roots(roots: Sequence[dict[str, Any]], seed_ids: set[Any], findings: SeedFindings) -> None:
    root_ids = Counter(root.get("root_id") for root in roots)
    for root_id, count in root_ids.items():
        if count > 1:
            findings.add("duplicate_root_id", f"root_id={root_id} x{count}")
    for root in roots:
        word_ids = root.get("word_ids") or []
        if not word_ids:
            findings.add("empty_root", f"root={root.get('root')}")
        for word_id in word_ids:
            if word_id not in seed_ids:
                findings.add("broken_root_reference", f"root={root.get('root')} word_id={word_id}")


def analyze_seed(rows: Sequence[dict[str, Any]], roots: Sequence[dict[str, Any]] = ()) -> SeedFindings:
    findings = SeedFindings(total_entries=len(rows))
    templates = template_skeletons(rows)

    for key, rule in (("id", "duplicate_id"), ("lemma", "duplicate_lemma")):
        counts = Counter(str(entry.get(key)).strip().lower() for entry in rows)
        for value, count in counts.items():
            if count > 1:
                findings.add(rule, f"{key}={value} x{count}")

    for entry in rows:
        label = f"id={entry.get('id')} {entry.get('lemma')}"
        if not str(entry.get("definition") or "").strip():
            findings.add("missing_definition", label)
        rank = entry.get("rank")
        if not isinstance(rank, int) or isinstance(rank, bool) or rank < 1:
            findings.add("missing_rank", label)
        ipa = str(entry.get("ipa") or "").strip()
        if not ipa:
            findings.add("missing_ipa", label)
        elif not ipa_is_valid(ipa):
            findings.add("malformed_ipa", f"{label}: {ipa}")
        if str(entry.get("pos") or "") == "name":
            findings.proper_noun_pos_entries += 1
        check_examples(entry, templates, findings)

    for seed_id, lemma, field_name, text in find_safety_issues(list(rows)):
        findings.add("unsafe_content", f"id={seed_id} {lemma} {field_name}: {text}")

    if roots:
        check_roots(roots, {entry.get("id") for entry in rows}, findings)
    return findings


def print_report(findings: SeedFindings) -> None:
    print("=" * 60)
    print("LEXICAL SEED RELEASE GATE")
    print("=" * 60)
    print(f"Entries: {findings.total_entries}   Examples: {findings.total_examples}")
    print("\nRule                        Found  Threshold")
    for rule in GATE_RULES:
        print(f"  {rule:<26}{findings.counts[rule]:>6}  0")
    print("\nInformational (not gated)")
    print(f"  entries_without_examples  {findings.entries_without_examples:>6}")
    print(f"  proper_noun_pos_entries   {findings.proper_noun_pos_entries:>6}")
    for rule in findings.blocking:
        print(f"\n{rule}:")
        for sample in findings.samples[rule]:
            print(f"  - {sample}")


def main(argv: Sequence[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        rows = load_json_list(args.seed_path)
        roots = load_json_list(args.roots_path) if args.roots_path.exists() else []
    except (FileNotFoundError, ValueError, OSError, json.JSONDecodeError) as error:
        print(f"Error: {error}")
        return 1

    findings = analyze_seed(rows, roots)
    print_report(findings)
    if findings.blocking:
        print(f"\nVALIDATION FAILED: {', '.join(findings.blocking)}")
        return 1
    print("\nVALIDATION PASSED: zero release-blocking findings")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
