# AFTER FOUR Platform Root Development Single-Factor Policy

**Document status:** ACTIVE
**Policy scope:** DEVELOPMENT EXCEPTION
**Policy version:** `root-webauthn-dev-single-factor-v1`  
**Date:** 2026-12-07  
**Production authority:** None

## Purpose and boundary

This policy exists only to complete and use Platform Root bootstrap in the local Development environment. It does not amend or supersede ADR-0020 or canonical `root-webauthn-v1`.

The policy is selectable only when all three facts hold:

- `PLATFORM_ROOT_DEV_SINGLE_FACTOR_ENABLED=true`;
- `Rails.env == "development"`; and
- the connected database name is exactly `after_four_development`.

Application boot fails closed if the flag is true in Production, staging, test, another Development database, or any other environment. The selection comes only from process configuration and the connected database; HTTP input, frontend state and request headers cannot select it. With the flag absent or false, every environment uses canonical `root-webauthn-v1`.

## Policy

One active WebAuthn credential is sufficient for Development activation and continued authentication. User verification, exact RP ID and origin, signed challenge verification, expiration, credential status, sign counter handling, single-use ceremony consumption and replay protection remain mandatory. Platform credentials and backup-eligible credentials are permitted. Password-only, TOTP and token-only activation are prohibited.

The exception does not delete, revoke or recreate additional credentials. A successful assertion necessarily updates the asserted credential's operational `sign_count` and `last_used_at` evidence; identity, key, attachment, backup, transport, nickname, revocation and historical audit data remain intact.

## Existing-credential bootstrap

For a valid `bootstrap_resume` token, the status response declares whether existing-credential assertion is available. The browser then requests a `bootstrap_assertion` ceremony restricted to persisted active credential IDs. Verification binds Root UUID, resume-token purpose and generation, this policy version, challenge and ceremony. A valid fresh assertion activates the existing singleton Root atomically and generates exactly two recovery materials; it does not create Factor 5 or a Root session.

Normal sign-in re-evaluates the selected runtime factor policy. Therefore a Root activated under the Development exception cannot authenticate when the process selects canonical policy unless its current factor set independently satisfies canonical `root-webauthn-v1`.

## Enabling locally

Migration `20261207002000` must be applied before enabling the flag. Then start the backend with:

```bash
PLATFORM_ROOT_DEV_SINGLE_FACTOR_ENABLED=true docker compose up backend
```

Never enable the flag in a shared, staging or Production deployment. Never copy a Development database into another environment as an activation mechanism.

## Verification

Disposable-database tests cover the environment selector, canonical-policy preservation, four-credential pending Root, fresh assertion activation, invalid challenge/origin/RP ID/UV, expiry, replay, wrong policy binding, recovery generation and absence of pre-activation sessions. Owner-operated token delivery remains a separate explicitly authorized ceremony.
