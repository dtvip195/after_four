# AFTER FOUR — POS-2A B1 Architecture/DDD Independent Review Assignment

**Assignment status:** `REVIEWER_INSTRUCTIONS_ONLY`

**Bundle:** `POS-2A-B1-EXTERNAL-REVIEW-2026-11-27-R1`

**Repository baseline:** `development` at `7efb60b028de02126e8fc01762203f385005019e`

**Review track:** Architecture/DDD

**Independent review status:** `NOT_STARTED`

## 1. Purpose and authority

This document instructs a future independent Architecture/DDD reviewer. It does not assign a reviewer, record a declaration, perform a review, resolve a finding, recommend approval by itself, or authorize Gate B or implementation.

The review is limited to the B1 design and its proposed exact implementation boundary. The reviewer must distinguish design assertions, current repository evidence, proposed future controls, and tests actually executed.

## 2. Required reviewer competence

The reviewer must disclose relevant practical competence in:

- Domain-Driven Design and layered architecture;
- Ruby/Rails modular-monolith architecture;
- deep Module and Interface design, Seam placement, and Adapter roles;
- dependency direction and Packwerk-style package enforcement; and
- production reachability, runtime composition, and their security implications.

A title alone is not evidence of competence.

## 3. Independence declaration

Before reviewing, the reviewer must state:

- whether they authored any reviewed design or implementation;
- whether they participated in prior decisions or approvals;
- every financial, organizational, personal, or professional conflict of interest;
- whether they can provide an impartial assessment; and
- whether they accept the assignment or must recuse.

Do not begin the technical review without a complete declaration. No reviewer name, qualification, declaration, or independence determination is supplied by this assignment.

## 4. Bundle integrity gate

Before review, independently compute SHA-256 for all three files and compare exact lowercase hexadecimal values:

| Required R1 file | Expected SHA-256 |
|---|---|
| [Gate B package](../architecture/after_four_pos_milestone_2a_gate_b_implementation_authorization_package.md) | `2fe9167724f1212dd51aff89250f5f56c77a694b6f86c6baeb8895d079a5dfaa` |
| [Repository evidence](pos_milestone_2a_gate_b_repository_evidence.md) | `14d44435c59a5632c3c3b8e218741cc1982d490cc70f70c170e093aefbc4d3a9` |
| [POS status](../architecture/after_four_pos_business_features_status.md) | `4899f967e29d8333105a423c8a52293627dabbc0523209c7a020154ab2ee9600` |

Record the observed hashes in the report. If any file is missing, unreadable, or has a different hash, stop and return `UNABLE_TO_REVIEW`; request a new bundle revision. Do not normalize, reformat, or repair a bundle file.

## 5. Review scope

Inspect the complete R1 bundle, with particular attention to Gate B package §§2, 5, 9, 10, 12, 14, 15.1–15.2, and 17 and repository evidence §§7, 14, 19–23.

Inspect the relevant current source areas at the recorded HEAD:

- ADR-0011 and ADR-0012;
- Identity, Organization, and Workforce `package.yml` files;
- `backend/app/composition/identity_composition.rb`;
- `backend/spec/architecture/i1_dependency_spec.rb`;
- existing composition, route, policy, job, callback, and autoload/eager-load entry areas relevant to reachability; and
- all 37 exact paths in Gate B package §9.1, classifying proposed paths as design rather than implemented source.

Packwerk configuration and existing specs are inspection evidence. Do not report Packwerk, RSpec, eager-load, or another command as passed unless the reviewer actually executed it and records the exact command and result.

## 6. Required questions

Answer every question with reasoned evidence:

1. Is `AuthorizeBusinessOperation` a genuine deep Module with a coherent, narrow Interface and meaningful leverage/locality, or a shallow pass-through?
2. Are the proposed Domain, Application, and Infrastructure responsibilities correctly placed under ADR-0011?
3. Are Organization and Workforce dependencies expressed only through permitted Application contracts and Identity-owned Adapters?
4. Does the design preserve Identity ownership of authorization decisions without reproducing another context's business rules?
5. Is separate closed `PosCapability` ownership compatible with the existing self-session authorization Module?
6. Can a test-only Adapter, test support constant, or authorization result become reachable or consumable from production accidentally?
7. Are the proposed negative architecture tests and future call-graph/eager-load evidence sufficient without treating Ruby visibility, comments, autoloadability, or Packwerk as runtime security controls?
8. Is the exact 37-path manifest bounded, complete, internally consistent, and free of implied unlisted security-critical changes?
9. Does B1 remain independent of unresolved Gate B decisions and excluded later slices?
10. Are rollback, failure, and non-activation boundaries credible for an inert code-only slice?

