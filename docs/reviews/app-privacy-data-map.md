# Lexical App Privacy Data Map

Date: 2026-07-25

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
| `emailRelay` | Apple CloudKit private database | Sign in with Apple account continuity | Same as CloudKit profile | Yes | No | `NSPrivacyCollectedDataTypeEmailAddress` | Contact Info → Email Address; App Functionality | Same gap as account deletion | Privacy policy: “Account and sync data” — publication must be verified |
| Subscription tier, product identifier-derived entitlement, expiry, and entitlement source | StoreKit on device; derived entitlement state in Apple CloudKit | Enable paid features and restore access | Local transaction state follows StoreKit; derived state follows CloudKit profile retention | Yes | No | `NSPrivacyCollectedDataTypePurchaseHistory` | Purchases; App Functionality | App Store subscription controls plus the unresolved CloudKit deletion path | Privacy policy: “Purchases and subscriptions” — publication must be verified |
| Selected interests, topic weights, ignored words, lexical rank, learning targets, review events, grades, timing, scheduling state, and progress | Apple CloudKit private database | Cross-device learning history, recommendations, and personalization | Until the user deletes the app's iCloud data; no in-app deletion flow exists | Yes | No | `NSPrivacyCollectedDataTypeProductInteraction` | Usage Data → Product Interaction; App Functionality and Product Personalization | iCloud storage controls only; add in-app deletion before release | Privacy policy: “Learning activity and personalization” — publication must be verified |
| Constructed article-generation prompt containing topics, preferences, reinforcement words, and learning targets | Operator of `LEXICAL_LLM_ENDPOINT` when configured | Generate personalized learning content | Not controlled by the client. A processor contract and published retention period are required before enabling a production endpoint | Conservatively yes until the processor proves unlinkability | No | `NSPrivacyCollectedDataTypeOtherUserContent` | User Content → Other User Content; App Functionality and Product Personalization | No client-side deletion API; processor deletion route is required before release | Privacy policy: “AI-generated content” and named processor — missing until production endpoint is selected |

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

## Cross-checks and unresolved release actions

- `PrivacyInfo.xcprivacy` is copied into the Release simulator app and is
  syntactically valid.
- Xcode's privacy aggregation report must be generated from the signed archive
  in the release-candidate signing task. It is a packaging cross-check, not a
  replacement for the source and binary usage scans above.
- Confirm the production LLM processor, retention, training use, deletion
  process, and subprocessor list before enabling `LEXICAL_LLM_ENDPOINT`.
- Implement an in-app account/data-deletion flow that covers the CloudKit
  record and document it in the public privacy policy.
- Verify that `https://lexical.app/privacy` publishes every section named in
  this map before App Store submission.
