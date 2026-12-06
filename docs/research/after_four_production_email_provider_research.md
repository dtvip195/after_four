# AFTER FOUR Production Email Provider Research and Technical Decision

**Document status:** ACTIVE  
**Selection state:** Selected for implementation; external activation not performed  
**Document ID:** `AF-PLATFORM-EMAIL-PROVIDER-001`  
**Research date:** 2026-12-06  
**Decision owner:** Technical selection under the Platform Administration Production Readiness authorization  
**Selected provider:** Resend Email API through the official `resend` Ruby/Rails SDK  

## 1. Decision

Select **Resend** for AFTER FOUR transactional email and delivery-event webhooks. Integrate the provider behind an AFTER FOUR-owned delivery port, with PostgreSQL transactional outbox records as the durable authority and Solid Queue as the dispatcher. Use the provider's HTTP API rather than SMTP so every send carries a stable provider idempotency key and returns a provider message identifier. Render responsive HTML and plain-text alternatives with Rails Action Mailer, but resolve recipients and authorize events before rendering or dispatch.

Use the official `resend` gem with the compatible constraint `~> 1.19`. Bundler resolved **1.22.0** with `httparty` 0.25.1 (plus its small CSV and XML dependencies) on 2026-12-06. The gem requires Ruby 3.2 or newer and is MIT-licensed. That is compatible with this repository's Ruby 3.4.13 and Rails 8.1.4.1 baseline. [RubyGems release history](https://rubygems.org/gems/resend/versions), [official gemspec](https://github.com/resend/resend-ruby/blob/main/resend.gemspec)

This selection is a technical decision, not permission to create an account, buy a plan, modify DNS, or deliver production email. Those actions remain external activation steps.

## 2. Repository requirements and current baseline

The repository already includes Action Mailer through Rails 8.1.4.1, Solid Queue 1.7.2 as the production Active Job adapter, PostgreSQL, and structured production logging. It has no application mailers, provider dependency, production mail delivery configuration, provider webhook, delivery-status model, or approved sending domain. The only configured sender is Devise's development-safe `no-reply@invalid.after-four.local` default.

The provider must therefore support:

- Rails-compatible multipart transactional email;
- stable API-side idempotency in addition to the local outbox's uniqueness controls;
- delivery, delay, bounce, complaint, and failure events;
- cryptographically verified webhooks and replay protection;
- suppression and delivery-status handling;
- safe sandbox/local testing without pretending production delivery occurred;
- domain authentication with SPF, DKIM, and DMARC;
- a low operational and dependency burden appropriate to an internal chain-first cafe platform; and
- independent server-side recipient resolution, including the fixed Platform Root destination `dat.tlt.1208@gmail.com` and exact account addresses for every non-Root recipient.

## 3. Provider comparison

