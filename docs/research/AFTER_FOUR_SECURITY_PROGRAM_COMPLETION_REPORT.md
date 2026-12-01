# AFTER FOUR Security Program completion report

**Document status:** ACTIVE

**Assessment date:** 2026-12-01

**Final independent audit date:** 2026-12-01

**Program state:** `PASS_WITH_LIMITATIONS`

**Audited baseline:** `778330c11c9a4fa19f2194544a9a2dd2d4fabc9e`

This verdict applies only to the declared repository and disposable-environment audit
scope. It is not Production readiness, Final Operational Acceptance, Production
Authorization, compliance certification, or proof of any external provider control.

## 1. Verified baseline

The final independent audit ran against clean, synchronized `development` at
`778330c11c9a4fa19f2194544a9a2dd2d4fabc9e`, the merge commit for PR #166. All eight
Security Program PRs, #159–#166, are ancestors of that baseline. The audit verified
the integrated repository and disposable environments independently of pre-merge CI
and returned `PASS_WITH_LIMITATIONS`.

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
| A — Audit Evidence | `COMPLETE_LOCAL` | First trusted Organization producer, atomic Employee/event commit, exact replay/conflict, capability-bound read/export/integrity, immutable registration, legacy TRUNCATE hardening, and fail-closed Organization validation of every returned event | Retention/legal hold/export-recipient policy, independent custody/signing, reader credential/route, more producers |
| B — PostgreSQL Security | `COMPLETE_LOCAL` | Exact role/owner/ACL/default-ACL/function manifest, unknown-object fail-closed, bootstrap/apply/check, Identity/Restore integration, live distinct-role topology proof | Provider IAM/TLS, Production credentials, rotation, break glass, deployed drift monitoring |
| C — Restore and Recovery | `COMPLETE_LOCAL_WITH_EXTERNAL_CUSTODY_GATE` | Versioned source/target plans, replay/fencing, bounded evidence, immutable ledger, restore-owner installer, logical/physical proof, fail-closed Exposure Gate | Immutable provider backup manifest, independent attestation/custody, provider exposure adapter, Production recovery exercise |
| D — Identity and Trusted Authorization | `COMPLETE_BOUNDED_FOUNDATION` | User/Session lifecycle, revocation, effective Role Assignment/User–Employee Link readers, Organization/Branch authority, sealed authorization results, and typed MFA evidence bound to the exact actor, scope, action, verification event, and validity interval at the Application interface | Factor enrollment/verification/recovery ceremony, numeric assurance policy, invitation/admin routes, Production factor/custody |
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

The review/merge order was D, E, A, B, C, F, the integration closure, and then the
post-merge audit remediation. PR #165 merged as
`d673f00e4c6ea76fe643dd159813f2771cf1ab8a`; the independent audit of that baseline
returned the historical `FAIL` verdict with three Medium findings. PR #166 remediated
those findings and merged as `778330c11c9a4fa19f2194544a9a2dd2d4fabc9e`. A fresh
independent audit of the latter baseline verified all three Medium findings closed and
returned the current `PASS_WITH_LIMITATIONS` verdict.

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

## 6. Current tests and security verification

### 6.1 Final independent audit evidence at the PR #166 baseline

The final independent audit produced the following evidence from the audited baseline
and disposable environments. These are not Production test results.

| Verification | Result |
|---|---|
| Complete ordinary backend RSpec | 638 examples, 0 failures; 95.17% line / 73.58% branch coverage |
| Focused remediation/access integration | 43 examples, 0 failures |
| Workforce/POS authorization | 52 examples, 0 failures |
| Audit Evidence | 43 examples, 0 failures |
| PostgreSQL provisioning/privilege/runtime-pool | 5 examples, 0 failures |
| Restore | 27 examples, 0 failures |
| Unified physical restore acceptance | 1 example, 0 failures; PASS |
| Deployment Security | 9 examples, 0 failures; topology proof PASS |
| Architecture | 48 examples, 0 failures |
| Authorized disposable B2 database proof | 23 examples, 0 failures |
| RuboCop | 525 files, no offenses |
| Packwerk validate/check | successful; 518 inspected source files, no offenses or stale violations |
| Zeitwerk eager load | PASS |
| Brakeman 8.1.1 | 0 errors, 0 security warnings |
| Bundler Audit | 1,414-advisory database at `c31890ba65ef0ee6d07c6606fba3ffe83a676cf3`; no vulnerabilities |
| Ruby syntax | 6,015 files passed |
| Shell syntax | 4 files passed |
| Documentation verification | 227 Markdown documents and 31 canonical declarations; PASS |

