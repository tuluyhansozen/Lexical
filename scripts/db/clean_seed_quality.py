#!/usr/bin/env python3
"""Clean Lexical seed_data.json for safety and baseline quality.

What this script does (deterministic; it never writes new content):
- Removes explicitly blocked unsafe lemmas.
- Removes entries without IPA (fixed product decision 12) and normalizes IPA
  to the production schema (/phonemic/, no brackets or padding).
- Normalizes part-of-speech spellings.
- Cleans synonyms (offensive/markup/garbage/duplicates/very short items).
- Drops example sentences that are unsafe, templated, out of length bounds,
  duplicated, or missing the target word, then recomputes cloze_index from the
  final sentence. Entries may end with fewer than three examples (or none);
  the app shows an honest "no example" state instead of a template.
  Dictionary quotations (elided quotes, verse, non-Latin script, dialogue
  labels) are dropped too.
- Prunes roots.json references to removed entries.

Usage:
  python scripts/db/clean_seed_quality.py \
    --seed-path Lexical/Resources/Seeds/seed_data.json \
    --roots-path Lexical/Resources/Seeds/roots.json
"""

from __future__ import annotations

import argparse
import json
import re
from collections import Counter
from pathlib import Path
from typing import Any

import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from validate_seed import (  # noqa: E402
    MAX_EXAMPLE_TOKENS,
    MAX_EXAMPLES,
    MIN_EXAMPLE_TOKENS,
    find_cloze_index as target_index,
    REVIEW_REJECTED_EXAMPLES,
    ipa_is_valid,
    is_quotation_artifact,
    is_template_sentence,
    template_skeletons,
)
from validate_seed_safety import BLOCKED_PATTERNS, CONTENT_PATTERNS  # noqa: E402

UNSAFE_LEMMA_SET = {
    "rape",
    "suicide",
    "terrorist",
    "sexy",
}

POS_SPELLINGS = {"adjective": "adj", "prep_phrase": "phrase"}

UNSAFE_PATTERNS = [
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
    r"\bnazi(?:s)?\b",
    r"\bsex\s+offender(?:s)?\b",
]

PLACEHOLDER_RE = re.compile(
    r"<[^>]+>|\{\{[^}]+\}\}|\b(?:scenario|placeholder|sample|template)_word_\d+\b|lorem ipsum",
    re.IGNORECASE,
)

WORD_RE = re.compile(r"[A-Za-z]+(?:'[A-Za-z]+)?")

STOPWORD_SYNONYMS = {
    "a",
    "an",
    "the",
    "and",
    "or",
    "to",
    "of",
    "in",
    "on",
    "for",
    "by",
    "with",
    "as",
    "is",
    "are",
    "was",
    "were",
    "be",
    "been",
    "being",
    "from",
    "at",
}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Clean lexical seed_data.json quality issues")
    parser.add_argument(
        "--seed-path",
        type=Path,
        default=Path("Lexical/Resources/Seeds/seed_data.json"),
    )
    parser.add_argument(
        "--roots-path",
        type=Path,
        default=Path("Lexical/Resources/Seeds/roots.json"),
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Report cleanup stats without writing the files.",
    )
    return parser.parse_args()


def compile_unsafe_regexes() -> list[re.Pattern[str]]:
    patterns = UNSAFE_PATTERNS + BLOCKED_PATTERNS + CONTENT_PATTERNS
    return [re.compile(pattern, re.IGNORECASE) for pattern in patterns]


def normalize_ipa(value: Any) -> str:
    """/x/ for [x] or /x / style values; empty when there is no IPA."""
    text = str(value or "").strip()
    if len(text) >= 2 and text[0] in "/[" and text[-1] in "/]":
        text = text[1:-1].strip()
    return f"/{text}/" if text else ""


def normalize_whitespace(value: str) -> str:
    return re.sub(r"\s+", " ", value).strip()


def letters_only(value: str) -> str:
    return re.sub(r"[^a-z]", "", value.lower())


def is_unsafe_text(text: str, blocked: list[re.Pattern[str]]) -> bool:
    return any(regex.search(text) for regex in blocked)


