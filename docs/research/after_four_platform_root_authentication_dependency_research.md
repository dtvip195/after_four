# AFTER FOUR Platform Root Authentication Dependency Research

**Document status:** ACTIVE  
**Research state:** Active baseline  
**Document ID:** `AF-PLATFORM-ROOT-AUTH-RESEARCH-001`  
**Research date:** 2026-12-06  
**Repository baseline:** `8078afaa6dc244d655d04e5bb0e6018b45aa5489` on `development`  
**Scope:** Platform Root strong authentication, step-up authentication, session control, recovery/bootstrap, and request throttling

## Purpose and authority boundary

This note evaluates the authentication and abuse-control capabilities required by the Owner-authorized Platform Administration workstream. It uses the current repository and primary sources owned by the relevant standards bodies, framework authors, gem maintainers, and advisory publishers.

The business boundary is fixed: there is exactly one global Platform Root identity; Root is not an Organization-scoped User or Brand Owner; and Root authentication must not confer access to Brand business data. This research selects implementation tools and boundaries. It does not authorize production provisioning, production credentials, live recovery exercises, or deployment.

## Decision summary

| Capability | Decision | Dependency result |
|---|---|---|
| Root primary authentication and sensitive-operation step-up | Use WebAuthn with user verification required; require multiple registered factors and prefer non-backup-eligible roaming hardware security keys | Add `gem "webauthn", "~> 3.5.2"` |
| Password/TOTP MFA integration | Do not integrate `devise-two-factor` into Root authentication | Rejected for this boundary |
| TOTP fallback | Do not add TOTP for Root by default; keep `rotp` as a separately reviewable fallback only if a future policy explicitly requires it | No gem now |
| Root sessions | Extend the existing opaque, revocable server-session design through a distinct Platform principal/session boundary | No session gem |
| Sensitive-operation assurance | Persist short-lived, single-session, action-scoped WebAuthn assurance; fail closed if absent, expired, invalidated, or mismatched | Internal application/domain logic using `webauthn` verification |
| Endpoint throttling | Use Rails 8.1 controller `rate_limit` with a dedicated Redis-backed security limit store in deployed multi-process environments | No new rate-limit gem; use Rails and existing `redis` dependency |
| Root bootstrap | Controlled operator command mints one short-lived, single-use bootstrap grant; the browser completes exact-origin WebAuthn enrollment; bootstrap becomes unavailable after activation | Internal workflow; no default password or public registration |
| Emergency recovery | Prefer a still-bound hardware factor; otherwise require an offline saved recovery code plus independent dual-control operational approval, delay, notification, revocation, and audit | Internal workflow plus operational custody; no email-only reset |

## Verified repository baseline

The repository declares Ruby `3.4.13`, Rails `8.1.4.1`, Devise `5.0.4`, Pundit `2.5.2`, and Redis `~> 6.1.1` in `backend/Gemfile`; the lockfile resolves the same Ruby, Rails, and Devise versions. The current Identity implementation already provides:

- Organization-scoped `UserRecord` authentication through Devise's password primitives;
- opaque server-side authentication sessions whose cookie contains a public session UUID and independently random secret;
- PostgreSQL verification of session-secret and CSRF-token digests;
- idle and absolute expiry, current-session revocation, and all-session revocation;
- private issuance of `TrustedAuthorizationContext` after server-side session verification; and
- persisted `session_mfa_assurances` that consumers can evaluate by User, session, Organization, action, scope, and expiry.

The existing implementation does **not** provide a factor-enrollment/verification producer for those assurances, a Platform Root principal, platform sessions, public session inventory/revoke-by-ID, Root bootstrap/recovery, or authentication audit production. The architecture record already specifies opaque server-side sessions and phishing-resistant-factor preference, but [ADR-0006](../architecture/adr/0006-authentication-session-topology.md) remains proposed and is Organization-User oriented.

This matters because `UserRecord` requires `organization_id`, and the trusted context carries `user_id`, `organization_id`, and `session_id`. Making Root a `UserRecord`, adding a `root` boolean, or issuing Root an Organization `TrustedAuthorizationContext` would violate both the new authorization and the established tenancy design.

