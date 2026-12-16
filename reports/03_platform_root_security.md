# Platform Root Security Remediation

**Document status:** ACTIVE

**Repository status:** IMPLEMENTED AND VERIFIED

**Physical production LAN status:** NOT VERIFIED

## LAN-only topology

The unauthorized Tailscale/VPN path was removed from active configuration and canonical guidance. The public Cloudflare-facing edge has no Root routes and shares neither the private ingress network nor the private Root backend network. The private HTTPS edge is the only process attached to both:

- non-internal `private_ingress`, used solely to publish the LAN-bound host port; and
- internal `private_root`, used to reach the Root-capable authentication/backend upstream.

PostgreSQL, security Redis and Rails origins publish no host ports. Host/origin validation, trusted-proxy handling and the Rails Root ingress guard supplement the network boundary. The Windows runbook requires an exact source-CIDR firewall allow rule, no VPN adapter/routing exception, no router forwarding, a trusted LAN certificate and off-LAN denial evidence.

The container production proof passed with public Root routes denied, separate public/private networks, private TLS reachability, process route ownership, no published data-store ports and isolated credential mounts. Its negative DNS probes intentionally returned `bad address`, proving public/private service discovery isolation.

## Authentication and recovery

Root remains a singleton identity and is the only identity subject to mandatory PIN plus TOTP MFA. Root WebAuthn requirements, user verification, RP/origin ceremony checks, challenge consumption and session protections remain intact.

The persistent TOTP Recovery Key remains reusable and stable after successful TOTP recovery. Only a digest is persisted; recovery is rate-limited and audited, consumed TOTP steps cannot replay, existing Root sessions are revoked and TOTP is re-enrolled without changing the Recovery Key. It cannot reset or bypass the Root PIN.

PIN Reset remains a distinct offline/physical Windows-server ceremony with separate purpose, state and authorization. Neither UI nor server endpoint merges it with TOTP recovery.

## Verification evidence

- Focused Root authentication/recovery/security run: 56 examples, 0 failures.
- Full Rails run: 1,226 examples, 0 failures.
- Real Playwright suite: 75 passed, including bootstrap, PIN/TOTP sign-in, Root-only denial, ordinary-account denial, session revocation, TOTP recovery, stable Recovery Key, replay prevention and PIN/TOTP-recovery separation.
- Deployment topology specs: 28 examples, 0 failures.
- `backend/script/verify_deployment_topology`: passed against the production proof Compose topology.
- Brakeman: 0 warnings; Ruby advisory audit: 0 vulnerabilities.

## Required production evidence

Repository and container proofs cannot establish the actual café network. Before production activation, an operator must capture the Windows Firewall rule, bound interface/address, Docker-published address, certificate/RP configuration, router state, same-LAN success and off-LAN/VPN failure from the real Windows 11 host. Until then, physical production enforcement remains **NOT VERIFIED** and Gate B is not a production PASS.

**Finding closure:** REV-C2 is CLOSED as a repository policy/design violation. The external production-enforcement gate remains open and is not represented as verified.
