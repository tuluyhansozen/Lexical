# Lexical Release-Readiness Remediation Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Make Lexical safe to ship by fixing every release blocker and material correctness, integration, feature, design, accessibility, data-quality, and tooling issue identified in the July 2026 audit.

**Architecture:** Keep SwiftData as the local source of truth, but put all review transitions behind one deterministic FSRS domain service and all navigation behind one typed app router. Replace the client-side article mock/quota path with an injected production API, replace the monolithic CloudKit snapshot with incremental per-entity records driven by `CKSyncEngine`, and make the app/widget share only the app-group store and preferences. Build and accessibility gates run from a clean checkout and inspect the final `.app`/archive, not just unit-test targets.

**Tech Stack:** Swift 5.9+, iOS 17.0 minimum, SwiftUI, SwiftData, StoreKit 2, AuthenticationServices, App Attest, CloudKit/CKSyncEngine, WidgetKit, AppIntents, UserNotifications, XCTest, Swift Testing where already used, shell/Python validation scripts, Xcode 26 toolchain.

---

## Execution contract

- Execute in a dedicated worktree and branch, for example:

  ```bash
  claude --model claude-opus-5 --effort high --worktree lexical-release-remediation
  ```

- In that session, invoke `superpowers:executing-plans` and provide this file.
- Use TDD for behavior changes: failing test, minimal implementation, passing focused test, then relevant suite.
- Keep one concern per commit. Do not combine project-file, FSRS, CloudKit, and UI work in one commit.
- Preserve existing user data. Destructive persistence migration is forbidden in Release.
- Do not add API keys, signing certificates, generated checkpoints, logs, backup seed files, or build products to Git.
- Do not call a feature complete until its unit tests, true UI flow, and archive inspection pass.
- Treat simulator coverage as necessary but insufficient for StoreKit, notifications, widget delivery, iCloud sync, signing, and migration recovery. Those require the physical-device matrix in Task 26.
- A macOS `swift build`/`swift test` result never satisfies an iOS-hosted gate. Every `xcodebuild` gate records the local or GitHub Actions job URL in the release-candidate evidence.
- Task 9 has a real external dependency: before implementation, set `ARTICLE_BACKEND_REPO` to the app-owned service checkout and record its owner/deployment target. If that repository is unavailable, complete the client contract tests but the only permitted release outcome is **BLOCKED — no TestFlight submission**.

## Fixed product decisions

These remove ambiguities that would otherwise cause incompatible fixes:

1. **FSRS:** grades use Again=1, Hard=2, Good=3, Easy=4. Hard is a recalled card for FSRS math, while only Good/Easy satisfy the app’s session-graduation rule.
2. **Brain Boost:** FSRS remains the only persisted/synced due-date authority. An active session keeps a device-local, non-synced `sessionNotBefore` at least 60 seconds in the future for a card that still needs reinforcement. It never reappears immediately when it is the only card.
3. **Article generation:** mock output is allowed only in tests and previews. Production uses an app-owned HTTPS backend; unavailable service produces an explicit retryable state.
4. **Article quota:** the backend atomically reserves a generation slot. The local ledger is a display cache, not an authority.
5. **Cloud sync:** one CloudKit record per logical entity in a custom private zone, with incremental change tracking. The old snapshot record is imported once and then retired.
6. **Explore:** only real root members are actionable. A morphological root has an explanatory sheet and can’t be added as a vocabulary card. No hardcoded word becomes actionable when production data is missing.
7. **Reader:** every lexical word is selectable, focus words receive visual emphasis, and known/learning/new states have color plus a non-color cue.
8. **Acquired word:** a lemma is acquired at its first explicit Good/Easy review. Stats, the library, and widget counts use this definition.
9. **Appearance:** System, Light, and Dark are supported. System is the default.
10. **Account identity:** never synthesize an iCloud email. Show a local profile label and actual iCloud sync status only.
11. **Article-service identity:** learning remains available without an account, but server-generated articles require Sign in with Apple. The backend exchanges the one-time Apple credential for a rotating backend session bound to the App Attest key, keys cross-device quota to the verified Apple subject, and independently verifies StoreKit transaction JWS data.
12. **IPA and corpus licensing:** every shipped field has documented provenance and license clearance. Canonical production seed entries require valid, licensed IPA; entries that cannot meet that gate are removed from the canonical seed rather than filled from an unknown source. User-discovered lexemes may keep IPA optional and show an honest unavailable state.

## Release gates

All must be green before TestFlight:

- Fresh `git archive HEAD` checkout builds Debug and Release without ignored/local-only files.
- `swift test` reports no unhandled-file warning and all tests pass.
- The shared `Lexical` Xcode scheme contains unit and UI testables and runs successfully.
- The Release `.app` contains `PrivacyInfo.xcprivacy`, an app icon, and `PlugIns/LexicalWidget.appex`.
- The Release `.app` contains no `.p12`, `.jsonl`, `.log`, backup seed, temporary icon, or StoreKit test configuration.
- The signed Release archive proves production push, app-group, iCloud, App Attest, and Sign in with Apple entitlements for the app and the app-group entitlement for the widget.
- Local review transitions and CloudKit replay produce identical state for every grade sequence.
- Production builds cannot construct `MockLLMProvider`; mocks live in Debug/test-only sources and the Release symbol/resource scan contains no mock provider.
- `ARTICLE_API_BASE_URL` points to a deployed HTTPS service that accepts an App-Attest-protected request from the signed Release build.
- VoiceOver can select a word in Reader without coordinate tapping.
- Light, Dark, accessibility text sizes, Reduce Motion, iPhone, iPad portrait/landscape, and split-screen UI tests pass.
- StoreKit sandbox, notification actions, widget interaction, CloudKit two-device sync, and persistence migration pass on physical devices.

These release gates are non-waivable. Any FAIL, PARTIAL, BLOCKED, or missing evidence means **no TestFlight submission**. A waiver may document a non-gate audit observation only; it can never turn an unmet release gate green.

---

## Phase 0 — Secure and reproducible repository

### Task 1: Remove leaked credentials and accidental bundle resources

**Files:**
- Delete: `Lexical/Features/Dashboard/certificate.p12`
- Delete: `Lexical/Features/Dashboard/certificate2.p12`
- Delete derived files under: `Lexical/Resources/Seeds/`
- Delete temporary files under: `Lexical/Resources/Icons/tmp/`
- Modify: `Lexical.xcodeproj/project.pbxproj`
- Modify: `Package.swift`
- Modify: `.gitignore`
- Create: `scripts/verify_release_bundle.sh`
- Create: `tests/test_verify_release_bundle.py`

**Step 1: Revoke and rotate outside the repository**

- Identify both PKCS#12 certificates in the Apple Developer portal.
- Revoke any still-valid certificate and create a replacement through managed signing.
- Record the certificate serials and revocation date in the private incident tracker, not in Git.
- Audit Git remotes and CI artifacts for copies. Treat both certificates as compromised even if password protected.
- Record an explicit private decision on Git-history rewriting (`git filter-repo` versus revoke-and-retain-history). Revocation is mandatory either way; `git rm` alone does not remove blobs from existing clones or caches.

**Step 2: Write a failing bundle-hygiene check**

Create `scripts/verify_release_bundle.sh` to accept an `.app` or `.xcarchive` path, exit 2 when the input does not exist, and fail when `find` locates:

```text
*.p12
*.jsonl
*.log
*backup*.json
*/tmp/*
*.storekit
```

Also fail unless exactly one canonical `seed_data.json` and one `roots.json` exist in the app resources.

First test the script with a temporary fixture created by `tests/test_verify_release_bundle.py` containing a fake `.p12`, checkpoint, and duplicate seed:

```bash
python3 -m unittest tests.test_verify_release_bundle
```

Expected before implementing the matcher: FAIL. After implementing it: PASS because every forbidden fixture is detected and a nonexistent input returns exit 2.

**Step 3: Remove unsafe files and project references**

- `git rm` both `.p12` files.
- Remove every checkpoint, rerun log, backup seed, updated seed duplicate, and temporary SVG/PNG from the Lexical app resource phase.
- Keep only production resources explicitly listed in `Package.swift`.
- Add explicit ignore rules for certificate exports, seed checkpoints, rerun logs, seed backups, and generated icon scratch directories.

Do not claim bundle verification in this task. The authoritative iOS toolchain/CI lane is established in Task 2; Task 2 then builds the corrected Release product and runs this task’s bundle-hygiene script against it.

**Step 4: Verify package inputs**

Run:

```bash
swift package describe
swift test --scratch-path /tmp/LexicalTask1
```

Expected: no “unhandled files” warning; tests pass.

**Step 5: Commit**

```bash
git add .gitignore Lexical.xcodeproj/project.pbxproj Package.swift scripts/verify_release_bundle.sh tests/test_verify_release_bundle.py
git add -u
git commit -m "security: remove credentials and accidental resources"
```

### Task 2: Make clean-checkout builds and tests authoritative

**Files:**
- Modify: `Lexical.xcodeproj/project.pbxproj`
- Modify: `Lexical.xcodeproj/xcshareddata/xcschemes/Lexical.xcscheme`
- Modify: `Package.swift`
- Modify: `README.md`
- Modify: `scripts/e2e/run.sh`
- Modify: `scripts/ui_automation/run_true_ui.sh`
- Replace: `scripts/bundle.sh`
- Replace: `run_sim.sh`
- Create: `scripts/verify_clean_checkout.sh`
- Create: `.swiftlint.yml`
- Create: `.swiftformat`
- Create: `.swiftlint-baseline.json`
- Create: `.github/workflows/verify.yml`
- Create: `docs/reviews/2026-07-release-candidate-verification.md`

**Step 1: Add a clean-checkout regression script**

The script must:

1. Export `HEAD` with `git archive`.
2. Build from the export into a temporary DerivedData directory.
3. Run `swift test`.
4. Build Debug and Release simulator apps.
5. Run `scripts/verify_release_bundle.sh` on Release.

Until Task 4 embeds the widget, invoke bundle verification with `EXPECT_WIDGET=0`; Task 4 changes the default to `EXPECT_WIDGET=1`.

Run:

```bash
bash scripts/verify_clean_checkout.sh
```

Expected before the fix: FAIL because the shared scheme has no testables. After Task 4, the same gate also requires `PlugIns/LexicalWidget.appex`.

**Step 2: Add real Xcode test targets**

Preflight:

```bash
xcodebuild -version
xcodebuild -project Lexical.xcodeproj -list
xcrun simctl list devices available
```

Select an available iOS 17+ simulator dynamically and export its UDID as `SIM_ID`. If the installed SDK and runtimes are incompatible, run generic-platform build/analyze locally and execute simulator tests in GitHub Actions; never substitute a macOS `swift test` result for an unmet iOS gate.

Perform project-file changes serially:

- **Step 2a:** Add only `LexicalCoreTests` as an unhosted unit-test target. Add it to the shared scheme. Run `build-for-testing`, then `test-without-building`. Commit.
- **Step 2b:** Add `LexicalTests` as an app-hosted unit-test target with `TEST_HOST`/`BUNDLE_LOADER` pointing to `Lexical.app`. Add it to the scheme. Build and test. Commit.
- **Step 2c:** Add `LexicalUITests` with `TEST_TARGET_NAME = Lexical`. Populate `<Testables>` with all three targets. Build and test. Commit.
- After each project edit run `xcodebuild -project Lexical.xcodeproj -list` and inspect the affected target/scheme. Keep SwiftPM tests usable for the fast logic loop.

Run after 2c:

