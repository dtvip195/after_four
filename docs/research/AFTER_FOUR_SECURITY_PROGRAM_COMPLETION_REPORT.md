# AFTER FOUR Security Program completion report

**Document status:** ACTIVE

**Assessment date:** 2026-12-01

**Post-merge audit/remediation revision:** 2026-12-01

**Program state:** `POST_MERGE_AUDIT_FAIL — REMEDIATION_PENDING_REVIEW_AND_INDEPENDENT_REAUDIT`

## 1. Verified baseline

Implementation began from clean local `development` and `origin/development` at
`01ebe83affaad171b1b1949d03687ede39a9b46e`. PR #142's merge commit
`ed7ae682e9d6ea42660db94bf45bd78085f35a7f` is an ancestor of that baseline; its
Organization Audit Evidence and Restore Control foundations and all 67 reported
implementation paths survived. No deleted conversation or historical checkpoint was
treated as source code. Existing Owner changes and unrelated worktrees were preserved.

The 2026-12-01 Full Delegated Owner Execution Authorization is recorded by accepted
[ADR-0013](../architecture/adr/0013-integrated-security-program-architecture.md).
It authorized these branches, local disposable evidence, commits, pushes, and Pull
Requests targeting `development`; it did not authorize merge or Production activity.

## 2. Workstream status matrix

| Workstream | Local completion state | Implemented result | External or later gate |
|---|---|---|---|
| A — Audit Evidence | `REMEDIATION_PENDING_REVIEW` | First trusted Organization producer, atomic Employee/event commit, exact replay/conflict, capability-bound read/export/integrity, immutable registration, legacy TRUNCATE hardening; remediation adds fail-closed Organization validation of every returned event | Independent post-merge reaudit, retention/legal hold/export-recipient policy, independent custody/signing, reader credential/route, more producers |
| B — PostgreSQL Security | `COMPLETE_LOCAL` | Exact role/owner/ACL/default-ACL/function manifest, unknown-object fail-closed, bootstrap/apply/check, Identity/Restore integration, live distinct-role topology proof | Provider IAM/TLS, Production credentials, rotation, break glass, deployed drift monitoring |
| C — Restore and Recovery | `COMPLETE_LOCAL_WITH_EXTERNAL_CUSTODY_GATE` | Versioned source/target plans, replay/fencing, bounded evidence, immutable ledger, restore-owner installer, logical/physical proof, fail-closed Exposure Gate | Immutable provider backup manifest, independent attestation/custody, provider exposure adapter, Production recovery exercise |
| D — Identity and Trusted Authorization | `REMEDIATION_PENDING_REVIEW` | User/Session lifecycle, revocation, effective Role Assignment/User–Employee Link readers, Organization/Branch authority, sealed authorization results; remediation binds typed MFA evidence to exact actor, scope, action, verification event, and validity interval at the Application interface | Independent post-merge reaudit, factor enrollment/verification/recovery ceremony, numeric assurance policy, invitation/admin routes, Production factor/custody |
| E — Workforce and POS Authorization | `COMPLETE_BOUNDED_FOUNDATION` | Employee and assignment aggregates, primary/temporary interval rules, one-way termination, atomic supersession, Organization-scoped Owner authority, POS evidence read boundary | Assignment Audit producers, administration routes, business POS capabilities, employment/payroll/PII/rehire policy |
| F — Deployment Security | `COMPLETE_LOCAL_PROOF` | Non-root/read-only/capability-dropped image, loopback edge, internal data network, no database port, file secrets, distinct provisioning/migration/runtime identities, health and topology proof | Provider/region/edge/TLS, immutable approved base digest, SBOM/signing/registry, monitoring/SLOs, live secrets, staging/Production proof |

“Complete” here means the authorized repository/local scope meets its evidence gate. It
does not mean compliance, Final Operational Acceptance, Production readiness, or
Production Authorization.

## 3. Final architecture map

