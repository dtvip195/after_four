# AFTER FOUR — Full UI QC Report

**Document status:** ACTIVE

## Result

**READY FOR REVIEW — BOTH QC BLOCKERS REMEDIATED**

The two blockers from the previous report are remediated and verified in disposable environments:

1. POS authentication, menu-loading, order-version and payment-workspace races are guarded against stale responses and overlapping mutations.
2. Disposable database preparation now fails closed unless the canonical Owner governance-policy history is present and structurally valid.

All required final gates below are green. This branch is prepared for review only; it has not been merged or deployed.

## Scope and revision

- Repository: `/Users/tad/project/after_four`
- Base branch: `development`
- Merge base: `832710a10442906b0eeda1913969339c4717ec9f`
- Remediation branch: `fix/qc-blocker-remediation-20261219`
- Source remediation commit: `789d64d1` (`Remediate end-to-end QC blockers`)
- Pull request: [#235 — Remediate end-to-end QC blockers](https://github.com/dtvip195/after_four/pull/235)
- QC date: 2026-12-19 (Asia/Tokyo)
- Browser: headed Chromium, desktop viewport 1440×900; the suite also exercises phone/tablet responsive cases.
- UI language: Vietnamese (`vi-VN`)

No production or development database was used. No production credentials, Root bypass, MFA bypass, external payment provider, or physical hardware was introduced.

## Remediation

### Blocker 1 — POS/auth/order-state races

The failure was caused by several independent stale-response paths:

- An initial session restore could complete after sign-in and overwrite the newly authenticated session.
- A menu refresh could clear selected-product and order UI state while an order was being created or edited.
- Multiple order mutations could use an obsolete Order version or commit a late response after the Branch/Order scope had changed.
- Payment workspace reads could let an older reload overwrite newer payment/recovery state.

The remediation:

- Added a shared `OperationEpoch` and AbortController guards to workforce auth, Owner auth, menu reads and payment-workspace reads.
- Serialized sign-in/sign-out commands and prevented an old session restore from dispatching session-expiry state.
- Added `useOrderMutationQueue`, which serializes draft Order mutations, captures Branch scope, commits only current results, and performs one authoritative Order read after a `409 concurrent_modification` without retrying the original mutation.
- Limited POS state clearing to actual Branch transitions; menu reloads no longer erase the current draft or selected product.
- Added real browser regressions for stale session bootstrap, authoritative Order reconciliation, no duplicate stale mutation, and sequential `If-Match` version advancement.

### Blocker 2 — disposable governance-policy provisioning

The canonical source remains the Owner governance migration and the PostgreSQL structure dump. No manual seed or production-data shortcut was added.

The disposable harness now connects to the prepared test database itself and fails before child tests run unless the exact ordered history is present:

```text
provisional-v1       retired
qualified-majority-v2 approved
```

It also verifies two rows/two distinct versions, non-empty JSON rule objects, required timestamps, a valid provisional timeline, and a contiguous policy transition. Integration coverage now checks migration replay, fresh `structure.sql` loading, and repeated preparation without duplicate policy rows.

## Changed files

- `backend/lib/after_four/disposable_test_environment.rb`
- `backend/spec/integration/full_migration_replay_spec.rb`
- `frontend/src/features/auth/auth-api.ts`
- `frontend/src/features/auth/auth-provider.tsx`
- `frontend/src/features/catalog/catalog-api.ts`
- `frontend/src/features/owner-admin/owner-api.ts`
- `frontend/src/features/owner-admin/owner-auth-provider.tsx`
- `frontend/src/features/pos/hooks/use-order-mutation-queue.ts`
- `frontend/src/features/pos/hooks/use-payment-workspace.ts`
- `frontend/src/features/pos/lib/operation-epoch.ts`
- `frontend/src/features/pos/pages/pos-page.tsx`
- `frontend/src/lib/api-client.ts`
- `frontend/src/lib/operation-epoch.ts`
- `frontend/tests/e2e/authentication.spec.ts`
- `frontend/tests/e2e/pos-race-regressions.spec.ts`
- `docs/quality/after_four_end_to_end_qc_report.md`

## Final browser verification

### Full headed launcher

Command, run from `backend/`:

```text
PATH=/opt/homebrew/opt/node@24/bin:$PATH RBENV_VERSION=3.4.13 rbenv exec ruby script/run_disposable_tests --command -- ruby script/run_pos_frontend_e2e --project=desktop-chromium --retries=0
```

Result: **exit 0 — 92 passed, 1 skipped** out of 93 tests, 4m48s.

The skipped test is the platform-administration case intentionally isolated by the launcher; its dedicated platform phase completed successfully. The final run included:

- real Root bootstrap/sign-in with managed disposable TOTP;
- Owner/Manager/Staff authorization and Branch scope;
- the session-bootstrap race regression;
- existing Branch stale-response cases;
- the new two-test POS race regression file;
- cash settlement, preparation, refund, bank reconciliation, unpaid cancellation and timeout recovery;
- responsive desktop/tablet/phone cases.

The previously failing Manager cash-settlement journey and unpaid-cancellation/refund-timeout journeys passed after the POS state-reset fix.

### POS focused rerun

Command, run from `backend/`:

```text
PATH=/opt/homebrew/opt/node@24/bin:$PATH RBENV_VERSION=3.4.13 rbenv exec ruby script/run_disposable_tests --command -- ruby script/run_pos_frontend_e2e --project=desktop-chromium --retries=0 --repeat-each=3 --grep 'unpaid cancellation executes without a Refund|Managers complete cash settlement|timeout after Refund acceptance|duplicate repricing'
```

Result: **exit 0 — 12 passed (2.5m)**. These are four required POS scenarios repeated three times.

## Final backend verification

Focused governance/disposable suite, run from `backend/`:

```text
RBENV_VERSION=3.4.13 rbenv exec ruby script/run_disposable_tests --command -- bundle exec rspec spec/integration/full_migration_replay_spec.rb spec/lib/after_four/disposable_test_environment_spec.rb spec/domains/identity/infrastructure/owner_governance_policy_structure_dump_spec.rb spec/integration/populated_owner_governance_history_migration_spec.rb spec/integration/owner_governance_guard_and_threshold_reconciliation_migration_spec.rb
```

Result: **exit 0 — 31 examples, 0 failures**.

Full backend suite, run from `backend/`:

```text
RBENV_VERSION=3.4.13 rbenv exec ruby script/run_disposable_tests --command -- bundle exec rspec
```

Result: **exit 0 — 1783 examples, 0 failures** (6m37s). The run used an isolated disposable PostgreSQL database and included the new governance preparation guard.

## Final static, security and architecture verification

All commands below passed with exit 0:

- `bundle exec rubocop` — 1637 files, no offenses.
- `bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error` — 0 warnings/errors.
- `bundle exec bundler-audit check --update` — no vulnerable gems reported.
- Disposable wrapper: `bundle exec packwerk validate` — validation successful.
- Disposable wrapper: `bundle exec packwerk check` — 1619 files, no offenses/stale violations.
- Disposable wrapper: `bundle exec rails zeitwerk:check` — `All is good`.
- `git diff --check` — clean.
- `ruby script/verify_documentation.rb` — documentation links/decision references verified.
- `ruby backend/script/message_catalogues verify` — 19 YAML files, 568 messages.
- Mobile Node 24 typecheck, Expo lint and Jest — 22 suites, 88 tests.

Frontend checks were rerun with the repository-compatible Node 24 binary:

- `npm run typecheck` — pass.
- `npm run lint` — pass.
- `npm run build` — pass; Vite 8.3.8 transformed 2426 modules.

The host Node 25 path was not used as product evidence because its local `simdjson` dynamic library was unavailable. Direct Packwerk/Zeitwerk calls also enforce test-environment setup; their final disposable-wrapper invocations above are the authoritative results.

## Disposable environment and cleanup

The browser launcher used the repository Compose project `after-four-qc-20261219`, with isolated test services and PostgreSQL. The test harness also created per-run disposable databases and removed them after each run.

After the final browser/backend runs, the exact owned Compose project was stopped with:

```text
docker compose -p after-four-qc-20261219 down --volumes --remove-orphans
```

The command removed its containers, network and volumes. A subsequent read-only check found no container, network or volume matching `after-four-qc`/`after_four_qc`. The pre-existing user-owned Compose project on ports 3009/5179/55439 was not touched. Shared tagged images were retained; no data volume was retained.

## Observations and limits

- Browser console output still contains non-visible failed Root-session restore messages from the platform-admin shell when no Root session exists, plus intentional invalid-input/read errors in negative tests. These did not alter visible journeys, were present in the baseline suite, and were not hidden or suppressed by this remediation.
- Physical printer hardware, Windows 11 devices and real payment/bank/messaging providers were not executed in the disposable local environment.
- No merge or deployment has been performed.

## Disposition

The previous report's two blockers are closed by source changes, regression coverage and final green gates. The branch is ready for independent review and PR discussion.

**READY FOR REVIEW**