```bash
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -destination "platform=iOS Simulator,id=${SIM_ID}" \
  -derivedDataPath /tmp/LexicalTask2 build-for-testing
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -destination "platform=iOS Simulator,id=${SIM_ID}" \
  -derivedDataPath /tmp/LexicalTask2 test-without-building
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -configuration Release -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/LexicalTask2Release build
bash scripts/verify_release_bundle.sh \
  /tmp/LexicalTask2Release/Build/Products/Release-iphonesimulator/Lexical.app
```

Expected: unit/UI targets are discovered; no exit 66 from an empty test action; Task 1’s cleaned Release bundle passes the hygiene check.

**Step 3: Correct scripts and documentation**

- Remove the nonexistent `Lexical-Package` scheme from README and scripts.
- Install the built `Lexical.app` directly; do not reconstruct a package by copying a bare executable or an obsolete `Lexical_LexicalCore.bundle`.
- Resolve simulator IDs dynamically with `simctl`, allowing `SIM_ID` override.
- Derive build-product paths from `xcodebuild -showBuildSettings`; remove hardcoded DerivedData paths.
- Make the widget build part of the `Lexical` scheme after Task 4, not a manual bundle operation.
- Configure the StoreKit test file on the Debug scheme only.

**Step 4: Add static checks**

CI runs:

```bash
swiftformat --lint .
swiftlint --strict --baseline .swiftlint-baseline.json
find scripts -name '*.sh' -print0 | xargs -0 shellcheck --severity=warning
python3 -m unittest discover -s tests -p 'test_*.py'
PYTHONPATH=scripts/db python3 -m unittest discover -s scripts/db -p 'test_*.py'
```

Generate the SwiftLint baseline once from the audited tree so existing debt is visible but only new violations fail. Pin tool versions in GitHub Actions rather than committing downloaded binaries.

Name the authoritative workflow job `ios-release-gates`. It runs the same clean-checkout, simulator test, analyze, and unsigned archive commands on a pinned Xcode runner. Every later `xcodebuild` step records either its local command transcript or the `ios-release-gates`/specialized job URL in `docs/reviews/2026-07-release-candidate-verification.md`; an unavailable local runtime is not a reason to skip or replace the gate.

**Step 5: Commit**

```bash
git add Lexical.xcodeproj Package.swift README.md scripts run_sim.sh .swiftlint.yml .swiftlint-baseline.json .swiftformat .github docs/reviews/2026-07-release-candidate-verification.md
git commit -m "build: make clean checkout verification authoritative"
```

### Task 3: Add capabilities, privacy declarations, URL registration, and app icon

**Files:**
- Create: `Lexical/Lexical.entitlements`
- Create: `Lexical/Lexical.Release.entitlements`
- Create: `LexicalWidget/LexicalWidget.entitlements`
- Modify: `Lexical/PrivacyInfo.xcprivacy`
- Create: `LexicalWidget/PrivacyInfo.xcprivacy`
- Modify: `Lexical/Info.plist`
- Modify: `LexicalWidget/Info.plist`
- Modify: `Lexical.xcodeproj/project.pbxproj`
- Create: `Lexical/Assets.xcassets/Contents.json`
- Create: `Lexical/Assets.xcassets/AppIcon.appiconset/Contents.json`
- Add approved icon images under: `Lexical/Assets.xcassets/AppIcon.appiconset/`
- Create: `docs/reviews/app-privacy-data-map.md`
- Test: `LexicalTests/BundleConfigurationTests.swift`

**Step 1: Write failing configuration tests**

Runtime assertions in `LexicalTests/BundleConfigurationTests.swift`:

- `FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.lexical.Lexical")` is non-nil.
- `Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy")` is non-nil.
- `CFBundleURLTypes` contains the `lexical` scheme.
- `CFBundleIcons.CFBundlePrimaryIcon` is present.

Artifact assertions in `scripts/verify_release_bundle.sh`:

- App entitlements contain the iCloud container, CloudKit, app group, Sign in with Apple, App Attest, and production push environment.
- Widget entitlements contain the same app group.
- Widget `Info.plist` declares `com.apple.widgetkit-extension`.
- `MinimumOSVersion` is at least 17.0.
- The shipped privacy manifest has `NSPrivacyTracking = false`, a non-empty `NSPrivacyCollectedDataTypes`, and the audited required-reason API declarations.

**Step 2: Configure entitlements**

App entitlements:

```xml
<key>com.apple.security.application-groups</key>
<array><string>group.com.lexical.Lexical</string></array>
<key>com.apple.developer.icloud-services</key>
<array><string>CloudKit</string></array>
<key>com.apple.developer.icloud-container-identifiers</key>
<array><string>iCloud.com.lexical.app</string></array>
<key>com.apple.developer.icloud-container-environment</key>
<string>Development</string>
<key>com.apple.developer.applesignin</key>
<array><string>Default</string></array>
<key>com.apple.developer.devicecheck.appattest-environment</key>
<string>development</string>
<key>aps-environment</key>
<string>development</string>
```

`Lexical.Release.entitlements` contains the same capabilities with the iCloud container environment set to `Production` and App Attest/push environments set to `production`. Widget entitlements contain the same app group. Set configuration-specific `CODE_SIGN_ENTITLEMENTS` for Debug and Release. Task 25’s signed archive/export independently verifies the effective values; source entitlements are not proof.

Add to `Lexical/Info.plist`:

```xml
<key>UIBackgroundModes</key>
<array><string>remote-notification</string></array>
```

**Step 3: Correct privacy manifests**

- Remove the false MotionData declaration.
- Add `NSPrivacyAccessedAPICategoryUserDefaults` with reason `CA92.1` for app-only defaults and `1C8F.1` for app-group defaults.
- Set `NSPrivacyTracking` to false. Add `NSPrivacyCollectedDataTypes` for the off-device data map, including the verified account/user identifier, purchases/entitlement state, interests/learning targets, and generated-content request text. Set linked-to-user and tracking flags from actual backend behavior; do not copy placeholder values.
- Record every collected field, purpose, retention period, linkage flag, tracking flag, processor, deletion path, manifest type, App Store privacy-answer mapping, and published-policy section in `docs/reviews/app-privacy-data-map.md`.
- Include each manifest in the correct target/resource phase and process the app manifest as a SwiftPM resource rather than excluding it in `Package.swift`.
- Inventory required-reason API usage with source and Release-binary symbol scans covering file timestamps, disk space, system boot time, active keyboard, and user defaults. Declare only categories whose use is confirmed.
- Generate the Xcode privacy report as an embedding/aggregation cross-check; do not treat it as API-usage detection.

**Step 4: Register routes and icons**

- Add `CFBundleURLTypes` for the `lexical` scheme.
- Add the final human-approved 1024×1024 icon and all required asset metadata.
- Keep `UIRequiresFullScreen` until Task 23’s split-width tests pass.

**Step 5: Verify**

```bash
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -configuration Release -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/LexicalTask3 build
codesign -d --entitlements :- /tmp/LexicalTask3/Build/Products/Release-iphonesimulator/Lexical.app
plutil -p /tmp/LexicalTask3/Build/Products/Release-iphonesimulator/Lexical.app/Info.plist
plutil -lint /tmp/LexicalTask3/Build/Products/Release-iphonesimulator/Lexical.app/PrivacyInfo.xcprivacy
```

The unsigned simulator build verifies resources, URL scheme, minimum OS, and icon. Entitlements are provisional here; only Task 26’s signed archive can satisfy the production-entitlement gate.

**Step 6: Commit**

```bash
git add Lexical LexicalWidget Lexical.xcodeproj Package.swift LexicalTests docs/reviews/app-privacy-data-map.md
git commit -m "build: configure capabilities privacy routes and app icon"
```

### Task 4: Deliver the widget as a real extension

**Files:**
- Modify: `Lexical.xcodeproj/project.pbxproj`
- Modify: `Lexical.xcodeproj/xcshareddata/xcschemes/Lexical.xcscheme`
- Modify: `LexicalWidget/LexicalWidgetBundle.swift`
- Modify: `LexicalWidget/MicroDoseWidget.swift`
- Modify: `LexicalCore/DesignSystem/WidgetViews.swift`
- Modify: `LexicalCore/Intents/SharedIntents.swift`
- Modify: `LexicalCore/Services/Persistence.swift`
- Create: `LexicalCore/Services/WidgetSnapshotStore.swift`
- Create: `LexicalCore/Intents/PendingReviewCommandStore.swift`
- Test: `LexicalCoreTests/WidgetSnapshotServiceTests.swift`
- Test: `LexicalUITests/WidgetDataFlowUITests.swift`

**Step 1: Write failing widget snapshot tests**

Extract a `WidgetSnapshotService` and test:

- No due card returns `dueCard == nil`; no grading action is rendered.
- A due card returns its lemma and definition.
- Daily goal comes from app-group defaults, not hardcoded `10`.
- Only the active user contributes learned/due counts.

**Step 2: Add the extension target**

- Add a `com.apple.product-type.app-extension` target named `LexicalWidget`.
- Link `LexicalCore`, WidgetKit, SwiftUI, and AppIntents. The widget target does not open the live SwiftData store.
- Add a Copy Files “Embed App Extensions” phase to the app.
- Add the widget to the shared scheme.
- Delete the manual extension assembly from `scripts/bundle.sh`.

**Step 3: Make the widget state safe**

- Change `MicroDoseEntry` to contain `dueCard: WidgetDueCard?`.
- Define `WidgetConstants.microDoseKind` once in LexicalCore and use it in the widget declaration, reload calls, and tests.
- `WidgetSnapshotStore` atomically writes a small Codable snapshot in the app-group container. The app refreshes it after review commits, CloudKit merges, preference changes, launch, and foregrounding; the widget only reads that immutable snapshot.
- Render “All caught up” with an “Open Practice” link when nil.
- Render grading only when a real due lemma exists.
- Read `dailyGoal` from `UserDefaults(suiteName: Persistence.appGroupIdentifier)`.
- `GradeCardIntent` sets `openAppWhenRun = true`, writes one idempotent `PendingReviewCommand` to an atomically replaced app-group file, and lets the app consume/write it through `ReviewWriteCoordinator`. No widget/extension process creates a `ModelContainer` or writes SwiftData.
- After the app saves a grade and refreshes the snapshot, explicitly request `WidgetCenter.shared.reloadTimelines(ofKind: WidgetConstants.microDoseKind)`.
- Assert `WidgetConstants.microDoseKind == MicroDoseWidget.kind` so a string mismatch cannot silently block reloads.
- Add tests that the widget target contains no `ModelContainer` construction/import of SwiftData, the same pending command is consumed once, and `WidgetSnapshotStore` never writes review state.

**Step 4: Verify bundle delivery**

```bash
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -configuration Release -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/LexicalTask4 build
test -d /tmp/LexicalTask4/Build/Products/Release-iphonesimulator/Lexical.app/PlugIns/LexicalWidget.appex
```

Expected: embedded and signed widget extension exists.

**Step 5: Run focused tests**

```bash
swift test --filter WidgetSnapshotServiceTests --scratch-path /tmp/LexicalTask4Tests
```

**Step 6: Commit**

```bash
git add Lexical.xcodeproj LexicalWidget LexicalCore LexicalCoreTests LexicalUITests scripts/bundle.sh
git commit -m "feat: ship the WidgetKit extension"
```

---

## Phase 1 — Learning and persistence correctness

### Task 5: Replace the FSRS implementation with one internally consistent v4.5 transition

**Files:**
- Modify: `LexicalCore/Services/FSRSV4Engine.swift`
- Create: `LexicalCore/Models/FSRSMemoryState.swift`
- Create: `LexicalCoreTests/Fixtures/fsrs45_golden_vectors.json`
- Create: `LexicalCoreTests/FSRSV4EngineGoldenTests.swift`
- Modify: `LexicalCoreTests/ReviewWriteCoordinatorTests.swift`

**Step 1: Add golden-vector tests**

Cover:

