# AFTER FOUR Backup and Disaster Recovery Runbook

**Document status:** ACTIVE  
**Verification state:** Local logical restore verified; Production PITR/custody pending  
**Document ID:** `AF-PLATFORM-BACKUP-DR-001`  
**Date:** 2026-12-06

**Last verified:** 2026-12-13 (Asia/Tokyo)

> **2026-12-14 café-server addendum:** The Windows/WSL2 café target remains a single host and single-SSD failure domain. The operational design now requires an encrypted independent destination, pre-migration backup, private monitoring and a real-host restore rehearsal. The proposed RPO/RTO below remain unachieved until that external path is configured and measured. See the [Café Server Reliability and Monitoring Runbook](after_four_cafe_server_reliability_monitoring_runbook.md). No Stage E/PR #208 Production backup or restore has been performed.

## 1. Recovery design

The checked café-server baseline implements a portable logical-backup path: a dedicated `after_four_backup_reader` role streams `pg_dump --format=custom --no-owner --no-acl` from the internal database through `age`, records a SHA-256 checksum and copies the encrypted artifact/checksum to an off-host restic repository. The backup container has no runtime, migration or bootstrap credential and writes the dump only to its attached stdout stream; its Docker logging driver is explicitly `none` so the plaintext stream is not duplicated into container logs before host-side encryption. The same workflow is required immediately before an approved migration and on an approved schedule.

This logical path is not continuous WAL archiving and cannot meet a 15-minute RPO unless measured backup frequency and workload happen to prove it. Continuous WAL/PITR is not implemented for the single-PC target. A future managed PostgreSQL design may use encrypted provider storage, continuous WAL/PITR and provider-native snapshots, but those are external alternatives rather than current repository evidence.

Recommended targets pending Owner/hosting approval are **RPO ≤ 15 minutes** and **RTO ≤ 4 hours** for the control plane. Recommended retention is 35 daily recovery points plus 12 monthly points, subject to privacy, tax, audit, cost and provider constraints. Until approved and configured, these are targets, not commitments.

Backup data includes identity, sessions, audit evidence, Price provenance, notification/outbox state and encryption-key IDs. Encryption keys, Rails secrets and provider secrets are backed up through the secret manager's independent recovery process, never inside the database artifact. Losing a notification encryption key makes retained delivery evidence unreadable even if PostgreSQL restores successfully.

## 2. Responsibilities and access

Name separate release, database, backup, restore-approval and security owners. Backup automation may read/stream database data and write only to the backup destination. Restore credentials are not mounted into runtime. Two-person approval is required for Production restore, point-in-time selection, backup deletion or immutability override. Preserve the original failed environment read-only whenever incident scope allows.

The restore profile can reach only the profile-scoped `recovery_database` on its separate internal `recovery` network and volume. `initialize-recovery-target.ps1` creates its bootstrap password and exact `database_url_restore`; the restore entrypoint independently rejects any URL whose host is not `recovery_database` or whose database differs from `AF_RESTORE_DATABASE_NAME`. Both files must be deleted after the approved rehearsal. Never copy `database_url_runtime`, `database_url_migration`, `database_url_provisioning` or `database_url_backup` into them.

## 3. Café-server backup activation and execution

Prerequisites inside the named WSL distribution are current reviewed `age` and `restic` binaries, an approved age recipient, and an already initialized off-host restic repository. Keep the age private key and restic recovery material outside the café PC under separate custody. Place only the public recipient at `C:\AfterFour\state\backup-age-recipient.txt`; place the restic password in an operator-only file outside the release bundle.

Run a manual preflight from WSL before scheduling:

```bash
cd /mnt/c/AfterFour
export AF_RUNTIME_ROOT=/mnt/c/AfterFour
export RESTIC_REPOSITORY='<approved-off-host-restic-repository>'
export RESTIC_PASSWORD_FILE='<protected-restic-password-file>'
bash ./scripts/backup.sh
```

Success requires a non-empty `.dump.age`, matching `.sha256`, a checksummed redacted `.manifest`, a new off-host restic snapshot, captured restic snapshot JSON and a successful sampled repository check. The manifest records timestamps/duration, database and backup role, PostgreSQL client/server versions, migration head, informational pre-dump WAL LSN, archive size/checksum, logical-no-PITR recovery mode, and hashed age-recipient/repository identifiers. It contains no URL or password. The script refuses missing tools/configuration, retains no plaintext dump and uses a `.partial` file plus atomic rename. Treat this evidence as proof of backup execution, not proof of restore.

Schedule it only after the manual run and alert path pass. For example, from a named PowerShell operator session, replace `<WSL_DISTRO>`, repository and password paths with reviewed values and use a dedicated wrapper that exports them without embedding secrets in Task Scheduler arguments:

```powershell
$Operator = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
schtasks.exe /Create /TN 'AFTER FOUR Encrypted Database Backup' /SC DAILY /ST 02:00 `
  /RU $Operator /RL LIMITED `
  /TR 'wsl.exe -d <WSL_DISTRO> -- bash -lc /mnt/c/AfterFour/state/run-backup.sh'
schtasks.exe /Run /TN 'AFTER FOUR Encrypted Database Backup'
schtasks.exe /Query /TN 'AFTER FOUR Encrypted Database Backup' /V /FO LIST
```

`run-backup.sh` is a host-controlled operations file, not a repository file: mode it `0700`, export only `AF_RUNTIME_ROOT`, `RESTIC_REPOSITORY` and `RESTIC_PASSWORD_FILE`, then `exec bash /mnt/c/AfterFour/scripts/backup.sh`. Invoking Bash explicitly avoids relying on NTFS/DrvFS executable-bit behavior. An approved monitor must page on a missed snapshot or nonzero task result. Daily scheduling supports a daily logical-backup objective only; it does not satisfy the proposed 15-minute RPO.

