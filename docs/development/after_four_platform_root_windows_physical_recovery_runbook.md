# Platform Root physical PIN recovery — Windows 11

**Document status:** ACTIVE
**Implementation status:** IMPLEMENTED IN SOURCE; PRODUCTION DRILL NOT PERFORMED
**Owner decision:** Option C — online/offline PIN reset plus controlled physical-host fallback
**Applies to:** attached interactive console on the intended Windows 11 application host

## Boundary

Physical recovery resets only the Platform Root PIN. It requires the existing PIN Reset Key and never accepts the TOTP Recovery Key. It does not disable or replace TOTP, does not create a Root session, and does not expose an HTTP endpoint. Successful completion revokes every Root session and requires a fresh `Account + new PIN + TOTP` login.

Windows Administrator membership, Remote Management access, service-account impersonation, or database write access is not Root identity proof. Do not edit Root rows or verifier columns directly.

## Preconditions

1. Incident authorization identifies the operator, reason, host, and witness/change ticket.
2. The operator has the offline PIN Reset Key; do not paste it into PowerShell history, environment variables, a ticket, or chat.
3. Use the application release directory and its approved Ruby/Bundler runtime.
4. The Rails process can reach the authoritative database and notification outbox.
5. The console is interactive. Redirected stdin, scheduled tasks, service execution, and remote unauthenticated invocation are rejected.
6. Production service identity/ACL setup and the recovery drill have separate operational approval. Source presence alone is not authorization to execute this in Production.

## Ceremony

From an elevated PowerShell console opened under the narrowly delegated recovery identity:

```powershell
$env:AFTER_FOUR_PHYSICAL_RECOVERY = "PIN_RESET"
$env:RECOVERY_OPERATOR_REFERENCE = "<operator-or-witnessed-ticket-reference>"
$env:RECOVERY_REASON = "<approved incident reason>"
bundle exec rake platform_root:physical_pin_recovery
```

The command requires the exact confirmation phrase, then prompts for:

- Root Account;
- PIN Reset Key (hidden input);
- new Root PIN (hidden input); and
- confirmation of the new PIN (hidden input).

The PIN Reset Key and new PIN must never appear in command arguments, PowerShell history, logs, audit metadata, screenshots, or the incident record.

Clear the non-secret command controls after the task exits:

```powershell
Remove-Item Env:AFTER_FOUR_PHYSICAL_RECOVERY -ErrorAction SilentlyContinue
Remove-Item Env:RECOVERY_OPERATOR_REFERENCE -ErrorAction SilentlyContinue
Remove-Item Env:RECOVERY_REASON -ErrorAction SilentlyContinue
```

## Expected evidence

A success produces:

- the standard `platform.root.pin_reset.started` and `platform.root.pin_reset.completed` audit events;
- `platform.root.physical_pin_recovery.succeeded` with attached-console channel, operator reference, reason, and host-platform classification;
- revocation of existing Root sessions and pending PIN-reset ceremonies;
- unchanged active PIN Reset Key, TOTP secret, and TOTP Recovery Key; and
- the configured Root security notification/outbox event.

A denied credential or invalid new PIN produces a generic console failure and a physical recovery denial event without secret material. The online normal-login endpoint remains unavailable until the full Account + PIN + TOTP ceremony succeeds.

## Post-recovery checks

1. Confirm the old Root session is rejected.
2. Confirm the old PIN is rejected without disclosing which factor failed.
3. Complete one normal login with the new PIN and current Google Authenticator TOTP.
4. Confirm the PIN Reset Key was not rotated and the TOTP Recovery Key was not used.
5. Confirm audit and notification evidence reached the approved monitoring destination.
6. Record the result and any anomaly in the incident/change record. Do not record credential values.

## Abort and escalation

Stop if the task reports non-interactive input, configuration failure, database ambiguity, notification infrastructure failure, or missing audit evidence. Do not retry through SQL or a Rails console mutation. Preserve logs without secrets, revoke/replace a suspected compromised recovery key through a separately authorized security procedure, and escalate to the application security owner.

## Remaining Production acceptance

Before Production use, prove Windows Ruby `IO#noecho` behavior, application-directory ACLs, service/recovery identity separation, database connectivity, log forwarding, notification delivery, clock synchronization, backup recovery, and a witnessed end-to-end drill. None of those operational controls was exercised by this source task.
