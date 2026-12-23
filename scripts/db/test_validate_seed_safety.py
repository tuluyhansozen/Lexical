#!/usr/bin/env python3
"""Tests for the seed safety patterns."""

from __future__ import annotations

import unittest

from validate_seed_safety import find_safety_issues


def entry(**fields: object) -> dict[str, object]:
    base: dict[str, object] = {"id": 1, "lemma": "harbor", "definition": "A port.", "synonym": [], "sentences": []}
    base.update(fields)
    return base


class SeedSafetyTests(unittest.TestCase):
    def test_clean_entry_passes(self) -> None:
        self.assertEqual(find_safety_issues([entry(sentences=[{"text": "Boats rest in the harbor."}])]), [])

    def test_sexual_scam_and_self_harm_examples_fail(self) -> None:
        for text in (
            "The harbor looked sexy at night.",
            "Claim your prize at the harbor office.",
            "Please send me your password before the harbor closes.",
            "He wanted to hurt himself at the harbor; cut himself too.",
        ):
            with self.subTest(text=text):
                issues = find_safety_issues([entry(sentences=[{"text": text}])])
                self.assertEqual([issue[2] for issue in issues], ["sentence"])

    def test_definitions_and_synonyms_are_scanned(self) -> None:
        issues = find_safety_issues([entry(definition="An erotic dance.", synonym=["fuck"])])
        self.assertEqual(sorted(issue[2] for issue in issues), ["definition", "synonym"])

    def test_plain_vocabulary_lemmas_are_not_flagged_by_content_rules(self) -> None:
        self.assertEqual(find_safety_issues([entry(lemma="naked")]), [])
        self.assertEqual([issue[2] for issue in find_safety_issues([entry(lemma="suicide")])], ["lemma"])

    def test_placeholders_fail(self) -> None:
        issues = find_safety_issues([entry(sentences=[{"text": "When you buy a <xxx> television, check it."}])])
        self.assertEqual(len(issues), 1)


if __name__ == "__main__":
    unittest.main()