## WebAuthn selection

### Why WebAuthn

WebAuthn binds public-key credentials to a relying-party identifier and verified origin. NIST identifies WebAuthn/FIDO2 as phishing-resistant through verifier-name binding, while manually entered OTP outputs are not phishing-resistant ([NIST SP 800-63B, phishing resistance](https://pages.nist.gov/800-63-4/sp800-63b.html#phishres)). The W3C verification procedure requires challenge, origin, RP ID hash, signature, and user-verification checks when user verification is required ([WebAuthn Level 3](https://www.w3.org/TR/webauthn-3/)).

The `webauthn` gem implements the server-side registration and authentication cryptographic ceremonies rather than inventing protocol parsing or signature verification in AFTER FOUR ([maintainer README](https://github.com/cedarcode/webauthn-ruby/blob/master/README.md)). Version `3.5.2` was published on 2026-12-02 under the MIT license, requires Ruby `>= 2.5`, and therefore supports the repository's Ruby 3.4.13 runtime ([RubyGems 3.5.2 metadata](https://rubygems.org/gems/webauthn/versions/3.5.2)). It has no Rails or Devise runtime dependency, so it does not replace the application's session or authorization design.

### Security floor and constraint

The constraint must start at `3.5.2`, not `3.5.0` or `3.5.1`:

- versions before the fixed releases allowed unauthenticated WebAuthn CBOR input to reach unsafe regular-expression construction through the earlier `cbor` dependency; the 3.5 line is fixed in `3.5.1` and later ([maintainer advisory GHSA-g35w-vq7x-8qcv](https://github.com/cedarcode/webauthn-ruby/security/advisories/GHSA-g35w-vq7x-8qcv)); and
- `3.5.0` and `3.5.1` can perform substring matching when an allowed-origin setting is accidentally supplied as a String; the 3.5 line is fixed in `3.5.2` ([maintainer advisory GHSA-97v8-p42x-qfhv](https://github.com/cedarcode/webauthn-ruby/security/advisories/GHSA-97v8-p42x-qfhv)).

Even on `3.5.2`, configure `allowed_origins` and any `allowed_top_origins` as arrays of exact HTTPS origins, keep the RP ID explicit, keep cross-origin verification disabled unless a separately reviewed embedded flow needs it, and test scheme/host/port mismatch denial.

### Footprint and operational trade-off

RubyGems metadata for `3.5.2` declares seven runtime dependencies: `android_key_attestation`, `bindata`, `cbor`, `cose`, `openssl`, `safety_net_attestation`, and `tpm-key_attestation`. That is a meaningful cryptographic/attestation footprint, but it is materially safer and more maintainable than an internal WebAuthn parser and verifier. The fixed line requires `cbor ~> 0.6.2.2` and `cose ~> 1.4`, which is significant because those versions carry the CBOR advisory remediation. The exact resolved versions must be inspected in `Gemfile.lock` and pass the updated advisory audit after adoption.

Use the library behind an Identity/Platform Infrastructure adapter. Domain and Application code should traffic in challenge IDs, credential evidence, authenticator policy, and assurance results, not gem classes. This is a demonstrated seam because cryptographic protocol handling is infrastructure while factor policy and step-up requirements are business/security rules.

### Root authenticator policy

Recommended safe default:

1. Require `userVerification: "required"` for every Root registration and assertion.
2. Complete Root bootstrap only after registering at least two WebAuthn credentials.
3. Require at least one non-backup-eligible, cross-platform credential and operationally enroll it as a roaming hardware security key; prefer two independently stored hardware keys.
4. Record credential ID, public key, sign count, transports, AAGUID when supplied, backup-eligibility/state flags, creation/use/revocation times, and a safe label. Never store a private key.
5. Treat sign-count regression or backup-state change as an anomaly requiring audit and policy evaluation, not as the only proof of compromise; syncable credentials do not always provide a globally monotonic counter. The W3C model explicitly defines backup eligibility/state and sign-count handling ([WebAuthn Level 3 authenticator data](https://www.w3.org/TR/webauthn-3/#sctn-authenticator-data)).
6. Allow a syncable passkey for convenience only if the versioned Root policy permits it; it must not be the only enrolled or recovery-capable factor.
7. Use no attestation requirement by default unless AFTER FOUR also selects and operates a trustworthy metadata/attestation validation policy. `cross-platform` attachment and a non-backup flag are useful evidence but are not a manufacturer guarantee.

## Devise and TOTP alternatives

### `devise-two-factor` — compatible but rejected here

`devise-two-factor` 6.4.1 is actively maintained, MIT-licensed, supports Active Support/Railties `>= 7.2, < 8.2`, Devise `>= 4, < 6`, and therefore resolves against Rails 8.1 and Devise 5 ([RubyGems 6.4.1](https://rubygems.org/gems/devise-two-factor/versions/6.4.1), [maintainer changelog](https://github.com/devise-two-factor/devise-two-factor/blob/main/CHANGELOG.md)). It is nevertheless the wrong integration for Platform Root:

- the generator changes the Devise model/Warden strategy and instructs applications to replace `database_authenticatable` with `two_factor_authenticatable` ([maintainer README](https://github.com/devise-two-factor/devise-two-factor/blob/main/README.md));
- AFTER FOUR deliberately uses Devise password primitives behind `DeviseCredentialAuthenticator`, a PostgreSQL authentication authority, and its own opaque sessions rather than Devise/Warden browser sessions;
- Root must not be the Organization-scoped Devise User model the extension expects; and
- TOTP is a shared-secret, manually entered factor and is not phishing-resistant.

The gem also has an application-level brute-force advisory with no library patch because throttling is left to each integrating application ([maintainer advisory GHSA-chcr-x7hc-8fp8](https://github.com/devise-two-factor/devise-two-factor/security/advisories/GHSA-chcr-x7hc-8fp8)). That does not make every controlled use unsafe, but it reinforces that this extension does not supply the complete Root control plane.

### `rotp` — viable fallback primitive, not selected for Root

`rotp` 6.4.0 is an MIT-licensed RFC 4226/6238 implementation with no runtime dependencies, released on 2026-10-29; its maintained API supports replay prevention by persisting the last accepted timestep ([maintainer README](https://github.com/mdp/rotp), [RubyGems versions](https://rubygems.org/gems/rotp/versions)). Version 6.3.0 and later is beyond the historical file-permission advisory affecting 6.2.1/6.2.2 ([maintainer advisory GHSA-x2h8-qmj4-g62f](https://github.com/mdp/rotp/security/advisories/GHSA-x2h8-qmj4-g62f)).

Do not add it for Root now. WebAuthn covers the approved phishing-resistant path without a recoverable server-held OTP seed. If a later, explicit fallback policy requires TOTP for less-privileged identities, use `rotp` directly behind an Infrastructure adapter; encrypt the seed with managed keys, consume timesteps atomically, rate-limit attempts, redact codes/seeds, and never let TOTP satisfy a hardware-key-required Root operation.

## Session and step-up design

### Keep Platform authority separate

Create a distinct Platform-authentication principal and trusted platform authorization context. Reuse the proven *mechanics* of random opaque secrets, one-way verifiers, CSRF binding, server expiry, and immediate revocation, but do not reuse Organization identity fields or issue Root an Organization `TrustedAuthorizationContext`.

A dedicated Platform session persistence model is clearer than a polymorphic foreign key retrofitted into `authentication_sessions`: it preserves the existing `users` foreign key and Organization invariants and ensures Root session lookup cannot accidentally flow into business authorization readers. Cross-context consumers receive only explicit Platform Administration contracts.

Recommended Root session defaults are a 15-minute idle timeout and 8-hour absolute lifetime, both versioned configuration. Reauthentication may refresh policy freshness but must not silently turn an expired session into an unbounded session. Expose session inventory and revoke-one/revoke-all workflows; credential removal, recovery, compromise, suspension, or bootstrap re-execution must invalidate all Root sessions and outstanding challenges/assurances.

NIST treats session strength as part of authentication strength and requires bounded overall and inactivity reauthentication policies; OWASP recommends reauthentication and token rotation for sensitive features ([NIST session guidance](https://pages.nist.gov/800-63-4/sp800-63b.html#session-mgmt), [OWASP Authentication Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html#require-reauthentication-for-sensitive-features)).

### Challenges and assurance

- Generate a high-entropy server challenge for each registration or assertion; persist a digest or server-side nonce record with purpose, Platform Root ID, session ID where applicable, exact origin/RP policy version, expiry, and consumed time.
- Make challenge consumption atomic and single-use. A failed or replayed ceremony never creates assurance.
- On verified step-up, create a short-lived assurance bound to the exact Platform session, factor credential, action code, and optional target/scope. Five minutes is the recommended initial freshness window for high-risk mutations.
- Require a new assertion for factor enrollment/removal, recovery changes, all-session revocation, Brand closure, Owner suspension/removal, support-access activation, security-policy change, and Root recovery/bootstrap operations.
- Invalidate assurance on session rotation/revocation, factor removal, policy-version change, or recovery.
- Do not treat frontend route presence, a recent ordinary page load, IP address, or a generic `admin?` predicate as assurance.

## Rate limiting and abuse resistance

Rails 8.1 has a controller-level `rate_limit` facility that raises a 429 response when the limit is exceeded, permits custom keys/scopes/responses, and uses an `ActiveSupport::Cache` store ([Rails API](https://api.rubyonrails.org/classes/ActionController/RateLimiting/ClassMethods.html), [Rails Security Guide](https://guides.rubyonrails.org/security.html#brute-forcing-accounts)). AFTER FOUR already depends on the Redis client needed by `RedisCacheStore`; adding `rack-attack` would duplicate an established framework capability without a demonstrated middleware-wide need.

Implementation rules:

- Use a dedicated security/rate-limit Redis store or at least a dedicated namespace and credentials; never use authorization data from a cache as the source of truth.
- Apply separate short-burst and sustained limits to bootstrap, login assertion option/verification, step-up, recovery, invitation acceptance, and support-access activation endpoints.
- Key unauthenticated limits by a privacy-reviewed network/client signal plus coarse flow identifier; after identity resolution, add per-principal and per-credential limits. Do not rely only on source IP.
- Return the existing `rate_limited` error contract and `Retry-After`; keep responses generic to avoid Root or account enumeration.
- Count failures atomically and do not reset the security counter merely because a new challenge was issued.
- Treat cache unavailability fail-closed for Root authentication and recovery unless a separately approved bounded local fallback exists. Silent unlimited authentication is not acceptable.
- Select numeric thresholds only after a capacity/abuse test through the real proxy topology; keep them versioned configuration rather than hard-coded domain facts.

## Controlled bootstrap

1. A migration creates the singleton Platform Root identity/factor/session structures but creates no credential, default password, active Root, or public registration path.
2. A local operator command available only through the deployment control plane refuses to run if an active or pending Root/bootstrap grant already exists. It creates one inactive Root record if absent and mints a cryptographically random, short-lived, single-use bootstrap grant whose raw value is printed once; only a verifier digest is stored.
3. The exact-origin browser bootstrap endpoint is useful only while that grant exists. It is rate-limited, does not reveal whether Root exists, and permits only WebAuthn registration—not Platform operations.
4. The bootstrap ceremony atomically consumes its challenge/grant, registers the required credentials, activates Root, records immutable audit evidence, and revokes every other pending bootstrap artifact.
5. Subsequent command execution fails closed. Resetting bootstrap requires the emergency-recovery procedure, not deleting the Root or toggling a boolean.

This keeps browser WebAuthn support while avoiding a standing registration endpoint or hard-coded secret.

## Recovery and emergency access

Normal recovery is factor replacement while at least one bound WebAuthn factor remains: authenticate with that factor, perform step-up, register the replacement, notify through all configured channels, and preserve the old factor's revoked history.

Complete factor loss uses a deliberately slower emergency process:

- a pre-generated offline saved recovery code of at least 128 random bits, stored only as a strong one-way digest and consumed once;
- independent approval by two predesignated recovery custodians through the deployment/operations control plane; custodians do not become Root and cannot use Platform Administration;
- a time delay and notifications to every pre-established Root notification channel;
- a narrowly scoped operator command that mints a short-lived recovery enrollment grant only after both approvals and the offline code are verified;
- mandatory enrollment of replacement WebAuthn factors before Root is active again;
- revocation of every prior Root session, assurance, factor, bootstrap/recovery challenge, and unused recovery material; and
- immutable audit events for request, approvals, delay, activation, denial, cancellation, factor replacement, and notifications.

NIST recognizes saved recovery codes, issued recovery codes, recovery contacts, and repeated identity proofing, requires single-use hashed saved codes, and requires two different recovery methods for AAL2 recovery ([NIST account recovery](https://pages.nist.gov/800-63-4/sp800-63b.html#account-recovery)). The proposed offline code plus independent custodial/operational approval is a conservative application-specific design. Production activation remains blocked until real custodians, channels, secret custody, notification ownership, delay, and incident-response procedures are assigned and exercised.

Email or SMS alone must not recover Root. An ordinary Organization Owner, Manager, Staff member, database row edit, or possession of an old session must not satisfy recovery.

## Audit and verification requirements

Audit at minimum: bootstrap request/activation/denial; factor registration/use/removal/revocation; sign-counter or backup-state anomaly; authentication and step-up success/failure/denial; session issuance/list/revoke/expiry; rate-limit denial; recovery request/approval/cancellation/completion; notification outcome; and security-policy version change. Store safe actor/target/session/factor references, action, outcome, policy version, occurred time, request/correlation ID, and reason category. Never store challenges, raw credentials, cookies, recovery codes, private keys, biometric material, or unrestricted WebAuthn payloads.

Required tests include:

- exact RP ID and origin success plus scheme/host/port/cross-origin denial;
- challenge expiry, wrong-purpose use, replay, and concurrent double-consumption;
- required user verification and unregistered/revoked credential denial;
- multiple factors and required non-backup hardware-key policy;
- Root session expiry, rotation, revoke-one/revoke-all, and stale-assurance denial;
- step-up action/session/target mismatch and expiry;
- bootstrap singleton, no-default-secret, single-use, and post-activation denial;
- recovery dual control, delay, one-time code, notifications, and total invalidation;
- generic errors, endpoint rate limits, cache-outage behavior, and audit completeness; and
- negative proof that Platform Root context cannot authorize Organization/POS/commercial data access.

## Maintenance and advisory result

| Candidate | Evaluated release | License | Activity/compatibility | Security conclusion |
|---|---:|---|---|---|
| `webauthn` | 3.5.2 (2026-12-02) | MIT | Current; Ruby `>= 2.5`; no Rails/Devise runtime dependency | Selected; minimum 3.5.2 because it fixes both December 2026 advisories |
| `devise-two-factor` | 6.4.1 (2026-09-03) | MIT | Current; supports Rails 8.1 and Devise 5 | Rejected for Root architecture and phishing resistance; brute-force control remains application-owned |
| `rotp` | 6.4.0 (2026-10-29) | MIT | Current; Ruby `>= 2.3`; no runtime dependencies | Technically suitable TOTP primitive, but not selected for Root |
| Rails `rate_limit` | Rails 8.1.4.1 | MIT | Already installed | Selected; requires a real shared store and explicit outage policy |

The current, pre-adoption backend lockfile was checked on 2026-12-06 with Ruby 3.4.13 and `bundle exec bundler-audit check --update`. It used ruby-advisory-db commit `254155b09d7c1257dea60a9b4e7dbc108a95e732` (1,427 advisories, database updated 2026-12-04) and reported `No vulnerabilities found`. This result does not cover `webauthn` until Bundler resolves it into the lockfile. After adoption, repeat the updated audit and inspect the complete transitive diff; any unresolved advisory blocks acceptance.

## Final recommendation

Adopt `webauthn ~> 3.5.2` as the only new authentication dependency. Keep Root as a distinct Platform principal with distinct opaque sessions and trusted context. Use multiple user-verifying WebAuthn credentials, require non-backup roaming hardware-key coverage, bind short-lived step-up assurance to the exact Platform session and action, and use Rails' existing rate limiter with a dedicated shared store. Do not add `devise-two-factor`, `rotp`, Rack::Attack, JWT, or a generic administrator bypass for this workstream.
