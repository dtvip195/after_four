# AFTER FOUR — POS 2E Post-Merge Independent Engineering Closure

**Document status:** ACTIVE

**Review date:** 2026-12-05

**Review baseline:** `development` at `99e4f76b8127f6374f13bf5a3040373f13cf06ce`

**PR integration:** PR #195 merge `99e4f76b8127f6374f13bf5a3040373f13cf06ce`; reviewed feature head `fc33f5bee70454009751b06954c5bf5d3501bd8e`; first parent/PR #194 baseline `e4264e0f71f42425c1896845931d5f1bc20d3c83`

**Final outcome:** `POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS`

## 1. Executive summary

PR #195 is the current local `development` HEAD at the beginning of this campaign. Its settlement and worker authority implementation is present in the integrated tree. Source inspection finds that it narrows ordinary runtime settlement mutation to a protected Payment transition, keeps recovery classification in the Preparation Application layer, validates retained recovery evidence in PostgreSQL, and removes worker access to the base Attempt relation used to store lease tokens.

The preceding post-merge review identified two non-runtime documentation defects. `DOC-01` is current-state text and a validator that still describe PR #195 as an unmerged authority candidate. `DOC-02` is stale Backend README text that says Payment settlement and Preparation consumer jobs do not exist. Those statements conflict with the integrated source and are authorized for correction by this campaign.

This campaign corrected both documentation defects and independently executed the database-role, migration, schema, concurrency, full-suite, architecture, security, static-analysis and frontend build checks on the exact integrated source. No CRITICAL, HIGH or MEDIUM runtime defect was demonstrated. DB-01 and WR-01 are closed under actual provisioned login behavior. WR-02 is closed for ordinary worker SQL while retaining the accepted shared-login/process-identity limitation.

Integration and local engineering verification do not establish deployment, Operational Acceptance, First Branch readiness, Production Authorization or Production readiness.

## 2. Git baseline and PR #195 integration

Initial read-only Git inspection recorded:

| Evidence | Initial result |
|---|---|
| Branch | `development` |
| HEAD | `99e4f76b8127f6374f13bf5a3040373f13cf06ce` |
| Working tree before authorized edits | Clean: no staged, modified or untracked files |
| Local versus available `origin/development` | `0` ahead / `0` behind; both at `99e4f76b8127f6374f13bf5a3040373f13cf06ce` |
| PR #195 merge | Current HEAD and ancestor of HEAD |
| PR #195 feature head | `fc33f5bee70454009751b06954c5bf5d3501bd8e` |
| PR #195 first parent | `e4264e0f71f42425c1896845931d5f1bc20d3c83` |
| Feature-head ancestry | Ancestor of current HEAD |
| Commits after PR #195 | `0` |
| PR #195 integration diff | 50 files, 3,962 insertions, 245 deletions |
| Final Git HEAD | Unchanged at `99e4f76b8127f6374f13bf5a3040373f13cf06ce` |

The final working tree contains only the authorized DOC-01/DOC-02 reconciliation and this report. No source, migration, schema, dependency, environment, credential or Git-history file was changed. Fifteen older worktree registrations remained prunable and untouched.

## 3. Scope and method

The source review follows the Application-to-database paths, privilege provisioning, verifier, migrations, actual-role specifications, migration specifications, architecture decisions and operational runbooks. Primary repository sources control every claim:

- ADR-0010 for forward-only migration and structure-dump rules;
- ADR-0011 and ADR-0012 for Layered DDD and context ownership;
- ADR-0015 for Preparation execution;
- ADR-0016 for settlement and worker authority;
- the POS 2E recovery runbook for cutover and recovery limits;
- Application use cases and contracts for business-decision ownership;
- Infrastructure adapters, PostgreSQL migrations and role provisioning for database enforcement; and
- executable specifications for properties that must be demonstrated in PostgreSQL.

No Production or shared database was an acceptable verification target. Execution evidence came from the identified disposable PostgreSQL 18.7 database recorded below.

## 4. DOC-01 reconciliation evidence

At campaign start, the following current-state surfaces were stale:

