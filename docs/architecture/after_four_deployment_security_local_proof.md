# AFTER FOUR — Deployment Security Local Proof Architecture

**Document status:** ACTIVE

**Date:** 2026-12-01

**Authority:** Delegated Security Program implementation; no Production deployment or Production Authorization

## 1. Result and evidence boundary

The repository now contains a hardened, vendor-neutral container reference and an executable local topology proof. It establishes reviewable packaging, secret-injection, process-identity, filesystem, capability, network, health, and one-shot migration contracts without selecting a provider or provisioning real credentials.

This is local engineering evidence. It is not a deployed staging or Production environment, provider attestation, TLS/edge proof, database-role provisioning result, restore drill, availability result, security certification, or Production-readiness claim. [ADR-0008](adr/0008-deployment-environments.md) remains Proposed.

## 2. Implemented topology

```text
loopback-only managed-edge stand-in
             |
             v
      backend (UID 10001)
         |           |
    internal edge  internal data
                         |
              +----------+----------+
              |          |          |
          migration    worker    PostgreSQL
          one-shot   UID 10001   no host port
```

The proof topology is [`backend/compose.production-proof.yml`](../../backend/compose.production-proof.yml). It has two purpose-specific Docker networks:

- `edge` permits host ingress only through the backend's explicit `127.0.0.1` publication and acts as a local managed-edge handoff stand-in;
- the internal `data` network connects backend, worker, migration, and PostgreSQL and has no external routing.

PostgreSQL has no published host port. The backend host port is explicitly bound to `127.0.0.1`; it is not a public-origin design. A real managed edge must keep the Rails origin private and supply separately verified TLS, Host, trusted-proxy, direct-origin-denial, monitoring, and availability evidence.

## 3. Container controls

[`backend/Dockerfile.production`](../../backend/Dockerfile.production) uses separate build and runtime stages. The runtime contains the production bundle and selected Rails source only; repository specs, research documents, and Gate tooling are not copied. The application runs as numeric UID/GID `10001:10001` and includes a database-backed readiness healthcheck.

Backend, worker, and migration containers use:

- a read-only root filesystem;
- `cap_drop: ALL`;
- `no-new-privileges`;
- bounded writable `tmpfs` mounts for `/tmp`, `/app/tmp`, and `/app/log`; and
- Docker `init` for signal/child reaping.

The PostgreSQL proof container also uses a read-only root, drops all capabilities, adds back only the five capabilities needed by the official entrypoint to initialize and drop privileges, and writes only to its data volume and bounded temporary filesystems. These controls are verified against actual container inspection by the executable proof; they do not establish equivalent behavior on a future managed database.

## 4. Secrets and database identities

[`backend/bin/container-entrypoint`](../../backend/bin/container-entrypoint) accepts `DATABASE_URL_FILE` and `SECRET_KEY_BASE_FILE`, rejects ambiguous direct-plus-file configuration, rejects missing/empty/multiline secret files, and exports values only inside the process before `exec`. Secret values are never committed by this workstream.

Migration and runtime services mount different Compose secret objects and use different `DATABASE_URL_FILE` paths. The local proof intentionally uses one disposable PostgreSQL login with different `application_name` values so it can test topology without duplicating Workstream B's role-provisioning design. Therefore:

- separate credential inputs and process paths are proven;
- distinct PostgreSQL migration/runtime privileges are **not** proven by this topology;
- Production must consume the Workstream B provisioning output and demonstrate distinct LOGIN identities, ownership/default privileges, runtime denial of migration/ownership operations, credential rotation, and pool reconnection behavior.

The PostgreSQL bootstrap password is a fourth, separately mounted proof secret. It is not passed to backend, worker, or migration containers.

## 5. Development Compose correction

[`backend/compose.yml`](../../backend/compose.yml) now binds backend and database ports to loopback. It also mounts repository [`tools/`](../../tools/) at `/tools` read-only, matching Rails specs that load `Rails.root.join("../tools/gate_c2/...")`. This corrects the prior container path defect without granting application write access to Gate tooling.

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
AF_PROOF_PORT=55443 \
script/verify_deployment_topology
```

The executable proof creates only disposable local secret files, a task-scoped image, networks, containers, and volume. It validates the rendered Compose model, builds the production image, initializes PostgreSQL, runs the one-shot migration, starts web and worker processes, verifies readiness through `127.0.0.1:55443`, inspects runtime container controls and networks, reports the exact local image ID, and removes its containers, networks, volume, and temporary secret files on exit.

The script refuses project names outside the `after_four_security_f` prefix. It does not retain evidence automatically; a future acceptance run must capture command, Docker/Compose versions, output, image/base digests, SBOM, scanner database identity, and host facts under an approved evidence-custody procedure.

## 7. CI hardening

The quality workflow now declares read-only repository permissions, disables checkout credential persistence, applies job timeouts, and runs the focused deployment contract suite before the complete backend suite. Action references remain version tags rather than immutable commit SHAs because this repository has no dependency-update automation or accepted action-custody process; that supply-chain limitation is explicit rather than represented as solved.

## 8. Unverified Production conditions

The following remain external or later-workstream prerequisites:

- provider, region, domain/DNS, managed edge, private connectivity, proxy CIDRs, TLS and Host Authorization;
- immutable base-image digest approval, publisher provenance, SBOM, CVE/VEX policy, signing, registry custody, and promotion;
- actual runtime/migration/database-owner roles and grants from Workstream B;
- secret manager, access policy, rotation/revocation, break-glass, and operator identity;
- CPU/memory/process/replica/database-pool sizing, OOM/restart/autoscaling/rollout behavior, and load evidence;
- monitoring, alerts, log retention/access, incident ownership and runbooks;
- backups, RPO/RTO, restore/fencing/promotion integration with Workstream C;
- staging/Production topology execution, negative direct-origin tests, disaster recovery, and Operational Acceptance.

None of these conditions may be inferred from a successful local proof.
