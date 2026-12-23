# Article-service client contract

Updated 2026-09-11. This documents the implemented client, not a deployed service.
Task 9 is **PARTIAL / RELEASE BLOCKED** until an app-owned backend implements
and passes this contract. No backend repository or staging endpoint was supplied.
The owner is not enrolled in the Apple Developer Program, so real Sign in with
Apple and App Attest acceptance cannot be claimed from simulator tests.

## Configuration

Set the Xcode build setting `ARTICLE_API_BASE_URL` to the app-owned HTTPS origin.
It expands into `LexicalArticleAPIBaseURL` in the app Info.plist. Do not put API
keys in the plist, environment, source, or app bundle. Missing configuration is
an explicit unavailable state; neither Debug nor Release app generation falls
back to a mock. Tests/previews can still explicitly inject `MockLLMProvider` in
Debug. Release excludes that type and bundle verification checks for its name
in the app and embedded framework binaries.

Only Debug URL validation permits HTTP localhost/127.0.0.1. No ATS exception is
enabled in the shipped project; a developer choosing local HTTP must supply a
Debug-only local-networking exception. Release rejects that exception.

## Wire contract

JSON request bytes are UTF-8, sorted keys, unescaped slashes, and ISO-8601 dates
where applicable. The exact encoder is shared by the signer and transport.
Data fields in JSON and headers use standard Base64. Responses use camelCase
keys and ISO-8601 dates.

| Method/path | Request | Success |
| --- | --- | --- |
| POST `/v1/attestation/challenge` | `{}` | 200 `{ "challenge": "<base64>" }` |
| POST `/v1/session` | `identityToken`, `authorizationCode` (Base64), `appAttestKeyId`, `nonce` | 200 session tokens |
| POST `/v1/session/refresh` | `refreshToken` | 200 rotated session tokens |
| POST `/v1/article-generations` | `topics`, `targetWords`, `reinforcementWords`, `stretchWords`, `lexicalRank`; optional `articleStylePreference`, `transactionJWS` | 200 article and quota |
| DELETE `/v1/account` | No body | **204 only after completed deletion/revocation** |

Session tokens: `accessToken`, `accessTokenExpiresAt`, `refreshToken`.
Article response: `articleId` (UUID), `title`, `bodyText`, `targetWords`,
`quota: { remainingInWindow, windowEndsAt? }`.

All protected requests send `X-App-Attest-Key-ID`, `X-App-Attest-Challenge`, and
`X-App-Attest-Assertion`. For the initial session exchange the assertion header
contains the **attestation object**, not a subsequent assertion. Article and
deletion requests also send `Authorization: Bearer <backend access token>`;
generation sends `Idempotency-Key: <UUID>`.

`clientDataHash = SHA256(challengeBytes || SHA256(exactHTTPBodyBytes))`.
Deletion uses an empty byte string. The sign-in challenge is fetched before
Apple authorization; its Base64 value is supplied as Apple's request nonce and
included in the exchange body. The backend must verify the identity-token nonce
against its own outstanding challenge and consume that challenge atomically.
Follow Apple's [App Attest validation requirements](https://developer.apple.com/documentation/devicecheck/validating-apps-that-connect-to-your-server)
and [Sign in with Apple nonce guidance](https://developer.apple.com/videos/play/wwdc2020/10173/).
The client never substitutes a locally invented user ID for server verification.

## Error and retry semantics

- 401: refresh the backend session once, then retry with a fresh assertion and
  the **same generation body and idempotency key**. A rejected refresh/retry
  invalidates only the session it belongs to, not a replacement login.
- 403: attestation rejected; no client bypass.
- 409: matching request already in flight; preserve its journal for retry.
- 402, or 429 with `X-Quota-Scope: window`: quota exhausted **before reservation**.
  The client may retire this attempt, allowing a new StoreKit proof after upgrade.
  A backend must not return this outcome for an already-consumed generation.
- Other 429: rate limited; optional integer `Retry-After` seconds.
- 5xx/transport failures: outcome may be ambiguous. Preserve the request.
- Invalid/malformed responses: unavailable; never fabricate an article.
- 202 for deletion is **not completion** and must not clear the client session.

The client journals each account's immutable generation payload/key in
this-device-only Keychain storage before sending. It survives relaunch and
changed targets/purchase proof. The journal is removed only after local article
storage succeeds, completed account deletion, or a confirmed pre-reservation
quota rejection. The backend must retain idempotency outcomes durably for the
account lifetime (or provide a reconciliation endpoint before expiry).
Two simultaneous requests are rejected locally rather than joining unrelated
payloads. Server-side atomic quota enforcement remains mandatory across devices.

Access tokens are memory-only. Keychain persistence contains the Apple subject
for credential-state checks, rotating backend refresh token, and App Attest key
ID. A relaunch restores expired/empty access credentials and silently refreshes
before the next protected operation. Apple identity tokens and authorization
codes are not persisted.

## Backend acceptance still required

Implement and test Apple JWKS/issuer/audience/expiry/nonce/subject validation;
authorization-code exchange and encrypted Apple refresh-token storage; token
rotation/replay detection; App Attest key/assertion/counter checks; StoreKit JWS
verification; atomic reserve/consume/release; durable idempotency; rate limiting;
revocation notifications; completed/idempotent account deletion and Apple token
revocation; production deployment and non-sensitive logging.

The in-app deletion confirmation explicitly keeps local learning and saved
articles. CloudKit/local-data erasure and the broader Settings flow remain later
plan work. Keep subscription cancellation separate and clearly explained.
Published privacy-policy/processor retention terms and staging/device acceptance
are external release blockers. Do not mark these as passing based on test doubles.