- `docs/architecture/adr/0015-pos-2e-preparation-execution.md:12` said the corrective implementation was pending independent review/merge.
- `docs/architecture/after_four_pos_business_features_status.md:11-21` identified only PR #194 as integrated and PR #195 as an unmerged candidate.
- `docs/architecture/after_four_project_status_and_milestone_register.md:9-17,29-30,39` pinned the current snapshot to PR #194 and called the authority work unmerged.
- `docs/architecture/after_four_api_contract.md:200` called the POS 2E surface a PR candidate that was not merged.
- `docs/research/after_four_pos_2e_authority_integrity_improvement_plan.md:5-8` described the completed work as a feature-branch candidate based on the PR #194 merge.
- `script/pos_milestone_2b_current_status_validator.rb:6-30` and its test required the obsolete PR #194/candidate state.

The reconciliation preserves the candidate chronology while declaring PR #195 merged at `99e4f76b8127f6374f13bf5a3040373f13cf06ce`. It continues to state that merge is not deployment, operational qualification, First Branch readiness or Production Authorization.

**Closure result:** `CLOSED_VERIFIED`. Current declarations now record PR #195 and its merge SHA while retaining every non-deployment and non-Production boundary. The validator now rejects the old PR #194 candidate state. Its test passed with 4 runs, 5 assertions and no failures; the repository documentation verifier passed 259 Markdown documents and 35 canonical declarations.

## 5. DOC-02 reconciliation evidence

At campaign start:

- `backend/README.md:103` said Payment settlement remained excluded. The current bounded runtime supports protected cash confirmation; bank-transfer settlement authority remains excluded.
- `backend/README.md:125` said no delivery consumer or business Preparation job existed. `backend/app/jobs/consume_preparation_dispatch_outbox_job.rb` and `backend/app/jobs/schedule_preparation_dispatch_intake_job.rb` exist and invoke the integrated Preparation workflow.

The correction distinguishes implemented cash settlement from unsupported payment capabilities and implemented source jobs from deployment, worker isolation, monitoring and operational qualification.

**Closure result:** `CLOSED_VERIFIED`. The README now identifies protected runtime cash settlement and both Preparation jobs, while keeping runtime bank-transfer authority, deployment, monitoring and operational qualification excluded.

## 6. Settlement-to-Preparation authority

### 6.1 Application and transaction ownership

`Payments::Application::UseCases::ConfirmSettlement` (`backend/app/contexts/payments/application/use_cases/confirm_settlement.rb:44-181`) owns settlement orchestration. It runs within the existing unit of work, uses Order-then-Payment locking, opens the protected transition, handles semantic replay, routes an eligible success to Preparation, appends audit evidence and completes the transition.

`Payments::Application::Contracts::SettlementAuthorization` (`backend/app/contexts/payments/application/contracts/settlement_authorization.rb:4-75`) is marker-issued, frozen and non-copyable. `PostgresqlSettlementTransitionBoundary` (`backend/app/contexts/payments/infrastructure/persistence/postgresql_settlement_transition_boundary.rb:20-67`) accepts only that trusted contract and calls the protected functions with bind values.

### 6.2 Database authority

Migration `20261205109000` installs a private settlement context and protected open/apply/handoff/complete operations. The open operation revalidates the live Session secret, actor, role, capability, MFA, Workforce, Organization, Branch, Order and Payment evidence and derives the decision using database time. Apply accepts only the exact Payment Attempt and Payment state. Completion requires exact audit and Dispatch-or-review evidence, and a deferred guard prevents an incomplete transition from committing.

The privilege provisioner removes broad runtime Payment and Payment Attempt mutation after migration 1090 and grants only the required protected functions (`backend/app/services/database_privileges/provisioner.rb:665-670,940-953`). Order confirmation can create the initial Payment target only through its own protected Order-confirmation context.

### 6.3 Test contract

`backend/spec/integration/postgresql_security_provisioning_spec.rb` defines negative actual-login attempts for direct Payment, Attempt, Dispatch and Outbox writes (`:145-148,303-335`) and exercises cash success, mismatch, replay, late settlement, distinct-connection same-key concurrency, Workforce revocation and missing-audit rollback (`:1320-1634`). The concurrency case records distinct `pg_backend_pid()` values (`:1431-1484`).

