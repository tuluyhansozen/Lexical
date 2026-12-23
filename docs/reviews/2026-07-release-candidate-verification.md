# July 2026 Release-Candidate Verification

This is the evidence ledger for release gates. A gate is not complete until it
has either a successful local transcript or a successful CI job URL.

## Local toolchain

- Xcode: 26.5 (17F42)
- Swift: 6.3.2
- Installed simulator runtimes: iOS 26.2 (23C54), iOS 26.5 arm64 (23F73)
- Selected SDK: iOS/iOS Simulator 26.5

2026-09-11 update: the iOS 26.5 (23F73) simulator runtime is installed and
`xcodebuild -showdestinations` lists eligible iOS 26.5 simulators, so
simulator gates now run locally. Historical rows recorded before this date
were produced while no compatible runtime existed.

## Evidence

| Gate | Command or CI job | Result |
| --- | --- | --- |
| Swift package tests | `swift test --scratch-path /tmp/LexicalTask1` | PASS — 170 tests |
| Release-bundle matcher tests | `python3 -m unittest tests.test_verify_release_bundle` | PASS — 13 tests |
| LexicalCoreTests simulator-SDK compile | `xcodebuild -project Lexical.xcodeproj -target LexicalCoreTests -sdk iphonesimulator26.5 ... build` | PASS |
| LexicalTests simulator-SDK compile | `xcodebuild -project Lexical.xcodeproj -target LexicalTests -sdk iphonesimulator26.5 ... build` | PASS |
| LexicalUITests simulator-SDK compile | `xcodebuild -project Lexical.xcodeproj -target LexicalUITests -sdk iphonesimulator26.5 ... build` | PASS |
| Release simulator-SDK build | `xcodebuild -project Lexical.xcodeproj -target Lexical -sdk iphonesimulator26.5 -configuration Release ... build` | PASS |
| Release bundle hygiene | `bash scripts/verify_release_bundle.sh /tmp/LexicalTask2ReleaseTarget/Products/Release-iphonesimulator/Lexical.app` | PASS |
| Task 3 Release simulator-SDK build | `xcodebuild -project Lexical.xcodeproj -target Lexical -sdk iphonesimulator26.5 -configuration Release CONFIGURATION_BUILD_DIR=/tmp/LexicalTask3NoIcon/Release-iphonesimulator build` | PASS — privacy manifest, routes, and Release source entitlements compile |
| Task 3 bundle configuration | `EXPECT_PRODUCTION_ENTITLEMENTS=0 bash scripts/verify_release_bundle.sh /tmp/LexicalTask3Icon/Build/Products/Release-iphonesimulator/Lexical.app` | PASS (2026-09-11) — icon candidate compiled into Assets.car, CFBundleIcons present; human brand approval of the icon remains pending |
| Full scheme simulator tests | `xcodebuild -project Lexical.xcodeproj -scheme Lexical -destination "platform=iOS Simulator,id=8BB97985-B368-4013-A10D-44F21CCEBF0B" test` | PASS (2026-09-11) — 175 tests, 0 failures across LexicalCoreTests, LexicalTests, LexicalUITests on iPhone 17 Pro (iOS 26.5); first hosted run surfaced and fixed the SwiftData automatic-CloudKit-mirroring crash |
| Required-reason API source scan | See `docs/reviews/app-privacy-data-map.md` | PASS — UserDefaults only; CA92.1 and 1C8F.1 declared |
| Required-reason API Release-binary scan | `nm -u Lexical.app/Lexical \| xcrun swift-demangle` | PASS — UserDefaults/AppStorage present; no other required-reason category matched |
| SwiftFormat | `swiftformat --lint .` | PASS |
| SwiftLint | `python3 scripts/run_swiftlint.py` | PASS — portable baseline |
| ShellCheck | `find scripts -name '*.sh' -print0 \| xargs -0 shellcheck --severity=warning` | PASS |
| Python regression tests | `python3 -m unittest discover -s tests -p 'test_*.py'` | PASS — 42 tests |
| Seed-tool regression tests | `PYTHONPATH=scripts/db python3 -m unittest discover -s scripts/db -p 'test_*.py'` | PASS — 13 tests |
| iOS simulator execution | `ios-release-gates` | PENDING — add successful job URL |
| Generic simulator analysis | `ios-release-gates` | PENDING — add successful job URL |
| Unsigned archive | `ios-release-gates` | PENDING — add successful job URL |
| Signed archive/export and effective entitlements | Task 25 | PENDING |

## External blockers

- The two repository PKCS#12 files must be treated as compromised. Revocation,
  replacement signing-asset issuance, and incident-ticket evidence require
  Apple Developer account access and are not available from this workspace.
- No approved app icon or brand source exists in the repository. A final
  1024×1024 asset requires human approval before it can satisfy Task 3.
- The production LLM processor's retention/deletion terms and a user-facing
  CloudKit deletion flow are not defined. The conservative manifest is present,
  but these policy and product gaps remain release blockers.

## Signing configuration

2026-09-11: the hardcoded team identifier `6H326J7PGT` was removed from
`project.pbxproj` because the owner is not enrolled in the Apple Developer
Program and the identifier must not remain an assumed identity. Simulator
builds sign ad hoc; device/archive signing requires an explicit override,
for example `xcodebuild DEVELOPMENT_TEAM=<team> -allowProvisioningUpdates`,
on a machine that holds real signing assets. Signed-archive gates stay
BLOCKED until then.

## CloudKit V2 sync status (2026-09-11)

The incremental per-entity sync engine (custom `LexicalPrivateV2` zone,
SHA-256 record names, eventId-keyed review records, tombstones, one-time v1
snapshot import with a migration marker) is implemented and unit-verified
against a fake database (12 tests, including two-device convergence and
zone-loss recovery). The CKSyncEngine push pipeline and live CKDatabase
transport compile but cannot be exercised from this workspace: CloudKit
requires a provisioned signing identity and iCloud account. Deploying the V2
schema to CloudKit Production via CloudKit Console, TestFlight-signed
two-device verification, and push-driven fetch validation remain BLOCKED on
Apple Developer Program enrollment (Task 26).

## Codex continuation — article-service client (2026-09-11)

Resumed the unfinished Task 9 work from Fable on
`codex/lexical-release-remediation`, preserving the earlier commits. No Claude
session, paid-credit purchase, or deployment was started by this continuation.

Implemented the client contract in `docs/article-service-contract.md`: explicit
endpoint configuration with no automatic mock fallback; Apple nonce/one-time
credential exchange; App Attest request proofs over canonical transport bytes;
rotating refresh sessions; memory-only access tokens; verified StoreKit JWS;
server-authoritative quota display; durable account-bound idempotency journals;
user-safe failures; and confirmed account deletion with explicit local-learning
retention. New files are included in Xcode target membership, not just SwiftPM.

Two independent Codex review rounds found and led to fixes for suspended
authentication races, expired-token deletion, missing deletion UI, immutable
retry payloads, account switching, post-upgrade retries, and premature 202
deletion acceptance. The second reviewer verified those findings were resolved.
A further narrow review of the memory-only token-cache change initially paused
when the review agent hit its usage limit. After that limit window passed, the
review completed with no Critical or Important findings; no reset or additional
credit purchase was made.

| Fresh local gate | Result / evidence |
| --- | --- |
| Full SwiftPM tests | PASS — 240 tests, 0 failures; `/tmp/LexicalCodexResume-final-full4.log` |
| Full iOS scheme tests, iPhone 17 Pro / iOS 26.5 | PASS — 246 tests (174 core, 70 app, 2 UI), 0 failures; `/tmp/LexicalCodexTask9-final-ios3.log` |
| Release generic-simulator build | PASS — arm64/x86_64; `/tmp/LexicalCodexTask9-final-release2.log` |
| Release bundle gate | PASS with `EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`; embedded widget, no mock-provider marker, no broad/local-network ATS exception |
| Python regression suite | PASS — 44 tests, including ATS and embedded-framework mock rejection |
| SwiftFormat / diff whitespace | PASS |
| SwiftLint portable baseline | PASS — 0 violations; earlier Fable formatting/fixture nesting violations were corrected without changing FSRS formulas |

The first full simulator rerun exposed a deletion test using the real Keychain
for its newly added journal cleanup. Injecting its test store fixed isolation;
the test now also checks that confirmed deletion removes the pending request.
The access-token persistence regression was observed failing before the
memory-only implementation and passes afterward. Existing CloudSync test
async-lock warnings and macOS CoreData/XPC diagnostics remain visible in logs;
passing tests are not a claim of a warning-free Swift 6 migration.

