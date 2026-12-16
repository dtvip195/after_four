# AFTER FOUR Platform Administration Architecture Debt and Governance Remediation Completion Report

> **2026-12-16 historical notice:** ADR-0027 supersedes every admission-voting and initial-only claim
> below. The record remains evidence of its 2026-12-06 run; it is not current policy or current test
> evidence. Non-admission lifecycle governance remains under amended ADR-0021.

**Document status:** SUPERSEDED
**Outcome:** `PARTIALLY_COMPLETE`  
**Document ID:** `AF-PLATFORM-ADMIN-REMEDIATION-COMPLETE-001`  
**Date:** 2026-12-06  
**Repository baseline:** `development` at `8078afaa6dc244d655d04e5bb0e6018b45aa5489`

## 1. Executive result

The authorized application work is complete. The High Layered-DDD finding is remediated with context-owned Application contracts and architecture enforcement. The approved `qualified-majority-v2` policy is implemented for new proposals without a Primary Owner, hidden hierarchy, Root vote, Root business-data bypass or fabricated consent. The audited lifecycle now covers exact final-Owner denial, invitation expiry and re-invitation, departure, suspension, emergency review, removal, restoration, concurrency, replay, expiry and retained `provisional-v1` evidence.

The campaign outcome is nevertheless `PARTIALLY_COMPLETE`. During an earlier full-suite run, Rails test schema maintenance advanced the normal local `after_four_test` database from `20261206153000` to the irreversible governance activation migration `20261206154000`. No explicit normal-database migration command was issued, but the database changed and the mandatory “no normal database migration” confirmation is therefore impossible. Corrective migrations `20261206155000` and `20261206156000` were not applied there. Restoring or recreating that normal test database is destructive and requires separate authorization; it was not attempted.

No approved-policy contradiction remains and no new Owner governance decision is required.

## 2. Exact final policy

`qualified-majority-v2` is the only approved policy selected for new proposals. Each active Brand Owner has equal status and one vote per immutable eligible-membership snapshot. Root is never an Owner, voter, tie-breaker or source of ordinary Brand authority.

| Action | Eligible authority and threshold | Root boundary | Timing |
|---|---|---|---|
| Initial appointment | Root-only empty-Brand workflow; no Owner vote | target-bound Root step-up | exact invitation expires at 72 hours |
| Add Owner | all active memberships; `ceil(2n/3)`; sole Owner may add the second | notification only | 48-hour notice; 7-day proposal expiry |
| Voluntary departure | signed self-request; zero other votes | no vote or veto | 72-hour cancellable cooling-off; 7-day proposal expiry |
| Routine suspension | active non-target memberships; `floor(n/2)+1` | none | 24-hour notice; 7-day proposal expiry |
| Emergency suspension | proposing non-target Owner starts; `floor(n/2)+1` review | mandatory security countersign applies temporary containment | immediate containment; auto-restore by 72 hours without majority ratification |
| Permanent removal | active non-target memberships; `ceil(2n/3)` | mandatory permanence/security countersign | 72-hour notice; 7-day proposal expiry |
| Restore suspension | active non-target memberships; `floor(n/2)+1` | required only if Root countersigned the suspension | no artificial delay; 7-day proposal expiry |

The target never votes on its own change. Silence is abstention. Rejection is terminal only when the remaining electorate cannot reach the threshold or when Root rejects a required countersign. Every proposal preserves policy, electorate, threshold, proposer, target, reason, timing and correlation evidence. Decisions preserve identity, membership, session, assurance, reason and time. Execution locks and revalidates the affected state; the first valid terminal transition wins.

The final active Owner cannot depart, be suspended or be removed. A sole Owner departure request returns HTTP 409 `final_owner_continuity_required`, creates no proposal/decision/notification, and records one explicit denial audit event. The Owner must activate another equal Owner before submitting the signed request. That is a continuity eligibility precondition, not another Owner vote or Root veto, and applies equally to closed Brands.

Unaccepted Owner invitations admit tokens only while `expires_at > now`. At the exact deadline, reconciliation marks the invitation `expired` and its never-active membership `revoked`, leaves `effective_from` and `accepted_at` null, records the exact system transition/audit reason, and permits same-identity re-invitation or re-proposal with an incremented generation and predecessor link. Exact command-time reconciliation prevents a worker-tick deadlock; the recurring job handles unattended expiry.

Existing `provisional-v1` records remain retired-policy evidence and resolve only under their original unanimous snapshot and Root requirement. No migration invents approvals or rewrites historical proposal/decision evidence.

## 3. Architecture remediation

The original root coordinators directly referenced Organization, Identity, Workforce, Platform Administration, Notification and Audit persistence records. The implemented boundary is now:

