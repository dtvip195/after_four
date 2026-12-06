# AFTER FOUR Security Incident Response Runbook

**Document status:** ACTIVE  
**Procedure state:** Ready; people/channels pending  
**Document ID:** `AF-PLATFORM-IR-001`  
**Date:** 2026-12-06

## 1. Activation and severity

Activate for suspected Root/Owner/Workforce compromise, cross-tenant disclosure, recipient misrouting, provider/webhook compromise, unauthorized Support Access, audit/Price evidence alteration, secret exposure, malware, destructive database change, backup failure during an incident, or material availability loss.

- **SEV-1:** active privileged compromise, cross-tenant/private-data disclosure, destructive integrity event, Root recovery abuse or broad outage.
- **SEV-2:** contained account/provider compromise, confirmed misdelivery, repeated authorization attack or degraded critical control.
- **SEV-3:** suspicious event or low-impact control failure with no confirmed unauthorized access.

Name an incident commander, security lead, operations lead, communications/legal/privacy lead and scribe. Use a pre-approved independent channel if normal email/identity may be compromised. Do not use Root email as the only escalation path.

## 2. First response

1. Record detection time, reporter, affected identities/Brands/systems and observable indicators.
2. Preserve logs, audit/provider events, request IDs, delivery IDs, database/PITR state, image digest and configuration versions. Do not place message contents, tokens or secrets in the incident channel.
3. Contain with the narrowest safe action: revoke sessions/factors, suspend the exact identity, cancel recovery, revoke Support Access, disable email dispatch, revoke provider/API keys, isolate a service or freeze writes.
4. If Root total-factor loss/compromise is involved, follow the dual-custodian delayed recovery runbook; incident urgency does not bypass it.
5. If recipient routing is implicated, set `PLATFORM_EMAIL_DELIVERY_ENABLED=false`, preserve pending rows, and do not redirect/resend until exact intended-account evidence is established.
6. If database integrity is implicated, stop writers and protect the original environment; use a new isolated restore target.

## 3. Investigation

Build a UTC timeline from immutable Platform events, identity/session records, reverse-proxy/application logs, PostgreSQL audit/connection evidence, Solid Queue, notification attempts/provider events and provider/DNS/secret-manager audit logs. Determine initial access, affected authority, tenant scope, persistence, data viewed/changed, notification delivery and whether backup/keys were affected.

Never “clean up” audit events, reassign historical Price creators, clear a bounce suppression, regenerate an invitation/recovery token or delete a provider event to make evidence look consistent. Record uncertainty explicitly.

## 4. Eradication and recovery

Patch the root cause; rotate affected secrets in dependency order; revoke sessions/factors/tokens; verify database grants and deployment digest; restore only from an approved recovery point; rerun authorization, tenant-isolation, migration, security scan and exact-recipient tests. Re-enable in this order: read-only application, authentication, bounded writes, workers, then external email. Watch for recurrence and duplicate side effects.

For outbound email compromise, rotate Resend API/webhook secrets, verify DNS and sender identity, inspect provider activity, reconcile local/provider IDs and canary exact recipients before enabling. For a misdelivery, treat the destination and content as privacy scope; preserve the ciphertext/delivery evidence under restricted access.

## 5. Communication and closure

Only the named communications/privacy/legal authority decides external notification. Meet applicable contractual/legal deadlines based on confirmed jurisdiction and data; repository code cannot decide them. Provide facts, affected period/scope, containment and user action without exposing another tenant or operational secrets.

Close only after containment, root-cause correction, evidence preservation, recovery validation, monitoring period, Owner/security sign-off and assigned follow-ups. Run a blameless review within five business days for SEV-1/2. Update threat model, tests, runbooks, ownership and alert thresholds; schedule an exercise at least annually and after a material architecture change.

## 6. Pending human setup

Record names and 24×7 routes for incident command, security, hosting/database, provider/DNS, backup/restore, privacy/legal and executive authority. Establish an independent offline contact tree and evidence repository. Until those exist and a tabletop completes, the runbook is documented but not operationally verified.
