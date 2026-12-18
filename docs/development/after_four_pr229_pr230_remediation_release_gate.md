# AFTER FOUR PR #229 / PR #230 remediation release gate

**Document status:** ACTIVE

**Evidence date:** 2026-12-18

**PR dependency:** `#230 -> #229 -> development`
**Production use:** NOT AUTHORIZED

This register tracks the independent-review findings carried by PR #229 and its
non-security remediation PR #230. A green check or an implementer's verification
does not close a finding. Only a reviewer independent of the implementation may
move an item to `INDEPENDENTLY_VERIFIED` or `CLOSED`.

## Immutable evidence snapshot

| Item | Value |
|---|---|
| PR #229 | `fix/pundit-authorization-security-hardening`, base `99c43dbd677ab4bcd5e300967884affe2017f870`, head `ad2d1e7fa9cc8513e69edc29e826505213fd4d46` |
| PR #230 baseline | `fix/pr229-non-security-remediation`, base `ad2d1e7fa9cc8513e69edc29e826505213fd4d46`, previous head `8005566ba05f6271a339d93d023a83331026e17a` |
| New implementation evidence | POS `59d7bc7d45b532104b85064ab65b537fb99efb6c` and review remediation `e4ce0934`; Preparation timeout `c43bbb9a7be1ad36c327ac77ad2911ff86f21c55` |
| Implementation worktree | `/private/tmp/after-four-pr229-non-security-remediation` |
| Source state before commits | Clean at `8005566b`; eight intended files changed; unrelated dirty worktrees left untouched |
| Operational decision | Merge, deployment, real transactions and Platform Root activation remain separate and unauthorized |

## Finding register

| ID | Severity / finding | Accountable owner | PR | Evidence and acceptance gate | Independent reviewer | Status |
|---|---|---|---|---|---|---|
| H1 | High — Branch Context CAS mixed-version concurrency | Identity/PostgreSQL specialist | #229 | `20261217137000_add_branch_context_compare_and_set.rb`, both session context adapters, and `branch_context_selection_concurrency_spec.rb`; every old/new writer must increment one version and interleavings must reject stale writes | Unassigned | `OPEN` |
| H2 | High — POS command recovery after lost/malformed response and reload | POS frontend owner | #230 | `59d7bc7d`, `e4ce0934`, `cf328a19`; durable evidence, original key reconciliation, no unlocked reload write, normalized cross-tab storage events, malformed-success and two-tab reservation real-Rails tests; exact-head independent replay required | Unassigned | `READY_FOR_INDEPENDENT_REVIEW` |
| H3 | High — Preparation visibility enforcement is not owned by the locked Application transaction | Preparation/Orders security specialist | #229 | `preparation_execution_controller.rb` preflight and Preparation execution use case; authorization must be revalidated in the transaction against the locked resource, including revocation races | Unassigned | `OPEN` |
| H4 | High — Preparation expand/backfill/contract deployment safety | Database migration and DDD specialist | #230 | `c43bbb9`; real PostgreSQL prior-schema test passes and the backfill data/progress scans are timeout-bound. The separate verifier remains an unbounded cross-context join. Production-scale timing/lock/recovery evidence and removal/approval of Preparation Infrastructure's direct `public.orders` dependency are still required | Unassigned | `BLOCKED` |
| H5 | High — managed-device Root session rolling compatibility | Identity/security specialist | #229 | migration `20261217137300`, both Root authentication adapters and ingress; old/new caller compatibility, nullable transition and fail-closed revocation must be demonstrated | Unassigned | `OPEN` |
| M1 | Medium — route-level authorization evidence is too generic | Authorization assurance owner | #229 | `config/api_authorization_test_evidence.yml` and generator; each claimed evidence ID must execute the route/capability/tenant case it names | Unassigned | `OPEN` |
| M2 | Medium — public ingress authentication evidence is incomplete | Authentication/ingress security owner | #229 | public ingress suites must prove spoof, replay, revocation, missing signer and public-path fail-closed behavior without stub-only claims | Unassigned | `OPEN` |
| M3 | Medium — command outcomes incorrectly block later distinct intents | POS frontend owner | #230 | `59d7bc7d`, `e4ce0934`; definitive history is retained by update time while unresolved evidence is never pruned; real Rails proves two distinct Orders/payments; exact-head independent replay required | Unassigned | `READY_FOR_INDEPENDENT_REVIEW` |
| M4 | Medium — Root device enrollment bypasses governance/audit use case | Platform/Identity governance specialist | #229 | enrollment rake and Infrastructure path must route through an auditable Application use case with authority/governance acceptance evidence | Unassigned | `OPEN` |
| L1 | Low — real-Rails Playwright instability | Test infrastructure owner | #230 | readiness assertion added in `59d7bc7d`; three clean retry-disabled runs passed after one pre-fix failure; independent exact-head run required | Unassigned | `READY_FOR_INDEPENDENT_REVIEW` |

