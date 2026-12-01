# POS-2A Gate C2 delegated seven-decision campaign

**Document status:** SUPERSEDED

**State:** `HISTORICAL_PRE_DELEGATED_AUTHORITY_ASSESSMENT`

**Current routing:** Use the [ACTIVE execution specification](../architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md) and the current delegated-authority artifacts under [`pos-2a-gate-c2-successor/`](pos-2a-gate-c2-successor/). The identities and non-authorizing outcomes below are retained as historical evidence only.

**Prepared:** 2026-12-01

**Baseline:** `33c2a432f0bce97910c5f06e7113fd8c112ee0bb`

**Campaign status:** `SEVEN_DELEGATED_ASSESSMENTS_COMPLETE — CANONICAL_OWNER_DECISIONS_PENDING`

**Authority:** `NOT_AUTHORIZED`

This report records Codex's substantive policy judgements under the Owner-provided delegation mandate. Codex is the delegated analytical decision-maker, not the human Owner or coordinator. The campaign does not issue Authorization B or C, build an image, execute Gate C2, or create PASS evidence.

## A. Provenance result

The mandate attachment hashes to `a4d07eed953b39254cb2638c20b413435183efb589946253f04b67af916039c9`. It delegates research and substantive decision-making, but it is not an Owner-authored record containing the seven exact outcomes.

The canonical v1 decision-record contract accepts only `OWNER` or `OWNER_COORDINATOR`, requires an actor supplied under `OWNER_PROVIDED_RECORD`, and rejects every other provenance shape (`pos-2a-gate-c2-successor/owner-decision-record.rb:188-203`). Representing Codex as that human actor would be false; changing `source_type` would fail the validator. Therefore:

- the seven delegated selections are recorded in [`delegated-decision-assessment.json`](pos-2a-gate-c2-successor/delegated-decision-assessment.json), SHA-256 `b30555358f295abe84ae749e097bc51e78e468ee9afc0e7af8c6eefd1a30d396`;
- a separate strict validator checks their ordering, exact selected and allowed outcomes, canonical evidence bindings, dependency rule, null canonical template, mandate hash and no-authority boundary;
- the canonical package and null template are not modified;
- all seven canonical `owner_decision` values remain null;
- human Owner/coordinator ratification through an exact `OWNER_PROVIDED_RECORD`, or an additive reviewed contract that explicitly supports delegated provenance, remains required before canonical readiness can change.

## B. Exact immutable bindings

| Artifact | Exact identity |
|---|---|
| Owner package v2 | `2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e` |
| Null decision template | `a293eee6be307e45afdadf50086ce514400bf6b452e79b4ad8426a1e27192447` |
| Build source | `099bc60f1c0764681bcfb45a4ba7267ea890267b` |
| Source manifest | `061bcfd6ef74b98fac96960547072279f36689e7aa67794aa60311d18025500a` |
| Build context | `0d43b9b779686e102da9953233b307149680829e6d9be9d0790f2303b7df4c74` |
| Build request | `00f828836eaa9f91639ec6723235eb4340fafd29bc1da86c2e16aa558a9cda4e` |
| Proposed Authorization B bytes | `68d0d6bd3af27bcc1c7b9f83927f9e13122be6a6289ca31dec6ae641353cb06a` |
| Review wrapper | `e6b92f7ba68763aa2caddc4be6a25c73f2b10ff377203ac0f590c57a4bad3510` |
| Preparation manifest | `a7e041f5881ee54a5bae0667a552fb30f92c3b19b157c45e15d5b8ea4e7383ed` |

The build request binds the source, manifest, context, runner/PostgreSQL digests and `linux/arm64` platform (`pos-2a-gate-c2-successor/successor-build-request.json:2-18`), requires fresh pre/post controls (`:51-60`), limits operation to one exact separately authorized build (`:62`), and retains all five exception states (`:76-81`). Those bindings do not create authority.

## C. Seven decisions in required order

