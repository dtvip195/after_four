# AFTER FOUR Production Email Activation Runbook

**Document status:** ACTIVE  
**Activation state:** Ready for authorized external execution; not executed  
**Document ID:** `AF-PLATFORM-EMAIL-ACTIVATE-001`  
**Date:** 2026-12-06

This runbook does not authorize provider purchase, DNS changes, Production deployment or real email. Record evidence for every completed step; abort on any recipient mismatch or signature failure.

## 1. Account and domain

1. Name the provider account owner, billing authority, DNS authority, security contact and incident contact.
2. Create separate Resend projects/API keys for staging and Production with the minimum send permission available and MFA on administrative accounts.
3. Select an AFTER FOUR-controlled transactional subdomain such as `notify.<approved-domain>`. Do not send as Gmail or use the Root destination as a sender.
4. Add the exact Resend-provided SPF and DKIM records. Publish an aligned DMARC policy with aggregate-report ownership; begin with the security-approved monitoring policy and tighten only after evidence.
5. Wait for provider verification and independently query public DNS for each exact record. Save provider and DNS evidence.

## 2. Secrets and configuration

Generate notification keys on an approved secure workstation or secret manager, never in a shell history or repository:

- `PLATFORM_NOTIFICATION_CURRENT_KEY_ID`: non-secret key label such as `prod-2026-01`;
- `PLATFORM_NOTIFICATION_ENCRYPTION_KEYS`: JSON mapping that label to a Base64-encoded random 32-byte AES key; retain prior keys during rotation;
- `PLATFORM_NOTIFICATION_DIGEST_KEY`: Base64-encoded independent random 32-byte HMAC key;
- `RESEND_API_KEY`: environment-specific provider key;
- `RESEND_WEBHOOK_SIGNING_SECRET`: environment-specific signing secret;
- `PLATFORM_EMAIL_FROM`: verified sender, for example `AFTER FOUR <notifications@notify.<approved-domain>>`;
- `PLATFORM_EMAIL_PROVIDER=resend`;
- `BROWSER_ORIGIN`: exact public HTTPS application origin; and
- `PLATFORM_EMAIL_DELIVERY_ENABLED=false` until all preflight/canary steps pass.

Limit secret read access to the runtime/worker roles that require it. Migration and backup roles do not need provider credentials. On the checked Windows deployment, store the provider values as the operator-protected runtime files `C:\AfterFour\secrets\resend_api_key` and `C:\AfterFour\secrets\resend_webhook_signing_secret`; `compose.email.yml` mounts the API key only into the delivery worker and the signing secret only into the webhook-serving backend. Never create these values in the source worktree or place either raw value in `.env`. Record rotation owners and expiry/review dates. Keep current and previous encryption keys until all ciphertext using the prior ID has expired or been intentionally re-encrypted; never remove a key merely because sends are complete while audit delivery history remains encrypted.

## 3. Webhook

1. Configure `https://<AF_PUBLIC_APPLICATION_HOST>/api/v1/webhooks/resend` for sent, delivered, delayed, bounced, complained and failed events. Use the one exact approved public application hostname; do not create an unsupported separate API hostname.
2. Confirm the edge passes the raw body and `svix-*` headers unchanged, permits only HTTPS, and applies the endpoint's request-size/rate controls.
3. Prove missing, malformed, stale and tampered signatures return 401; a storage outage returns 503 so the provider retries.
4. Deliver the same signed event twice and prove one provider-event row plus a successful no-op response.
5. Exercise signing-secret rotation with the provider's documented overlap and record both old-secret rejection after cutover and new-secret acceptance.

## 4. Queue and database preflight

1. Apply reviewed migrations using the migration role and verify migration `20261206153000` plus schema/constraint inventory.
2. Apply the reviewed runtime grants for the five notification tables; the runtime role must not own them or alter schema.
3. Start at least one Solid Queue worker and recurring scheduler. Verify the every-minute notification scheduler and finished-job cleanup.
4. With delivery disabled, produce controlled Root, Owner and Workforce events. Verify separate in-app inboxes and pending outbox rows; decrypt destinations only through an approved diagnostic that does not log them.
5. Query for stale processing leases, old pending rows, terminal failures, bounces, complaints, suppressions and orphaned webhooks. Configure dashboards and alerts before enabling delivery.

## 5. Staging and Production canary

1. In staging, enable delivery and send to controlled Root, Owner and Workforce inboxes. Prove Root goes only to `dat.tlt.1208@gmail.com`, and each non-Root message goes only to its exact controlled account.
2. Verify HTML, plain text, secure links, token expiry/single use, unsubscribe expectations for transactional mail, and absence of secrets/private business data.
3. Prove provider outage recovery with the same idempotency key and no duplicate invitation/recovery token.
4. Generate controlled delivered, delayed, bounce and complaint outcomes. Verify local status, suppression, alerts and no redirection.
5. Inspect SPF, DKIM and DMARC alignment from received headers and provider evidence. Record latency and inbox/spam placement.
6. Obtain explicit Production activation authorization. Repeat with a tightly bounded Production canary while normal event dispatch remains paused.
7. For the checked Windows bundle, first leave `PLATFORM_EMAIL_DELIVERY_ENABLED=false` in the host-only `.env` and render the exact activation topology from `C:\AfterFour`:

   ```powershell
   docker compose --env-file .env -f compose.yml -f compose.email.yml config --quiet
   ```

   Confirm the rendered backend has only `resend_webhook_signing_secret`, the worker has only `resend_api_key`, and only the worker joins `provider_egress`. After explicit Production activation authorization, set `PLATFORM_EMAIL_DELIVERY_ENABLED=true` in that same protected `.env`, then recreate and inspect only the two runtime services while retaining both Compose files:

   ```powershell
   docker compose --env-file .env -f compose.yml -f compose.email.yml up -d backend worker
   docker compose --env-file .env -f compose.yml -f compose.email.yml ps backend worker
   ```

   Observe the bounded canary, signed webhook and first scheduled batches. Do not use `compose.yml` alone while the flag is true; missing provider capability must fail closed.

## 6. Rollback and incident handling

Disabling delivery stops new network dispatch without deleting notifications/outbox rows. On Windows, set `PLATFORM_EMAIL_DELIVERY_ENABLED=false` and run the same two-file `up -d backend worker` command above; verify both services are healthy and no new provider attempt begins. Do not delete or regenerate pending invitations/recoveries. Revoke the provider key on suspected compromise, rotate the webhook secret, preserve provider/local evidence, and follow the incident-response runbook. A recipient-routing error is a privacy incident: disable dispatch, retain exact affected delivery IDs, notify the security owner and do not clear suppressions or retry until the intended-account evidence is reconciled.

## 7. Completion evidence

Activation is complete only with provider account/DNS ownership, verified SPF/DKIM/DMARC, secret-provisioning records, queue/dashboard alerts, exact-recipient canaries, signed webhook/replay evidence, bounce/complaint evidence and rollback rehearsal. Local automated tests alone do not satisfy this runbook.
