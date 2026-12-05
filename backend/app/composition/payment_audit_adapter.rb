require "digest"
require "json"
require "securerandom"

class PaymentAuditAdapter
  include Payments::Application::Ports::AuditLog

  Receipt = Data.define(:id, :organization_event_id)

  def initialize(
    registration_registry: Platform::AuditEvidence::Infrastructure::PosPaymentRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid },
    legacy_audit_log: Payments::Infrastructure::Adapters::ActiveRecordAuditLog.new
  )
    @registration_registry = registration_registry
    @identifier_source = identifier_source
    @legacy_audit_log = legacy_audit_log
  end

  def amount_mismatch(
    transaction:, order:, payment:, attempt:, authorization:, settlement_reference: nil,
    actor_id:, correlation_id: nil, now:
  )
    legacy = legacy_audit_log.amount_mismatch(
      order: order,
      attempt: attempt,
      actor_id: actor_id,
      correlation_id: correlation_id,
      now: now
    )
    canonical = append_if_authorized(
      transaction: transaction,
      producer_operation: :settlement_amount_mismatch,
      operation: "settlement_amount_mismatch",
      order: order,
      payment: payment,
      attempt: attempt,
      dispatch: nil,
      review_case: nil,
      authorization: authorization,
      settlement_reference: settlement_reference,
      outcome: "rejected",
      now: now
    )
    Receipt.new(id: legacy.id, organization_event_id: canonical&.event_id)
  end

  def payment_confirmed(
    transaction:, order:, payment:, attempt:, dispatch:, review_case:, authorization:,
    settlement_reference: nil, actor_id:, correlation_id: nil, now:
  )
    legacy = legacy_audit_log.payment_confirmed(
      order: order,
      attempt: attempt,
      dispatch: dispatch,
      review_case: review_case,
      actor_id: actor_id,
      correlation_id: correlation_id,
      now: now
    )
    canonical = append_if_authorized(
      transaction: transaction,
      producer_operation: producer_operation(attempt, review_case),
      operation: operation(attempt, review_case),
      order: order,
      payment: payment,
      attempt: attempt,
      dispatch: dispatch,
      review_case: review_case,
      authorization: authorization,
      settlement_reference: settlement_reference,
      outcome: "succeeded",
      now: now
    )
    Receipt.new(id: legacy.id, organization_event_id: canonical&.event_id)
  end

  private

  attr_reader :registration_registry, :identifier_source, :legacy_audit_log

  def append_if_authorized(
    transaction:, producer_operation:, operation:, order:, payment:, attempt:, dispatch:,
    review_case:, authorization:, settlement_reference:, outcome:, now:
  )
    return unless Payments::Application::Contracts::SettlementAuthorization.trusted?(authorization)

    before_json = canonical_json(nil)
    after_json = canonical_json(
      "status" => attempt.status,
      "requested_amount" => attempt.requested_amount,
      "confirmed_amount" => attempt.confirmed_amount,
      "currency_code" => attempt.currency_code,
      "failure_code" => attempt.failure_code
    )
    append_use_case(transaction).call(
      request: Platform::AuditEvidence::Application::Contracts::AppendRequest.new(
        organization_reference: Platform::AuditEvidence::Domain::OrganizationReference.new(
          authorization.organization_id
        ),
        actor_evidence: Platform::AuditEvidence::Domain::HumanActorEvidence.new(
          user_id: authorization.actor_id,
          session_id: authorization.session_id
        ),
        producer_operation: producer_operation,
        event_draft: Platform::AuditEvidence::Domain::EventDraft.new(
          stable_attempt_key: stable_attempt_key(operation, attempt.id, attempt.idempotency_key),
          occurred_at: now,
          target_type: "payments.payment_attempt",
          target_id: attempt.id.to_s,
          correlation_id: authorization.correlation_id,
          causation_id: nil,
          outcome: outcome,
          metadata: metadata(
            operation: operation,
            order: order,
            payment: payment,
            attempt: attempt,
            dispatch: dispatch,
            review_case: review_case,
            authorization: authorization,
            settlement_reference: settlement_reference,
            before_json: before_json,
            after_json: after_json
          )
        )
      )
    )
  end

  def append_use_case(transaction)
    Platform::AuditEvidence::Application::Append.new(
      registration_registry: registration_registry,
      appender: Platform::AuditEvidence::Infrastructure::PostgresqlAppender.new(
        connection: transaction.connection,
        transaction: transaction.transaction,
        capability: transaction.capability
      ),
      identifier_source: identifier_source
    )
  end

  def canonical_json(value)
    JSON.generate(canonical_value(value))
  end

  def canonical_value(value)
    return value.keys.sort.to_h { |key| [ key, canonical_value(value.fetch(key)) ] } if value.is_a?(Hash)
    return value.map { |item| canonical_value(item) } if value.is_a?(Array)

    value
  end

  def stable_attempt_key(operation, attempt_id, client_key)
    "payments/#{operation}/#{attempt_id}/#{Digest::SHA256.hexdigest(client_key)}"
  end

  def producer_operation(attempt, review_case)
    return :bank_settlement_confirmed if attempt.method == "bank_transfer"

    review_case ? :settlement_late_success_recorded : :settlement_confirmed
  end

  def operation(attempt, review_case)
    return "bank_settlement_confirmed" if attempt.method == "bank_transfer"

    review_case ? "settlement_late_success_recorded" : "settlement_confirmed"
  end

  def metadata(
    operation:, order:, payment:, attempt:, dispatch:, review_case:, authorization:,
    settlement_reference:, before_json:, after_json:
  )
    values = {
      "operation" => operation,
      "branch_reference" => authorization.branch_id,
      "capability" => authorization.capability,
      "authority_kind" => authorization.authority_kind.to_s,
      "role_assignment_reference" => authorization.role_assignment_reference,
      "employee_reference" => authorization.employee_reference || "none",
      "assurance_reference" => authorization.assurance_reference || "none",
      "authorization_reference" => authorization.correlation_id,
      "order_reference" => order.id.to_s,
      "payment_reference" => payment.id.to_s,
      "payment_attempt_reference" => attempt.id.to_s,
      "method" => attempt.method,
      "amount" => attempt.requested_amount,
      "currency_code" => attempt.currency_code,
      "preparation_dispatch_reference" => dispatch&.id&.to_s || "none",
      "payment_review_case_reference" => review_case&.id&.to_s || "none",
      "before_state" => before_json,
      "before_state_digest" => Digest::SHA256.hexdigest(before_json),
      "after_state" => after_json,
      "after_state_digest" => Digest::SHA256.hexdigest(after_json)
    }
    values["reconciliation_case_reference"] = settlement_reference if
      attempt.method == "bank_transfer"
    values
  end
end