**Task 9 remains PARTIAL / RELEASE BLOCKED.** No backend repository or staging
endpoint is available. Atomic backend reservations, Apple/StoreKit verification,
revocation, deployed deletion, processor retention, published privacy answers,
and the staging/local-fake contract runner remain unimplemented or unverified.
Simulator test doubles do not satisfy those gates. Signed Apple capability and
certificate work remains blocked on Developer Program enrollment/owner action.

## Task 10 — Reading lifecycle and exact routes (2026-09-11)

Implemented explicit idle/loading/loaded/failed feed states with awaited refresh,
cancellation handling, and stale-load revision guards. Storage failures now
propagate instead of masquerading as an empty feed. Empty-state actions do not
reference a hidden generate button, and premium Recent displays actual dated
articles rather than permanent skeletons.

Production ArticleStore tests now cover real SwiftData retention and bookmark
preservation (the older migration-fixture tests remain separately useful).
The newest unsaved article is conservatively kept until another unsaved article
is stored; older unsaved rows can expire after 72 hours. This prevents a gap even
when the server's quota window is unknown. Saved articles never auto-expire, and
replayed generation saves no longer undo a user's bookmark. Bookmark UI confirms
the durable write before changing state and offers Retry on failure.

AppRoute/AppRouter now own Reading, article, review, and prompt presentation.
Cards and strict deep links open the exact stored UUID; missing articles show a
recoverable destination. Article notifications preserve their UUID through the
existing pending-route bridge. This bridge is still single-slot UserDefaults;
Task 11 must replace it with the cross-process atomic pending-route queue and
complete App Intent routing. It is not claimed to be cross-process exactly-once.

Independent read-only review found no Critical or Important regressions in this
scope. SwiftUI patterns guided explicit lifecycle state and item-based routing;
the existing visual tokens and local-learning behavior were preserved.

| Fresh local gate | Result / evidence |
| --- | --- |
| Full SwiftPM tests | PASS — 248 tests, 0 failures; `/tmp/LexicalTask10-final-swift.log` |
| Full iOS scheme tests | PASS (2026-09-12) — 255 tests (177 core, 75 app, 3 UI incl. the new deep-link route test), 0 failures; `/tmp/LexicalTask10-ios2.log` |
| Deep-link UI test root cause | The earlier failure (`/tmp/LexicalTask10-ui-routes2.log`) was test-side: the test tapped a stale Springboard "Open in Lexical?" alert left by an earlier manual experiment, which delivered an old, reset fixture UUID and correctly produced the "Article unavailable" destination. `XCUIApplication.open` delivers the URL directly on relaunch, so the tap was removed; assertions unchanged. |
| Release generic-simulator build | PASS — `/tmp/LexicalTask10-final-release.log` |
| Release bundle gate | PASS — widget required; production-signing entitlement checks explicitly excluded for simulator |
| SwiftLint / SwiftFormat / diff whitespace | PASS |

## Task 11 — Typed routes, atomic pending-route queue, functional App Intents (2026-09-12)

`PendingRouteStore` is an app-group file queue (one atomically replaced JSON
file per event UUID; claim = atomic move into `processing`; complete deletes;
release moves back). It shares `PendingFileQueue` with the existing
review-command handoff, so both extension→app channels have one
exactly-once implementation. `AppRouter` is now the only consumer: it drains
the queue on cold appear, warm `.active`, and an in-process staged
notification, navigates to the newest route, and discards staged routes when
a live deep link arrives. The UserDefaults single-slot bridge and the three
`lexicalOpen*` notification names are gone; `StatsView` navigates through
the router from the environment, and `ReviewSessionRouting` (dead since
Task 10) is deleted.

Intents no longer touch SwiftData in any code path that can run in the
widget process: `StartReviewIntent` stages `.reviewSession` before the app
opens; `VocabularyItemQuery` and `GetDueCountIntent` read the app-written
snapshot, which now carries a bounded due-card list (`maxDueCards = 10`) and
the true `dueCount` while still decoding v1 files; `GradeCardIntent` accepts
only lemmas present in that snapshot, derives its command ID from the lemma
and snapshot generation time (a double tap cannot apply two FSRS
transitions), and returns a dialog on every rejection. The widget-source
SwiftData scan now also covers `SharedIntents.swift` and `WidgetViews.swift`.

Not done, deliberately: the plan's `vocabularyLibrary(filter:)` route has no
destination or `VocabularyFilter` type in the app yet; it belongs with the
Task 17 vocabulary-management work rather than as a dead enum case now.

| Fresh local gate | Result / evidence |
| --- | --- |
| Focused tests (`AppIntentRouteTests`, `AppRouterTests`, scheduler/snapshot/triage) | PASS — 57 tests |
| Full SwiftPM tests | PASS — 260 tests, 0 failures; `/tmp/LexicalTask11-swift.log` |
| Full iOS scheme tests | PASS — 267 tests (189 core, 75 app, 3 UI), 0 failures; `/tmp/LexicalTask11-ios1.log` |
| Deep links on simulator (`lexical://review`, `lexical://card?lemma=spectator`, `lexical://article?id=<fixture>`) | PASS — each opened its exact destination once (screenshots in the session scratchpad) |
| Cross-process route consumption | PASS — a `.reviewSession` file written into the app-group queue from the shell was consumed on cold launch (Practice tab, session started) and removed; 0 files remained |
| Release generic-simulator build | PASS — `/tmp/LexicalTask11-release.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not verified here: real notification taps, widget button taps, and Shortcuts
invocations in extension processes need the physical-device matrix (Task 26);
the simulator runs prove the file-queue contract and the app-side consumer.

## Task 12 — Notification actions, cancellation, denial recovery, cadence (2026-09-12)

Categories now carry stable actions (`LEXICAL_REVIEW_NOW`,
`LEXICAL_REVEAL_WORD`, `LEXICAL_ADD_TO_DECK`, `LEXICAL_IGNORE_WORD`,
`LEXICAL_READ_ARTICLE`). `BanditScheduler.notificationOutcome` is a pure
mapping from (action, payload) to a typed outcome: foreground taps stage an
`AppRoute`; add/ignore write through `NotificationTriageService` on the main
actor without opening the app. The delegate is still assigned synchronously
in `didFinishLaunching`; an app-hosted test asserts that and that a
forwarded action reaches the scheduler.

Turning notifications off cancels pending and delivered reminders,
suggestions, and article-ready requests (shared prefixes
`LEXICAL_REMINDER_` / `LEXICAL_ARTICLE_READY_`) and discards staged routes.

Cadence: at most one reminder per day at 20:00, moved to the end of the
user's quiet hours (Settings; default 22–08) when it would fall inside them.
The reminder is a review reminder when cards are due that day (body uses the
due count and daily goal), otherwise a new-word suggestion; nothing is sent
on a day already reviewed; after 11 inactive days only a weekly nudge
remains. This replaces the previous three-per-day schedule.

Settings: the switch never renders on while the system has denied delivery;
a denied state shows "Notifications are off in Settings" with an Open
Settings button, the toggle has an explicit label/value, and the status is
re-read when the scene becomes active.

| Fresh local gate | Result / evidence |
| --- | --- |
| Focused tests (scheduler, triage, router) | PASS — 38 tests |
| Full SwiftPM tests | PASS — 263 tests, 0 failures; `/tmp/LexicalTask12-swift.log` |
| Full iOS scheme tests | PASS — 273 tests (192 core, 76 app, 5 UI incl. `NotificationRoutingUITests`), 0 failures; `/tmp/LexicalTask12-ios2.log` |
| Settings denied / authorized states on simulator | PASS — screenshots in the session scratchpad |
| Release generic-simulator build | PASS — `/tmp/LexicalTask12-release.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not verified here: real notification delivery, action buttons, and
Open Settings round-trips need a physical device (Task 26); the simulator
proves the mapping, cancellation bookkeeping, and the Settings states.

## Task 13 — Onboarding gates and safe replay (2026-09-12)

The page-style `TabView` is gone; onboarding renders the current step in a
non-interactive container (slide transition, crossfade under Reduce Motion),
so Primary, Skip, and Back are the only ways to move. `OnboardingProgressGate.canAdvance`
now owns the per-step completion rule (name, FSRS demo, 12/12 calibration,
≥2 interests) and is unit-tested. Replay Onboarding asks for confirmation in
an alert (a confirmation dialog on iOS 26 hid Cancel behind tap-outside) and
resets state only on Replay. Accessibility: the name field has a real label,
interest chips and style cards expose `.isSelected` and readable labels, the
FSRS demo and reading-primer sheet respect Reduce Motion, and the primer copy
now describes what Reader does today (highlighted words open a definition
with Add to deck); Task 15 revises it when every word becomes selectable.
`OnboardingStepViews.swift` was split (later steps → `OnboardingLaterStepViews.swift`,
building blocks → `OnboardingComponents.swift`) so the file-length lint gate
passes without growing the baseline. The true-UI script gained a swipe-bypass
regression; a new `--lexical-e2e-onboarding-interests-step` flag lets UI
tests reach the optional steps without twelve calibration taps.

