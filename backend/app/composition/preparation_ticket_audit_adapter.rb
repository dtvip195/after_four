require "digest"
require "json"
require "securerandom"

class PreparationTicketAuditAdapter
  include Preparation::Application::Ports::TicketAuditLog

  Registrations = Platform::AuditEvidence::Infrastructure::PreparationTicketRegistrations

  def initialize(
    registration_registry: Platform::AuditEvidence::Infrastructure::PreparationTicketRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid }
  )
    @registration_registry = registration_registry
    @identifier_source = identifier_source
  end

  def ticket_created(
    transaction:, transition_context:, ticket:, dispatch:, outbox_event:, system_invocation_id:, now:
  )
    before_json = JSON.generate(nil)
    after_json = JSON.generate(
      {
        "ticket_id" => ticket.id,
        "dispatch_id" => ticket.dispatch_id,
        "order_id" => ticket.order_id,
        "branch_id" => ticket.branch_id,
        "status" => ticket.status,
        "source_snapshot_fingerprint" => ticket.source_snapshot_fingerprint,
        "items" => ticket.items.map do |item|
          {
            "item_id" => item.id,
            "source_order_item_id" => item.source_order_item_id,
            "status" => item.status
          }
        end
      }
    )
    append_use_case(transaction, transition_context).call(
      request: Platform::AuditEvidence::Application::Contracts::AppendRequest.new(
        organization_reference: Platform::AuditEvidence::Domain::OrganizationReference.new(
          ticket.organization_id
        ),
        actor_evidence: Platform::AuditEvidence::Domain::SystemActorEvidence.new(
          producer_key: Registrations::SYSTEM_PRODUCER_KEY,
          producer_version: Registrations::SYSTEM_PRODUCER_VERSION,
          invocation_id: system_invocation_id
        ),
        producer_operation: :ticket_created,
        event_draft: Platform::AuditEvidence::Domain::EventDraft.new(
          stable_attempt_key: "preparation/ticket_created/#{dispatch.id}",
          occurred_at: now,
          target_type: "preparation.ticket",
          target_id: ticket.id,
          correlation_id: dispatch.id.to_s,
          causation_id: outbox_event.id,
          outcome: "succeeded",
          metadata: {
            "operation" => "ticket_create",
            "branch_reference" => ticket.branch_id,
            "dispatch_reference" => dispatch.id.to_s,
            "outbox_event_reference" => outbox_event.id,
            "order_reference" => ticket.order_id,
            "source_snapshot_fingerprint" => ticket.source_snapshot_fingerprint,
            "before_state" => before_json,
            "before_state_digest" => Digest::SHA256.hexdigest(before_json),
            "after_state" => after_json,
            "after_state_digest" => Digest::SHA256.hexdigest(after_json)
          }
        )
      )
    )
  end

  private

  attr_reader :registration_registry, :identifier_source

  def append_use_case(transaction, transition_context)
    appender_class = if transition_context
      PreparationIntakeAuditAppender
    else
      Platform::AuditEvidence::Infrastructure::PostgresqlAppender
    end
    Platform::AuditEvidence::Application::Append.new(
      registration_registry: registration_registry,
      appender: appender_class.new(
        **({ transition_context: transition_context } if transition_context),
        connection: transaction.connection,
        transaction: transaction.transaction,
        capability: transaction.capability
      ),
      identifier_source: identifier_source
    )
  end
end
