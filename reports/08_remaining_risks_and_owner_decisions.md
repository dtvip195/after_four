# Remaining Risks and Owner Decisions

**Document status:** ACTIVE

## 1. Physical production LAN enforcement

**Status:** NOT VERIFIED

**Affected scope:** Gate B and production activation of Platform Root.

Repository, application, proxy and container controls are implemented and pass. This environment cannot prove the real Windows 11 server's firewall source scope, interface binding, router forwarding state, certificate trust, same-LAN success or off-LAN/VPN denial.

**Required action:** an authorized production operator must execute the Windows deployment checklist on the physical host and retain screenshots/command output for the firewall rule, listener binding, Docker topology, certificate/RP origin, same-LAN request and off-LAN/VPN refusal.

**Safe interim behavior:** do not activate the private Root endpoint in production. Public Root routes remain denied. This is an evidence/execution dependency, not an unresolved software defect and not a request to authorize VPN.

**Owner decision required:** none. If remote/VPN Root access is ever desired, that would require a separate explicit Owner decision; it is not required for this remediation and remains unauthorized.

## 2. Mobile development-tool advisories

**Status:** NON-BLOCKING MAINTENANCE RISK

`npm audit --audit-level=moderate` reports 22 moderate advisories through Expo/Jest development-time `glob` and `minimatch` dependency paths. npm's automated remedies require forced breaking Expo/Jest changes, including incompatible version movement. The mobile suite is green and no vulnerable runtime application path was identified in this review.

**Required action:** monitor compatible Expo/Jest releases and re-run the audit during the next authorized mobile dependency-maintenance workstream. Do not run `npm audit fix --force` on this branch.

**Safe interim behavior:** keep untrusted filesystem patterns out of CI/test tooling inputs and retain locked dependencies.

**Owner decision required:** none unless the Owner wants to authorize a separate breaking mobile upgrade immediately.

## Owner-decision summary

No new Owner business, security, governance or infrastructure-policy decision is required to independently re-review this branch. The only production blocker is collection of real-host evidence for the already approved same-LAN-only policy.