| Fresh local gate | Result / evidence |
| --- | --- |
| Focused tests (gate, flow model, calibration store) | PASS — 14 tests |
| Full SwiftPM tests | PASS — 264 tests, 0 failures; `/tmp/LexicalTask13-swift2.log` |
| Full iOS scheme tests | PASS — 277 tests (192 core, 77 app, 8 UI incl. `OnboardingUITests`: swipe gates, skip-only, replay confirmation), 0 failures; `/tmp/LexicalTask13-ios2.log` |
| Release generic-simulator build | PASS — `/tmp/LexicalTask13-release2.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not run here: `scripts/ui_automation/run_true_ui.sh` (idb-driven) — the same
swipe regression is covered by the XCUITest suite above.

## Task 14 — Explore legibility, truthfulness, gestures, accessibility (2026-09-12)

Rendering: the leaf emboss was a filled default-foreground `Circle()` overlay
that painted over the label; it is now a stroked emboss. Node colours moved to
per-scheme hex palettes (`ExploreNodePalette`) checked by a WCAG contrast test
using the new `WCAGContrast` helper: the previous root text was 1.86:1 in
Light and leaves 3.5:1 in Dark; all node text is now ≥ 7:1 in both schemes.

Data: `DailyRootResolver` picks the day by the injected calendar's local
midnight (not UTC-day division), returns only real root members, and never
backfills unrelated lexemes; missing data yields a non-actionable empty state
instead of the Figma sample words as buttons; empty slots are absent. A root's
detail sheet is explanatory (no Add to Deck) — the policy travels on
`WordDetailData.allowsAddToDeck` because `.sheet(item:)` content read stale
`@State`.

Gestures: clamped pinch (`0.8…2.5`) and drag (`ExploreGraphTransform`),
double-tap and a VoiceOver "Reset graph position" action, no transform
animation under Reduce Motion, and the hint copy names the real controls.
The accessibility list rows no longer truncate and switch to a vertical
`AnyLayout` at accessibility sizes.

`--lexical-e2e-reset-state` now also clears roots/lexemes (UI-test launches
skip seeding, so anything present is fixture data) and
`--lexical-e2e-explore-fixture` seeds one real family; the true-UI script's
Explore test was updated to the truthful behaviour.

| Fresh local gate | Result / evidence |
| --- | --- |
| Focused tests (visual spec, resolver, Figma spec) | PASS — 18 tests |
| Full SwiftPM tests | PASS — 271 tests, 0 failures; `/tmp/LexicalTask14-swift.log` |
| Full iOS scheme tests | PASS — 286 tests (192 core, 84 app, 10 UI incl. `ExploreUITests`), 0 failures; `/tmp/LexicalTask14-ios1.log` (Explore UI re-run after a fixture lint fix: `/tmp/LexicalTask14-ui4.log`) |
| Graph render + drag on simulator | PASS — root and exactly three members, legible leaf labels, drag clamped to the pan slack (screenshots in the session scratchpad) |
| Release generic-simulator build | PASS — `/tmp/LexicalTask14-release2.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not verified here: pinch on hardware (the simulator drag confirms wiring;
scale clamping is unit-tested) and VoiceOver custom-action discovery on a
device (Task 26).

## Task 15 — Reader selection, accessibility, legibility (2026-09-12)

Ranges: tokens now carry a UTF-16 `nsRange` computed with `NSRange(_:in:)`;
the tap handler maps `UITextPosition` offsets with `Range(_:in:)` instead of
`String.index(offsetBy:)`, and base attributes span `attributedString.length`
instead of `text.count`. `ReaderTextRangeTests` round-trips ASCII, accents,
emoji before the target, apostrophes, combining marks, and a ZWJ family.

Selection: every lexical word is a `ReaderToken` and opens details (known
words included); punctuation, whitespace, and function words do nothing.
Emphasis is decoupled from selectability and reserved for tracked vocabulary
— focus words (colour, medium weight, solid underline, tinted background) and
learning words (dotted underline) — so untracked words are plain rather than
a page of underlines, and colour is never the only cue.

Accessibility: the article stays one native `UITextView` (continuous read,
Braille, native rotors intact). A "Vocabulary words" custom rotor moves the
native selection between emphasised tokens and announces "word, state
[focus word]"; an "Open selected word details" custom action opens the word
under the selection. Scrolling is disabled inside the text view, which sizes
to content under the outer `ScrollView`.

Colours: `readerBodyText` and `vocabHighlight` are adaptive
(`ReaderPalette`), asserted ≥ 4.5:1 on the reader background in Light and
Dark (body 9.6/12.4, highlight 5.0/8.4). The onboarding reading primer copy
now says "Tap any word", matching Reader.

| Fresh local gate | Result / evidence |
| --- | --- |
| Focused tests (`ReaderTextRangeTests`, `ReaderAccessibilityModelTests`) | PASS — 9 tests |
| Full SwiftPM tests | PASS — 280 tests, 0 failures; `/tmp/LexicalTask15-swift.log` |
| Full iOS scheme tests | PASS — 297 tests (192 core, 93 app, 12 UI incl. `ReaderUITests`: one native text view with the full article at normal and AccessibilityM sizes, function words inert, first lexical word opens details), 0 failures; `/tmp/LexicalTask15-ios1.log` |
| Light/Dark reader screenshots | PASS — legible body text and focus emphasis in both (session scratchpad) |
| Release generic-simulator build | PASS — `/tmp/LexicalTask15-release.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not verified here: VoiceOver rotor/action behaviour and continuous reading
need a physical device with VoiceOver on (Task 26); XCUITest cannot drive
custom rotors, so the model behind them is unit-tested instead. No snapshot
test framework was added; screenshots are the visual evidence.

## Task 16 — Recall evaluation, deferred reinforcement, safe removal (2026-09-12)

`RecallAnswerEvaluator` (LexicalCore) judges typed answers against the lemma
and configured synonyms after folding case, whitespace, punctuation, and
diacritics: `correct`, `close` (one edit on words ≥ 4 letters), `incorrect`,
or `empty`. The prompt card's Check now shows that verdict (and announces it
to VoiceOver) without revealing; Return submits the check; "Reveal answer"
is a separate action; the time to grade is recorded as the review duration.

`SessionManager` keeps a device-local `sessionNotBefore` per lemma (injected
clock, ≥ 60 s) for Again/Hard and the first Good; graduation uses
`FSRSRating.graduatesSession`. A card returns only after its delay has passed
and the required other cards ran; when nothing is eligible the session
finishes with FSRS due dates untouched, so a sole card never repeats
immediately. The deferral is never written to `ReviewEvent`, `UserWordState`,
or the FSRS due date — a regression test replays the persisted events through
`SyncConflictResolver.merge` and confirms no due date is produced. Progress
counts unique scheduled cards and the caption shows "n to reinforce".

Remove asks for confirmation in both the session and the prompt card;
confirming marks the word ignored and returns a `ReviewRemovalUndoToken`;
Undo restores status, due date, and the profile's ignore list and puts the
card back where it was (toast in the session, Undo on the prompt card).

| Fresh local gate | Result / evidence |
| --- | --- |
| Focused tests (`RecallAnswerEvaluatorTests`, session manager suites) | PASS — 21 tests |
| Full SwiftPM tests | PASS — 289 tests, 0 failures; `/tmp/LexicalTask16-swift.log` |
| Full iOS scheme tests | PASS — 308 tests (197 core, 97 app, 14 UI incl. `ReviewAndPromptUITests`: Check verdicts without reveal, separate Reveal, confirm/cancel/undo removal), 0 failures; `/tmp/LexicalTask16-ios1.log` |
| Release generic-simulator build | PASS — `/tmp/LexicalTask16-release2.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Behaviour change to note: because a deferred card cannot reappear inside its
60 s window, a session with a single due card ends after one Good (the card
stays due; only Easy graduates it in one pass). This follows product decision
2; the ledger records it so QA does not read it as a defect.

## Task 17 — Profile preferences and vocabulary management (2026-09-12)

