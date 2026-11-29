# AFTER FOUR — Evidence provenance index

**Document status:** CANONICAL

**Governance state:** Canonical evidence-routing index

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-11-30

**Scope:** Evidence identity and location; evidence does not grant broader authority than its source decision

## Evidence classes

| Evidence class | Canonical location | Integrity mechanism | Boundary |
|---|---|---|---|
| Repository source and history | Git repository and remote refs | Git object IDs; recovery bundle and metadata archive | A commit proves content identity, not Owner approval. |
| Current consolidation recovery | `/Users/tad/.codex/archives/after_four/CONSOLIDATION-RECOVERY-2026-11-30-R1` | [Recovery manifest](../archive/consolidation/2026-11-30-recovery-manifest.md) and SHA-256 manifest | Local-machine archive; restoration was tested before cleanup. |
| Codex execution evidence | `/Users/tad/.codex/evidence/` | Per-bundle manifests plus the recovery checkpoint's complete SHA-256 inventory | External evidence is not duplicated into Git. Availability is machine-local unless separately backed up. |
| Codex decision transcripts | `/Users/tad/.codex/sessions/` and `/Users/tad/.codex/attachments/` | Complete checkpoint SHA-256 inventories | Transcripts preserve provenance; the baseline remains the canonical business-decision register. |
| Commercial original sources | The two distinct Keynote packages and PDF copy in the recovery checkpoint | SHA-256 identities in the canonical artifact register | Originals are retained even when derived reports exist. |
| Repository research evidence | [`docs/research/`](../research/) | Git object identity and any adjacent `.sha256` manifest | Each document's status and limitations control; research is not automatically accepted evidence. |
| Historical B2 proof preparation | Dirty detached worktree snapshot plus evidence bundles in the recovery checkpoint | Worktree patches/tars, Git identity `815614660c27504b3f834b9572d4e79503228d8f`, per-bundle hashes | Preserved but inactive. Gate C2 execution remains unauthorized. |

## High-risk provenance records

### POS-2A B2 runner build

The complete authorization chain, exact hashes, transcript source, successful build evidence and final nonauthorization state are recorded in the [B2 runner-build authorization chain](../archive/pos-2a-b2/2026-11-30-runner-build-authorization-chain.md). Its final state is:

`GATE_C2_EXECUTION_NOT_AUTHORIZED — PENDING_EXACT_OWNER_DECISION`

### Commercial source hierarchy

Use the [Commercial Program Primary Source Inventory](../research/AFTER_FOUR_COMMERCIAL_PROGRAM_PRIMARY_SOURCE_INVENTORY.md) for the commercial workstream's internal source classifications. Use the [canonical data and artifact register](after_four_canonical_data_and_artifact_register.md) for the original Keynote/PDF identities and current repository data artifacts.

## Integrity and retention rules

1. Do not delete original evidence because a summary exists.
2. Do not infer equivalence from filenames; compare content hashes and semantics.
3. Preserve decision wording, transcript timestamp, source path and scope limitation together.
4. Keep secrets and machine-specific evidence outside Git; commit only safe indexes and hashes.
5. Do not prune stashes, reflogs or unreachable objects merely for cleanliness while they are part of a recorded recovery set.