**DB-01 result:** `CLOSED_VERIFIED`. The actual-role specification connected with the provisioned runtime login and asserted `session_user = current_user`. Direct Payment mutation, Payment Attempt insertion, Dispatch insertion, Outbox insertion, private settlement-context access and direct handoff invocation all returned SQLSTATE `42501`. Removed caller-controlled function signatures returned `42883`. Legitimate cash settlement, mismatch, replay, late review, two-connection same-key settlement, concurrent Workforce revocation and missing-Audit rollback all passed. The concurrency proof observed two distinct PostgreSQL backend PIDs and retained exactly one Dispatch and one Outbox event.

## 7. Worker and recovery authority

### 7.1 Application-owned recovery decisions

`Preparation::Application::DispatchRecoveryPolicy` (`backend/app/contexts/preparation/application/dispatch_recovery_policy.rb:3-43`) owns the two-minute lease, eight-attempt budget, exact backoff sequence `5, 15, 45, 120, 300, 600, 1200, 1800`, and terminal classification vocabulary. `ScheduleDispatchIntake` applies those decisions. PostgreSQL defensively validates that requested failure and quarantine transitions are supported by locked persisted facts; it does not select a competing business policy.

### 7.2 Lease confidentiality and fencing

`ActiveRecordDispatchAttemptRepository` (`backend/app/contexts/preparation/infrastructure/persistence/active_record_dispatch_attempt_repository.rb:48-171`) uses operation-specific functions for token-free candidate listing and token-bound claim, heartbeat, success, failure and quarantine work.

Migration `20261205108000` adds immutable failure evidence, token-free candidate discovery, token-bound active snapshots, evidence-revalidating failure retention and idempotent quarantine. Migration `20261205107000` supplies claim, fixed lease expiry, heartbeat and success behavior. Heartbeat records liveness without extending the fixed expiry.

The provisioner removes worker `SELECT` on `preparation_dispatch_attempts` (`backend/app/services/database_privileges/provisioner.rb:970-976`), and the verifier checks that revocation (`backend/app/services/database_privileges/verifier.rb:603-610`). The actual-role security specification attempts base-table token reads, direct mutation, wrong/stale-token operations, heartbeat extension, false classifications, healthy-event quarantine, incorrect backoff and retry overflow (`backend/spec/integration/postgresql_security_provisioning_spec.rb:368-406,1744-2129`).

**WR-01 result:** `CLOSED_VERIFIED`. The actual worker login received `42501` for direct Attempt/Dispatch/Outbox/Ticket/Item mutation, stale or wrong-token use, premature success, false terminal classification and healthy-event quarantine. Removed caller-selected claim, quarantine and heartbeat signatures returned `42883`. The executed proof retained the exact fixed lease expiry, all eight configured backoffs, an eight-attempt ceiling and exactly-once quarantine.

**WR-02 result:** `CLOSED_WITH_LIMITATION`. Base-table `lease_token` selection returned SQLSTATE `42501`; candidate discovery was token-free; wrong, stale and replaced tokens were fenced; duplicate claims returned no lease; and only a successful claim returned its new token. The shared-login limitation below remains.

### 7.3 Accepted worker identity limitation

All worker processes share one database login. PostgreSQL therefore does not authenticate one worker process independently from another. A holder of the shared credential can compete for unleased work, and a process that obtains another process's in-memory live token can use it until expiry. ADR-0016 records this as an accepted infrastructure limitation, not an independent-worker-identity guarantee.

## 8. PostgreSQL environment and isolation

Repository requirements are:

| Component | Required repository version/evidence |
|---|---|
| Ruby | 3.4.13 (`backend/.ruby-version`, `backend/Gemfile.lock`) |
| Bundler | 2.6.9 (`backend/Gemfile.lock`) |
| Rails | 8.1.4.1 (`backend/Gemfile.lock`) |
| PostgreSQL | 18.7 (`backend/compose.yml`, ADR-0003) |
| RSpec Rails | 8.1.0 (`backend/Gemfile.lock`) |
| Packwerk | 3.3.1 (`backend/Gemfile.lock`) |

The standard local endpoint is `127.0.0.1:55432`, with `after_four_test` as the default test database. This endpoint's pre-existing container was stopped, so the campaign identified a separate disposable container, port, database and storage target before any database mutation.

The campaign rejected the pre-existing stopped `backend-database-1`/`backend_after_four_postgres` resources because their retained data was not safely disposable. It created only:

