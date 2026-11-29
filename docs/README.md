# AFTER FOUR documentation index

**Status:** Canonical documentation entry point

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-11-30

**Scope:** Navigation and source-of-truth routing; this index grants no implementation or operational authority

Start here. Detailed documents remain authoritative only for the responsibility assigned below. A proposal, ballot, candidate, research report, or evidence artifact does not become an Owner decision merely because it is linked from this index.

## Canonical control plane

| Need | Authoritative source |
|---|---|
| Owner-confirmed business and architecture decisions | [Owner Decision Baseline](architecture/after_four_owner_decision_baseline.md) |
| Current project and milestone state | [Project status and milestone register](architecture/after_four_project_status_and_milestone_register.md) |
| Workstream ownership, active source and next gate | [Workstream register](architecture/after_four_workstream_register.md) |
| Evidence location, provenance and verification boundary | [Evidence provenance index](architecture/after_four_evidence_provenance_index.md) |
| Accepted architecture, ADR state and dependency direction | [Architecture and ADR index](architecture/after_four_architecture_and_adr_index.md) |
| Canonical data, schemas, commercial inputs and original source artifacts | [Canonical data and artifact register](architecture/after_four_canonical_data_and_artifact_register.md) |
| Superseded and noncanonical historical material | [Controlled historical archive](archive/README.md) |
| Removed-document provenance and canonical replacements | [Documentation disposition manifest](archive/document-disposition-2026-11-30.csv) |

The registers route readers to detail instead of restating it. If a register conflicts with the Owner Decision Baseline, the baseline controls Owner-confirmed decisions. If implementation evidence conflicts with an older plan, the implementation and its verified evidence control implementation state, while the older plan remains historical.

## Product and engineering detail

- Domain ownership and vocabulary: [Business Domain Model](architecture/after_four_business_domain_model.md).
- Project-wide source-code responsibilities: [DDD Foundation](architecture/after_four_ddd_foundation.md) and [ADR-0011](architecture/adr/0011-project-wide-layered-ddd.md).
- API surface: [API Contract](architecture/after_four_api_contract.md) and [API Error Catalog](architecture/after_four_api_error_catalog.md).
- Data model: [Data Dictionary](architecture/after_four_data_dictionary.md), [Data Integrity Rules](architecture/after_four_data_integrity_rules.md), and [ERD](architecture/after_four_erd.md).
- Frontend design history: [`design/`](design/).
- Testing standards: [Testing Standards](development/after_four_testing_standards.md).
- Research and gated preparation: [`research/`](research/). Research is evidence or preparation, not authority unless an authoritative decision source explicitly accepts it.

## Status language

- `CANONICAL`: controls the responsibility expressly assigned to the document.
- `ACCEPTED`: approved architecture or decision within its stated boundary.
- `IMPLEMENTED`: code exists for the stated boundary; it does not imply production authorization.
- `PREPARED_NOT_AUTHORIZED`: a package or candidate exists but its execution gate has not been granted.
- `HISTORICAL`: retained for provenance and reconstruction, not current implementation authority.
- `EXTERNAL_EVIDENCE`: immutable evidence stored outside Git and identified by path and digest.

## Maintenance rule

Update the narrow authoritative register and link to detailed evidence. Do not create another project-wide summary. Preserve historical decision wording and evidence hashes; classify superseded records in the controlled archive rather than silently rewriting them.

Historical working documents removed during consolidation remain reproducible from the Git object named in the disposition manifest. Restore one only when its unique detail becomes operationally necessary; do not reintroduce superseded status chains as active navigation.

## Inherited ownership and status

Explicit metadata inside a document takes precedence. A document without explicit `Owner` or `Status` metadata inherits the following classification, so absence of front matter never makes it an unclassified authority:

| Location or registration | Inherited owner | Inherited status and relationship |
|---|---|---|
| Documents named in the canonical control-plane table | Owner named by the linked register, otherwise repository maintainers | `CANONICAL` only for the responsibility assigned by that register. |
| Accepted ADRs under `architecture/adr/` | AFTER FOUR architecture maintainers | The status declared inside the ADR; related architecture documents are supporting guidance. |
| Other `architecture/` documents | AFTER FOUR architecture maintainers | `SUPPORTING_REFERENCE`; authoritative only where a canonical register or accepted ADR expressly assigns responsibility. |
| `research/` | Accountable workstream in the [workstream register](architecture/after_four_workstream_register.md) | `EVIDENCE_OR_PREPARATION`; never an Owner decision or implementation authorization by location alone. |
| `design/`, `planning/`, `development/`, and `testing/` | AFTER FOUR repository maintainers | `SUPPORTING_REFERENCE`; historical phases remain evidence of prior thinking when a canonical source supersedes them. |
| `archive/` | AFTER FOUR repository maintainers | `HISTORICAL` or `RECOVERY_ONLY`; never active implementation authority. |

Only the control-plane documents, accepted ADRs, executable repository artifacts, and sources explicitly assigned by those records are active authorities. Every other retained document is supporting or historical and must be interpreted through the applicable register.
