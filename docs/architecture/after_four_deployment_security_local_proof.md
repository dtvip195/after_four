# AFTER FOUR — Deployment Security Local Proof Architecture

**Document status:** ACTIVE

**Date:** 2026-12-01; public/LAN-only edge reconciliation 2026-12-16

**Authority:** Delegated Security Program implementation; no Production deployment or Production Authorization

## 1. Result and evidence boundary

The repository now contains a hardened, vendor-neutral container reference and an executable local topology proof. It establishes reviewable packaging, secret-injection, process-identity, filesystem, capability, network, health, and one-shot migration contracts without selecting a provider or provisioning real credentials.

This is local engineering evidence. It is not a deployed staging or Production environment, provider attestation, TLS/edge proof, database-role provisioning result, restore drill, availability result, security certification, or Production-readiness claim. [ADR-0008](adr/0008-deployment-environments.md) remains Proposed.

## 2. Implemented topology

```text
public loopback ingress                 private Root loopback ingress
          |                                          |
     public edge                              private Root edge
          | public upstream                         | private upstream
 authentication + runtime                         runtime
          +------------------+-----------------------+
                             | data
                  worker + PostgreSQL + Redis
```

The proof topology is [`backend/compose.production-proof.yml`](../../backend/compose.production-proof.yml). It has separate ingress, public-upstream, private-upstream and data networks plus two loopback edges:

- `edge` serves the public business SPA/API and denies every Platform Root path; `private_root_edge` serves only the Root SPA/API. Each edge has its own non-internal ingress network so its explicitly bound host socket is reachable, and each uses a different internal upstream network. The edges share no ingress or upstream network;
- the internal public upstream connects only public edge, runtime and authentication; the internal private upstream connects only private edge and runtime. Authentication cannot resolve or route to private edge;
- the internal `data` network connects runtime web, authentication, worker, migration, provisioning, PostgreSQL and Redis and has no external routing.

PostgreSQL, Redis, runtime web, and authentication have no published host port. Both proof edges bind distinct `127.0.0.1` ports. The private proof edge terminates TLS with a disposable certificate and the proof client verifies its hostname/chain. The public Cloudflare account and real same-LAN boundary remain external. A real deployment must supply separately verified trusted Root TLS, internal DNS, static LAN binding, Windows Firewall source policy, router/WLAN isolation, monitoring and availability evidence. Production LAN enforcement remains **NOT VERIFIED**.

## 3. Container controls

[`backend/Dockerfile.production`](../../backend/Dockerfile.production) uses separate build and runtime stages. The runtime contains the production bundle and selected Rails source only; repository specs, research documents, and Gate tooling are not copied. The application runs as numeric UID/GID `10001:10001` and includes a database-backed readiness healthcheck.

[`frontend/Dockerfile.production`](../../frontend/Dockerfile.production) separately compiles the locked frontend with Node 24 and copies only `dist/` plus the reviewed edge configuration into unprivileged Nginx. Node, npm, source files, test artifacts, and package caches are absent from the runtime stage. The edge runs as UID/GID `101:101`, uses a read-only root and exposes a process-only health endpoint; Rails readiness remains a distinct proxied probe.

Backend, authentication, worker, and migration containers use:

- a read-only root filesystem;
- `cap_drop: ALL`;
- `no-new-privileges`;
- bounded writable `tmpfs` mounts for `/tmp`, `/app/tmp`, and `/app/log`; and
- Docker `init` for signal/child reaping.

The PostgreSQL proof container also uses a read-only root, drops all capabilities, adds back only the five capabilities needed by the official entrypoint to initialize and drop privileges, and writes only to its data volume and bounded temporary filesystems. These controls are verified against actual container inspection by the executable proof; they do not establish equivalent behavior on a future managed database.

## 4. Secrets and database identities

[`backend/bin/container-entrypoint`](../../backend/bin/container-entrypoint) accepts `DATABASE_URL_FILE` and `SECRET_KEY_BASE_FILE`, rejects ambiguous direct-plus-file configuration, rejects missing/empty/multiline secret files, and exports values only inside the process before `exec`. Secret values are never committed by this workstream.

Provisioning, migration, runtime, and authentication services mount different Compose secret
objects and expose only the URL for their process class. Runtime web and workers receive only
the runtime URL; only the authentication web process receives the Identity executor URL. The entrypoint rejects the
generic `DATABASE_URL`, cross-class credentials, caller-controlled `PGOPTIONS`, and
ambiguous direct/file inputs. The provisioning process receives no Rails secret key.

The executable proof now composes Workstream B rather than substituting one shared
login. It bootstraps the exact role graph through the short-lived provisioning login,
uses an external local-proof step to assign disposable LOGIN passwords, runs Rails
schema loading as `after_four_migration` with libpq and Rails both fixed to
`after_four_object_owner`, installs Restore Control as `after_four_restore_owner`,
applies and verifies the final privilege manifest, then starts runtime web/worker as
`after_four_runtime` and authentication as `after_four_identity_authentication_executor`.
Full privilege cutover removes the temporary database `CREATE`
grant used by the non-login owners during bootstrap.

