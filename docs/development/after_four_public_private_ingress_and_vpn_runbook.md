# AFTER FOUR Public/Private Ingress and VPN Runbook

**Document status:** ACTIVE
**Operational state:** Repository configuration implemented; real domain/accounts/devices not configured
**Last verified:** 2026-12-14 (Asia/Tokyo)

## 1. Access map

| Surface | Reachability | Application control |
|---|---|---|
| POS, business API, Owner and workforce administration | Public Cloudflare Tunnel → `public_edge` | Existing authentication, Branch/Organization scope, CSRF, step-up and authorization |
| Platform Root UI/API/bootstrap/recovery | Tailscale private HTTPS → loopback `private_root_edge` | Private network first; Root WebAuthn/session/step-up second |
| PostgreSQL, Redis, Rails origins | Docker internal networks only | Process-specific credentials and unpublished ports |
| Docker, RDP, metrics, host administration | On-site Windows console only for the initial release | Named operator, least privilege, audited change; no remote listener |

There is no public Root hostname mapping. The public tunnel must contain exactly the approved public application hostname and a final `http_status:404` rule. Cloudflare Access alone is not the Root boundary.

The first release does not enable RDP, SSH, Docker remote API or a remote metrics console. If remote server administration is later authorized, create a separate Tailscale administrator group and policy grant from the Root-operator group, restrict it to named managed devices and the exact required port, retain host firewall denial for every other source, and audit the change. Root application access never implies host-administration authority.

The current architecture intentionally uses one public origin for POS, API and business administration. The suggested `api.<domain>` and `admin.<domain>` names are not additional mappings in this release; adding them would require explicit cross-origin cookie, CSRF, CORS and WebAuthn analysis.

## 2. Placeholder inventory

Before activation, replace placeholders with Owner-approved values and record them in the change record, not Git:

- `<PUBLIC_HOST>` and public HTTPS origin;
- `<PRIVATE_TAILSCALE_HOST>` from the tailnet HTTPS/MagicDNS name;
- immutable backend/frontend/PostgreSQL/Redis/cloudflared image digests;
- Cloudflare tunnel UUID and credential file;
- named Tailscale groups, tagged server, recovery administrators and device owners.

The public edge and authentication process share only `public_application`. The
private edge uses a dedicated `private_ingress` network solely to make its
loopback host binding functional, and shares only `private_root` with the runtime
backend. No other service joins `private_ingress`; authentication has no route to
the private edge. The backend is the sole HTTP process attached to both upstream
networks and applies the Production ingress-plane/raw-peer guard before serving
Root controllers. Do not collapse these networks during customization.

The recommended Root values are `AF_PRIVATE_ROOT_HOST=<PRIVATE_TAILSCALE_HOST>`, `AF_PRIVATE_ROOT_ORIGIN=https://<PRIVATE_TAILSCALE_HOST>` and `AF_PLATFORM_ROOT_WEBAUTHN_RP_ID=<PRIVATE_TAILSCALE_HOST>`. Business WebAuthn uses its public hostname/RP independently.

## 3. Public Cloudflare Tunnel

These are activation instructions, not commands executed by this initiative.

1. Add the Owner-supplied domain to the approved Cloudflare account; confirm account MFA, recovery owners and billing before changing nameservers.
2. On the installed café host, create a named tunnel dedicated to AFTER FOUR public ingress. Download its credential JSON once into `C:\AfterFour\secrets\cloudflared_tunnel_credentials.json` with operator-only permissions. Never place the live credential in the source worktree or release-transfer tree.
3. Copy `C:\AfterFour\config\cloudflared.example.yml` to `C:\AfterFour\state\cloudflared\config.yml`; replace the UUID and public hostname. Do not add Root, database, RDP, SSH, Docker or metrics routes.
4. Create only the approved public CNAME to `<TUNNEL_UUID>.cfargotunnel.com`. Do not create a Root DNS record pointing at that tunnel.
5. Validate the rendered base configuration, then start only the `public-ingress` profile. `public_edge` has no host port: only the connector on the dedicated `public_ingress` network can reach it.

   ```powershell
   docker compose --env-file .env -f compose.yml config --quiet
   docker compose --env-file .env -f compose.yml --profile public-ingress up -d public_edge cloudflared
   docker compose --env-file .env -f compose.yml --profile public-ingress ps
   ```
