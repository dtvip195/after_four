# AFTER FOUR POS-2A Gate C2 post-merge revalidation

**Document status:** ACTIVE

**Prepared:** 2026-11-30

**Assessment state:** `TECHNICALLY_PREPARED — OWNER/COORDINATOR AUTHORITY PENDING — NOT_BUILT — NOT_EXECUTED — NO_PASS`

## 1. Verified post-merge baseline

- Local branch and `origin/development` were both `489c654eb6327ede906d387aaf8b4504238f23dc` before any modification; the worktree was clean.
- Merge commit `489c654eb6327ede906d387aaf8b4504238f23dc` has parents `1d65c43fb58296fddd13785f228b9409b31c7a83` and `e99f314c96bccbbcf9bb51f62fec5899d62997eb`; its tree equals the merged feature head.
- All six closure commits are ancestors: `004d06f901ecb1be16b4831944dc691a6d3256e5`, `cd087b0c1dfd8e5dbfec87e3da276d96b10c56e8`, `371dac655cf8cb4c816e63dbf076ef6512044873`, `cbba2ad9afa21a65c6a232b260d34111fdaa1bc0`, `6a79245b6cb24a65b7830018ee39e392a19b647f`, and `e99f314c96bccbbcf9bb51f62fec5899d62997eb`.
- The canonical Gate C2 paths were present. The post-merge diff contained the expected closure tree and no unrelated merge content was found.
- Work continued only on `feat/pos-2a-gate-c2-post-merge-revalidation`.

## 2. Canonical identity re-establishment

The previous identities remain historical evidence. They are superseded for the active Build 3 request because the V3 scan validator is selected build input under `tools/gate_c2/`.

| Identity | Historical reported value | Current active value |
|---|---|---|
| Source commit | `6a79245b6cb24a65b7830018ee39e392a19b647f` | `099bc60f1c0764681bcfb45a4ba7267ea890267b` |
| Source manifest | `8c41227ce96277026088c56cd21c22f8c598ee651cac89bc655a44b4f3cfc11e` | `061bcfd6ef74b98fac96960547072279f36689e7aa67794aa60311d18025500a` |
| Build-context identity | `dcca038aa04b73f86559ff72fc8819d35e849cb3b69407ca23f26b613a20c82a` | `0d43b9b779686e102da9953233b307149680829e6d9be9d0790f2303b7df4c74` |
| Build request | `22302fabfbb530118a9214e6313afc37cfddc6878b1ec657060d1b5b85285c8b` | `00f828836eaa9f91639ec6723235eb4340fafd29bc1da86c2e16aa558a9cda4e` |
| Proposed six-field decision | `c9aa4f2dd0e8305c0abe5d49c3a2877dfa2242b89baaf3240b2cd77bb19f0228` | `68d0d6bd3af27bcc1c7b9f83927f9e13122be6a6289ca31dec6ae641353cb06a` |
| Review wrapper | `c9278e9cfea450281bd4d043fde1e0b07088e32b809331cd2714314f17d5c478` | `e6b92f7ba68763aa2caddc4be6a25c73f2b10ff377203ac0f590c57a4bad3510` |
| Preparation manifest | `48d4a89cb3e682d154ec5a3f63987d65e3d6fd3f17fdfc1cb5064a1fcf0e14ac` | `a7e041f5881ee54a5bae0667a552fb30f92c3b19b157c45e15d5b8ea4e7383ed` |

The intermediate V3 source `e5959796d3f4d252a93d4ec82957a9e7c2272804` and its dependent identities were superseded when review found that Syft source metadata still needed direct candidate/platform binding. Two independent materializations of the final source each contained 577 files. Their `SOURCE_SHA256SUMS`, `BUILD_CONTEXT_IDENTITY.json`, full directory comparison and independent SHA-256 values matched byte-for-byte. The active request points only to the final source/manifest/context triple; no active artifact intentionally mixes a superseded triple.

## 3. Technical blocker closure