| Resource | Isolated value |
|---|---|
| Compose project | `after_four_pos2e_closure_99e4f76` |
| Container | `after_four_pos2e_closure_99e4f76-database-1` |
| Image/server | `postgres:18.7`; server `18.7 (Debian 18.7-1.pgdg13+2)` |
| Host binding | `127.0.0.1:55439`; port verified unused before creation |
| Test database | `after_four_pos2e_closure_test` |
| Credentials | repository test-only `postgres/postgres` |
| Volume | `after_four_pos2e_closure_99e4f76_after_four_postgres` |
| Client tools | Homebrew PostgreSQL 18.7 `psql`, `pg_dump` and `createdb` |

Before preparation the server contained only `postgres`, `template0` and `template1`. `RAILS_ENV=test db:prepare` created only the named test database. Before cleanup there were no leaked `afb_*`/`after_four_*` roles, no migration-evidence databases and no idle-in-transaction sessions. `docker compose ... down --volumes --remove-orphans` removed the campaign container, volume and network; port 55439 became free. All pre-existing containers and volumes remained present.

## 9. Actual-role verification

`bundle exec rspec spec/integration/postgresql_security_provisioning_spec.rb` passed **8 examples, 0 failures**, seed `46806`, in 32.63 seconds (34.67 seconds wall time). It used provisioned login passwords and new connections, not merely application mocks or an unqualified `SET ROLE` substitution.

The executed checks covered:

- actual runtime and worker login identity;
- exact runtime/worker grants and base-table revocations;
- function owners, security mode, fixed search paths and `PUBLIC` revocation;
- provisioner idempotence and rollback on injected provisioning failure;
- verifier detection of intentionally altered POS 2E function security/search-path attributes;
- direct runtime Payment/Attempt/Dispatch/Outbox fabrication attempts;
- direct worker Attempt/token and business-table mutation attempts;
- legitimate cash settlement, replay, review and rollback;
- token-free discovery, claim, fixed lease, fencing, retry and quarantine; and
- distinct-connection settlement concurrency.

The relevant denied operations returned the exact asserted SQLSTATEs: `42501` for insufficient privilege or failed protected authority and `42883` for removed caller-controlled signatures. Constraint-enforced unrelated retained-table cases used their separately asserted `23514` codes. No verifier rule was weakened.

## 10. Migration and schema compatibility

Migrations 1070, 1080 and 1090 are forward-only. Their source uses bounded lock/statement timeouts, deterministic locking and preflight rejection instead of fabricating historical settlement, actor, audit, Dispatch, Ticket, Item or recovery evidence.

`backend/spec/integration/pos2e_preparation_migration_spec.rb` defines compatible populated migration, incompatible 1070 handoff rejection, compatible migration through 1090, incompatible 1080 history rejection and lock-timeout coverage. `backend/spec/integration/catalog_schema_equivalence_spec.rb` reconstructs the schema from migrations and compares it semantically with committed `structure.sql`.

`bundle exec rspec spec/integration/pos2e_preparation_migration_spec.rb` passed **14 examples, 0 failures**, seed `56554`, in 41.78 seconds. It covered empty and compatible populated migration, incompatible 1070/1080 history, atomic abort, data preservation and lock-timeout behavior without fabricated historical evidence.

`bundle exec rspec spec/integration/catalog_schema_equivalence_spec.rb` passed **1 example, 0 failures**, seed `17697`. A separate PostgreSQL 18.7 `db:schema:dump` written outside the repository was byte-identical to committed `db/structure.sql`; both had SHA-256 `fa81361a7bab5473322a87660425a1c430b16b5d85e3ecbc4cbf0c142f93e31f`. The temporary dump was removed.

The migrations set bounded lock and statement timeouts and the full forward sequence executed successfully. A dedicated forced statement-timeout overrun and a separate 1090 lock-contention injection are not present in the current focused specification; this is recorded as a verification limitation rather than a demonstrated migration defect.

The required deployment sequence is the ADR-0016/recovery-runbook barrier: stop settlement and intake, drain transactions and active leases, retain a verified checkpoint, apply forward migrations in order, deploy matching code, converge privileges, run actual-role probes, and only then resume. Old and new binaries are not dual-running compatible across the authority switch.

## 11. Separate-connection concurrency and transaction integrity