- First review uses `w[grade - 1]` initial stability.
- Hard uses `w[15]` hard penalty and is a recall.
- Easy uses `w[16]` easy bonus.
- Again uses the lapse formula.
- Sanity: `retrievability(stability: 10, elapsed: 10) == 0.9 ± 1e-9`.
- Discriminating FSRS-4.5 vectors: `retrievability(stability: 10, elapsed: 1) == 0.9884739856 ± 1e-9`, `retrievability(stability: 10, elapsed: 30) == 0.7661308777 ± 1e-9`, and `nextInterval(stability: 10, retention: 0.8) == 23.9802631579 ± 1e-9`.
- Invalid/NaN custom weights fall back per index.
- Every output is finite and clamped.

Generate the checked-in fixture once from the Open Spaced Repetition FSRS-4.5 reference implementation and record the upstream commit hash in the fixture. Do not calculate expected values with production methods.

**Step 2: Introduce explicit rating semantics**

```swift
public enum FSRSRating: Int, CaseIterable, Sendable {
    case again = 1, hard, good, easy
    public var isRecall: Bool { self != .again }
    public var graduatesSession: Bool { rawValue >= 3 }
}
```

Pass `reviewCount`/`isFirstReview` in `FSRSMemoryState`; remove the ambiguous `recalled` Boolean from public calls.

**Step 3: Implement one formula set**

For established cards:

```swift
let hardPenalty = rating == .hard ? w[15] : 1
let easyBonus = rating == .easy ? w[16] : 1
let growth = exp(w[8])
    * (11 - difficulty)
    * pow(stability, -w[9])
    * (exp(w[10] * (1 - retrievability)) - 1)
let recalledStability = stability * (1 + growth * hardPenalty * easyBonus)
```

Adopt the official 17-parameter FSRS-4.5 defaults and store `algorithmVersion = "4.5"` with personalized parameter snapshots:

```swift
[
    0.4872, 1.4003, 3.7145, 13.8206,
    5.1618, 1.2298, 0.8975, 0.031,
    1.6474, 0.1367, 1.0461, 2.1072,
    0.0793, 0.3246, 1.587, 0.2272, 2.8755
]
```

Use the FSRS-4.5 forgetting curve and its exact inverse together:

```swift
private static let decay = -0.5
private static let factor = 19.0 / 81.0

retrievability = pow(1 + Self.factor * elapsedDays / stability, Self.decay)
intervalDays = (stability / Self.factor)
    * (pow(requestedRetention, 1 / Self.decay) - 1)
```

Require exactly 17 weights, clamp difficulty to `1...10` and stability to `0.01...36_500`, and keep initial stability `w[0...3]`, initial difficulty, mean reversion, and lapse stability in named private methods with direct golden tests.

**Step 4: Run tests**

```bash
swift test --filter FSRSV4EngineGoldenTests --scratch-path /tmp/LexicalTask5
swift test --filter ReviewWriteCoordinatorTests --scratch-path /tmp/LexicalTask5
```

Expected: all golden and integration tests pass.

**Step 5: Commit**

```bash
git add LexicalCore/Services/FSRSV4Engine.swift LexicalCore/Models/FSRSMemoryState.swift LexicalCoreTests
git commit -m "fix: implement consistent FSRS v4.5 transitions"
```

### Task 6: Unify local writes and sync replay, then make review writes idempotent

**Files:**
- Modify: `LexicalCore/Services/ReviewWriteCoordinator.swift`
- Modify: `LexicalCore/Services/SyncConflictResolver.swift`
- Modify: `LexicalCore/Services/RankPromotionEngine.swift`
- Modify: `LexicalCore/Models/ReviewEvent.swift`
- Test: `LexicalCoreTests/ReviewWriteCoordinatorTests.swift`
- Test: `LexicalCoreTests/SyncConflictResolverTests.swift`
- Create: `LexicalCoreTests/ReviewReplayParityTests.swift`

**Step 1: Write failing parity tests**

For sequences containing all four grades, assert:

```swift
XCTAssertEqual(replayed.stability, locallyWritten.stability, accuracy: 1e-9)
XCTAssertEqual(replayed.difficulty, locallyWritten.difficulty, accuracy: 1e-9)
XCTAssertLessThan(
    abs(replayed.nextReviewDate.timeIntervalSince(locallyWritten.nextReviewDate)),
    1e-6
)
```

Include grade 2 specifically; this reproduces the current `grade >= 3` versus `grade > 1` disagreement. Both paths derive time only from the stored event `reviewDate`, never independent `Date()` calls.

**Step 2: Use the same transition API**

- Both coordinator and replay construct `FSRSMemoryState` and `FSRSRating`.
- Remove every caller-provided recalled Boolean.
- Store requested retention or the resulting scheduled interval on the event so replay does not silently assume a different tier policy.

**Step 3: Reuse the existing stable event ID for idempotency**

- `ReviewEvent.eventId` is already a unique persisted string and `SyncConflictResolver` already unions by it; do not add a redundant schema field.
- Add caller-supplied `eventID: String = UUID().uuidString` to every explicit/session review submission.
- UI and intents create one event ID per user action and reuse it on retry.
- Before calculating or mutating a transition, `ReviewWriteCoordinator` fetches by `eventId` and returns the existing result when found.
- CloudKit uses the same `eventId` as the review record name.
- Make `ReviewWriteCoordinator` an app-process `@ModelActor`; its dedicated context serializes the fetch/mutate/save critical section.
- Enforce one write authority: app UI, app-run intents, and CloudKit apply changes through app actors. Widget/extension processes never open or write the SwiftData store; Task 4’s pending-command file transfers widget actions to the app.
- When a pending command is consumed, create/reuse one event ID, query it through the actor context before mutation, and delete the command only after the save succeeds. A failed save returns the command to pending for an idempotent retry.

**Step 4: Save once**

- Split rank promotion into `evaluateAndMutate(..., save: false)`.
- Calculate FSRS, insert event, mutate state, and mutate profile before one `modelContext.save()`.
- On any error call `modelContext.rollback()` and surface the error.
- Add an injected failing promotion collaborator test proving no event/state change remains.
- Add a retry-after-success test proving one event and one FSRS transition, including two concurrent tasks calling the same actor with the same event ID.
- Add a project/source gate proving no extension target constructs a `ModelContainer` or calls review mutation APIs.

**Step 5: Run tests**

```bash
swift test --filter ReviewReplayParityTests --scratch-path /tmp/LexicalTask6
swift test --filter ReviewWriteCoordinatorTests --scratch-path /tmp/LexicalTask6
swift test --filter SyncConflictResolverTests --scratch-path /tmp/LexicalTask6
```

**Step 6: Commit**

```bash
git add LexicalCore LexicalCoreTests
git commit -m "fix: make review writes atomic and replay deterministic"
```

### Task 7: Move seeding off the main actor and make persistence failure non-destructive

**Files:**
- Modify: `LexicalCore/Services/VocabularySeeder.swift`
- Create: `LexicalCore/Services/VocabularySeedActor.swift`
- Modify: `LexicalCore/Services/Persistence.swift`
- Create: `LexicalCore/Services/SQLiteBackupService.swift`
- Modify: `Lexical/LexicalApp.swift`
- Create: `Lexical/Features/Recovery/StorageRecoveryView.swift`
- Test: `LexicalCoreTests/VocabularySeederTests.swift`
- Modify: `LexicalCoreTests/PersistenceRecoveryStrategyTests.swift`
- Test: `LexicalUITests/BootstrapAndRecoveryUITests.swift`

**Step 1: Add timing/concurrency tests**

- Parsing/hash preparation runs outside `MainActor`.
- Seed upsert is serialized through a `@ModelActor`.
- A 5,000-entry seed does not block a main-actor heartbeat for more than 100 ms.
- Existing user state is untouched by corpus upsert.

**Step 2: Implement `VocabularySeedActor`**

- Decode and normalize the JSON in a detached/utility task into Sendable DTOs.
- Use a `@ModelActor` to batch-fetch, upsert, and save in chunks.
- Publish explicit `.preparing`, `.importing(progress)`, `.ready`, `.failed(message)` bootstrap state.
- Keep the UI responsive and show bootstrap progress instead of an empty app.

**Step 3: Replace silent in-memory recovery**

- Tests may still use an in-memory store.
- Release must never continue into a writable-looking ephemeral store.
- On migration failure, do not retain a live `ModelContainer` for the failed store. Use SQLite’s online backup API (`sqlite3_backup_init`, `sqlite3_backup_step`, `sqlite3_backup_finish`) to create `Backups/<ISO8601>/Lexical.sqlite`; never copy the `.sqlite`/`-wal`/`-shm` files independently.
- Verify the destination with `PRAGMA integrity_check` and record source/destination page counts. Only a verified backup enables Reset Local Data.
- Inventory the schema for `.externalStorage` or binary sidecars and add a regression assertion that none exists today. If sidecars are introduced later, back up and verify the persistent-store support directory with the SQLite backup before reset can be enabled.
- Present `StorageRecoveryView` with Retry, Export Diagnostic, and Reset Local Data with confirmation.
- Reset is user initiated, occurs only after a verified backup, and uses a dedicated SQLite/store-destruction service rather than ad-hoc `removeItem` calls.
- Replace production `fatalError` paths with a launch error state.
- Add `PersistenceRecoveryStrategyTests.testResetIsBlockedWhenBackupVerificationFails`.

**Step 4: Run tests**

```bash
swift test --filter VocabularySeederTests --scratch-path /tmp/LexicalTask7
swift test --filter PersistenceRecoveryStrategyTests --scratch-path /tmp/LexicalTask7
```

**Step 5: Commit**

```bash
git add LexicalCore Lexical LexicalCoreTests LexicalUITests
git commit -m "fix: make bootstrap responsive and storage recovery explicit"
```

### Task 8: Replace the single CloudKit snapshot with incremental records

**Files:**
- Replace: `LexicalCore/Services/CloudKitSyncManager.swift`
- Create: `LexicalCore/Services/CloudKit/CloudSyncEngine.swift`
- Create: `LexicalCore/Services/CloudKit/CloudRecordCodec.swift`
- Create: `LexicalCore/Services/CloudKit/CloudSyncStateStore.swift`
- Create: `LexicalCore/Services/CloudKit/CloudDatabaseClient.swift`
- Modify: `LexicalCore/Models/ReviewEvent.swift`
- Modify: `LexicalCore/Models/UserWordState.swift`
- Modify: `LexicalCore/Models/UserProfile.swift`
- Modify: `LexicalCore/Models/UsageLedger.swift`
- Test: `LexicalCoreTests/CloudSyncEngineTests.swift`
- Modify: `LexicalCoreTests/CloudKitSyncManagerEntitlementTests.swift`

**Step 1: Write failing fake-database tests**

Test:

- Only changed entities are sent.
- Deletes become record deletions/tombstones.
- A second sync with no local/remote changes sends zero records.
- Two devices editing different lemmas merge both.
- Two devices grading the same lemma merge review events by `eventId` and replay once.
- Sync state survives relaunch.
- The old `LexicalSyncSnapshotV1` imports once.
- A dataset larger than one CKRecord field succeeds.

**Step 2: Define records**

Use a custom zone, for example `LexicalPrivateV2`, and record types:

```text
LexicalReviewEventV2    recordName = eventId
LexicalWordStateV2     recordName = "ws_" + SHA256(canonical(userId|lemma)).hex
LexicalUserProfileV2   recordName = "profile_" + SHA256(canonical(userId)).hex
LexicalUsageLedgerV2   recordName = "ledger_" + SHA256(canonical(userId)).hex
```

Canonicalization uses precomposed Unicode, trimmed/lowercased lemma, and UTF-8. Swift `hashValue`/`Hasher` is forbidden for persisted or transmitted IDs. Add a checked-in expected SHA-256 value test so record names cannot change across processes. Each record carries `updatedAt`, schema version, and fields rather than one JSON blob.

