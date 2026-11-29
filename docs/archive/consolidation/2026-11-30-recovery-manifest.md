# AFTER FOUR — 2026-11-30 consolidation recovery manifest

**Document status:** ARCHIVED

**Governance state:** `VERIFIED_RECOVERY_CHECKPOINT`

**Owner:** AFTER FOUR repository maintainers

**Preserved at:** 2026-11-30, before consolidation cleanup

**Checkpoint:** `/Users/tad/.codex/archives/after_four/CONSOLIDATION-RECOVERY-2026-11-30-R1`

## Preservation operations

| Original source | Identity at preservation | Preserved destination | Verification | Restoration test |
|---|---|---|---|---|
| All Git refs, including local branches and stashes | `git/show-ref.txt`, `git/stash-list.txt`; bundle SHA-256 `a0448d0665f7728c2579d571384466938c658504ce44d1ec0238b6b16a4c024d` | `git/after_four-all-refs.bundle` | `git bundle verify` passed; checkpoint SHA-256 verification passed | Bundle cloned into a temporary repository; `development` resolved to `db27204862ecc1061a906d95bf67f9966a30b95a` |
| Complete repository Git metadata, including reflogs, unreachable objects and worktree registrations | Metadata archive SHA-256 `31a9a3d691f792d10e3983fe5a9a67b55373dec16644bf15802f19e0fe221b79`; inventories in `git/` | `git/after_four-git-metadata.tar.gz` | gzip/tar integrity and checkpoint SHA-256 verification passed | Archive extraction integrity tested; full in-place metadata restoration not performed |
| Six pre-consolidation worktrees | Exact HEAD, symbolic HEAD, porcelain status, binary tracked/index patches and untracked path inventories per worktree | `worktrees/<worktree-name>/` | Every archive and patch included in the checkpoint SHA-256 manifest | Dirty worktree archives were extracted and every preserved file compared byte-for-byte with its source |
| Primary dirty `development` worktree | HEAD `db27204862ecc1061a906d95bf67f9966a30b95a`; 13 modified and 20 untracked project files | `worktrees/after_four/` | Binary patch, current modified-file tar and untracked tar verified | Extracted content compared byte-for-byte; useful changes integrated into the consolidation branch |
| Detached B2 specimen worktree | HEAD `815614660c27504b3f834b9572d4e79503228d8f`; one modified and 55 untracked paths | `worktrees/after_four_baseline_8156146/` | Patch/tars and manifests verified | Extracted content compared byte-for-byte; specimen intentionally not activated in the repository |
| Commercial-costing dirty worktree | Branch `docs/commercial-costing-validation`; five untracked paths including `.DS_Store` | `worktrees/after_four-commercial-costing/` | Untracked tar and manifest verified | Extracted content compared byte-for-byte; four code files were confirmed older than the merged fail-closed versions on `development` |
| Codex evidence, sessions, attachments and prior workforce archive | Complete path/SHA-256 inventories under `manifests/` | Same checkpoint manifests | Every listed file hashed; checkpoint manifest verified | Inventory-based restoration only; source collections were not deleted |
| Relevant VS Code history and temporary project artifacts | Path inventory plus per-file checkpoint hashes | `tooling/` | Tar and checkpoint SHA-256 verification passed | Tar extraction integrity tested |
| Commercial source originals | SHA-256 values in the [canonical artifact register](../../architecture/after_four_canonical_data_and_artifact_register.md) | `sources/` | Source and preserved copies compared byte-for-byte; checkpoint hashes verified | Direct byte comparison passed for both Keynotes and the PDF |
| Earlier repository tar checkpoint | Original archive copied as `sources/after_four-pre-commercial-commit-20261130-015400.tar.gz` | `sources/` | gzip/tar integrity and checkpoint SHA-256 verification passed | Extraction integrity tested; full workspace replacement not performed |

## Inventory scope

At checkpoint time the shared repository had six live worktrees, 157 local branches, 140 remote branches, three stashes, 3,026 reflog entries and recorded unreachable Git objects. The checkpoint also inventoried project-related Codex evidence, sessions and attachments. These counts describe the preservation snapshot, not a recommendation to keep every live registration indefinitely.

## Recovery procedure

