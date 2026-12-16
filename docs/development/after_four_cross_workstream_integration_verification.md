# AFTER FOUR Cross-Workstream Integration Verification

> **2026-12-16 historical notice:** The command counts and admission/governance scenarios below are an
> earlier verification record, not current acceptance evidence. ADR-0027 supersedes the initial-only
> and Owner-voted addition rules. Current admission is Root-exclusive; amended ADR-0021 retains only
> non-admission lifecycle governance. Current execution evidence belongs in the remediation reports.

> **2026-12-06 remediation addendum:** The later Architecture Debt and Governance Edge-Case campaign resolved the direct cross-context Infrastructure coupling, extracted the bounded frontend synchronization hooks, and consolidated the pure WebAuthn verifier. It also added current Root business-data denial, real multi-Brand electorate isolation, invitation-expiry, concurrency and pre-v2 migration evidence. The historical counts and normal-test database state below describe the earlier Production Readiness Program run and are superseded by [the remediation completion report](after_four_platform_administration_architecture_debt_remediation_completion_report.md) and [known limitations](after_four_platform_administration_known_limitations.md).

**Document status:** SUPERSEDED
**Verification state:** Local integration verified; external gates recorded  
**Document ID:** `AF-PLATFORM-PROD-VERIFY-001`  
**Verification date:** 2026-12-06  
**Repository:** `/Users/tad/project/after_four`  
**Branch / HEAD:** `development` / `8078afaa6dc244d655d04e5bb0e6018b45aa5489`

## 1. Integrated result

The Platform Administration foundation, Root operations, notifications and Production-readiness configuration operate together in the local repository. The final Rails run passed **1,099 examples with 0 failures**, **89.88% line coverage** (16,957/18,865) and **65.46% branch coverage** (3,476/5,310), randomized seed `56953`. The real-API Playwright lifecycle passed **1 test with 0 failures in 22.2 seconds** (21.2-second scenario) against a fresh disposable PostgreSQL database.

This is local application/configuration evidence. It is not evidence of a Production deployment, real provider delivery, DNS, managed backup/PITR, physical authenticator custody or Production governance operation.

The final two-axis review found zero policy/specification findings. Its standards axis recorded one material architecture debt: broad top-level composition repositories still coordinate multiple contexts through direct Infrastructure records rather than the narrower context-owned Application contracts prescribed by ADR-0011/ADR-0020. It also recorded concentrated frontend page orchestration and duplicated WebAuthn helper primitives as lower-severity design debt. Functional/security gates below remain green; these findings are not represented as resolved.

## 2. Scenario evidence

| Scenario | Local result | Boundary |
|---|---|---|
| A — Root creates Brand | Pass: Root authentication, Brand creation, initial Owner appointment, exact Owner invitation, fixed Root notification, Owner acceptance, audit evidence and no Root business-data grant are exercised by request/domain/browser coverage | actual email dispatch remains disabled |
| B — multiple equal Owners | Pass for equal authority, membership history, Brand boundaries, final-Owner protection and v1-history preservation | no Production human operating drill |
| C — Workforce provisioning | Pass: Owner-to-Manager and delegated Manager-to-Staff invitation/acceptance, exact account recipients, Branch scope, revocation, audit and inbox isolation | actual email dispatch remains disabled |
| D — Owner governance | Pass for approved `qualified-majority-v2`: two-thirds addition/removal, majority suspension/restoration, voluntary-departure cooling/cancellation, emergency containment/review/auto-restore, Root countersign boundaries, notice execution, expiry, abstention, final-Owner denial, immutable evidence and v1-history preservation | no Production human operating drill |
| E — Root recovery | Pass: distinct custodians, delay, cancellation, expiry/replay rejection, session/factor invalidation, replacement activation, audit evidence and Root-only notification routing | named humans, independent channels and physical drill remain external |
| F — provider outage | Pass with fake provider: durable encrypted outbox, bounded retry, lease recovery, stable idempotency, no token regeneration, signed webhook replay protection, suppression and successful later dispatch | no Resend account or network delivery was activated |
| G — tenant isolation | Pass: Brand/Organization/Branch and identity scoping, authorization/CSRF/origin checks, inbox separation, controlled Support Access and fail-closed cross-tenant attempts | external penetration testing remains recommended |

## 3. Release and security gates

| Gate | Result |
|---|---|
| Full Rails/RSpec | 1,099 examples; 0 failures; 89.88% line / 65.46% branch |
| PostgreSQL integration subset | 265 examples; 0 failures against PostgreSQL 18 |
| Real browser/API | 1 Playwright test; 0 failures; full Root/Owner/Manager/Staff/governance/support/recovery/inbox lifecycle |
| Frontend | TypeScript, oxlint and Vite build pass; 2,382 modules; main chunk 454.53 kB / 134.50 kB gzip |
| RuboCop | 1,066 files; 0 offenses |
| Packwerk | validation successful; 1,054 files; 0 offenses; 0 stale violations |
| Zeitwerk | eager load passes |
| Brakeman | 8.1.1; 0 errors; 0 warnings |
| Bundler Audit | no vulnerable gems; advisory DB commit `254155b09d7…` |
| npm audit | 0 vulnerabilities after lockfile-only remediation within declared ranges |
| Deployment topology | pass: split runtime/authentication/worker, migration/object owner, provisioning, private PostgreSQL and security Redis, exact secret mounts, read-only/non-root/capability controls, loopback edge and shared cross-process security counter |

The first ad-hoc Zeitwerk/frontend launch during the final pass selected an incomplete shell environment (missing required auth variables and a broken Homebrew Node 25 linkage). Re-execution with the repository’s Ruby 3.4.13, PostgreSQL 18 client and Node 24 toolchain passed. These launch errors were not application test failures.

## 4. Database and recovery evidence

- The normal development database remains at migration `20261204104000` and still contains exactly 57 Price versions: two verified creator records and 55 deliberately unverified historical creator records.
- The normal test database remains at its earlier local Platform-readiness head `20261206153000` (65 migrations); governance migration `20261206154000` was verified only in disposable databases.
- Disposable migration databases reached governance migration `20261206154000`; the latest restored schema matched **66 migrations, 94 tables and 1,620 constraints**.
- A separate historical-state backup/restore matched migration head, **34 migrations, 46 tables, 655 constraints and all 57 Price rows**.
- PostgreSQL 18.7 custom-format dumps were mode `0600`, checksummed, restored with `--exit-on-error --single-transaction`, compared, then deleted with their disposable restore databases.
- Final hygiene dropped the earlier three named program databases plus `after_four_owner_governance_test_20261206` and `after_four_owner_governance_e2e_20261206`; the older local port had no remaining same-name disposable database. The normal development database was rechecked at migration `20261204104000`, 34 migrations and 57 Price rows.
- Managed encryption, off-site immutability, WAL/PITR, approved RPO/RTO and Production restore evidence remain external.

## 5. Recipient and confidentiality evidence

Root recipient resolution is fixed to `dat.tlt.1208@gmail.com` even if a stored Root row contains another address. Owner, Manager and Staff recipients resolve only from the exact server-side identity/account named by the workflow. Tests cover absence of Root fallback and cross-identity inbox access. Delivery addresses and payloads use AES-256-GCM ciphertext plus a separate keyed HMAC digest; Root-only operational counts disclose neither recipient nor message content.

## 6. Production activation exclusions

No commit, stage, push, merge, branch switch, Production deployment, Production migration, paid-service purchase, DNS change or real outbound email occurred. No claim of `COMPLETE_AND_PRODUCTION_VERIFIED` is made.
