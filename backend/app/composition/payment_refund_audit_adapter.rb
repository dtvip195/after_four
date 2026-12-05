require "digest"
require "json"
require "securerandom"

class PaymentRefundAuditAdapter
  include Payments::Application::Ports::RefundAuditLog

  def initialize(
    registration_registry:
      Platform::AuditEvidence::Infrastructure::PosPaymentRefundRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid }
  )
    @registration_registry = registration_registry
    @identifier_source = identifier_source
  end

  def refund_requested(transaction:, refund:, authorization:, idempotency_key:, now:)
    append(
      transaction: transaction,
      producer_operation: :refund_requested,
      operation: "refund_requested",
      refund: refund,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: nil,
      attempt: nil,
      now: now
    )
  end

  def refund_approved(
    transaction:, refund:, authorization:, idempotency_key:, before_state:, now:
  )
    append(
      transaction: transaction,
      producer_operation: :refund_approved,
      operation: "refund_approved",
      refund: refund,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: before_state,
      attempt: nil,
      now: now
    )
  end

  def execution_recorded(
    transaction:, refund:, authorization:, idempotency_key:, before_state:, attempt:, now:
  )
    operation = "execution_#{attempt.outcome}"
    append(
      transaction: transaction,
      producer_operation: operation.to_sym,
      operation: operation,
      refund: refund,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: before_state,
      attempt: attempt,
      now: now
    )
  end

  private

  attr_reader :registration_registry, :identifier_source

  def append(
    transaction:, producer_operation:, operation:, refund:, authorization:, idempotency_key:,
    before_state:, attempt:, now:
  )
    before_json = canonical_json(before_state)
    after_json = canonical_json(refund_state(refund))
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
          stable_attempt_key: stable_attempt_key(operation, refund.id, idempotency_key),
          occurred_at: now,
          target_type: "payments.refund",
          target_id: refund.id,
          correlation_id: authorization.correlation_id,
          causation_id: nil,
          outcome: "succeeded",
          metadata: metadata(
            operation: operation,
            refund: refund,
            authorization: authorization,
            attempt: attempt,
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

  def metadata(operation:, refund:, authorization:, attempt:, before_json:, after_json:)
    {
      "operation" => operation,
      "branch_reference" => authorization.branch_id,
      "capability" => authorization.capability,
      "authority_kind" => authorization.authority_kind.to_s,
      "role_assignment_reference" => authorization.role_assignment_reference,
      "employee_reference" => authorization.employee_reference || "none",
      "assurance_reference" => authorization.assurance_reference || "none",
      "authorization_reference" => authorization.correlation_id,
      "order_reference" => refund.order_id,
      "payment_reference" => refund.payment_id,
      "refund_reference" => refund.id,
      "amount" => refund.amount,
      "currency_code" => refund.currency_code,
      "refund_method" => refund.refund_method,
      "execution_attempt_reference" => attempt&.id || "none",
      "evidence_digest" => attempt&.evidence_digest || "none",
      "external_reference_digest" => attempt&.external_reference_digest || "none",
      "failure_code" => attempt&.failure_code || "none",
      "before_state" => before_json,
      "before_state_digest" => Digest::SHA256.hexdigest(before_json),
      "after_state" => after_json,
      "after_state_digest" => Digest::SHA256.hexdigest(after_json)
    }
  end

  def refund_state(refund)
    {
      "status" => refund.status,
      "amount" => refund.amount,
      "currency_code" => refund.currency_code,
      "refund_method" => refund.refund_method,
      "latest_failure_code" => refund.latest_failure_code
    }
  end

  def canonical_json(value)
    JSON.generate(canonical_value(value))
  end

  def canonical_value(value)
    return value.keys.sort.to_h { |key| [ key, canonical_value(value.fetch(key)) ] } if value.is_a?(Hash)
    return value.map { |item| canonical_value(item) } if value.is_a?(Array)

    value
  end

  def stable_attempt_key(operation, refund_id, client_key)
    "payments/refunds/#{operation}/#{refund_id}/#{Digest::SHA256.hexdigest(client_key)}"
  end
end