Navigation: the Profile tab now sits in a `NavigationStack`; Interests,
Widgets, and Acquired Words are typed `SettingsDestination` links that push
`ManageInterestsView`, a new `WidgetHelpView` (what the widget currently
shows, add-from-Home-Screen steps, supported size — the app never pretends
to edit the Home Screen), and a new `VocabularyLibraryView`. Two defects
fixed on the way: the old rows had no stack ancestor so they never pushed,
and the Interests row's empty middle was not hit-testable.

Preferences: `AppPreferences` (LexicalCore) holds `AppearancePreference`
(System/Light/Dark) and the daily goal in app-group defaults; the legacy
`darkModeEnabled` and standard-defaults goal migrate once at launch without
overriding a newer choice. `ContentView`, reminders, and the widget
snapshot all read the same goal; `preferredColorScheme` follows the typed
preference (`nil` for System). Appearance and daily goal expose selected
state and value to accessibility.

Account: the profile card says "Local profile" (no fabricated email). The
account card shows a derived iCloud state (`CloudSyncStatus`: Synced,
Syncing, Signed out, Unavailable, Error — Simulator reports Unavailable),
reuses `ArticleAccountSection` (Sign in with Apple / Sign out / Delete).
Deletion stays server-first and honest about failure; after the server
confirms, a separate dialog asks whether to erase local learning data
(`LearningDataEraser`: learner rows only, seed vocabulary kept). Apple's
name/email are never inferred or displayed.

Library: segments Learning / Acquired / Known / Ignored (acquired mirrors
the widget's learnedCount until Task 18 centralises the rule), search,
details, review now (routes to the prompt card), remove with confirmation +
Undo, and restore for ignored words.

| Fresh local gate | Result / evidence |
| --- | --- |
| Focused tests (preferences, eraser, sync status, navigation model, library model) | PASS — 51 tests incl. scheduler/snapshot suites |
| Full SwiftPM tests | PASS — 300 tests, 0 failures; `/tmp/LexicalTask17-swift.log` |
| Full iOS scheme tests | PASS — 320 tests (202 core, 103 app, 15 UI incl. `SettingsUITests`: local profile, three real pushes), 0 failures; `/tmp/LexicalTask17-ios1.log` (Settings UI re-run after lint reformat: `/tmp/LexicalTask17-ui4.log`) |
| Settings / Interests / Library on simulator | PASS — screenshots in the session scratchpad |
| Release generic-simulator build | PASS — `/tmp/LexicalTask17-release2.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not verified here: Sign in with Apple, account deletion, and the local-erase
follow-up need the Task 9 backend and a Developer Program build; CloudKit
states other than Unavailable need a device with iCloud (Task 26).

## Task 18 — One acquisition rule and honest Stats (2026-09-12)

`AcquisitionService` (LexicalCore) defines acquisition once: the first
explicit Good/Easy review per lemma, ignoring Hard/Again, session attempts,
implicit exposure, ignored words, and duplicate sync event IDs. Stats
(total/today/period), the vocabulary library's Acquired segment (with the
acquisition date), and the widget's learned count all use it. The previous
Stats total counted any state with `reviewCount > 0`, so Hard-only words
were "acquired"; the widget did the same.

`AcquisitionSummaryCache` keeps the aggregate count and watermark in
app-group defaults: `ReviewWriteCoordinator` notes each first acquisition on
the write path, launch and a successful CloudKit sync repair it from
`AcquisitionService`, and the widget snapshot reads it (repairing once when
missing) instead of scanning events.

`StatsService.loadSnapshot` now throws on fetch failure and never fabricates:
the synthetic "slight upward" default curve is deleted; no events yields an
empty snapshot with an empty curve; a fetch error logs only the error type.
Stats has `.loading / .empty / .loaded / .failed`; the failure card offers
Retry and the empty CTA (routes to Practice) appears only for a genuinely
empty snapshot. Metric cards and the period picker switch to vertical
`AnyLayout` at accessibility sizes; week-grid cells and labels scale with
Dynamic Type.

| Fresh local gate | Result / evidence |
| --- | --- |
| Focused tests (acquisition, cache, Stats service incl. failure/empty, load-state, widget, library) | PASS — 32 tests |
| Full SwiftPM tests | PASS — 308 tests, 0 failures; `/tmp/LexicalTask18-swift.log` |
| Full iOS scheme tests | PASS — 331 tests (209 core, 104 app, 18 UI incl. `StatsUITests`: empty CTA → Practice, seeded metrics without CTA, AccessibilityL period picker), 0 failures; `/tmp/LexicalTask18-ios1.log` (Stats UI re-run after lint reformat: `/tmp/LexicalTask18-ui3.log`) |
| Release generic-simulator build | PASS — `/tmp/LexicalTask18-release2.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not verified here: the failure card is exercised through the injected event
source in unit tests only (SwiftData does not fail on demand in a UI test);
the CloudKit repair path needs a device with iCloud (Task 26).

## Task 19 — Truthful word metadata and complete pronunciation (2026-09-12)

`WordDetailPresentation` renders a missing part of speech as "Part of speech
unavailable" (the sheet previously defaulted to "noun"), omits IPA when it is
absent, and offers example speech only when a real sentence exists. The
"Use 'x' in a sentence." prompt placeholder is now defined once
(`ReviewCard.placeholderPrompt`), excluded from detail examples, and no
longer persisted as a `sampleSentence` by the prompt card.

`PronunciationService` (LexicalCore) speaks the word and the first example
as separate utterances, stops speech in progress before a new one, and picks
the installed voice for the learner's locale (region, then language, then
US English). Its synthesizer is injectable, so utterance text, rates, stop
behaviour, and voice choice are unit-tested. The sheet has "Pronounce word"
and "Read example" buttons with accessible labels and hints; "Read example"
is disabled without a sentence; both stay reachable at AccessibilityL.

| Fresh local gate | Result / evidence |
| --- | --- |
| Focused tests (`PronunciationServiceTests`, `WordInfoSheetUXTests`) | PASS — 19 tests |
| Full SwiftPM tests | PASS — 316 tests, 0 failures; `/tmp/LexicalTask19-swift.log` |
| Full iOS scheme tests | PASS — 341 tests (213 core, 108 app, 20 UI incl. `WordDetailUITests`: unavailable part of speech, separate speech actions, disabled example speech, AccessibilityL), 0 failures; `/tmp/LexicalTask19-ios1.log` |
| Release generic-simulator build | PASS — `/tmp/LexicalTask19-release.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not verified here: audible output and voice quality need a device (the
simulator does not exercise `AVSpeechSynthesizer` audibly in tests).

## Task 20 — Semantic colours pass contrast in Light and Dark (2026-09-12)

`ColorContrastTests` (iOS-hosted `LexicalTests`; skipped on macOS) resolves
every semantic colour through `UIColor.resolvedColor(with:)` for both
interface styles, composites translucent layers over their real backdrop,
and asserts WCAG ratios: primary/secondary/tertiary/accent text on
background, surface, and elevated surface (≥ 4.5); Reader body and
highlight; Explore root, root caption, and leaf; the four grade buttons
over the recall card; the Remove label; the primary and outline button
labels, the disabled primary label at `AppButtonTokens.disabledOpacity`
(≥ 3); tab items (selected and unselected labels, and that selection
changes the glyph rather than only its colour); the retention badge; and
the new `uiControlBorder` on every surface (≥ 3).

Measured failures fixed: tertiary text (2.4:1 Light / 2.3–3.1 Dark → now
≥ 4.5 with distinct hue at the compliant luminance), dark secondary text on
the elevated surface (4.47 → 4.9), all eight grade labels (1.7–3.1 → ≥ 4.8
with `onGradeFill`: near-black in Light, white in Dark), the Remove label
(3.8 → ≥ 4.5 via `destructiveText`), dark-mode filled buttons (3.9 → ≥ 4.5
by deepening the dark accent), and unselected tab labels (2.8 → ≥ 4.5 by
dropping the 74 % dimming; the filled glyph and weight carry selection).
The prompt-card input uses `uiControlBorder` instead of the 6 % hairline.

| Fresh local gate | Result / evidence |
| --- | --- |
| `ColorContrastTests` on simulator | PASS — 7 tests; `/tmp/LexicalTask20-contrast4.log` |
| Full SwiftPM tests | PASS — 316 tests, 0 failures; `/tmp/LexicalTask20-swift2.log` |
| Full iOS scheme tests | PASS — 348 tests (213 core, 115 app, 20 UI), 0 failures; `/tmp/LexicalTask20-ios2.log` |
| Screenshots: recall grades in Light, Dark, Dark + Increase Contrast | PASS — legible in all three (session scratchpad) |
| Release generic-simulator build | PASS — `/tmp/LexicalTask20-release.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not verified here: Differentiate Without Color has no simulator toggle;
the views that honour it (stat badges, heatmap borders) are unchanged and
covered by their existing tests. Two existing tests were corrected rather
than bypassed: the tab-bar test that asserted the dimming, and the token
scan that forbids `Color(hex:)` in feature specs (new semantic tokens
`onGradeFill`, `destructiveText`, `uiControlBorder` were added instead).

