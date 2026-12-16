# AFTER FOUR Post-Merge Operational Readiness Completion Report

**Document status:** SUPERSEDED
**Engineering outcome:** Repository preparation complete with external blockers
**Evidence date:** 2026-12-14 (Asia/Tokyo)
**Base:** `development` at `72add9c4cda2fbd20cb457027eacccb4d4efab75`

> This report records the evidence and recommendations as they existed on 2026-12-14. Its Tailscale/VPN and Windows 10 statements are not current authority. The Owner's 2026-12-16 same-internal-LAN-only Root decision is canonical in [ADR-0023](../architecture/adr/0023-public-private-ingress-and-cafe-server-runtime.md) and the [active ingress runbook](after_four_public_private_ingress_and_vpn_runbook.md). Historical text below is preserved rather than rewritten as if it never existed.

## 1. Scope result

PR #208 was verified merged at the base SHA and its GitHub Quality run `49188839385` was successful. This initiative then implemented the repository-controlled portion of the Owner-authorized café deployment foundation without deploying, changing DNS, creating provider accounts, issuing real credentials or touching shared/Production databases.

Implemented results:

- exact-host public Nginx edge for every non-Root SPA/API surface with normalized Platform Root path denial and unknown-host closure;
- independent private Root edge with no business routes, plus a Production Rails private-ingress guard;
- separate public-business and private-Root browser origins and WebAuthn relying parties;
- production-oriented Windows runtime Compose bundle using immutable external images, file-backed secrets, least-privilege containers, internal application/data networks, unpublished Rails/PostgreSQL/Redis, one-shot provisioning/migration profiles and no source mounts;
- MacBook build/image distribution, Windows 10 Education/WSL2/Docker Desktop, Cloudflare Tunnel, Tailscale, release/migration, reliability/monitoring/DR and Owner acceptance runbooks;
- accepted ADR-0023 and bounded native mobile readiness preserving both tablet and mobile as POS-capable devices.

## 2. Workstream disposition

