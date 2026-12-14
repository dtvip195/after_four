# AFTER FOUR mobile development, release and acceptance

**Document status:** ACTIVE

**Release state:** Development configuration prepared; no external build, signing, update or store action executed

**Last reviewed:** 2026-12-14 (Asia/Tokyo)

## 1. Prerequisites

- Node 24 (the verified local Node 25 binary is incompatible with the current Expo toolchain).
- npm and the committed `apps/mobile/package-lock.json`.
- Rails API with the authentication and runtime process roles reachable from the device.
- Android Studio/emulator for Android; full Xcode for iOS. Command Line Tools alone cannot build iOS.
- A development build. Expo Go is not the acceptance runtime.

The repository does not contain credentials. Create `apps/mobile/.env` from `.env.example` and set:

```dotenv
# iOS Simulator
EXPO_PUBLIC_API_URL=http://127.0.0.1:3000

# Android Emulator usually needs the host alias instead
# EXPO_PUBLIC_API_URL=http://10.0.2.2:3000

# Optional public convenience identifier
EXPO_PUBLIC_ORGANIZATION_ID=
```

Physical devices should use an HTTPS development origin reachable from the device. Do not expose Rails directly to a public network or disable TLS verification.

## 2. Install and verify

From `apps/mobile`:

```bash
npm install
npm run typecheck
npm run lint
npm test
npx expo config --type public
npx @expo/agent-cli status
```

The official Expo agent manages CNG development builds. Do not commit generated `ios/` or `android/` directories:

```bash
# Requires full Xcode and an available simulator.
npx @expo/agent-cli dev --ios --detach --wait-ready

# Requires Android SDK and an available emulator/device.
npx @expo/agent-cli dev --android --detach --wait-ready
```

`expo-secure-store`, `expo-sqlite`, camera, printing, updates and dev-client changes require rebuilding/reinstalling the development client. Starting Metro alone cannot add a native module to an old binary.

## 3. Controlled backend

Use only disposable/test data. The app expects the existing split routing:

- the authentication process handles mobile Session creation;
- the runtime process handles Session hydration/revocation and business APIs; and
- both are presented through the configured application origin.

The backend must have an active Staff User, effective employee link/Branch assignment, Staff role assignment, published Branch menu and the relevant POS fixtures. Do not use a Platform Root credential. Owner/Manager workflows will remain denied until native passkey assurance exists.

## 4. Automated and E2E checks

The unit/component suite covers strict contracts, cold-process Session locking and reauthentication, command identity/payload/scope/outcome policy, restart recovery through a retained store, adaptive layout, scanner policy, interrupted Print Job recovery, printer safety, input normalization and sign-in behavior.

The prepared Maestro flow is `apps/mobile/e2e/staff-pos.yaml`. Run it only against a disposable controlled backend and installed development build:

```bash
MAESTRO_APP_ID=com.afterfour.pos.dev \
ORGANIZATION_ID=<disposable-organization-uuid> \
STAFF_USERNAME=<disposable-staff> \
STAFF_PASSWORD=<disposable-password> \
  maestro test e2e/staff-pos.yaml
```

Credentials must come from the process environment or a local ignored file, never Git or test output. The current repository records the flow as prepared, not executed.

## 5. Four-class acceptance procedure

For Android phone, Android tablet, iPhone and iPad, record separately:

1. OS/device/emulator model and app build fingerprint;
2. portrait and landscape/resizable/split-screen behavior;
3. sign-in, Branch selection, lock after two minutes, background shorter/longer than two minutes, process termination/relaunch into `locked`, reauthentication and logout;
4. Catalog search/modifiers, full Order mutation, confirmation and controlled Payment flow;
5. server denial after capability/Branch/account changes;
6. network loss before send, during mutation and after server receipt; confirm an identical retry after navigation/relaunch uses the same key and a changed payload is blocked;
7. keyboard, Vietnamese IME, safe area, screen reader, dynamic text and 44-point targets;
8. camera permission, focus, low light, invalid/duplicate/unknown QR;
9. print flow, interruption while `submitted_to_browser`, explicit reconciliation to `unknown`, related reprint fingerprint, and distinction between dialog completion and paper output; and
10. sustained cashier/kitchen shift ergonomics.