```text
authenticated User + opaque Session
  -> Identity trusted context
     -> code-owned capability + effective Role Assignment
     -> exact Organization/Brand/Branch scope
     -> action-bound Session MFA when required
     -> User–Employee Link + Workforce assignment for non-Owner Branch access
        -> sealed business authorization
           -> Workforce Application command
              -> Audit-owned outer PostgreSQL transaction
                 -> business mutation + approved Organization event

production-like release proof
  -> one-shot provisioning login
     -> migration login --SET ROLE--> ordinary object owner
     -> migration login --SET ROLE--> Restore owner
     -> final exact ACL/default-ACL/function reconciliation
     -> runtime login (web/worker; no ownership/migration authority)

restore source + target attestations
  -> Restore Control ledger + generation fence + validation evidence
     -> accepted generation
        -> Exposure Gate (withheld unless a Deployment adapter proves exposure)
```

Identity, Workforce, Organization, Audit Evidence, Database Security, Restore Control,
and Deployment retain separate ownership. Cross-context calls use Application contracts
and top-level composition. No context directly manipulates another context's
Infrastructure record, no Organization event invents a Branch, and no global ordering
is claimed across evidence stores.

## 4. Dependency and integration map

- D supplies trusted Session, Role Assignment, MFA, and scope evidence.
- E consumes only sealed Identity authority and Workforce-owned eligibility facts.
- A wraps the first E mutation and Audit append in one Audit-owned transaction.
- B owns the effective PostgreSQL role/ownership/ACL graph used by A, C, D, and E.
- C owns restore truth and exposes only an `ExposureGate` port to F.
- F proves the release topology and composes B's bootstrap → migration/owner → apply →
  runtime sequence. It intentionally has no provider traffic-switch implementation.

The review/merge order was D, E, A, B, C, F, then the integration closure. PRs
#159–#165 are merged in `development`; PR #165 merged as
`d673f00e4c6ea76fe643dd159813f2771cf1ab8a`. A subsequent independent audit of that
exact post-merge baseline returned `FAIL` with three Medium findings. The remediation
branch is a new review boundary and does not change the audit verdict until merged and
independently reaudited.

## 5. Completed implementation

The six reports linked below contain file-level and invariant detail:

- [Audit Evidence completion](AFTER_FOUR_AUDIT_EVIDENCE_COMPLETION_REPORT.md)
- [PostgreSQL Security provisioning](AFTER_FOUR_POSTGRESQL_SECURITY_PROVISIONING_ACCEPTANCE_REPORT.md)
- [Restore Security hardening](AFTER_FOUR_RESTORE_SECURITY_HARDENING_REPORT.md)
- [Identity trusted authorization](AFTER_FOUR_IDENTITY_TRUSTED_AUTHORIZATION_IMPLEMENTATION_REPORT.md)
- [Workforce and POS authorization](AFTER_FOUR_WORKFORCE_POS_AUTHORIZATION_IMPLEMENTATION_REPORT.md)
- [Deployment Security local proof](../architecture/after_four_deployment_security_local_proof.md)

Integration found and closed five defects that isolated workstream checks could not:

1. Identity tables/functions and Restore's target-transition function were absent from
   the exact PostgreSQL manifest, so provisioning correctly refused them.
2. Restore's hardened target attestation had made the PostgreSQL security test fixture
   stale.
3. the production proof still used the generic database URL while B required
   process-specific credentials; and
4. Rails' external `psql` loader and Restore schema installation did not yet prove the
   correct non-login owner handoffs; and
5. PostgreSQL's schema-only/no-privileges dump could not reproduce the immutable Audit
   catalog registration or the legacy mutation-function ACL, making the canonical
   `structure.sql` fail the deployment CI reproducibility check.

The final implementation classifies every current object, restricts Identity histories
to exact runtime operations, uses process-specific secret files, pins libpq migration
connections to the reviewed object owner, installs Restore Control under its owner, and
verifies post-migration drift before runtime starts. A migration-version-gated,
fail-closed dump supplement now regenerates the immutable registration and ACL while
preserving valid historical/partial migration dumps.

