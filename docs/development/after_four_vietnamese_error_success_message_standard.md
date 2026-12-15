# AFTER FOUR — Vietnamese Error and Success Message Architecture

**Document status:** ACTIVE
**Scope:** User-facing error, success, and existing notification content only

## Canonical catalogue

The only authoritative Vietnamese message definitions are the hierarchical YAML files under `backend/config/locales/vi/`. Each file has the `vi` root namespace and groups messages by business domain, then by `errors` or `success`. Shared meanings live under `common`; Rails validation and Devise use their framework-required namespaces in `framework.yml`.

Do not add manually maintained translations to Backend source, Web, Mobile, or `packages/contracts`. Stable error codes remain English machine identifiers.

## Backend

Rails defaults to locale `vi`. HTTP errors preserve the existing envelope, status, stable code, details, and field-error shape. The presentation renderer resolves the stable code against the domain catalogues and uses `common.errors.unknown_error` when no safe match exists. Caller prose and raw exceptions are never returned. Field errors resolve through `validation.errors`.

Persisted in-app, email, and push-notification copy must resolve through Rails I18n before it is stored or dispatched. Diagnostic exception details remain in protected logs.

## Web and Mobile

`backend/script/message_catalogues generate` reads `backend/config/locales/vi/**/*.yml` and deterministically generates `packages/contracts/src/generated/messages.vi.ts`. The generated module is shared by Web and Mobile and must not be edited manually.

The generated interface exports:

- `messages`, for typed nested access;
- `message(key, parameters)`, for typed interpolation;
- generated API-code and field-error maps used by the shared response decoders.

Backend-provided Vietnamese messages are displayed unchanged. Missing, English, or malformed backend messages resolve by stable code or to the safe Vietnamese fallback. Client-only validation and transport failures use the generated catalogue.

## Commands

From the repository root:

```bash
backend/script/message_catalogues generate
backend/script/message_catalogues verify
```

`verify` fails for invalid YAML, duplicate keys, an unexpected locale root, missing required keys, unresolved literal references, hardcoded presentation messages at audited seams, or stale generated TypeScript. Interpolation parameters are generated as TypeScript requirements, so incompatible calls fail type checking.

## Regression seams

Verification must cover all three public seams:

1. Rails request specs assert actual HTTP status, stable code, Vietnamese message, field errors, and safe unexpected-error behavior.
2. Playwright asserts rendered Web alerts, field errors, and existing success feedback.
3. Expo/Jest asserts rendered Mobile errors and existing success feedback; simulator/device acceptance is reported separately when unavailable.

Catalogue and freshness checks supplement these behavior tests; they do not replace them.

## Security and scope

Localization must not alter authentication, authorization, TOTP step-up, recovery, rate limits, session revocation, audit integrity, payment/refund rules, or other business behavior. Never expose raw exceptions, SQL, secrets, internal paths, Recovery Keys, or TOTP secrets.

Buttons, labels, headings, navigation, descriptions, loading/empty states, layout, styling, and interactions are outside this standard. A message change must not modify those elements.
