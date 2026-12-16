# Platform Root Security and LAN Remediation

**Document status:** ACTIVE

## LAN-only authority

The active policy is exact: Platform Root is available only over trusted HTTPS from an approved
computer on the same internal LAN as the Windows 11 Production server. Public ingress, VPN, Tailscale,
remote networks, routed guest networks, remote administration, and fallback routes are prohibited.
LAN loss is a fail-closed availability event.

`DEPLOY.md`, ADR-0023, Windows first-build guidance, the active ingress runbook, the Production
checklist, reliability/recovery guidance, and repository indexes now agree. Legacy filenames containing
`vpn` remain only for stable links, with explicit supersession notices. Historical Windows 10,
Tailscale, and research records are labeled non-authoritative rather than rewritten as current proof.

## Repository and runtime controls

- Public ingress has no Platform Root routes or private Root frontend assets.
- The private edge terminates its own TLS, binds only the configured Root endpoint, and connects only
  to the private Root/backend plane.
- Database and security Redis publish no host ports; backend, authentication, migration, worker, and
  database identities and secrets remain separated.
- Request guards reject Root access outside the trusted immediate peer/origin contract. A spoofed
  `X-Forwarded-For` internal address does not override a disallowed immediate peer.
- Public liveness remains available while Root routes remain denied.
- Ordinary Owner and workforce cookies cannot authorize Root endpoints.

The disposable production proof passed with project
`after_four_security_f_remediation_final`, public endpoint `127.0.0.1:55445`, and private proof endpoint
`127.0.0.1:55446`. It verified public Root denial, route ownership, public/private network isolation,
plane-specific static assets, credential mount isolation, split database roles, and a shared security
counter. Its cleanup left no project containers, networks, or volumes.

## Root authentication and recovery

The real request/browser evidence covers PIN plus TOTP sign-in, distinct PIN Reset and TOTP Recovery
keys, wrong-key cross-use denial, replacement authenticator confirmation, all-session revocation,
confirmation replay denial, original-authenticator denial, current-PIN preservation, reusable
persistent Recovery Key, ceremony expiry, and attributable `platform.root.totp_recovery.completed`
audit evidence. Exact TOTP-step replay is additionally proven by focused real-database specs because
the E2E helper deliberately requests fresh codes for unrelated step-up actions.

## Physical acceptance limitation

This environment did not access the café Windows 11 host, router, DNS, certificate store, firewall, or
an off-LAN/VPN client. It therefore did not prove the actual bound interface/address, Windows Firewall
source scope, absence of forwarding/bridging, certificate trust, same-LAN success, or off-LAN/VPN
refusal. Those checks remain **NOT VERIFIED** and are a hard Production activation gate. This is not an
authorization to deploy a remote-access workaround.
