# ADR-0024: Native mobile opaque-session adapter

**Document status:** CANONICAL

**Decision status:** Accepted

**Date:** 2026-12-14

**Authority:** Owner authorization in the Native Mobile Application Development initiative

## Context

AFTER FOUR's browser client authenticates with an opaque, revocable, server-side Session credential in an `HttpOnly`, same-origin cookie. Unsafe browser requests require both same-origin evidence and a Session-bound CSRF token. A React Native process does not have the browser's protected cookie jar or same-origin execution model, and putting the browser cookie into ordinary application storage would weaken the existing boundary.

The alternatives evaluated were:

1. reproduce cookie behavior with a native cookie manager; or
2. add a native transport adapter over the same server-side opaque Session authority.

The first option would add a second cookie implementation, require native cookie persistence review, and retain browser CSRF machinery without a browser origin. JWTs were rejected because they would create a second authority and revocation model for convenience rather than a demonstrated domain requirement.

## Decision

1. Mobile uses dedicated `POST`, `GET`, and `DELETE /api/v1/mobile/session` endpoints.
2. Password authentication issues the existing opaque Session credential as a Bearer token. It does not issue a JWT, refresh token, device secret, or long-lived offline credential.
3. The server continues to persist only the existing secret verifier digest. The raw credential is returned once over the no-store response and is never logged or returned by hydration.
4. The mobile client stores only the credential and minimum Session identity evidence in `expo-secure-store`, backed by iOS Keychain or Android Keystore facilities. It does not store credentials in AsyncStorage.
5. Authenticated Bearer requests use the existing Session store, expiry, revocation, account-state, security-version, Branch, capability, MFA, and action-step-up checks.
6. Same-origin and CSRF checks are bypassed only after successful Bearer authentication. Cookie requests retain their existing origin and CSRF requirements. A present but malformed `Authorization` header fails closed and never falls back to a valid cookie.
7. Login failure handling and rate limiting are shared between browser and mobile controllers so neither surface becomes a weaker password boundary.
8. Mobile hydration uses a non-renewing Session validation authority, then verifies the Session ID, User ID, and Organization ID against the encrypted local evidence. It does not update `last_seen_at`, idle expiry, lock version, or other server renewal evidence. A mismatch clears the local credential. A successful cold-process hydration restores the application in `locked`, never `authenticated`; server validity is necessary to retain the credential but is not proof of current operator presence.
9. The POS UI locks after two minutes without foreground interaction. Locking retains the server Session but removes application access until password reauthentication issues a replacement credential. Process termination, missing process-local lifecycle evidence, or application restart is fail-closed and requires the same reauthentication.
10. Reauthentication verifies the same User and Organization, revokes the previous credential, and only then replaces secure local evidence. If revocation outcome is unknown, the new credential is revoked best-effort and the old evidence remains fail-closed for authoritative hydration.
11. Logout attempts server revocation and always removes local access. If the network makes revocation unconfirmable, the UI says so; it never reports confirmed server revocation.
12. Platform Root endpoints, credentials, routes, and UI are absent from the mobile application. A business Session cannot authenticate the separate Platform Root session surface.
13. Mobile command recovery begins only after the locked cold Session is reauthenticated and an authorized Branch is established. Reconciliation uses the authenticated User/Organization plus Branch scope and never renews a Session or bypasses the two-minute POS lock.

## Credential transport compatibility

Browser cookies and mobile Bearer headers intentionally transport the same underlying opaque Session credential shape and verifier authority. They are not interchangeable fallback mechanisms: an absent `Authorization` header permits the established browser-cookie path, while any present invalid, blank, unsupported, malformed, expired, or revoked header fails closed without consulting the cookie. Successful Bearer authentication alone bypasses browser Origin/CSRF checks. This compatibility avoids a second credential/revocation model; it also means disclosure of either raw credential compromises that Session until expiry or revocation, so both transports retain TLS, redaction, rotation and server-side revocation requirements.

## Passkey and privileged-session boundary

Owner and Branch Manager POS authorization requires existing WebAuthn MFA evidence, and sensitive actions additionally require action-bound step-up. The current ceremonies are browser-origin/RP-bound. The repository has no approved iOS Associated Domains, Android Digital Asset Links, Credential Manager/AuthenticationServices bridge, or maintained Expo integration that can prove the existing RP ceremony in native code.

The mobile application therefore supports ordinary Staff password Sessions and fails closed for Owner/Manager or sensitive operations that require missing WebAuthn evidence. It does not invent a custom passkey protocol, embed a browser cookie workaround, or downgrade the server policy. Native passkey support requires a separate security review with real domain association and device evidence.

## Security consequences

- A stolen live Bearer credential has the authority of its corresponding Session. TLS, secure storage, log redaction, short idle expiry, absolute expiry, account revocation, and server capability checks remain mandatory.
- The token is not device-bound. Device binding or attestation would be a distinct security decision, not an implied property of Keychain/Keystore storage.
- Secure-store unavailability blocks access; the client does not fall back to plaintext persistence.
- Mobile has no offline financial authorization. Losing connectivity can make a mutation outcome unknown but never successful by assumption.
- Cold hydration cannot unlock POS access. The operator must reauthenticate after every new application process even when the stored server Session remains valid.
- The existing web cookie contract remains compatible and unchanged.

## Verification references

- [`IdentitySessionAuthentication`](../../../backend/app/controllers/concerns/identity_session_authentication.rb)
- [Mobile Session controller](../../../backend/app/controllers/api/v1/mobile/sessions_controller.rb)
- [Mobile Session request tests](../../../backend/spec/requests/mobile_identity_sessions_spec.rb)
- [Mobile secure Session store](../../../apps/mobile/src/infrastructure/auth/secure-session-store.ts)
- [Mobile Session state and lifecycle](../../../apps/mobile/src/features/auth/session-context.tsx)
- [Mobile API and security contract](../after_four_mobile_api_and_security.md)
- [Mobile command recovery](../after_four_mobile_command_recovery.md)