| Phase | Result | Repository evidence |
|---|---|---|
| 0. Baseline and setup | Complete | PR #208 merge ancestry and successful Quality run verified; isolated branch/worktree created from the recorded base. |
| 1. Post-merge integration | Complete | Full backend, frontend, architecture, security, dependency, documentation and disposable database gates passed. |
| 2. Public/private architecture | Complete for repository scope | Separate frontend graphs, exact-host edge configurations, private-ingress application guard and executable hostile-path proof. Real DNS/VPN acceptance remains external. |
| 3. MacBook-to-Windows release | Complete for repository scope | Buildx/digest workflow, controlled registry and encrypted artifact fallback are documented; no image was published. |
| 4. Docker runtime | Complete for repository scope | Production-oriented Windows Compose bundle, isolated networks, file-backed secrets, health checks and deliberate provisioning/migration profiles. |
| 5. Windows installation | Complete for repository scope | Read-only discovery, first install, update, failure and recovery procedures are documented. Execution on the real PC remains external. |
| 6. Domain, tunnel and VPN | Complete for repository scope | Placeholder-only Cloudflare/Tailscale configuration and fail-closed policy prepared. No account, DNS, tunnel or device was activated. |
| 7. Reliability and recovery | Complete for repository scope | Encrypted backup, isolated restore, monitoring and incident procedures prepared. Real offsite storage and restore acceptance remain external. |
| 8. Operational acceptance | Complete as an acceptance package | Automated evidence and Owner/physical/external gates are explicitly separated. |
| 9. Native mobile readiness | Complete | Architecture recommendation, capability matrix, staged plan and prerequisites recorded; no native application was started. |
| 10. Documentation | Complete | Canonical indexes and operator/developer entry points updated; documentation validator passed. |
| 11. Verification | Complete on the MacBook | Disposable database and Docker proofs passed; Windows-only PowerShell and real hardware behavior remain unverified. |
| 12. PR preparation | Complete | Branch `feat/post-merge-operational-readiness` was pushed and [PR #209](https://github.com/dtvip195/after_four/pull/209) was opened against `development`. The PR remains unmerged. |

## 3. Security evidence

The executable Docker proof built the production frontend/backend images and used an invocation-scoped PostgreSQL/Redis topology. It proved:

- public business home/sign-in succeeds while public Root sign-in, bootstrap, recovery, administration, session API, doubled-slash, dot-segment and encoded-path probes are denied;
- the private edge serves Root sign-in and reaches the Root session API (`401` without a session), while normal sign-in is denied;
- the private Host sent to the public port is connection-closed;
- backend/authentication have no host ports, PostgreSQL and Redis have no host ports, the public edge is unpublished, and only the private edge binds loopback;
- runtime, authentication, migration/object-owner and security-rate-limit identities remain separated;
- both Nginx runtimes are non-root/read-only/capability-dropped and contain no Node/npm.

The public cloudflared service is attached only to the public-ingress network. It cannot reach the private Root edge. Tailscale Serve is the prepared host-managed private HTTPS path; it was not activated on a real device.

The public edge exposes only the approved business SPA/API plane. Platform Root sign-in, bootstrap, recovery, session and administration surfaces exist only in the separately built private frontend and private edge. In Production, Rails additionally requires both the private-edge marker and a raw socket peer inside the configured private proxy CIDR. PostgreSQL, Redis, Rails, Docker management and internal monitoring are not host-published. Existing application authentication, authorization, scope, MFA, WebAuthn and action-bound step-up remain server-enforced.

## 4. Verification

| Command/evidence | Result |
|---|---|
| Final focused deployment/email/restore specs | 24 examples, 0 failures; seed `4455` |
| Complete backend suite with PostgreSQL 18 client first in `PATH` | 1,409 examples, 0 failures; seed `13285`; line 88.75%, branch 65.04% |
| Explicit B2 disposable database proofs | 22 examples, 0 failures; seed `57454` |
| Rails/Vite/Chromium real-API E2E | 59 passed, 1 intentionally skipped; disposable database; 3.4 minutes |
| Initial complete suite with host `pg_dump 14.9` | 74 migration/restore failures caused by PostgreSQL 18.7 server/client mismatch; superseded by the authoritative rerun |
| RuboCop | 1,442 files, 0 offenses |
| Packwerk validate/check | successful; no offenses/stale violations |
| Brakeman 8.1.1 | 0 warnings, 0 errors |
| Bundler Audit, advisory DB `d11a2222…` | no vulnerabilities |
| Frontend typecheck/lint/build | passed; 0 lint warnings/errors; 2,414 production modules transformed |
| Public/private frontend plane tests | 3 passed, 1 intentionally skipped |
| npm audit at `high` | 0 vulnerabilities |
| Documentation validator | 343 Markdown documents, 45 canonical declarations |
| Windows Compose render and YAML/script syntax | passed |
| Disposable production-topology proof | passed; public/private route boundary and database/security isolation verified |

The final topology proof's local backend image ID was `sha256:668ab6d45a4454407c8eff7960cb2f29d5207f13e1215509f20f6ce5b1636824`. It is local evidence, not an approved registry digest. The final Windows Compose all-profile render separately proved bounded `json-file` logging for long-running services, `logging.driver=none` for the plaintext backup stream, the exact isolated restore URL guard, and worker-only provider egress.

The intentionally skipped real-API case is the Platform Root lifecycle that requires a real WebAuthn ceremony; focused request/application tests cover the changed contracts. PowerShell was not available on this MacBook, so PowerShell procedures received syntax/static review only and remain a Windows acceptance gate.

## 5. Migration readiness

Migration `20261214001000` is represented in the successful full migration/test suite and topology proof. It adds five supporting unique indexes and 33 composite foreign keys inside one transaction with bounded lock/statement timeouts. It is irreversible. A real release requires a populated isolated restore rehearsal, dirty-data preflight, maintenance window, current recovery point and explicit shared/Production migration authority. No Development, shared or Production database was mutated here.

## 6. Operational acceptance and external blockers

- Real Windows edition/build, CPU architecture/model, virtualization/SLAT, WSL version, SSD health/free space, ESU enrollment and current Docker Desktop vendor support are unknown.
- Windows 10 standard support ended 2025-10-14; ESU and Docker support must be proven on the actual host.
- Domain, Cloudflare zone/tunnel, Tailscale tailnet/devices/policy, registry, secret manager, monitoring/paging, backup destination, UPS and firewall are not configured.
- Real tablet, mobile, printer, router/Wi-Fi and sustained cashier/kitchen acceptance have not occurred.
- Legal/privacy/tax, real payment/refund, RPO/RTO, retention and incident ownership still require Owner/expert acceptance.
- No Production deployment, provider activation, public DNS change or real credential operation occurred.

The Owner can immediately review the PR, run the local release/topology proof, and execute the documented read-only Windows hardware inventory. Real cashier, kitchen, payment/refund, printing, tablet/mobile, reboot/outage and sustained-operation acceptance requires the café hardware and controlled business test data. Domain/tunnel/VPN, registry, monitoring, backup destination and paging acceptance require separately supplied provider accounts and credentials.

The native recommendation is a shared TypeScript contract/design foundation with a staged Expo/React Native client where compatible, while retaining native modules for platform-specific passkey, secure storage, camera/barcode and printer capabilities. Both tablet and mobile remain POS-capable; neither form factor grants authority. Native implementation starts only after core Owner workflow and physical-device acceptance.

## 7. Next gate

The most useful next step after PR review/merge authorization is an Owner-led read-only hardware inventory on the café PC. That evidence determines whether the selected Windows 10/WSL2/Docker target is supportable and which Linux image architecture must be built before any provider or Production activation.
