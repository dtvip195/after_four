# AFTER FOUR Platform Administration Architecture Debt Investigation

**Document status:** SUPERSEDED

Historical remediation evidence. The result was REMEDIATED, then contracted by
[ADR-0026](../architecture/adr/0026-brand-rooted-repository-architecture.md).
**Document ID:** `AF-PLATFORM-ADMIN-ARCH-REMEDIATION-001`  
**Date:** 2026-12-06  
**Canonical decisions:** [ADR-0011](../architecture/adr/0011-project-wide-layered-ddd.md), [ADR-0020](../architecture/adr/0020-platform-administration-identity-and-governance.md), [ADR-0021](../architecture/adr/0021-qualified-majority-owner-governance.md)

> Names and dependency paths below describe the 2026-12-06 checkpoint. ADR-0026 removed the
> Organization and governance surfaces and established the current Brand-rooted architecture.

## 1. Finding and conclusion

The High finding was valid. Platform/Owner coordinator objects and the original governance lifecycle reached directly into Organization, Identity, Workforce, Platform Administration, Notification and Audit Infrastructure records. That made the root composition layer the practical owner of foreign invariants and prevented a full ADR-0011/ADR-0020 dependency claim.

The dependency direction is now remediated. Each affected context exposes a narrow Application contract and immutable snapshots; its Infrastructure adapter owns Active Record and PostgreSQL details. The Identity Application layer owns governance resolution and revalidation. Root composition objects coordinate contracts inside an ambient transaction but contain no cross-context Infrastructure constants or persistence-record names. Architecture tests enforce those boundaries.

## 2. Dependency trace and ownership

| Previous dependency path | Invariant at risk | Owning context | Implemented Application boundary |
|---|---|---|---|
| `PlatformAdministrationRepository → Brand/Organization/BranchRecord` | directory lifecycle, Brand ancestry and scope | Organization | `AdministerPlatformDirectory` over `PlatformDirectoryRepository` with directory snapshots |
| `BrandOwnerAdministrationRepository → Brand/Organization/BranchRecord` | Owner-visible Brand directory and active parent validation | Organization | same Organization use case/port |
| both broad repositories → Owner/Root/User/Membership/Credential/Session records | identity lifecycle, membership scope, recovery and session revocation | Identity | `PrivilegedIdentityAdministration` and `WorkforceIdentityAdministration` |
| both broad repositories → invitation/delegation/assignment records | workforce invitation, delegation and access termination | Workforce | `AccessAdministration` |
| composition governance lifecycle → proposal/decision/policy/membership/Owner records | snapshot resolution, final-Owner continuity, transition execution | Identity | `OwnerGovernanceLifecycle` over `OwnerGovernanceRepository` |
| repositories/relays → Platform event records | append-only administrative evidence | Platform Administration | `AuditTrail` and immutable `AuditEvent` |
| repositories → support-grant records | approval, activation, expiry and revocation | Platform Administration | `SupportAccessStore` |
| security relays → Notification persistence joins | publication status and recipient delivery knowledge | Platform Notifications | `InspectPublication` / `NotificationStore#published?` |
| root coordinators → direct Active Record transactions | atomic local orchestration | Platform Administration composition boundary | `TransactionBoundary`, implemented by the local Active Record adapter |

## 3. Implemented topology

```text
HTTP Presentation
  └─ Platform::Administration::Application::Console
       └─ root composition coordinator
            ├─ Organization Application directory contract
            ├─ Identity Application identity/governance contracts
            ├─ Workforce Application access contract
            ├─ Platform Administration audit/support contracts
            └─ Platform Notifications publication contract

Identity::Application::UseCases::OwnerGovernanceLifecycle
  ├─ OwnerGovernanceRepository (Identity-owned)
  ├─ Organization directory read contract
  ├─ Platform Administration audit contract
  └─ governance notification contract
```

Contracts pass frozen `Data` snapshots. Application code does not receive Active Record instances. Infrastructure adapters map records to snapshots, own row locks and database exceptions, and execute membership/session transitions. Cross-context callers cannot compose foreign SQL or mutate foreign records.

## 4. Transaction, concurrency and failure semantics

- The modular monolith retains one ambient PostgreSQL transaction for multi-context commands through `TransactionBoundary`; nested adapter operations join it.
- Proposal resolution locks the proposal and transition target. Database uniqueness prevents duplicate actor decisions and overlapping active proposals for the same Brand/target.
- Proposal voter/policy/timing snapshots remain immutable evidence. Resolution re-reads the snapshot through the Identity repository and revalidates every eligible identity/membership.
- Notifications are published after durable authoritative state is produced within the existing operation flow. Provider unavailability never supplies consent and the delivery outbox remains retryable evidence.
- Coordinators preserve the public operation names and API shapes. Adapter/database failures retain the existing not-found, conflict, invalid-input and dependency-unavailable mappings.
- Known Active Record not-found/uniqueness/validation failures are translated by the Platform transaction-boundary Infrastructure adapter into typed Application errors. Coordinators do not mention Active Record, and PostgreSQL invariant, deadlock and serialization failures are not collapsed into invalid input. Database time is likewise exposed by the Platform-owned transaction boundary.
- Scheduled governance reconciliation isolates each proposal and the job isolates invitation/governance workloads. Failures remain visible to the job runner after all independent due work has been attempted.
- No remote transaction is implied. A future service split needs an outbox/saga decision; that is outside this local modular-monolith remediation.

## 5. Medium and Low findings

The Owner and Root pages now delegate server synchronization, stale-request suppression, selected-scope state and command lifecycle to focused controller/data hooks. Rendering and form-specific state remain in their pages; no UI framework or broad component rewrite was introduced. The extraction also removed a duplicate Platform section read.

Root and Owner WebAuthn adapters now share only the pure cookie parsing, SHA-256 verifier and constant-time comparison helper in `Identity::Infrastructure::Security::SecretVerifier`. Ceremony, factor, session, recovery and policy behavior remain isolated in their respective adapters.

## 6. Enforcement and evidence

`backend/spec/architecture/i1_dependency_spec.rb`:

- requires each new Active Record adapter to implement its owning Application port;
- rejects context Infrastructure constants and persistence-record names from the Platform/Owner coordinators and security relays;
- rejects Rails, Active Record, PostgreSQL and Infrastructure references from the Identity Application governance lifecycle; and
- retains existing Organization/Identity/Workforce dependency rules.

Focused architecture, policy, lifecycle and authentication suites passed during implementation. Final consolidated evidence is in [AF-PLATFORM-ADMIN-VERIFY-001](after_four_platform_administration_verification.md).

## 7. Remaining architecture limitations

The public Platform Administration and Owner operation coordinators are still intentionally broad facades because they present cohesive control-plane workflows. They are not persistence repositories in behavior: all foreign operations are delegated to owning Application contracts. Splitting those facades further without another consumer would add shallow pass-through types rather than deepen a demonstrated seam.

The `brands.organization_id` compatibility anchor remains the previously recorded cross-workstream debt. It was not expanded or used as a new authorization source.
