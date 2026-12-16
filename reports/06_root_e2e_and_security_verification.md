# Root E2E and Security Verification

**Document status:** ACTIVE

## Real browser evidence

`platform-administration-real-api.spec.ts` runs only through the disposable database harness. It uses
real Chromium, Vite, Rails controllers/Application/Infrastructure, PostgreSQL, cookies, CSRF, and the
actual UI. The expanded journey proves:

1. one-time Root bootstrap with distinct PIN Reset and TOTP Recovery credentials;
2. PIN/TOTP Root sign-in and guarded TOTP step-up;
3. Root creation of an unassigned Owner and assignment to a new Brand;
4. Root creation and admission of a second equal Owner to that same Brand without any Owner vote;
5. ordinary Owner denial when directly calling the Root Owner-creation endpoint;
6. workforce denial when directly calling the same Root endpoint;
7. PIN Reset Key rejection by the TOTP recovery flow;
8. replacement-authenticator confirmation and revocation of the prior Root session;
9. exact recovery-confirmation body replay rejection;
10. reuse of the persistent TOTP Recovery Key for another ceremony;
11. rejection of the original authenticator after replacement;
12. successful login with the unchanged PIN and replacement authenticator; and
13. visible `platform.root.totp_recovery.completed` audit evidence.

The focused run passed 1/1 in 42.6 seconds. The same scenario passed in the full 75-test suite in 52.4
seconds. The complete real-Rails suite passed 75/75 in 4.0 minutes with one worker and retries disabled.

## Real request/database evidence

`platform_root_pin_totp_authentication_spec.rb` additionally proves normal session issuance, stable
Recovery Key behavior, exact confirm replay denial without duplicate success audit, ceremony expiry,
old-secret rejection, current-PIN preservation, and single audit completion. The focused Root/LAN/
admission/concurrency run passed 35/35.

Invitation specs prove revoked/expired denial and actual-thread concurrent acceptance. Request tests
prove wrong immediate peer plus spoofed internal `X-Forwarded-For` is denied while public liveness
remains available. Existing Root recovery specs cover credential/session revocation at the database
adapter boundary.

## Mocked versus real scope

- The seven focused route-mocked Playwright tests passed and cover local validation, rendering,
  duplicate submission, Root bootstrap presentation, and Brand/Owner UI contracts. They do not prove
  authorization or persistence.
- The 75-test run uses real Rails/PostgreSQL for the real-API scenarios and mocked routes only in tests
  intentionally scoped to component/UI behavior.
- The helper operation `fresh-root-totp` clears step consumption to support separate unrelated browser
  step-ups. It is not cited as TOTP replay proof. Replay is proven by the real recovery confirmation and
  focused request/database cases.
- The container topology proof establishes repository route/network separation. It does not establish
  the real Windows Firewall or physical network.

## LAN evidence boundary

The topology proof passed public Root denial and private-plane isolation. Physical same-LAN success,
off-LAN/VPN failure, router state, Windows Firewall source scope, Docker Desktop source-address
behavior, and certificate trust remain **NOT VERIFIED** and must be collected before Production.
