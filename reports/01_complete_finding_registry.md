# Complete Finding Registry

**Document status:** ACTIVE

**Base SHA:** `8b8b91aea767af146d7c5544ddd52bf4279df586`

| ID | Severity | Original evidence and root cause | Remediation and verification | Final disposition |
|---|---|---|---|---|
| PM-C1 / REV-C1 | CRITICAL | `active_record_owner_governance_repository.rb` permitted several “initial” invitations; the prior policy interpreted later acceptance as a qualified-majority bypass. | Explicit Owner decision replaces admission voting. Added `PlatformRootOwnerAdmissionPolicy`, Root-only create/invite/revoke, Root provenance, eligibility/expiry/replay/concurrency/audit tests, historical policy migration, and real two-Owner browser proof. | **RECLASSIFIED AND CLOSED.** The formerly prohibited outcome is now authorized only through Root admission; safeguards remain enforced. |
| PM-C2 / REV-C2 | CRITICAL | Active `DEPLOY.md` authorized Tailscale/VPN and loopback/private fallback contrary to same-LAN authority. | Removed active remote-access instructions; aligned ADR-0023/runbooks/checklist; strengthened deployment spec; production-equivalent topology denies public Root and separates private ingress. | **CLOSED AT REPOSITORY SCOPE.** Physical Windows/LAN enforcement remains NOT VERIFIED and blocks Production. |
| PM-H1 / REV-H4 | HIGH | Root E2E/report overclaimed recovery, replay, revocation, governance, and LAN coverage; `fresh-root-totp` reset replay state. | Expanded real browser journey and real request specs; added Owner/workforce denial and spoofed-forwarding checks; ran 75/75 real Playwright tests. Topology proves repository ingress; physical LAN is explicitly separate. | **RESOLVED.** Evidence claims are now test-by-test and do not claim physical LAN execution. |
| PM-H2 / REV-C3 | HIGH | Clean replay did not populate the real pre-`20261216120000` governance schema. | Added populated Owners, memberships, proposals, decisions, invitation, current assignments, exact UTC/provenance assertions, failure rollback, repair, and retry. Corrected trigger handling and threshold constraint. | **RESOLVED.** 3/3 populated migration examples pass together; clean replay also passes. |
| PM-H3 | HIGH | Platform Administration Application read `Rails.configuration`, `ENV`, and a composition constant. | Added Application `RuntimeConfiguration` port and immutable `RuntimeSettings`; composition adapter supplies settings and notification health. | **RESOLVED.** Dedicated and general recursive architecture guards plus Packwerk pass. |
| PM-H4 | HIGH | Identity persistence directly locked `BrandManagement::Infrastructure::Persistence::BrandRecord`. | Added Identity `BrandDirectory` port and composition adapter using Brand Management Application directory contract; transaction/eligibility behavior retained. | **RESOLVED.** Identity context guard, focused behavior tests, full Rails, and Packwerk pass. |
| PM-M1 / REV-M2 | MEDIUM | Canonical baseline, Platform docs, and ADR-0021 contradicted executable governance/admission behavior. | Accepted ADR-0027; amended ADR-0021; reconciled baseline, domain, API, data, authorization, inventory, deployment, notification, and historical reports. | **RESOLVED.** Documentation verifier passes 389 documents/52 canonical declarations. |
| PM-M2 | MEDIUM | `i1_dependency_spec.rb` omitted Platform Application and could miss extracted-module leaks. | General guard now recursively scans Brand Management, Identity, and Platform Application code for framework, ENV, composition, and persistence dependencies; dedicated Platform/Identity guards added. | **RESOLVED.** 13/13 focused architecture examples and full suite pass. |
| PM-M3 | MEDIUM | Mobile audit reported 22 moderate transitive `glob`/`minimatch` advisories; runtime-bundle exclusion was unproved. | Reproduced complete and production-installed graphs; exported Android Hermes bundle and source-map build; inspected all 1,439 bundle sources and found none of the named packages. Forced incompatible fixes were rejected. | **MITIGATED RESIDUAL.** No runtime bundle reachability found; locked build/CLI exposure remains until compatible Expo/Jest releases. |
| PM-L1 / REV-L1 | LOW | Owner/Platform administration facade dispatch remained broad after module extraction, creating Divergent Change risk. | Admission moved to a dedicated policy/use-case path; touched responsibilities remain in cohesive modules and dependency guards pass. No speculative facade rewrite was introduced. | **DOCUMENTED RESIDUAL.** Stable facade breadth remains a Low maintainability risk with no current behavior/security defect. |
| PM-L2 | LOW | Five integrated-diff EOF whitespace defects caused `git diff --check` failures. | Removed inherited EOF defects and all newly introduced trailing whitespace; final diff check recorded in report 08. | **RESOLVED.** |

## Finding count

- Original post-merge registry: 2 Critical, 4 High, 3 Medium, 2 Low; 11 total.
- Resolved without reclassification: 8.
- Reclassified by explicit replacement Owner decision and closed: 1 (PM-C1).
- Residual, non-blocking and fully evidenced: 2 (PM-M3 Medium; PM-L1 Low).
- Open Critical or High findings: 0.

No severity was lowered to obtain closure. PM-C1 changed classification because the Owner explicitly
replaced the admission rule that made the behavior a bypass; the implementation still requires Root
authority and retains security/data-integrity controls.
