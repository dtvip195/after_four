# AFTER FOUR Backup and Disaster Recovery Runbook

**Document status:** ACTIVE  
**Verification state:** Local logical restore verified; Production PITR/custody pending  
**Document ID:** `AF-PLATFORM-BACKUP-DR-001`  
**Date:** 2026-12-06

**Last verified:** 2026-12-13 (Asia/Tokyo)

## 1. Recovery design

Use managed PostgreSQL encrypted storage plus continuous WAL archiving/PITR as the primary recovery path. Add daily provider-native snapshots and a portable `pg_dump --format=custom --no-owner --no-acl` backup before high-risk migrations and at the approved daily interval. Store backups in a different failure domain/account with KMS encryption, object versioning/immutability, checksum inventory and deletion restricted to a separate backup role.

Recommended targets pending Owner/hosting approval are **RPO ≤ 15 minutes** and **RTO ≤ 4 hours** for the control plane. Recommended retention is 35 daily recovery points plus 12 monthly points, subject to privacy, tax, audit, cost and provider constraints. Until approved and configured, these are targets, not commitments.

Backup data includes identity, sessions, audit evidence, Price provenance, notification/outbox state and encryption-key IDs. Encryption keys, Rails secrets and provider secrets are backed up through the secret manager's independent recovery process, never inside the database artifact. Losing a notification encryption key makes retained delivery evidence unreadable even if PostgreSQL restores successfully.

## 2. Responsibilities and access

Name separate release, database, backup, restore-approval and security owners. Backup automation may read/stream database data and write only to the backup destination. Restore credentials are not mounted into runtime. Two-person approval is required for Production restore, point-in-time selection, backup deletion or immutability override. Preserve the original failed environment read-only whenever incident scope allows.

## 3. Automated checks

For every backup:

1. record database identity, server/client versions, start/end timestamps and snapshot/PITR position;
2. stream over TLS into provider/KMS encryption without a plaintext durable staging file;
3. record object version, cryptographic checksum, size and encryption/retention metadata;
4. alert on missed schedule, size anomaly, checksum failure, WAL gap or expired certificate/key; and
5. keep evidence separate from the backup object.

A successful upload is not a verified backup. Restore a recent recovery point into an isolated disposable environment at least quarterly and before a material storage/engine/key change.

## 4. Restore procedure

1. Open an incident/change record; identify approved restore point and expected RPO loss.
2. Freeze writes and provider/worker dispatch. Preserve current logs, database/PITR metadata and queue state.
3. Provision a new isolated target with the reviewed PostgreSQL major version and no public ingress.
4. Verify object checksum, KMS context and backup metadata before restore.
5. Restore with failure-on-error and one transaction where the format permits it. Never restore over the only surviving source.
6. Apply only reviewed forward migrations after the restored head is known. Do not bypass the Price provenance migration.
7. Verify encoding, extensions, migration head, table/constraint/index/trigger inventory, row-count/control totals and foreign keys.
8. Specifically verify the 57 retained Price versions and their evidence state: two contemporaneously evidenced creators and 55 unverified historical creators after the authorized provenance migration. Never infer actors during restore.
9. Verify singleton Root identity, Owner membership history, support grants, immutable audit events, sessions, Solid Queue state and notification/outbox state.
10. Start one application instance with external dispatch disabled. Run authentication/authorization/tenant-isolation smoke tests.
11. Obtain restore-approval sign-off, cut traffic over, then enable workers/provider dispatch in bounded order while observing duplicate/idempotency controls.
12. Retain the old environment and full evidence until the incident/change record authorizes disposal.

## 5. Verified local rehearsal — 2026-12-06

Using PostgreSQL 18.7 client tools against the isolated local PostgreSQL server, two custom-format dumps were written into a mode-0600 temporary directory, SHA-256 checksummed, restored with `--exit-on-error --single-transaction` into newly named disposable databases, compared, dropped, and the temporary artifacts deleted.

| Source | Source result | Restored result |
|---|---:|---:|
| untouched `after_four_development` | migration `20261204104000`; 34 migrations; **57 Price rows**; 46 tables; 655 constraints | identical |
| latest disposable Platform schema | migration `20261206154000`; 66 migrations; 94 tables; 1,620 constraints; 0 notification rows | identical |