## Specialist handoff dossiers

### H1 — Branch Context CAS

- Original impact: an old writer can change the selected Branch without incrementing
  the CAS version, allowing a concurrent new writer to accept a stale version.
- Primary locations: `backend/db/migrate/20261217137000_add_branch_context_compare_and_set.rb`,
  `active_record_owner_session_branch_context.rb`, PostgreSQL workforce selection,
  and `backend/spec/requests/branch_context_selection_concurrency_spec.rb`.
- Acceptance: test every old/new owner and workforce writer interleaving on real
  PostgreSQL; one successful selection increments the shared version exactly once;
  stale or revoked authority fails closed.
- Unverified: mixed-version paths and deployment compatibility.

### H3 — Preparation visibility

- Original impact: authority can be revoked between controller preflight and the
  locked mutation, allowing an execution command to use stale visibility.
- Primary locations: `backend/app/controllers/api/v1/preparation_execution_controller.rb`
  and the Preparation Application execution workflow.
- Acceptance: visibility is enforced inside the transaction on the locked ticket;
  cross-Brand, cross-Branch, previous-day and revocation-race tests fail closed.
- Unverified: transactional authorization ownership and concurrent revocation.

### H5 — managed-device compatibility

- Original impact: a rolling old caller can create or authenticate a Root session
  without the intended managed-device binding during the nullable expand window.
- Primary locations: migration `20261217137300_add_platform_root_managed_devices.rb`,
  `pin_totp_platform_root_authentication.rb`,
  `webauthn_platform_root_authentication.rb`, and managed-device ingress.
- Acceptance: populated prior-schema upgrade plus old/new caller matrix; revoked or
  absent device fails closed after cutover; a documented forward recovery exists.
- Unverified: mixed-version deployment and physical trusted-signer prerequisites.

### M1 — route authorization evidence

- Original impact: a literal suite identifier may exist while the named route,
  capability or isolation case is never exercised.
- Primary locations: `backend/config/api_authorization_test_evidence.yml` and
  `backend/script/api_authorization_matrix`.
- Acceptance: evidence verifier binds every protected route to an executed action,
  wrong/missing capability, revoked authority and applicable cross-tenant case.
- Unverified: semantic coverage behind generic suite references.

### M2 — public ingress evidence

- Original impact: bootstrap/recovery/device-proof ingress may appear covered while
  spoofing, replay, revocation or missing signer is not exercised end to end.
- Acceptance: concrete public-route tests for all listed failures, plus an explicit
  distinction between repository controls and physical deployment prerequisites.
- Unverified: trusted signer/device enrollment and public/private edge topology.

### M4 — Root device governance

- Original impact: a direct maintenance/rake Infrastructure call can enroll a Root
  device without the canonical governance decision and audit transaction.
