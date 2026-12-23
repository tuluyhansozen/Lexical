# Lexical Project Changelog

## [2026-07-25 – 2026-09-25] Release-readiness remediation

Not released: device, signing, and service acceptance remain blocked (see
`docs/reviews/2026-07-release-candidate-verification.md`).

### Security, build, and packaging
- Removed tracked credentials and accidental bundle resources; a clean
  `git archive` checkout is the authoritative build.
- Added Xcode test targets (LexicalCoreTests, app-hosted LexicalTests,
  LexicalUITests) to the shared scheme.
- Configured capabilities, the privacy manifest, URL routes, the app icon,
  and the WidgetKit extension; removed the assumed signing team.
- Release matrix: `scripts/run_release_matrix.sh`, an XCUITest true-UI matrix
  (iPhone Light, Dark + Increase Contrast, iPad), black-box e2e, bundle and
  archive inspection with dSYM, attribution, and tree-hash checks.

### Learning core and data
- Consistent FSRS v4.5 transitions; atomic review writes with deterministic
  replay; incremental per-entity CloudKit sync (CKSyncEngine receives
  pushes; uploads save `.changedKeys` at launch and on every
  foreground/background transition); SwiftData kept off automatic CloudKit
  mirroring.
- Ignoring, adding, restoring, and undoing words, and profile edits, now
  queue for upload; previously only reviews reached other devices.
- Responsive bootstrap and explicit storage recovery with verified backups.
- Secure article-service sessions with idempotent retries; explicit reading
  lifecycle states and exact article routes.
- One acquisition rule shared by Stats, the library, and the widget; no
  fabricated statistics.
- Vocabulary release gate: 4,868 entries with normalized IPA, recomputed
  cloze indices, no fill-in templates or dictionary quotations, provenance
  inventory, and in-app acknowledgements.

### Features and UX
- AppRouter as the single path for notifications, widgets, intents, and
  deep links; reliable notification actions, scheduling, and opt-out.
- Onboarding gates and confirmed replay; Explore legibility and truthful
  interaction; accessible, Unicode-safe Reader selection; recall answer
  evaluation with deferred reinforcement and undoable removal.
- Profile preferences (appearance, daily goal, quiet hours) and vocabulary
  management; truthful word metadata and pronunciation.

### Accessibility, localization, and layout
- Semantic colours meet WCAG contrast in Light and Dark.
- Dynamic Type everywhere (including serif headlines), 44pt touch targets,
  Reduce Motion gating, VoiceOver labels, rotor, and actions.
- String Catalogs for the app, LexicalCore, and the widget, with a
  build-backed catalog gate and plural variants.
- Intentional iPad and multitasking layouts: readable widths, card grids,
  all orientations, no full-screen requirement.

## [2026-01-29]
### Milestone 1: Foundation & Environment Setup
- **Agent Infrastructure:** Initialized `.agent` directory with Rules (Architect, Engineer, QA) and Skills (FSRS, UI, Sync, Reader).
- **Tooling:** Installed and configured `uv` for high-performance Python script execution.
- **MCP Setup:** Configured `mcp_config.json` for iOS Simulator integration.
- **Verification:** Created and executed `verify_env.py` to validate the agentic environment.
- **Build Fixes:** Resolved compilation errors in `Colors.swift` and performed project-wide cleanup of legacy logs.

### Project Rebranding & Refactoring
- **Renaming:** Rebranded project from `SonApp` to `Lexical`. Renamed root directory and all internal references.
- **App Structure:** Renamed source files to match the new `Lexical` identity and updated Bundle ID to `com.lexical.Lexical`.
- **Build Scripts:** Updated `run_sim.sh` and `mcp_config.json` to reflect the new directory structure.
- **Documentation:** Created this `CHANGELOG.md` to track project evolution.
