# ADR-0023: Public/LAN-only ingress and café-server runtime

**Document status:** CANONICAL

**Decision status:** Accepted

**Decision correction:** Owner policy on 2026-12-16 replaced the earlier VPN design with same-LAN-only access

**Original date:** 2026-12-14

**Last updated:** 2026-12-16

**Authority:** Owner-approved same-LAN-only Platform Root policy

## Context

AFTER FOUR initially runs on a Windows 11 café server through WSL2 and Docker Desktop. Non-Root application surfaces may be Internet reachable without router port forwarding. Platform Root, bootstrap, recovery, infrastructure administration, PostgreSQL, Redis and Docker management must never be public.

The earlier revision of this ADR selected Tailscale/VPN as the private Root path. That contradicted the later-confirmed Owner policy: Platform Root is accessible only from computers connected to the same internal LAN as the Windows 11 production server. VPN, Tailscale and other remote-network access are not authorized exceptions.

The application uses secure same-origin cookies and WebAuthn. Root therefore requires a trusted HTTPS LAN hostname with an exact browser origin and RP ID; plaintext LAN HTTP is not acceptable.

## Decision

1. Cloudflare Tunnel is the public ingress. It connects only to `public_edge`; its final ingress rule returns `404`.
2. `public_edge` accepts one exact public host, serves the public SPA and non-Root API, and returns `404` for normalized `/platform` and `/api/v1/platform` paths. Unknown hosts are connection-closed. No public Cloudflare hostname, route or network may reach Root.
3. `private_root_edge` accepts one exact private LAN host and serves only the Platform Root SPA/API. It denies business surfaces and unknown clients/hosts.
4. Compose publishes the private edge only on the Windows server's explicit static LAN address and configured Root port. The private edge terminates TLS itself using file-backed certificate and private-key secrets. Its certificate SAN contains the exact LAN hostname and chains to a CA trusted by every authorized Root browser.
5. Internal DNS resolves the private Root hostname only to the server's static LAN address. No router port-forward, public DNS mapping, Cloudflare route, VPN route, Tailscale Serve endpoint or remote-access proxy is authorized.
6. Windows Defender Firewall provides the authoritative same-LAN source boundary: an inbound allow rule is scoped to the exact local address, TCP port, approved internal LAN CIDR and Private profile, with default inbound denial and no broader competing allow rule. Nginx independently applies the configured LAN source allowlist and exact Host check. Docker Desktop source-address behavior must be verified on the physical Windows 11 host; an address mismatch must fail closed and be corrected without broadening the source range.
7. Rails requires the exact `PLATFORM_ROOT_BROWSER_ORIGIN`, rejects unsafe Root requests from other origins, and in Production returns `404` unless Nginx overwrote `X-After-Four-Ingress-Plane` with `private-root`. The controller guard also verifies that the immediate TCP peer is in the exact private Docker upstream CIDR.
8. Business and Platform Root WebAuthn use separate exact origin/RP configurations. A non-default Root port appears in the origin but never in the RP ID.
9. Backend and authentication containers have no published ports. PostgreSQL and security Redis live only on an internal data network. Docker API, RDP, SSH and metrics are not exposed by the application deployment.
10. Public and private upstream networks remain distinct. `cloudflared` has no route to `private_root_edge`; the authentication process has no private-edge route. Backend runtime is attached to `private_root` only because it owns Root workflows, and the application guard still requires the private edge marker and raw peer.
11. MacBook builds produce immutable reviewed images. The Windows host pulls by digest or imports an approved platform-specific archive and requires no source tree, Ruby, Node or compiler toolchain.
12. Database provisioning and migration are explicit one-shot operations. Normal application startup never runs migrations.

## Security invariants

- Platform Root UI, authentication, bootstrap, factor, recovery, session and administration routes are available only over trusted HTTPS from the approved internal LAN.
- VPN, Tailscale, remote-network bridging, public fallback and remote host administration are outside this decision and require a separate Owner decision.
- Public authentication and authorization remain mandatory for POS, Owner, workforce and every other public application surface.
- Host/path normalization, encoded-path probes and Host-header substitution cannot reach Root through the public edge.
- The ingress-plane header is defense in depth, not a credential. Both edges overwrite forwarding/plane headers and direct Rails ports remain unpublished.
- Root remains an infrastructure control identity, not a Brand Owner and not default authority over Brand business data.

## Consequences and verification boundary

Repository tests prove the intended Compose binding, TLS termination, secret mounts, network separation, public Root denial, exact-host routing and Rails ingress guard. They do not prove the physical Windows 11 address/profile, Windows Firewall effective policy, router/NAT state, switch/WLAN isolation, internal DNS, certificate trust/renewal or Docker Desktop source-address behavior.

Production LAN enforcement is therefore **NOT VERIFIED** until the physical-host acceptance procedure records those controls and hostile probes from both an approved LAN client and a non-LAN network. Loss of the LAN path has no public or remote fallback.

## Implementation references

- [`public-edge-nginx.conf.template`](../../../backend/config/public-edge-nginx.conf.template)
- [`private-root-edge-nginx.conf.template`](../../../backend/config/private-root-edge-nginx.conf.template)
- [Windows runtime Compose bundle](../../../deploy/windows/compose.yml)
- [Public and LAN-only Root ingress runbook](../../development/after_four_public_private_ingress_and_vpn_runbook.md)
- [Windows 11 production first-build runbook](../../deployment/windows/after_four_windows_production_first_build.md)
