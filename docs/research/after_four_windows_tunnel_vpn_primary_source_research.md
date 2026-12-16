# AFTER FOUR Windows, Tunnel, VPN, and Image Distribution Research

**Document status:** SUPERSEDED
**Research status:** Retained primary-source evidence; not current implementation authority
**Reviewed:** 2026-12-14 (Asia/Tokyo)
**Purpose:** Evidence for the post-merge operational-readiness architecture. This note is not proof that the café PC, a domain, Cloudflare, Tailscale, or GHCR has been configured.

> The Tailscale/VPN recommendation below was research for an earlier architecture. The Owner's 2026-12-16 decision prohibits VPN/Tailscale as an assumed Root exception and requires access only from the same internal LAN as the Windows 11 server. Use [ADR-0023](../architecture/adr/0023-public-private-ingress-and-cafe-server-runtime.md) and the [active LAN-only runbook](../development/after_four_public_private_ingress_and_vpn_runbook.md). Historical research is preserved to show what was considered, not to authorize it.

## 1. Windows 10 Education and Docker Desktop

- Microsoft ended standard support for Windows 10 Enterprise and Education, including version 22H2, on 2025-10-14. The planned Windows 10 Education host must not be described as generally supported today. [Microsoft lifecycle](https://learn.microsoft.com/en-us/lifecycle/products/windows-10-enterprise-and-education)
- Commercial and educational Windows 10 editions can qualify for paid Extended Security Updates (ESU) for up to three years after end of support. ESU supplies Critical and Important security updates, not normal product support, feature work, or non-security fixes. Enrollment of the actual café PC must be verified; the operating-system edition alone does not prove enrollment. [Microsoft ESU lifecycle FAQ](https://learn.microsoft.com/en-us/lifecycle/faq/extended-security-updates), [Windows 10 ESU program](https://learn.microsoft.com/en-ca/windows/whats-new/extended-security-updates)
- Docker Desktop currently documents Windows 10 64-bit Enterprise, Pro, or Education 22H2 (build 19045), WSL 2.1.5+, SLAT, at least 8 GB RAM, and BIOS/UEFI virtualization as its WSL2-backend requirements. It also states that Docker Desktop is supported only on Windows versions still within Microsoft's servicing timeline. The documentation does not explicitly resolve whether an ESU-enrolled Windows 10 Education device is within Docker's support policy; vendor support for the intended host is therefore **unconfirmed** until Docker or the installed release's support statement is checked. [Docker Desktop Windows requirements](https://docs.docker.com/desktop/setup/install/windows-install/)
- Windows 10 Education can run the required Linux containers through Docker Desktop's WSL2 backend. Docker's page says Education does not support Windows containers, which is acceptable because AFTER FOUR images are Linux images. [Docker Desktop Windows requirements](https://docs.docker.com/desktop/setup/install/windows-install/)
- `wsl --install` requires Windows 10 version 2004/build 19041 or later; it enables WSL and Virtual Machine Platform, installs the kernel, sets WSL2 as default, and installs a distribution. `wsl --version` and `wsl --update` are the appropriate verification/update commands. [Microsoft WSL install](https://learn.microsoft.com/en-us/windows/wsl/install), [Microsoft WSL environment setup](https://learn.microsoft.com/en-us/windows/wsl/setup/environment)

**Operational conclusion:** keep Windows 10 Education + WSL2 + Docker Desktop as the Owner-selected planning target, but make OS build, WSL version, virtualization, ESU enrollment, Docker Desktop release compatibility, and licensing explicit pre-installation gates. Do not claim vendor-supported Production operation until those gates pass on the real PC.

## 2. Public ingress with Cloudflare Tunnel

- `cloudflared` initiates connections from the private network to Cloudflare; the origin does not need a public IP or inbound router ports. [Cloudflare Tunnel fundamentals](https://developers.cloudflare.com/tunnel/concepts/)
- Cloudflare requires the last ingress rule to be a catch-all. A final `http_status:404` rejects unmatched hostnames instead of forwarding them to an origin. [Cloudflare Tunnel setup](https://developers.cloudflare.com/tunnel/get-started/), [configuration file](https://developers.cloudflare.com/tunnel/features/locally-managed-tunnels/configuration-file/)
- Public ingress should therefore enumerate only approved non-Root hostnames such as `pos.<domain>`, `api.<domain>`, and `admin.<domain>`, point them to the public edge, and end with `http_status:404`. There must be no `root.<domain>`, wildcard-to-origin, SSH, RDP, PostgreSQL, Redis, Docker, or metrics rule.
- Tunnel credentials are privileged connector credentials and must be mounted from the server secret store, not committed, embedded in an image, or copied into operational prose.

This design removes the preferred architecture's need for inbound port forwarding, but it does not itself authorize application requests. AFTER FOUR authentication, authorization, CSRF, MFA/step-up, rate limiting, and audit controls remain authoritative.

## 3. Private Root and administration with Tailscale

- Tailscale access control is default deny unless a tailnet policy explicitly permits communication; Grants are the recommended policy mechanism, while ACLs remain supported. [Tailscale access control](https://tailscale.com/docs/features/access-control)
- MagicDNS assigns names to devices inside the tailnet, allowing a private server name without creating a public Root DNS record. [Tailscale MagicDNS](https://tailscale.com/docs/features/magicdns)
- Server enrollment should use a tagged, pre-approved key when device approval is enabled. Revoking an enrollment/auth key does **not** deauthorize an already-enrolled node; removing the device from the Machines page immediately removes its tailnet connectivity. [Tailscale auth keys](https://tailscale.com/docs/features/access-control/auth-keys), [remove a device](https://tailscale.com/docs/features/access-control/device-management/how-to/remove)
- A minimal tailnet policy should allow only the Owner's explicitly authorized devices/users to the private edge's HTTPS port and separately restrict server administration. Root must not share the Cloudflare/public edge listener.
- Fail-closed behavior follows from two independent controls: no Root route exists in Cloudflare/public ingress, and the private Root edge is reachable only over the tailnet/private listener. If Tailscale/VPN is unavailable, Root is unavailable; no public fallback should exist.

The exact account plan, identity provider, device approval mode, Tailnet Lock, recovery owners, and policy syntax must be validated when the Owner creates or selects the real tailnet. No account or device enrollment was performed by this research.

## 4. Image architecture, registry, and offline transfer

- Multi-platform images use a manifest list so a registry can select the matching platform. Docker Buildx supports `--platform linux/amd64,linux/arm64`; Docker Desktop includes emulation, but Docker warns that QEMU can be substantially slower for compute-heavy builds. [Docker multi-platform builds](https://docs.docker.com/build/building/multi-platform/)
- The Intel Core i5 description strongly suggests, but does not prove, an x86-64 Windows/WSL target. Record `Get-CimInstance Win32_Processor`, `$env:PROCESSOR_ARCHITECTURE`, `wsl --status`, and `uname -m` before choosing the release platform. Build `linux/amd64` for a verified x86-64 host; publish a multi-platform manifest only after both image variants pass their relevant tests.
- GHCR supports private packages, granular or inherited repository access, workflow publication with `GITHUB_TOKEN`, client pulls using a classic PAT with `read:packages`, and pulls by immutable digest. A newly published container package is private by default. [GitHub Container Registry](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry), [package visibility and access](https://docs.github.com/en/packages/learn-github-packages/configuring-a-packages-access-control-and-visibility)
- Prefer release tags plus recorded digests; do not use `latest` as the sole release identity. Registry publication and server credentials require separate authorization.
- If registry credentials are unavailable, `docker image save` exports selected tagged/platform images and `docker image load` restores images and tags. The archive should be checksummed, encrypted during transfer/storage where appropriate, transferred through an approved channel, and verified before import. [Docker image save](https://docs.docker.com/reference/cli/docker/image/save/), [Docker image load](https://docs.docker.com/reference/cli/docker/image/load/)

## 5. Claims that remain unconfirmed

1. The café PC's exact Windows edition/build, CPU model/architecture, SLAT capability, BIOS virtualization state, SSD health/capacity/free space, WSL version, and Docker Desktop compatibility.
2. Whether the Windows 10 Education device is enrolled in a current commercial/education ESU year and whether Docker treats that servicing state as supported.
3. Docker Desktop licensing applicability to the Owner's business circumstances.
4. The real domain, Cloudflare zone/account, tunnel credentials, public hostname records, and origin certificate design.
5. The real Tailscale plan, identity provider, authorized devices, policy, private DNS name, device-approval/recovery process, and Tailnet Lock choice.
6. Registry ownership, GHCR package policy, release credentials, and successful pull/import on the real Windows/WSL2 host.
7. Any Windows-specific, tunnel, VPN, printer, restart, backup, or physical acceptance result; none was executed on the unavailable café PC.