**Step 3: Implement `CKSyncEngine`**

- Start one engine for the private database early in app launch.
- Call `UIApplication.shared.registerForRemoteNotifications()` after launch capability setup so CloudKit push-driven fetches are delivered; foreground/manual sync remains a fallback, not the primary production mechanism.
- On first run add `CKRecordZone(zoneName: "LexicalPrivateV2")` as a pending database change. On `.zoneNotFound` or `.userDeletedZone`, recreate it and re-enqueue all local entities.
- Persist `stateSerialization` in the app-group store.
- Use the delegate to supply pending record-zone changes and apply fetched changes.
- Mark local entities dirty from write coordinators.
- Request immediate send/fetch on foreground/manual sync; allow automatic scheduling otherwise.
- Keep merge/replay pure and unit tested behind `CloudDatabaseClient`.

**Step 4: Migrate safely**

- Import the initial v1 snapshot exactly once per iCloud account. Create a `LexicalMigrationMarkerV2` record named with the stable user-ID digest and use optimistic server-record change tags so concurrent devices race safely; the loser observes the marker and skips the initial import.
- Import is a merge, never an overwrite. Existing v1 review events already carry stable `eventId`; upsert by that ID.
- Persist v2 deletion tombstones and skip any v1 entity whose v2 tombstone exists.
- After the marker exists, continue observing changed v1 snapshots from older clients and merge only unseen `eventId`s/eligible entity updates while honoring v2 tombstones. Do not delete or stop consuming v1 until telemetry plus an enforced minimum app version proves no v1 writers remain.
- Log counts, never article/user text.

**Step 5: Deploy and verify the production container**

- Exercise schema creation in CloudKit Development, then deploy the v2 record types/indexes to CloudKit Production through CloudKit Console before the release candidate is cut.
- Export/sign Release with `iCloudContainerEnvironment = Production` and verify `com.apple.developer.icloud-container-environment == Production` in the archived app’s effective entitlements.
- Run Task 26’s two-device matrix from TestFlight against the production container. A Development-signed/device-only result cannot satisfy this gate.
- Record CloudKit container identifier, schema deployment timestamp/operator, TestFlight build number, and evidence links without secrets.

**Step 6: Verify**

Run unit tests, then the two-device CloudKit cases in Task 26, Step 2.

```bash
swift test --filter CloudSyncEngineTests --scratch-path /tmp/LexicalTask8
swift test --filter CloudKitSyncManagerEntitlementTests --scratch-path /tmp/LexicalTask8
```

**Step 7: Commit**

```bash
git add LexicalCore/Services/CloudKit LexicalCore/Services/CloudKitSyncManager.swift LexicalCore/Models LexicalCoreTests
git commit -m "feat: sync incremental records with CKSyncEngine"
```

### Task 9: Make article generation and quota enforcement production-real

**Files:**
- Modify: `LexicalCore/Services/ArticleGenerator.swift`
- Replace: `LexicalCore/Services/RemoteArticleService.swift`
- Create: `LexicalCore/Services/ArticleServiceConfiguration.swift`
- Create: `LexicalCore/Services/ArticleGenerationAccessService.swift`
- Create: `LexicalCore/Services/AccountSession.swift`
- Create: `LexicalCore/Services/BackendSessionStore.swift`
- Create: `LexicalCore/Services/AppAttestClient.swift`
- Create: `Lexical/Features/Account/SignInWithAppleButton.swift`
- Modify: `LexicalCore/Services/FeatureGateService.swift`
- Modify: `Lexical/Features/Home/ArticlesViewModel.swift`
- Modify: `Lexical/Features/Home/HomeFeedView.swift`
- Modify: `Lexical/Info.plist`
- Modify: `Lexical/Lexical.entitlements`
- Modify: `Lexical/Lexical.Release.entitlements`
- Create: `scripts/article_service_contract_test.sh`
- Create: `tests/test_article_service_contract.py`
- Test: `LexicalCoreTests/ArticleProviderFactoryTests.swift`
- Test: `LexicalCoreTests/ArticleGenerationAccessServiceTests.swift`
- Modify: `LexicalCoreTests/ArticleGeneratorQualityGateTests.swift`

**Step 1: Add failing production-factory tests**

- A production configuration without an HTTPS endpoint throws `.misconfigured`; it never returns a mock.
- Debug previews/tests may inject `MockLLMProvider`.
- API keys are not read from process environment or bundled plist.
- A missing/expired Sign in with Apple credential prevents server generation but not local learning.
- An expired backend access token refreshes through the rotating backend session without presenting Apple authorization UI.
- A revoked Apple credential, rejected refresh, or replayed refresh token clears the backend session and returns a sign-in-required state.
- Account deletion revokes the Apple authorization, deletes backend profile/session/quota/content request data, clears local session credentials, and leaves local learning data only after explicit user choice.
- A request without a valid App Attest assertion is rejected.
- The backend derives premium status only from a verified StoreKit transaction JWS.
- 401/403/409/429/5xx map to distinct user-safe errors.
- A failed generation releases a reservation; a successful generation consumes exactly one.
- Two concurrent free requests receive at most one reservation.

**Step 2: Define the backend contract**

Client sends authenticated profile/target metadata to an app-owned endpoint:

```http
POST /v1/article-generations
Idempotency-Key: <UUID>

DELETE /v1/account
```

Identity and entitlement requirements:

- Initial Sign in with Apple supplies an identity token plus one-time authorization code. The backend verifies identity-token signature, issuer, audience, expiry, nonce, and subject, exchanges the authorization code with Apple, and never trusts a client-supplied user ID or email.
- The backend stores Apple refresh credentials encrypted server-side, consumes Apple server-to-server revocation notifications, and issues a short-lived access token plus rotating refresh token bound to the registered App Attest key ID. Ordinary article requests use that backend session; they do not try to reuse an expired Apple identity token.
- The client stores only the backend refresh token and App Attest key ID in Keychain. It checks `getCredentialState(forUserID:)` on launch/foreground, refreshes expired backend access tokens without UI, and requires a new explicit Apple authorization only after revocation/not-found or unrecoverable refresh failure.
- App Attest registers a per-install key and signs the server challenge plus request-body digest. Debug simulator tests inject a fake attestation client; Release has no bypass.
- For premium, the client sends the current verified StoreKit transaction’s JWS representation. The backend validates it with Apple’s App Store Server Library/API before granting premium quota.
- Add App Attest and Sign in with Apple capabilities in Task 3. Store App Attest key IDs in Keychain, not UserDefaults.

The backend atomically checks entitlement/quota by verified Apple subject, reserves a slot, generates/validates content, and returns the article plus quota snapshot. The LLM provider key exists only on the backend. Learning and locally stored articles remain usable while signed out; new server-generated articles do not.

Before editing the external service:

1. Verify `${ARTICLE_BACKEND_REPO}` is a clean checkout of the app-owned backend and read its local instructions.
2. Add an implementation sub-plan using that repository’s actual paths and test framework; do not invent backend filenames in this iOS plan.
3. Cover identity-token JWKS validation, authorization-code exchange, encrypted Apple refresh-token storage, backend access/refresh-token rotation and replay rejection, Apple server-to-server revocation, account deletion/token revocation, App Attest registration/assertion validation, StoreKit JWS verification, transactional quota reservation, idempotent retries, reservation release after failed generation, rate limiting, structured non-sensitive logging, and key rotation.
4. Deploy a staging endpoint, run the contract test from this repository against it, then promote the same immutable service version to production.

`scripts/article_service_contract_test.sh` must exercise the documented status/error schema against a local fake and staging. Production smoke testing uses a dedicated test Apple subject and must not consume a real user’s quota.

**Step 3: Remove production fallback**

- Delete `FallbackLLMProvider` from the production factory.
- Move deterministic mocks to test support or `#if DEBUG` preview sources; the Release target must not compile them.
- Load base URL from build configuration (`ARTICLE_API_BASE_URL`) and require HTTPS outside localhost Debug.
- Allow local networking only through a Debug build setting (`INFOPLIST_KEY_NSAppTransportSecurity_NSAllowsLocalNetworking = YES`); assert the key is absent/false in Release.
- Surface offline, rate-limited, quota, and service failure states with Retry.

**Step 4: Make the server authoritative**

- Replace client `canGenerate` + later increment with one idempotent reservation/generation request.
- Store returned quota locally for display.
- Syncing `UsageLedger` must not grant generation authority.
- Preserve feature-gate methods needed for offline UI, rename them to make cached semantics explicit.
- Update `docs/reviews/app-privacy-data-map.md`, the published privacy policy, and the App Store privacy questionnaire for interests, learning targets, identifiers, purchase state, attestation/session identifiers, and generated-content requests sent to the backend.

**Step 5: Run tests**

```bash
swift test --filter ArticleProviderFactoryTests --scratch-path /tmp/LexicalTask9
swift test --filter ArticleGenerationAccessServiceTests --scratch-path /tmp/LexicalTask9
swift test --filter ArticleGeneratorQualityGateTests --scratch-path /tmp/LexicalTask9
python3 -m unittest tests.test_article_service_contract
bash scripts/article_service_contract_test.sh "${ARTICLE_API_STAGING_URL}"
```

**Step 6: Commit**

```bash
git add LexicalCore Lexical LexicalCoreTests scripts/article_service_contract_test.sh tests/test_article_service_contract.py docs/reviews/app-privacy-data-map.md
git commit -m "fix: use production article service and atomic quota reservations"
```

### Task 10: Repair article lifecycle, Home state, and article routing

**Files:**
- Modify: `LexicalCore/Services/ArticleStore.swift`
- Modify: `Lexical/Features/Home/ArticlesViewModel.swift`
- Modify: `Lexical/Features/Home/HomeFeedView.swift`
- Modify: `Lexical/Features/Home/ArticleCardView.swift`
- Create: `LexicalCore/Navigation/AppRoute.swift`
- Create: `Lexical/Navigation/AppRouter.swift`
- Modify: `Lexical/ContentView.swift`
- Test: `LexicalCoreTests/GeneratedContentLifecycleTests.swift`
- Test: `LexicalTests/HomeFeedStateTests.swift`
- Test: `LexicalTests/AppRouterTests.swift`

**Step 1: Write failing state tests**

Use:

```swift
enum Loadable<Value> {
    case idle, loading, loaded(Value), failed(UserFacingError)
}
```

Assert loading never renders the empty CTA, failure never renders fabricated content, and retry transitions back to loading.

**Step 2: Prevent the free-feed gap**

- Keep the newest unsaved free article until its quota window ends or a replacement is successfully generated.
- Saved articles never expire automatically.
- Cleanup can remove older unsaved articles after the safe retention point.
- When quota is exhausted and content is truly absent, show an explanatory recovery action rather than copy that references a hidden sparkle button.

**Step 3: Replace fake Recent skeletons**

- Premium users see real recent articles grouped by date.
- Loading placeholders display only while loading and use redacted content.
- Empty history gets a real empty state.

**Step 4: Route to exact articles**

- `AppRoute.article(id:)` selects Reading and presents the matching article.
- Notification payloads and deep links carry the article UUID.
- Missing/expired IDs show a recoverable message, not the generic Reading tab.

**Step 5: Run focused tests**

```bash
swift test --filter GeneratedContentLifecycleTests --scratch-path /tmp/LexicalTask10
swift test --filter HomeFeedStateTests --scratch-path /tmp/LexicalTask10
swift test --filter AppRouterTests --scratch-path /tmp/LexicalTask10
```

**Step 6: Commit**

```bash
git add LexicalCore/Services/ArticleStore.swift LexicalCore/Navigation Lexical/Navigation Lexical/Features/Home Lexical/ContentView.swift LexicalCoreTests LexicalTests
git commit -m "fix: make reading state lifecycle and routing truthful"
```

