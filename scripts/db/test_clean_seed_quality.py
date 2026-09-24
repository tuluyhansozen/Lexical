#!/usr/bin/env python3
"""Tests for the deterministic seed repair in clean_seed_quality.py."""

from __future__ import annotations

import copy
import unittest

from clean_seed_quality import clean_seed_rows, normalize_ipa, prune_roots
from validate_seed import analyze_seed


def row(row_id: int, lemma: str, ipa: str, sentences: list[str], **extra: object) -> dict[str, object]:
    return {
        "id": row_id, "lemma": lemma, "rank": 1000 + row_id, "pos": extra.get("pos", "noun"), "ipa": ipa,
        "definition": "A test definition.", "synonym": [],
        "sentences": [{"text": text, "cloze_index": 0} for text in sentences],
    }


class CleanSeedQualityTests(unittest.TestCase):
    def test_ipa_is_normalized_to_the_slash_schema(self) -> None:
        self.assertEqual(normalize_ipa("[weɪ]"), "/weɪ/")
        self.assertEqual(normalize_ipa("/rɪˈkruːt.mənt /"), "/rɪˈkruːt.mənt/")
        self.assertEqual(normalize_ipa("  "), "")

    def test_entries_without_ipa_and_unsafe_lemmas_are_removed(self) -> None:
        rows = [
            row(1, "harbor", "[ˈhɑːɹbɚ]", ["The fishing boats returned to the harbor before the storm."]),
            row(2, "components", "", ["All components arrived in one box this morning."]),
            row(3, "sexy", "/ˈsɛksi/", []),
        ]
        cleaned, stats = clean_seed_rows(rows)
        self.assertEqual([entry["lemma"] for entry in cleaned], ["harbor"])
        self.assertEqual(cleaned[0]["ipa"], "/ˈhɑːɹbɚ/")
        self.assertEqual(stats["removed_missing_ipa"], 1)
        self.assertEqual(stats["removed_unsafe_lemma"], 1)

    def test_templates_are_dropped_and_cloze_recomputed_from_the_final_text(self) -> None:
        template = "That {} saved us, he said when the vendor changed terms at midnight."
        natural = {
            "anchor": ("The crew dropped the anchor near the rocky island at dawn.", 4),
            "beacon": ("A single beacon flashed on the hill above the sleeping village.", 2),
            "compass": ("Her grandfather's compass still points north after sixty years.", 2),
        }
        rows = [
            row(index, lemma, "/x/", [template.format(lemma), natural[lemma][0]])
            for index, lemma in enumerate(natural, start=1)
        ]
        cleaned, stats = clean_seed_rows(copy.deepcopy(rows))
        self.assertEqual(stats["sentence_removed_template"], 3)
        for entry in cleaned:
            self.assertEqual(len(entry["sentences"]), 1)
            self.assertEqual(entry["sentences"][0]["cloze_index"], natural[entry["lemma"]][1])
        self.assertEqual(analyze_seed(cleaned).blocking, [])

    def test_unsafe_sentences_are_dropped_without_inventing_replacements(self) -> None:
        rows = [row(1, "restraints", "/ɹɪˈstɹeɪnts/", ["Restraints aren't so sexy when you let the wrong person use them."])]
        cleaned, stats = clean_seed_rows(rows)
        self.assertEqual(cleaned[0]["sentences"], [])
        self.assertEqual(stats["entries_left_without_examples"], 1)

    def test_roots_lose_references_to_removed_entries(self) -> None:
        roots = [{"root_id": 1, "root": "port", "word_ids": [1, 2]}, {"root_id": 2, "root": "gone", "word_ids": [3]}]
        pruned, stats = prune_roots(roots, {1})
        self.assertEqual(pruned, [{"root_id": 1, "root": "port", "word_ids": [1]}])
        self.assertEqual(stats["roots_removed_empty"], 1)


if __name__ == "__main__":
    unittest.main()