Also exercise storage-unavailable/corrupt-journal fail-closed behavior and an account/Branch switch with pending commands. Confirm no pending command is automatically transmitted on launch or reconnect. Simulator/emulator evidence and physical-device evidence must be labeled separately. A simulator cannot accept camera/printer hardware.

## 6. EAS profiles and identity

`eas.json` prepares:

- `development` internal dev-client builds;
- `development-simulator` for iOS Simulator;
- `preview` internal distribution; and
- `production` with a separate production channel.

Development uses clearly marked placeholder identifiers. Preview requires an explicit HTTPS `EXPO_PUBLIC_API_URL`; `app.config.ts` fails a Production build unless all of these Owner-confirmed values are supplied:

```text
EXPO_PUBLIC_API_URL (approved HTTPS Production origin)
AFTER_FOUR_EXPO_SLUG
AFTER_FOUR_URL_SCHEME
AFTER_FOUR_IOS_BUNDLE_IDENTIFIER
AFTER_FOUR_ANDROID_PACKAGE
```

Do not invent them or reuse the development identity for store release. Production also requires an Expo project ID/update URL, Apple Team/App Store Connect application, Google Play application, package ownership, signing custody, privacy declarations and store metadata. None is configured or created by this initiative.

## 7. Updates, workflows and observation

`expo-updates` is installed, channels are separated, and `runtimeVersion.policy` is `fingerprint`, so a native-surface change receives a different runtime. No update was published.

Before external use:

1. link the Owner-approved EAS project;
2. inspect the generated update URL/project ID diff;
3. create development/preview/production branches and channels deliberately;
4. prove preview update, native incompatibility isolation and rollback; and
5. record incident ownership.

No `.eas/workflows` automation is committed because the repository has no linked EAS project or credentials and the current workflow schema cannot be validated against an account-bound build. Add a workflow only after fetching the then-current official schema as required by the Expo workflow guidance. Do not activate scheduled/paid builds implicitly.

EAS Observe/Update Insights require a linked authenticated project. Until then, local logs and Rails request IDs are the available evidence. Any future crash/analytics service must redact Authorization, Customer, payment and document data before activation.

## 8. Store preparation

Before Google Play or App Store submission, confirm:

- final bundle/package/scheme and display assets;
- minimum supported OS versions;
- camera purpose text and privacy/data-safety forms;
- export-compliance answer (`usesNonExemptEncryption: false` currently reflects platform TLS only);
- account deletion/privacy/support URLs as legally applicable;
- tablet screenshots and phone screenshots from accepted builds;
- background, notification and tracking declarations consistent with actual code;
- review credentials using disposable, least-privileged data; and
- Vietnamese receipt/legal/tax behavior through the existing Owner/legal gates.

This document does not authorize listing creation or submission.

## 9. Release and rollback

Release gate:

1. all repository checks green;
2. reviewed dependency audit with no unexplained production exposure;
3. four-class acceptance evidence;
4. passkey decision for any Owner/Manager mobile scope;
5. exact printer decision or explicit system-dialog-only acceptance;
6. signed internal build acceptance;
7. Production API/ingress/security review; and
8. separate Owner approval to build/sign/publish.

Rollback must distinguish:

- JavaScript/update defect: repoint the affected channel to the last accepted compatible update after verifying runtime fingerprint;
- native defect: stop rollout and restore the prior signed store/internal build; an OTA update cannot remove a defective native module;
- backend contract/security defect: disable affected mobile workflow or revoke Sessions server-side, then restore a compatible backend; and
- lost/stolen device: suspend/revoke the account/Sessions through existing identity operations. SecureStore is defense in depth, not remote revocation.

Exact commands depend on the future EAS project and accepted release record; they must not be copied from a different project or run before authorization.

## 10. Initial mobile implementation verification recorded on 2026-12-14