---

## Phase 2 — Notifications, intents, and navigation

### Task 11: Centralize typed routes and make App Intents functional

**Files:**
- Modify: `LexicalCore/Navigation/AppRoute.swift`
- Modify: `Lexical/Navigation/AppRouter.swift`
- Create: `LexicalCore/Navigation/PendingRouteStore.swift`
- Modify: `Lexical/ContentView.swift`
- Modify: `LexicalCore/Intents/SharedIntents.swift`
- Modify: `LexicalCore/Services/BanditScheduler.swift`
- Modify: `LexicalCore/Services/NotificationTriageService.swift`
- Test: `LexicalTests/AppRouterTests.swift`
- Test: `LexicalCoreTests/AppIntentRouteTests.swift`

**Step 1: Add route encoding tests**

Round-trip:

```swift
enum AppRoute: Codable, Equatable {
    case reviewSession
    case promptCard(lemma: String, definition: String?)
    case article(id: UUID)
    case vocabularyLibrary(filter: VocabularyFilter?)
}
```

Each pending route has an event UUID. `PendingRouteStore` writes one atomically replaced JSON file per UUID under the app-group container and claims a route by atomically moving it into a processing directory before decoding. Successful handling deletes it; failed handling moves it back. Consuming removes it exactly once across app/extension processes.

**Step 2: Replace notification-name routing**

- `AppRouter` is the only object that mutates in-app tab/presentation navigation.
- Cold, warm, deep-link, notification, widget, and AppIntent paths all stage/consume `AppRoute`.
- Remove stale defaults when a live route is delivered.
- Add `onChange(of: scenePhase)` consumption so warm resumes work without repeating after relaunch.

**Step 3: Make intents do work**

- `StartReviewIntent` has `openAppWhenRun = true` and stages `.reviewSession` in `PendingRouteStore` before app routing. The store remains app-group-backed because widget grading and other intents may execute outside the app process.
- `VocabularyItemQuery.entities(for:)` reads requested lemmas from the app-produced widget/entity snapshot, never by opening SwiftData in an extension process.
- `suggestedEntities()` returns a bounded due-card list from that snapshot.
- `GradeCardIntent` has `openAppWhenRun = true`, validates the snapshot card identity, stages an idempotent `PendingReviewCommand`, and lets the app validate current due state/write it. It returns a dialog on rejection instead of swallowing it.
- Do not grade placeholder text or “No Reviews.”
- Assert every extension target lacks SwiftData store construction and mutation symbols.

**Step 4: Verify deep links**

```bash
xcrun simctl openurl booted 'lexical://review'
xcrun simctl openurl booted 'lexical://card?lemma=spectator'
xcrun simctl openurl booted 'lexical://article?id=<fixture-uuid>'
```

Expected: exact destination opens once.

**Step 5: Run focused tests**

```bash
swift test --filter AppRouterTests --scratch-path /tmp/LexicalTask11
swift test --filter AppIntentRouteTests --scratch-path /tmp/LexicalTask11
```

**Step 6: Commit**

```bash
git add LexicalCore/Navigation Lexical/Navigation Lexical/ContentView.swift LexicalCore/Intents LexicalCore/Services LexicalTests LexicalCoreTests
git commit -m "feat: route notifications widgets and intents through AppRouter"
```

### Task 12: Add notification actions, cancellation, denial recovery, and sane cadence

**Files:**
- Modify: `LexicalCore/Services/BanditScheduler.swift`
- Modify: `LexicalCore/Services/NotificationTriageService.swift`
- Modify: `Lexical/Features/Settings/SettingsView.swift`
- Modify: `Lexical/LexicalApp.swift`
- Test: `LexicalCoreTests/BanditSchedulerTests.swift`
- Modify: `LexicalCoreTests/NotificationTriageServiceTests.swift`
- Test: `LexicalUITests/NotificationRoutingUITests.swift`

**Step 1: Write failing scheduler tests**

Assert:

- Categories contain expected actions.
- Turning notifications off removes reminder and article-ready requests.
- Article-ready request IDs share a known prefix.
- Denied authorization does not leave the toggle visually enabled.
- Default/action taps create the correct typed route.
- Identical scheduling input is idempotent.
- A user who reviewed today receives no redundant reminder.

**Step 2: Define actions**

Use stable identifiers:

```text
LEXICAL_REVIEW_NOW
LEXICAL_REVEAL_WORD
LEXICAL_ADD_TO_DECK
LEXICAL_IGNORE_WORD
LEXICAL_READ_ARTICLE
```

Handle each action in `handleNotificationResponse`, including custom action identifiers rather than only `UNNotificationDefaultActionIdentifier`.
Keep `UNUserNotificationCenter.current().delegate` assignment synchronous in `application(_:didFinishLaunchingWithOptions:)` so cold-start actions are not dropped; add a launch-path regression test around delegate forwarding.

**Step 3: Cancel all app-owned requests**

- Maintain explicit prefixes for reminders and article-ready requests.
- `notificationsEnabled = false` cancels both pending and delivered app-owned notifications.
- Clear staged routes associated with canceled requests.

**Step 4: Improve cadence and denial UX**

- Base reminders on due workload, user daily goal, last interaction, and chosen quiet hours.
- Cap at one reminder per day by default; weekly nudge after extended inactivity.
- When denied, show “Notifications are off in Settings” and an Open Settings button.
- Give the toggle an explicit accessibility label/value.

**Step 5: Run focused tests**

```bash
swift test --filter BanditSchedulerTests --scratch-path /tmp/LexicalTask12
swift test --filter NotificationTriageServiceTests --scratch-path /tmp/LexicalTask12
```

**Step 6: Commit**

```bash
git add LexicalCore/Services/BanditScheduler.swift LexicalCore/Services/NotificationTriageService.swift Lexical/Features/Settings/SettingsView.swift Lexical/LexicalApp.swift LexicalCoreTests LexicalUITests
git commit -m "fix: make notification actions scheduling and opt-out reliable"
```

---

## Phase 3 — Feature behavior

### Task 13: Prevent onboarding bypass and make replay safe

**Files:**
- Modify: `Lexical/Features/Onboarding/OnboardingFlowView.swift`
- Modify: `Lexical/Features/Onboarding/OnboardingFlowModel.swift`
- Modify: `Lexical/Features/Onboarding/OnboardingStepViews.swift`
- Modify: `Lexical/Features/Settings/SettingsView.swift`
- Modify: `LexicalTests/OnboardingProgressGateTests.swift`
- Modify: `LexicalTests/OnboardingFlowModelTests.swift`
- Test: `LexicalUITests/OnboardingUITests.swift`

**Step 1: Add failing swipe tests**

- Swipe left on Welcome: still Welcome.
- Swipe left on FSRS before tapping Good: still FSRS.
- Incomplete calibration cannot advance.
- Optional steps can skip only through the visible Skip action.
- Replay Onboarding requires confirmation and can be canceled before state reset.

**Step 2: Disable direct paging**

Replace the interactive page-style `TabView` with a non-interactive step container, or intercept all selection changes:

```swift
.onChange(of: selectedStep) { oldValue, newValue in
    guard progressGate.canNavigate(from: oldValue, to: newValue, state: state) else {
        selectedStep = oldValue
        return
    }
    persistedStep = newValue
}
```

Primary/back/skip controls are the only navigation entry points.

**Step 3: Correct onboarding accessibility**

- Add a visible/accessible Name label; do not rely on placeholder text.
- Expose selected state for interests and article style.
- Make the “Tap any word” primer copy match Reader’s implemented behavior from Task 15.
- Respect Reduce Motion for curve and sheet animation.

**Step 4: Update true UI automation**

Add the swipe-bypass regression to `scripts/ui_automation/run_true_ui.sh`.

**Step 5: Run focused tests**

```bash
swift test --filter OnboardingProgressGateTests --scratch-path /tmp/LexicalTask13
swift test --filter OnboardingFlowModelTests --scratch-path /tmp/LexicalTask13
```

**Step 6: Commit**

```bash
git add Lexical/Features/Onboarding Lexical/Features/Settings/SettingsView.swift LexicalTests LexicalUITests scripts/ui_automation/run_true_ui.sh
git commit -m "fix: enforce onboarding gates and safe replay"
```

### Task 14: Repair Explore rendering, data integrity, gestures, and accessibility layout

**Files:**
- Modify: `Lexical/Features/Explore/ExploreView.swift`
- Modify: `Lexical/Features/Explore/DailyRootResolver.swift`
- Modify: `Lexical/Features/Explore/ExploreVisualSpec.swift`
- Modify: `LexicalTests/ExploreVisualSpecTests.swift`
- Modify: `LexicalTests/ExploreFigmaSpecTests.swift`
- Create: `LexicalTests/DailyRootResolverTests.swift`
- Test: `LexicalUITests/ExploreUITests.swift`

**Step 1: Add rendering/data tests**

- Leaf surface has a fill/gradient but no default-primary overlay.
- Root and leaves meet 4.5:1 text contrast or 3:1 for qualifying large text.
- Only real root-member lexemes become leaf nodes.
- Missing data yields a non-actionable loading/empty state.
- Root detail has no Add to Deck action.
- Day selection changes at local midnight for injected calendars/time zones.
- Accessibility sizes show full labels in a scrolling list.

**Step 2: Remove the opaque-circle defect**

Delete the unfilled overlay:

```swift
Circle()
    .shadow(...)
    .clipShape(Circle())
```

Apply embossing to an explicit clear/stroked gradient or to the existing surface; never allow a shape’s default `foregroundStyle` to cover content.

**Step 3: Fix resolver truthfulness**

- Compute the day key with injected `Calendar.startOfDay(for:)`, not Unix UTC-day division.
- Do not backfill an incomplete root family with unrelated lexemes.
- Do not instantiate hardcoded Figma sample words as production buttons.
- Represent empty slots as absent.

**Step 4: Implement advertised gestures**

- Add clamped `MagnifyGesture` and `DragGesture` state to the graph stage.
- Provide double-tap/reset and VoiceOver “Reset graph position” actions.
- Disable transform animation under Reduce Motion.
- Update the hint to reflect the actual controls.

**Step 5: Fix large-text list**

- Remove line truncation from fallback rows.
- Switch row layout with `AnyLayout` at accessibility sizes.
- Keep full word, status, and action visible without horizontal clipping.

**Step 6: Run focused tests**

```bash
swift test --filter ExploreVisualSpecTests --scratch-path /tmp/LexicalTask14
swift test --filter DailyRootResolverTests --scratch-path /tmp/LexicalTask14
```

**Step 7: Commit**

```bash
git add Lexical/Features/Explore LexicalTests LexicalUITests
git commit -m "fix: make Explore legible truthful and interactive"
```

### Task 15: Make Reader selection Unicode-safe, fully accessible, and dark-mode legible

**Files:**
- Modify: `Lexical/Features/Reader/ReaderView.swift`
- Modify: `Lexical/Features/Reader/ReaderTextView.swift`
- Modify: `LexicalCore/Services/TokenizationActor.swift`
- Modify: `LexicalCore/DesignSystem/Colors.swift`
- Create: `LexicalTests/ReaderTextRangeTests.swift`
- Create: `LexicalTests/ReaderAccessibilityModelTests.swift`
- Test: `LexicalUITests/ReaderUITests.swift`

**Step 1: Add Unicode range tests**

Include ASCII, accented characters, emoji before a target, apostrophes, and composed scalars. Convert only with:

```swift
let nsRange = NSRange(swiftRange, in: text)
let swiftRange = Range(nsRange, in: text)
```

Never apply `text.count` as `NSAttributedString` length; use `(text as NSString).length`.

**Step 2: Make every lexical word selectable**

