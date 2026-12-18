# AFTER FOUR Public and LAN-Only Root Ingress Runbook

**Document status:** ACTIVE

**Operational state:** Repository controls implemented; physical Windows/LAN enforcement **NOT VERIFIED**

**Last updated:** 2026-12-18 (Asia/Tokyo)

> The filename is retained for stable links. VPN/Tailscale access is not authorized. An earlier version of this runbook described a Tailscale path; [ADR-0023](../architecture/adr/0023-public-private-ingress-and-cafe-server-runtime.md) supersedes it with same-internal-LAN-only Root access.

## 1. Access map

| Surface | Reachability | Required controls |
|---|---|---|
| POS, business API, Owner and workforce administration | Public Cloudflare Tunnel → `public_edge` | Existing authentication, Brand/Branch scope, CSRF, step-up and authorization |
| Platform Root UI/API/bootstrap/recovery | Trusted HTTPS → static Windows server LAN address → mTLS `private_root_edge` | Exact firewall source rule, verified approved-device certificate, signed one-time edge proof, exact Host/origin/RP ID, Root authentication and step-up |
| PostgreSQL, Redis, Rails origins | Docker internal networks only | Process-specific credentials and unpublished ports |
| Docker, RDP, SSH, metrics, host administration | On-site Windows console only | No remote listener |

There is no public Root mapping and no remote-access exception. Do not add Root to Cloudflare, create router forwarding, enable Tailscale/VPN, bridge another network into the LAN, or expose RDP/SSH/Docker/metrics. Any future remote access requires a separate explicit Owner decision and a new threat review.

LAN membership is not device approval. Certificate enrollment, trusted-header stripping, proof signing, Rails registration/approval and revocation are mandatory and are defined in the [Platform Root managed-device runbook](after_four_platform_root_managed_device_runbook.md).

`private_root_edge` is the only service attached to the non-internal `private_ingress` Docker network used by its explicitly bound host TLS socket. It also joins the separate internal `private_root` upstream network shared only with runtime. No public edge, tunnel, authentication service or data service joins `private_ingress`.

The checked-in Nginx baseline strips device-proof headers and intentionally leaves Root APIs
unavailable with 404. An approved managed-device mTLS signer must be inserted on the private
upstream path before Root operations are accepted; the static private shell being reachable is
not evidence that device authorization is active.

## 2. Required private-LAN inputs

Record approved values in the deployment change record, never in Git:

- the Windows server's reserved/static LAN address, for example `192.168.10.10`;
- the exact approved client LAN CIDR, for example `192.168.10.0/24`—not `0.0.0.0/0`, a VPN range or a routed guest/remote range;
- an internal-only Root hostname, for example `root.after-four.internal`;
- the Root port (`443` preferred; if `8443` is used it must be included in the browser origin);
- a TLS certificate whose SAN contains that hostname and whose chain is trusted by authorized browsers;
- the corresponding protected private key;
- immutable image references and the public Cloudflare inputs.

Set the host-only environment consistently:

```dotenv
AF_PRIVATE_ROOT_LAN_BIND_ADDRESS=192.168.10.10
AF_PRIVATE_ROOT_LAN_CIDR=192.168.10.0/24
AF_PRIVATE_ROOT_EDGE_PORT=443
AF_PRIVATE_ROOT_HOST=root.after-four.internal
AF_PRIVATE_ROOT_ORIGIN=https://root.after-four.internal
AF_PLATFORM_ROOT_WEBAUTHN_RP_ID=root.after-four.internal
AF_PRIVATE_ROOT_TLS_CERTIFICATE_FILE=./secrets/private_root_tls_certificate.pem
AF_PRIVATE_ROOT_TLS_PRIVATE_KEY_FILE=./secrets/private_root_tls_private_key.pem
```

For port `8443`, use `AF_PRIVATE_ROOT_ORIGIN=https://root.after-four.internal:8443`; the RP ID remains `root.after-four.internal`.

The certificate/key files are Compose secrets for `private_root_edge` only. Protect them with the same operator/SYSTEM-only Windows ACL as other runtime secrets. Never use the self-signed certificate from the local proof in Production.

## 3. Public Cloudflare activation

1. Configure only the approved public application hostname and a final `http_status:404` rule.
2. Do not add the Root hostname, Root paths, database, RDP, SSH, Docker or metrics routes.
3. Start the `public-ingress` profile only after local validation.
4. Verify public business HTTPS/HSTS and authenticated/unauthorized behavior.
5. Probe `/platform`, `/api/v1/platform`, bootstrap/recovery paths, encoded separators, dot segments, doubled slashes and the private Host. They must return `404` or close the connection.
6. Verify no router port-forward exists.