| Area | Action and evidence | Status | Remaining limitation |
|---|---|---|---|
| Authorization B/C | Added missing malformed/unknown/type/hash/duplicate-key and finalizer failure-path coverage. B remains an exact six-field decision; C remains an exact five-field proposed shape. The review wrapper is pending material, not an issued decision. | Technical checks complete | Owner/coordinator decisions 01–07 remain absent. |
| PostgreSQL orchestration | Confirmed host config expects `127.0.0.1:55432`; Compose pins `postgres:18.7` and maps `55432:5432`. The daemon is unavailable, so the Rails spec fails during `rails_helper` with connection refused, 0 examples and one load error. No role was elevated and no database was touched. | Environment blocked | A local isolated PostgreSQL 18.7 service and prepared `after_four_test` database are required. |
| Docker integration | Compose rendering passes. `docker version` confirms the client but cannot connect to the daemon. Gated UID, role-security and entrypoint integration tests remain explicit skips. No Docker network/image/container/volume mutation occurred. | Environment blocked | A running disposable daemon plus explicit preparation-integration opt-in is required. This does not authorize a successor build. |
| Provenance | Revalidated fail-closed contract tests: pending capture cannot become `VERIFIED` without exact candidate/platform/tool/trust/bundle/output bindings. Digest pinning and Official Image curation remain non-cryptographic controls. | Technical checks complete | PostgreSQL provenance policy and historical runner custody decisions remain pending; no registry query was made. |
| Image scan | Replaced unsupported self-declared V2 aggregates with V3 derivation from exact Grype/Syft bytes. V3 binds Syft RepoDigest, platform-manifest digest, OS/architecture, canonical DB-status bytes and provider metadata; rejects active/observed suppressions, stale/mismatched data, duplicate JSON keys, unsupported enums and unlinked Syft package IDs; and derives severity/fix-state/artifact-type/artifact-language counts. | Technical validator complete | No successor image exists. Full SPDX 2.3 schema validation, completeness and human security review remain post-build controls. |
| Worktree/network controls | Added ignored-input and malformed-network-output regressions; existing coverage includes tracked/untracked, staged/unstaged, symlink, path traversal, context, missing baseline, phase/request/time, race and network delta failures. | Technical checks complete | Fresh matching captures are mandatory at an authorized build. Historical G2-EXC-03 stays `INDETERMINATE`; G2-EXC-04 stays `UNATTRIBUTED_CHANGE`. |

### Reproducible PostgreSQL prerequisite

The smallest isolated operator workflow, after intentionally starting Docker Desktop, is:

```bash
COMPOSE_PROJECT_NAME=after_four_gate_c2_revalidation POSTGRES_PORT=55432 \
  docker compose -f backend/compose.yml up -d database

POSTGRES_HOST=127.0.0.1 POSTGRES_PORT=55432 POSTGRES_USER=postgres \
POSTGRES_PASSWORD=postgres POSTGRES_TEST_DATABASE=after_four_test \
  rbenv exec bundle exec rails db:test:prepare

POSTGRES_HOST=127.0.0.1 POSTGRES_PORT=55432 POSTGRES_USER=postgres \
POSTGRES_PASSWORD=postgres POSTGRES_TEST_DATABASE=after_four_test \
  rbenv exec bundle exec rspec \
  spec/integration/disposable_migration_database_gate_c2_spec.rb --format progress
```

Run the last two commands from `backend/`. The first command may pull `postgres:18.7` if absent and creates isolated Docker resources, so it was deliberately not executed under this mandate. The Compose `postgres` account is only the disposable service/bootstrap account; it is not a substitute for or elevation of the Gate proof task roles, which remain `NOCREATEDB`.

## 4. Owner/coordinator decision package

The machine-readable source of truth is [`pos-2a-gate-c2-successor/owner-coordinator-decision-package.json`](pos-2a-gate-c2-successor/owner-coordinator-decision-package.json). Every `owner_decision` is `null`.

| ID | Recommended default | Blocks |
|---|---|---|
| `C2-OWNER-01-LIFECYCLE` | Bound the known replay limitation to this exact Build 3 request; keep G2-EXC-01 open; require stateful v2 before reuse. | Authorization B, build |
| `C2-OWNER-02-POSTGRES-PROVENANCE` | Keep signed provenance `UNVERIFIED` unless digest/platform-bound verification succeeds under an approved trust policy. | Authorization B, build |
| `C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY` | Accept only the exact historical digest as lineage input, or require verifiable custody/new lineage. | Authorization B, build |
| `C2-OWNER-04-HISTORICAL-FINGERPRINT` | Preserve `INDETERMINATE`; require fresh matching request-bound captures. | Authorization B, build, Authorization C |
| `C2-OWNER-05-HISTORICAL-DOCKER` | Preserve `UNATTRIBUTED_CHANGE`; require fresh matching daemon/network snapshots. | Authorization B, build, Authorization C |
| `C2-OWNER-06-SCAN-POLICY` | Pin reviewed Syft/Grype assets; DB age ≤5 days; fail on unaccepted High/Critical; no suppression/VEX without a finding-bound decision; retain lower severities. | Authorization B, Authorization C, final PASS |
| `C2-OWNER-07-AUTHORIZATION-B` | Consider only after 01–06 are recorded and current exact bytes are independently recomputed; issue the exact decision or decline. | Build |

## 5. Verification executed on 2026-11-30

Commands below are repository-relative; backend commands were run from `backend/`, and all others from the repository root:

