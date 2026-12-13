# AFTER FOUR — Stage E Delegated Owner Decisions

**Document status:** ACTIVE
**Decision date:** 2026-12-14 (Asia/Tokyo)
**Authority:** Owner-delegated Stage E product, business-policy, and technical authority
**Decision classification:** `DELEGATED_OWNER_DECISION_APPROVED`
**Scope:** Stage E — Growth & Platform Maturity only

This register records decisions made under the Owner's explicit Stage E delegation. It does not
fabricate an Owner signature or claim that the Owner personally reviewed each decision. Existing
Owner-confirmed policies remain superior. In particular, the Customer policies in the canonical
[Owner Decision Baseline](after_four_owner_decision_baseline.md) prohibit automatic Profile merge,
history transfer, phone reassignment, and value transfer.

The identifiers below are local Stage E decision references. They are not canonical `ODB-*`
allocations.

## E-DD-01 — Customer identity and guest checkout

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Fast café checkout must not depend on account creation.
- **Selected policy:** Customer, User, and Employee remain separate identities. An Order may remain
  a guest Order or may be explicitly associated with one active Customer by an authorized operator.
  No phone or payment field implies identity.
- **Alternatives considered:** Mandatory registration; treating Customer as User; automatic matching.
- **Rationale:** Optional identification preserves throughput and the existing anonymous-Order rule.
- **Risk:** Operators may associate the wrong Customer; the command is therefore scoped, audited,
  optimistic-lock protected, and limited to mutable Orders.
- **Implementation consequences:** Customers owns Profile identity; Orders owns the association and
  commercial history. Existing guest behavior remains valid.
- **Acceptance criteria:** Guest checkout works; explicit association works; no inferred association;
  historical snapshots are not rewritten.

## E-DD-02 — Customer profile and privacy boundary

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Useful service data must be balanced against Vietnamese personal-data risk.
- **Selected policy:** Store only display name, canonical Vietnamese mobile, optional email, language,
  verification state, lifecycle, and retention-review date. Encrypt the profile payload; retain only
  keyed digests and last four digits for lookup. Do not store payment credentials.
- **Alternatives considered:** Plaintext columns; a full CRM demographic profile; User-backed profiles.
- **Rationale:** The selected shape supports service and duplicate prevention with less exposure.
- **Risk:** Encryption-key loss makes data unavailable; digest-key compromise weakens lookup privacy.
- **Implementation consequences:** Keys are runtime secrets, logs and URLs exclude PII, Profile reads
  create append-only field-set access evidence, and Production enablement requires key operations.
- **Acceptance criteria:** Encrypted-at-rest payload, purpose-bound access evidence, redacted API
  errors, and cross-Organization denial.

## E-DD-03 — Consent and communications

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** A purchase is not consent for marketing.
- **Selected policy:** Record an append-only grant/withdrawal event per purpose (`service_contact`,
  `marketing_sms`, `marketing_email`, `marketing_call`) with notice version, collection context,
  actor, Branch, time, and idempotency key. Marketing is opt-in and the latest event controls use.
- **Alternatives considered:** One boolean; implicit consent at purchase; opt-out-only marketing.
- **Rationale:** Purpose-specific evidence is understandable and auditable.
- **Risk:** Legal basis and notice wording need qualified Vietnamese legal review.
- **Implementation consequences:** No marketing send workflow is enabled by Stage E.
- **Acceptance criteria:** Grant and withdrawal are immutable and replay-safe; purchase does not create
  a marketing grant.

## E-DD-04 — Duplicate identity, correction, and merge boundary

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Duplicate Profiles corrupt history and rewards, but an automatic merge would
  violate existing Owner policy.
- **Selected policy:** One current or formerly restricted canonical mobile per Organization. Reject
  duplicate registration under concurrency. Permit controlled, step-up-protected Profile correction.
  Material conflicts use a durable privacy/review case. Do **not** merge Profiles, reassign a claimed
  number, rewrite Orders, or transfer Loyalty value.