- Primary location: Root device enrollment rake and Identity Infrastructure adapter.
- Acceptance: an Application-owned use case checks authority/governance, writes
  append-only audit provenance atomically and has denial/replay tests.
- Unverified: governance owner, audit completeness and operational ceremony.

## Verification ledger

All disposable database commands used PostgreSQL 18 and repository-owned isolated
containers. Browser tests used `retries: 0`.

| Gate / command | Result | Retry / qualification |
|---|---|---|
| `backend/script/run_disposable_tests` | exit 0; 1,386 examples, 0 failures; seed 55054 | Clean rerun after an earlier environment-only PostgreSQL 14/18 client mismatch and removal of an out-of-scope verifier experiment |
| `B2_DATABASE_PROOF_AUTHORIZED=1 backend/script/run_disposable_tests` with the five tagged spec paths | exit 0; 5 examples, 0 failures; seed 61606 | First invocation used unsupported `--tag` and ran no tests; corrected runner invocation passed |
| `PLAYWRIGHT_EXTERNAL_BACKEND_URL=http://127.0.0.1:1 npx playwright test tests/e2e/pos-critical-invariants.spec.ts` | exit 0; 13/13 at code SHA `e4ce0934` | New review regressions first produced 2 assertion failures; environment-only invocations before that did not execute tests |
| Disposable `script/run_pos_frontend_e2e ... --grep` for two-tab, malformed-success and consecutive-Order cases | exit 0; 3/3 at code SHA `e4ce0934` | No retry |
| Full real-Rails Playwright | Platform 1/1 plus remaining 97/97, three consecutive runs at pre-review implementation SHA | A pre-fix run failed 1/97 because the helper returned before confirmation committed; failure was fixed with an observable readiness assertion; no retries in the three acceptance runs. L1 still needs independent artifact-backed final-head replay |
| `npm run typecheck`, `npm run lint`, `npm run build` | exit 0 at code SHA `e4ce0934` | No retry |
| Mobile typecheck/lint/test and Expo export | exit 0; 22/22 suites, 88/88 tests; Android and iOS exports succeed | No retry; 22 moderate build/test-tool advisories remain, no high/critical advisory |
| Packwerk, RuboCop, Brakeman, Bundler Audit | exit 0; RuboCop 1,617 files; Brakeman 0 warnings | Packwerk ran through the required disposable Rails environment |
| Repository validators | documentation 402/56, Vietnamese literal guard, CI pin guard (12 actions), authorization matrix (241 routes), full-range `git diff --check` pass | Initial Vietnamese invocation outside Bundler failed on Psych API; canonical Bundler invocation passed |

Generated browser artifacts are ephemeral and are not committed. The pre-fix
Playwright failure was recorded before the subsequent three clean acceptance runs;
it must not be represented as an initially clean pass.

Independent review of head `7f15db9ab455df4db7645225e80f1833dabea949`
found an unlocked reload normalization write and insertion-ordered history pruning.
Both findings have regression tests and implementation in `e4ce0934`; they remain
open until independent re-review on the next exact PR head. The same review confirmed
H4 remains blocked and L1 lacks retained artifact-backed final-head evidence.

Re-review of `e75a1e970fa218654644f6ced6047ef572f87350` independently
verified the M3 retention correction, then found that a cross-tab storage event could
restore raw `pending` state and hide reconciliation UI. Commit `cf328a19` routes
constructor, synchronization and storage-event reads through one normalization path
and adds a real-Rails two-tab assertion. H2 remains open pending another exact-head
independent review.

## Release decision

PR #230 may be offered for independent review only after CI completes on its new
exact head. It does not close PR #229. H1, H3, H5, M1, M2 and M4 remain specialist
handoffs; H4 remains blocked by architecture and production-scale evidence. No merge,
deployment, operational use, real transaction, or production Platform Root activation
is authorized by this document.

**Decision: `REMEDIATION INCOMPLETE — DO NOT USE — DO NOT MERGE`.**
