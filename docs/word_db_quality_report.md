# Word DB Quality and Provenance Report

Date: 2026-09-25
Scope: the canonical seed `Lexical/Resources/Seeds/seed_data.json` and
`Lexical/Resources/Seeds/roots.json` (no other seed copies exist).
Supersedes the heuristic audit of 2026-02-16 (see git history).

**Status: the mechanical release gate passes, but the seed is not
release-cleared.** No source has an approving owner, three sources have
unknown or proprietary terms, and the manual sample found wrong-sense
definitions and copyrighted quotations that deterministic rules cannot fix.

## Provenance inventory

Every shipped field and every enrichment input. "Approving owner" must be a
named person who has read the licence; until then each row is a release
blocker. `id` values marked "yes" under attribution must appear in
`Lexical/Resources/Acknowledgements.plist` (checked by
`tests/test_acknowledgements.py`).

| id | Field(s) | Source | Version / date | License | Transformation | Attribution required | Share-alike | Approving owner | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `wiktionary` | definition, ipa, pos, synonym | Wiktionary via Kaikki.org wiktextract English JSONL (https://kaikki.org/dictionary/English/) | local dump `data/raw/kaikki_english.jsonl.gz`, downloaded 2026-02-02; dump version not recorded | CC BY-SA 4.0 (Wiktionary text, dual GFDL) | sense selection, trimming, IPA delimiter normalization | yes | yes | unassigned | BLOCKER: owner must accept share-alike for the shipped word data; record the dump version |
| `norvig` | rank | Peter Norvig, `count_1w.txt` (https://norvig.com/ngrams/), from the Google Web Trillion Word Corpus | file dated 2026-02-17 | not stated for the data file; underlying corpus under LDC terms | list position becomes rank; fallback rank when absent | yes (courtesy until terms are confirmed) | unknown | unassigned | BLOCKER: confirm terms for shipping derived ranks |
| `google-10k` | rank (fallback input) | first20hours `google-10000-english` | 2026-02-02 | repository terms not verified | fallback only | unknown | unknown | unassigned | confirm whether any shipped rank came from it |
| `oxford-5000` | cefr | community CSV of the Oxford 3000/5000 lists (github.com/Berehulia/Oxford-3000-5000), © Oxford University Press | 2026-02-03 | no redistribution licence found | CEFR level copied into `cefr` | n/a | n/a | unassigned | BLOCKER: remove `cefr` from the shipped seed or obtain permission |
| `tatoeba` | sentences (some) | Tatoeba `sentences_detailed` export (https://tatoeba.org) | 2026-02-02 | CC BY 2.0 FR (some CC0) | whitespace normalized, target located | yes | no | unassigned | BLOCKER: sentence IDs were not kept, so per-sentence attribution is impossible; the shipped notice is generic |
| `wiktionary-quotations` | sentences (some) | Wiktionary usage examples and quotations (via Kaikki) | as `wiktionary` | CC BY-SA 4.0 for Wiktionary text, but quotations reproduce third-party works | copied | yes (covered by `wiktionary`) | yes | unassigned | BLOCKER: the sample found song lyrics and a novel quotation; quotations must be excluded at source |
| `qwen2.5-14b` | sentences (rewrites) | local Qwen2.5-14B through `improve_sentences_inplace.py` (commit 1840941) | 2026-02 | model Apache 2.0; no restriction on outputs | LLM rewrite of template sentences | no | no | unassigned | owner approval; per-sentence origin not tracked |
| `external-batch-enrichment` | unknown | prompts from `scripts/db/prepare_batch_enrichment.py` sent to an unrecorded external model | unknown | unknown | unknown | unknown | unknown | unassigned | BLOCKER: unknown provenance; establish whether any output was merged |
| `roots` | roots.json | local `roots1.json` / `roots2.json` (2026-02-04), origin unrecorded; text reads as model-authored | 2026-02-04 | unknown | mapped to seed ids; pruned 2026-09-25 | unknown | unknown | unassigned | BLOCKER: unknown provenance |
| `fsrs-initial` | fsrs_initial | computed by the project | — | project-owned | formula | no | no | unassigned | clear once the owner signs |

## Release gate

`scripts/validate_seed.py` fails on any of these, each with threshold 0:
duplicate id or lemma; missing definition; missing rank; missing IPA;
malformed IPA (production schema: one `/phonemic/` form, no brackets,
padding, digits, or alternatives); unsafe, sexual, self-harm, or scam
content in lemmas, definitions, synonyms, or examples; cloze index not at
the target word (the lemma or a regular inflection); example missing the
target, empty, shorter than 6 or longer than 35 words, duplicated, more than
three per entry; fill-in templates (a blanked sentence shared by three or
more words, or a known template); dictionary quotations (elided quotes,
verse line breaks, non-Latin script, "Speaker:" labels); examples rejected
in manual review; duplicate or empty roots; root references to missing
entries. Entries without examples and entries labelled with the proper-noun
POS `name` are reported, not gated.

Reproduce:

```bash
python3 scripts/validate_seed.py
python3 scripts/db/validate_seed_safety.py --seed-path Lexical/Resources/Seeds/seed_data.json
python3 -m unittest discover -s tests -p 'test_*.py'
PYTHONPATH=scripts/db python3 -m unittest discover -s scripts/db -p 'test_*.py'
# Deterministic repair (idempotent; never writes new content):
(cd scripts/db && python3 clean_seed_quality.py --seed-path ../../Lexical/Resources/Seeds/seed_data.json --roots-path ../../Lexical/Resources/Seeds/roots.json)
```

| Gate rule | Before (2026-09-25) | After |
| --- | ---: | ---: |
| entries | 5,328 | 4,868 |
| example sentences | 15,984 | 5,507 |
| missing IPA | 459 | 0 |
| malformed IPA | 47 | 0 |
| unsafe content | 5 | 0 |
| cloze index mismatch | 11,442 | 0 |
| fill-in template examples | 10,214 | 0 |
| dictionary quotations | 100 | 0 |
| examples rejected in review | 6 | 0 |
| duplicate ids / lemmas / broken root references | 0 | 0 |
| entries without examples (reported) | 0 | 2,914 |
| entries with POS `name` (reported) | 802 | 799 |

Repair actions (`clean_seed_quality.py`, two runs, the second after the
quotation rule was added): removed 459 entries without IPA (fixed product
decision 12: canonical entries need licensed IPA; no enrichment was run) and
the unsafe lemma `sexy`; normalized 47 IPA values (46 phonetic `[…]`, one
padded); normalized 2 POS spellings; removed 8,990 template examples, 100
quotations, 6 review rejections, and 1 unsafe example; recomputed every
remaining cloze index from the final sentence; pruned 23 root references to
removed entries (all 187 roots keep at least two members). The app's word
sheet now also normalizes `[x]` and padded IPA to `/x/` defensively.

Consequence to decide on: 2,914 entries (1,160 of the 1,987 with rank ≤
5,000) now have no example sentence, so review cards fall back to the
"Use 'word' in a sentence." prompt and word details say no example is
available. Before, those entries showed templates such as "That aberration
saved us, he said when the vendor changed terms at midnight." Refilling them
needs a license-cleared source with per-sentence provenance.

## Manual review record

Reviewer: Claude (AI assistant) in the remediation session, 2026-09-25. This
is a documented pre-review, not an accountable human sign-off; a named
reviewer must confirm or overturn the dispositions before release.

**Safety-flagged rows (100%).** The hardened safety scan made five findings
in three rows before repair: `id=1044 sexy` (three nonsense template
examples; entry removed), `id=5598 restraints` (sexual innuendo; entry
already removed for missing IPA), and `id=2294 strip` ("strip club" example;
removed). The sample below also found innuendo in a `perform` example that no
rule catches; it was rejected in review. No safety findings remain.

**Random sample.** Population: the 1,682 entries with rank ≤ 5,000 that the
repair changed. Sample: 200 ids drawn with `random.Random(20260925).sample`
from the sorted ids. Per-row dispositions are in
[`word_db_review_2026-09-25.csv`](word_db_review_2026-09-25.csv).

| Finding | Rows | Disposition |
| --- | ---: | --- |
| Definition is a wrong, archaic, or non-primary sense, truncated, or unhelpful (e.g. `conference` = "An autumn cultivar of the European pear", `fees` = "A surname from German", `force` = "A waterfall or cascade") | 46 / 200 | BLOCKER: needs re-selection of the learner sense from a cleared source or human editing; no deterministic fix |
| POS label disagrees with the definition (e.g. `receive` labelled noun, `dream` noun with a verb definition; `name` is applied to ~16% of the corpus) | 111 / 200 | BLOCKER for any POS-dependent feature; the word sheet shows the label today |
| Example problems | 16 / 200 | 6 rejected by review (song lyrics from "The Boxer" and "Hotel California", a quotation from *Stardust*, archaic text, innuendo, a nonsense sentence) and now gated; 7 removed by the new quotation and safety rules; 3 kept with notes (one possible lyric needs a provenance check) |
| No finding | 63 / 200 | — |

## Remaining blockers

1. Owner approval for every provenance row, including share-alike
   acceptance for Wiktionary-derived data and a decision on Oxford CEFR data.
2. Unknown provenance: roots, the external batch enrichment, and per-sentence
   origin of the remaining examples (Tatoeba vs. Wiktionary quotations vs.
   model output).
3. Definition sense accuracy (23% of the sample) and POS labels (56% of the
   sample disagree).
4. Example coverage: 2,914 entries without examples.
5. Human sign-off of this review.