1. Verify `manifests/recovery-files-sha256.txt` from the checkpoint root.
2. Verify `git/after_four-all-refs.bundle` with `git bundle verify`.
3. Restore Git history to a new directory from the bundle; use the Git metadata archive only when reflog, unreachable-object or exact worktree-registration recovery is required.
4. Reapply a named worktree's binary patch and extract only its explicit untracked archive.
5. Verify source-material or evidence identities against the relevant SHA-256 inventory before use.

The checkpoint is machine-local. No claim is made that it has an independent off-machine backup.

## Worktree reconciliation result

After verified preservation, the five obsolete registered worktrees were removed: `after_four-commercial-costing`, `after_four_baseline_8156146`, `after_four_commercial_commit1`, `after_four_commercial_integration`, and `after_four_commercial_safety_checkpoint`. Three stale `/private/tmp` registrations whose Git directories no longer existed were pruned. The primary `development` worktree was restored to its clean baseline only after all 33 unique paths were confirmed present in commit `0dd7873`; the three non-identical comparisons were limited to removal of a trailing blank line. The consolidation worktree remained clean.

The resulting live worktree set is:

| Worktree | Branch | Disposition |
|---|---|---|
| `/Users/tad/project/after_four` | `development` at `db27204862ecc1061a906d95bf67f9966a30b95a` | Clean integration baseline. |
| `/Users/tad/project/after_four_consolidation` | `chore/project-consolidation-20261130` | Clean consolidation branch. |

Removed dirty files remain recoverable from the checkpoint's per-worktree archives. No stash, reflog or unreachable object was pruned.

## Branch reconciliation result

| Branch or commit | Evidence-based disposition |
|---|---|
| `docs/commercial-costing-validation` | Removed locally after its untracked four-file implementation was preserved and confirmed older than the merged fail-closed implementation. The branch itself pointed at merged baseline `8156146`. |
| `docs/commercial-evidence-register-count-77` / `4723ebea` | Removed locally; `git cherry` proved its patch equivalent to merged commit `740b942`. |
| `fix/commercial-unit-economics-safety-checkpoint` / `8f860f4f` | Removed locally; `git cherry` proved its patch equivalent to merged commit `f191e86`. |
| `integration/commercial-workstream-03` / `f191e86e` | Removed locally as an ancestor of `development`; the remote ref was retained as GitHub history. |
| `docs/cash-owner-approval-ballot` / `eded71fd` | Retained. It contains unique historical ballot preparation; later Cash decisions in the Owner Decision Baseline control current authority. |
| `docs/wave-2-consolidated-owner-approval-session` / `f8c9bf27` | Retained. It contains unique historical preparation; the Owner Decision Baseline records the later Wave 2 selections. |
| `research/commercial-v1-recipe-quantity-baseline` / `e33e1ca2` | Retained. The current research document is materially expanded and more conservative; the branch preserves its earlier research snapshot. |
| `feat/security-trust-foundation` / `5b0779cf` | Retained but not integrated. Its 67-file database/security/restore implementation is unique, conflicts with the consolidation task's prohibition on activating unauthorized infrastructure, and requires separate authorization and review. |
| All other local and remote branches | Retained. Their refs are also captured by the recovery bundle; no uninspected unique branch was deleted. |

## Code and duplicate-artifact disposition

| Candidate duplication | Comparison result | Disposition |
|---|---|---|
| Four untracked commercial costing model/reconciler files in `after_four-commercial-costing` | Compared file-by-file with `development`. The merged versions add fail-closed unverified-cost handling, explicit waste evidence, bounded conversion validation, negative-cost guards and broader tests. | Older files preserved in the worktree archive, then removed with the obsolete worktree. Current merged files retained. |
| Commercial safety commits `8f860f4` and `f191e86` | Patch-equivalent by `git cherry`; `f191e86` is merged into `development`. | Duplicate local checkpoint branch/worktree removed; merged implementation retained. |
| Evidence-count commits `4723ebe` and `740b942` | Patch-equivalent by `git cherry`; `740b942` is merged into `development`. | Duplicate local checkpoint branch/worktree removed. |
| `validate_commercial_program.rb` dirty-worktree revision | Unique control-ID expansion and CE-03 validation logic; syntax and the full read-only validation program passed under Ruby 3.4.13. | Integrated in `0dd7873`; no parallel validator was introduced. |
| Detached B2 application/migration specimens | Unique, but not authorized for active implementation or Gate C2 execution. | Preserved in the recovery checkpoint and excluded from the consolidation branch. |

Repository references were checked before each removal. No public runtime interface, application behavior, database schema, dependency or production path changed in the consolidation commits.
