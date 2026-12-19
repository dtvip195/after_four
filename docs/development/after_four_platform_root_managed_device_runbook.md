# AFTER FOUR Platform Root Managed-Device Runbook

**Document status:** ACTIVE

**Operational state:** Required production prerequisite for Platform Root ingress

**Scope:** Designated Windows 11 production server, designated MacBook, and future explicitly approved devices

## Security boundary

Platform Root is not exposed through the public application edge. Production Rails accepts a Root request only when all of these conditions hold:

1. the immediate peer belongs to an exact `PRIVATE_ROOT_PROXY_CIDRS` network;
2. the trusted private edge sets the `private-root` ingress plane;
3. the edge supplies a fresh method-and-path-bound proof signed with `PLATFORM_ROOT_INGRESS_SIGNING_KEY`;
4. the proof contains a one-time nonce and an identity digest registered as active; and
5. an existing Root session is bound to the same managed-device record.

The identity supplied to Rails must be a stable identity already verified by the private edge, normally the SHA-256 fingerprint of a client certificate issued by the managed PKI. AFTER FOUR does not invent or infer hardware identity. IP address, User-Agent, hostname, and an unsigned device header are insufficient.

## Deployment prerequisite

The private reverse proxy or equivalent mTLS edge must:

- require a valid client certificate from the managed-device CA;
- reject revoked or expired certificates;
- remove every inbound `X-After-Four-Device-*` and `X-After-Four-Ingress-Plane` header before setting trusted replacements;
- construct the canonical `after-four-root-device-v1` proof using the HTTP method, exact path, verified identity, Unix timestamp, and fresh nonce;
- keep the signing key out of browsers and managed devices;
- reach Rails only over the exact private proxy network; and
- prevent the public edge from reaching Root routes.

`PLATFORM_ROOT_INGRESS_SIGNING_KEY` must contain at least 32 bytes and must match at the private edge and Rails. `PRIVATE_ROOT_PROXY_CIDRS` must contain only the immediate trusted edge network, not the entire LAN.

The repository's baseline `private_root_edge` deliberately clears all browser-supplied
`X-After-Four-Device-*` headers and does not synthesize a proof. Root API requests therefore
remain fail-closed with a generic 404 until the separately approved mTLS signer is deployed on
the private upstream path. Do not weaken the header clearing or copy the signing key into the
browser-facing Nginx container as a shortcut.

Database security provisioning is mandatory after any raw `structure.sql` load. The structure dump contains the binding constraint, while provisioning must reconcile function/table ownership and privileges before Root traffic is enabled.

## Migration and mixed-version cutover

Migration `20261218100000` is forward-only. Before adding the binding constraint it revokes
any still-active Root session whose managed-device reference is null, preserving the
revocation reason `managed_device_binding_required`. This is intentional session invalidation,
not a device enrollment shortcut. The migration must be rehearsed against a populated copy
of the prior schema and the revoked-session count recorded before enabling Root traffic.

After this migration, every application version that can create or restore a Root session must
provide an approved managed-device UUID. An older application path that omits the binding
fails closed and cannot create or hydrate an active session. The exact cutover prerequisites
are: the migration has completed, database-security provisioning has completed, the private
mTLS signer is deployed, each required device is independently approved, and the application
version that passes the binding is serving all Root requests. Keep Root disabled until all
five conditions are verified; do not rely on an old session cookie during a rolling deploy.

## Initial enrollment

Perform the following once for each approved device. Use the verified certificate identity emitted by the private edge; do not place it in tickets or shell history.

1. Confirm the device is the designated Windows 11 production server or designated MacBook and that its client certificate is installed and valid.
2. From an authorized private administrative shell, provide the identity through the process environment and register a pending record:

   ```bash
   PLATFORM_ROOT_DEVICE_IDENTITY='<verified-edge-identity>' \
   PLATFORM_ROOT_DEVICE_LABEL='<operator-visible-label>' \
   PLATFORM_ROOT_DEVICE_PLATFORM='windows_server|macos' \
   PLATFORM_ROOT_ACTOR_ID='<active-root-identity-uuid>' \
   PLATFORM_ROOT_REGISTRATION_SESSION_ID='<current-root-session-uuid>' \
   bin/rails platform_root:devices:register
   ```

3. Record only the returned managed-device UUID. The database stores a digest, not the raw identity.
4. A separate authorized operator verifies the physical device and certificate fingerprint, then approves the pending UUID:

   ```bash
   PLATFORM_ROOT_MANAGED_DEVICE_ID='<uuid>' \
   PLATFORM_ROOT_APPROVER_ID='<active-root-identity-uuid>' \
   PLATFORM_ROOT_APPROVAL_SESSION_ID='<different-root-session-uuid>' \
   PLATFORM_ROOT_DEVICE_APPROVAL_REASON='<independent verification reference>' \
   bin/rails platform_root:devices:approve
   ```

The application workflow records the registering actor, approving actor, session
references, approval reason, and immutable Platform Administration audit events.
Approval from the same Root session that registered the device is rejected. The
HTTP Platform Administration endpoints (`POST /api/v1/platform/administration/managed-devices`,
`POST .../:id/approval`, and `DELETE .../:id`) use the same workflow and require
the normal Root session, private ingress, CSRF, and step-up controls; direct SQL
or direct Infrastructure record updates are not an enrollment path.

5. Send one Root authentication request through the private edge. Verify that exactly one proof-consumption row is recorded and the new Root session is bound to the approved device UUID.

Future devices follow the same pending → independently verified → active process. Never change a pending row directly in SQL.

## Revocation and lost-device response

Revoke before removing the certificate from the edge allowlist:

```bash
PLATFORM_ROOT_MANAGED_DEVICE_ID='<uuid>' \
PLATFORM_ROOT_ACTOR_ID='<active-root-identity-uuid>' \
PLATFORM_ROOT_DEVICE_REVOCATION_REASON='<operator-approved reason>' \
bin/rails platform_root:devices:revoke
```

The task atomically marks the device revoked and revokes every active Root session bound to it. Then revoke the client certificate at the private edge/PKI and verify that both new ceremonies and old cookies return the generic not-found response. Revocation is not reversible; enroll a replacement identity.

## Recovery, rotation, and audit

- Bootstrap, PIN reset, TOTP recovery, WebAuthn migration, and ordinary authentication all require the same device proof. Recovery credentials do not bypass device policy.
- Rotating the ingress signing key requires a coordinated edge/Rails change. During a mismatch every Root request fails closed. Keep the previous key only for the pre-approved rollback window; there is no dual-key application fallback.
- Review active devices, approval/revocation timestamps, bound Root sessions, and nonce evidence by UUID. Do not export raw request headers or secrets.
- Replayed, stale, forged, public-plane, unregistered, and revoked-device proofs must remain indistinguishable as a generic 404 to the caller.

## Failure decisions

- If mTLS identity or trusted-header stripping is unavailable, do not enable public Root access. Keep Root unavailable until the private-edge prerequisite exists.
- If clock skew exceeds 60 seconds, repair time synchronization; do not widen the acceptance window.
- If the signing key may be exposed, revoke affected sessions, rotate the key at both endpoints, review proof evidence, and follow the security incident runbook.