def lemma_tokens(lemma: str) -> list[str]:
    normalized = lemma.replace("_", " ").lower()
    return [token for token in re.split(r"[^a-z]+", normalized) if token]


def token_matches_lemma(token: str, lemma: str) -> bool:
    token = token.lower()
    lemma = lemma.lower().replace("_", " ")
    if token == lemma:
        return True

    forms = {lemma, lemma + "s", lemma + "es", lemma + "ed", lemma + "ing"}
    if lemma.endswith("y") and len(lemma) > 2:
        forms.add(lemma[:-1] + "ies")
    if lemma.endswith("e"):
        forms.add(lemma[:-1] + "ing")
    return token in forms


def find_cloze_index(tokens: list[str], lemma: str) -> int | None:
    for idx, token in enumerate(tokens):
        if token_matches_lemma(token, lemma):
            return idx

    ltokens = lemma_tokens(lemma)
    if len(ltokens) > 1:
        lowered = [token.lower() for token in tokens]
        for idx in range(len(lowered) - len(ltokens) + 1):
            if lowered[idx : idx + len(ltokens)] == ltokens:
                return idx

    return None


def is_valid_synonym(candidate: str, lemma: str, blocked: list[re.Pattern[str]]) -> bool:
    value = normalize_whitespace(candidate)
    if not value:
        return False

    lowered = value.lower()
    if lowered == lemma:
        return False

    if is_unsafe_text(value, blocked):
        return False
    if PLACEHOLDER_RE.search(value):
        return False

    pure_letters = letters_only(value)
    if len(pure_letters) < 3:
        return False

    if lowered in STOPWORD_SYNONYMS:
        return False

    if len(value.split()) > 4:
        return False

    if re.search(r"[<>\[\]{};$]", value):
        return False
    if re.search(r"\d", value):
        return False
    if re.search(r"[./]", value):
        return False

    if all(ch.isupper() for ch in value if ch.isalpha()) and len(pure_letters) <= 4:
        return False

    if re.search(
        r"\b(?:appendix|packaging|formalized|chiefly used|google hits|word conveys)\b",
        lowered,
    ):
        return False

    return True


def clean_seed_rows(rows: list[dict[str, Any]]) -> tuple[list[dict[str, Any]], Counter[str]]:
    blocked = compile_unsafe_regexes()
    stats: Counter[str] = Counter()
    cleaned: list[dict[str, Any]] = []
    templates = template_skeletons(rows)

    for row in rows:
        lemma = normalize_whitespace(str(row.get("lemma", "")).lower())
        lemma = lemma.replace("_", " ")

        if lemma in UNSAFE_LEMMA_SET:
            stats["removed_unsafe_lemma"] += 1
            continue

        ipa = normalize_ipa(row.get("ipa"))
        if not ipa:
            stats["removed_missing_ipa"] += 1
            continue
        if not ipa_is_valid(ipa):
            stats["removed_malformed_ipa"] += 1
            continue
        if ipa != row.get("ipa"):
            stats["ipa_normalized"] += 1
        row["ipa"] = ipa

        row["lemma"] = lemma
        pos = str(row.get("pos", "")).strip().lower()
        if pos in POS_SPELLINGS:
            pos = POS_SPELLINGS[pos]
            stats["pos_normalized"] += 1
        row["pos"] = pos

        # Synonym cleanup
        new_synonyms: list[str] = []
        seen_synonyms: set[str] = set()
        for synonym in row.get("synonym", []) or []:
            synonym_text = normalize_whitespace(str(synonym))
            if not is_valid_synonym(synonym_text, lemma, blocked):
                stats["synonym_removed"] += 1
                continue

            key = synonym_text.lower()
            if key in seen_synonyms:
                stats["synonym_removed_duplicate"] += 1
                continue

            seen_synonyms.add(key)
            new_synonyms.append(synonym_text)
        row["synonym"] = new_synonyms[:8]

        # Sentence cleanup; cloze_index always comes from the final sentence.
        kept_sentences: list[dict[str, Any]] = []
        seen_sentence_text: set[str] = set()

        for sentence in row.get("sentences", []) or []:
            text = normalize_whitespace(str(sentence.get("text", "")))
            if not text:
                stats["sentence_removed_empty"] += 1
                continue

            if is_unsafe_text(text, blocked) or PLACEHOLDER_RE.search(text):
                stats["sentence_removed_unsafe_or_placeholder"] += 1
                continue

            if is_template_sentence(lemma, text, templates):
                stats["sentence_removed_template"] += 1
                continue

            if is_quotation_artifact(text):
                stats["sentence_removed_quotation"] += 1
                continue

            if text in REVIEW_REJECTED_EXAMPLES:
                stats["sentence_removed_in_review"] += 1
                continue

            tokens = WORD_RE.findall(text)
            if not MIN_EXAMPLE_TOKENS <= len(tokens) <= MAX_EXAMPLE_TOKENS:
                stats["sentence_removed_length"] += 1
                continue

            cloze_index = target_index(lemma, text)
            if cloze_index is None:
                stats["sentence_removed_no_target"] += 1
                continue
            if cloze_index != sentence.get("cloze_index"):
                stats["sentence_cloze_repaired"] += 1

            lowered_text = " ".join(tokens).lower()
            if lowered_text in seen_sentence_text:
                stats["sentence_removed_duplicate"] += 1
                continue

            seen_sentence_text.add(lowered_text)
            kept_sentences.append({"text": text, "cloze_index": cloze_index})
            if len(kept_sentences) == MAX_EXAMPLES:
                break

        if not kept_sentences:
            stats["entries_left_without_examples"] += 1
        row["sentences"] = kept_sentences
        cleaned.append(row)

    return cleaned, stats


