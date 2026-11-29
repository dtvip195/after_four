# AFTER FOUR controlled historical archive

**Status:** Canonical archive index

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-11-30

This directory contains historical records needed for provenance or reconstruction but not active implementation authority. Archive placement never upgrades a proposal, candidate, specimen, test result, or earlier decision.

## Archive records

| Record | Purpose | Active authority |
|---|---|---|
| [2026-11-30 consolidation recovery manifest](consolidation/2026-11-30-recovery-manifest.md) | Identifies the complete machine-local checkpoint taken before worktree and branch cleanup. | Recovery only. |
| [POS-2A B2 runner-build authorization chain](pos-2a-b2/2026-11-30-runner-build-authorization-chain.md) | Reconstructs the initial authorization, fail-closed stop, explicit reauthorization, successful image build and final Gate C2 state. | Historical provenance; Gate C2 execution is not authorized. |
| [Documentation disposition manifest](document-disposition-2026-11-30.csv) | Maps 77 superseded documents to canonical replacements and immutable Git originals. | Historical provenance only; replacements control current navigation. |

## Retention policy

- Preserve originals and full integrity manifests outside Git when they contain large binaries, execution evidence, transcripts, secrets, or machine-specific state.
- Commit safe routing records and hashes here.
- An exact Git object is the controlled archive for text-only working documents when the disposition manifest identifies the base commit, original path, reason, replacement, and verification result. The complete pre-consolidation repository is additionally preserved by the recovery checkpoint above.
- Move an in-repository historical document here only when readers need it in the active tree; otherwise prefer the Git-pinned original to avoid recreating duplicate documentation.
- Never delete an original Owner decision or unique evidence merely because it is summarized.