- Tokenization returns word, lemma, sentence, and UTF-16 range.
- Tapping a non-focus lexical word opens details; focus only controls emphasis.
- Known words remain selectable.
- Unsupported punctuation/whitespace does nothing.

**Step 3: Preserve native reading and add non-coordinate word access**

- Keep the `UITextView` as native accessible text so continuous read, Braille, selection, and character/word/line rotors continue to work.
- Do not replace a full article with one accessibility element per token; that would force hundreds of word-by-word swipes.
- Add a `UIAccessibilityCustomRotor` for focus/unknown words that moves the native text selection to the token’s `UITextRange`.
- Add an “Open selected word details” `UIAccessibilityCustomAction`, plus an explicit accessibility selection mode if needed, so VoiceOver can open a word without coordinate tapping.
- Announce lexical state when the rotor lands, using both word and state:

```text
“spectator, new focus word”
“inspect, learning”
“perspective, known”
```

**Step 4: Remove nested scrolling**

- Let `UITextView` size to content with scrolling disabled inside the outer SwiftUI `ScrollView`, or make it the only scrolling container.
- Preserve text-size controls and selection.

**Step 5: Use adaptive reader colors**

- `readerBodyText` and `vocabHighlight` must be dynamic colors.
- Add underline/weight/background differences for states so color is not the only cue.
- Add automated contrast assertions for Light/Dark and screenshot tests.

**Step 6: Verify**

True UI tests exercise the rotor/action model at normal and accessibility text sizes. Task 26 physical-device QA must prove both sides of the accessibility contract: one continuous gesture reads a full paragraph with native word/line rotor navigation, and the custom vocabulary rotor opens word details without coordinate tapping.

```bash
swift test --filter ReaderTextRangeTests --scratch-path /tmp/LexicalTask15
swift test --filter ReaderAccessibilityModelTests --scratch-path /tmp/LexicalTask15
```

**Step 7: Commit**

```bash
git add Lexical/Features/Reader LexicalCore/Services/TokenizationActor.swift LexicalCore/DesignSystem/Colors.swift LexicalTests LexicalUITests
git commit -m "fix: make Reader selection accessible unicode-safe and legible"
```

### Task 16: Correct prompt evaluation, reinforcement timing, and destructive review actions

**Files:**
- Modify: `Lexical/Features/Review/SingleCardPromptView.swift`
- Modify: `Lexical/Features/Review/SessionManager.swift`
- Modify: `Lexical/Features/Review/ReviewSessionView.swift`
- Create: `LexicalCore/Services/RecallAnswerEvaluator.swift`
- Create: `LexicalCoreTests/RecallAnswerEvaluatorTests.swift`
- Modify: `LexicalTests/SessionManagerSerializationTests.swift`
- Modify: `LexicalTests/SessionManagerFallbackPracticeTests.swift`
- Test: `LexicalUITests/ReviewAndPromptUITests.swift`

**Step 1: Add answer-evaluation tests**

Normalize case, whitespace, punctuation, and Unicode diacritics. Accept the lemma and configured synonyms; reject unrelated text. Return:

```swift
enum RecallAnswerResult {
    case correct
    case close
    case incorrect
    case empty
}
```

**Step 2: Make Check meaningful**

- Empty input shows a validation message.
- Incorrect input shows “Not quite” before reveal.
- Correct input shows confirmation.
- The answer can still be revealed, but the input result is announced and retained for duration/analytics.
- Add a separate “Reveal answer” action; do not call it Check.

**Step 3: Enforce deferred reinforcement**

- Use `FSRSRating.graduatesSession` for the two-success policy.
- Again/Hard and first Good set a device-local, in-memory `sessionNotBefore` at least 60 seconds ahead using an injected clock.
- `sessionNotBefore` belongs only to active session queue state. It is never written to `ReviewEvent`, `UserWordState`, CloudKit, or the FSRS due date.
- Reinsert only when at least the required number of other eligible cards precede it and `sessionNotBefore <= now`.
- If no cards are eligible, finish the session and keep the unmodified FSRS-derived due date; never repeat the sole card immediately.
- Progress counts unique initially scheduled cards and separately announces reinforcement remaining.
- Add a regression proving local/replayed `nextReviewDate` remain identical while the active session independently defers reinforcement.

**Step 4: Add safe removal**

- “Remove” presents confirmation.
- Confirming marks ignored and offers an Undo toast.
- Undo restores the previous state and due date.
- The vocabulary library in Task 17 can restore ignored words later.

**Step 5: Run focused tests**

```bash
swift test --filter RecallAnswerEvaluatorTests --scratch-path /tmp/LexicalTask16
swift test --filter SessionManagerFallbackPracticeTests --scratch-path /tmp/LexicalTask16
```

**Step 6: Commit**

```bash
git add Lexical/Features/Review LexicalCore/Services/RecallAnswerEvaluator.swift LexicalCoreTests LexicalTests LexicalUITests
git commit -m "fix: evaluate recall input and defer reinforcement safely"
```

### Task 17: Finish Settings, preferences, and vocabulary management

**Files:**
- Modify: `Lexical/ContentView.swift`
- Modify: `Lexical/Features/Settings/SettingsView.swift`
- Create: `Lexical/Features/Settings/AppAppearance.swift`
- Create: `Lexical/Features/Settings/WidgetHelpView.swift`
- Create: `Lexical/Features/Vocabulary/VocabularyLibraryView.swift`
- Create: `Lexical/Features/Vocabulary/VocabularyLibraryViewModel.swift`
- Create: `LexicalCore/Services/AppPreferences.swift`
- Test: `LexicalTests/SettingsNavigationTests.swift`
- Test: `LexicalTests/VocabularyLibraryViewModelTests.swift`
- Test: `LexicalUITests/SettingsUITests.swift`

**Step 1: Write failing navigation tests**

Assert Interests, Widgets, and Acquired Words each push a real destination inside the Profile tab’s `NavigationStack`.

**Step 2: Add typed, shared preferences**

`AppPreferences` uses app-group defaults for:

```swift
enum AppearancePreference: String, CaseIterable {
    case system, light, dark
}
```

Migrate `darkModeEnabled` once. Store daily goal in the app group. Home, reminders, Stats, and widget consume the same goal.

**Step 3: Implement destinations**

- Wrap Settings in a `NavigationStack`.
- Interests uses the existing `ManageInterestsView`.
- Widgets opens `WidgetHelpView` with current widget data, add instructions, and supported sizes; do not pretend the app can directly edit the Home Screen.
- Acquired Words opens a searchable/filterable library for Learning, Acquired, Known, and Ignored.
- Library actions support details, review now, remove with confirmation/undo, and restore ignored.

**Step 4: Correct account and replay UI**

- Replace fabricated `<name>@icloud.com` with “Local profile.”
- Show Sign in with Apple/Sign Out state from `AccountSession`. Display an Apple-provided name or relay email only when the verified credential actually supplied it; never infer either.
- Signed-in users get a destructive “Delete Account” flow with reauthentication/confirmation. It calls the Task 9 deletion endpoint, handles partial/network failure honestly, revokes/clears credentials only after server confirmation, and asks separately whether local learning data should also be erased.
- Show real CloudKit state: Synced, Syncing, Signed out, Unavailable, or Error.
- Confirm Replay Onboarding before resetting; cancel leaves all state unchanged.
- Restore Purchases keeps its current verified StoreKit path.

**Step 5: Fix controls**

- Notification toggle label is “Study reminders.”
- Appearance selection exposes selected state.
- Daily-goal Stepper/Slider share one binding and announce the same value.
- All controls meet 44×44 points.

**Step 6: Run focused tests**

```bash
swift test --filter SettingsNavigationTests --scratch-path /tmp/LexicalTask17
swift test --filter VocabularyLibraryViewModelTests --scratch-path /tmp/LexicalTask17
```

**Step 7: Commit**

```bash
git add Lexical/ContentView.swift Lexical/Features/Settings Lexical/Features/Vocabulary LexicalCore/Services/AppPreferences.swift LexicalTests LexicalUITests
git commit -m "feat: finish profile preferences and vocabulary management"
```

### Task 18: Unify acquisition semantics and make Stats errors honest

**Files:**
- Modify: `LexicalCore/Services/StatsService.swift`
- Create: `LexicalCore/Services/AcquisitionService.swift`
- Create: `LexicalCore/Services/AcquisitionSummaryCache.swift`
- Modify: `Lexical/Features/Dashboard/StatsView.swift`
- Modify: `Lexical/Features/Dashboard/ActivityGridWeek.swift`
- Modify: `Lexical/Features/Dashboard/ActivityGridMonth.swift`
- Modify: `Lexical/Features/Dashboard/ActivityGridYear.swift`
- Modify: `LexicalCoreTests/StatsServiceTests.swift`
- Create: `LexicalCoreTests/AcquisitionServiceTests.swift`
- Modify: `LexicalTests/StatsEmptyStateTests.swift`
- Test: `LexicalUITests/StatsUITests.swift`

**Step 1: Define acquisition once**

`AcquisitionService` returns the first explicit event with grade 3/4 for each lemma. Use it for:

- total acquired;
- acquired today/period;
- vocabulary-library dates;
- widget learned count.

Hard, Again, implicit exposure, ignored state, and duplicate sync events do not create acquisitions.

`AcquisitionSummaryCache` stores only the repaired aggregate count/date watermark in app-group defaults. `ReviewWriteCoordinator` refreshes it after a first acquisition, and CloudKit/app launch repairs it from `AcquisitionService`. The widget reads this O(1) cache rather than scanning every `ReviewEvent` under the extension memory limit.

**Step 2: Remove fabricated curves**

Change `StatsService.loadSnapshot` to throw or return `Result`. On fetch failure:

- no synthetic upward curve;
- show error card with Retry;
- log a non-sensitive diagnostic.

No-event success returns a real empty snapshot with an empty curve.

**Step 3: Separate states**

Stats has `.loading`, `.empty`, `.loaded(snapshot)`, and `.failed`. The empty CTA may route to Practice; it never appears during loading/failure.

**Step 4: Make layouts scale**

- Metric cards switch from three-column `HStack` to adaptive grid/vertical layout at accessibility sizes.
- Charts supply text summaries and accessibility descriptors.
- Period selection remains reachable without truncation.

**Step 5: Run focused tests**

```bash
swift test --filter AcquisitionServiceTests --scratch-path /tmp/LexicalTask18
swift test --filter StatsServiceTests --scratch-path /tmp/LexicalTask18
swift test --filter StatsEmptyStateTests --scratch-path /tmp/LexicalTask18
```

**Step 6: Commit**

```bash
git add LexicalCore/Services/StatsService.swift LexicalCore/Services/AcquisitionService.swift Lexical/Features/Dashboard LexicalCoreTests LexicalTests LexicalUITests
git commit -m "fix: unify acquisition metrics and remove fabricated stats"
```

### Task 19: Correct word-detail metadata and speech

**Files:**
- Modify: `Lexical/Features/Review/WordDetailSheet.swift`
- Create: `LexicalCore/Services/PronunciationService.swift`
- Modify: `LexicalTests/WordInfoSheetUXTests.swift`
- Test: `LexicalCoreTests/PronunciationServiceTests.swift`
- Test: `LexicalUITests/WordDetailUITests.swift`

**Step 1: Add failing metadata tests**

- Missing part of speech displays “Part of speech unavailable,” never “noun.”
- IPA is omitted/labeled unavailable when absent.
- Word and example sentence are separate speech actions.
- Speech uses the selected locale/voice and stops previous speech before a new utterance.

**Step 2: Implement**

- Preserve `nil` metadata through the builder.
- Add “Pronounce word” and “Read example” buttons with accessible labels.
- Disable sentence speech when no example exists.
- Keep these controls reachable at accessibility text sizes.

