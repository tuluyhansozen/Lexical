# Lexical End-to-End (E2E) Test Harnesses

## True UI matrix

```bash
SIM_ID=<iPhone simulator> IPAD_SIM_ID=<iPad simulator> scripts/ui_automation/run_true_ui.sh
```

Builds once for testing, then runs the `LexicalUITests` XCUITest suites, which
drive the real app through its accessibility tree:

1. iPhone, Light appearance.
2. iPhone, Dark appearance with Increase Contrast.
3. iPad (when `IPAD_SIM_ID` is set): adaptive layout, accessibility sizes,
   Stats, and Settings.

The suites cover onboarding (gates, skip, premium free path, replay),
free/premium Reading, exact article deep links and recovery, Explore
leaf/root/gestures, Reader word selection and the vocabulary rotor, Practice
and reinforcement, Prompt check/reveal/remove, Stats periods/error/empty,
every Settings destination, notification routing, storage recovery,
accessibility text sizes, a double-length pseudolanguage, and iPad widths and
rotation. Reduce Motion and Differentiate Without Color have no simulator
switch; `MotionTokenTests` and `ColorContrastTests` cover them.

Artifacts land in `build/ui_automation_artifacts/<timestamp>/` (or
`ARTIFACT_DIR`): `report.txt`, `build.log`, one log and one `.xcresult`
bundle per pass (screenshots are attachments:
`xcrun xcresulttool export attachments --path <pass>.xcresult --output-path <dir>`).

The earlier `idb`-driven runner was retired: `idb_companion` 1.1.8 returns an
empty application element for iOS 26 simulators, so it cannot read the UI.

## Black-box harness

```bash
SIM_ID=<iPhone simulator> scripts/e2e/run.sh
```

Uses `simctl`, SQLite, and preference-plist assertions plus screenshots:

1. A fresh install starts with the onboarding gate active.
2. Onboarding completion written by the app persists across relaunch.
3. Free and premium tiers and the weekly article quota can be set end to end.
4. A staged prompt route is consumed exactly once on launch.
5. The 28-day regular-usage scenario produces the expected articles, word
   states, acquisitions, and active days.

Preferences are always written by the app through E2E launch flags: the
simulator's `cfprefsd` caches each domain and overwrites edits made to the
plist on disk. The store is read from the app-group container
(`Persistence.storeURL`).
