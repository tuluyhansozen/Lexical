# Lexical

An iOS vocabulary app: personalized reading, FSRS-scheduled recall, word
families in Explore, a Home Screen widget, and iCloud sync. SwiftUI and
SwiftData, iOS 17+, iPhone and iPad.

| Target | Contents |
| --- | --- |
| `Lexical` | The app (features under `Lexical/Features`) |
| `LexicalCore` | Framework shared by the app, the widget, and tests: models, FSRS, sync, services, design system, App Intents |
| `LexicalWidget` | Micro-Dose widget; renders an app-written snapshot and never opens the store |
| `LexicalTests`, `LexicalCoreTests`, `LexicalUITests` | iOS-hosted unit, core, and XCUITest suites |
| `Seeder` | SwiftPM tool that fills a store with 90 days of simulated history |

Xcode groups mirror the folders on disk. `scripts` holds the release gates and
their Python tests.

## Build and test

Requirements: Xcode 26.5, Python 3, SwiftLint 0.65.0, SwiftFormat 0.62.1,
ShellCheck 0.11.0.

```bash
swift test                                   # fast logic loop on macOS (323 tests)
xcodebuild -project Lexical.xcodeproj -scheme Lexical \
  -destination "platform=iOS Simulator,id=$SIM_ID" test   # unit + UI suites
python3 scripts/run_swiftlint.py && swiftformat --lint .
python3 scripts/validate_seed.py             # vocabulary release gate
bash scripts/verify_localization.sh          # String Catalogs in sync
```

Pick a simulator id with `xcrun simctl list devices available`.

## Release verification

```bash
SIM_ID=<iPhone sim> IPAD_SIM_ID=<iPad sim> bash scripts/run_release_matrix.sh
```

Runs every automated gate for `HEAD` (static checks, Python suites, seed and
localization gates, `clean test`, analysis, unsigned archive and bundle
inspection, e2e, the true-UI matrix, and a clean-checkout rebuild) and
writes `summary.tsv` with PASS/FAIL/BLOCKED per gate. On a machine with the
team's signing assets add `SIGNED=1` to archive, sign, and check production
entitlements. The CI job `ios-release-gates` (`.github/workflows/verify.yml`)
runs the static, clean-checkout, analysis, and unsigned-archive gates.

The release decision of record is
`docs/reviews/2026-07-release-candidate-verification.md`; any FAIL, PARTIAL,
or BLOCKED release gate means no TestFlight submission. The UI harnesses are
`scripts/e2e/run.sh` and `scripts/ui_automation/run_true_ui.sh`.

## Service configuration

No secrets are stored in the repository.

| Setting | Where | Notes |
| --- | --- | --- |
| Article service | build setting `ARTICLE_API_BASE_URL` → Info.plist `LexicalArticleAPIBaseURL` | HTTPS only; unset builds keep learning available and explain that new articles are unavailable. Contract: `docs/article-service-contract.md` |
| Sign in with Apple, App Attest | app entitlements (`Lexical.Release.entitlements`) | Required by the article service; production App Attest environment |
| iCloud | container `iCloud.com.lexical.app` (CloudKit, private database) | Production container selected by the signed release entitlements |
| App group | `group.com.lexical.Lexical` | Shared store, preferences, widget snapshot, pending routes and commands |
| Push | `aps-environment` production | CloudKit change notifications and reminders |
| StoreKit | Info.plist `LexicalPremiumProductIDs`: `com.lexical.premium.monthly`, `com.lexical.premium.yearly` | Local testing uses `Lexical/Resources/StoreKit/Lexical.storekit` (never bundled) |
| Privacy and terms | Info.plist `LexicalPrivacyURL`, `LexicalTermsURL` | Publication must be verified before submission (`docs/reviews/app-privacy-data-map.md`) |

External setup still required before release: the article backend
(`docs/article-service-contract.md`), Apple
Developer Program membership and signing, the CloudKit production schema,
and App Store Connect products.

## Vocabulary data

`Lexical/Resources/Seeds/seed_data.json` and `roots.json` are the only
canonical seed files. Provenance, licences, quality gates, and open
blockers are in `docs/word_db_quality_report.md`; the shipped notices are in
`Lexical/Resources/Acknowledgements.plist` (Settings → Acknowledgements).
The word-list sources and the retired generation scripts are kept outside
this repository.