def prune_roots(roots: list[dict[str, Any]], seed_ids: set[Any]) -> tuple[list[dict[str, Any]], Counter[str]]:
    stats: Counter[str] = Counter()
    kept: list[dict[str, Any]] = []
    for root in roots:
        word_ids = [word_id for word_id in root.get("word_ids", []) if word_id in seed_ids]
        stats["root_references_removed"] += len(root.get("word_ids", [])) - len(word_ids)
        if not word_ids:
            stats["roots_removed_empty"] += 1
            continue
        kept.append({**root, "word_ids": word_ids})
    return kept, stats


def verify_no_unsafe(rows: list[dict[str, Any]]) -> int:
    blocked = compile_unsafe_regexes()
    violations = 0

    for row in rows:
        values = [
            str(row.get("lemma", "")),
            *[str(x) for x in (row.get("synonym", []) or [])],
            *[str(s.get("text", "")) for s in (row.get("sentences", []) or [])],
        ]
        for value in values:
            if is_unsafe_text(value, blocked):
                violations += 1
    return violations


def main() -> int:
    args = parse_args()
    rows = json.loads(args.seed_path.read_text(encoding="utf-8"))
    roots = json.loads(args.roots_path.read_text(encoding="utf-8")) if args.roots_path.exists() else []

    cleaned, stats = clean_seed_rows(rows)
    cleaned_roots, root_stats = prune_roots(roots, {row.get("id") for row in cleaned})
    stats.update(root_stats)
    unsafe_after = verify_no_unsafe(cleaned)

    print(f"Input rows: {len(rows)}")
    print(f"Output rows: {len(cleaned)}")
    print(f"Roots: {len(roots)} -> {len(cleaned_roots)}")
    print(f"Unsafe text residues: {unsafe_after}")
    print("Stats:")
    for key, value in sorted(stats.items()):
        print(f"  - {key}: {value}")

    if unsafe_after > 0:
        print("Cleanup failed: unsafe content still present.")
        return 1

    if not args.dry_run:
        args.seed_path.write_text(
            json.dumps(cleaned, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"Wrote cleaned seed to {args.seed_path}")
        if roots:
            args.roots_path.write_text(
                json.dumps(cleaned_roots, ensure_ascii=False, indent=2) + "\n",
                encoding="utf-8",
            )
            print(f"Wrote pruned roots to {args.roots_path}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