- Mobile typecheck, Expo lint and Jest: passed; 9 suites and 24 tests.
- Expo diagnostic: 20/20 checks passed for SDK 58.1.3, CNG and dev client; no bound iOS/Android device and no Expo sign-in.
- Android and iOS Expo/Hermes exports: passed locally. These prove platform JavaScript bundles, not installable native binaries or device behavior.
- Rails: 1,418 examples passed in the disposable PostgreSQL 18 environment; focused mobile/browser Session and POS request tests passed 38 examples; deployment contracts passed 25 examples.
- Packwerk validate/check, Zeitwerk, RuboCop and Brakeman: passed; Brakeman reported zero warnings.
- Existing web frontend typecheck, lint and production build passed; the disposable real-API Playwright run passed 59 tests with 1 intentionally skipped Platform Root lifecycle scenario.
- Documentation and CI-workflow security validation: passed (351 Markdown documents and 12 pinned action uses).
- Backend Ruby and web npm audits: no known vulnerabilities. Mobile npm audit reported 22 moderate and zero high/critical advisories. The paths are Expo fingerprint and Jest/coverage file-matching tooling through `glob`/`minimatch`; no application source imports those tools. npm's only complete automatic proposal was an incompatible forced downgrade from Expo 58 to Expo 52, so it was not applied. Re-evaluate patched Expo/Jest-compatible releases before any signed build.
- iOS local build: blocked because only Apple Command Line Tools are installed, not full Xcode.
- Android local build: blocked because no authorized emulator/device is connected.
- EAS build/update/store: intentionally not invoked.
- Physical device/printer: not tested.

See the final initiative report/PR for exact repository test results at its final commit.

## 11. Session/command/print remediation checkpoint

The remediation branch `fix/mobile-session-command-print-recovery` started from verified remote `development` SHA `917f3f330a340eb3096d78c5c0e58ad44d214141`, after PR #211 was merged. The bounded plan and selected seams were:

1. validate valid cold-start Sessions without renewing server idle evidence, restore them to the existing `locked` state and require the existing password rotation flow;
2. replace screen-owned in-memory keys with one SQLite-backed actor/Organization/Branch-scoped coordinator;
3. centralize mutation classification so every uncertain post-dispatch result retains the original identity;
4. distinguish absent from present-invalid `Authorization` before cookie fallback; and
5. expose the existing audited Print Job transition from interrupted submission to `unknown` before any reprint.

The journal is schema-versioned, app-private and transactional. It stores only scope metadata and a SHA-256 payload fingerprint; it stores no Session credential, raw request, payment data or Customer PII. Storage/integrity failure before dispatch is a hard stop. Unresolved entries are not an offline queue and are never automatically transmitted or expired.

Repository verification for this remediation:

- mobile TypeScript and Expo lint passed; Jest passed 14 suites and 57 tests;
- Expo Agent typecheck passed and Expo Doctor passed 20/20 checks for SDK 58.1.3;
- focused Rails authentication, Order, Preparation, Print Job and Session suites passed 47 examples in disposable PostgreSQL 18;
- database security provisioning passed 8 examples, including runtime/authentication-executor grants and backup-reader denial for non-renewing validation;
- exact migrated-versus-`structure.sql` semantic schema equivalence passed;
- Packwerk validation/check, Zeitwerk, scoped RuboCop and Brakeman passed; Brakeman reported zero warnings;
- existing web frontend typecheck, lint and production build passed;
- documentation validation passed for 351 Markdown documents and CI workflow validation passed for 12 pinned action uses; and
- production dependency audit found no known backend or web vulnerabilities. Mobile audit reported 20 moderate and no high/critical advisories in Expo/Jest file-matching tooling; no incompatible forced Expo downgrade was applied.

Repository automation does not close the following acceptance items: native SQLite persistence across actual OS process death/backup/restore, camera behavior, physical printer output, full-Xcode/iOS build, Android device build, signed distribution, EAS linkage, store review, Production ingress, and native passkey association. Record these only from the exact accepted build and environment.