- **Alternatives considered:** Name matching; email matching; automatic merge; destructive consolidation.
- **Rationale:** This implements `SDP-CUST-04`, `05`, `12A`, `13`, `18`, and `21` without inventing
  identity proof.
- **Risk:** Legitimate shared-phone and carrier-reassignment cases require manual review.
- **Implementation consequences:** Phone admission is transactionally locked and historically
  restricted. A future merge or former-phone release needs separate Owner policy.
- **Acceptance criteria:** Concurrent duplicate attempts yield one Profile; correction preserves all
  transaction references; no merge endpoint exists.

## E-DD-05 — Privacy rights, retention, and anonymization

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Access, correction, and anonymization requests require verification and evidence.
- **Selected policy:** Use durable replay-safe cases with a two-working-day initial-response target,
  15-day action target, or 20 days for anonymization. Approval requires verified requester status and
  action-bound step-up. Anonymization replaces ordinary PII, terminally anonymizes the Profile,
  restricts its phone admission, and freezes Loyalty while retaining financial/audit history.
- **Alternatives considered:** Immediate deletion; inactivity-triggered purge; operator-only notes.
- **Rationale:** Controlled handling preserves financial evidence and minimizes ordinary PII.
- **Risk:** Exact legal basis, retention periods, notices, cross-border processing, and incident duties
  need qualified Vietnamese counsel.
- **Implementation consequences:** Annual retention review is a review date, not an automatic purge.
- **Acceptance criteria:** No anonymization without approved verified case; no recovery to active;
  Orders, Payments, Refunds, ledger, and audit evidence remain intact.

## E-DD-06 — Loyalty earning

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** The first program must be simple enough to explain at a counter.
- **Selected policy:** Award one point per complete 10,000 VND of authoritative net successful paid
  amount. Ignore remainders. Failed, unpaid, and cancelled transactions earn zero.
- **Alternatives considered:** Spend tiers; product-specific rules; pre-payment earning; promotions.
- **Rationale:** A single deterministic formula is easy to reconcile.
- **Risk:** Payment event replay could duplicate value.
- **Implementation consequences:** Payment completion calls a Loyalty port; source and idempotency
  uniqueness plus an account transaction serialize concurrent delivery.
- **Acceptance criteria:** 125,000 VND earns 12 points exactly once and is Branch-attributed.

## E-DD-07 — Loyalty redemption

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Rewards must be visible in the authoritative Order total.
- **Selected policy:** One point equals 1,000 VND; minimum redemption is 10 points; at least 1,000 VND
  remains payable; requested points above the usable amount are deterministically capped to that amount.
  Redemption is available only for the associated active Customer and a mutable Order.
- **Alternatives considered:** Hidden Payment discount; cash-equivalent payout; fractional points;
  multiple redemptions per Order.
- **Rationale:** The Order records gross total, Loyalty reduction, and payable total atomically.
- **Risk:** Timeout/retry and concurrent balance changes could double-spend points.
- **Implementation consequences:** Account/Order locks, one redemption per Order, version checks, and
  idempotency make the command replay-safe.
- **Acceptance criteria:** Sufficient balance succeeds once; insufficient balance fails closed; Order
  arithmetic and ledger remain equal.

## E-DD-08 — Refund reversal and negative balances

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Refunds must reverse previously earned value without deleting evidence.
- **Selected policy:** After a successful Refund, reverse the proportional cumulative share of points
  originally earned for that Payment. Each Refund creates at most one linked reversal. A reversal may
  make the balance negative when points were already redeemed; ordinary redemption remains blocked.
- **Alternatives considered:** Delete earning; cap reversal at available balance; forgive used points.
- **Rationale:** Proportional append-only reversal matches net paid value and exposes the liability.
- **Risk:** Partial-refund rounding must remain deterministic.
- **Implementation consequences:** Payment invokes Loyalty only after Refund execution succeeds; the
  original earning and all reversals remain immutable.
