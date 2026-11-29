# AFTER FOUR — POS-2A B1 Organization Contract Independent Review Assignment

**Assignment status:** `REVIEWER_INSTRUCTIONS_ONLY`

**Bundle:** `POS-2A-B1-EXTERNAL-REVIEW-2026-11-27-R1`

**Repository baseline:** `development` at `7efb60b028de02126e8fc01762203f385005019e`

**Review track:** Organization contract

**Independent review status:** `NOT_STARTED`

## 1. Purpose and authority

This document instructs a future independent Organization contract reviewer. It does not assign a reviewer, record a declaration, perform a review, resolve a finding, recommend approval by itself, or authorize Gate B or implementation.

The review is limited to the B1 design and its proposed exact implementation boundary. The reviewer must distinguish design assertions, current repository evidence, proposed future controls, and tests actually executed.

## 2. Required reviewer competence

The reviewer must disclose relevant practical competence in:

- Organization/Brand/Branch data modeling;
- Rails Application contracts and Infrastructure Adapters;
- PostgreSQL referential integrity and join semantics;
- multi-tenant data isolation; and
- fail-closed provider/consumer result and failure classification.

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

Inspect the complete R1 bundle, with particular attention to Gate B package §§3.1, 5.1, 6.1, 9.1, 11, 12.1, 15.1, and 15.4 and repository evidence §§4, 6, 14, 18–23.

Inspect the relevant current source areas at the recorded HEAD:

- the Organization reference-foundation migration and current `structure.sql`;
- Branch and Brand persistence records and associations;
- existing Brand ancestry contracts, query, reader Interface, Infrastructure Adapter, and provider specs;
- Identity's existing Organization consumer Adapter and consumer specs;
- Organization and Identity package dependency declarations; and
- proposed Organization/Identity Branch-scope paths in the 37-path manifest, treating missing paths as design rather than implemented controls.

The reviewer may inspect current constraints and tests as evidence of current behavior. Do not report database, RSpec, Packwerk, or another command as passed unless the reviewer actually executed it and records the exact command and result.

## 6. Required questions

Answer every question with reasoned evidence:

1. Is the Branch ancestry query Interface narrow, sufficient, and owned by Organization?
2. Does the Identity Adapter preserve Organization context while mapping into Identity-owned values without exposing persistence records or Organization Infrastructure?
3. Does the proposed provider/consumer contract distinguish `not_found`, `inconsistent`, `invalid`, and `unavailable` precisely?
4. Are missing or inconsistent Brand/Organization records detected and denied without accidental authorization?
5. Does result handling prevent disclosure that a Branch or Organization exists outside the trusted Session Organization?
6. Are current database FK/PK/non-null guarantees accurately distinguished from joined-query anomaly detection and statement consistency?
7. Are future cross-context Employee/Branch and assignment/Branch Organization integrity limitations stated accurately and left unresolved?
8. Are timeout, connection, duplicate/ambiguous, malformed-row, corrupt-parent, and unexpected Adapter/query failures classified safely?
9. Are proposed provider and consumer contract tests sufficient for every result-classification row, including states normally prevented by current constraints?
10. Is the provider/consumer failure behavior compatible with Identity's fail-closed authorization evaluation?

## 7. Rejection conditions

Return `REJECT` if any of the following applies:

- malformed, ambiguous, or inconsistent ancestry can resolve as a valid Branch;
- foreign Organization or Branch existence can be disclosed;
- persistence implementation or Active Record objects leak across the Application Interface;
- Identity accesses Organization Infrastructure directly;
- the query is presented as proving relational or cross-context integrity it cannot guarantee;
- missing parent rows collapse into ordinary `not_found` or success;
- provider failure can be interpreted as authorization success; or
- a result-classification row lacks provider and consumer verification requirements.

## 8. Explicit exclusions

This review does not authorize or review implementation of:

- B1 source or test changes;
- schema, migration, constraint, or `structure.sql` changes;
- production composition wiring or authorization activation;
- Employee Branch Assignment or other Workforce persistence;
- cross-context physical integrity mechanisms for future assignment tables;
- assignment or link mutations;
- an Audit producer;
- frontend, deployment, or production use; or
- any later B2–B7 slice except where needed to verify B1's stated limitations.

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
| Finding ID | Unique `POS2A-B1-ORG-NNN` identifier |
| Severity | `BLOCKER`, `HIGH`, `MEDIUM`, or `LOW` |
| Location | Exact document section and applicable source path |
| Evidence | Reproducible observation and reasoning |
| Impact | Security, architecture, or operational consequence |
| Remediation | Exact required correction |
| Closure | Objective evidence required to close |
| Gate effect | Whether it blocks Gate B authorization |

Any unanswered question, incomplete independence declaration, integrity mismatch, or open `BLOCKER` requires `REJECT` or `UNABLE_TO_REVIEW`, as applicable.

## 10. Reviewer report template

### 10.1 Reviewer identity and qualifications

- Name:
- Relevant qualifications and experience:
- Review track: Organization contract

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
