#!/usr/bin/env bash
set -euo pipefail

runtime_root="${AF_RUNTIME_ROOT:-/mnt/c/AfterFour}"
recipient_file="${AF_BACKUP_AGE_RECIPIENT_FILE:-${runtime_root}/state/backup-age-recipient.txt}"
backup_directory="${AF_LOCAL_ENCRYPTED_BACKUP_DIR:-${runtime_root}/state/backups}"
: "${RESTIC_REPOSITORY:?RESTIC_REPOSITORY must identify the approved off-host repository}"
: "${RESTIC_PASSWORD_FILE:?RESTIC_PASSWORD_FILE must name the protected restic password file}"

command -v age >/dev/null
command -v restic >/dev/null
command -v sha256sum >/dev/null
[[ -r "$recipient_file" ]]
recipient="$(tr -d '\r\n' < "$recipient_file")"
[[ "$recipient" == age1* ]]

umask 077
mkdir -p "$backup_directory"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
archive="${backup_directory}/after-four-${timestamp}.dump.age"
checksum="${archive}.sha256"
manifest="${archive}.manifest"
manifest_checksum="${manifest}.sha256"
snapshot_evidence="${archive}.restic-snapshot.json"
temporary="${archive}.partial"
trap 'rm -f -- "$temporary"' EXIT

cd "$runtime_root"
started_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
started_epoch="$(date -u +%s)"
metadata="$(docker compose --env-file .env -f compose.yml --profile operations run --rm -T backup \
  'exec psql --dbname="$(cat /run/secrets/database_url_backup)" --no-psqlrc --tuples-only --no-align --field-separator="|" --command="SELECT current_database(), current_user, current_setting('"'"'server_version'"'"'), COALESCE(max(version),'"'"'none'"'"'), pg_current_wal_lsn()::text FROM public.schema_migrations"')"
IFS='|' read -r database_name database_user server_version migration_head pre_dump_wal_lsn <<< "$metadata"
[[ -n "$database_name" && -n "$database_user" && -n "$server_version" && -n "$migration_head" ]]
client_version="$(docker compose --env-file .env -f compose.yml --profile operations run --rm -T backup \
  'exec pg_dump --version')"
docker compose --env-file .env -f compose.yml --profile operations run --rm -T backup |
  age --recipient "$recipient" --output "$temporary"
test -s "$temporary"
mv -- "$temporary" "$archive"
sha256sum "$archive" > "$checksum"
completed_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
completed_epoch="$(date -u +%s)"
archive_bytes="$(wc -c < "$archive" | tr -d ' ')"
archive_sha256="$(cut -d ' ' -f 1 < "$checksum")"
recipient_fingerprint="$(printf '%s' "$recipient" | sha256sum | cut -d ' ' -f 1)"
repository_fingerprint="$(printf '%s' "$RESTIC_REPOSITORY" | sha256sum | cut -d ' ' -f 1)"
{
  printf 'format=after-four-logical-backup-v1\n'
  printf 'backup_id=%s\n' "$timestamp"
  printf 'started_at_utc=%s\n' "$started_at"
  printf 'completed_at_utc=%s\n' "$completed_at"
  printf 'duration_seconds=%s\n' "$((completed_epoch - started_epoch))"
  printf 'database_name=%s\n' "$database_name"
  printf 'database_role=%s\n' "$database_user"
  printf 'postgresql_server_version=%s\n' "$server_version"
  printf 'postgresql_client=%s\n' "$client_version"
  printf 'migration_head=%s\n' "$migration_head"
  printf 'pre_dump_wal_lsn_informational=%s\n' "$pre_dump_wal_lsn"
  printf 'recovery_mode=logical_dump_no_pitr\n'
  printf 'archive_bytes=%s\n' "$archive_bytes"
  printf 'archive_sha256=%s\n' "$archive_sha256"
  printf 'encryption=age\n'
  printf 'age_recipient_sha256=%s\n' "$recipient_fingerprint"
  printf 'restic_repository_sha256=%s\n' "$repository_fingerprint"
} > "$manifest"
sha256sum "$manifest" > "$manifest_checksum"
restic backup --tag after-four-postgresql "$archive" "$checksum" "$manifest" "$manifest_checksum"
restic snapshots --latest 1 --tag after-four-postgresql --json > "$snapshot_evidence"
restic check --read-data-subset=1/100
test -s "$snapshot_evidence"

printf 'encrypted_backup=%s\nchecksum=%s\nmanifest=%s\nsnapshot_evidence=%s\n' \
  "$archive" "$checksum" "$manifest" "$snapshot_evidence"