## Task 21 — Dynamic Type, touch targets, Reduce Motion (2026-09-12)

`scripts/audit_ui_metrics.py` scans `Lexical/Features`, `LexicalCore/DesignSystem`,
and `LexicalWidget` for fixed `.font(.system(size:))` calls and for
`.frame(width|height|minWidth|minHeight:)` values below 44 inside declarations
that contain `Button`/`NavigationLink`/`Toggle`/`Slider`/`Stepper`/`onTapGesture`.
Findings must be fixed or listed in `scripts/ui_metrics_allowlist.json`
(keyed by kind, file, symbol, text; unlisted, stale, and unjustified entries
fail the script). First run: 167 findings (159 fixed fonts, 8 small targets).

Fixes: every fixed font (174 call sites) now goes through
`View.scaledSystemFont(size:weight:design:relativeTo:)`, a `@ScaledMetric`
modifier in `LexicalCore/Extensions/View+Accessibility.swift`; `Font.uppercaseLabel`
uses `.caption2`. `TypographyTokenTests` scans the same folders and fails on
any fixed size. Small targets: Stats period picker (36 → 44), onboarding grade
button (42 → 44), interest chip (38 → 44), onboarding header/Skip (32 → 44 via
`minimumTouchTarget()`); the four remaining findings are icon glyphs inside
≥ 44pt controls and are allowlisted with justifications. Essential text no
longer shrinks: the flashcard lemma, recall header, and word-detail lemma wrap
instead of `lineLimit(1)` + `minimumScaleFactor`; the custom tab bar caps its
labels at `xxLarge` and offers the Large Content Viewer (the UIKit tab-bar
behaviour). Control rows that hyphenated or truncated at XXXL (prompt
Check/Reveal, both grade toolbars and contextual-action rows, onboarding
feature pills, FSRS grades, calibration rates) use `AdaptiveHStack`, which
becomes a `VStack` at accessibility sizes; fixed control heights on
text-bearing buttons and the answer field became `minHeight`. Review and
Prompt columns sit in a `ScrollView` with `minHeight = screen height`, so
grade controls stay reachable at accessibility sizes without changing the
default layout (verified by screenshot at the default size).

Reduce Motion is centralised: `MotionTokens.animation(_:reduceMotion:)`,
`spring(response:dampingFraction:reduceMotion:)`, and `transition(_:reduceMotion:)`
return `nil`/`.opacity` under the setting. All spring/scale/parallax sites use
them: `LiquidGlassButton` press scale, Explore node selection scale and hint,
onboarding progress bar, press scale, floating label, calibration indicators,
reading-primer sheet spring, the review `liquidGlassSwap` transition, card
flip, reveal, and the undo toasts. `MotionTokenTests` asserts the gating.

Automation: `LexicalUITests/AccessibilityUITests.swift` launches at
`UICTContentSizeCategoryAccessibilityXXXL` and asserts the prompt Check/Reveal
and all four grade buttons, the five tab buttons, the notifications toggle,
and the onboarding primary/Good/Skip/interest-chip controls exist, are
hittable (scrolling to them when the column is taller than the screen), and
measure ≥ 44 × 44; the system switch is asserted hittable only, since its
31pt control sits inside a taller row. `scripts/ui_automation/run_true_ui.sh` gains
`test_accessibility_largest_text_and_contrast` (simctl `content_size
accessibility-extra-extra-extra-large` + `increase_contrast enabled`) that
checks the same heights via `idb` frames and restores the simulator settings.

| Fresh local gate | Result / evidence |
| --- | --- |
| `python3 scripts/audit_ui_metrics.py` | PASS — 4 findings, 4 allowlisted, 0 unlisted/stale/unjustified |
| Full SwiftPM tests | PASS — 318 tests, 0 failures |
| Screenshots: prompt at default size and at AccessibilityXXXL, onboarding welcome at XXXL | PASS — default layout unchanged; large text wraps/stacks without truncation (session scratchpad) |
| Full iOS scheme tests | PASS — 353 tests (213 core, 117 app, 23 UI), 0 failures; `/tmp/LexicalTask21-ios3.log` |
| Release generic-simulator build | PASS — `/tmp/LexicalTask21-release.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

One existing test changed with the behaviour: unrevealed grade controls are
now `accessibilityHidden`, so `ReviewAndPromptUITests` asserts they do not
exist before Reveal instead of asserting they exist disabled.

Not verified here: the simulator exposes no Reduce Motion or Differentiate
Without Color switch, so those paths are covered by unit tests of the
gating functions and by code review of the call sites, not by a live
toggle; VoiceOver focus order was checked through identifiers, labels,
traits, and the Reader rotor from Task 15, not with a screen reader session.

## Task 22 — User-facing copy in String Catalogs (2026-09-25)

Three catalogs exist: `Lexical/Resources/Localizable.xcstrings` (app),
`LexicalCore/Resources/Localizable.xcstrings`, and
`LexicalWidget/Localizable.xcstrings`, registered in the Xcode targets (a new
LexicalCore Resources phase) and in `Package.swift` (`defaultLocalization:
"en"`). The project sets `SWIFT_EMIT_LOC_STRINGS` and
`LOCALIZATION_PREFERS_STRING_CATALOGS`, so the compiler records every
`LocalizedStringKey`, `LocalizedStringResource`, and `String(localized:)`
literal, with correct `%lld`/`%@` specifiers.

String-typed copy that bypassed localization now goes through
`String(localized:)`: error descriptions (article access, account deletion,
backup, subscriptions, routing), notification titles/bodies/actions, sync
status and detail, completion and empty states, VoiceOver labels, values,
hints, rotor and custom-action names, announcements, tab labels, onboarding
labels, and Settings. Reusable views take `LocalizedStringKey` where their
callers pass literals; section headings use `.textCase(.uppercase)` instead of
upper-case source strings. LexicalCore resolves from its own bundle
(`Bundle.lexicalCore`: `Bundle.module` under SwiftPM, the framework under
Xcode) for `String(localized:bundle:)`, `Text(_:bundle:)`, and App Intent
dialogs (`LocalizedStringResource.BundleDescription.lexicalCore`); widget text
rendered from LexicalCore therefore no longer depends on the widget bundle.
Interest tags stay stable English identifiers (stored and sent to the article
service) while their names display localized; `UserWordStatus.title` replaces
`rawValue.capitalized`; the placeholder prompt is detected against the
localized template. Plural variations cover review counts, words, words per
day, quick checks, the article allowance, and the due-card intent dialog.

Keys are the English source text (Apple's catalog default) rather than the
namespaced keys the plan suggested; the gate below catches drift instead.

`scripts/verify_localization.sh` builds with the compiler extraction, syncs
each catalog from its target's `.stringsdata`, and fails when a catalog is out
of date (`update` rewrites them). `scripts/audit_localization.py` then scans
every literal that could be a key (`xcstringstool extract
--all-potential-swift-keys`) and fails on prose, single capitalised words, or
upper-case headings that are neither localized nor justified in
`scripts/localization_allowlist.json` (35 entries: model prompts, previews,
developer diagnostics, the English support report, and vocabulary content),
on LexicalCore localization calls without `bundle:`, and on stale entries.
First scan: 459 candidates.

| Fresh local gate | Result / evidence |
| --- | --- |
| `bash scripts/verify_localization.sh` | PASS — catalogs in sync (app 523 keys, core 92, widget 2); 35 findings, all allowlisted |
| `LocalizationTests` | PASS — 5 on simulator (catalog hygiene, plurals from app and LexicalCore bundles, bundle separation, tag stability, placeholder detection); 3 on SwiftPM |
| Pseudolanguage (`-NSDoubleLocalizedStrings YES`) | PASS — `testPseudolanguageKeepsPrimaryActionsReachableAtNormalAndLargestSizes` at default and AccessibilityXXXL; screenshots of Reading, Stats, Explore, onboarding premium, and the prompt show every interface string doubled and wrapping without clipping (session scratchpad) |
| Full SwiftPM tests | PASS — 321 tests, 0 failures; `/tmp/LexicalTask22-swift.log` |
| Full iOS scheme tests | PASS — 359 tests (213 core, 122 app, 24 UI), 0 failures; `/tmp/LexicalTask22-ios.log` |
| Release generic-simulator build | PASS — `en.lproj/Localizable.stringsdict` in the app and in LexicalCore.framework; `/tmp/LexicalTask22-release.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace | PASS |

