# AFTER FOUR controlled historical archive

**Document status:** CANONICAL

**Governance state:** Canonical archive index

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-11-30

This directory contains historical records needed for provenance or reconstruction but not active implementation authority. Archive placement never upgrades a proposal, candidate, specimen, test result, or earlier decision.

## Archive records

| Record | Purpose | Active authority |
|---|---|---|
| [2026-11-30 consolidation recovery manifest](consolidation/2026-11-30-recovery-manifest.md) | Identifies the complete machine-local checkpoint taken before worktree and branch cleanup. | Recovery only. |
| [2026-11-30 documentation quality and governance audit](audits/2026-11-30-documentation-quality-governance-audit.md) | Records audit scope, severity counts, verified evidence, corrections, and the machine/human review boundary. | Historical audit evidence; current canonical sources control project interpretation. |
| [2026-11-30 document update impact report](audits/2026-11-30-document-update-impact-report.md) | Accounts for every document changed by the quality/governance branch, including status transitions, evidence, approval impact and substantive-change classification. | Historical review evidence only; it creates no Owner, architecture or implementation authority. |
| [POS-2A B2 runner-build authorization chain](pos-2a-b2/2026-11-30-runner-build-authorization-chain.md) | Reconstructs the initial authorization, fail-closed stop, explicit reauthorization, successful image build and final Gate C2 state. | Historical provenance; Gate C2 execution is not authorized. |
| [Documentation disposition manifest](document-disposition-2026-11-30.csv) | Maps 77 superseded documents to canonical replacements and immutable Git originals. | Historical provenance only; replacements control current navigation. |
| [Candidate E Owner governance review](decisions/2026-11-23-candidate-e-owner-governance-review.md) | Preserves the original `E-OR-01`/`E-OR-02` Owner decision record after its result was synchronized to the canonical baseline. | Historical decision provenance; the Owner Decision Baseline controls current decision routing. |
| [Workforce employee foundation independent review](reviews/2026-11-26-workforce-employee-foundation-independent-review.md) | Preserves unique independently reproduced checks, limitations, hashes, and follow-ups after the result was consolidated into the implementation record. | Historical review evidence; no broader Workforce or runtime authority. |
| [Core Operations independent design review](reviews/2026-11-24-core-operations-independent-design-review.md) | Preserves the cross-workstream CORE-01/02/04 independent findings and review limitations. | Historical review evidence; no Gate or implementation authority. |
| [CORE-02 independent review 1](reviews/2026-11-24-core-02-fresh-independent-gate-a-review.md) and [review 2](reviews/2026-11-24-core-02-fresh-independent-gate-a-review-2.md) | Preserves both chronological Gate A review results, severities, inspected evidence, and non-executed-verification limits. | Historical review evidence; retained design/remediation sources route current state. |
| [Sprint 3 independent content review](reviews/2026-11-24-sprint-3-independent-content-review.md) | Preserves the original readiness result and required remediation evidence. | Historical review evidence; the canonical baseline controls Owner decisions. |

## Retention policy

- Preserve originals and full integrity manifests outside Git when they contain large binaries, execution evidence, transcripts, secrets, or machine-specific state.
- Commit safe routing records and hashes here.
- An exact Git object is the controlled archive for text-only working documents when the disposition manifest identifies the base commit, original path, reason, replacement, and verification result. The complete pre-consolidation repository is additionally preserved by the recovery checkpoint above.
- Move an in-repository historical document here only when readers need it in the active tree; otherwise prefer the Git-pinned original to avoid recreating duplicate documentation.
- Never delete an original Owner decision or unique evidence merely because it is summarized.
