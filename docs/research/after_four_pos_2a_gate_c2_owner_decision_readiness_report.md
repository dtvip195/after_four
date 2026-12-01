# AFTER FOUR POS-2A Gate C2 Owner decision readiness

**Document status:** SUPERSEDED

**State:** `HISTORICAL_HUMAN_OWNER_READINESS_REPORT`

**Current routing:** The human Owner package and null template remain preserved, but current Build 4 and delegated-authority routing is defined by the [ACTIVE execution specification](../architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md). Historical identities below must not be used for current authorization.

**Prepared:** 2026-11-30

**Technical status:** `TECHNICAL_PACKAGE_VALIDATED`

**Authorization B readiness:** `OWNER_DECISIONS_PENDING`

## A. Git verification

- Verified integration baseline: `development` and `origin/development` both
  `c58a3d341dc37e4ed6865be7dc8818c2067d0ee8`; the worktree was clean before branching.
- Merge commit `c58a3d341dc37e4ed6865be7dc8818c2067d0ee8` has parents
  `489c654eb6327ede906d387aaf8b4504238f23dc` and
  `4eb10448bd242e4b1571767edab096f901da03bc`.
- The merge tree `80f2aaff09323f098663beec0edd5f7cc8b199c7` exactly equals the merged feature
  head tree. `git diff 4eb10448bd242e4b1571767edab096f901da03bc c58a3d341dc37e4ed6865be7dc8818c2067d0ee8`
  was empty; no unexpected merge delta was present.
- The nine revalidation commits from `d06901fb2c2da8e03c9cdd529255cca1d76fccf5` through
  `4eb10448bd242e4b1571767edab096f901da03bc` are ancestors of the baseline.
- Work continued on `feat/pos-2a-gate-c2-owner-decision-readiness`, created from the verified baseline.
- Canonical reports, contracts, validators, package artifacts and implementation sources were present.
  No issued Authorization B or C artifact was found.

## B. Canonical identities recomputed from bytes

| Identity | SHA-256 or commit |
|---|---|
| Source commit | `099bc60f1c0764681bcfb45a4ba7267ea890267b` |
| Source manifest | `061bcfd6ef74b98fac96960547072279f36689e7aa67794aa60311d18025500a` |
| Build context | `0d43b9b779686e102da9953233b307149680829e6d9be9d0790f2303b7df4c74` |
| Build request | `00f828836eaa9f91639ec6723235eb4340fafd29bc1da86c2e16aa558a9cda4e` |
| Proposed six-field decision | `68d0d6bd3af27bcc1c7b9f83927f9e13122be6a6289ca31dec6ae641353cb06a` |
| Review wrapper | `e6b92f7ba68763aa2caddc4be6a25c73f2b10ff377203ac0f590c57a4bad3510` |
| Preparation manifest | `a7e041f5881ee54a5bae0667a552fb30f92c3b19b157c45e15d5b8ea4e7383ed` |
| Owner decision package v2 | `2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e` |
| Bound Owner decision template | `a293eee6be307e45afdadf50086ce514400bf6b452e79b4ad8426a1e27192447` |

Two independent source materializations each contained 577 files. Their full directory comparison,
`SOURCE_SHA256SUMS`, and `BUILD_CONTEXT_IDENTITY.json` matched byte-for-byte. No selected build input
under `.dockerignore`, `backend/`, or `tools/gate_c2/` changed in this closure, so the build request was
not rebound. The preparation manifest's earlier development baseline is historical preparation metadata,
not a current source binding. The v1 Owner package hash
`6b0386c5a24068b8fc1768a3d2f791c3a22a1245320ae381285a30837b5b597a` is explicitly superseded by
v2 decision mechanics; it was never authorization.

The condition contract is `b784be0905defe69e29ce49b8f4a492521600ed89d788d9a2192bdb2df0d2ad2`,
the command contract is `bb966283eb1bc5a3d0930953a5aedfe0454ef7f8eb352bfa23bae816576fd842`,
the runner Dockerfile is `623bcb19ac957fd29e9b444d878a4191081a444ff0d9e8c93155018763186257`,
and the runner entrypoint is `9457596c89672dec98ba4d491604e05567d508b0072c07665e667d45121c4962`.
The request-bound exception register remains the exact `recorded_exceptions_pending_decision` array in
the build request; its states were not rewritten.

## C. Remaining technical work and action taken