The security and Preparation integration specifications use distinct-connection settlement, claim and intake cases. These are distinguished below from sequential simulation and cover duplicate handoff suppression, rollback, concurrent claims, stale fencing, quarantine, Ticket/Item uniqueness and snapshot replay.

The focused transaction/concurrency command passed **28 examples, 0 failures**, seed `30158`, in 4.00 seconds. It included concurrent cash confirmation, Payment rollback, ordering transaction failure evidence, Order transition contention, two independent Preparation consumers, worker claim races, lease expiry/reclaim, stale-worker fencing, recovery/quarantine behavior, Ticket/Item uniqueness and intake transaction recovery. The actual-role suite separately proved same-key settlement with two distinct backend PIDs and one Dispatch/Outbox pair.

PostgreSQL emitted one `there is no transaction in progress` warning from an intentional rollback/cleanup path; no example failed and the full suites reproduced the same benign warning.

## 12. Full verification matrix

The repository testing standard requires randomized RSpec order and SimpleCov reporting. Every command below exited successfully after any explicitly recorded environment-only retry:

| Check | Required command or scope | Result |
|---|---|---|
| Full backend suite | `bundle exec rspec` | 1,009 examples, 0 failures; seed `35470`; 258.35s wall; line 92.56%, branch 69.45% |
| Historical failure seed | `bundle exec rspec --seed 9230` | 1,009 examples, 0 failures; 261.04s wall; line 92.56%, branch 69.45% |
| POS 2E focused | Domain/Application/Infrastructure/request/job/integration set | 126 examples, 0 failures; seed `37365`; 58.04s wall |
| Actual-role security | `spec/integration/postgresql_security_provisioning_spec.rb` | 8 examples, 0 failures; seed `46806`; 34.67s wall |
| Migration compatibility | `spec/integration/pos2e_preparation_migration_spec.rb` | 14 examples, 0 failures; seed `56554`; 43.78s wall |
| Schema equivalence | `spec/integration/catalog_schema_equivalence_spec.rb` | 1 example, 0 failures; seed `17697`; 5.03s wall; byte-identical dump |
| Architecture | `bundle exec rspec spec/architecture` | 68 examples, 0 failures; seed `43745`; 3.65s wall |
| POS 2B disposable proofs | `B2_DATABASE_PROOF_AUTHORIZED=1 bundle exec rspec --tag b2_database` | 23 examples, 0 failures; seed `1412`; 48.38s wall |
| POS 2C focused regression | Catalog domain/request/integration set | 148 examples, 0 failures; seed `38970`; 75.82s wall |
| POS 2D focused regression | Orders domain/request/integration set | 180 examples, 0 failures; seed `4895`; 32.60s wall |
| Identity and Workforce | Domain/request/integration set | 150 examples, 0 failures; seed `14402`; 20.34s wall |
| Deployment contracts | `bundle exec rspec spec/deployment` | 13 examples, 0 failures; seed `32137`; 1.04s wall |
| Packwerk | `bundle exec packwerk validate`; `bundle exec packwerk check` | Valid; 863 files, no offenses or stale violations |
| Zeitwerk | `bundle exec rails zeitwerk:check` | Eager load passed |
| RuboCop | `bundle exec rubocop` | 874 files, no offenses |
| Brakeman | exact quiet/fail-on-warning command | Rails 8.1.4.1, Brakeman 8.1.1; 0 errors, 0 warnings |
| Bundler Audit | `bundle exec bundler-audit check --update` | Advisory commit `254155b09d7c1257dea60a9b4e7dbc108a95e732`; no vulnerabilities |
| Documentation | verifier and status-validator test | 259 documents/35 declarations; 4 runs/5 assertions; passed |
| Frontend | Node 24.22.1 typecheck, Oxlint and Vite build | All passed; Vite transformed 2,343 modules |

### 12.1 Executed command record

Database-backed backend commands used this exact environment prefix:

```text
env -u DATABASE_URL -u RUNTIME_DATABASE_URL -u MIGRATION_DATABASE_URL -u PROVISIONING_DATABASE_URL -u IDENTITY_AUTHENTICATION_DATABASE_URL -u PREPARATION_WORKER_DATABASE_URL PATH=/opt/homebrew/opt/postgresql@18/bin:/Users/tad/.rbenv/shims:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin RAILS_ENV=test POSTGRES_HOST=127.0.0.1 POSTGRES_PORT=55439 POSTGRES_USER=postgres POSTGRES_PASSWORD=postgres POSTGRES_TEST_DATABASE=after_four_pos2e_closure_test
```

