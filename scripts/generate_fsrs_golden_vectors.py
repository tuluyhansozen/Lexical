#!/usr/bin/env python3
"""Generate FSRS-4.5 golden vectors from the py-fsrs reference implementation.

Run inside an environment with the pinned reference installed:

    pip install fsrs==2.2.0
    python3 scripts/generate_fsrs_golden_vectors.py \
        > LexicalCoreTests/Fixtures/fsrs45_golden_vectors.json

The expected values come from the Open Spaced Repetition py-fsrs package
(FSRS-4.5 scheduler), never from this repository's production Swift code.
"""

import json
import math
import sys

from fsrs import FSRS
from fsrs.models import Rating

UPSTREAM = {
    "package": "py-fsrs",
    "version": "2.2.0",
    "repository": "https://github.com/open-spaced-repetition/py-fsrs",
    "commit": "7f5a5d3eb5f0bcf8be5258627a5b698d9652211d",
    "algorithm": "FSRS-4.5",
}

# Official FSRS-4.5 17-parameter defaults adopted by the app.
WEIGHTS = [
    0.4872, 1.4003, 3.7145, 13.8206,
    5.1618, 1.2298, 0.8975, 0.031,
    1.6474, 0.1367, 1.0461, 2.1072,
    0.0793, 0.3246, 1.587, 0.2272, 2.8755,
]


def make_scheduler():
    scheduler = FSRS()
    scheduler.p.w = tuple(WEIGHTS)
    return scheduler


def unrounded_interval(scheduler, stability, request_retention):
    return (
        stability
        / scheduler.FACTOR
        * (request_retention ** (1 / scheduler.DECAY) - 1)
    )


def main():
    scheduler = make_scheduler()

    initial = [
        {
            "grade": grade,
            "stability": scheduler.init_stability(grade),
            "difficulty": scheduler.init_difficulty(grade),
        }
        for grade in (Rating.Again, Rating.Hard, Rating.Good, Rating.Easy)
    ]

    retrievability = [
        {
            "stability": stability,
            "elapsedDays": elapsed,
            "expected": scheduler.forgetting_curve(elapsed, stability),
        }
        for stability, elapsed in [
            (10.0, 10.0),
            (10.0, 1.0),
            (10.0, 30.0),
            (5.0, 2.5),
            (0.5, 0.25),
            (100.0, 400.0),
        ]
    ]

    intervals = [
        {
            "stability": stability,
            "requestRetention": retention,
            "expected": unrounded_interval(scheduler, stability, retention),
        }
        for stability, retention in [
            (10.0, 0.8),
            (10.0, 0.9),
            (1.0, 0.9),
            (0.01, 0.9),
            (250.0, 0.98),
        ]
    ]

    transition_inputs = [
        (10.0, 5.0, 10.0, Rating.Good),
        (10.0, 5.0, 10.0, Rating.Hard),
        (10.0, 5.0, 10.0, Rating.Easy),
        (10.0, 5.0, 10.0, Rating.Again),
        (2.0, 9.5, 1.0, Rating.Good),
        (50.0, 1.2, 100.0, Rating.Hard),
        (0.5, 5.0, 0.5, Rating.Again),
        (25.0, 3.3, 3.0, Rating.Easy),
        (1.0, 10.0, 1.0, Rating.Again),
        (400.0, 2.0, 365.0, Rating.Good),
    ]
    transitions = []
    for stability, difficulty, elapsed, grade in transition_inputs:
        r = scheduler.forgetting_curve(elapsed, stability)
        next_d = scheduler.next_difficulty(difficulty, grade)
        if grade == Rating.Again:
            next_s = scheduler.next_forget_stability(difficulty, stability, r)
        else:
            next_s = scheduler.next_recall_stability(
                difficulty, stability, r, grade
            )
        transitions.append(
            {
                "stability": stability,
                "difficulty": difficulty,
                "elapsedDays": elapsed,
                "grade": int(grade),
                "expectedRetrievability": r,
                "expectedStability": next_s,
                "expectedDifficulty": next_d,
            }
        )

    for vector in transitions:
        for key in ("expectedStability", "expectedDifficulty"):
            if not math.isfinite(vector[key]):
                raise SystemExit(f"non-finite reference output: {vector}")

    json.dump(
        {
            "upstream": UPSTREAM,
            "weights": WEIGHTS,
            "initial": initial,
            "retrievability": retrievability,
            "intervals": intervals,
            "transitions": transitions,
        },
        sys.stdout,
        indent=2,
    )
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
