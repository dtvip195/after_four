require "digest"
require "json"
require "securerandom"

class PaymentReconciliationAuditAdapter
  include Payments::Application::Ports::ReconciliationAuditLog

  def initialize(
    registration_registry:
      Platform::AuditEvidence::Infrastructure::PosPaymentReconciliationRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid }
  )
    @registration_registry = registration_registry
    @identifier_source = identifier_source
  end

  def evidence_recorded(transaction:, reconciliation_case:, authorization:, idempotency_key:, now:)
    append(
      transaction: transaction,
      producer_operation: :evidence_recorded,
      operation: "evidence_recorded",
      reconciliation_case: reconciliation_case,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: nil,
      after_state: case_state(reconciliation_case),
      reason_digest: "none",
      now: now
    )
  end

  def case_approved(
    transaction:, reconciliation_case:, authorization:, idempotency_key:, before_state:, now:
  )
    append(
      transaction: transaction,
      producer_operation: :case_approved,
      operation: "case_approved",
      reconciliation_case: reconciliation_case,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: before_state,
      after_state: case_state(reconciliation_case),
      reason_digest: Digest::SHA256.hexdigest("exact-bank-evidence-approved"),
      now: now
    )
  end

  def case_rejected(
    transaction:, reconciliation_case:, authorization:, idempotency_key:, before_state:,
    reason_digest:, now:
  )
    append(
      transaction: transaction,
      producer_operation: :case_rejected,
      operation: "case_rejected",
      reconciliation_case: reconciliation_case,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: before_state,
      after_state: case_state(reconciliation_case),
      reason_digest: reason_digest,
      now: now
    )
  end

  def case_reopened(
    transaction:, reconciliation_case:, authorization:, idempotency_key:, before_state:,
    reason_digest:, now:
  )
    append(
      transaction: transaction,
      producer_operation: :case_reopened,
      operation: "case_reopened",
      reconciliation_case: reconciliation_case,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: before_state,
      after_state: case_state(reconciliation_case),
      reason_digest: reason_digest,
      now: now
    )
  end

  private

  attr_reader :registration_registry, :identifier_source

  def append(
    transaction:, producer_operation:, operation:, reconciliation_case:, authorization:,
    idempotency_key:, before_state:, after_state:, reason_digest:, now:
  )
    evidence = reconciliation_case.evidence
    before_json = canonical_json(before_state)
    after_json = canonical_json(after_state)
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
          stable_attempt_key: stable_attempt_key(operation, reconciliation_case.id, idempotency_key),
          occurred_at: now,
          target_type: "payments.reconciliation_case",
          target_id: reconciliation_case.id,
          correlation_id: authorization.correlation_id,
          causation_id: nil,
          outcome: "succeeded",
          metadata: {
            "operation" => operation,
            "branch_reference" => authorization.branch_id,
            "capability" => authorization.capability,
            "authority_kind" => authorization.authority_kind.to_s,
            "role_assignment_reference" => authorization.role_assignment_reference,
            "employee_reference" => authorization.employee_reference || "none",
            "assurance_reference" => authorization.assurance_reference || "none",
            "authorization_reference" => authorization.correlation_id,
            "order_reference" => reconciliation_case.order_id,
            "payment_reference" => reconciliation_case.payment_id,
            "reconciliation_case_reference" => reconciliation_case.id,
            "evidence_reference" => evidence.id,
            "source_type" => evidence.source_type,
            "classification" => reconciliation_case.classification,
            "amount" => evidence.amount,
            "currency_code" => evidence.currency_code,
            "external_reference_digest" => evidence.external_reference_digest,
            "reason_digest" => reason_digest,
            "before_state" => before_json,
            "before_state_digest" => Digest::SHA256.hexdigest(before_json),
            "after_state" => after_json,
            "after_state_digest" => Digest::SHA256.hexdigest(after_json)
          }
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

  def case_state(reconciliation_case)
    {
      "status" => reconciliation_case.status,
      "classification" => reconciliation_case.classification,
      "evidence_id" => reconciliation_case.evidence.id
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

  def stable_attempt_key(operation, case_id, client_key)
    "payments/reconciliation/#{operation}/#{case_id}/#{Digest::SHA256.hexdigest(client_key)}"
  end
end