| Area | Action and evidence | Final status |
|---|---|---|
| Owner decision mechanics | Added per-decision exact outcome allowlists, an evidence-bound null template, strict Owner fields/provenance, a read-only validator, dependency enforcement and tamper/generic-approval rejection. Decision 07 cannot precede 01–06; a `PROCEED` outcome requires all six exact acceptance outcomes and still issues no authorization. | Complete; `TECHNICAL_PACKAGE_VALIDATED`. |
| Authorization B/C and finalizer | Rechecked exact six-field B and five-field C shapes, canonical bytes/key order, hashes/types, duplicate/missing/unknown-key failure paths, request/source/context binding and finalizer tests. The finalizer requires exact valid B bytes and can only emit `OWNER_DECISION_REQUIRED` candidate material; it cannot issue C or PASS. | Technical checks complete. Replay/expiry/revocation/single-use remains Decision 01. |
| Image Scan V3 | Rechecked candidate RepoDigest, platform manifest, Syft/Grype linkage, DB identity/provider/freshness, tool and artifact hashes, chronology, derived findings, unsupported enum/schema rejection and zero-tolerance suppression handling. | Technical validator complete; no image or scan exists. Full SPDX conformance/completeness and human review remain post-build controls. |
| Provenance | Rechecked that captured evidence remains `CAPTURED_PENDING_INDEPENDENT_CRYPTOGRAPHIC_REVIEW`; exact platform digest, verifier, trust policy and bundle/output hashes are mandatory. PostgreSQL publisher provenance remains separate from historical runner custody. | Technical contract complete; Decisions 02 and 03 pending. No registry query/download occurred. |
| Fingerprint and Docker baseline | Rechecked request-bound pre/post fingerprints and daemon/network snapshots, malformed/race/delta failures and fail-closed comparison. | Technical controls complete. G2-EXC-03 remains `INDETERMINATE`; G2-EXC-04 remains `UNATTRIBUTED_CHANGE`. |
| PostgreSQL proof environment | Confirmed Rails expects `127.0.0.1:55432`, Compose renders PostgreSQL `18.7`, and task roles remain `NOCREATEDB`. The focused spec fails during `rails_helper` because the port refuses connections. | Environment blocked; 0 examples/1 load error, not a PASS. No database or role changed. |
| Docker integration environment | Compose rendering passed; Docker client `29.8.0` is present but the `desktop-linux` daemon is unavailable. | Three integration suites remain gated skips, not passes. No Docker resource was created or changed. |

## D. Seven Owner/coordinator decisions

The exact evidence, unknowns, alternatives and scopes are in
[`pos-2a-gate-c2-successor/owner-coordinator-decision-package.json`](pos-2a-gate-c2-successor/owner-coordinator-decision-package.json),
and the compact choices are in
[`pos-2a-gate-c2-successor/owner-decision-worksheet.md`](pos-2a-gate-c2-successor/owner-decision-worksheet.md).
Every `owner_decision` remains `null`.

| Decision | Recommended outcome for Owner consideration | Alternative/consequence | Blocks |
|---|---|---|---|
| `C2-OWNER-01-LIFECYCLE` | `ACCEPT_WITH_RECORDED_LIMITATION` only for exact immutable Build 3 request. | Require stateful v2 with trusted time, authoritative revoke/consume and concurrency semantics, or decline/defer. Current bytes have no cryptographic expiry/revocation/atomic single-use. | B, build |
| `C2-OWNER-02-POSTGRES-PROVENANCE` | Retain `UNVERIFIED`; if proceeding, explicitly `ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION` for the exact digest/platform scope. | Require approved trust root/signer/verifier and digest-bound proof, decline or defer. | B, build |
| `C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY` | Supply verifiable custody, or explicitly `ACCEPT_HISTORICAL_CUSTODY_EXCEPTION` only for digest `sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f`. | Require new verifiable custody/lineage, decline or defer. | B, build |
| `C2-OWNER-04-HISTORICAL-FINGERPRINT` | `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS`; preserve `INDETERMINATE`. | Decline lineage or defer. Acceptance never waives fresh matching Build 3 captures. | B, build, C |
| `C2-OWNER-05-HISTORICAL-DOCKER` | `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS`; preserve `UNATTRIBUTED_CHANGE`. | Require clean environment, decline lineage or defer. Acceptance never waives fresh snapshots/no unexplained delta. | B, build, C |
| `C2-OWNER-06-SCAN-POLICY` | `APPROVE_RECOMMENDED_SCAN_POLICY_WITH_PINNED_ASSETS_REQUIRED`: Syft 1.57.2/Grype 0.121.3 only after exact asset digests; DB age ≤5 days; fail on unaccepted High/Critical; lower findings visible; separate finding-bound review for every suppression/VEX; malformed/incomplete/stale/mismatched evidence fails closed. | Require another equivalent/stricter policy, decline or defer. | B, C, final PASS |
| `C2-OWNER-07-AUTHORIZATION-B` | Only after 01–06 are recorded: `PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE` for independent review of the exact six-field bytes. | Decline or defer. Even `PROCEED` does not itself issue B. | Build |