The command suffixes were:

```text
/Users/tad/.rbenv/shims/bundle exec rails db:prepare
/Users/tad/.rbenv/shims/bundle exec rspec spec/integration/postgresql_security_provisioning_spec.rb
/Users/tad/.rbenv/shims/bundle exec rspec spec/integration/pos2e_preparation_migration_spec.rb
/Users/tad/.rbenv/shims/bundle exec rspec spec/integration/catalog_schema_equivalence_spec.rb
/Users/tad/.rbenv/shims/bundle exec rspec spec/services/payments/concurrent_confirmation_spec.rb spec/services/payments/transaction_recovery_spec.rb spec/integration/payment_database_integrity_concurrency_spec.rb spec/integration/ordering_transaction_failure_evidence_spec.rb spec/integration/preparation_dispatch_intake_spec.rb spec/domains/preparation/infrastructure/retry_dispatch_concurrency_spec.rb spec/domains/preparation/infrastructure/transaction_recovery_spec.rb spec/domains/orders/infrastructure/transactions/order_operations_concurrency_spec.rb
/Users/tad/.rbenv/shims/bundle exec rspec
/Users/tad/.rbenv/shims/bundle exec rspec --seed 9230
B2_DATABASE_PROOF_AUTHORIZED=1 /Users/tad/.rbenv/shims/bundle exec rspec --tag b2_database
/Users/tad/.rbenv/shims/bundle exec rspec spec/domains/preparation spec/domains/orders/application/queries/get_preparation_snapshot_spec.rb spec/domains/orders/infrastructure/persistence/active_record_preparation_snapshot_reader_spec.rb spec/domains/payments/application/use_cases/confirm_settlement_spec.rb spec/domains/payments/infrastructure/settlement_persistence_spec.rb spec/integration/pos2e_preparation_migration_spec.rb spec/integration/preparation_dispatch_intake_spec.rb spec/integration/preparation_execution_concurrency_spec.rb spec/integration/preparation_request_dispatch_spec.rb spec/jobs/preparation_dispatch_intake_jobs_spec.rb spec/requests/preparation_ticket_reads_spec.rb spec/services/payments/concurrent_confirmation_spec.rb spec/services/payments/confirm_cash_spec.rb spec/services/payments/transaction_recovery_spec.rb
/Users/tad/.rbenv/shims/bundle exec rspec spec/architecture
/Users/tad/.rbenv/shims/bundle exec rspec spec/deployment
/Users/tad/.rbenv/shims/bundle exec rspec spec/domains/catalog spec/integration/audited_catalog_administration_spec.rb spec/integration/catalog_concurrency_spec.rb spec/integration/catalog_database_integrity_spec.rb spec/integration/catalog_isolation_spec.rb spec/integration/catalog_migration_atomicity_spec.rb spec/integration/catalog_migration_lifecycle_spec.rb spec/integration/catalog_price_actor_migration_spec.rb spec/integration/catalog_price_publication_concurrency_spec.rb spec/integration/catalog_schema_equivalence_spec.rb spec/integration/catalog_schema_spec.rb spec/integration/organization_audit_evidence_empty_catalog_spec.rb spec/requests/catalog_administration_spec.rb spec/requests/catalog_commercial_reads_spec.rb
/Users/tad/.rbenv/shims/bundle exec rspec spec/domains/orders spec/integration/order_audit_contract_spec.rb spec/integration/order_branch_integrity_spec.rb spec/integration/order_item_database_integrity_spec.rb spec/integration/order_repricing_acceptance_evidence_spec.rb spec/integration/ordering_transaction_failure_evidence_spec.rb spec/requests/pos_order_operations_spec.rb spec/requests/pos_order_reads_spec.rb spec/requests/pos_order_reads_staff_spec.rb
/Users/tad/.rbenv/shims/bundle exec rspec spec/domains/identity spec/domains/workforce spec/integration/audited_employee_creation_spec.rb spec/integration/identity_authentication_schema_spec.rb spec/integration/identity_authorization_schema_spec.rb spec/integration/pos_authorization_migration_lifecycle_spec.rb spec/integration/pos_authorization_schema_equivalence_spec.rb spec/integration/pos_authorization_schema_spec.rb spec/integration/workforce_employee_migration_lifecycle_spec.rb spec/requests/identity_sessions_spec.rb
```

