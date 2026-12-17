# Runtime secret directory

**Document status:** ACTIVE

Create the required files on the Windows runtime host only. Never commit their
contents, print them in command output, or copy them into an image. Restrict the
directory to the dedicated server operator account and back up recoverable keys
through the separately controlled secret-recovery process.

Required filenames are declared under `secrets:` in `../compose.yml`. Each text
secret must contain exactly one value and a trailing newline. The Cloudflare
credentials file is the provider-issued tunnel JSON and is mounted only into
the public `cloudflared` service.

`scripts/initialize-secrets.ps1` creates, without printing raw values:

- `database_bootstrap_password` and `database_url_provisioning`;
- `secret_key_base`;
- `active_record_encryption_primary_key`, `active_record_encryption_deterministic_key`,
  and `active_record_encryption_key_derivation_salt`;
- `platform_root_ingress_signing_key`, `platform_root_pin_pepper`,
  `platform_root_pin_reset_verifier_key`, and
  `platform_root_totp_recovery_verifier_key` (mounted only into the private
  Platform Root-capable backend);
- `platform_notification_encryption_keys` and `platform_notification_digest_key`;
- `security_redis_password` and `security_redis_url`.

After the one-time role bootstrap, `scripts/configure-database-role-passwords.ps1`
creates distinct random role passwords and these URL files:

- `database_url_migration`;
- `database_url_identity_authentication`;
- `database_url_runtime`;
- `database_url_backup`.

Both scripts preflight every output and refuse partial generation or overwrite.
They are initial-install tools, not an implicit rotation procedure. Never reuse
the PostgreSQL bootstrap account or one process URL in another process.

`scripts/initialize-recovery-target.ps1` is separate from installation. During
an approved rehearsal/incident it creates `recovery_database_bootstrap_password`
and `database_url_restore` only for the profile-scoped `recovery_database`.
It rejects the live database name and existing files. Remove both after closure;
disposing the recovery volume remains a separately authorized destructive action.

These files are external and are not created by the generators:

- `cloudflared_tunnel_credentials.json`: provider-issued, used only by the
  optional public-ingress profile;
- `resend_api_key`: created only during separately authorized email activation
  and mounted only into the worker/provider-egress path;
- `resend_webhook_signing_secret`: created only during email activation and
  mounted only into the HTTP backend that verifies provider webhooks.

The backup age private identity, restic password and repository recovery
material remain under separate off-host custody. Only the public age recipient
may be stored under `state/` on the café PC.
