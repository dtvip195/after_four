require "digest"
require "json"
require "securerandom"

class OrderingAuditAdapter
  include Orders::Application::Ports::AuditLog

  def initialize(
    registration_registry: Platform::AuditEvidence::Infrastructure::PosOrderRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid },
    legacy_audit_log: Orders::Infrastructure::Adapters::ActiveRecordAuditLog.new
  )
    @registration_registry = registration_registry
    @identifier_source = identifier_source
    @legacy_audit_log = legacy_audit_log
  end

  def order_created(transaction:, order:, authorization:, now:)
    append(
      transaction: transaction,
      producer_operation: :order_created,
      operation: "draft_create",
      order: order,
      authorization: authorization,
      idempotency_key: order.creation_idempotency_key,
      before_state: nil,
      after_state: Orders::Application::OrderEvidence.order_state(order),
      now: now
    )
  end

  def order_confirmed(transaction:, order:, authorization:, before_state:, now:)
    append(
      transaction: transaction,
      producer_operation: :order_confirmed,
      operation: "confirm",
      order: order,
      authorization: authorization,
      idempotency_key: order.confirmation_idempotency_key,
      before_state: before_state,
      after_state: Orders::Application::OrderEvidence.order_state(order),
      now: now
    )
  end

  def order_item_added(transaction:, order:, item:, authorization:, idempotency_key:, now:)
    append(
      transaction: transaction,
      producer_operation: :order_item_added,
      operation: "item_add",
      order: order,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: nil,
      after_state: Orders::Application::OrderEvidence.item_state(item),
      now: now
    )
  end

  def order_item_quantity_changed(
    transaction:, order:, item:, authorization:, idempotency_key:, before_state:, now:
  )
    append(
      transaction: transaction,
      producer_operation: :order_item_quantity_changed,
      operation: "item_update",
      order: order,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: before_state,
      after_state: Orders::Application::OrderEvidence.item_state(item),
      now: now
    )
  end

  def order_item_removed(transaction:, order:, item:, authorization:, idempotency_key:, now:)
    append(
      transaction: transaction,
      producer_operation: :order_item_removed,
      operation: "item_remove",
      order: order,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: Orders::Application::OrderEvidence.item_state(item),
      after_state: nil,
      now: now
    )
  end

  def order_draft_repriced(transaction:, order:, acceptances:, authorization:, idempotency_key:, now:)
    before_state, after_state = Orders::Application::OrderEvidence.repricing_states(acceptances)
    append(
      transaction: transaction,
      producer_operation: :order_draft_repriced,
      operation: "draft_reprice",
      order: order,
      authorization: authorization,
      idempotency_key: idempotency_key,
      before_state: before_state,
      after_state: after_state,
      now: now
    )
  end

  def order_held(order:, actor_id:, reason:, now:)
    legacy_audit_log.order_held(order: order, actor_id: actor_id, reason: reason, now: now)
  end

  def order_expired(order:, now:)
    legacy_audit_log.order_expired(order: order, now: now)
  end

  private

  attr_reader :registration_registry, :identifier_source, :legacy_audit_log

  def append(
    transaction:, producer_operation:, operation:, order:, authorization:, idempotency_key:,
    before_state:, after_state:, now:
  )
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
          stable_attempt_key: stable_attempt_key(operation, order.id.to_s, idempotency_key),
          occurred_at: now,
          target_type: "orders.order",
          target_id: order.id.to_s,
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

  def stable_attempt_key(operation, order_id, client_key)
    "orders/#{operation}/#{order_id}/#{Digest::SHA256.hexdigest(client_key)}"
  end

  def canonical_json(state)
    JSON.generate(canonical_value(state))
  end

  def canonical_value(value)
    case value
    when Hash
      value.keys.sort.to_h { |key| [ key, canonical_value(value.fetch(key)) ] }
    when Array
      value.map { |item| canonical_value(item) }
    else
      value
    end
  end
end