- Organization owns Brand/Organization/Branch directory lifecycle and scope through `AdministerPlatformDirectory` and `PlatformDirectoryRepository`.
- Identity owns privileged identities, workforce identities and Owner governance through `PrivilegedIdentityAdministration`, `WorkforceIdentityAdministration`, `OwnerGovernanceRepository` and `OwnerGovernanceLifecycle`.
- Workforce owns invitations, delegation and assignment termination through `AccessAdministration`.
- Platform Administration owns the local transaction boundary, append-only audit trail and controlled-support grant store.
- Platform Notifications owns publication, delivery state and publication inspection.
- Root composition coordinates immutable snapshots through those Application contracts and contains no foreign persistence constants or record manipulation.

The local modular monolith retains one ambient Active Record transaction. That is not a distributed-transaction promise; a future service split still needs an outbox/saga design. Architecture tests reject Rails/Active Record from Identity governance Application code and reject context Infrastructure constants from the Root/Owner coordinators.

The Medium frontend finding is bounded by `use-owner-administration-controller.ts` and `use-platform-administration-data.ts`, which own server synchronization, selected-scope state, stale-response suppression and command lifecycle. The Low duplicated-security finding is resolved by the pure `Identity::Infrastructure::Security::SecretVerifier`; Root/Owner ceremony and policy behavior remain separate.

## 4. Governance and security corrections

- Exact final-Owner denial and UI command suppression, including closed Brands.
- Signed voluntary departure has no Owner vote or Root decision; Root identity suspension cannot veto it.
- Table-driven `n=1..4` thresholds for add/remove and suspend/restore, plus emergency review behavior.
- Snapshot revalidation locks eligible membership/identity rows and supersedes changed-state execution.
- Emergency review rejection/expiry restores containment; exact review deadlines fail closed.
- Root countersign is action/target bound, state restricted, unique and replay protected.
- Final denials, invitation expiry and terminal governance transitions preserve auditable evidence.
- Real multi-Brand memberships remain separate electorates.
- A valid Root session remains denied at a representative Order business-data endpoint.
- Unaccepted invitations no longer leave an invited membership that permanently blocks initial appointment or add-target re-proposal.
- Proposal updates advance time monotonically even under an exact frozen clock.

Corrective migrations were added without rewriting migration history:

- `20261206155000_allow_rejected_emergency_governance_reviews.rb` permits the implemented `under_review → rejected` evidence transition.
- `20261206156000_allow_unaccepted_owner_invitation_revocation.rb` permits only the exact never-accepted invitation revocation shape.

The first four Platform migrations round-trip semantically in an isolated database. Governance activation `20261206154000` is intentionally irreversible. Both corrective migrations round-trip on an empty isolated schema; the invitation correction fails closed if rolled back after incompatible expiry evidence exists.

## 5. Verification evidence

All final application/database verification below used explicitly named disposable PostgreSQL databases at `127.0.0.1:55432` and migration `20261206156000`.

| Check | Final result |
|---|---|
| Governance-focused architecture/policy/lifecycle/reconciliation/concurrency/migration/schema/request suite | 81 examples, 0 failures; seed `22762` |
| Full Rails suite | 1,138 examples, 0 failures; seed `15229`; 5m54s |
| Full-suite coverage | 89.62% line (17,757/19,813); 66.32% branch (3,636/5,482) |
| Actual-thread governance script/spec | same-target proposal, duplicate decision and overlapping departure races passed |
| Retained-v1 migration fixture | pre-activation proposal/decision migrated and resolved under `provisional-v1` |
| Mock Playwright scope regressions | 2 passed; 5.5s |
| Fresh real Rails/Vite/Chromium lifecycle | 1 passed; 21.7s total / 20.8s scenario; retries disabled |
| RuboCop | 1,107 files; no offenses |
| Packwerk | 1,093 files; no offenses or stale violations |
| Zeitwerk | eager load passed |
| Brakeman | 80 checks; 0 warnings/errors |
| Bundler Audit | 1,427 advisories; no vulnerabilities |
| Frontend typecheck/lint | passed |
| Frontend production build | 2,384 modules; main 455.52 kB / 134.89 kB gzip |
| npm audit | 0 vulnerabilities |
| Documentation verifier | 308 Markdown documents and 43 canonical declarations passed |

The browser scenario used real Rails endpoints, PostgreSQL, cookies, CSRF and Chromium virtual WebAuthn authenticators. It is not physical-authenticator, real-provider or Production evidence.

The first post-review browser rerun reached completed Root recovery but Chromium rejected the final virtual-authenticator assertion locally before sending verification to Rails. The stale revoked simulator was removed from the scenario, a fresh disposable database was built, and the complete no-retry scenario passed. This was test-harness stabilization, not a server authentication acceptance or product bypass.