## 6. Tests and security verification

Fresh integrated evidence on PostgreSQL 18.7:

| Verification | Result |
|---|---|
| Complete ordinary backend RSpec | 620 examples, 0 failures; 95.09% line / 73.23% branch coverage |
| Authorized disposable B2/Workforce proof | 23 examples, 0 failures |
| Focused Audit completion | 12 examples, 0 failures |
| SQL structure security dump regression | 1 example, 0 failures; repeated dump SHA-256 stable |
| Physical restore through one-request loopback bridge | 1 example, 0 failures; acceptance containers/volumes and source resources removed |
| Production-like deployment topology | PASS; distinct provisioning/migration/object-owner/Restore-owner/runtime identities; loopback backend; no database host port |
| RuboCop | 523 files, no offenses |
| Packwerk validate/check | successful; 516 inspected source files, no offenses or stale violations |
| Zeitwerk eager load | pass |
| Brakeman 8.1.1 | 0 errors, 0 security warnings |
| Bundler Audit | 1,414-advisory database at `c31890ba65ef0ee6d07c6606fba3ffe83a676cf3`; no vulnerabilities |
| Documentation lifecycle/relative links | Historical PR #165 run: 227 Markdown files and 31 canonical lifecycle records; pass. The verifier did not emit a reproducible link-count total. |

The historical PR #165 deployment proof built local image
`sha256:db740104a1051a15683b8c198faf884d6d7a279358ccb5e850f9a945bd24650f`.
That is evidence for the local run only, not an approved registry artifact or supply-chain
attestation.

## 7. Database and deployment limitations

- Ordinary runtime, Audit reader, and Restore controller roles are constrained and
  executable negative cases pass. Object owners, the migration executor while assuming
  an owner, database owners, superusers, provider administrators, and storage/backup
  administrators remain privileged and can bypass ordinary-role protections.
- The Audit reader and Restore reader are NOLOGIN and unassigned. Application capability
  contracts exist, but no reader/export route or Production credential is activated.
- The local deployment proof assigns disposable passwords through the bootstrap
  administrator. It does not implement a Production secret manager, IAM binding,
  rotation, revocation, or break-glass ceremony.
- No Production database, data, credential, network, backup, traffic switch, or provider
  control plane was accessed.
- No SBOM, image signing, immutable approved base-image policy, registry promotion,
  container CVE acceptance, monitoring, or availability evidence is claimed.

## 8. Outstanding risks and decisions

No known critical/high Ruby dependency advisory is concealed. The following material
gates remain explicit:

1. Qualified Vietnamese legal/privacy/accounting input is required for numeric Audit
   retention, legal hold/release, export/anonymization, personal-data, payroll, and
   accounting-evidence policy.
2. MFA enrollment, factor verification, recovery custody, numeric assurance lifetime,
   and Production factor technology are not implemented.
3. Assignment mutations have no Audit registrations/producers and remain unactivated;
   no POS business capability is activated merely by the authorization foundation.
4. Physical backup provenance still lacks a pre-existing immutable provider manifest,
   independent signature/attestation, and external custody.
5. Restore acceptance remains withheld without a provider-specific Deployment Exposure
   Gate and durable traffic-state reconciliation.
6. Provider edge/TLS/direct-origin denial, secret custody, monitoring/incident ownership,
   capacity/SLOs, SBOM/signing, and staging/Production recovery evidence remain external.
7. CI actions still use version tags rather than immutable commit SHAs; dependency
   update/custody automation is not established.

## 9. Pull Requests and branches

All Security Program branches targeted `development`. PRs #159–#165 were merged by
repository authority before the independent post-merge audit.

