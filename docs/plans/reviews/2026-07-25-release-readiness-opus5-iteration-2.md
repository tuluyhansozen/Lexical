# Opus 5 Plan Review — Iteration 2

**CLI model argument:** `claude-opus-5` via Claude CLI 2.1.215  
**Runtime metadata check:** `modelUsage.claude-opus-5`  
**Plan reviewed:** `docs/plans/2026-07-25-release-readiness-remediation.md`  
**Verdict returned before final revision:** REVISE

The reviewer prose incorrectly self-identified as “claude-opus-4-5.” The exact CLI invocation used `--model claude-opus-5`, and a separate JSON-mode metadata check returned `modelUsage: {"claude-opus-5": ...}`. Runtime metadata, not generated self-description, is the authority.

## Blocking findings returned

1. The persisted 60-second reinforcement due date conflicted with pure FSRS replay parity.
2. Apple identity tokens are short-lived and cannot act as a silent per-request session.
3. An advisory `flock` did not make cross-process SwiftData contexts coherent.
4. Stopping v1 CloudKit consumption after the migration marker could lose reviews from older devices, and the Production container/schema gate was missing.
5. The privacy manifest covered required-reason APIs but not collected backend data.
6. Task 1 used `xcodebuild` before Task 2 established the authoritative iOS/CI lane.
7. One accessibility element per Reader token would regress native continuous reading and text rotors.
8. The zero-missing-IPA gate lacked source/provenance/license clearance.
9. Waiver/partial language could allow an unmet release gate to be summarized as release-ready.

## Final technical disposition

- **Finding 1:** FSRS remains the only persisted and synced due-date authority. Active-session reinforcement uses a device-local, non-synced `sessionNotBefore`, with a parity regression proving replayed and local due dates stay equal.
- **Finding 2:** Initial Sign in with Apple becomes a one-time backend exchange. The backend verifies the Apple token/code, stores Apple refresh credentials server-side, issues a rotating App-Attest-bound backend session, and handles revocation. Expiry, rotation, replay, and refresh-failure tests are explicit.
- **Finding 3:** The plan removes multi-process SwiftData writes. The app owns all writes through an app-process model actor; the widget reads an immutable snapshot and stages idempotent commands that open and are consumed by the app.
- **Finding 4:** The migration marker stops only the initial import. Changed v1 snapshots continue merging until telemetry plus minimum-version enforcement proves no v1 writers remain. Production schema deployment, Production iCloud entitlements, and a TestFlight two-device matrix are non-waivable.
- **Finding 5:** The shipped manifest now includes `NSPrivacyTracking` and audited `NSPrivacyCollectedDataTypes`. One data map reconciles manifest, App Store answers, backend behavior, retention/deletion, and the published policy.
- **Finding 6:** Task 1 no longer claims an iOS bundle build. Task 2 establishes the `ios-release-gates` CI lane and then performs Task 1’s Release bundle verification. Every later iOS gate records a local transcript or CI URL.
- **Finding 7:** Reader preserves native `UITextView` accessibility and adds a vocabulary custom rotor/action. Device QA must prove both continuous paragraph reading/native rotors and non-coordinate word-detail access.
- **Finding 8:** Task 24 begins with per-field provenance and license clearance. Unknown/incompatible data is blocking, required notices ship in Settings, and IPA-uncovered entries leave the canonical seed instead of using an unapproved source.
- **Finding 9:** Release gates are explicitly non-waivable. FAIL, BLOCKED, PARTIAL, or missing evidence means no TestFlight. Evidence rows include command/procedure, commit, CI/transcript, tester/device/build, and artifact SHA-256.

## Nonblocking corrections incorporated

- Widget reloads use `WidgetConstants.microDoseKind`, never a second hardcoded kind.
- Persistence recovery asserts that the current schema has no external-storage sidecars and requires verified support-directory backup if that changes.
- App launch registers for remote notifications so `CKSyncEngine` can receive push-driven changes.

No third Opus review was run; the user requested exactly two review iterations. The final revised plan incorporates both review rounds and is validated locally for structure, paths, and internal task/test placement.