| Order | Decision ID | Selected outcome | Evidence basis | Residual risk | Provenance valid? | Effect on next stage |
|---:|---|---|---|---|---|---|
| 1 | `C2-OWNER-01-LIFECYCLE` | `ACCEPT_WITH_RECORDED_LIMITATION` | Exact request/source/context and one-build procedure bound; no trusted clock, revoke check or consume store. | Same-binding bytes remain replayable; no cryptographic expiry/revocation/single use. | No—delegated assessment only. | Supports bounded policy acceptance; canonical B review remains pending. |
| 2 | `C2-OWNER-02-POSTGRES-PROVENANCE` | `ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION` | Exact PostgreSQL digest/platform plus Official Image curation; no signer/root/bundle or child-manifest proof. | Publisher provenance remains `UNVERIFIED`. | No—delegated assessment only. | Allows narrow risk acceptance in principle; does not authorize build. |
| 3 | `C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY` | `ACCEPT_HISTORICAL_CUSTODY_EXCEPTION` | Dockerfile binds exact historical base digest (`tools/gate_c2/runner/Dockerfile:1-3`); no registry host/custody record. | Historical publisher, custody and build provenance remain unknown. | No—delegated assessment only. | Accepts only this lineage input; no general trust grant. |
| 4 | `C2-OWNER-04-HISTORICAL-FINGERPRINT` | `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS` | Future control double-captures request/source/context-bound state and rejects dirty, untracked, symlinked or mismatched inputs (`worktree_fingerprint.rb:21-55`). | Historical state remains `INDETERMINATE`. | No—delegated assessment only. | Fresh matching captures remain mandatory and fail closed. |
| 5 | `C2-OWNER-05-HISTORICAL-DOCKER` | `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS` | Future control binds request, phase, time, daemon and complete networks; any delta fails (`docker_network_baseline.rb:12-55`). | Historical state remains `UNATTRIBUTED_CHANGE`. | No—delegated assessment only. | Fresh same-daemon zero-delta snapshots remain mandatory. |
| 6 | `C2-OWNER-06-SCAN-POLICY` | `REQUIRE_ALTERNATIVE_SCAN_POLICY` | Primary-source comparison found two genuine clean Grype 0.121.3 shapes incompatible with the current V3 validator (`image_scan_contract.rb:126-132,234-247`). | Current request cannot rely on an executable scan policy; tool/DB hashes and real evidence also remain absent. | No—delegated assessment only. | Blocks current B/build; requires compatible fail-closed contract under new bindings. |
| 7 | `C2-OWNER-07-AUTHORIZATION-B` | `DEFER_PENDING_EVIDENCE` | Decision 06 is not its exact acceptance outcome, so dependency rules forbid `PROCEED`; current bytes remain proposed and `NOT_AUTHORIZED` (`authorization-b-review-package.json:2-15`). | Canonical provenance unsupported and scan contract unresolved. | No—delegated assessment only. | Current proposed B must not be issued; re-review only after new validated bindings and ratification. |

## D. Alternatives and decisive rationale

### 1. Lifecycle

Stateful v2 is technically stronger because it can add trusted time, revocation ownership and atomic consumption. It was not selected as a prerequisite for this one exact request because immutable binding and a single-build operating procedure constrain the risk envelope. `DECLINE`/`DEFER` avoid replay risk but do not improve the present evidence. Acceptance is explicitly a limitation, not remediation, and stateful v2 is mandatory before reuse or later reusable authority.

### 2. PostgreSQL provenance

Cryptographic verification was considered and remains the preferred reusable control, but no approved signer, issuer, trust root, verifier or captured bundle exists. Digest pinning proves content identity after resolution, not publisher identity. The selected one-build exception preserves `UNVERIFIED`; it does not restate Docker Official Image curation as a signature.

### 3. Historical runner custody

