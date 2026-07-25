# Opus 5 Plan Review — Iteration 1

**Model:** `claude-opus-5` via Claude CLI 2.1.215  
**Plan reviewed:** `docs/plans/2026-07-25-release-readiness-remediation.md`  
**Verdict:** REVISE

## Blocking findings returned

1. A new unique, non-optional review submission ID would create an unsafe SwiftData migration.
2. A CloudKit record name must not use Swift `Hasher`/`hashValue`.
3. Copying a live SQLite/WAL/SHM set is not a trustworthy recovery backup.
4. A device-local v1-to-v2 CloudKit migration flag permits repeated import and resurrection.
5. Server-authoritative article quota needs a defined authenticated subject and verified entitlement.
6. The proposed forgetting curve was FSRS v4 rather than FSRS-4.5, and its tests did not discriminate between them.
7. Several entitlement/icon assertions were assigned to XCTest even though they require artifact inspection.
8. The plan omitted remote-notification background mode, Release push-entitlement verification, and a reliable required-reason API audit.
9. Routes written by intents/extensions need cross-process app-group persistence.
10. LexicalCore-localized strings need a LexicalCore resource bundle and explicit bundle resolution.
11. An unsigned archive cannot prove signing or embedded entitlements.
12. Task 1 tried to inspect an app bundle before ensuring one existed.
13. `scripts/**/*.sh` is not a portable recursive shellcheck input.
14. Two references pointed to Task 24 instead of the physical-device matrix in Task 26.
15. Adding three Xcode test targets in one step was too broad and lacked a toolchain preflight.
16. The proposed fixed-size/touch-target lint patterns could not perform numeric comparisons.

## Technical disposition

The revision applies the intent of all 16 findings, with these repository-specific corrections:

- **Finding 1:** The repository already has `ReviewEvent.eventId`, a unique stable string, and sync already unions events by it. The revised plan reuses caller-supplied `eventId` as the idempotency key. It does not add or migrate a redundant `submissionID`.
- **Finding 3:** The reviewer proposed `NSPersistentStoreCoordinator` APIs, but Lexical is SwiftData-based and does not expose its coordinator. The revised plan uses SQLite’s online backup API (`sqlite3_backup_*`), verifies the destination with `PRAGMA integrity_check`, and blocks reset when verification fails.
- **Finding 5:** The revised plan uses Sign in with Apple as the cross-device account subject, App Attest for app/device integrity, and server verification of StoreKit transaction JWS data. Local learning remains available without sign-in; server article generation requires a verified account.
- **Finding 6:** The reviewer’s formula correction was valid, but its example values were not. With `DECAY = -0.5`, `FACTOR = 19/81`, and stability 10, the verified values are:
  - elapsed 1: `0.9884739856290503`
  - elapsed 30: `0.7661308776828737`
  - requested retention 0.8 interval: `23.98026315789473`
- **Finding 9:** Apple documents that an AppIntent with `openAppWhenRun = true` runs in the app process. The revised plan still uses an app-group file-backed pending-route store so widget, notification, and cold-start paths have one durable mechanism.
- **Finding 10:** The repository target path is `LexicalCore`, not `Sources/LexicalCore`; the revised resource path is `LexicalCore/Resources/Localizable.xcstrings`.

## Nonblocking changes accepted

- Record a Git-history/cached-artifact incident decision after certificate revocation.
- Use deterministic CloudKit zone creation/recovery and one shared widget-kind constant.
- Put optional `acquiredAt` on `UserWordState` so the widget does not scan all reviews.
- Run contrast tests in the iOS-hosted test target.
- Add a lint baseline and an executable UI-metrics audit script.
- Bound the manual seed review sample.
- Make IPA completeness an explicit product decision.
- Keep local networking exceptions Debug-only.
- Add focused test commands before every feature/design commit.
- Delay removal of `UIRequiresFullScreen` until adaptive layouts pass.
- Pin and verify iOS 17 as the minimum deployment target.
- Preserve early notification-delegate registration.
- Correct StoreKit sandbox refund/revocation wording.
- Test migration from a build pinned to schema V6.
- Add backend privacy-label/policy work to release acceptance.
- Use GitHub Actions as the explicit CI system.