A clean randomized full-suite diagnostic at seed `44799` exposed one order-sensitive failure in the pre-existing PostgreSQL security-provisioning example. The exact example immediately passed alone on its own fresh database, and the final clean full suite passed at the recorded seed. This is retained as test-harness evidence rather than represented as a governance or recovery failure.

## 6. Changed-file inventory

The worktree predates this campaign and remains intentionally dirty. The closing inventory records 67 modified tracked files, 237 individual untracked files (including the inventory itself), zero staged entries and 304 total porcelain entries. The exact per-file porcelain list is [the changed-file inventory](after_four_platform_administration_remediation_changed_file_inventory.txt); no inherited change was discarded or staged. Campaign-owned changes are concentrated in these paths:

| Area | Files / paths |
|---|---|
| Root composition boundaries | `backend/app/composition/{platform_administration_repository,brand_owner_administration_repository,identity_administration_composition,organization_platform_directory_composition,platform_administration_persistence_composition,owner_governance_lifecycle,owner_invitation_reconciliation}.rb` and notification/security relays |
| Identity contracts and governance | `backend/app/contexts/identity/application/{contracts,ports,use_cases}/`, `domain/policies/equal_owner_governance_policy.rb`, the three Active Record administration/governance adapters, WebAuthn adapters and `infrastructure/security/secret_verifier.rb` |
| Organization/Workforce/Platform contracts | Platform directory Application/Infrastructure files; Workforce access Application/Infrastructure files; `backend/app/contexts/platform/{administration,notifications}/` |
| Presentation/jobs | Platform/Owner/notification controllers and concerns; `reconcile_owner_governance_job.rb`; notification jobs/mailers/views |
| Database/scripts | Platform migrations `20261206150000` through `20261206156000`; `db/structure.sql`; legacy and concurrency verification scripts |
| Backend tests | policy/lifecycle/recovery/notifications/request specs; Platform migration/schema/concurrency specs; `spec/architecture/i1_dependency_spec.rb`; disposable migration support |
| Frontend | Owner and Platform administration feature trees, especially the two synchronization hooks; routing/navigation; two Playwright specs and support |
| Canonical/operational documents | ADR-0020, ADR-0021, Platform Administration/API/UI documents, architecture investigation, edge-case matrix, verification, known limitations and this completion report |

## 7. Remaining limitations and external dependencies

- The normal `after_four_test` schema-maintenance incident cannot be undone under this authorization. This is the only reason the campaign outcome is not `COMPLETE`.
- The normal development database remains intentionally behind Platform migrations and retains 57 Price rows: two verified creators and 55 deliberately unverified creators. No creator evidence was inferred or fabricated.
- No physical authenticator/custody drill, real Resend delivery, DNS/SPF/DKIM/DMARC, Production deployment/database operation, managed HA/PITR/KMS/SIEM, penetration test or privacy/legal review was performed.
- Named Root recovery custodians and a human recovery exercise remain Production prerequisites.
- A future context service split requires distributed consistency design; the current transaction boundary is local only.
- The PostgreSQL security-provisioning example has one observed random-order sensitivity; its isolated rerun and the final full-suite run passed, but the harness interaction remains separate test-infrastructure debt.

## 8. Guardrail and handoff record

- Git branch and HEAD remained `development` / `8078afaa6dc244d655d04e5bb0e6018b45aa5489`.
- No stage, commit, push, merge, pull, reset, clean, stash or branch switch was performed.
- No Production deployment, Production database operation, provider activation, DNS change or purchase occurred.
- Normal development and Production databases were not migrated or mutated.
- The normal test database was advanced by Rails automatic test schema maintenance as disclosed in §1; therefore an unqualified no-normal-database-migration confirmation is not made.
- Final Rails verification used `after_four_platform_remediation_final_20261206`; fresh browser verification used `after_four_platform_remediation_e2e_final_20261206`.
- The E2E and final Rails disposable databases were dropped after their passing runs and verified absent on the project PostgreSQL server. The same names were also absent on the default local PostgreSQL port.
- One empty same-named disposable database was briefly created on the default local PostgreSQL port `5432` after a client-port mismatch, then immediately dropped and verified absent; it contained no tables or data.
- Documentation verification passed for 308 Markdown documents and 43 canonical declarations. The independent Spec and Standards re-reviews reported no remaining application or policy finding after disposable-database cleanup and the recovery-boundary correction. The closing worktree inventory has 67 modified tracked files, 237 individual untracked files, 0 staged entries and 304 total entries.

The exact unresolved dependency is separate authority to preserve, restore or recreate the normal local test database. No application or policy implementation work remains blocked by an Owner decision.