6. Verify HTTPS, HSTS, exact Host behavior, the public sign-in/POS surfaces, and authenticated/unauthorized outcomes.
7. Probe `/platform`, `/api/v1/platform`, bootstrap/recovery paths, encoded separators, dot segments, doubled slashes and the private Host header. They must remain `404` or connection-closed.
8. Verify the final catch-all returns `404`, tunnel credentials are not in logs, and no router port-forward exists.

The checked example follows Cloudflare's outbound tunnel and final catch-all guidance. Tunnel deletion is not recoverable; retain the configuration and credential recovery procedure under separate custody. Official references: [routing](https://developers.cloudflare.com/tunnel/concepts/routing/) and [configuration](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/configure-tunnels/local-management/configuration-file/).

## 4. Private Root through Tailscale

Tailscale is preferred over self-managed WireGuard for the first site because it supplies device identity, MagicDNS, HTTPS Serve, centralized revocation and avoids inbound router rules. Self-managed WireGuard has fewer provider dependencies but shifts key rotation, DNS, ACL, NAT traversal and recovery to the Owner.

1. Create the tailnet with two named recovery administrators and enforced MFA.
2. Enroll the Windows host and Owner MacBook. Disable reusable/pre-authorized keys after enrollment; tag the server and approve only intended devices.
3. Define a group for Root operators. Grant that group TCP 443 to the server tag; deny other sources by default. Validate policy tests in the Tailscale admin console before saving.
4. Enable tailnet HTTPS and MagicDNS. Record the exact server DNS name; this becomes the Root origin and RP ID.
5. Start `private_root_edge` on Windows loopback. It requires HAProxy PROXY protocol v2 so the application receives a server-derived client address instead of trusting a browser-supplied forwarding header. With a currently supported Tailscale CLI, run from an elevated, named operator session:

   ```powershell
   docker compose --env-file .env -f compose.yml up -d private_root_edge
   tailscale serve --bg --proxy-protocol=2 --tls-terminated-tcp=443 tcp://127.0.0.1:8443
   tailscale serve status
   ```

   Do not substitute the ordinary HTTP proxy form: it does not send the PROXY preamble required by this private Nginx listener. Verify the installed CLI exposes both `--proxy-protocol` and `--tls-terminated-tcp` before activation. The official command reference is [Tailscale Serve CLI](https://tailscale.com/docs/reference/tailscale-cli/serve).

6. From an authorized VPN device, open `https://<PRIVATE_TAILSCALE_HOST>/platform/sign-in`. From a signed-out/non-tailnet device, DNS/routing must fail; no public hostname may serve the page.
7. Verify the private edge returns `404` for `/sign-in`, `/owner/sign-in`, POS, business API and unknown hosts.

If private VPN/Serve is unavailable, stop. Never map Root into Cloudflare public ingress as a workaround. Tailscale Serve requires tailnet HTTPS and uses the tailnet DNS name; see the [Serve documentation](https://tailscale.com/docs/features/tailscale-serve).

## 5. Revocation and recovery

- Lost client: remove the device from the tailnet, revoke its keys/sessions, review access logs and Root sessions, then enroll a replacement through another named administrator.
- Lost sole administrator: use the separately protected tailnet recovery administrator; do not create a public Root route.
- Compromised server: disable Cloudflare connectors and Tailscale device, isolate the PC, preserve logs/storage, revoke credentials, then follow incident/restore procedures.
- Tunnel outage: public application is unavailable; private Root remains private. Do not open router ports.
- VPN outage: Root is unavailable by design; public business surfaces continue without a Root fallback.

Quarterly, review devices, groups, server tag ownership, tunnel routes, public DNS, certificate expiry, failed authentication, and the negative Root exposure probes. Device removal and key revocation are distinct controls; perform both where applicable. Public client addresses are accepted only from `CF-Connecting-IP` when the immediate source is the dedicated cloudflared subnet; private addresses come only from the PROXY v2 preamble. Both edges replace incoming `X-Forwarded-For`; Rails trusts only the exact public/private upstream CIDRs and additionally binds every Root request to a raw TCP peer in the private CIDR. The edge access format omits query strings and Referer values.

## 6. Activation gate

Activation remains blocked until a domain, Cloudflare/Tailscale accounts, exact image digests, actual Windows host facts, firewall policy and Owner acceptance exist. Capture safe HTTP status/headers and provider event IDs; never capture cookies, tokens, WebAuthn payloads, recovery material or tunnel credentials.
