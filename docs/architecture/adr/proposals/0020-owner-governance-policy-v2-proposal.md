---
status: superseded
date: 2026-12-06
applied: false
---

# ADR-0020 Owner governance policy v2 proposal

**Document status:** SUPERSEDED
**Historical state:** Superseded by [ADR-0021](../0021-qualified-majority-owner-governance.md)
**Admission amendment:** [ADR-0027](../0027-platform-root-owner-admission-authority.md) supersedes every proposed Owner-vote admission rule below; those statements are retained as historical evidence only.
**Decision status:** Approved by the Owner as `qualified-majority-v2` on 2026-12-06 and recorded canonically in ADR-0021
**Applied:** This proposal record remains unapplied; ADR-0021 is applied

This document preserves the pre-approval proposal and must not be read as the current decision record.
Its earlier conditional and admission wording remains historical evidence. Current
`qualified-majority-v2` behavior covers non-admission governance only.

## Proposed amendment

Adopt `qualified-majority-v2` for new Brand Owner Membership proposals while preserving equal active Owners and every historical proposal's immutable policy snapshot. Use action-specific thresholds: two-thirds for addition and permanent removal, simple majority for routine suspension/restoration, unilateral delayed voluntary departure with final-Owner protection, and temporary emergency suspension initiated by one non-target Owner only after Root security countersign and followed by majority review within 72 hours. Removal continues to require Root countersign after the Owner threshold. Root is never an Owner, voter or business tie-break.

Non-response is an abstention, never manufactured consent. The eligible set is snapshotted when proposed and revalidated before execution; target Owners cannot decide their own membership change. Additions have a 48-hour notice, departures/removals a 72-hour delay, and ordinary proposals expire after seven days. The final active Owner cannot depart, be suspended or be removed; Root may lock compromised authentication and initiate recovery but cannot appoint itself or a replacement through emergency authority.

## Context and trade-off

The current `provisional-v1` unanimity rule maximizes single-dissenter protection but allows one unavailable or compromised non-target Owner to freeze additions, departures and security action indefinitely. Simple majority is too capture-prone for permanent membership changes. The proposed qualified-majority model improves liveness while retaining target exclusion, delay, Root security countersign, immutable evidence, notification and final-Owner protection.

The complete scenario analysis and authorization matrix are in [AF-OWNER-GOV-RESEARCH-001](../../../research/after_four_owner_governance_policy_research.md).

## Consequences if approved

Approval would authorize a new immutable policy record and policy-dependent Application behavior for new proposals only. Existing v1 proposals would not be reinterpreted. Database migrations, expiry/review jobs, notifications, lifecycle tests and browser scenarios would still be implemented and verified before v2 activation. Until explicit Owner approval names `qualified-majority-v2`, ADR-0020 and executable `provisional-v1` behavior remain unchanged.