## 7. Evidence interpretation

Section 6 contains only the final independent audit evidence at the PR #166 baseline.
Historical PR #165 and pre-merge PR #166 evidence remains separately labeled in
section 10 and is not a competing current result. All executable evidence came from the
repository or disposable environments, not Production.

## 8. Current findings, outstanding risks, and decisions

The final independent audit finding counts are:

| Severity | Count |
|---|---:|
| Critical | 0 |
| High | 0 |
| Medium | 0 |
| Low | 2 |

The two Low findings are:

1. This active completion report remained stale after PR #166. This documentation PR
   addresses the inconsistency, but the finding is not closed until the PR is merged and
   the resulting report is verified on `development`.
2. Migration-built and structure-loaded PostgreSQL dumps are each internally
   deterministic but are not cross-path byte-identical. The difference is limited to
   equivalent PostgreSQL `ANY(ARRAY...)` CHECK-expression rendering. Document the
   canonical dump path or introduce a deliberate equivalence check; do not infer
   byte-level cross-path reproducibility from the current evidence.

### Explicit non-guarantees and external limitations

The audit does **not** establish any of the following:

- Production MFA enrollment, factor verification, recovery, or custody.
- Production credentials, IAM, KMS/HSM, rotation, revocation, or break-glass procedures.
- Provider TLS, edge/direct-origin denial, firewall policy, or live network topology.
- Immutable provider backup provenance or independent custody.
- A provider-specific Deployment Exposure Gate or Production recovery exercise.
- Legal retention, hold/release, export, privacy, payroll, or accounting compliance.
- An SBOM, signed images, registry custody, or an immutable approved base-image policy.
- Monitoring, alerting, incident ownership, capacity, availability, or SLOs.
- Resistance to database owners, object owners, superusers, provider administrators, or
  storage administrators.
- Compliance certification, Production readiness, Final Operational Acceptance, or
  Production Authorization.

The Audit reader and Restore reader remain NOLOGIN and unassigned. Application
capability contracts exist, but no reader/export route or Production credential is
activated. No Production database, data, credential, network, backup, traffic switch,
or provider control plane was accessed.

GitHub Actions still use mutable version tags—`actions/checkout@v7`,
`ruby/setup-ruby@v1`, and `actions/setup-node@v7`—rather than immutable commit SHAs.
No supply-chain immutability is claimed for those actions, and dependency update/custody
automation is not established.

### Outstanding material gates

No known critical/high Ruby dependency advisory is concealed. The following material
gates remain explicit:

- Qualified Vietnamese legal/privacy/accounting input is required for numeric Audit
  retention, legal hold/release, export/anonymization, personal-data, payroll, and
  accounting-evidence policy.
- MFA enrollment, factor verification, recovery custody, numeric assurance lifetime,
  and Production factor technology are not implemented.
- Assignment mutations have no Audit registrations/producers and remain unactivated;
  no POS business capability is activated merely by the authorization foundation.
- Physical backup provenance still lacks a pre-existing immutable provider manifest,
  independent signature/attestation, and external custody.
- Restore acceptance remains withheld without a provider-specific Deployment Exposure
  Gate and durable traffic-state reconciliation.
- Provider edge/TLS/direct-origin denial, secret custody, monitoring/incident ownership,
  capacity/SLOs, SBOM/signing, and staging/Production recovery evidence remain external.

## 9. Pull Requests and branches

All Security Program branches targeted `development`. PRs #159–#166 were merged by
repository authority. Workstream implementation, integration, remediation, and
independent audit remain distinct activities.