**Step 3: Run focused tests**

```bash
swift test --filter PronunciationServiceTests --scratch-path /tmp/LexicalTask19
swift test --filter WordInfoSheetUXTests --scratch-path /tmp/LexicalTask19
```

**Step 4: Commit**

```bash
git add Lexical/Features/Review LexicalCore/Services/PronunciationService.swift LexicalTests LexicalCoreTests LexicalUITests
git commit -m "fix: show truthful word metadata and complete pronunciation"
```

---

## Phase 4 — Design, accessibility, localization, and adaptive layout

### Task 20: Make semantic colors pass contrast in Light and Dark

**Files:**
- Modify: `LexicalCore/DesignSystem/Colors.swift`
- Modify: `Lexical/Features/Review/RecallFigmaSpec.swift`
- Modify: `Lexical/Features/Explore/ExploreVisualSpec.swift`
- Modify affected views under: `Lexical/Features/`
- Modify: `LexicalTests/DesignTokenConsistencyTests.swift`
- Modify: `LexicalTests/CoreSemanticTokenAdoptionTests.swift`
- Create: `LexicalTests/ColorContrastTests.swift`

**Step 1: Add failing contrast tests**

Calculate WCAG contrast from resolved sRGB colors for both schemes. Require:

- 4.5:1 normal text;
- 3:1 large text and meaningful UI boundaries;
- selected/unselected controls distinguishable without color alone.

Include Reader body/highlight, Explore root/leaf, grade buttons, tertiary text, tab items, badges, and disabled controls.
Resolve `UIColor(Color)` against explicit Light/Dark trait collections. These tests live in the iOS-hosted `LexicalTests` target; macOS `swift test` does not satisfy this gate.

**Step 2: Replace fixed Figma hex tokens**

- Keep Figma names if useful, but resolve semantic values dynamically.
- Never place `readerBodyText #364153` on the dark app background.
- Add border/icon/text differences to grade and selection states.
- Re-run screenshots in Light, Dark, Increase Contrast, and Differentiate Without Color.

**Step 3: Run the iOS-hosted contrast tests**

```bash
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -destination "platform=iOS Simulator,id=${SIM_ID}" \
  -only-testing:LexicalTests/ColorContrastTests test
```

**Step 4: Commit**

```bash
git add LexicalCore/DesignSystem Lexical/Features LexicalTests
git commit -m "fix: make semantic colors accessible in every appearance"
```

### Task 21: Complete Dynamic Type, VoiceOver, touch targets, and Reduce Motion

**Files:**
- Modify: `LexicalCore/DesignSystem/Typography.swift`
- Modify: `LexicalCore/DesignSystem/MotionTokens.swift`
- Create: `LexicalCore/Extensions/View+Accessibility.swift`
- Modify affected views under: `Lexical/Features/`
- Modify: `LexicalTests/TypographyTokenTests.swift`
- Modify: `LexicalTests/MotionTokenTests.swift`
- Create: `LexicalUITests/AccessibilityUITests.swift`
- Modify: `scripts/ui_automation/run_true_ui.sh`
- Create: `scripts/audit_ui_metrics.py`
- Create: `scripts/ui_metrics_allowlist.json`

**Step 1: Inventory fixed UI fonts and small hit targets**

`scripts/audit_ui_metrics.py`:

- extracts numeric captures from `\.font\(\.system\(size:\s*([0-9.]+)`;
- extracts numeric captures from `\.frame\((?:width|height|minWidth|minHeight):\s*([0-9.]+)`;
- fails values below 44 when an interactive declaration (`Button`, `NavigationLink`, `Toggle`, `Slider`, `Stepper`, or `onTapGesture`) appears in the enclosing declaration;
- reports every fixed font for migration or a justified allowlist entry.

The JSON allowlist records file, symbol/line anchor, and justification. CI fails on unlisted findings and stale allowlist entries.

**Step 2: Migrate typography**

- Use semantic text styles with `@ScaledMetric` for deliberate custom display sizes.
- Replace rigid HStacks with `AnyLayout`, adaptive grids, or vertical layouts when `dynamicTypeSize.isAccessibilitySize`.
- Make Review and Prompt scrollable so grade controls remain reachable.
- Remove truncation/minimum-scale workarounds for essential text.

**Step 3: Add shared accessibility modifiers**

- `minimumTouchTarget()` provides at least 44×44.
- Add labels, values, hints, header traits, selected traits, and adjustable actions.
- Ensure custom tab bar, sliders, toggles, graph nodes, charts, and card flip have logical focus order.
- Run VoiceOver tests by identifiers/actions, never coordinates.

**Step 4: Centralize Reduce Motion**

`MotionTokens` accepts `accessibilityReduceMotion`. Under Reduce Motion:

- replace spring/scale/parallax/auto-cycle with no animation or crossfade;
- stop onboarding demos from requiring motion;
- keep state changes immediate and understandable.

**Step 5: Automate**

True UI launches at normal and `UICTContentSizeCategoryAccessibilityXXXL`, Reduce Motion, Increase Contrast, and Differentiate Without Color. It verifies primary actions remain hittable on every screen.

**Step 6: Run focused checks**

```bash
python3 scripts/audit_ui_metrics.py
swift test --filter TypographyTokenTests --scratch-path /tmp/LexicalTask21
swift test --filter MotionTokenTests --scratch-path /tmp/LexicalTask21
```

**Step 7: Commit**

```bash
git add LexicalCore/DesignSystem LexicalCore/Extensions Lexical/Features LexicalTests LexicalUITests scripts/ui_automation/run_true_ui.sh
git commit -m "fix: complete dynamic type voiceover touch and motion support"
```

### Task 22: Move all user-facing copy into a String Catalog

**Files:**
- Create: `Lexical/Resources/Localizable.xcstrings`
- Create: `LexicalCore/Resources/Localizable.xcstrings`
- Create: `LexicalWidget/Localizable.xcstrings`
- Modify: `Package.swift`
- Modify user-facing source under: `Lexical/`
- Modify user-facing source under: `LexicalCore/`
- Modify user-facing source under: `LexicalWidget/`
- Create: `scripts/verify_localization.sh`
- Test: `LexicalTests/LocalizationTests.swift`

**Step 1: Add a failing literal scan**

Scan SwiftUI `Text`, `Button`, `Label`, alerts, accessibility labels/hints, notification text, and widget text. Maintain a narrow allowlist for tests/previews/debug output.

**Step 2: Create stable keys**

Use namespaced keys, plural variations, and interpolation metadata. Include accessibility and notification strings, not only visible SwiftUI text.

Process `LexicalCore/Resources` in the LexicalCore SwiftPM target. Strings originating in LexicalCore resolve from `Bundle.module` explicitly, for example `String(localized: key, bundle: .module)` or the SwiftUI equivalent; app and widget catalogs resolve from their own bundles. The verification script fails LexicalCore localization calls that omit the bundle.

**Step 3: Verify English and pseudolocalization**

- English catalog is complete.
- Pseudolocalized UI does not truncate at normal and accessibility sizes.
- Missing keys fail CI.

Run:

```bash
bash scripts/verify_localization.sh
swift test --filter LocalizationTests --scratch-path /tmp/LexicalTask22
```

**Step 4: Commit**

```bash
git add Lexical/Resources/Localizable.xcstrings LexicalCore/Resources/Localizable.xcstrings LexicalWidget/Localizable.xcstrings Package.swift Lexical LexicalCore LexicalWidget scripts/verify_localization.sh LexicalTests
git commit -m "feat: localize all user-facing copy"
```

### Task 23: Make iPad and multitasking layouts intentional

**Files:**
- Modify: `Lexical/ContentView.swift`
- Create: `LexicalCore/DesignSystem/AdaptiveLayout.swift`
- Modify major screens under: `Lexical/Features/`
- Modify: `Lexical/Info.plist`
- Test: `LexicalUITests/AdaptiveLayoutUITests.swift`
- Modify: `scripts/ui_automation/run_true_ui.sh`

**Step 1: Add screenshot/layout tests**

Cover:

- iPhone portrait;
- iPhone landscape where supported;
- iPad portrait and landscape;
- iPad one-half and one-third split widths.

Assert no essential content has excessive unbounded line length, clipping, or controls stranded at screen edges.

**Step 2: Add adaptive containers**

- Center Home, Settings, Stats, Reader, and Review content at readable maximum widths.
- Use adaptive grids for cards and metrics.
- Keep Explore’s graph at a deliberate maximum canvas and use remaining space for detail/help rather than scaling phone coordinates across the full screen.
- Use sidebar-adaptable tab behavior on regular width only if it preserves the five destinations and router state; otherwise keep tabs and use max-width content.

**Step 3: Enable multitasking**

Remove full-screen-only requirements after split-width tests pass. Verify rotation and scene resizing do not reset navigation or review progress.

**Step 4: Run adaptive UI tests**

```bash
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -destination "platform=iOS Simulator,id=${IPAD_SIM_ID}" \
  -only-testing:LexicalUITests/AdaptiveLayoutUITests test
```

**Step 5: Commit**

```bash
git add Lexical/ContentView.swift LexicalCore/DesignSystem/AdaptiveLayout.swift Lexical/Features Lexical/Info.plist LexicalUITests scripts/ui_automation/run_true_ui.sh
git commit -m "feat: support intentional iPad and multitasking layouts"
```

---

## Phase 5 — Data quality and release verification

### Task 24: Make seed quality a real release gate

**Files:**
- Modify: `scripts/validate_seed.py`
- Modify: `scripts/db/validate_seed_safety.py`
- Modify: `scripts/db/clean_seed_quality.py`
- Modify: `tests/test_validate_seed.py`
- Modify tests under: `scripts/db/`
- Modify: `Lexical/Resources/Seeds/seed_data.json`
- Modify: `Lexical/Resources/Seeds/roots.json`
- Create: `Lexical/Resources/Acknowledgements.plist`
- Modify: `Lexical/Features/Settings/SettingsView.swift`
- Modify: `docs/word_db_quality_report.md`

**Step 0: Establish provenance and license clearance**

- Inventory lemma, definition, example sentences, IPA, frequency rank, roots, and every enrichment input.
- For each field record source URL/dataset, version/date, license text, transformation, redistribution/attribution obligations, and approving owner in `docs/word_db_quality_report.md`.
- Unknown provenance, noncommercial-only terms, incompatible share-alike obligations, or missing attribution is a release blocker.
- Confirm a licensed IPA source/transformation can cover every canonical entry. If it cannot, remove uncovered entries from the canonical production seed; never scrape or infer from an unapproved source to hit the numeric target.
- Put all required notices in `Lexical/Resources/Acknowledgements.plist` and expose them through Settings. Add an automated test that every source marked “attribution required” appears in the shipped acknowledgements.

**Step 1: Add failing fixtures**

Validation must fail on:

- cloze index not matching the target span;
- unsafe/scam/sexual content;
- missing definition;
- missing required rank;
- malformed or missing IPA under the agreed production schema;
- duplicate lemma/ID;
- root references to missing IDs;
- empty/unnatural example fields according to deterministic rules.

**Step 2: Make diagnostics fail**

Promote current warnings into thresholds. Initial release target:

```text
cloze index mismatch: 0
unsafe examples: 0
duplicate IDs/lemmas: 0
broken root references: 0
missing required definition/rank: 0
missing required IPA: 0
```

IPA is required for canonical seed entries under Fixed product decision 12; user-discovered lexemes remain optional and are not part of this seed gate.

**Step 3: Repair the corpus**

- Run only deterministic, license-cleared cleanup/enrichment.
- Manually review 100% of safety-flagged rows and a deterministic 200-row random sample of changed entries with frequency rank ≤ 5,000. Record reviewer, date, sample seed, and dispositions in `docs/word_db_quality_report.md`.
- Regenerate cloze indices from the final normalized sentence.
- Keep one canonical seed file only.
- Update the report with before/after counts and reproducible commands.

