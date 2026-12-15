# AFTER FOUR Root Authentication and Recovery Research

**Document status:** ACTIVE
**Research status:** Engineering research for the 2026-12-14 Owner-authorized authentication and Brand rework
**Scope:** Platform Root PIN, TOTP, persistent recovery credentials, sessions, throttling, and Windows physical recovery
**Production status:** Not production authorization

## Requirement and threat boundary

The approved daily Root ceremony is `Root Account + Root PIN + TOTP`. The PIN is an eight-or-more-digit memorized secret, TOTP is a six-digit 30-second RFC 6238 factor, and the two recovery credentials are independently generated persistent bearer secrets with non-interchangeable purposes. The design must resist online guessing, database-only disclosure, TOTP replay, concurrent ceremony reuse, session theft, accidental logging, and cross-purpose recovery-key use. A fully compromised application process or Windows host can still access live encryption/HMAC keys; host hardening, least-privilege service identity, backup protection, monitoring, and incident response remain necessary controls.

## Primary-source findings

- [NIST SP 800-63B-4](https://pages.nist.gov/800-63-4/sp800-63b.html) requires OTP secrets to be strongly protected, a valid OTP to be accepted only once, failed authentication attempts to be rate limited, significant authenticator lifecycle events to be recorded, and recovery to trigger an independent notification. Its saved-recovery-code profile calls for at least 64 random bits, hashed storage, throttled verification, and one-time replacement after use.
- The Owner-approved persistent reusable recovery credentials deliberately differ from NIST's saved-recovery-code replacement rule. The compensating controls are at least 160 random bits per credential, independent generation and verifier keys, purpose-bound endpoints and verifier inputs, constant-time comparison, online throttling/lock state, session revocation, audit, notification, and an explicit compromise-only rotation procedure.
- [RFC 6238](https://www.rfc-editor.org/rfc/rfc6238.html) specifies a unique random secret per prover, a default 30-second time step, a narrow validation window, and one-time acceptance of an OTP within its valid window. Persisting and atomically advancing the last-consumed time step is therefore required for replay and concurrent-use prevention.
- The [OWASP Authentication Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html), [Forgot Password Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Forgot_Password_Cheat_Sheet.html), [Multifactor Authentication Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Multifactor_Authentication_Cheat_Sheet.html), and [Session Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html) support uniform failure responses, throttling, reauthentication after recovery, invalidating existing sessions after credential changes, independent notification, high-entropy opaque session verifiers, and not storing raw session secrets.
- The [OWASP Authorization Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html) and [IDOR Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Insecure_Direct_Object_Reference_Prevention_Cheat_Sheet.html) support deny-by-default, per-request object authorization, server-derived tenancy scope, and querying through the authorized resource set rather than trusting request identifiers.
- [OWASP ASVS 5.0.0](https://asvs.owasp.org/) is the current stable verification baseline for authentication, session management, and access-control controls. AFTER FOUR uses it as a verification checklist, not as a claim of certification.
- [Rails Active Record Encryption](https://guides.rubyonrails.org/active_record_encryption.html) provides authenticated AES-256-GCM application encryption and key rotation support. Non-deterministic encryption is appropriate for the TOTP seed because it is never queried by value.
- Rails' `has_secure_password` uses bcrypt and the repository already carries bcrypt through Devise. The Root PIN will use bcrypt with a separate server-side pepper. `ruby-argon2` is active and current, but it adds a native extension; its Windows 11 build and service-runtime compatibility have not been proven in this repository. Argon2id remains the preferred future KDF after a Windows proof rather than being introduced speculatively.
- [`rotp`](https://rubygems.org/gems/rotp) is a focused RFC 4226/6238 implementation. Its verification interface returns the matched time step and supports an `after` value, which fits persisted replay prevention.
- [`rqrcode`](https://github.com/whomwah/rqrcode) is a focused QR encoder. It will render the server-created `otpauth://` provisioning value without introducing another frontend runtime library.
- Rails 8 controller `rate_limit` and the repository's `Platform::SecurityRateLimitStore` already cover endpoint throttling. Adding `rack-attack` would duplicate an existing capability and was rejected.
- Microsoft documents that Windows services run in a specific security context and that LocalSystem has broad local authority ([service accounts](https://learn.microsoft.com/windows/win32/services/service-user-accounts), [service security](https://learn.microsoft.com/windows/win32/services/service-security-and-access-rights)). Windows Administrator or LocalSystem possession is therefore not treated as proof of Platform Root identity.

## Selected design

### PIN

- Canonical form is 8 to 32 decimal digits.
- Reject sequential, repeated, account-derived, and curated common values.
- Store only a bcrypt digest of a purpose-bound `PIN + server pepper` input.
- Compare through bcrypt and return a uniform authentication failure.
- Maintain persisted failure count/lock time on the singleton Root in addition to per-IP Rails throttles.

The pepper improves the database-only compromise case. It does not protect a compromised application process or host, where both digest and pepper are accessible.

### TOTP

- Generate a 160-bit secret with `ROTP::Base32.random`.
- Store it only in a non-deterministically encrypted column.
- Use SHA-1, six digits, a 30-second period, and issuer `AFTER FOUR`, matching Google Authenticator's interoperable baseline.
- Accept current and at most one previous step for entry delay.
- Under a row lock, require the matched step to be greater than `totp_last_consumed_step`, then advance that value in the same transaction that creates the Root session or confirms enrollment.
- Never place the secret, provisioning URI, PIN, TOTP, or recovery credentials in logs, audit metadata, URLs, or persisted frontend storage.

### Recovery credentials

- Generate the PIN Reset Key and TOTP Recovery Key independently from 20 random bytes each.
- Encode with an explicit purpose prefix, grouped human-readable payload, and checksum for typo detection.
- Store only `HMAC-SHA-256(separate purpose key, version || purpose || root_id || canonical credential)`.
- Use two separately configured verifier keys so compromise or misuse of one verifier domain cannot satisfy the other.
- Keep one active credential of each purpose. Normal successful use does not consume or rotate it.
- PIN reset revokes all Root sessions and pending ceremonies but preserves the TOTP seed and TOTP recovery credential.
- TOTP recovery stages a new encrypted seed, activates it only after a valid confirmation code, revokes sessions, and preserves the PIN and PIN Reset Key.
- Compromise response is a separately authenticated rotation command; loss of both applicable factors is an operational incident, not an unauthenticated bypass.

### Sessions and notification

- Retain opaque split session credentials with random secret and CSRF verifiers; store only their digests.
- Rotate session state on every login and revoke all sessions after either recovery ceremony.
- Record bootstrap, enrollment, login, failure/lock, replay, recovery, rotation, and revocation events without secret material.
- Publish a security notification for successful recovery and material rotation. Delivery failure is observable but does not roll back a completed credential security transaction.

## Physical Windows recovery boundary

The safe physical path is a local-only Rails runner/task that calls the same PIN-reset Application use case and requires the normal PIN Reset Key. It must:

1. refuse non-local/network input and never expose an HTTP endpoint;
2. run under the installed application service identity or a narrowly delegated recovery identity, not treat Administrator membership as Root proof;
3. require an explicit Root identifier, PIN Reset Key, new PIN, reason, and operator reference;
4. use the same verifier, policy, transaction, session revocation, audit, and notification logic as online PIN reset;
5. avoid direct SQL edits and avoid printing secrets.

The repository can implement the task and automated contract tests. Production ACLs, Windows service identity, console access policy, log forwarding, notification delivery, and a witnessed drill remain operational acceptance items.

## Dependency record

| Capability | Selection | Constraint | License / maintenance | Alternatives | Decision |
|---|---|---|---|---|---|
| RFC 6238 | `rotp` | `~> 6.4` | MIT; current 2026 release; very small dependency footprint | Custom HOTP/TOTP, Devise OTP extensions | Select. Custom cryptography is rejected; a Devise extension is disproportionate for the singleton Root. |
| QR encoding | `rqrcode` | `~> 3.0` | MIT; maintained focused encoder | Frontend QR dependency, handwritten SVG | Select. Keeps provisioning output server-controlled and avoids another frontend runtime dependency. |
| PIN KDF | Existing bcrypt via Devise | repository-locked | Existing transitive dependency with Windows support already exercised by ordinary authentication | `argon2`, PBKDF2 | Retain for this slice with pepper and stronger online controls. Argon2id is deferred pending Windows proof. |
| Endpoint throttling | Rails `rate_limit` + existing security store | Rails 8.1.4.1 | Framework capability already in use | `rack-attack` | Retain; additional middleware would duplicate state and policy. |
| TOTP encryption | Rails Active Record Encryption | Rails 8.1.4.1 | Framework capability | Lockbox, custom MessageEncryptor | Retain; no new gem and authenticated non-deterministic encryption. |

## Remaining risks and required operations

- TOTP is phishable and is not equivalent to WebAuthn phishing resistance; this is an explicit Owner policy trade-off.
- An eight-digit numeric PIN has a small offline search space. The pepper protects database-only disclosure, but a combined database/application-key compromise defeats that benefit.
- Persistent reusable recovery credentials diverge from NIST's normal one-time saved-code lifecycle. Custody, phishing resistance, compromise detection, and prompt revocation are essential.
- Application-level encryption does not protect against a compromised live Rails process or Windows host.
- Production needs separately managed encryption, PIN-pepper, and two recovery-verifier keys, rotation/runbook ownership, clock synchronization monitoring, notification delivery, and Windows ACL proof.
