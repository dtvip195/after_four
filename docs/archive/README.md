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

## Retention policy

- Preserve originals and full integrity manifests outside Git when they contain large binaries, execution evidence, transcripts, secrets, or machine-specific state.
- Commit safe routing records and hashes here.
- A future cleanup may move an in-repository historical document here only after inbound links are updated and its authoritative replacement is explicit.
- Never delete an original Owner decision or unique evidence merely because it is summarized.