The proof demonstrates distinct PostgreSQL provisioning, migration, owner, runtime, and
authentication identities, exact secret-mount isolation, and post-migration drift verification. It does not establish
Production credential custody, IAM, TLS, rotation, revocation, or pool-reconnection
behavior.

The runtime and authentication route sets are also separated. Authentication exposes only credential submission; current-session reads, logout, Catalog, POS, and all other application routes remain on runtime web. This limits executor-compromise impact without granting the authentication process Catalog or Audit authority.

The PostgreSQL bootstrap password is a separately mounted proof secret. It is not passed to backend, authentication, worker, or migration containers.

## 5. Development Compose

The repository-root [`compose.yml`](../../compose.yml) is the primary local website topology. It binds frontend, backend, and PostgreSQL only to loopback, runs the worker from the same backend image, waits on database/backend health, persists PostgreSQL in a project-scoped volume, and keeps frontend dependencies in a lockfile-fingerprinted named volume. Backend gems remain image-owned so installing into an ephemeral `docker compose run --rm` container is never the dependency workflow.

[`backend/compose.yml`](../../backend/compose.yml) remains a focused backend compatibility topology. Both Development definitions mount Gate tooling read-only; deployment contract tests receive a read-only repository mount instead of copying frontend or root configuration into the Rails image.

Development still uses local `postgres/postgres` credentials and a privileged PostgreSQL role. Those values are development-only and provide no Production privilege evidence.

## 6. Verification

Static contract tests:

```bash
cd backend
bundle exec rspec spec/deployment
```

Executable Docker proof, using the task-scoped project and port:

```bash
cd backend
COMPOSE_PROJECT_NAME=after_four_security_f \
AF_PROOF_PORT=55443 AF_PROOF_PRIVATE_ROOT_PORT=55444 \
script/verify_deployment_topology
```

The executable proof creates only disposable local secret files, a task-scoped image,
networks, containers, roles, and volume. It validates the rendered Compose model,
builds the production backend and frontend images, validates the Nginx route/static configuration, bootstraps roles, proves the migration-login/owner-role
handoff, loads the schema, installs Restore Control under its owner, applies the final
ACLs, verifies drift, starts runtime web/worker and isolated authentication processes,
verifies both database identities, Rails readiness, compiled SPA delivery, public denial of Root/encoded/normalized paths, private Root reachability, private denial of business paths, unknown-host closure, and the absence of Node/npm from both edge runtimes through loopback,
inspects controls, networks, unpublished origins, and exact secret mounts,
reports the exact local image ID, and removes its containers, networks, volume, and
temporary secret files on exit.

The post-merge PR #165 validation run on 2026-12-01 passed with local image ID
`sha256:db740104a1051a15683b8c198faf884d6d7a279358ccb5e850f9a945bd24650f`,
`after_four_migration` assuming `after_four_object_owner`, `after_four_runtime` as
the live application identity, loopback-only backend publication, and no database
host port. The image ID is run-local evidence, not an approved registry digest.

The script refuses project names outside the `after_four_security_f` prefix. It does not retain evidence automatically; a future acceptance run must capture command, Docker/Compose versions, output, image/base digests, SBOM, scanner database identity, and host facts under an approved evidence-custody procedure.

## 7. CI hardening

The quality workflow declares read-only repository permissions, disables checkout
credential persistence, applies job timeouts, and runs the focused deployment contract
suite before the complete backend suite. Its external action references are pinned to
reviewed 40-character commit SHAs, with the expected release line retained in comments.
`script/verify_ci_workflow_security.rb` fails closed when a reference is mutable,
unreviewed, missing, or no longer matches the allowlist. This closes the previously
recorded mutable-action-reference gap, but it does not establish dependency-update
automation, recurring upstream review, or an action-custody process; those maintenance
responsibilities remain unassigned.

## 8. Unverified Production conditions

The following remain external or later-workstream prerequisites:

- provider, region, domain/DNS, managed edge, private connectivity, proxy CIDRs, TLS and Host Authorization;
- immutable base-image digest approval, publisher provenance, SBOM, CVE/VEX policy, signing, registry custody, and promotion;
- Production runtime/migration/database-owner credentials and provider-side grants;
- secret manager, access policy, rotation/revocation, break-glass, and operator identity;
- CPU/memory/process/replica/database-pool sizing, OOM/restart/autoscaling/rollout behavior, and load evidence;
- monitoring, alerts, log retention/access, incident ownership and runbooks;
- backups, RPO/RTO, restore/fencing/promotion integration with Workstream C;
- staging/Production topology execution, negative direct-origin tests, disaster recovery, and Operational Acceptance.

None of these conditions may be inferred from a successful local proof.

The maintenance-window and full-checkpoint recovery procedure for these incompatible
authentication and Catalog security migrations is
[POS 2C Security Cutover and Recovery](../development/after_four_pos_2c_security_cutover_and_recovery.md).