| Provider | Rails/API fit | Idempotency | Webhook security and events | Operational/cost fit | Decision |
|---|---|---|---|---|---|
| **Resend** | Official Ruby/Rails SDK supports Action Mailer and direct API use. Its Action Mailer adapter explicitly accepts an `idempotency_key` option. [Rails guide](https://resend.com/rails), [adapter source](https://github.com/resend/resend-ruby/blob/main/lib/resend/mailer.rb) | Native send idempotency keys are retained for 24 hours and duplicate matching requests return the same email ID. [Idempotency documentation](https://resend.com/docs/dashboard/emails/idempotency-keys) | Signed Svix-compatible requests use ID, timestamp, and HMAC-SHA256 signature headers. The Ruby SDK verifies the raw body, uses constant-time comparison, and rejects timestamps outside a five-minute tolerance. Webhooks support automatic retry/backoff and manual replay. [webhook management](https://resend.com/changelog/managing-webhooks-via-api), [Ruby verifier source](https://github.com/resend/resend-ruby/blob/main/lib/resend/webhooks.rb), [webhook reliability](https://resend.com/features/webhooks) | Free tier supports 3,000 monthly/100 daily messages; Pro is listed at $20/month for 50,000, with signed webhooks, SPF/DKIM/DMARC, suppressions, and bounce details. [pricing](https://resend.com/pricing) | **Selected.** Best combination of application idempotency, signed webhook handling, Rails fit, and modest operations. |
| **Amazon SES** | Rails can use the SES SMTP interface without another delivery gem, or an AWS SDK API integration. SMTP credentials are regional IAM-derived credentials. [SES SMTP](https://docs.aws.amazon.com/ses/latest/dg/send-email-smtp.html) | The documented send path does not expose a provider idempotency key equivalent; local outbox/delivery reconciliation would carry the full duplicate-send risk boundary. | SES publishes sending events to SNS or other AWS destinations. HTTP consumption requires SNS signature and certificate validation plus exact Topic ARN checks. [SNS signature verification](https://docs.aws.amazon.com/sns/latest/dg/sns-verify-signature-of-message.html), [SES event publishing](https://docs.aws.amazon.com/ses/latest/dg/monitor-using-event-publishing.html) | Strong scale and AWS controls, but requires SES identities, regional sandbox exit, IAM, configuration sets, SNS, and monitoring. Current Essentials pricing starts at $0.16/1,000 messages. [sandbox/production access](https://docs.aws.amazon.com/ses/latest/dg/request-production-access.html), [pricing](https://aws.amazon.com/ses/pricing/) | Not selected for the initial deployment. It is cheaper at volume but operationally disproportionate here and lacks the selected provider's send-idempotency primitive. |
| **Postmark** | Mature official `postmark-rails` Action Mailer integration and REST/SMTP support. [official libraries](https://postmarkapp.com/developer/integration/official-libraries) | No documented native send idempotency key; application uniqueness must absorb retries. | Delivery, bounce, complaint, and other webhooks have bounded retries and stable trace/message identifiers, but Postmark explicitly does **not** sign webhooks; it recommends Basic Authentication plus IP allowlisting. [webhook security/retries](https://postmarkapp.com/developer/webhooks/webhooks-overview) | Strong transactional-email focus. Free testing is 100/month; Basic begins at $15/month for 10,000 and 45-day retention. [pricing](https://postmarkapp.com/pricing) | Not selected. Unsigned provider webhooks are a material disadvantage for a security-sensitive control plane. |
| **Twilio SendGrid** | Official `sendgrid-ruby` API library, REST API, and SMTP. [Ruby quickstart](https://www.twilio.com/docs/sendgrid/for-developers/sending-email/quickstart-ruby) | The current Mail Send API does not document an idempotency-key facility, so local uniqueness remains the only send guard. [Mail Send API](https://www.twilio.com/docs/sendgrid/api-reference/mail-send/mail-send) | Event webhooks support ECDSA signatures and OAuth 2.0, with delivery/bounce/complaint events. [webhook security](https://www.twilio.com/docs/sendgrid/for-developers/tracking-events/getting-started-event-webhook-security-features), [event reference](https://www.twilio.com/docs/sendgrid/for-developers/tracking-events/event) | Mature and capable, but its 60-day free trial ends; Essentials begins at $19.95/month for 50,000–100,000 messages. [pricing](https://www.twilio.com/en-us/products/email-api/pricing) | Viable fallback, but Resend has the more useful native send-idempotency boundary and simpler low-volume operating model. |

No additional provider presented a sufficiently material advantage to justify expanding the dependency and operational review. The four evaluated services cover the low-operations developer API, transaction-specialist, hyperscale cloud, and mature high-volume platform alternatives.

## 4. Selected integration architecture

### 4.1 Provider boundary

Keep provider details in Infrastructure behind an outbound email-delivery port owned by the notification/application capability. Domain and Application code emit purpose-specific notification intents; they do not call Resend, Action Mailer, or Active Job directly.

The adapter must:

1. Render a pre-authorized event with Rails Action Mailer into HTML and plain text.
2. Use an immutable outbox delivery UUID as the Resend `idempotency_key`.
3. Submit through the official SDK and persist the returned provider email ID.
4. Treat accepted submission as `submitted`, not `delivered`.
5. Classify validation/authentication failures as terminal configuration or payload failures and timeouts, rate limits, and provider/server failures as retryable within bounded policy.
6. Never log the API key, invitation/recovery token, complete private email body, or webhook signing secret.

The SDK's Action Mailer adapter passes an `options[:idempotency_key]` value to the send API, and the HTTP client adds it as the `Idempotency-Key` header. [Action Mailer adapter source](https://github.com/resend/resend-ruby/blob/main/lib/resend/mailer.rb), [request source](https://github.com/resend/resend-ruby/blob/main/lib/resend/request.rb)

Provider idempotency is only a 24-hour supplementary guard. PostgreSQL must keep a permanent unique event/delivery key so a job replay outside that window cannot create a second logical delivery.

### 4.2 Durable processing

Create notification intent and email outbox rows in the same PostgreSQL transaction as the business/security event. Dispatch with Solid Queue only after commit. Lock and claim due rows, use bounded exponential backoff with jitter, cap attempts, and move exhausted rows to an operator-visible terminal state. The job payload should contain only the outbox UUID; it should re-read recipient and content from the authoritative record.

Do not rely on `deliver_later` alone as the durable business boundary. Active Job provides execution, while the outbox preserves the exact intended recipient, event version, idempotency key, attempts, provider ID, and terminal outcome for audit and recovery.

### 4.3 Webhooks

Expose one provider-specific HTTPS endpoint. Verify the raw request body before JSON parsing using `svix-id`, `svix-timestamp`, `svix-signature`, and a separately stored `RESEND_WEBHOOK_SIGNING_SECRET`. The selected SDK uses HMAC-SHA256, constant-time comparison, and a five-minute timestamp tolerance. [Ruby webhook verifier](https://github.com/resend/resend-ruby/blob/main/lib/resend/webhooks.rb)

Persist the provider event ID under a unique constraint before applying it. Duplicate automatic retries or manual replays become successful no-ops. Reject missing/invalid/expired signatures. Accept only known event types and known provider message IDs; an authentic but unrelated provider event must not mutate an AFTER FOUR delivery.

Subscribe at minimum to:

- `email.sent` / `email.delivered`;
- `email.delivery_delayed`;
- `email.bounced`;
- `email.complained`; and
- `email.failed`.

Bounce and complaint events suppress further non-emergency delivery to the exact affected address and raise an operator-visible alert. They do not change account ownership, silently redirect mail, or send the message to Platform Root.

### 4.4 Recipient authority

Recipient resolution belongs to the server and must be snapshotted into each delivery:

- every Platform Root event resolves to exactly `dat.tlt.1208@gmail.com` from a Root-specific resolver independent of Brand, Organization, Branch, Owner, or Workforce tables;
- an Owner event resolves from the intended Owner Identity/membership and its recorded address;
- a Manager or Staff event resolves from the exact intended Organization Workforce User Identity/invitation;
- no missing ordinary-user address falls back to the Root address or another user;
- sensitive links carry only existing purpose-bound, expiring, single-use tokens and never reusable recovery material, passwords, sessions, or business data.

Provider tags should use opaque delivery/event identifiers, not email addresses, names, Brand names, or other personal/business data.

## 5. Security, maintenance, and dependency result

The selected gem is maintained, has recent releases, supports the repository's Ruby version, uses the MIT license, and has a small direct dependency surface. Its provider API, webhook management, signing-secret rotation, webhook verification, suppressions, and delivery-status methods allow one dependency to cover the demonstrated integration seam. The webhook API supports signing-secret rotation with a 24-hour overlap for the previous secret, enabling a controlled secret rotation. [SDK webhook source](https://github.com/resend/resend-ruby/blob/main/lib/resend/webhooks.rb)

Adoption still requires the repository's normal `bundle-audit`, dependency lock review, Brakeman, and full test suite after the exact version is added. Provider service trust, data processing, residency, actual deliverability, and contract terms cannot be proven by local code and must be reviewed during external activation. Resend states that it offers SOC 2 Type II, GDPR controls, signed webhooks, MFA, and API-key permissions; these are vendor claims, not an AFTER FOUR audit. [provider feature matrix](https://resend.com/pricing), [security page](https://resend.com/security)

## 6. External activation checklist

The following work cannot be completed from this repository and must remain visibly pending:

1. Create/approve the Resend account and paid plan if production volume requires it.
2. Select an AFTER FOUR-controlled sending subdomain; never send as `gmail.com` merely because the Root recipient is Gmail.
3. Add and verify the provider-issued DKIM and SPF DNS records, a custom return path where applicable, and an AFTER FOUR DMARC policy. Resend lists DKIM, SPF, and DMARC authentication as supported plan features. [pricing/feature matrix](https://resend.com/pricing)
4. Create least-privilege production and non-production API keys separately; store them in the authorized secret manager as `RESEND_API_KEY` and rotate them under incident procedures.
5. Configure the HTTPS webhook and store its signing secret separately as `RESEND_WEBHOOK_SIGNING_SECRET`; test signature rejection, replay, secret rotation, and provider retry/replay.
6. Configure the public application/invitation origin, sender name/address, and reply handling.
7. Send provider sandbox/test messages first, then authorized canary messages to controlled inboxes including the Root destination and separate ordinary-user addresses.
8. Verify SPF, DKIM, DMARC alignment, delivery, bounce, complaint, delay, suppression, and provider outage recovery from actual provider evidence.
9. Configure provider/queue/delivery dashboards and security alerts before enabling production event dispatch.
10. Record account owners, billing authority, DNS authority, secret custodians, incident contacts, data-retention settings, and provider offboarding/export procedures.

Until those steps are executed and evidenced, the correct status is **implemented locally / external activation pending**, not production email verified.

## 7. Rejected implementation approaches

- **Direct provider calls from controllers or domain objects:** loses transactional coupling, retry authority, and DDD boundaries.
- **Plain `deliver_later` without an outbox:** job enqueue and business commit can diverge, and provider acceptance/delivery history is incomplete.
- **SMTP as the primary path:** preserves Action Mailer compatibility but gives up the selected API's idempotency key and structured provider response.
- **Client-supplied recipient addresses:** creates misdelivery and cross-identity disclosure risk.
- **Root-address fallback:** violates the authoritative recipient policy and can disclose another user's private notification.
- **Email as a Root recovery factor:** email is a notification/detection channel only; it must not replace dual offline custody, delay, or WebAuthn replacement-factor requirements.

## 8. Re-evaluation triggers

Re-evaluate the provider if Resend removes signed webhooks or idempotency, cannot meet an approved data-residency/contract requirement, fails an actual deliverability trial, becomes materially unmaintained, or AFTER FOUR adopts AWS infrastructure where SES/SNS operations are already an established capability. A provider change must not alter notification intent IDs, recipient policy, audit history, or user-facing lifecycle semantics.
