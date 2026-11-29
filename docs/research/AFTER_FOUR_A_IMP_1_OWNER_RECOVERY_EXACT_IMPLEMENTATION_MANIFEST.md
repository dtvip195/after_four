# AFTER FOUR — A-IMP-1 Owner Recovery Exact Implementation Manifest

**Document status:** PROPOSED

> **Status:** `REVIEW_READY_MANIFEST_ONLY — NOT_IMPLEMENTED — NOT_ACTIVATABLE — NOT IMPLEMENTATION AUTHORIZATION`
> **Manifest:** `A-IMP-1`, version `1.2`, prepared 2026-11-28; high-risk separation decision recorded 2026-11-28
> **Implementation baseline:** integrated `development` commit `815614660c27504b3f834b9572d4e79503228d8f`, subject to the repository-sync gate in §15. The active worktree was inspected separately and was not changed except for this documentation artifact.

## 1. Authority, scope and exclusions

Controlling decisions are `ODP-ID-06`, `ODP-ID-06B` and the Owner's A-IMP-1 clarifications. Exactly one effective Owner is permitted; a Recovery Controller has no business authority; appointments are predeclared, expiring and revocable; temporary same-Owner recovery requires one Controller; and every high-risk recovery requires exactly two independent Controller functions, one separate Executor function and one separate Post-recovery Reviewer function. The Executor and Post-recovery Reviewer must be two different human individuals, the Executor cannot review their own execution, and neither Controller is silently treated as Executor or Reviewer. At least two independent proof classes are required; email/SMS alone is insufficient; mechanisms remain provider-neutral; and independent evidence, immutable Audit, notification and post-recovery review are mandatory. This high-risk separation policy is `OWNER_APPROVED` from the explicit Owner decision dated 2026-11-28. The canonical Owner cardinality rule remains [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md).

This manifest covers a dormant Domain/Application/persistence implementation and its tests. It excludes controllers, routes, UI, production provider selection, cryptographic mechanism selection, real proof collection, succession authority, permanent-incapacity successor selection, offline fallback, runtime wiring, Audit catalog registration, activation, deployment and production use. It grants no Owner, Branch Manager or Workforce authority.

## 2. Verified current seams

Existing Identity authorization is read-oriented: [`RoleAssignment`](../../backend/app/contexts/identity/domain/entities/role_assignment.rb), [`UserEmployeeLink`](../../backend/app/contexts/identity/domain/entities/user_employee_link.rb), [`TrustedAuthorizationContext`](../../backend/app/contexts/identity/application/contracts/trusted_authorization_context.rb), and [`AuthorizeBusinessOperation`](../../backend/app/contexts/identity/application/use_cases/authorize_business_operation.rb). Authentication has a session store and password-change revocation, but no identity-proof provider, action-bound step-up, controller appointment, recovery state machine, Owner-role persistence, recovery notification, or Organization-level Audit adapter. [`IdentityComposition`](../../backend/app/composition/identity_composition.rb) wires only authentication/session functions. The Identity package currently depends only on Organization.

The current schema has `users` and authentication sessions but no `role_assignments`, `user_employee_links`, controller, recovery-attempt, participant, or proof-reference tables. The effective Owner rule therefore exists as Domain policy evidence, not a production persistence guarantee.

## 3. State and policy model

### 3.1 Controller appointment

An appointment identifies one User, one Organization, approving effective Owner, approval provenance, `effective_from`, `effective_until`, lifecycle status, revocation/compromise facts and lock version. Appointment authority requires a trusted current effective Owner and a separately issued, action-bound step-up approval. Eligibility rejects the affected Owner account, expired/revoked/compromised appointments, organizational mismatch and any material conflict. Appointment confers only `recovery_controller`; it is never a `RoleAssignment` and cannot satisfy ordinary business authorization. Controller appointment alone never establishes Executor or Post-recovery Reviewer eligibility.

Renewal creates a successor appointment record; it does not extend history in place. Revocation/compromise closes eligibility prospectively and invalidates unconsumed controller approvals. Attempts depending on a newly ineligible controller return to a fail-closed review state or expire; no alternate controller is substituted implicitly.

### 3.2 Recovery attempt state machine

States are `requested -> evidence_pending -> controller_review -> execution_authorized -> restored_restricted -> post_review_pending -> completed`, with terminal `rejected`, `expired`, and `abandoned`. A versioned attempt has one stable idempotency key, recovery class, affected Owner, Organization, expiry and optimistic lock.

