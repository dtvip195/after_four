# POS-2A Gate C2 Owner/coordinator decision worksheet

**Document status:** SUPERSEDED

**State:** `HISTORICAL_BUILD_3_HUMAN_OWNER_WORKSHEET`

**Current routing:** The human Owner package and null template remain preserved, but current Build 4 and delegated-authority routing is defined by the [ACTIVE execution specification](../../architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md). The Build 3 identities below are superseded and unissued.

Status: `OWNER_DECISIONS_PENDING`

Authority: `NOT_AUTHORIZED`

Decision package SHA-256: `2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e`

This worksheet presents choices; it does not record approval. The canonical factual record is
`owner-coordinator-decision-package.json`. The pre-bound machine template is
`owner-decision-record-template.json`, with every `owner_decision` deliberately `null`.

## Exact active bindings

- Request ID: `POS-2A-B2-TOPOLOGY-C-GATE-C2-SUCCESSOR-BUILD-3`
- Build request: `00f828836eaa9f91639ec6723235eb4340fafd29bc1da86c2e16aa558a9cda4e`
- Source commit: `099bc60f1c0764681bcfb45a4ba7267ea890267b`
- Source manifest: `061bcfd6ef74b98fac96960547072279f36689e7aa67794aa60311d18025500a`
- Build context: `0d43b9b779686e102da9953233b307149680829e6d9be9d0790f2303b7df4c74`
- Proposed six-field Authorization B decision: `68d0d6bd3af27bcc1c7b9f83927f9e13122be6a6289ca31dec6ae641353cb06a`
- Review wrapper: `e6b92f7ba68763aa2caddc4be6a25c73f2b10ff377203ac0f590c57a4bad3510`

Exact request-bound exception states:

- `G2-EXC-01 AUTHORIZATION_EXPIRY_REVOCATION_SINGLE_USE: NOT_IMPLEMENTED_POLICY_LIMITATION`
- `G2-EXC-02 UPSTREAM_SIGNED_PROVENANCE: UNVERIFIED`
- `G2-EXC-03 HISTORICAL_PRE_POST_WORKTREE_FINGERPRINT: INDETERMINATE; FUTURE_CONTROL_REQUIRED`
- `G2-EXC-04 DOCKER_DEFAULT_BRIDGE: UNATTRIBUTED_CHANGE; FUTURE_BASELINE_REQUIRED`
- `G2-EXC-05 IMAGE_LEVEL_CVE_ANALYSIS: PENDING_SUCCESSOR_IMAGE`

## Choices

| Decision | Exact allowed outcomes | Technical recommendation and consequence |
|---|---|---|
| `C2-OWNER-01-LIFECYCLE` | `ACCEPT_WITH_RECORDED_LIMITATION`; `REQUIRE_STATEFUL_V2_REMEDIATION`; `DECLINE`; `DEFER_PENDING_EVIDENCE` | Bounded acceptance permits review for this exact request but does not make copied authorization bytes single-use. Requiring v2 or declining blocks Authorization B. |
| `C2-OWNER-02-POSTGRES-PROVENANCE` | `ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION`; `REQUIRE_CRYPTOGRAPHIC_VERIFICATION`; `DECLINE`; `DEFER_PENDING_EVIDENCE` | Provenance remains unverified: no approved signer/trust root, platform child digest, or verification bundle exists. Acceptance is an explicit one-build exception, not proof. |
| `C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY` | `ACCEPT_HISTORICAL_CUSTODY_EXCEPTION`; `REQUIRE_VERIFIABLE_CUSTODY`; `DECLINE`; `DEFER_PENDING_EVIDENCE` | Acceptance is limited to historical digest `sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f`; it grants no general publisher trust. |
| `C2-OWNER-04-HISTORICAL-FINGERPRINT` | `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS`; `DECLINE_LINEAGE`; `DEFER_PENDING_EVIDENCE` | Preserve historical state as `INDETERMINATE`; acceptance never waives fresh matching pre/post Build 3 captures. |
| `C2-OWNER-05-HISTORICAL-DOCKER` | `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS`; `REQUIRE_CLEAN_EXECUTION_ENVIRONMENT`; `DECLINE_LINEAGE`; `DEFER_PENDING_EVIDENCE` | Preserve historical state as `UNATTRIBUTED_CHANGE`; acceptance never waives fresh daemon/network captures or fail-closed delta review. |
| `C2-OWNER-06-SCAN-POLICY` | `APPROVE_RECOMMENDED_SCAN_POLICY_WITH_PINNED_ASSETS_REQUIRED`; `REQUIRE_ALTERNATIVE_SCAN_POLICY`; `DECLINE`; `DEFER_PENDING_EVIDENCE` | The proposal names Syft `1.57.2` and Grype `0.121.3`, but no approved asset digests exist. Approval requires exact pinned assets before scanning and does not approve future findings. |
| `C2-OWNER-07-AUTHORIZATION-B` | `PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE`; `DECLINE_AUTHORIZATION_B`; `DEFER_PENDING_EVIDENCE` | May be recorded only after 01–06. `PROCEED` is valid only when all six use their exact acceptance outcomes, and still does not issue Authorization B. |