```bash
ruby -Itools/gate_c2/lib -Itools/gate_c2/test -e 'Dir["tools/gate_c2/test/*_test.rb"].sort.each { |file| require_relative file }'
ruby -Itools/gate_c2/host_controls/lib -Itools/gate_c2/host_controls/test -e 'Dir["tools/gate_c2/host_controls/test/*_test.rb"].sort.each { |file| require File.expand_path(file) }'
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/host_failure_paths_test.rb
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/test/build_decision_validator_test.rb
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/test/finalize_successor_package_test.rb
ruby -Itools/gate_c2/host_controls/lib tools/gate_c2/host_controls/test/provenance_contract_test.rb
ruby -Itools/gate_c2/host_controls/lib tools/gate_c2/host_controls/test/worktree_fingerprint_test.rb
ruby -Itools/gate_c2/host_controls/lib tools/gate_c2/host_controls/test/docker_network_baseline_test.rb
ruby -Itools/gate_c2/host_controls/lib tools/gate_c2/host_controls/test/evidence_contracts_test.rb
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/runner_entrypoint_authorization_test.rb --verbose
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/runner_inventory_uid_test.rb --verbose
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/postgres_role_security_test.rb --verbose
rbenv exec bundle exec rspec spec/integration/disposable_migration_database_gate_c2_spec.rb --format progress
rbenv exec bundle exec packwerk validate
rbenv exec bundle exec packwerk check
rbenv exec bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error
rbenv exec bundle exec bundler-audit check
docker compose -f backend/compose.yml config
docker version
tools/gate_c2/bin/prepare-build-context "$PWD" 099bc60f1c0764681bcfb45a4ba7267ea890267b /tmp/after-four-post-merge-final-one.peNA0e/context
tools/gate_c2/bin/prepare-build-context "$PWD" 099bc60f1c0764681bcfb45a4ba7267ea890267b /tmp/after-four-post-merge-final-two.Pk8uye/context
diff -qr /tmp/after-four-post-merge-final-one.peNA0e/context /tmp/after-four-post-merge-final-two.Pk8uye/context
shasum -a 256 /tmp/after-four-post-merge-final-{one.peNA0e,two.Pk8uye}/context/{SOURCE_SHA256SUMS,BUILD_CONTEXT_IDENTITY.json}
ruby docs/research/pos-2a-gate-c2-successor/validate-canonical-evidence.rb
```

The commands are executable without personal absolute paths. `rbenv exec bundle` records the same selected rbenv shim and Bundler arguments used during execution; `"$PWD"` resolves to the verified repository root. The canonical-evidence validator performs duplicate-key, schema, B/C field-shape, generator-equivalence, raw-byte hash, seven-decision and authority-boundary assertions.

| Check | Result |
|---|---|
| Gate C2 pure suite | Exit 0; seed `47763`; 78 runs, 367 assertions, 0 failures/errors/skips. |
| Host-control suite | Exit 0; seed `54962`; 14 runs, 114 assertions, 0 failures/errors/skips. |
| Host failure paths | Exit 0; seed `1605`; 2 runs, 28 assertions, 0 failures/errors/skips. |
| Build-decision validator focused suite | Exit 0; seed `53789`; 3 runs, 17 assertions, 0 failures/errors/skips. |
| Successor finalizer focused suite | Exit 0; seed `1308`; 2 runs, 9 assertions, 0 failures/errors/skips. |
| Provenance focused suite | Exit 0; seed `16621`; 1 run, 5 assertions, 0 failures/errors/skips. |
| Worktree fingerprint focused suite | Exit 0; seed `34123`; 2 runs, 33 assertions, 0 failures/errors/skips. |
| Docker network focused suite | Exit 0; seed `11523`; 7 runs, 16 assertions, 0 failures/errors/skips. |
| Evidence-contract focused suite | Exit 0; seed `45045`; 4 runs, 60 assertions, 0 failures/errors/skips. |
| Entrypoint integration | Exit 0; seed `28715`; 1 run, 1 explicit skip; opt-in variable absent. |
| Runner UID integration | Exit 0; seed `42851`; 1 run, 1 explicit skip; opt-in variable absent. |
| PostgreSQL role integration | Exit 0; seed `15562`; 2 runs, 2 explicit skips; opt-in variable absent. |
| Rails disposable migration DB spec | Exit 1; 0 examples, 1 load error; PostgreSQL connection refused at `127.0.0.1:55432`. Not a pass. |
| Two source materializations | Exit 0; both 577 files; exact directory, manifest and identity bytes match. |
| Canonical evidence validator | Exit 0; 10 JSON files, 21 inventory hashes, exact B/C bindings, seven pending decisions, no authority issued. |
| Packwerk validate/check | Exit 0; validation successful; 438 files; no offenses or stale violations. |
| Brakeman 8.1.1 | Exit 0; 0 errors, 0 security warnings. |
| Bundler Audit 0.9.3 | Exit 0 against the installed advisory database; no vulnerabilities found. No network update was performed. |
| Docker Compose config | Exit 0; PostgreSQL 18.7 and host port 55432 confirmed. |
| Docker daemon probe | Exit 1; daemon unavailable. No mutation attempted. |

Synthetic/unit success is preparation evidence only. It is not runtime C01–C15 evidence and cannot establish Gate PASS.

## 6. Authority boundary

- Authorization B: `NOT_GRANTED`.
- Successor image: `NOT_BUILT`.
- Authorization C: `NOT_READY` and `NOT_AUTHORIZED`.
- Gate C2: `NOT_EXECUTED — NO_PASS`.