- `temporary_same_owner`: same Owner identity only; one eligible independent Controller; executor may not be the Controller; two independent proof classes.
- `compromised_owner` and `unavailable_owner`: two distinct human Controller identities, each backed by its own independently eligible appointment and its own distinct disposition; one explicitly eligible Executor; one explicitly eligible Post-recovery Reviewer; and two independent proof classes. A second appointment or disposition for the same human never satisfies the two-Controller threshold. Executor and Reviewer are different human individuals. Neither Controller is inferred to fill either other role. Whether a Controller may be separately authorized and proven eligible to hold one of those roles remains unresolved; until a later decision establishes the applicable overlap rule, any such overlap fails closed.
- `permanent_incapacity`: may preserve evidence in `evidence_pending`, but cannot select a successor or enter `execution_authorized` without qualified professional input and a separate Owner governance decision.
- no eligible Controller: remain locked and fail closed. There is no emergency or email/SMS bypass.

Every transition checks Organization, current state/version, unexpired attempt, live appointments, participant separation, fresh unconsumed proof references and required prior Audit/notification results. For a high-risk attempt, `execution_authorized` requires two different Controller user identities, two different eligible appointment identities and two separately recorded Controller dispositions, plus explicit assignment of an eligible Executor and a different eligible Reviewer. A transaction locks the attempt and both appointment rows in deterministic UUID order, then rechecks appointment effectiveness, human-identity inequality, independence and disposition uniqueness before state advancement. Concurrent submissions by the same human, through duplicate appointments or retry paths, can contribute at most one Controller disposition. Restoration records the Executor before entering `restored_restricted`; only afterward may the Reviewer begin review. `completed` requires a successful review disposition from that assigned Reviewer. Missing, failed or incomplete review leaves the attempt in `post_review_pending` or a separately authorized containment state and never silently marks it complete. Only one nonterminal attempt may exist for an affected Owner/Organization; a partial unique constraint and row locks enforce this. Repeated identical commands return the original result; reuse with different facts is an integrity conflict. Timeouts never imply approval.

Restoration may restore access to the same effective Owner only and must not insert a second Owner assignment. The assigned Executor invokes a provider-neutral credential/session recovery port, revokes existing sessions, and leaves sensitive Owner/recovery/Audit administration blocked until the distinct assigned Reviewer completes the later independent review. The Reviewer cannot execute, approve their own execution, or review before restoration evidence commits. Any state-changing command, Audit append, and durable notification intent must be atomic; delivery may occur after commit, but absence of a required immutable Audit append rolls the transition back.

### 3.3 Proof contract

`IdentityProofEvidence` carries a provider-neutral proof reference, proof-class code, subject binding, issuer reference, verified-at, expires-at, nonce/challenge reference, integrity reference and one-use disposition. It never stores raw documents or secrets in the recovery aggregate. Two proofs are independent only when their registered proof classes and authoritative sources are distinct. Email or SMS possession may be supporting notification evidence but cannot count as a proof class. Proofs must be fresh, subject-bound, attempt-bound, integrity-verifiable and atomically consumed; replay, cross-attempt use and provider ambiguity fail closed. No concrete provider is selected here.

## 4. Exact existing files to modify

| Existing path | Exact reason | Boundary |
|---|---|---|
| [`backend/app/contexts/identity/package.yml`](../../backend/app/contexts/identity/package.yml) | Add `app/contexts/platform` only when the approved Audit Application adapter is introduced; no Workforce dependency. | Identity Infrastructure may consume Platform Audit Application; Domain/Application remain framework-free. |
| [`backend/app/composition/identity_composition.rb`](../../backend/app/composition/identity_composition.rb) | Wire recovery repositories, clock, provider-neutral ports and the approved Audit transaction wrapper only at the later activation-wiring gate. | Composition only; no controller/route. |
| [`backend/db/structure.sql`](../../backend/db/structure.sql) | Generated representation of the separately authorized migration; never hand-edited. | Database artifact. |
| [`backend/spec/architecture/pos_authorization_dependency_spec.rb`](../../backend/spec/architecture/pos_authorization_dependency_spec.rb) | Assert no controller-to-business-authority path and the permitted Identity Infrastructure-to-Platform Application dependency. | Architecture test. |

No other existing source file is modified. In particular `RoleAssignment`, `UserEmployeeLink`, `AuthorizeBusinessOperation`, `TrustedAuthorizationContext`, `UserRecord`, routes and controllers remain unchanged.

## 5. Exact new files proposed