## Required Owner/coordinator fields

For each chosen decision, replace only `owner_decision: null` with:

```json
{
  "outcome": "ONE_EXACT_ALLOWED_OUTCOME",
  "decision_text": "Owner/coordinator-authored decision text for this exact scope",
  "decided_at": "RFC3339 timestamp with timezone",
  "approval_provenance": {
    "authority": "OWNER or OWNER_COORDINATOR",
    "actor": "Owner/coordinator-provided identity",
    "source_type": "OWNER_PROVIDED_RECORD",
    "source_reference": "Owner/coordinator-provided immutable reference"
  }
}
```

Do not add an overall approval field, broaden a scope, alter evidence hashes, or infer a decision
from chat context. Set top-level `status` to `OWNER_DECISIONS_RECORDED` only when all seven
decisions are non-null. Otherwise it remains `OWNER_DECISIONS_PENDING`.

Validate read-only with:

```text
ruby docs/research/pos-2a-gate-c2-successor/validate-owner-decision-record.rb \
  docs/research/pos-2a-gate-c2-successor/owner-coordinator-decision-package.json \
  2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e \
  OWNER_PROVIDED_DECISION_RECORD.json
```

## Separate Authorization B boundary

Even a valid `PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE` record produces only
`READY_FOR_OWNER_AUTHORIZATION_B_REVIEW`. The Owner/coordinator must separately author or issue
the exact six-field decision bytes below after independent recomputation. This repository does not
currently contain issued Authorization B.

A separately issued, exact Authorization B permits only one successor-image build for request
`POS-2A-B2-TOPOLOGY-C-GATE-C2-SUCCESSOR-BUILD-3`, after fresh preflight, using the exact bound source
commit, source manifest and build context above. It explicitly does not permit Gate C2 execution,
runtime proof collection, Authorization C, acceptance of any future candidate or finding, or final PASS.

```json
{"status":"GATE_C2_SUCCESSOR_BUILD_AUTHORIZED","request_id":"POS-2A-B2-TOPOLOGY-C-GATE-C2-SUCCESSOR-BUILD-3","build_request_sha256":"00f828836eaa9f91639ec6723235eb4340fafd29bc1da86c2e16aa558a9cda4e","source_commit":"099bc60f1c0764681bcfb45a4ba7267ea890267b","source_manifest_sha256":"061bcfd6ef74b98fac96960547072279f36689e7aa67794aa60311d18025500a","build_context_sha256":"0d43b9b779686e102da9953233b307149680829e6d9be9d0790f2303b7df4c74"}
```

The JSON line above has one trailing newline in the proposed artifact and SHA-256
`68d0d6bd3af27bcc1c7b9f83927f9e13122be6a6289ca31dec6ae641353cb06a`.