## 4. Automated checks

For every backup:

1. record database identity, server/client versions, migration head, start/end timestamps and the informational pre-dump WAL position in the checked manifest;
2. stream directly through age encryption without a plaintext durable staging file and use the approved encrypted transport for the off-host repository;
3. record the restic snapshot evidence, cryptographic checksum, size and hashed encryption-recipient/repository identifiers;
4. alert on missed schedule, size anomaly, checksum failure, WAL gap or expired certificate/key; and
5. keep evidence separate from the backup object.

A successful upload is not a verified backup. Restore a recent recovery point into an isolated disposable environment at least quarterly and before a material storage/engine/key change.

## 5. Restore procedure

1. Open an incident/change record; identify approved restore point and expected RPO loss.
2. Freeze writes and provider/worker dispatch. Preserve current logs, database/PITR metadata and queue state.
3. From named PowerShell, generate and start the checked isolated target. The generator refuses the live database name and existing recovery files; raw credentials are not printed:

   ```powershell
   .\scripts\initialize-recovery-target.ps1 -RuntimeRoot 'C:\AfterFour' `
     -LiveDatabaseName 'after_four_production' `
     -RecoveryDatabaseName 'after_four_recovery' `
     -RecoveryDatabaseUser 'after_four_restore'
   docker compose --env-file .env -f compose.yml --profile recovery up -d recovery_database
   docker compose --env-file .env -f compose.yml --profile recovery exec recovery_database `
     psql --username after_four_restore --dbname after_four_recovery --tuples-only --no-align `
     --command 'SELECT current_database(), current_user'
   ```

   Require the exact output `after_four_recovery|after_four_restore`. Stop if the live name appears. This service has no public port, no live `data` network and uses the separate `postgres_recovery_data` volume.
4. Verify object checksum, KMS context and backup metadata before restore.
5. Verify the hostname/database guard and decrypt/stream without a plaintext durable file:

   ```bash
   cd /mnt/c/AfterFour
   sha256sum --check state/backups/<BACKUP_FILE>.sha256
   age --decrypt --identity '<protected-age-identity-file>' state/backups/<BACKUP_FILE>.dump.age |
     docker compose --env-file .env -f compose.yml --profile recovery run --rm -T restore
   ```

   The checked restore service uses `pg_restore --exit-on-error --single-transaction --no-owner --no-acl`. It cannot resolve the live `database` service from the recovery network. Never restore over the only surviving source.
6. Apply only reviewed forward migrations after the restored head is known. Do not bypass the Price provenance migration.
7. Verify encoding, extensions, migration head, table/constraint/index/trigger inventory, row-count/control totals and foreign keys.
8. Specifically verify the 57 retained Price versions and their evidence state: two contemporaneously evidenced creators and 55 unverified historical creators after the authorized provenance migration. Never infer actors during restore.
9. Verify singleton Root identity, Owner membership history, support grants, immutable audit events, sessions, Solid Queue state and notification/outbox state.
10. Start one application instance with external dispatch disabled. Run authentication/authorization/tenant-isolation smoke tests.
11. Obtain restore-approval sign-off, cut traffic over, then enable workers/provider dispatch in bounded order while observing duplicate/idempotency controls.
12. Retain the old environment and full evidence until the incident/change record authorizes disposal. Stop `recovery_database`; disposal of its container/volume is a separate destructive authorization. Securely remove both `database_url_restore` and `recovery_database_bootstrap_password` after the rehearsal/incident closes and record that removal.

## 6. Verified local rehearsal — 2026-12-06

Using PostgreSQL 18.7 client tools against the isolated local PostgreSQL server, two custom-format dumps were written into a mode-0600 temporary directory, SHA-256 checksummed, restored with `--exit-on-error --single-transaction` into newly named disposable databases, compared, dropped, and the temporary artifacts deleted.

| Source | Source result | Restored result |
|---|---:|---:|
| untouched `after_four_development` | migration `20261204104000`; 34 migrations; **57 Price rows**; 46 tables; 655 constraints | identical |
| latest disposable Platform schema | migration `20261206154000`; 66 migrations; 94 tables; 1,620 constraints; 0 notification rows | identical |

Dump checksums were `bb3e795f…e258` (historical-data snapshot) and `8b5330c3…4c86` (latest-schema snapshot). The restored databases and plaintext local dumps no longer exist. This proves local logical restore and control totals only. It does not prove Production encryption, KMS recovery, WAL/PITR, provider-native snapshots, off-site custody, RPO/RTO or failover.

## 7. Disaster modes

- **Single bad release/migration:** stop writers, preserve evidence, prefer forward repair; restore only when repair cannot meet integrity/RTO.
- **Primary loss:** promote/restore managed replica or PITR into a new primary, validate, then cut over.
- **Region/account loss:** restore immutable cross-failure-domain copy with separately recoverable DNS/secret authority.
- **Credential/key compromise:** isolate, rotate credentials, select recovery point based on forensic evidence, and assume notification ciphertext is exposed if both DB and encryption keys were compromised.
- **Provider outage:** keep email disabled/pending; do not restore the database merely to retry mail.
- **Audit/Price evidence concern:** freeze mutation, retain original storage/logs, and require security/Owner review before any reconciliation.

## 8. Verified Stage B logical rehearsal — 2026-12-13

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
