# AFTER FOUR Notification Recipient Routing Policy

**Document status:** ACTIVE  
**Policy state:** Authoritative implementation policy  
**Document ID:** `AF-PLATFORM-NOTIFY-ROUTING-001`  
**Date:** 2026-12-06

## Invariants

- Platform Root notifications resolve only to `dat.tlt.1208@gmail.com` and recipient reference `platform-root`.
- Root resolution is independent of the Root identity row and every Brand, Organization, Branch, Owner, invitation and Workforce record.
- Owner notifications use the exact `OwnerIdentity` selected by the authorized workflow. Invitation email is copied from that same identity when the invitation is created.
- Workforce account notifications use the exact Organization-scoped User selected by the authorized workflow. Pre-account invitations use the exact authorized invitation record.
- No API accepts a notification recipient address or recipient reference from the browser.
- No ordinary-recipient failure falls back to Root, the actor, another Owner, an Organization default or a Brand contact.
- A recipient snapshot is encrypted in the outbox so later identity changes cannot silently retarget an already-authorized message.

## Fail-closed behavior

Invalid recipient kinds, non-UUID ordinary references, malformed addresses, unsafe in-app paths, missing encryption configuration and persistence failures reject publication. Workflows that publish transactionally roll back and return a retryable dependency failure. Audit-event relays retain the source event and retry materialization without changing the event's intended recipient.

Bounce or complaint suppression is keyed to an HMAC digest of the exact address. Suppression stops future email to that address but preserves in-app history. It does not substitute an address. Manual clearance requires an operator procedure, evidence that the exact account destination is valid, and a recorded reason; no public clearance API exists.

## Privacy verification

Authorization tests must prove that Root, Owner and Workforce inbox endpoints cannot choose another recipient; notification IDs are scoped again during read mutations. Storage tests must prove plaintext addresses/tokens are absent. Routing tests must decrypt controlled test deliveries and compare them to the exact expected account, including a Root identity row whose email deliberately differs from the fixed Root destination.