## E. Verification executed on 2026-11-30

Commands were run from the repository root except the five `rbenv exec bundle exec` Rails/security
commands and both RuboCop commands, which were run from `backend/`:

```bash
ruby -Itools/gate_c2/lib -Itools/gate_c2/test -e 'Dir["tools/gate_c2/test/*_test.rb"].sort.each { |file| require_relative file }'
ruby -Itools/gate_c2/host_controls/lib -Itools/gate_c2/host_controls/test -e 'Dir["tools/gate_c2/host_controls/test/*_test.rb"].sort.each { |file| require File.expand_path(file) }'
ruby docs/research/pos-2a-gate-c2-successor/owner-decision-record-test.rb
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/host_failure_paths_test.rb
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/test/build_decision_validator_test.rb
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/test/finalize_successor_package_test.rb
ruby -Itools/gate_c2/host_controls/lib tools/gate_c2/host_controls/test/provenance_contract_test.rb
ruby -Itools/gate_c2/host_controls/lib tools/gate_c2/host_controls/test/evidence_contracts_test.rb
ruby -Itools/gate_c2/host_controls/lib tools/gate_c2/host_controls/test/worktree_fingerprint_test.rb
ruby -Itools/gate_c2/host_controls/lib tools/gate_c2/host_controls/test/docker_network_baseline_test.rb
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/runner_entrypoint_authorization_test.rb --verbose
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/runner_inventory_uid_test.rb --verbose
ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/postgres_role_security_test.rb --verbose
rbenv exec bundle exec rspec spec/integration/disposable_migration_database_gate_c2_spec.rb --format progress
rbenv exec bundle exec packwerk validate
rbenv exec bundle exec packwerk check
rbenv exec bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error
rbenv exec bundle exec bundler-audit check
bin/rubocop
rbenv exec bundle exec rubocop
ruby -cw docs/research/pos-2a-gate-c2-successor/owner-decision-record.rb
ruby -cw docs/research/pos-2a-gate-c2-successor/validate-owner-decision-record.rb
ruby -cw docs/research/pos-2a-gate-c2-successor/owner-decision-record-test.rb
ruby -cw docs/research/pos-2a-gate-c2-successor/validate-canonical-evidence.rb
docker compose -f backend/compose.yml config
docker version
mktemp -d /tmp/after-four-owner-readiness-review-one.XXXXXX
mktemp -d /tmp/after-four-owner-readiness-review-two.XXXXXX
tools/gate_c2/bin/prepare-build-context "$PWD" 099bc60f1c0764681bcfb45a4ba7267ea890267b /tmp/after-four-owner-readiness-review-one.WzN9Ph/context
tools/gate_c2/bin/prepare-build-context "$PWD" 099bc60f1c0764681bcfb45a4ba7267ea890267b /tmp/after-four-owner-readiness-review-two.8KTcyM/context
diff -qr /tmp/after-four-owner-readiness-review-one.WzN9Ph/context /tmp/after-four-owner-readiness-review-two.8KTcyM/context
shasum -a 256 /tmp/after-four-owner-readiness-review-one.WzN9Ph/context/SOURCE_SHA256SUMS /tmp/after-four-owner-readiness-review-two.8KTcyM/context/SOURCE_SHA256SUMS /tmp/after-four-owner-readiness-review-one.WzN9Ph/context/BUILD_CONTEXT_IDENTITY.json /tmp/after-four-owner-readiness-review-two.8KTcyM/context/BUILD_CONTEXT_IDENTITY.json
ruby docs/research/pos-2a-gate-c2-successor/validate-canonical-evidence.rb
ruby docs/research/pos-2a-gate-c2-successor/validate-owner-decision-record.rb docs/research/pos-2a-gate-c2-successor/owner-coordinator-decision-package.json 2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e docs/research/pos-2a-gate-c2-successor/owner-decision-record-template.json
```