- **Acceptance criteria:** Full/partial replay cannot over-reverse; prior redemption is not rewritten.

## E-DD-09 — Expiry, tiers, and membership status

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** The initial café does not need expiry batches or tier operations.
- **Selected policy:** Points do not expire; there are no tiers. Account state is `active` or `frozen`.
- **Alternatives considered:** 6/12-month expiry; silver/gold tiers; inactive-member forfeiture.
- **Rationale:** Preserves the existing no-expiry decision and avoids unnecessary liability complexity.
- **Risk:** Outstanding points liability can grow and must be reported.
- **Implementation consequences:** Owner growth overview reports outstanding points.
- **Acceptance criteria:** No scheduled expiry, silent forfeiture, or tier-derived entitlement exists.

## E-DD-10 — Manual Loyalty adjustment authority

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Corrections are needed but direct balance editing invites abuse.
- **Selected policy:** Manager or Owner may request a reasoned adjustment; a different active Owner must
  approve positive or negative posting with action-bound step-up. The requester cannot self-approve.
- **Alternatives considered:** Direct Staff editing; Manager self-approval; no correction path.
- **Rationale:** Two-person control is proportionate for manual value changes.
- **Risk:** A single-Owner Brand cannot approve its own request; another authorized requester can submit,
  or the case remains pending rather than bypassing separation.
- **Implementation consequences:** Requests are optimistic-lock and idempotency protected; only approval
  appends ledger value.
- **Acceptance criteria:** Unauthorized/self approval fails; rejection posts no ledger entry.

## E-DD-11 — Named integrations

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Stage E must improve real integration maturity without building a speculative hub.
- **Selected policy:** Reuse the named Resend email adapter, durable delivery ledger, verified webhook,
  retry/recovery, suppression, and health projection already present. Customer SMS, e-invoice, and
  accounting export remain explicitly gated until a named provider/consumer and required review exist.
- **Alternatives considered:** Generic webhook platform; placeholder adapters; multiple new providers.
- **Rationale:** Resend is the only integrated named provider with a current business consumer.
- **Risk:** Provider domain, credentials, privacy terms, and delivery operations are external dependencies.
- **Implementation consequences:** Owner UI reports safe configuration-presence booleans and operational
  counts only; it cannot expose secrets or falsely mark delivery successful.
- **Acceptance criteria:** Missing configuration fails closed; provider outcomes are deduplicated and
  visible; gated integrations cannot execute.

## E-DD-12 — Provider trust and failure handling

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** External acceptance is not business completion.
- **Selected policy:** Authenticate Resend webhooks, keep provider IDs unique, redact secrets, lease
  delivery work, retry bounded transient failures, and surface overdue/stale/orphaned/suppressed state.
- **Alternatives considered:** Fire-and-forget HTTP; treating HTTP 2xx as final delivery; inline sends
  inside business transactions.
- **Rationale:** Durable evidence handles timeouts and unknown outcomes without duplicate sends.
- **Risk:** An unavailable provider or stale webhook leaves a visible pending/failed state.
- **Implementation consequences:** No irreversible provider work runs inside the originating database
  transaction.
- **Acceptance criteria:** Replay does not duplicate evidence; invalid signatures fail; timeout/retry is
  recoverable; only provider-confirmed state is reported as delivered.

## E-DD-13 — Shared and Branch-local data

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** A second Branch needs local operations without duplicating Brand identity.
- **Selected policy:** Customer and Loyalty are Organization-wide and Brand-bound; Catalog identity and
  published prices remain Brand-authoritative; Branch assortment/menu, availability, workforce access,
  cash, inventory, operational settings, and transaction attribution remain Branch-local.
