# AFTER FOUR Comprehensive Post-Merge Remediation — Executive Summary

**Document status:** ACTIVE

**Report date:** 2026-12-16 (Asia/Tokyo)

**Base SHA:** `8b8b91aea767af146d7c5544ddd52bf4279df586`

**Branch:** `fix/comprehensive-post-merge-remediation`

**Worktree:** `/private/tmp/after-four-comprehensive-post-merge-remediation`

**Result:** REPOSITORY REMEDIATION COMPLETE; READY FOR INDEPENDENT RE-REVIEW; NOT READY FOR PRODUCTION ACTIVATION

## Outcome

All two Critical and four High findings are closed at repository scope. Of the eleven post-merge
findings, eight are resolved, PM-C1 is reclassified and closed by the Owner's explicit replacement
decision, and two non-blocking findings retain documented residual risk: PM-M3 mobile build-tool
advisories and PM-L1 workflow-facade cohesion. No finding was silently dropped or severity-downgraded.

Platform Root is now the sole authority for Owner account creation and Brand assignment. Existing
Owners do not vote on, approve, consent to, or veto admission. Multiple equal Owners remain supported;
there is no Primary Owner, and Root is not an Owner. Departure, suspension, emergency review,
restoration, removal, final-Owner protection, and historical evidence remain governed separately.

The active deployment authority now requires same-internal-LAN-only Root access and prohibits public,
VPN, Tailscale, remote-network, and fallback routes. Repository, request-boundary, proxy, container,
and topology controls pass. The actual Windows 11 firewall, router, certificate, source CIDR, same-LAN
success, and off-LAN denial were not available to test and remain **NOT VERIFIED**.

## Major remediation

- Root admission uses an explicit `platform-root-owner-admission-v1` Domain policy, Root-attributed
  invitation/assignment provenance, revocation, expiry, atomic audit, replay protection, and
  concurrent acceptance tests. New Owner governance proposals reject `add`; historical `add` evidence
  remains readable and immutable.
- The populated pre-contraction governance migration fixture exposed and corrected two real defects:
  immutable-trigger interference and a threshold constraint incompatible with filtered current
  electorate IDs. Success and failure/rollback/repair/retry paths now pass.
- Platform Application runtime settings now cross an Application-owned port; Identity reaches Brand
  state through an Identity-owned port and a composition adapter backed by Brand Management
  Application contracts. No touched Application code reads Rails/ENV/composition, and Identity no
  longer reads Brand Management Infrastructure.
- The real Chromium journey now covers two equal Owners admitted without a vote, Owner/workforce Root
  denial, TOTP recovery separation, session revocation, confirmation replay rejection, reusable
  recovery material, old-authenticator rejection, unchanged PIN, and recovery audit evidence.
- Canonical architecture, API, data, deployment, notification, and status documents now point to
  accepted ADR-0027 and preserve superseded records as historical evidence.

## Verification headline

- Rails: 1,237 examples, 0 failures; 83.50% line and 53.40% branch coverage.
- Playwright: 75/75 real-Rails tests passed on a fresh disposable database; 7/7 focused mocked tests
  passed; the expanded Root-only run also passed independently.
- Migration: populated governance and Permission Profile upgrade specs passed together, 3/3; full
  clean replay and checked-in structure load passed inside the full Rails suite.
- Frontend: typecheck, oxlint, and production build passed; npm audit found 0 vulnerabilities.
- Mobile: typecheck, lint, 22/22 suites and 87/87 tests passed; Android production export succeeded.
- Architecture/security: RuboCop 1,509 files/0 offenses; Packwerk 1,493 files/0 offenses or stale
  violations; validation and Zeitwerk passed; Brakeman 0 warnings; Ruby audit 0 vulnerabilities.
- Deployment proof: public Root denial, split process/database identities, secret isolation, private
  networks, shared security counter, and frontend plane separation passed; all disposable Docker
  resources were removed.
- Documentation: 389 Markdown documents and 52 canonical declarations passed; `git diff --check`
  result is recorded in the final verification report.

## Residual risk and recommendation

PM-M3 remains a Medium maintenance risk: the complete mobile graph reports 22 moderate advisories and
the production-installed graph reports 20. npm offers only incompatible forced Expo/Jest changes.
However, an Android Metro export of 1,439 source-map entries contains none of `glob`, `minimatch`, Jest,
coverage tooling, or `@expo/fingerprint`; no application runtime bundle reachability was found.

PM-L1 remains a Low design risk: the stable Owner administration facade still dispatches several
cohesive workflow modules. Admission is no longer coupled to that facade, and no behavior defect or
dependency-direction violation remains. A wholesale facade replacement would expand unrelated
business workflow scope and is deferred to a separately authorized architecture change.

Accept this branch for independent code, security, migration, and architecture review. Do not activate
Production until an authorized operator captures the physical Windows/LAN evidence. No commit, push,
merge, production mutation, or original-worktree modification was performed.
