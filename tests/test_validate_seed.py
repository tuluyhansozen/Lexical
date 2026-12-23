#!/usr/bin/env python3
"""Tests for the scripts/validate_seed.py release gate: each rule fails on its fixture."""

from __future__ import annotations

import copy
import importlib.util
import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path


SCRIPT_PATH = Path(__file__).resolve().parents[1] / "scripts" / "validate_seed.py"
SPEC = importlib.util.spec_from_file_location("validate_seed_module", SCRIPT_PATH)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError(f"Unable to load module from {SCRIPT_PATH}")
validate_seed = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = validate_seed
SPEC.loader.exec_module(validate_seed)


def clean_rows() -> list[dict[str, object]]:
    return [
        {
            "id": 1,
            "lemma": "harbor",
            "rank": 4100,
            "pos": "noun",
            "ipa": "/ˈhɑːɹbɚ/",
            "definition": "A sheltered area of water where ships can anchor safely.",
            "synonym": ["port"],
            "sentences": [
                {"text": "The fishing boats returned to the harbor before the storm arrived.", "cloze_index": 6},
                {"text": "Two old lighthouses guard the narrow entrance of the harbor tonight.", "cloze_index": 9},
            ],
        },
        {
            "id": 2,
            "lemma": "carry",
            "rank": 900,
            "pos": "verb",
            "ipa": "/ˈkæɹi/",
            "definition": "To hold something while moving it from one place to another.",
            "synonym": [],
            "sentences": [
                {"text": "She carried the heavy boxes up three flights of stairs alone.", "cloze_index": 1},
            ],
        },
    ]


def clean_roots() -> list[dict[str, object]]:
    return [{"root_id": 1, "root": "port", "basic_meaning": "carry", "word_ids": [1, 2]}]