```powershell
docker compose --env-file .env -f compose.yml config --quiet
docker compose --env-file .env -f compose.yml --profile public-ingress up -d public_edge cloudflared
docker compose --env-file .env -f compose.yml --profile public-ingress ps
```

## 4. LAN-only Root activation on Windows 11

Perform this from a named elevated on-site operator session.

1. Reserve the server LAN address in DHCP or configure it according to the approved site network plan. Confirm the Windows adapter uses the **Private** profile and is not connected to a guest, public or VPN network.
2. Configure internal DNS so the exact Root hostname resolves to that address only on the approved LAN. Do not publish a public record.
3. Install the trusted certificate and key as the two protected files named above. Confirm the certificate SAN, issuer, expiry and renewal owner without printing the key.
4. Render Compose and confirm the only published application socket is `${AF_PRIVATE_ROOT_LAN_BIND_ADDRESS}:${AF_PRIVATE_ROOT_EDGE_PORT}` to container port `8080`; public edge, Rails, PostgreSQL and Redis remain unpublished.
5. Create one narrowly scoped Windows Firewall rule (replace all examples with approved values):

```powershell
New-NetFirewallRule `
  -DisplayName 'AFTER FOUR Platform Root - approved LAN only' `
  -Direction Inbound -Action Allow -Protocol TCP `
  -LocalAddress 192.168.10.10 -LocalPort 443 `
  -RemoteAddress 192.168.10.0/24 -Profile Private
```

6. Confirm the effective Private-profile default inbound action is `Block`. Inspect and remove or narrow any broader allow rule that would match the Root port. Do not add a broad block rule that overrides the intended allow rule.
7. Start `private_root_edge` and inspect its health/logs locally. Its browser listener is TLS; port `8081` is an unpublished container health endpoint only.

```powershell
Get-NetConnectionProfile
Get-NetFirewallProfile -Profile Private | Select-Object Name, Enabled, DefaultInboundAction
Get-NetFirewallRule -DisplayName 'AFTER FOUR Platform Root - approved LAN only' |
  Get-NetFirewallPortFilter
Get-NetFirewallRule -DisplayName 'AFTER FOUR Platform Root - approved LAN only' |
  Get-NetFirewallAddressFilter
docker compose --env-file .env -f compose.yml config --quiet
docker compose --env-file .env -f compose.yml up -d private_root_edge
docker compose --env-file .env -f compose.yml ps private_root_edge
```

## 5. Acceptance probes

Capture sanitized command/status evidence, never cookies, recovery material, credentials or WebAuthn payloads.

From an approved client on the same internal LAN:

- internal DNS resolves the Root hostname to the server's static LAN address;
- the TLS chain and hostname validate without a browser exception;
- `/platform/sign-in` loads, while `/sign-in` and unknown paths return `404`;
- Root sign-in, WebAuthn/TOTP and step-up use the exact configured origin;
- the source address seen by Windows Firewall matches the approved CIDR;
- Nginx source enforcement accepts the real client. If Docker Desktop rewrites it unexpectedly, stop and correct the topology without broadening to unrelated networks.

From a device that is not on the approved LAN—for example a cellular hotspot with Wi-Fi disconnected:

- the private hostname does not resolve or route;
- the Root TCP port is unreachable;
- the public hostname still denies every Root path and private Host probe.

Also verify that no Tailscale/VPN interface, Windows port-proxy, reverse tunnel, router forwarding rule or second Compose override exposes the Root port:

```powershell
Get-NetTCPConnection -State Listen
Get-NetFirewallRule -Enabled True | Where-Object Direction -eq Inbound
netsh interface portproxy show all
docker compose --env-file .env -f compose.yml ps
```

## 6. Incident and fail-closed rules

- LAN/DNS/certificate outage: Root is unavailable. Never add a public or remote fallback.
- Suspected certificate-key compromise: stop the private edge, revoke/replace the certificate through the approved PKI process, preserve evidence, and re-run acceptance.
- Suspected host compromise: stop public and private ingress, isolate the server physically, preserve logs/storage, revoke affected credentials, and follow restore/incident procedures.
- Firewall or source-address ambiguity: stop Root exposure until the effective Windows policy and client address are proven.

## 7. Evidence and status

Repository verification proves TLS configuration, secret isolation, exact-host/path behavior, public denial, Docker-network isolation and application ingress guards. It cannot prove the real Windows Firewall policy, router/WLAN topology, internal DNS, CA trust/renewal or hostile off-LAN reachability.

Until all physical-host probes above are witnessed, Production Root LAN isolation remains **NOT VERIFIED** and Production activation remains blocked.