Static and documentation commands were:

```text
/Users/tad/.rbenv/shims/bundle exec packwerk validate
/Users/tad/.rbenv/shims/bundle exec packwerk check
/Users/tad/.rbenv/shims/bundle exec rails zeitwerk:check
/Users/tad/.rbenv/shims/bundle exec rubocop
/Users/tad/.rbenv/shims/bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error
/Users/tad/.rbenv/shims/bundle exec bundler-audit check --update
/Users/tad/.rbenv/shims/ruby script/verify_documentation.rb
/Users/tad/.rbenv/shims/ruby script/pos_milestone_2b_current_status_validator_test.rb
/Users/tad/.rbenv/shims/ruby script/verify_ci_workflow_security.rb
PATH=/opt/homebrew/opt/node@24/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin npm run typecheck
PATH=/opt/homebrew/opt/node@24/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin npm run lint
PATH=/opt/homebrew/opt/node@24/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin npm run build
```

The initial frontend commands accidentally resolved a broken Homebrew Node 25.6.0 binary and stopped before project code because `libsimdjson.29.dylib` was absent. Re-running with the installed repository-required Node 24.22.1 toolchain passed. This was a local tool-resolution failure, not a product or test assertion failure. Playwright was not run because PR #195 and the authorized reconciliation do not change frontend behavior and POS 2E frontend integration remains deferred.

## 13. Architecture and regression assessment

Source placement remains consistent with ADR-0011 and ADR-0012: Application owns business decisions and transaction orchestration; Infrastructure owns persistence adapters; PostgreSQL enforces authority, provenance, fencing and integrity; Presentation does not acquire business authority; and Preparation consumes explicit Orders and Organization Application contracts rather than another context's Active Record models.

The PR #195 change is bounded to settlement/Preparation authority and associated tests/documentation. It does not authorize inventory, recipes, station capacity, cancellation, remake, bank-settlement runtime authority, frontend work or other roadmap expansion.

The executed architecture suite found no unauthorized cross-context infrastructure dependency or Layered DDD regression. Focused POS 2B, POS 2C, POS 2D, Identity and Workforce suites passed in addition to both full-suite runs. Frontend typecheck, lint and build passed under Node 24.22.1. No accidental expansion into inventory, recipe, station capacity, cancellation, remake, runtime bank-transfer authority or frontend POS 2E scope was found.

## 14. Closure matrix

| Finding | Source-level assessment | Final status |
|---|---|---|
| DB-01 | Protected settlement context and contracted runtime grants close the ordinary SQL fabrication path | `CLOSED_VERIFIED` |
| WR-01 | Application policy plus persisted-evidence validation closes caller-selected terminal outcomes | `CLOSED_VERIFIED` |
| WR-02 | Worker base Attempt read removed; discovery token-free; operations token-fenced | `CLOSED_WITH_LIMITATION` — shared-login limit retained |
| DOC-01 | PR #195 integration state and validator reconciled | `CLOSED_VERIFIED` |
| DOC-02 | Backend README capability statements reconciled | `CLOSED_VERIFIED` |
| Migration compatibility | Forward-only fail-closed tests and schema equivalence passed | `CLOSED_WITH_LIMITATION` — coordinated deployment barrier remains mandatory |
| Recovery ownership | Application policy and SQL evidence/integrity split passed source and regression checks | `CLOSED_VERIFIED` |
| Test reliability | Both random seed 35470 and former failing seed 9230 passed all 1,009 examples | `CLOSED_VERIFIED` |

## 15. Findings and limitations

### DOC-01 — stale integrated status

