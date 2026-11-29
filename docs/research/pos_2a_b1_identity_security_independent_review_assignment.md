# AFTER FOUR — POS-2A B1 Identity Authorization/Security Independent Review Assignment

**Assignment status:** `REVIEWER_INSTRUCTIONS_ONLY`

**Bundle:** `POS-2A-B1-EXTERNAL-REVIEW-2026-11-27-R1`

**Repository baseline:** `development` at `7efb60b028de02126e8fc01762203f385005019e`

**Review track:** Identity authorization/security

**Independent review status:** `NOT_STARTED`

## 1. Purpose and authority

This document instructs a future independent Identity authorization/security reviewer. It does not assign a reviewer, record a declaration, perform a review, resolve a finding, recommend approval by itself, or authorize Gate B or implementation.

The review is limited to the B1 design and its proposed exact implementation boundary. The reviewer must distinguish design assertions, current repository evidence, proposed future controls, and tests actually executed.

## 2. Required reviewer competence

The reviewer must disclose relevant practical competence in:

- authentication and server-side Session security;
- authorization systems and closed capability design;
- application-security review and threat modeling;
- fail-closed evidence evaluation; and
- MFA assurance modeling without conflating Session MFA and action-level step-up.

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

Inspect the complete R1 bundle, with particular attention to Gate B package §§3.1–3.2, 4, 5.1, 6.2–6.3, 9.1, 11, 12.1, 15.1, 15.3, 16, and 17 and repository evidence §§3, 9, 14–17, 19–23.

Inspect the relevant current source areas at the recorded HEAD:

- `trusted_authorization_context.rb` and `authenticate_session.rb`;
- `capability_identifier.rb`, `authorization_request.rb`, and `authorize.rb`;
- current Session issuance, verification, revocation, and HTTP-context derivation;
- existing self-session policy/controller/composition call sites;
- focused authentication, authorization, Session, and policy specs; and
- proposed Identity Domain/Application paths in the 37-path manifest, treating missing paths as design rather than implemented controls.

The reviewer may inspect existing tests as evidence of current behavior. Do not report RSpec, security tooling, or another command as passed unless the reviewer actually executed it and records the exact command and result.

## 6. Required questions

Answer every question with reasoned evidence:

1. Is the existing `TrustedAuthorizationContext` sufficient as the authoritative identity input, and can it be issued only from verified server-side Session evidence?
2. Is `PosCapability` genuinely closed and isolated from `CapabilityIdentifier` and self-session `Authorize`?
3. Can arbitrary strings, implicit conversions, shared registries, duck typing, prefix matching, wildcard matching, or equality coercion bypass the closed capability vocabulary?
4. Is the role × capability × exact-Branch scope × Session-MFA matrix exhaustive for all eleven approved capabilities?
5. Are Organization-wide Owner rules and exact-Branch non-Owner rules unambiguous, including Owner's lack of Employee/Workforce prerequisite and Staff's manager-only denials?
6. Does Branch Manager MFA apply to every manager Session as Gate A requires?
7. Does the Session-MFA-only Interface avoid freezing or implying action-level step-up, request fingerprints, replay design, provider/fallback, numeric parameters, device trust, recovery, invalidation, or PIN equivalence?
8. Do stale, ambiguous, inconsistent, missing, unavailable, malformed, cross-Organization, and cross-Branch facts fail closed without foreign-existence disclosure?
9. Are the cross-type regression expectations sufficient to preserve the existing self-session authorization path?
10. Are every B1 non-activation condition and the distinction among `ALLOW_IN_POLICY`, production evidence, and production permission independently testable?

## 7. Rejection conditions

Return `REJECT` if any of the following applies:

- caller-supplied User, Organization, Branch, role, capability, or assurance becomes authoritative;
- existing self-session authorization can accept a POS capability;
- arbitrary strings, coercion, duck typing, prefix, or wildcard behavior can create authority;
- production permission is inferred from `ALLOW_IN_POLICY` or test-Adapter evidence;
- an unresolved MFA or step-up decision is silently treated as approved;
- unavailable, malformed, stale, ambiguous, or conflicting evidence can allow;
- Branch Manager operation can proceed without required Session MFA; or
- a denial path leaks foreign Organization or Branch existence.

## 8. Explicit exclusions

This review does not authorize or review implementation of:

- B1 source or test changes;
- schema, migration, or `structure.sql` changes;
- production composition wiring or authorization activation;
- assignment or link mutations;
- an MFA provider, enrollment, recovery, fallback, or numeric parameter choice;
- action-level step-up or request-fingerprint/replay design;
- an Audit producer;
- frontend, deployment, or production use; or
- any resolution of `POS-2A-B-OD-06` or `POS-2A-B-OD-07`.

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
| Finding ID | Unique `POS2A-B1-IDENT-NNN` identifier |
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
- Review track: Identity authorization/security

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