Not verified here: no second language exists yet, so no translated build was
exercised; SwiftPM copies `.xcstrings` without compiling them, so plural forms
are asserted only in the Xcode-hosted run. The pseudolanguage doubles format
strings imperfectly (for example `lld-lld min read 3-4 min read`); that is an
artefact of the system switch, not of the catalogs. Article text, vocabulary,
definitions, and article categories stay English by design (the product
teaches English).

## Task 23 — Intentional iPad and multitasking layouts (2026-09-25)

Before: on an 11-inch iPad every screen stretched edge to edge — Reading
cards and Settings at ~790pt, body lines over 130 characters, a recall card
that filled the whole screen height, and tab items spread across the width.
`UIRequiresFullScreen` blocked Split View and Slide Over.

`LexicalCore/DesignSystem/AdaptiveLayout.swift` defines the limits
(`readableWidth` 680, `contentWidth` 1000, `cardMinimumWidth` 280,
`recallCardMaxHeight` 520) and `View.adaptiveWidth(_:)`, which centres
content and caps its width while leaving compact windows (iPhone, one-third
and one-half splits) at full width. Reading lays its cards out in an
adaptive grid (one column on iPhone and in splits, two on an iPad in
portrait, three in landscape) with the account prose held to the readable
width; Stats, Profile, the Reader column, Practice, the prompt card, onboarding,
and Explore's header and tips are centred at the readable width, and recall
sizing scales from the capped width; Explore keeps its already-clamped graph
canvas. The custom tab bar keeps its five destinations grouped within 600pt
(the router and tab state are untouched, so no sidebar was introduced).
`UIRequiresFullScreen` is removed and the app declares portrait and both
landscape orientations on iPhone and all four on iPad.

`LexicalUITests/AdaptiveLayoutUITests.swift` asserts, on whichever simulator
it runs, that the Stats periods and grade buttons sit centred within the
readable width and the tab items within 600pt in portrait and landscape,
that Reading cards never exceed the content width and form columns on wide
windows, and that rotating keeps a revealed prompt card and the selected
tab. `LexicalTests/AdaptiveLayoutTests.swift` checks the grid's column count
at iPhone, one-third split, one-half split, and iPad portrait and landscape
widths. `run_true_ui.sh` runs the adaptive suite on `IPAD_SIM_ID` when set.
DEBUG launch flags `--lexical-debug-open-review` and `--lexical-debug-open-profile`
join the existing Explore and Stats flags.

| Fresh local gate | Result / evidence |
| --- | --- |
| Adaptive + accessibility UI tests on iPad Air 11-inch (M4), iOS 26.5 | PASS — 7 tests; screenshots of Reading (two-column grid), Stats in portrait and landscape, and the revealed prompt in landscape in `/tmp/LexicalTask23-ipad.xcresult` |
| iPad screenshots before and after (Reading, Stats, Explore, Practice, Profile, prompt) | PASS — content centred at bounded widths (session scratchpad) |
| Full SwiftPM tests | PASS — 323 tests, 0 failures; `/tmp/LexicalTask23-swift.log` |
| Full iOS scheme tests on iPhone 17 Pro (includes rotation to landscape) | PASS — 364 tests (213 core, 124 app, 27 UI), 0 failures; `/tmp/LexicalTask23-ios.log` |
| Localization gate | PASS — two new reader-badge keys synced; 42 findings, all allowlisted |
| Release generic-simulator build | PASS — built Info.plist has no `UIRequiresFullScreen` and lists the orientations; `/tmp/LexicalTask23-release.log` |
| Release bundle gate | PASS (`EXPECT_WIDGET=1 EXPECT_PRODUCTION_ENTITLEMENTS=0`) |
| SwiftLint (baseline gate) / SwiftFormat / diff whitespace / UI metrics audit | PASS |

Not verified here: XCTest cannot open Split View, Slide Over, or Stage Manager
windows, so split widths are covered by the column-count unit test and by
compact widths already exercised on iPhone, not by a live split; no physical
iPad or external display was used. The Reader badge values (`%lld new`,
`%lld learning`) became localized keys in this task after the stricter
location-based audit (below) exposed them.

The localization audit now matches the compiler's extracted literals by
source location rather than by key text; the key match had hidden String
literals whose text happened to equal a localized key elsewhere. The newly
surfaced items were the reader badges (fixed) and stable interest tags, an
article category, and a vocabulary label (justified in the allowlist).

## Task 24 — Seed quality release gate (2026-09-25)

`scripts/validate_seed.py` is now a release gate with 19 zero-threshold rules
(duplicates, missing definition/rank/IPA, malformed IPA, unsafe or scam
content, cloze position, example target/length/duplication/count, fill-in
templates, dictionary quotations, review rejections, roots integrity); the
old warn-only mode is gone. `validate_seed_safety.py` also scans definitions
and catches sexual, self-harm, and scam phrasing. `clean_seed_quality.py`
applies only deterministic repairs and no longer invents template sentences
to fill gaps. Each rule has a failing fixture in `tests/test_validate_seed.py`,
`scripts/db/test_clean_seed_quality.py`, and
`scripts/db/test_validate_seed_safety.py`.

Measured before repair: 459 entries without IPA, 47 malformed IPA values,
11,442 wrong cloze indices (72%), 10,214 fill-in template examples (64% of
all examples: one skeleton reused by up to 661 words), 100 dictionary
quotations, and 5 unsafe findings. After repair the gate passes: 4,868
entries (459 IPA-less and one unsafe lemma removed per fixed product decision
12), 5,507 examples, every cloze index recomputed, 23 dangling root
references pruned. 2,914 entries now have no example sentence and use the
honest prompt fallback instead of a template.

The provenance inventory, gate commands, before/after counts, and review
record are in `docs/word_db_quality_report.md`; per-row dispositions are in
`docs/word_db_review_2026-09-25.csv`. `Lexical/Resources/Acknowledgements.plist`
ships notices for Wiktionary (CC BY-SA 4.0), Tatoeba (CC BY 2.0 FR), and the
Norvig frequency data. Settings > Acknowledgements lists them, and
`tests/test_acknowledgements.py` fails if a source marked "attribution
required" in the report is missing from the plist. The word sheet now shows
`[x]`/padded IPA as `/x/`.

| Fresh local gate | Result / evidence |
| --- | --- |
| `python3 scripts/validate_seed.py` | PASS — 0 findings on all 19 rules (before: 22,273 findings) |
| `python3 scripts/db/validate_seed_safety.py --seed-path …/seed_data.json` | PASS |
| `python3 -m unittest discover -s tests -p 'test_*.py'` | PASS — 59 tests |
| `PYTHONPATH=scripts/db python3 -m unittest discover -s scripts/db -p 'test_*.py'` | PASS — 23 tests |
| Cleanup idempotence (`clean_seed_quality.py --dry-run` on the result) | PASS — no further changes |
| Full SwiftPM tests | PASS — 323 tests, 0 failures; `/tmp/LexicalTask24-swift.log` |
| Full iOS scheme tests | PASS — 365 tests (213 core, 125 app, 27 UI), 0 failures; `/tmp/LexicalTask24-ios.log` |
| Release generic-simulator build + bundle gate | PASS — bundle contains the cleaned seed, roots, and `Acknowledgements.plist`; `/tmp/LexicalTask24-release.log` |
| Localization gate / SwiftLint / SwiftFormat / diff whitespace / UI metrics | PASS |

**Not release-cleared (blockers recorded in the report):** no source has a
named approving owner; Wiktionary data carries share-alike obligations the
owner must accept; the Oxford CEFR data, the roots file, and an external
batch-enrichment step have unknown or proprietary terms; example sentences
have no per-sentence provenance. The manual review is an assistant
pre-review (reviewer recorded as Claude, not a human sign-off) of 100% of
safety-flagged rows and a 200-row sample (seed 20260925) of changed entries
with rank ≤ 5,000. It found wrong-sense or unhelpful definitions in 46/200
(e.g. `conference` defined as a pear cultivar) and POS labels that disagree
with the definition in 111/200. It also found song lyrics and a novel
quotation among examples: 6 were rejected and are now gated, 7 more were
removed by the new rules. None of these can be fixed deterministically; they
need a cleared source or human editing.