| Order | Workstream / closure | Pull Request | Merge SHA |
|---:|---|---|---|
| 1 | Identity & Trusted Authorization | [#159](https://github.com/dtvip195/after_four/pull/159) | `3a8a7092b4e4538d8a080318e1518d4242b54167` |
| 2 | Workforce/POS Authorization | [#160](https://github.com/dtvip195/after_four/pull/160) | `88938e62749549494051d23ba09d785021014783` |
| 3 | Organization Audit Evidence | [#161](https://github.com/dtvip195/after_four/pull/161) | `874dd0b06cb2650ae810bf6a9fde2cf629ab54c9` |
| 4 | PostgreSQL Security & Provisioning | [#162](https://github.com/dtvip195/after_four/pull/162) | `7dea8736bb1a10e5d97ad790b20a0d706066e47d` |
| 5 | Restore & Recovery Security | [#163](https://github.com/dtvip195/after_four/pull/163) | `ac05037d47481523a8201456ae9241a224d1b353` |
| 6 | Deployment Security | [#164](https://github.com/dtvip195/after_four/pull/164) | `bd85588a880f33897585e427df9355577f70f577` |
| 7 | Integrated Security Control Plane | [#165](https://github.com/dtvip195/after_four/pull/165) | `d673f00e4c6ea76fe643dd159813f2771cf1ab8a` |
| 8 | Post-merge audit remediation | [#166](https://github.com/dtvip195/after_four/pull/166) | `778330c11c9a4fa19f2194544a9a2dd2d4fabc9e` |

Before merge, PR #165 was anchored to `development` at
`bd85588a880f33897585e427df9355577f70f577` by merge commit
`c109988f780a27ce9ac5d875ec8919ea61156d64`. Git's merge-ort produced no content
conflicts or unmerged paths; the commit
resolves GitHub's multiple-merge-base topology without selecting one workstream over
another.

## 10. Independent post-merge audit and remediation boundary

### 10.1 Historical audit at the PR #165 baseline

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

That `FAIL` verdict remains valid historical evidence for its original baseline. It is
not rewritten by the later remediation or final audit.

The historical PR #165 deployment proof built local image
`sha256:db740104a1051a15683b8c198faf884d6d7a279358ccb5e850f9a945bd24650f`.
That digest is evidence for that local run only, not an approved registry artifact or
supply-chain attestation.

### 10.2 PR #166 remediation evidence

The `security/post-merge-audit-remediation` branch addressed those findings with typed
MFA evidence validation, hostile-reader Organization checks, and Audit-owned SQL dump
infrastructure. It also centralizes the live Employee-created registration declaration
while leaving the irreversible migration as its historical snapshot. Before merge,
these changes were not a `PASS` claim: merge remained Owner/repository-authority
controlled, and a fresh independent audit of the eventual post-merge baseline was
required.

At that pre-merge stage, the Audit Evidence and Identity rows were
`REMEDIATION_PENDING_REVIEW`, and the program state was
`POST_MERGE_AUDIT_FAIL — REMEDIATION_PENDING_REVIEW_AND_INDEPENDENT_REAUDIT`. Those
labels describe only the historical remediation boundary, not the current audited
state.

Historical local remediation-branch evidence:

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

The historical SQL dump row covered same-path reproducibility. It did not establish
the cross-path byte identity evaluated by Low finding 2.

### 10.3 Final independent audit at the PR #166 baseline

PR #166 merged as `778330c11c9a4fa19f2194544a9a2dd2d4fabc9e`. The final
independent audit ran on clean, synchronized `development` at that exact SHA and
verified all three Medium findings closed. No Critical, High, or Medium findings
remain. The resulting current verdict is `PASS_WITH_LIMITATIONS`, subject to the two
Low findings and every explicit non-guarantee in section 8. The
final evidence is summarized in section 6.

The final audit supersedes the historical `FAIL` only for the current program status;
it does not invalidate or erase the earlier baseline-specific finding.

The Owner retains all merge, Production, FOA, and external-commitment authority.

## 11. Subsequent 2026-12-02 gap-closure delta

The [Autonomous Gap-Closure Campaign report](AFTER_FOUR_AUTONOMOUS_GAP_CLOSURE_CAMPAIGN_REPORT_2026_12_02.md)
records a later repository-wide review from the PR #171 integration baseline. That
campaign narrows ordinary runtime DELETE rights, replaces Restore controller table
writes with an exact SQL operation interface, removes the default ordinary-pool Audit
reader composition, strengthens password failure-path work, adds Order/Branch and
Order/Payment database integrity, and closes additional test/CI/commercial consistency
gaps. It does not rewrite the PR #166 audit evidence above and does not upgrade any
Production, legal, provider, custody, or external assurance.