| Order | Workstream / closure | Branch | Pull Request | State at post-merge validation |
|---:|---|---|---|---|
| 1 | D — Identity | `security/identity-trusted-authorization` | [#159](https://github.com/dtvip195/after_four/pull/159) | Merged |
| 2 | E — Workforce/POS | `security/workforce-pos-authorization` | [#160](https://github.com/dtvip195/after_four/pull/160) | Merged |
| 3 | A — Audit Evidence | `security/audit-evidence-completion` | [#161](https://github.com/dtvip195/after_four/pull/161) | Merged |
| 4 | B — PostgreSQL Security | `security/postgresql-security` | [#162](https://github.com/dtvip195/after_four/pull/162) | Merged |
| 5 | C — Restore Security | `security/restore-hardening` | [#163](https://github.com/dtvip195/after_four/pull/163) | Merged |
| 6 | F — Deployment Security | `security/deployment-hardening` | [#164](https://github.com/dtvip195/after_four/pull/164) | Merged |
| 7 | Cross-workstream closure and completion report | `security/program-integration` | [#165](https://github.com/dtvip195/after_four/pull/165) | Merged as `d673f00e4c6ea76fe643dd159813f2771cf1ab8a` |

Before merge, PR #165 was anchored to `development` at
`bd85588a880f33897585e427df9355577f70f577` by merge commit
`c109988f780a27ce9ac5d875ec8919ea61156d64`. Git's merge-ort produced no content
conflicts or unmerged paths; the commit
resolves GitHub's multiple-merge-base topology without selecting one workstream over
another.

## 10. Independent post-merge audit and remediation boundary

The independent audit ran against clean, synchronized `development` at
`d673f00e4c6ea76fe643dd159813f2771cf1ab8a`. All executable regression, database,
restore, deployment, static-analysis, dependency, and documentation checks passed, but
the verdict was `FAIL` because three Medium guarantees were not independently enforced:

1. MFA evidence returned by an alternate adapter did not bind every actor, scope,
   action, verification-event, and validity claim at the Identity Application interface.
2. Audit read/export/integrity operations trusted the reader to return only events from
   the authorized Organization.
3. Audit-owned SQL dump registration and function-ACL logic lived in a global technical
   namespace instead of Audit Evidence Infrastructure.

The `security/post-merge-audit-remediation` branch addresses those findings with typed
MFA evidence validation, hostile-reader Organization checks, and Audit-owned SQL dump
infrastructure. It also centralizes the live Employee-created registration declaration
while leaving the irreversible migration as its historical snapshot. These changes are
not a `PASS` claim: merge remains Owner/repository-authority controlled, and a fresh
independent audit of the eventual post-merge baseline is required.

Local remediation-branch evidence:

| Verification | Result |
|---|---|
| Complete ordinary backend RSpec | 638 examples, 0 failures; 95.17% line / 73.58% branch coverage |
| Authorized disposable B2/Workforce proof | 23 examples, 0 failures |
| Focused remediation and access integration | 43 examples, 0 failures |
| PostgreSQL privilege boundary | 5 examples, 0 failures |
| Restore/deployment contract regression | 29 examples, 0 failures |
| SQL dump reproducibility | Two regenerated dumps and committed `structure.sql` are byte-identical at SHA-256 `5e2c5a7aa267b6d96ce48452ab69fa32d9f303bb3829b6c2764a59f833f15388` |
| Production-like deployment topology | PASS; run-local image `sha256:353e4209f79b22ffb032a1578292122b5be2e3db4a3a62a26a888c7f3549b41a`; loopback backend; no database host port; distinct migration/runtime identities |
| RuboCop | 525 files, no offenses |
| Packwerk validate/check | successful; 518 inspected source files, no offenses or stale violations |
| Zeitwerk, Brakeman, Bundler Audit | pass; 0 Brakeman warnings; no vulnerabilities in the 1,414-advisory database at `c31890ba65ef0ee6d07c6606fba3ffe83a676cf3` |
| Documentation verification | 227 Markdown files, 31 canonical declarations; pass |

The Owner retains all merge, Production, FOA, and external-commitment authority.
