# ADR-0023: Public/private ingress and café-server runtime

**Document status:** CANONICAL
**Decision status:** Accepted
**Date:** 2026-12-14
**Authority:** Owner authorization in the Post-Merge Operational Readiness initiative

## Context

AFTER FOUR will initially run on a café Windows 10 Education PC through WSL2 and Docker Desktop. Non-Root application surfaces must be Internet reachable without router port forwarding. Platform Root, bootstrap, recovery, infrastructure administration, PostgreSQL, Redis and Docker management must never be public.

The application uses same-origin cookies and WebAuthn. A private Root hostname may not share a WebAuthn RP ID with the public hostname, especially when the private endpoint is a Tailscale HTTPS name. Treating both planes as one reverse proxy would also make route mistakes a direct Root exposure risk.

## Decision

1. A Cloudflare Tunnel is the preferred public ingress. It connects only to `public_edge`; its final ingress rule returns `404`.
2. `public_edge` accepts one explicit public origin, serves the SPA and non-Root API, and returns `404` for normalized `/platform` and `/api/v1/platform` paths. Unknown hosts are closed with Nginx `444`. API and business administration remain paths on that same origin because current cookies and CSRF are same-origin; separate `api.`/`admin.` hosts would require a separately reviewed CORS/cookie change.
3. `private_root_edge` accepts one explicit private host, serves only the Platform Root SPA/API plus a process health endpoint, and returns `404` for business surfaces.
4. The private edge is loopback-bound. A host-managed private network proxy, initially Tailscale Serve, supplies authenticated private reachability and HTTPS. The public edge is not host-published and is reachable only by the isolated Cloudflare connector network. Loss of the private path creates no public fallback.
5. Rails requires a separate `PLATFORM_ROOT_BROWSER_ORIGIN`, rejects unsafe Root requests from other origins, and in Production returns `404` unless Nginx overwrote `X-After-Four-Ingress-Plane` with `private-root`.
6. Business and Platform Root WebAuthn use separate, exact origin/RP configurations. This permits the public application domain and private Tailscale HTTPS name to remain independent without weakening either credential boundary.
7. Backend/authentication containers have no published ports. PostgreSQL and security Redis live only on an internal data network. Docker API, RDP, SSH and metrics are absent from public tunnel mappings.
8. Public and private upstream networks are distinct. The public edge and authentication process share only the public application network. The private edge has a dedicated host-ingress network for its loopback binding and shares only the private Root upstream network with backend runtime; no other service joins its host-ingress network. Authentication cannot route to the private edge. Backend runtime is dual-homed because it owns both business runtime APIs and direct-persistence Root/Owner/Workforce flows, and the Root controller guard additionally requires the private ingress-plane marker plus the raw TCP peer from the exact private upstream CIDR.
9. MacBook builds produce immutable, reviewed images. The Windows host pulls by digest or imports a platform-specific archive and requires no repository, Ruby, Node or compiler toolchain.
10. Database provisioning and migration are explicit one-shot operations. Normal application startup never runs migrations.

## Security invariants

- Platform Root UI, authentication, bootstrap, factor, recovery, session and administration routes are private-only.
- Public authentication and authorization remain mandatory for POS, business administration and every other public application surface.
- Host/path normalization, encoded-path probes and Host-header substitution must not reach Root through the public edge.
- The ingress-plane header is defense in depth, not a credential. Root additionally checks the raw TCP peer against the exact private upstream CIDR; direct Rails ports are unpublished and both edges overwrite forwarding/plane headers.
- Root remains an infrastructure control identity, not a Brand Owner and not default authority over Brand business data.

## Consequences

The repository can prove network shape, routing and application guards locally. It cannot prove the real Windows build, device enrollment, domain, Cloudflare account, Tailscale policy, TLS, firewall, ISP, backup destination or physical recovery until the Owner supplies and accepts those external controls. Windows 10 Education standard support ended on 2025-10-14; actual ESU enrollment and Docker Desktop support must be verified before Production authorization.

## Implementation references

- [`public-edge-nginx.conf.template`](../../../backend/config/public-edge-nginx.conf.template)
- [`private-root-edge-nginx.conf.template`](../../../backend/config/private-root-edge-nginx.conf.template)
- [Windows runtime Compose bundle](../../../deploy/windows/compose.yml)
- [Public/private ingress and VPN runbook](../../development/after_four_public_private_ingress_and_vpn_runbook.md)
- [Windows server runbook](../../development/after_four_windows_10_cafe_server_runbook.md)