## Task 25 — Release verification matrix (2026-09-25)

`scripts/run_release_matrix.sh` runs every automated gate for `HEAD`,
recording status, duration, and log per gate in `<OUT>/summary.tsv`; it keeps
going after a failure and records the signed-archive gates as BLOCKED unless
`SIGNED=1` runs on a machine with signing assets. Harness fixes made while
building the matrix: the idb true-UI driver was replaced by an XCUITest
configuration matrix (idb_companion 1.1.8 returns an empty accessibility tree
on iOS 26), and its two idb-only flows were ported to XCUITest; the black-box
e2e script now writes preferences through the app (cfprefsd discarded its
on-disk plist edits) and reads the store from the app group; the bundle
verifier requires `Acknowledgements.plist` and archive dSYMs, inspects an
unsigned archive's structure without demanding entitlements, and prints a
resource inventory and tree hash; the clean-checkout run adds the Python,
seed, UI-metric, shellcheck, and localization gates.

Defects the matrix found and fixed (each re-verified below):

- `swift test` reported an unhandled fixture (a release gate) — the
  path-loaded FSRS golden vectors are now excluded from the SwiftPM target.
- Static analysis: `CKSyncEngine.sentDatabaseChanges` fell through
  `@unknown default` (now named), an unused `try?` result, and a
  non-Sendable warning on the acquisition cache.
- Task 21 missed fixed fonts: its audit matched only
  `.font(.system(size:))`, so 13 serif headlines built with
  `Font.display(size:)` and the flashcard's bolded answer word never scaled.
  They now scale, the fixed helper is gone, and the audit and
  `TypographyTokenTests` catch any `.system(size:)` or `.display(size:)`. At
  accessibility sizes the onboarding header no longer breaks mid-word and
  interest chips get a full row. The earlier Task 21 statement that every
  fixed font was migrated was therefore incomplete until this commit.
- The localization audit crashed in checkouts under symlinked temporary
  paths (`/var` → `/private/var`); caught by the clean-checkout gate.
- One first-run failure of
  `AccessibilityUITests.testOnboardingActionsStayHittableAtLargestTextSize`
  (at `7b60c3d`, on the first UI test after a clean build and after an iPad
  cold start) did not reproduce in four isolated runs or in the final
  matrix. Its failure hierarchy showed onboarding back on Welcome after
  "Get Started"; the root cause is not established. The test now keeps a
  screenshot after each scroll attempt when it fails, so a recurrence
  carries evidence. Recorded here as an open observation, not a pass.

Environment for every automated row: Claude (AI assistant) in this session,
2026-09-25; Apple M4, macOS 26.6.2 (25G83), Xcode 26.5 (17F42), Swift 6.3.2;
simulators iPhone 17 Pro iOS 26.5 (`8BB97985`), iPad Air 11-inch (M4) iOS
26.5 (`A638D6C0`). Evidence directories: `/tmp/LexicalRelease-ea26ca7/`
(full matrix) and `/tmp/LexicalRelease-6bfc8a2/` (re-run after the audit
fix; `git diff ea26ca7 6bfc8a2` touches only `scripts/audit_localization.py`,
which only the localization and clean-checkout gates execute).

### Non-waivable release gates

| # | Gate | Status | Commit | Command / procedure | Evidence | SHA-256 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Fresh `git archive HEAD` checkout builds Debug and Release | PASS | `6bfc8a2` | `SIM_ID=8BB97985… bash scripts/verify_clean_checkout.sh` (SwiftPM, Python, seed, UI metrics, shellcheck, 367 scheme tests, Debug + Release builds, localization, bundle gate) | `/tmp/LexicalRelease-6bfc8a2/clean-checkout.log` | Release `.app` tree `5cfcc370…9487e` |
| 2 | `swift test` has no unhandled-file warning and passes | PASS | `ea26ca7` | `swift test --scratch-path <OUT>/swift` + grep for "unhandled" | `/tmp/LexicalRelease-ea26ca7/swift-test.log` (323 tests) | — |
| 3 | Shared `Lexical` scheme with unit and UI testables runs | PASS | `ea26ca7` | `xcodebuild … -destination id=8BB97985… clean test` | `/tmp/LexicalRelease-ea26ca7/xcode-test.log` (367 tests: 213 core, 125 app, 29 UI) | — |
| 4 | Release `.app` has privacy manifest, icon, widget | PASS | `ea26ca7` | unsigned `archive` (`CODE_SIGNING_ALLOWED=NO`) + `verify_release_bundle.sh` | `/tmp/LexicalRelease-ea26ca7/unsigned-archive-bundle.log` | `.app` tree `0bad67f5…9030d7`; `.xcarchive` tree `2c937ad8…f48023` |
| 5 | Release `.app` has no `.p12`/`.jsonl`/`.log`/backup seed/temp icon/StoreKit config | PASS | `ea26ca7` | same bundle gate plus a `find` over the archive | same | same |
| 6 | Signed archive proves production push, app group, iCloud, App Attest, Sign in with Apple (app) and app group (widget) | BLOCKED | — | `SIGNED=1 scripts/run_release_matrix.sh` on a release machine | no Apple Developer Program membership or signing assets on this machine | — |
| 7 | Local review transitions and CloudKit replay give identical state for every grade sequence | PASS | `ea26ca7` | `ReviewReplayParityTests` (every grade, hard-only, lapse-heavy, implicit events), `SyncConflictResolverTests`, `CloudSyncEngineTests.testSameLemmaConcurrentGradesMergeByEventIdAndReplayOnce` in the scheme run | `/tmp/LexicalRelease-ea26ca7/xcode-test.log` | — |
| 8 | Release cannot construct `MockLLMProvider`; symbol/resource scan clean | PASS | `ea26ca7` | bundle gate scans every embedded executable for the symbol | `/tmp/LexicalRelease-ea26ca7/unsigned-archive-bundle.log` | as row 4 |
| 9 | `ARTICLE_API_BASE_URL` is a deployed HTTPS service accepting App-Attest requests from the signed build | BLOCKED | — | Task 9 | no backend repository or staging service exists | — |
| 10 | VoiceOver can select a Reader word without coordinate tapping | PARTIAL | `ea26ca7` | `ReaderAccessibilityModelTests` (rotor order, navigation, action target) pass; the rotor and custom action are installed on the native text view | scheme run log | — |
| 11 | Light, Dark, accessibility sizes, Reduce Motion, iPhone, iPad portrait/landscape, split-screen UI tests | PARTIAL | `ea26ca7` | `scripts/ui_automation/run_true_ui.sh`: iPhone Light (29), iPhone Dark + Increase Contrast (29), iPad (11) all pass | `/tmp/LexicalRelease-ea26ca7/true-ui/` (logs, `.xcresult` bundles) | — |
| 12 | StoreKit sandbox, notification actions, widget interaction, CloudKit two-device sync, persistence migration on physical devices | BLOCKED | — | Task 26 | no physical devices or Apple Developer Program membership | — |

Row 10 is PARTIAL because XCUITest cannot drive the VoiceOver rotor; an
end-to-end VoiceOver session is a Task 26 device check. Row 11 is PARTIAL
because Reduce Motion has no simulator switch (covered only by
`MotionTokenTests` and code review) and XCTest cannot open split-screen
windows (covered only by `AdaptiveLayoutTests` column policy).

**Summary (computed from the rows): 7 PASS, 2 PARTIAL, 3 BLOCKED of 12.
Only PASS satisfies a gate, so the release is not green: no TestFlight
submission.**

### Automated matrix rows

| Gate | `ea26ca7` | Re-run at `6bfc8a2` | Log |
| --- | --- | --- | --- |
| swift-test (323, no unhandled files) | PASS | — | `swift-test.log` |
| swiftformat / swiftlint (baseline, 0 violations) / shellcheck | PASS | shellcheck PASS | `swiftformat.log`, `swiftlint.log`, `shellcheck.log` |
| python-tests / python-db-tests | PASS (62 / 23) | python-tests PASS (62) | `python-tests.log`, `python-db-tests.log` |
| seed-gate / seed-safety / ui-metrics | PASS | — | `seed-gate.log`, `seed-safety.log`, `ui-metrics.log` |
| localization (build + catalog sync + audit) | PASS | PASS | `localization.log` |
| xcode-test (`clean test`, 367 tests) | PASS | — | `xcode-test.log` |
| analyze | PASS — no analyzer findings; 27 Swift 6 concurrency warnings about capturing `UNUserNotificationCenter` remain (Swift 5 mode, not errors) | — | `analyze.log` |
| unsigned-archive + bundle gate | PASS | — | `unsigned-archive*.log` |
| signed-archive + bundle gate | BLOCKED | — | no signing assets |
| e2e (17 assertions) | PASS | — | `e2e.log`, `e2e/` |
| true-ui (29 + 29 + 11 tests) | PASS | — | `true-ui/` |
| clean-checkout | FAIL (audit path bug) | PASS | `clean-checkout.log` |