Dump checksums were `bb3e795f…e258` (historical-data snapshot) and `8b5330c3…4c86` (latest-schema snapshot). The restored databases and plaintext local dumps no longer exist. This proves local logical restore and control totals only. It does not prove Production encryption, KMS recovery, WAL/PITR, provider-native snapshots, off-site custody, RPO/RTO or failover.

## 6. Disaster modes

- **Single bad release/migration:** stop writers, preserve evidence, prefer forward repair; restore only when repair cannot meet integrity/RTO.
- **Primary loss:** promote/restore managed replica or PITR into a new primary, validate, then cut over.
- **Region/account loss:** restore immutable cross-failure-domain copy with separately recoverable DNS/secret authority.
- **Credential/key compromise:** isolate, rotate credentials, select recovery point based on forensic evidence, and assume notification ciphertext is exposed if both DB and encryption keys were compromised.
- **Provider outage:** keep email disabled/pending; do not restore the database merely to retry mail.
- **Audit/Price evidence concern:** freeze mutation, retain original storage/logs, and require security/Owner review before any reconciliation.

## 7. Verified Stage B logical rehearsal — 2026-12-13

`stage_b_backup_restore_rehearsal_spec.rb` created a representative financial dataset in disposable source database `after_four_migration_evidence_test_95623_d5dd8e5c544b`, wrote one custom archive with `--no-owner --no-acl`, and restored it with `--exit-on-error` into separate disposable target `after_four_migration_evidence_test_95623_beecb5ea3469`. Both databases and the temporary archive were removed by the harness after verification.

- Backup identity: `64009c1d-aede-4f2d-8dd4-6a752eae8536`; generation `1`.
- Restore attempt identity: `420d2327-dd5c-4e2c-ab61-eebf596250d6`.
- PostgreSQL source/target: `18.7 (Homebrew)`.
- Archive SHA-256: `0c7adfa02c0643b20ed4bbdba657519227611d0ef9635f7563acd1adf0b9d5ee`; size `1,191,624` bytes.
- Local dump duration: `145.66 ms`; restore duration: `503.69 ms`; both exit status `0`.
- Representative rows: 1 Cash Session, 2 counts, 3 movements, 4 Orders/Payments/Attempts, 1 unmatched bank evidence/case, 2 successful Refunds with approval/execution history, 1 cancellation/fence/consequence/completed remake, 2 Daily Closing revisions, and 6 audit events.
- Control totals before and after restore: succeeded receipts `170,000` VND; successful Refunds `50,000` VND; signed cash movement `50,000` VND; latest closing net sales `120,000` VND.
- Selected exact row-set SHA-256 values: cash sessions `3d616c2a797f8edbddea400fd374a073e8ac82a229abb45e42b017398f227d3a`; cash movements `dfbf67c977211d34fed271032ac6de43b184933e5de27443b24cd5915b822d60`; payment attempts `ac9b7e4cdee2ea8cd1d47e0bf8c800ba8acd709625d4e86e0eae0ec472d86d19`; unmatched bank evidence `469d8ca1f303b474ed3c55850577f6fbb7ee3846dd18bfd4799677cb01f2761b`; Refunds `37e2d59abd74051668ff99050ee86fa69a601ef24954af4e332efb7ab90166af`; cancellation case `77f95f6084afdb2a1f51b343182fa9cb390e7ccebe554f163c24fdc31beee872`; remake `79ef9c8d7848da3c00a85c579f6572adbcc0b32566d92341f7ecf4f00d680b73`; Daily Closing revisions `6d457325a6eecf1b3fef8b6d2ec8482cc0abc013e2da325280a7e09647262311`; audit events `4c14b85ad53f4987972643c1ae90c0c56af04b31ad8e2264bec6368907e9c34b`.
- All 27 recorded table counts and row-set hashes were identical after restore; explicit orphan counts were zero; all foreign keys were validated; four immutable-history mutation probes were rejected; one duplicate-idempotency probe was rejected; and the second Branch retained zero Stage B rows.

This proves one reproducible local logical restore of representative Stage B records. It does not prove managed-provider backup, encrypted off-site custody, WAL/PITR, KMS/key recovery, Production RPO/RTO, failover, or an operator-led incident restore.
