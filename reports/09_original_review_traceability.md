# Original Modernization Review Traceability

**Document status:** ACTIVE

This matrix preserves all twelve original modernization finding IDs separately from the eleven
post-merge findings. The post-merge IDs are mapped where the independent review reopened or identified
an analogous defect.

| Original finding | Post-merge relationship | Current disposition and evidence |
|---|---|---|
| REV-C1 — Owner governance removed | Reopened as PM-C1 under the superseded “initial then vote” rule | **CLOSED UNDER REPLACEMENT AUTHORITY.** ADR-0027 gives Root sole admission authority; non-admission governance and history remain. Root policy/request/concurrency/browser evidence passes. |
| REV-C2 — VPN substituted for LAN | Reopened as merge-introduced PM-C2 | **CLOSED AT REPOSITORY SCOPE.** Active Tailscale/VPN instructions removed and topology passes. Physical LAN remains NOT VERIFIED. |
| REV-C3 — governance history deletion | Reopened as PM-H2 verification gap | **CLOSED.** Populated real-schema migration preserves evidence and proves rollback/repair/retry; 3/3 paired populated migration specs pass. |
| REV-H1 — Branch orchestration in Infrastructure | Original path remained closed | **CLOSED.** Brand Management Application workflow/ports remain; full Rails and Packwerk pass. |
| REV-H2 — Platform Active Record leakage | Original path remained closed | **CLOSED.** Snapshot/directory boundaries remain; no regression in architecture/full suite. |
| REV-H3 — populated Permission Profile migration absent | Original path remained closed | **CLOSED.** Existing populated fixture passes beside the new governance fixture; 3/3. |
| REV-H4 — stale/skipped Root E2E | Reopened as PM-H1 | **CLOSED.** Expanded real Root journey passes independently and within 75/75 full browser tests; claims distinguish request/topology/physical evidence. |
| REV-M1 — Identity Application runtime configuration | Original path closed; analogous Platform defect became PM-H3 | **CLOSED.** Identity remains ported; Platform now has its own runtime port/settings contract and composition adapter. Guards pass. |
| REV-M2 — contradictory canonical documentation | Reopened as PM-M1 | **CLOSED.** ADR-0027/ADR-0021 and canonical documents reconciled; 389-document verification passes. |
| REV-L1 — oversized administration workflows | Reopened in part as PM-L1 | **RESIDUAL LOW.** Admission was extracted from the broad facade; remaining stable facade breadth is documented and separately deferrable. |
| REV-I1 — Root security needed positive/runtime proof | Repository controls had closed; physical LAN remained pending | **REPOSITORY CONTROLS VERIFIED.** Request, browser, security scan, and topology proof pass. Physical Windows/LAN acceptance remains NOT VERIFIED. |
| REV-I2 — Brand/Branch integrity needed runtime proof | Closed by prior remediation | **CLOSED.** Database constraints, tenant/authorization specs, real browser flows, and full regression pass. |

## Cross-reference to post-merge registry

- REV-C1 → PM-C1
- REV-C2 → PM-C2
- REV-C3 → PM-H2
- REV-H4 → PM-H1
- REV-M1 → analogous PM-H3 (the original Identity path stayed fixed)
- REV-M2 → PM-M1
- REV-L1 → PM-L1

REV-H1, REV-H2, REV-H3, REV-I1, and REV-I2 were rechecked rather than silently inherited as passed.
No original finding is omitted.