| Check | Newly observed result |
|---|---|
| Gate C2 pure suite | Exit 0; seed `6610`; 78 runs, 367 assertions, 0 failures/errors/skips. |
| Host-control suite | Exit 0; seed `15555`; 14 runs, 114 assertions, 0 failures/errors/skips. |
| Owner decision record/CLI suite | Exit 0 after review remediation; seed `44203`; 13 runs, 96 assertions, 0 failures/errors/skips. |
| Host failure paths | Exit 0; seed `53504`; 2 runs, 28 assertions, 0 failures/errors/skips. |
| Build decision validator | Exit 0; seed `16620`; 3 runs, 17 assertions, 0 failures/errors/skips. |
| Finalizer | Exit 0; seed `48552`; 2 runs, 9 assertions, 0 failures/errors/skips. |
| Provenance | Exit 0; seed `44564`; 1 run, 5 assertions, 0 failures/errors/skips. |
| Image Scan V3/evidence contracts | Exit 0; seed `29556`; 4 runs, 60 assertions, 0 failures/errors/skips. |
| Worktree fingerprint | Exit 0; seed `63155`; 2 runs, 33 assertions, 0 failures/errors/skips. |
| Docker network baseline | Exit 0; seed `27625`; 7 runs, 16 assertions, 0 failures/errors/skips. |
| Entrypoint / runner UID / PostgreSQL role integrations | Exit 0 harnesses; seeds `43448`, `15033`, `63918`; 4 total runs, 0 assertions, 4 explicit gated skips. Not counted as passes. |
| Rails disposable migration DB spec | Exit 1; PostgreSQL connection refused at `127.0.0.1:55432`; 0 examples, 1 load error outside examples. Not a pass. |
| Packwerk validate/check | Exit 0; validation successful; 438 files; no offenses or stale violations. |
| Brakeman 8.1.1 | Exit 0; 0 errors, 0 warnings. |
| Bundler Audit | Exit 0 using installed advisory DB; no vulnerabilities. No network update performed. |
| RuboCop | Direct `bin/rubocop` used system Ruby and exited 1 before lint; rerun as `rbenv exec bundle exec rubocop` exited 0, inspected 442 files, no offenses. Cache writes were unavailable and non-fatal. |
| Ruby syntax | Exit 0 (`Syntax OK`) for the new module, CLI, tests and canonical validator. |
| Compose rendering | Exit 0; PostgreSQL 18.7 and published port 55432 confirmed. No Docker mutation. |
| Docker daemon probe | Exit 1; client 29.8.0, daemon unavailable. No Docker mutation. |
| Two source materializations | Exit 0; each 577 files; directory and identities identical. |
| Canonical evidence validator | Exit 0; 11 JSON files, 27 inventory hashes, exact B/C bindings, bound Owner template, seven pending decisions, no authority issued. |
| Canonical Owner template assessment | Exit 0; `TECHNICAL_PACKAGE_VALIDATED`, `OWNER_DECISIONS_PENDING`, `NOT_AUTHORIZED`; seven pending IDs. |

Synthetic/unit results are preparation evidence only. Historical reports were not counted as newly
executed. The Rails load error and Docker-gated skips are explicitly not PASS evidence.

## F. Authorization B readiness

- Technical package: `TECHNICAL_PACKAGE_VALIDATED`.
- Owner decision state: `OWNER_DECISIONS_PENDING`.
- Authorization B readiness: `OWNER_DECISIONS_PENDING`.

The package is technically ready for the Owner/coordinator to resolve Decisions 01–06. It is not yet
`READY_FOR_OWNER_AUTHORIZATION_B_REVIEW`. The smallest next step is for the Owner/coordinator to
provide the exact outcome, decision text, RFC3339 timestamp and approval provenance for each of
Decisions 01–06 using the bound template. The read-only validator will report
`READY_FOR_OWNER_AUTHORIZATION_B_REVIEW` only if all six exact acceptance outcomes validate. Decision
07 and any actual six-field Authorization B issuance remain separate and last; the Owner/coordinator
must independently recompute the request and proposed decision hashes before issuing or declining it.

## G. Final authority state

- `AUTHORIZATION B: NOT GRANTED`
- `SUCCESSOR IMAGE: NOT BUILT`
- `AUTHORIZATION C: NOT READY — NOT AUTHORIZED`
- `GATE C2: NOT EXECUTED — NO PASS`