Earlier on the same day at `fc7027e`, the scheme also passed `clean test`
on an iPhone 16e (iOS 26.2) simulator (367 tests); the plan names that
device, but `name=iPhone 16e` alone does not resolve because the device
exists only on the 26.2 runtime, so the run used its id.

### Archive inspection (unsigned archive at `ea26ca7`)

- Bundle `com.lexical.Lexical` 1.0 (1), minimum iOS 17.0; URL scheme
  `lexical`; primary icon `AppIcon` (`AppIcon60x60@2x`, `AppIcon76x76@2x~ipad`).
- Orientations: iPhone portrait and both landscapes, iPad all four;
  `UIRequiresFullScreen` absent.
- Privacy manifest: `NSPrivacyTracking` false; collected Name, EmailAddress,
  UserID, PurchaseHistory, ProductInteraction, OtherUserContent;
  required-reason API UserDefaults (`CA92.1`, `1C8F.1`). The widget carries
  its own manifest.
- One embedded extension, `LexicalWidget.appex`; dSYMs for the app, the
  LexicalCore framework, and the widget.
- `Acknowledgements.plist` lists `wiktionary`, `tatoeba`, `norvig`.
- Resources: 25 files, 7.9 MiB; largest `seed_data.json` (2.2 MiB), the app
  and LexicalCore executables, `Assets.car`, `roots.json`. No credentials,
  logs, backups, StoreKit configuration, or test configuration.
- Entitlements: not inspectable (unsigned) — see gate 6.

## Task 26 — Physical-device and service acceptance (2026-09-25)

None of the acceptance steps could run: this environment has no physical
iPhone or iPad, no Apple Developer Program membership (so no signed build,
TestFlight, sandbox StoreKit, App Attest, production CloudKit, or APNs), and
no article backend (Task 9). Each step is recorded BLOCKED; nothing below is
inferred from simulator results.

| Step | Scope | Status | Blocked on |
| --- | --- | --- | --- |
| 1 | StoreKit sandbox purchases, cancel/revoke, refund sheet, restore, live updates, cross-device gates; Sign in with Apple refresh, revocation, App Attest rotation and replay, account deletion | BLOCKED | Developer Program, App Store Connect products, devices, backend |
| 2 | CloudKit two-device matrix (offline reviews, concurrent grades, convergence, incremental sync, v1 migration, mixed-version devices, signed-out/restricted status) | BLOCKED | Signed TestFlight build with the production container, two devices |
| 3 | Widget install and grading from the signed app; notification default and custom actions from every app state; opt-out leaves no app-owned requests | BLOCKED | Signed build on a device (simulator coverage exists: `NotificationRoutingUITests`, widget intent and snapshot unit tests) |
| 4 | Upgrade from a `LexicalSchemaV6` build with representative data; corrupt-store recovery, export, backup, reset | BLOCKED | Device install of a pinned V6 build. Simulator coverage is partial: storage recovery is UI-tested (`BootstrapAndRecoveryUITests`), but the only schema-migration test covers V4 (`GeneratedContentLifecycleTests`), not an upgrade from V6 |
| 5 | VoiceOver primary flows and Reader paragraph/rotor reading; XXXL, Reduce Motion, Increase Contrast, Differentiate Without Color; SE-class, current iPhone, iPad split | BLOCKED | Physical devices; simulator equivalents are in the Task 21–25 rows |
| 6 | Documentation reconciliation | DONE (see below) | — |

Documentation reconciled in this task:

- `README.md` now documents the app, canonical build/test commands, the
  release matrix, service configuration without secrets, and external setup;
  the former README (seed sentence pipeline) moved to
  `docs/seed_sentence_pipeline.md`.
- `CHANGELOG.md` records the remediation as unreleased.
- `docs/project_implementation_plan.md` carries a status note (historical
  build log, not release evidence); the 11 checked items that named files no
  longer in the tree were corrected (10 unchecked with their replacements,
  one narrowed to the files that exist).
- `docs/reviews/app-privacy-data-map.md` matches the shipped manifest and the
  current deletion paths: account deletion is client-complete but
  server-unverified; the local erase is offered only after account deletion;
  iCloud copies are not deleted in-app; `emailRelay` is never written by the
  client, so its EmailAddress declaration is conservative (owner decision).
- CI (`.github/workflows/verify.yml`) now runs the bundle gate on the
  unsigned archive. The workflow was not run from this session (no push).

Still owner/external: the App Store privacy questionnaire and published
policy at `https://lexical.app/privacy` (not verifiable here), corpus
licence approvals (`docs/word_db_quality_report.md`), attribution presence in
a signed app, and every BLOCKED row above and in Task 25.

**Release status: not release-ready.** Task 25 release gates: 7 PASS,
2 PARTIAL, 3 BLOCKED; Task 26 acceptance: 5 of 5 device/service steps
BLOCKED. No TestFlight submission.

## Post-matrix code audit (2026-09-25)

A code audit after Task 26 found five defects in the working tree on top of
`28c5893`. All five are fixed, with regression tests where behavior changed.

| # | Defect | Fix | Evidence |
| --- | --- | --- | --- |
| 1 | Word-state and profile edits outside the review path (ignore, add to deck, restore, undo, onboarding rank) bumped `stateUpdatedAt` but never entered the CloudKit dirty queues, so they never reached other devices | `UserWordState.touch()`/`status` and the new `UserProfile.touch()` mark the row dirty; remote merges assign raw fields, so nothing echoes back; the legacy V1→V2 backfill keeps raw writes so it never persists the queue once per row | `CloudSyncEngineTests.testLocalEditsWithoutAReviewUpload` (fails with the fix removed, passes with it) |
| 2 | Uploads ran once per launch; edits made after launch waited for the next cold start | `RootView` runs the manual sync on every foreground and background transition, holding a background-task assertion | iOS build and scheme run (below); live CloudKit stays BLOCKED (gate 12) |
| 3 | The CKSyncEngine upload path rebuilt records without their server change tag, so every re-save of an existing record failed, and the failure handler re-queued it immediately (retry loop) | The adapter is receive-only; uploads use `performSync` (`.changedKeys`); stale engine-queued uploads are dropped at start | code review; unused `queuedChanges`/`confirmDelivered` removed |
| 4 | A widget grade claimed by a process that died mid-apply stayed in `processing/` forever, even though the comment promised a retry after a crash | `PendingReviewCommandStore.requeueInFlight()` runs once at app launch; the event ID keeps the retry idempotent | `WidgetSnapshotServiceTests.testCommandClaimedByADeadProcessRetriesAfterRelaunch` |
| 5 | Swift 6 warnings: `UNUserNotificationCenter` captured in `@Sendable` callbacks (`BanditScheduler`), `NSLock` from async code in the test fake database | Fetch the center inside each callback; `NSLock.withLock` | `swift build` and `swift test` emit no warnings |

Verification (uncommitted tree on `28c5893`; Apple M4, Xcode 26.5, iPhone 17
Pro iOS 26.5 `8BB97985`):

- `swift test`: 325 tests, 0 failures, no compiler warnings, no unhandled files.
- `xcodebuild -project Lexical.xcodeproj -scheme Lexical -destination
  id=8BB97985… test`: 369 tests (215 core, 125 app, 29 UI), 0 failures, no
  compiler warnings.
- `swiftformat --lint .` and `scripts/run_swiftlint.py`: 0 violations.
- The migration-loop and comment-only edits landed after the scheme build;
  the later `swift test` run covers them.

Open, not changed:

- Review sessions write the FSRS transition with the grade that graduates the
  card (Good/Easy). Again/Hard inside a session are session attempts that
  FSRS never sees, which is at odds with fixed decision 1 ("Hard is a recalled
  card for FSRS math"). `SessionManagerSerializationTests` asserts this
  behavior, so it is a product decision, not a silent fix.
- The first-run `AccessibilityUITests.testOnboardingActionsStayHittableAtLargestTextSize`
  observation above is still unreproduced.
- Whole-profile last-writer-wins can drop a concurrent `ignoredWords` edit
  from another device (the per-word state still syncs).