| Proposed path | Owner/layer and purpose | Reused seam |
|---|---|---|
| `backend/app/contexts/identity/domain/entities/recovery_controller_appointment.rb` | Identity Domain; immutable appointment identity, interval and lifecycle. | Existing UUID/time validation style. |
| `backend/app/contexts/identity/domain/aggregates/owner_recovery_attempt.rb` | Identity Domain; state machine, two-distinct-human Controller threshold, distinct appointment/disposition guards, explicit Executor/Reviewer assignments, distinct-human execution/review guard, expiry, replay and cardinality guards. | Existing aggregate/domain-error conventions. |
| `backend/app/contexts/identity/domain/value_objects/recovery_class.rb` | Identity Domain; exact class thresholds. | No duplicate existing type. |
| `backend/app/contexts/identity/domain/value_objects/identity_proof_evidence.rb` | Identity Domain; provider-neutral proof reference and freshness/integrity rules. | No provider implementation. |
| `backend/app/contexts/identity/application/contracts/owner_recovery_command.rb` | Identity Application; normalized command plus trusted context/idempotency/version. | `TrustedAuthorizationContext`. |
| `backend/app/contexts/identity/application/contracts/owner_recovery_result.rb` | Identity Application; applied/replayed/denied/unavailable outcomes without leaking proof data. | Current result-object pattern. |
| `backend/app/contexts/identity/application/ports/recovery_controller_appointment_repository.rb` | Identity Application port; lock/read/append appointment history. | New demonstrated persistence seam. |
| `backend/app/contexts/identity/application/ports/owner_recovery_attempt_repository.rb` | Identity Application port; unique-active lookup, deterministic lock and save. | New demonstrated persistence seam. |
| `backend/app/contexts/identity/application/ports/identity_proof_verifier.rb` | Identity Application port; provider-neutral verify/consume operation. | No invented MFA provider. |
| `backend/app/contexts/identity/application/ports/owner_recovery_authorizer.rb` | Identity Application port; current-Owner and action-bound step-up evidence. | Future trusted Identity step-up contract; not `actor_id`. |
| `backend/app/contexts/identity/application/ports/owner_access_restorer.rb` | Identity Application port; same-Owner credential/session recovery only. | Existing session revocation behavior can inform adapter, not be bypassed. |
| `backend/app/contexts/identity/application/ports/recovery_audit_log.rb` | Identity Application port; event-specific required immutable evidence. | Future Platform Audit Application contract. |
| `backend/app/contexts/identity/application/ports/recovery_notification_sink.rb` | Identity Application port; durable notification intent and delivery status. | No current equivalent. |
| `backend/app/contexts/identity/application/ports/recovery_unit_of_work.rb` | Identity Application port; one atomic persistence/Audit boundary. | Same-primary transaction pattern, subject to Audit wrapper contract. |
| `backend/app/contexts/identity/application/use_cases/manage_recovery_controller.rb` | Identity Application; appoint, renew, revoke and compromise commands. | Ports above; no role grant. |
| `backend/app/contexts/identity/application/use_cases/advance_owner_recovery.rb` | Identity Application; all attempt transitions through one boundary that locks/revalidates both Controller identities, appointments and dispositions plus explicit role eligibility, Executor/Reviewer distinctness and post-execution review order. | Aggregate and ports above. |
| `backend/app/contexts/identity/infrastructure/persistence/recovery_controller_appointment_record.rb` | Identity Infrastructure; appointment rows. | `ApplicationRecord`, current primary DB. |
| `backend/app/contexts/identity/infrastructure/persistence/owner_recovery_attempt_record.rb` | Identity Infrastructure; attempt/version/state rows. | `ApplicationRecord`. |
| `backend/app/contexts/identity/infrastructure/persistence/owner_recovery_participant_record.rb` | Identity Infrastructure; append-only Controller, Executor and Reviewer assignments/decisions with exact role, appointment and human identity retained separately; duplicate Controller identity cannot count twice. | No cross-context model. |
| `backend/app/contexts/identity/infrastructure/persistence/owner_recovery_proof_reference_record.rb` | Identity Infrastructure; references and one-use disposition, never raw proof. | No cross-context model. |
| `backend/app/contexts/identity/infrastructure/persistence/active_record_recovery_repositories.rb` | Identity Infrastructure; mapper/repositories with deterministic locks. | Existing Active Record adapter style. |
| `backend/db/migrate/20261128120000_create_owner_recovery_foundation.rb` | Identity schema; four tables, checks, FKs, partial uniqueness, append-only participant/proof controls. | Current primary PostgreSQL connection. |
| `backend/spec/domains/identity/domain/owner_recovery_attempt_spec.rb` | Domain positive/negative topology, distinct-human execution/review, transition-order and separation matrix. | Current RSpec domain convention. |
| `backend/spec/domains/identity/application/manage_recovery_controller_spec.rb` | Application appointment authority/lifecycle tests. | Application fakes. |
| `backend/spec/domains/identity/application/advance_owner_recovery_spec.rb` | Application proof, two-Controller authorization, Executor/Reviewer eligibility, missing/failed review, retry and failure tests. | Application fakes. |
| `backend/spec/domains/identity/infrastructure/owner_recovery_persistence_spec.rb` | Persistence mapping, locking and immutability. | DB specs. |
| `backend/spec/integration/owner_recovery_database_integrity_spec.rb` | DB cardinality, overlap, append-only and cross-Organization attacks. | Integration schema convention. |
| `backend/spec/integration/owner_recovery_concurrency_spec.rb` | Two-attempt, same-human/two-appointment Controller race, duplicate-disposition, revocation and replay races. | PostgreSQL concurrency convention. |