- **Alternatives considered:** Fully isolated Branch copies; globally shared operational state.
- **Rationale:** Reuses existing authority and preserves local accountability.
- **Risk:** Cross-Branch views can leak data if authorization omits Organization/Branch scope.
- **Implementation consequences:** Every command validates trusted scope; reports aggregate only the
  authorized Brand's Organizations and Branches.
- **Acceptance criteria:** One Branch cannot mutate another; Owners see Brand-wide summaries; Managers
  and Staff retain Branch restrictions.

## E-DD-14 — Branch onboarding and activation

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** A newly created Branch must not appear operationally ready by default.
- **Selected policy:** Owner-created Branches start `suspended` with a versioned onboarding profile.
  Activation requires valid operating settings, a real active Branch Manager assignment, published
  menu, and local assortment. A Manager invitation may be issued to that suspended onboarding Branch;
  Staff invitations still require an active Branch. Legacy Branches receive no fabricated checklist.
- **Alternatives considered:** Immediate activation; placeholder Manager; synthetic migration history.
- **Rationale:** Prerequisites are verifiable facts and avoid launch falsehoods.
- **Risk:** Cross-context prerequisite checks can become stale; activation rechecks under lock.
- **Implementation consequences:** Configure/activate/suspend are Owner step-up commands with audit events.
- **Acceptance criteria:** Missing prerequisite blocks activation; suspension removes operational status;
  Manager onboarding does not open Staff access.

## E-DD-15 — Brand-level Customer and cross-Branch Loyalty

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Customers expect one balance across cafés in the same operating organization.
- **Selected policy:** One Customer and one Loyalty Account per Organization-bound Profile; points may be
  earned at one authorized Branch and redeemed at another, with every ledger entry retaining Branch
  attribution. Purchase-history visibility remains scoped to the requesting Branch except Owner-level
  Brand administration summaries.
- **Alternatives considered:** Branch-local accounts; cross-Brand account; duplicated balances.
- **Rationale:** Shared value improves usability without crossing Brand or Organization privacy boundaries.
- **Risk:** Incorrect scoping could reveal another Branch's purchase details.
- **Implementation consequences:** Customer lookup uses Organization scope, history uses Branch scope,
  and ledger/reporting retains both Organization and Branch identifiers.
- **Acceptance criteria:** Shared balance has no duplicate earning; unauthorized history stays hidden;
  cross-Brand access fails closed.

## E-DD-16 — Multi-Branch reporting

- **Status:** `DELEGATED_OWNER_DECISION_APPROVED`
- **Business context:** Owners need comparison without an invented enterprise warehouse.
- **Selected policy:** Provide per-Branch and Brand-total Customer creation, Orders, gross sales, Loyalty
  redemption, successful paid amount, Refunds, open privacy cases, and outstanding points using existing
  authoritative records. Do not fabricate costs, targets, or unavailable Stage D evidence.
- **Alternatives considered:** Snapshot fact duplication; generic BI platform; synthetic cost estimates.
- **Rationale:** A read projection over authoritative context contracts is sufficient for the initial and
  plausible second Branch.
- **Risk:** Large future datasets may need materialization; this is not a hundreds-of-Branches SLA.
- **Implementation consequences:** Reporting owns the projection behind an Application port; Owner
  administration consumes the use case rather than another context's persistence models.
- **Acceptance criteria:** Two-Branch fixture attributes every measure correctly and totals reconcile.

## Legal and operational prerequisite

Technical implementation is not a legal-compliance certification. Before Production processing of
Customer PII or marketing, obtain qualified Vietnamese legal review of Law 91/2025/QH15, Decree
356/2025/NĐ-CP, applicable consumer/advertising rules, notices, lawful bases, processor/cross-border
assessment, retention schedule, incident procedure, and the transition to Law 27/2026/QH15. See the
[Stage E Vietnam privacy research](../research/after_four_stage_e_vietnam_privacy_legal_research_2026_12_13.md).