**Step 4: Verify**

```bash
python3 scripts/validate_seed.py
python3 scripts/db/validate_seed_safety.py --seed-path Lexical/Resources/Seeds/seed_data.json
python3 -m unittest discover -s tests -p 'test_*.py'
PYTHONPATH=scripts/db python3 -m unittest discover -s scripts/db -p 'test_*.py'
```

Expected: zero release-blocking quality findings.

**Step 5: Commit**

```bash
git add scripts tests Lexical/Resources Lexical/Features/Settings/SettingsView.swift docs/word_db_quality_report.md
git commit -m "data: enforce production vocabulary quality gates"
```

### Task 25: Run the complete automated release matrix

**Files:**
- Modify: `scripts/e2e/run.sh`
- Modify: `scripts/ui_automation/run_true_ui.sh`
- Modify: `scripts/verify_clean_checkout.sh`
- Modify: `scripts/verify_release_bundle.sh`
- Modify: `docs/reviews/2026-07-release-candidate-verification.md`

**Step 1: Unit and static verification**

```bash
swift test --scratch-path /tmp/LexicalReleaseSwift
swiftformat --lint .
swiftlint --strict --baseline .swiftlint-baseline.json
find scripts -name '*.sh' -print0 | xargs -0 shellcheck --severity=warning
python3 -m unittest discover -s tests -p 'test_*.py'
PYTHONPATH=scripts/db python3 -m unittest discover -s scripts/db -p 'test_*.py'
```

Expected: all pass, zero unhandled files.

**Step 2: Xcode verification**

```bash
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -destination 'platform=iOS Simulator,name=iPhone 16e' \
  -derivedDataPath /tmp/LexicalReleaseXcode clean test
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/LexicalReleaseXcode analyze
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/LexicalReleaseArchive \
  CODE_SIGNING_ALLOWED=NO archive \
  -archivePath /tmp/LexicalReleaseArchive/Lexical.xcarchive
```

Expected: tests, analysis, and unsigned archive build pass. This proves compilation and bundle structure, not entitlements or signatures.

On a release machine with the team’s managed signing assets, also run:

```bash
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/LexicalSignedArchive \
  -allowProvisioningUpdates archive \
  -archivePath /tmp/LexicalSignedArchive/Lexical.xcarchive
```

If signing is unavailable, record the signed-archive, entitlement, and extension-signature gates as **BLOCKED**; never infer them from the unsigned archive and do not submit to TestFlight.

**Step 3: Black-box and true UI**

```bash
bash scripts/e2e/run.sh
bash scripts/ui_automation/run_true_ui.sh
bash scripts/verify_release_bundle.sh /tmp/LexicalReleaseArchive/Lexical.xcarchive
bash scripts/verify_release_bundle.sh /tmp/LexicalSignedArchive/Lexical.xcarchive
bash scripts/verify_clean_checkout.sh
```

True UI covers onboarding, free/premium quota, Reading, exact article routing, Explore leaf/root/gestures, Reader word selection, Practice/reinforcement, Prompt correct/incorrect, Stats periods/error/empty, every Settings destination, Light/Dark, accessibility sizes, Reduce Motion, and iPad widths. Reader automation verifies the custom rotor/action model; Task 26 additionally verifies continuous native paragraph reading and word/line rotors on a VoiceOver device.

**Step 4: Archive inspection**

Record:

- app and extension entitlements from the signed archive with `codesign -d --entitlements :-`; assert production push/App Attest, `com.apple.developer.icloud-container-environment == Production`, Sign in with Apple, iCloud containers, and app groups;
- privacy manifests, including `NSPrivacyTracking`, collected-data entries, and required-reason APIs;
- widget embedding;
- icon presence;
- resource file inventory and sizes;
- no credentials/generated artifacts/test config;
- supported URL schemes;
- dSYM presence.

In `docs/reviews/2026-07-release-candidate-verification.md`, create one row per non-waivable release gate with:

```text
PASS | FAIL | BLOCKED
commit SHA
exact command or manual procedure
local transcript path or CI job URL
tester/date/device/build
SHA-256 of the inspected .app/.xcarchive where applicable
```

Only PASS satisfies a gate. The summary is computed from the rows; it cannot relabel FAIL/BLOCKED/PARTIAL as green.

**Step 5: Commit**

```bash
git add scripts docs/reviews/2026-07-release-candidate-verification.md
git commit -m "test: add complete release verification matrix"
```

### Task 26: Run physical-device and service acceptance

**Files:**
- Modify: `docs/reviews/2026-07-release-candidate-verification.md`
- Modify: `docs/project_implementation_plan.md`
- Modify: `README.md`
- Modify: `CHANGELOG.md`

**Step 1: StoreKit sandbox**

- New monthly purchase.
- New yearly purchase.
- Cancel/expire and revoke through App Store Connect sandbox controls.
- Verify `Transaction.beginRefundRequest` presents the system sheet on device; unit-test revoked-transaction handling through the entitlement evaluator rather than claiming the sandbox grants a real refund.
- Restore after reinstall.
- Transaction update while app is open.
- Free/premium gates agree across app restart and second device.
- Sign in with Apple once, let the backend access token expire, and verify silent backend-session refresh without another Apple sheet.
- Revoke the Apple credential and verify server notification/credential-state handling invalidates generation while local learning remains usable.
- Rotate/reinstall the App Attest key and verify re-registration; replayed refresh tokens/assertions are rejected.
- Delete the account in-app and verify backend data/session removal plus Apple token revocation; verify the independent local-data choice and the retryable failure path.

**Step 2: CloudKit two-device matrix**

- Use the TestFlight release candidate whose signed entitlements select the CloudKit Production container; record build number and production-schema deployment evidence.
- Device A and B create reviews offline, then reconnect.
- Same lemma receives concurrent grades; each event appears once and replay matches.
- Profile/interests/ignored words converge.
- Large history sync stays incremental.
- v1 snapshot migrates and a subsequent launch sends no full snapshot.
- Keep one older v1-writing build online after another device upgrades; new v1 reviews continue merging into v2 without resurrecting tombstoned data.
- Signed-out iCloud and restricted network show recoverable status.

**Step 3: Widget and notifications**

- Widget appears in gallery and installs from the signed app.
- All-caught-up state has no grade control.
- Grade a real due card, confirm the intent opens the app, and confirm one pending command produces exactly one app-owned store transition and refreshed widget snapshot. Verify the extension never opens the SwiftData store.
- Default notification tap and every custom action route correctly from terminated/background/foreground states.
- Disable notifications and confirm no app-owned pending/delivered requests remain.

**Step 4: Persistence migration**

- Install a build pinned to `LexicalSchemaV6` with a representative seeded/reviewed dataset.
- Upgrade without loss.
- Simulate an incompatible/corrupt store and verify explicit recovery, export, backup, and user-confirmed reset.

**Step 5: Accessibility and device QA**

- VoiceOver completes each primary flow.
- In Reader, one continuous gesture reads a full paragraph, native word/line rotors remain available, and the custom vocabulary rotor/action opens word details without coordinate tapping.
- Dynamic Type XXXL, Reduce Motion, Increase Contrast, Differentiate Without Color.
- iPhone SE-class width, current iPhone, iPad portrait/landscape/split.
- Light/Dark screenshots checked against contrast tests.

**Step 6: Reconcile documentation**

- Replace checked-but-unimplemented claims in `docs/project_implementation_plan.md` with verified evidence.
- Document canonical build/test commands and required service configuration.
- List external backend/CloudKit/StoreKit setup without secrets.
- Reconcile `docs/reviews/app-privacy-data-map.md`, the shipped manifest, App Store privacy questionnaire, and published privacy policy with the account, attestation, purchase, interests, learning targets, and generated-content data sent to the backend.
- Verify every required corpus attribution is present in the signed app.
- Add all shipped changes to CHANGELOG.

**Step 7: Final commit**

```bash
git add docs README.md CHANGELOG.md
git commit -m "docs: record release acceptance evidence"
```

---

## Audit-finding coverage

| Audit issue | Planned task(s) |
|---|---|
| Clean checkout fails on ignored checkpoint/log resources | 1, 2 |
| Tracked/bundled PKCS#12 credentials | 1 |
| Oversized bundle with backups/checkpoints/logs/test config | 1, 25 |
| README scheme, empty scheme test action, broken E2E packaging, hardcoded simulator paths | 2 |
| Privacy manifest omitted/inaccurate and backend-collected data undeclared | 3, 9, 25, 26 |
| Missing app-group/iCloud/remote-notification capabilities | 3, 4, 8 |
| Missing minimum-deployment and signed-entitlement verification | 2, 3, 25, 26 |
| Widget absent, unsafe placeholder grade, hardcoded goal | 4 |
| FSRS initial weights/forgetting curve/Easy/Hard math | 5 |
| Local grade-2/replay mismatch and partial review commits | 6 |
| Duplicate transition on retry | 6 |
| Main-actor first-launch seed import | 7 |
| Silent ephemeral persistence recovery | 7 |
| One ever-growing CloudKit snapshot | 8 |
| Mock “AI” articles and environment-only config | 9 |
| Non-atomic, unsynced quota | 9 |
| Backend identity, App Attest, entitlement verification, and deployment readiness | 3, 9, 26 |
| Backend data collection missing from manifest/privacy policy/App Store disclosures | 3, 9, 25, 26 |
| 72-hour article expiry versus seven-day free quota | 10 |
| Loading/empty conflation and permanent premium skeletons | 10, 18 |
| Article notification opens only a generic tab | 10, 11 |
| Repeating warm routes, unregistered deep links, no-op App Intents/entities | 3, 11 |
| Empty notification actions and incomplete cancellation | 12 |
| Aggressive fixed reminders and denied-toggle dead end | 12 |
| Onboarding swipe bypass and unsafe replay | 13 |
| Onboarding copy/labels/selection accessibility | 13, 21 |
| Opaque Explore leaf circles and low contrast | 14, 20 |
| False drag/pinch promise | 14 |
| UTC root rollover, unrelated fallback words, actionable root/sample data | 14 |
| Reader only opens focus words, loses state semantics, nested scroll | 15 |
| Reader UTF-16 range defect, inaccessible word capture, dark text | 15, 20 |
| Prompt accepts any answer | 16 |
| Immediate one-card Good requeue | 16 |
| Permanent Remove with no confirmation/undo/manager | 16, 17 |
| Dead Interests/Widgets/Acquired Words rows | 17 |
| Cosmetic daily goal and forced Light/Dark choice | 4, 12, 17 |
| Fabricated iCloud email | 17 |
| Inconsistent acquisition meaning and fabricated Stats curve | 18 |
| Missing POS shown as noun; incomplete pronunciation | 19 |
| Reader/Explore/grade/tab/tertiary contrast failures | 20 |
| Fixed fonts, truncation, small controls, incomplete Reduce Motion/VoiceOver | 21 |
| About 194 unlocalized strings | 22 |
| LexicalCore strings lack a module resource bundle | 22 |
| Phone layout stretched on iPad/full-screen-only app | 23 |
| Validator succeeds with cloze/IPA debt and corpus provenance is undocumented | 24 |
| StoreKit, CloudKit, notification, widget, migration physical-device gaps | 26 |

## Definition of done

The work is complete only when Tasks 1–26 are committed in dependency order, every non-waivable Release Gate at the top of this plan has a PASS evidence row in `docs/reviews/2026-07-release-candidate-verification.md`, and no audit row remains open. An owner/rationale/expiry waiver may document a non-gate observation, but it neither satisfies a Release Gate nor permits TestFlight while any gate is FAIL, BLOCKED, PARTIAL, or missing.