No empty placeholder is proposed. The two combined use cases avoid one-class-per-transition duplication while retaining explicit Domain transitions.

## 6. Schema, transaction and rollback

The migration creates only Identity-owned tables. Database checks enforce canonical UUID references, finite ordered times, known states/classes, exact participant roles, one disposition per `(attempt, appointment, Controller role)`, distinct Controller appointment identities and distinct Controller user identities before a high-risk attempt can advance, Executor/Reviewer human inequality, and one live attempt per affected Owner/Organization. The state-advance constraint/trigger rechecks the two-Controller threshold under the same locked attempt and appointment rows; application counting alone is insufficient. Foreign keys to `users` identify participants; no Workforce Employee or Branch FK grants eligibility. Controller-to-Executor/Reviewer overlap remains rejected unless a later exact Owner decision and reviewed constraint design authorize it. Appointment and evidence histories are append/close rather than rewritten. Owner-role cardinality cannot be solved in this migration because production Owner-role persistence does not yet exist; implementing it is an explicit predecessor and must add a database-enforced one-effective-Owner constraint.

Rollback is allowed only under external quiescence and empty recovery tables; otherwise it aborts and forward remediation is required. A failed transition, provider timeout, Audit append failure, notification-intent failure, stale version, expired proof or lost controller eligibility rolls back the entire transition. Unknown outcomes are not retried as success. Whole-command retry uses the same attempt/idempotency identity.

## 7. Acceptance and test matrix

| Requirement | Positive evidence | Negative/concurrent evidence |
|---|---|---|
| Appointment | Effective Owner with fresh action-bound step-up appoints one eligible independent User for a bounded period. | Non-Owner, raw actor UUID, affected Owner, expired/revoked controller, missing step-up and cross-Organization attempts denied. |
| Temporary recovery | One controller + two independent fresh proofs + distinct executor restores the same Owner into restricted state. | Email/SMS-only, one proof class, controller self-execution/elevation, successor substitution and expired proof denied. |
| High-risk recovery | Two distinct human Controllers with independently eligible appointments record two distinct dispositions; an explicitly assigned Executor performs restoration; a different explicitly assigned Reviewer reviews only after execution and then records the completion disposition. | Same Controller human through two appointments/dispositions, duplicate/replayed disposition, same human as Executor and Reviewer, self-review, unproven Controller substitution into another role, unavailable Owner treated as automatic succession, or missing Reviewer denied. |
| Review completion | Successful independent post-execution review may complete the workflow while later release authority remains separately gated. | Review before execution, failed/incomplete review, missing Reviewer or Executor-authored review remains pending/contained and never becomes complete. |
| Concurrency/cardinality | One attempt wins; two different eligible Controller humans each contribute at most one disposition; one same-Owner restoration; exact replay returns prior result. | Same-human concurrent Controller submissions, duplicate appointments, two active attempts, two effective Owners, stale lock, changed replay facts and Controller revocation race fail closed. |
| Compromise/expiry | Compromised appointment invalidates pending approval; expired/abandoned attempt is terminal. | Renewal does not revive old approval; timeout never approves. |
| Audit/notification | Required append and durable notification intent commit with transition. | Audit/intent failure rolls back; delivery failure remains observable and retriable without repeating recovery. |
| Permanent incapacity/no controller | Evidence may be retained without execution. | No successor selection, offline bypass or automatic authority. |

Every requirement above maps to the Domain, Application, persistence, concurrency or architecture spec named in §5.

## 8. Security invariants

