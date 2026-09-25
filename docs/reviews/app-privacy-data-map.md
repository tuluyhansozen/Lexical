# Lexical App Privacy Data Map

Date: 2026-07-25; article-service client update: 2026-09-11; reconciled with the shipped manifest 2026-09-25

Status: implementation audit complete; processor retention, user deletion, and
published-policy confirmation remain release blockers.

## Scope and interpretation

This map covers data that the current client can send off-device through the
user's private CloudKit database or a configured article-generation endpoint.
On-device-only SwiftData, preferences, and notification state are not treated
as collected data. The manifest is deliberately conservative where the client
cannot prove that a configured processor de-identifies or immediately deletes
request data.

## Collected data

| Fields | Processor and destination | Purpose | Retention | Linked | Tracking | Manifest type | App Store privacy answer | Deletion path | Published-policy section |
|---|---|---|---|---|---|---|---|---|---|
| `UserProfile.userId` | Apple CloudKit private database, `iCloud.com.lexical.app` | Account continuity and cross-device sync | Until the user deletes the app's iCloud data; no in-app deletion flow exists | Yes | No | `NSPrivacyCollectedDataTypeUserID` | Contact Info → User ID; App Functionality | iCloud storage controls only; add in-app deletion before release | Privacy policy: “Account and sync data” — publication must be verified |
| `displayName` | Apple CloudKit private database | Display and personalization | Same as CloudKit profile | Yes | No | `NSPrivacyCollectedDataTypeName` | Contact Info → Name; App Functionality and Product Personalization | Same gap as account deletion | Privacy policy: “Account and sync data” — publication must be verified |
| `emailRelay` | Apple CloudKit private database (schema field only) | Sign in with Apple account continuity | Same as CloudKit profile | Yes | No | `NSPrivacyCollectedDataTypeEmailAddress` | Contact Info → Email Address; App Functionality | Same gap as account deletion | Privacy policy: “Account and sync data” — publication must be verified. As of 2026-09-25 no client code writes this field (it is only carried through sync); the declaration is conservative. Owner decision: remove the field, or keep the declaration and the policy section |
| Subscription tier, product identifier-derived entitlement, expiry, and entitlement source | StoreKit on device; derived entitlement state in Apple CloudKit | Enable paid features and restore access | Local transaction state follows StoreKit; derived state follows CloudKit profile retention | Yes | No | `NSPrivacyCollectedDataTypePurchaseHistory` | Purchases; App Functionality | App Store subscription controls plus the unresolved CloudKit deletion path | Privacy policy: “Purchases and subscriptions” — publication must be verified |
| Selected interests, topic weights, ignored words, lexical rank, learning targets, review events, grades, timing, scheduling state, and progress | Apple CloudKit private database | Cross-device learning history, recommendations, and personalization | Until the user deletes the app's iCloud data; no in-app deletion flow exists | Yes | No | `NSPrivacyCollectedDataTypeProductInteraction` | Usage Data → Product Interaction; App Functionality and Product Personalization | iCloud storage controls only; add in-app deletion before release | Privacy policy: “Learning activity and personalization” — publication must be verified |
| Topics, preferences, reinforcement/stretch words, lexical rank, learning targets, generated-content requests | App-owned `ARTICLE_API_BASE_URL` backend when configured; backend's LLM processor | Generate personalized learning content | Backend owner must define retention and LLM processor terms before deployment | Yes | No | `NSPrivacyCollectedDataTypeOtherUserContent`, `NSPrivacyCollectedDataTypeProductInteraction` | User Content / Usage Data; App Functionality and Product Personalization | Client sends DELETE /v1/account and retains credentials until a completed response; server removal remains unverified | “AI-generated content” and named processor — publication unverified |
| Apple identity token and one-time code, verified subject, rotating backend session, App Attest key/challenge/proof identifiers | Apple authentication services and app-owned article backend | Account authentication, anti-abuse, account-wide quota | Backend retention/revocation contract pending; backend session and pending request are held in this-device-only Keychain locally | Yes | No | `NSPrivacyCollectedDataTypeUserID` | Identifiers → User ID; App Functionality | Server must delete sessions/profile/quota/request data and revoke Apple tokens before returning 204; device client then clears credentials and pending request | “Account and article-service security” — publication unverified |
| Verified StoreKit transaction JWS | App-owned article backend and Apple's verification services | Server-side purchase verification for quota | Backend retention contract pending | Yes | No | `NSPrivacyCollectedDataTypePurchaseHistory` | Purchases; App Functionality | DELETE /v1/account for backend copies; subscription cancellation remains separate | “Purchases and subscriptions” — publication unverified |

## Required-reason API audit

Source scan:

```text
rg "UserDefaults|@AppStorage" Lexical LexicalCore LexicalWidget
Result: 85 matching lines. Both app-only defaults and app-group defaults are
used, so reasons CA92.1 and 1C8F.1 are declared.

rg "attributesOfItem|contentModificationDate|fileModificationDate|creationDate|volumeAvailableCapacity|volumeAvailableCapacityFor|systemUptime|mach_absolute_time|mach_continuous_time|activeInputModes" Lexical LexicalCore LexicalWidget
Result: 0 matching lines.
```

Release simulator binary scan:

```text
nm -u Lexical.app/Lexical | xcrun swift-demangle
Result: NSUserDefaults and SwiftUI AppStorage references are present. No file
timestamp, disk-space, system-boot-time, or active-keyboard references matched.
```

Only `NSPrivacyAccessedAPICategoryUserDefaults` is therefore declared. The app
uses `CA92.1` for app-only preferences and `1C8F.1` for app-group preferences.
The widget declares `1C8F.1`.

## Deletion paths in the current client (2026-09-25)

- Account deletion (Settings → article-service account) sends
  `DELETE /v1/account` and keeps credentials until the server confirms.
  Server-side removal is unverified (no backend exists yet).
- After a confirmed account deletion the app offers a separate local erase
  (`LearningDataEraser`): word states, review events, discovered words,
  generated articles, usage ledger, interests, and the profile on this
  device. There is no standalone erase action for learners without an
  article-service account, and the erase does not touch the iCloud copies in
  the private CloudKit database.
- iCloud data therefore still depends on the user's iCloud storage controls;
  an in-app CloudKit deletion flow remains a release blocker.

## Cross-checks and unresolved release actions

- `PrivacyInfo.xcprivacy` is copied into the Release simulator app and is
  syntactically valid. The unsigned device archive at `ea26ca7` declares
  exactly the six collected types in the table above (Name, EmailAddress,
  UserID, PurchaseHistory, ProductInteraction, OtherUserContent), no
  tracking, and UserDefaults reasons `CA92.1`/`1C8F.1`; the widget carries
  its own manifest.
- Corpus attribution: `Acknowledgements.plist` ships in the app (Wiktionary,
  Tatoeba, Norvig frequency data) and is listed under Settings →
  Acknowledgements. It holds no user data. Presence in the *signed* app is
  unverified until a signed archive exists.
- Xcode's privacy aggregation report must be generated from the signed archive
  in the release-candidate signing task. It is a packaging cross-check, not a
  replacement for the source and binary usage scans above.
- Confirm the production LLM processor, retention, training use, deletion
  process, and subprocessor list before enabling `ARTICLE_API_BASE_URL`.
- Implement an in-app account/data-deletion flow that covers the CloudKit
  record and document it in the public privacy policy.
- Verify that `https://lexical.app/privacy` publishes every section named in
  this map before App Store submission.