class ValidateSeedGateTests(unittest.TestCase):
    def analyze(self, rows, roots=None):
        return validate_seed.analyze_seed(rows, clean_roots() if roots is None else roots)

    def assertOnlyRule(self, rows, rule, roots=None) -> None:
        findings = self.analyze(rows, roots)
        self.assertIn(rule, findings.blocking, dict(findings.counts))
        self.assertEqual(findings.blocking, [rule], dict(findings.counts))

    def test_clean_fixture_passes_every_rule(self) -> None:
        findings = self.analyze(clean_rows())
        self.assertEqual(findings.blocking, [], dict(findings.counts))

    def test_cloze_index_must_match_the_target_span(self) -> None:
        rows = clean_rows()
        rows[0]["sentences"][0]["cloze_index"] = 4
        self.assertOnlyRule(rows, "cloze_mismatch")

    def test_inflected_targets_count_as_the_lemma(self) -> None:
        self.assertEqual(validate_seed.find_cloze_index("carry", "She carried the boxes."), 1)
        self.assertEqual(validate_seed.find_cloze_index("stop", "They kept stopping."), 2)
        self.assertEqual(validate_seed.find_cloze_index("make", "We are making bread."), 2)

    def test_unsafe_and_scam_content_fails(self) -> None:
        for text in (
            "The harbor looked sexy under the neon lights at midnight.",
            "Claim your prize at the harbor office before the ferry leaves.",
        ):
            rows = clean_rows()
            rows[0]["sentences"][1]["text"] = text
            rows[0]["sentences"][1]["cloze_index"] = validate_seed.find_cloze_index("harbor", text)
            with self.subTest(text=text):
                self.assertOnlyRule(rows, "unsafe_content")

    def test_missing_definition_fails(self) -> None:
        rows = clean_rows()
        rows[1]["definition"] = "  "
        self.assertOnlyRule(rows, "missing_definition")

    def test_missing_rank_fails(self) -> None:
        for rank in (None, 0, "900", True):
            rows = clean_rows()
            rows[1]["rank"] = rank
            with self.subTest(rank=rank):
                self.assertOnlyRule(rows, "missing_rank")

    def test_missing_and_malformed_ipa_fail(self) -> None:
        rows = clean_rows()
        rows[0]["ipa"] = ""
        self.assertOnlyRule(rows, "missing_ipa")
        for ipa in ("[ˈhɑːɹbɚ]", "hɑːɹbɚ", "/ˈhɑːɹbɚ /", "/a/, /b/", "/h4/"):
            rows = clean_rows()
            rows[0]["ipa"] = ipa
            with self.subTest(ipa=ipa):
                self.assertOnlyRule(rows, "malformed_ipa")

    def test_duplicate_lemma_and_id_fail(self) -> None:
        rows = clean_rows()
        rows[1]["lemma"] = "Harbor"
        rows[1]["sentences"] = []
        self.assertIn("duplicate_lemma", self.analyze(rows).blocking)
        rows = clean_rows()
        rows[1]["id"] = 1
        self.assertIn("duplicate_id", self.analyze(rows).blocking)

    def test_root_reference_to_missing_id_fails(self) -> None:
        roots = clean_roots()
        roots[0]["word_ids"] = [1, 2, 99]
        self.assertOnlyRule(clean_rows(), "broken_root_reference", roots)

    def test_empty_and_duplicate_roots_fail(self) -> None:
        roots = clean_roots() + [{"root_id": 1, "root": "dup", "word_ids": []}]
        findings = self.analyze(clean_rows(), roots)
        self.assertIn("duplicate_root_id", findings.blocking)
        self.assertIn("empty_root", findings.blocking)

    def test_empty_short_and_duplicate_examples_fail(self) -> None:
        rows = clean_rows()
        rows[1]["sentences"].append({"text": " ", "cloze_index": 0})
        self.assertOnlyRule(rows, "example_empty")
        rows = clean_rows()
        rows[1]["sentences"] = [{"text": "Carry it.", "cloze_index": 0}]
        self.assertOnlyRule(rows, "example_length")
        rows = clean_rows()
        rows[1]["sentences"].append(copy.deepcopy(rows[1]["sentences"][0]))
        self.assertOnlyRule(rows, "example_duplicate")

    def test_example_without_the_target_word_fails(self) -> None:
        rows = clean_rows()
        rows[1]["sentences"] = [{"text": "She took the heavy boxes up three flights of stairs.", "cloze_index": 1}]
        self.assertIn("example_missing_target", self.analyze(rows).blocking)

    def test_fill_in_templates_shared_across_words_fail(self) -> None:
        rows = clean_rows()
        for index, lemma in enumerate(("anchor", "beacon", "compass"), start=10):
            text = f"That {lemma} saved us, he said when the vendor changed terms at midnight."
            rows.append({
                "id": index, "lemma": lemma, "rank": 5000 + index, "pos": "noun", "ipa": "/x/",
                "definition": "A test word.", "synonym": [],
                "sentences": [{"text": text, "cloze_index": 1}],
            })
        self.assertOnlyRule(rows, "example_template")

    def test_dictionary_quotations_and_dialogue_transcripts_fail(self) -> None:
        for text in (
            "At that harbor moment enters Palamon / The gate of Venus.",
            "The harbor stood silent […] until the tide returned at dawn.",
            "Guest: Is this the harbor? Waiter: Yes, it is right here.",
            "The Greek word λιμάνι means harbor in everyday modern speech.",
        ):
            rows = clean_rows()
            rows[0]["sentences"][1] = {"text": text, "cloze_index": validate_seed.find_cloze_index("harbor", text)}
            with self.subTest(text=text):
                self.assertOnlyRule(rows, "example_quotation")

    def test_examples_rejected_in_review_cannot_return(self) -> None:
        rows = clean_rows()
        rows[0]["sentences"][1] = {"text": "In the clearing stands a boxer and a fighter by his trade", "cloze_index": 0}
        self.assertIn("example_rejected_in_review", self.analyze(rows).blocking)

    def test_known_template_sentence_fails_even_when_unique(self) -> None:
        rows = clean_rows()
        rows[0]["sentences"][1] = {"text": "In class today, we practiced the word harbor in a clear context.", "cloze_index": 7}
        self.assertOnlyRule(rows, "example_template")

    def test_entries_without_examples_are_reported_not_gated(self) -> None:
        rows = clean_rows()
        rows[1]["sentences"] = []
        findings = self.analyze(rows)
        self.assertEqual(findings.blocking, [])
        self.assertEqual(findings.entries_without_examples, 1)

    def test_main_exits_nonzero_on_any_finding(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            seed = Path(tmp) / "seed_data.json"
            roots = Path(tmp) / "roots.json"
            roots.write_text(json.dumps(clean_roots()), encoding="utf-8")
            seed.write_text(json.dumps(clean_rows()), encoding="utf-8")
            with redirect_stdout(io.StringIO()):
                self.assertEqual(validate_seed.main(["--seed-path", str(seed), "--roots-path", str(roots)]), 0)
            broken = clean_rows()
            broken[0]["ipa"] = ""
            seed.write_text(json.dumps(broken), encoding="utf-8")
            output = io.StringIO()
            with redirect_stdout(output):
                self.assertEqual(validate_seed.main(["--seed-path", str(seed), "--roots-path", str(roots)]), 1)
            self.assertIn("VALIDATION FAILED: missing_ipa", output.getvalue())


if __name__ == "__main__":
    unittest.main()
