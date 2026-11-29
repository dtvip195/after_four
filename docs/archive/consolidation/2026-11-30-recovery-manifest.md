# AFTER FOUR — 2026-11-30 consolidation recovery manifest

**Status:** `VERIFIED_RECOVERY_CHECKPOINT`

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