Recovery Controller is never a `RoleAssignment`; high-risk recovery has two distinct Controller humans, two independently eligible appointment identities and two distinct dispositions plus explicit Executor and Reviewer functions; no duplicate appointment, replay or concurrent submission can make one human count twice. Executor and Reviewer identities are different humans; review occurs after execution; incomplete review cannot complete the workflow; no Controller is silently substituted into another role; unresolved Controller-role overlap fails closed. No recovery input accepts raw authority; proof content is minimized and access-controlled; secrets/raw identity documents do not enter Audit metadata; participant independence is checked at decision, execution and review time; all times are server-side; attempts and proof nonces are non-reusable; all authorization is Organization-scoped; no Branch identity is fabricated; no transition creates concurrent effective Owners; and unknown provider/Audit outcomes fail closed.

## 9. Dependency graph and ownership

```text
Identity trusted Owner + action-bound step-up (not implemented)
  -> controller appointment
  -> recovery attempt + proof verifier (provider not selected)
  -> high-risk: Controller 1 + Controller 2
  -> explicit Executor -> restricted restoration
  -> distinct Post-recovery Reviewer -> review disposition
  -> Platform Audit Application (foundation not implemented; registrations not approved)
  -> completed only after successful post-execution review

Organization identity reference only
Workforce/Branch authority --X--> Recovery Controller
```

Identity owns appointments, attempts and recovery policy. Organization supplies identity/scope evidence only. Workforce has no role. Platform owns immutable Audit mechanics. Concrete proof/notification providers are Infrastructure adapters. The proposed Platform dependency is one-way from Identity Infrastructure/composition; Platform remains dependency-free. There is no circular Packwerk dependency.

## 10. Independent review requirements

Before implementation authorization: Owner resolution of whether a Controller may ever hold an explicitly authorized Executor or Reviewer role; Identity/DDD review of ownership and trusted context; security review of threat model, four-function topology, separation, anti-replay, provider-neutral proof and step-up; privacy review of proof references/retention; PostgreSQL review of constraints/locking/rollback; and Audit transaction review. Executor/Reviewer distinct-human separation is already `OWNER_APPROVED` and must not be reopened. Permanent incapacity additionally requires qualified legal/governance input. Before activation: provider and cryptographic choice, exact windows, retention, no-controller procedure, post-review release authority, approved Audit registrations, production-parity drills and Control/Operational Acceptance.

## 11. Cross-manifest relationship

A does not precede B: B's approved producer concerns User–Employee link correction, not recovery. B does not precede dormant A Domain work, but the implemented Audit foundation and separately approved recovery event registrations precede any A state-changing runtime use. C Domain/schema design is independent. A and C share a future action-bound step-up service and the Platform Audit append contract; each needs separate event registrations and adapters. C's Order confirmation/snapshot Organization Audit responsibility remains separately unresolved and supplies no authority to A. No implementation dependency cycle exists.

## 12. Explicit gates and stop conditions

1. Reconcile the active worktree to the reviewed integrated baseline without losing concurrent work.
2. Separately authorize and accept effective Owner/role persistence and database cardinality.
3. Decide `ODP-ID-05` action-bound step-up mechanics and A-specific pending mechanics (Controller overlap with Executor/Reviewer, windows, proof/provider, retention and post-review release). Executor/Reviewer distinct-human separation is settled.
4. Implement and accept the empty Audit foundation; separately approve exact recovery producer/events and catalog registrations.
5. Authorize this exact file manifest; implement and independently review without controllers/routes.
6. Obtain Control Acceptance, provider readiness, drills, Operational Acceptance and a separate activation/Production Authorization.

Stop on an unavailable prerequisite, any need for succession authority, cross-database atomicity, inability to enforce single Owner, or any request to turn controller participation into business authority.

## 13. Files preserved unchanged

All POS controllers/routes, Organization and Workforce source, Payments, Catalog, Orders, CE-02/CE-03, canonical Owner decisions, existing Audit design documents, runtime configuration and production state remain unchanged. This manifest itself changes none of the proposed source paths.

## 14. Validation plan

For an authorized implementation: `bundle exec rspec` for the exact specs in §5, `bin/packwerk check`, migration up/down/structure equivalence in an isolated test database, `git diff --check`, static raw-actor/cross-context searches, and link validation. No migration/database/application command was run to prepare this manifest.

## 15. Current review disposition

`MANIFEST_REVIEW_READY_WITH_BLOCKERS — NOT_IMPLEMENTED — NOT_ACTIVATABLE`. The high-risk topology is settled as two independent Controller functions, one Executor and one different-human Post-recovery Reviewer. Implementation remains blocked by repository reconciliation, effective Owner persistence/cardinality, unresolved Controller overlap with Executor/Reviewer, action-bound step-up, proof/provider and operational subdecisions, Audit foundation acceptance, and exact recovery Audit registrations. This status is not implementation or activation authority.