## 7. Rejection conditions

Return `REJECT` if any of the following applies:

- production can consume test-only authorization evidence;
- a generic, dynamic, caller-controlled, or alternate activation path is introduced;
- dependency direction violates context ownership or imports foreign Infrastructure;
- the proposed boundary silently grants production capability;
- the manifest omits a necessary security-critical modification or permits unbounded scope;
- business rules move into composition or Presentation;
- a proposed Interface is a speculative or shallow Seam without justified variation; or
- non-activation relies only on Ruby visibility, comments, autoloadability, or Packwerk.

## 8. Explicit exclusions

This review does not authorize or review implementation of:

- B1 source or test changes;
- schema, migration, or `structure.sql` changes;
- production composition wiring or authorization activation;
- assignment or link mutations;
- an MFA provider or action-level step-up;
- an Audit producer;
- frontend, deployment, or production use; or
- any later B2–B7 slice except where needed to verify that B1 does not absorb it.

## 9. Outcome and findings requirements

Return exactly one outcome:

- `ACCEPT`
- `ACCEPT_WITH_NON_BLOCKING_FINDINGS`
- `REJECT`
- `UNABLE_TO_REVIEW`

A design description is not proof that a control is implemented.

Each finding must include:

| Field | Required content |
|---|---|
| Finding ID | Unique `POS2A-B1-ARCH-NNN` identifier |
| Severity | `BLOCKER`, `HIGH`, `MEDIUM`, or `LOW` |
| Location | Exact document section and applicable source path |
| Evidence | Reproducible observation and reasoning |
| Impact | Architecture, security, or operational consequence |
| Remediation | Exact required correction |
| Closure | Objective evidence required to close |
| Gate effect | Whether it blocks Gate B authorization |

Any unanswered question, incomplete independence declaration, integrity mismatch, or open `BLOCKER` requires `REJECT` or `UNABLE_TO_REVIEW`, as applicable.

## 10. Reviewer report template

### 10.1 Reviewer identity and qualifications

- Name:
- Relevant qualifications and experience:
- Review track: Architecture/DDD

### 10.2 Independence and conflicts

- Authored reviewed design or implementation:
- Participated in prior decisions or approvals:
- Financial/organizational/personal/professional conflicts:
- Able to provide an impartial assessment:
- Declaration outcome:

### 10.3 Bundle verification

- Bundle ID:
- Gate B package observed SHA-256:
- Repository evidence observed SHA-256:
- POS status observed SHA-256:
- Integrity result:

### 10.4 Scope and exclusions

- Scope reviewed:
- Explicit exclusions applied:

### 10.5 Documents and source areas inspected

- Documents:
- Source/configuration/spec areas:
- Commands actually executed and results:

### 10.6 Required questions and reasoned answers

Answer questions 1–10 individually.

### 10.7 Findings register

Use the fields in §9 for every finding. State `NO_FINDINGS` when applicable.

### 10.8 Unverified assumptions and limitations

- Unverified assertions:
- Evidence unavailable:
- Review limitations:

### 10.9 Overall outcome

Choose one exact outcome from §9 and justify it.

### 10.10 Explicit Gate B recommendation

State whether the reviewed B1 package should proceed to Owner Gate B consideration, requires remediation first, or cannot be assessed. This is advice only and is not authorization.

### 10.11 Signature and review date

- Reviewer signature/attestation:
- Review date and timezone:

## 11. Terminal status

No independent review has yet occurred. These are reviewer instructions, not a completed review or approval.

`GATE_A_APPROVED`

`GATE_B_NOT_AUTHORIZED`

`IMPLEMENTATION_NOT_STARTED`

`CONTROL_ACCEPTANCE_NOT_STARTED`

`OPERATIONAL_ACCEPTANCE_NOT_STARTED`