1. **Finding ID:** `DOC-01`.
2. **Severity:** LOW.
3. **Status:** `CLOSED_VERIFIED`.
4. **Affected component:** ADR/status/API/research documentation and the current-status validator.
5. **Exact evidence:** campaign-start text in ADR-0015 line 12, POS status lines 11–21, project register lines 9–17/29–30/39, API contract line 200, the authority-completion record lines 5–8, and validator lines 6–30 required PR #194 plus an unmerged PR #195 candidate.
6. **Reproduction:** compare those original declarations and validator constants with Git HEAD/merge `99e4f76b8127f6374f13bf5a3040373f13cf06ce`.
7. **Expected behavior:** record PR #195 as merged while preserving deployment, Operational Acceptance, First Branch and Production boundaries.
8. **Actual behavior:** current-status surfaces described the integrated work as pending or unmerged.
9. **Impact:** future reviews and planning could select the wrong integration baseline; runtime behavior was unaffected.
10. **Origin:** candidate-state text became stale when PR #195 merged; no runtime source defect was introduced.
11. **Corrective action:** the authorized documentation and validator declarations now identify PR #195 and its merge SHA, retain historical chronology and explicitly deny deployment/Production inference.
12. **Regression verification:** current-status validator test passed 4 runs/5 assertions; documentation verifier passed 259 documents/35 declarations; stale-state search and `git diff --check` passed.

### DOC-02 — stale Backend README capability statements

1. **Finding ID:** `DOC-02`.
2. **Severity:** LOW.
3. **Status:** `CLOSED_VERIFIED`.
4. **Affected component:** `backend/README.md`.
5. **Exact evidence:** campaign-start README lines 103 and 125 said Payment settlement and Preparation consumer/business jobs were absent, while `PaymentComposition.confirm_cash`, `SchedulePreparationDispatchIntakeJob` and `ConsumePreparationDispatchOutboxJob` existed.
6. **Reproduction:** compare the original README capability exclusions with the cited composition and job source.
7. **Expected behavior:** describe protected runtime cash settlement and the implemented Preparation jobs while excluding runtime bank transfer, deployment and operational qualification.
8. **Actual behavior:** the README excluded all settlement and said no consumer/business Preparation job existed.
9. **Impact:** contributor capability assessment was misleading; runtime behavior was unaffected.
10. **Origin:** inherited pre-PR #195 documentation.
11. **Corrective action:** the README now records the exact implemented cash/job boundary and retains every future/operational exclusion.
12. **Regression verification:** documentation verification, source cross-check, full backend suites, focused POS 2E suite and `git diff --check` passed.

### Accepted limitations

- Worker processes share one database login; independent process identity is not implemented.
- Cash is the only bounded ordinary-runtime settlement authority; bank-transfer authority is not activated.
- Database owner, migration and administrative principals are outside ordinary runtime guarantees.
- The authority change requires a stop/drain/migrate/deploy/provision/probe barrier and is not rolling compatible.
- Local verification cannot establish Production credential custody, backup/restore success, monitoring ownership, capacity, incident response, operational acceptance, First Branch readiness or Production Authorization.

## 16. Unverified checks

Repository engineering verification is complete except for checks that are outside this campaign or have no dedicated existing test:

- no Production or shared database rehearsal, deployment, credential, role, monitoring, backup/restore or operational exercise was performed;
- no dedicated forced statement-timeout overrun or migration-1090-specific lock-contention injection exists, although timeout configuration, the complete forward path, incompatible-history aborts and 1080 locking passed;
- Playwright was not run because no frontend behavior changed and POS 2E frontend integration remains deferred; and
- independent worker-process authentication cannot be verified because the current infrastructure intentionally uses one shared worker database login.

## 17. Production and deployment boundary

This campaign performs repository engineering verification only. It authorizes no Production database access, migration, deployment, credential or role change, backup/restore operation, infrastructure change, monitoring qualification, Operational Acceptance, First Branch launch or Production Authorization.

## 18. Final verdict and next action

**Final verdict:** `POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS`.

PR #195 is correctly integrated. DB-01 and WR-01 are closed under actual provisioned database-login behavior. WR-02 is closed for ordinary worker SQL with the accepted shared-login/in-memory-token limitation. Runtime and worker privileges, settlement-to-Preparation atomicity, evidence-based recovery/quarantine, forward migrations, schema equivalence, separate-connection concurrency, full randomized backend behavior, POS 2B/2C/2D regressions and documentation reconciliation all passed the executed checks.

No additional corrective runtime implementation is necessary on the evidence reviewed. The next action is Owner review of this uncommitted documentation diff. Any future deployment must separately execute the ADR-0016 stop/drain/checkpoint/migrate/deploy/provision/probe barrier and satisfy operational, monitoring, backup/restore, credential and Production authorization gates. This verdict does not grant any of those authorities.