Requiring independently held custody/provenance or commissioning a new lineage would give stronger assurance, but neither evidence nor authority exists now. The successor directly uses the exact base digest and replaces repository-controlled contents, then requires fresh SBOM/build/scan evidence. The accepted exception is limited to that digest; future names/digests gain no trust.

### 4. Historical fingerprint

Deferral cannot reconstruct historical state. Declining the lineage is safer but unnecessary if the future exact build is independently captured before and after with fail-closed equality. The historical exception remains unchanged and cannot be converted into PASS evidence.

### 5. Historical Docker state

A clean dedicated environment is stronger but not required by the selected bounded policy because the current baseline contract captures the exact daemon/network inventory twice and rejects races, malformed output, chronology errors and every delta. Historical attribution remains impossible and is not rewritten.

### 6. Scan policy

The intended target policy remains pinned Syft `1.57.2` and Grype `0.121.3` assets, database age no greater than 432000 seconds, fail-closed High/Critical threshold, visible lower findings, and zero suppression/VEX until a separate candidate- and finding-bound authority verifier exists. It is not approved for the current exact request because primary-source review found two real clean-output incompatibilities: the current validator expects boolean `false` for the tagged string-valued `ignore-wontfix`, and requires `ignoredMatches` even though clean output may omit that `omitempty` field.

Both defects are repository-remediable, but the affected files are selected build-source inputs. This campaign deliberately leaves them unchanged to preserve the current source/manifest/context/request identities. The required alternative is an equivalent or stricter policy implemented under newly recomputed bindings, with representative tagged-shape tests and no weakening of the no-suppression rule. Full SPDX validation, completeness and human review remain post-build requirements. Detailed sources are in [`after_four_pos_2a_gate_c2_delegated_decision_primary_source_research.md`](after_four_pos_2a_gate_c2_delegated_decision_primary_source_research.md).

### 7. Authorization B progression

Decisions 01–06 were evaluated in order, but Decision 06 received `REQUIRE_ALTERNATIVE_SCAN_POLICY`, not its exact acceptance outcome. The dependency rule therefore makes `PROCEED` invalid. Decision 07 is `DEFER_PENDING_EVIDENCE`; the current proposed six-field bytes must not be issued. The valid next step is scan-contract remediation under newly recomputed canonical bindings, followed by revalidation and human ratification through the existing contract or an additive reviewed provenance extension—never fabricated Owner fields.

## E. Validation and authority boundary

The delegated validator must report seven recorded assessments, Decision 07 `DEFER_PENDING_EVIDENCE`, canonical provenance unsupported, seven canonical null decisions, `NOT_AUTHORIZED`, separate Authorization B still required, successor image `NOT_BUILT`, Authorization C `NOT_READY`, and Gate C2 `NOT_EXECUTED_NO_PASS`.

The canonical Owner validator must continue reporting `OWNER_DECISIONS_PENDING`. The Authorization C template remains null and explicitly requires an actual image, accepted scan/provenance evidence, candidate and execution manifest before it can be ready (`pos-2a-gate-c2-successor/authorization-c-template.json:2-23`).

## F. Technical verification

Every command below ran from the repository root. None invoked Docker, a database, an image build/pull, a scanner, or Gate C2.

Core validators and tests:

| Exact command | Exit | Observed result |
|---|---:|---|
| `ruby docs/research/pos-2a-gate-c2-successor/validate-delegated-decision-assessment.rb docs/research/pos-2a-gate-c2-successor/owner-coordinator-decision-package.json 2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e docs/research/pos-2a-gate-c2-successor/owner-decision-record-template.json docs/research/pos-2a-gate-c2-successor/delegated-decision-assessment.json a4d07eed953b39254cb2638c20b413435183efb589946253f04b67af916039c9` | 0 | Seven outcomes validated; 7/7 canonical decisions null; Decision 07 deferred; no authority/build/C/PASS. |
| `ruby docs/research/pos-2a-gate-c2-successor/validate-canonical-evidence.rb` | 0 | `PASS`: 12 JSON files, 27 inventory hashes, exact B/C bindings, seven pending decisions, no authority issued. |
| `ruby docs/research/pos-2a-gate-c2-successor/validate-owner-decision-record.rb docs/research/pos-2a-gate-c2-successor/owner-coordinator-decision-package.json 2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e docs/research/pos-2a-gate-c2-successor/owner-decision-record-template.json` | 0 | `OWNER_DECISIONS_PENDING`; all seven IDs pending; separate B still required. |
| `ruby docs/research/pos-2a-gate-c2-successor/delegated-decision-assessment-test.rb --seed 24521` | 0 | 5 runs, 20 assertions, 0 failures, 0 errors, 0 skips; includes generic-approval, impersonation, wrong-selection, dependency and populated-template rejection. |
| `ruby docs/research/pos-2a-gate-c2-successor/owner-decision-record-test.rb --seed 24521` | 0 | 13 runs, 96 assertions, 0 failures, 0 errors, 0 skips. |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test -e 'Dir["tools/gate_c2/test/*_test.rb"].sort.each { \|file\| require_relative file }' -- --seed 24521` | 0 | 78 runs, 367 assertions, 0 failures, 0 errors, 0 skips. |
| `ruby -Itools/gate_c2/host_controls/lib -Itools/gate_c2/host_controls/test -e 'Dir["tools/gate_c2/host_controls/test/*_test.rb"].sort.each { \|file\| require File.expand_path(file) }' -- --seed 24521` | 0 | 14 runs, 114 assertions, 0 failures, 0 errors, 0 skips. |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/host_failure_paths_test.rb --seed 24521` | 0 | 2 runs, 28 assertions, 0 failures, 0 errors, 0 skips. |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/runner_entrypoint_authorization_test.rb --verbose --seed 24521` | 0 | 1 run, 0 assertions, 0 failures, 0 errors, 1 skip: opt-in preparation integration environment variable was not set. |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/runner_inventory_uid_test.rb --verbose --seed 24521` | 0 | 1 run, 0 assertions, 0 failures, 0 errors, 1 skip: opt-in preparation integration environment variable was not set. |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/postgres_role_security_test.rb --verbose --seed 24521` | 0 | 2 runs, 0 assertions, 0 failures, 0 errors, 2 skips: opt-in preparation integration environment variable was not set. |
| `ruby script/verify_documentation.rb` | 1 | Both campaign-added documents passed after normalizing `Document status: ACTIVE`. The repository-wide check still reports five baseline lifecycle errors: four files are canonical inventory-hashed artifacts and one is a retained historical closure report. They are not rewritten in this campaign because doing so would alter canonical/historical evidence outside the delegated assessment. |

Identity and immutability checks:

| Exact command | Exit | Observed result |
|---|---:|---|
| `tools/gate_c2/bin/prepare-build-context "$PWD" 099bc60f1c0764681bcfb45a4ba7267ea890267b /private/tmp/after-four-gate-c2-delegated-20261201-final-one/context` | 0 | 577 files; manifest `061bcfd6ef74b98fac96960547072279f36689e7aa67794aa60311d18025500a`; context `0d43b9b779686e102da9953233b307149680829e6d9be9d0790f2303b7df4c74`. |
| `tools/gate_c2/bin/prepare-build-context "$PWD" 099bc60f1c0764681bcfb45a4ba7267ea890267b /private/tmp/after-four-gate-c2-delegated-20261201-final-two/context` | 0 | Same 577 files and identities. |
| `diff -qr /private/tmp/after-four-gate-c2-delegated-20261201-final-one/context /private/tmp/after-four-gate-c2-delegated-20261201-final-two/context` | 0 | No differences. |
| `shasum -a 256 docs/research/pos-2a-gate-c2-successor/owner-coordinator-decision-package.json docs/research/pos-2a-gate-c2-successor/owner-decision-record-template.json docs/research/pos-2a-gate-c2-successor/successor-build-request.json docs/research/pos-2a-gate-c2-successor/authorization-b-review-package.json docs/research/pos-2a-gate-c2-successor/preparation-manifest.json docs/research/pos-2a-gate-c2-successor/authorization-c-template.json` | 0 | Exact hashes were respectively `2604f3…`, `a293ee…`, `00f828…`, `e6b92f…`, `a7e041…`, `683e6f…`; all match the inventory. |
| `git diff --quiet 33c2a432f0bce97910c5f06e7113fd8c112ee0bb -- .dockerignore backend tools/gate_c2 docs/research/pos-2a-gate-c2-successor/owner-coordinator-decision-package.json docs/research/pos-2a-gate-c2-successor/owner-decision-record-template.json docs/research/pos-2a-gate-c2-successor/successor-build-request.json docs/research/pos-2a-gate-c2-successor/authorization-b-review-package.json docs/research/pos-2a-gate-c2-successor/authorization-c-template.json docs/research/pos-2a-gate-c2-successor/preparation-manifest.json` | 0 | Selected build inputs and canonical machine artifacts are byte-unchanged from baseline. |

The Owner mandate bytes were independently hashed before the delegated artifact was written; their SHA-256 is `a4d07eed953b39254cb2638c20b413435183efb589946253f04b67af916039c9`. The local attachment path is intentionally omitted from repository content.

The stale-identity audit enumerated every `docs/**/*.md` file declaring `Document status: ACTIVE`, loaded all 21 identities under `artifact-inventory.json` → `superseded_active_identities`, and required every match to have adjacent `historical`, `superseded`, `obsolete`, or `must not be used` classification. Exact command:

```bash
ruby -rjson -e 'inventory=JSON.parse(File.read("docs/research/pos-2a-gate-c2-successor/artifact-inventory.json")); stale=inventory.fetch("superseded_active_identities").flat_map{|entry| entry.values.grep(String).grep(/\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/)}.uniq; active=Dir["docs/**/*.md"].select{|path| File.read(path).match?(/\*\*Document status:\*\*\s*`?ACTIVE`?/)}; findings=[]; active.each{|path| lines=File.readlines(path); lines.each_with_index{|line,index| stale.each{|identity| next unless line.include?(identity); context=lines[[index-2,0].max..[index+2,lines.length-1].min].join; findings << [path,index+1,identity] unless context.match?(/historical|superseded|obsolete|must not be used/i)}}}; puts "ACTIVE_DOCUMENTS=#{active.length}"; puts "STALE_IDENTITIES=#{stale.length}"; puts "UNCLASSIFIED_STALE_ACTIVE_REFERENCES=#{findings.length}"; exit(findings.empty? ? 0 : 1)'
```

Exit was 0: 119 ACTIVE documents, 21 superseded identities, and zero unclassified stale ACTIVE references. The increase from the pre-campaign count is the two new ACTIVE campaign/research documents, both routed only to current identities. The relative-link check covered all three changed Markdown files and reported zero missing targets. `git diff --check` exited 0. A sensitive-path/secret-pattern scan returned no matches (the `rg` no-match exit was 1).

## G. Git workflow state

- Baseline: `33c2a432f0bce97910c5f06e7113fd8c112ee0bb`.
- Feature branch: `docs/pos-2a-gate-c2-delegated-owner-decisions`.
- The branch contains only the seven intended files described by this report; final commit SHA, push result and PR URL are reported in the external handoff because a commit cannot embed its own SHA without changing it.
- Direct pushes to `development` and `main` are prohibited; merge remains Owner-controlled.

Final authority state:

- `AUTHORIZATION B: NOT GRANTED`
- `SUCCESSOR IMAGE: NOT BUILT`
- `AUTHORIZATION C: NOT READY — NOT AUTHORIZED`
- `GATE C2: NOT EXECUTED — NO PASS`
