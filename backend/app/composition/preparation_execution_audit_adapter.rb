require "digest"
require "securerandom"

class PreparationExecutionAuditAdapter
  include Preparation::Application::Ports::ExecutionAuditLog

  Registrations = Platform::AuditEvidence::Infrastructure::PreparationTicketRegistrations
  OPERATIONS = {
    item_started: "item_start",
    item_completed: "item_complete",
    ticket_completed: "ticket_complete"
  }.freeze

  def initialize(
    registration_registry: Platform::AuditEvidence::Infrastructure::PreparationTicketRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid }
  )
    @registration_registry = registration_registry
    @identifier_source = identifier_source
  end

  OPERATIONS.each_key do |event|
    define_method(event) do |**attributes|
      append(producer_operation: event, **attributes)
    end
  end

  private

  attr_reader :registration_registry, :identifier_source

  def append(
    producer_operation:, transaction:, ticket:, item_id:, authorization:, idempotency_key:,
    before_state:, after_state:, now:
  )
    operation = OPERATIONS.fetch(producer_operation)
    before_json = Preparation::Application::PreparationExecutionEvidence.canonical_json(before_state)
    after_json = Preparation::Application::PreparationExecutionEvidence.canonical_json(after_state)
    target_type = item_id ? "preparation.item" : "preparation.ticket"
    target_id = item_id || ticket.id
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
          stable_attempt_key: stable_attempt_key(operation, ticket.id, idempotency_key),
          occurred_at: now,
          target_type: target_type,
          target_id: target_id,
          correlation_id: authorization.correlation_id,
          causation_id: nil,
          outcome: "succeeded",
          metadata: {
            "operation" => operation,
            "branch_reference" => authorization.branch_id,
            "ticket_reference" => ticket.id,
            "item_reference" => item_id || "none",
            "capability" => authorization.capability,
            "authority_kind" => authorization.authority_kind.to_s,
            "role_assignment_reference" => authorization.role_assignment_reference,
            "employee_reference" => authorization.employee_reference || "none",
            "assurance_reference" => authorization.assurance_reference || "none",
            "authorization_reference" => authorization.correlation_id,
            "idempotency_reference" => Digest::SHA256.hexdigest(idempotency_key),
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

  def stable_attempt_key(operation, ticket_id, client_key)
    "preparation/#{operation}/#{ticket_id}/#{Digest::SHA256.hexdigest(client_key)}"
  end
end
