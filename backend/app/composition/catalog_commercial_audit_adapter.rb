require "digest"
require "json"
require "securerandom"

class CatalogCommercialAuditAdapter
  include Catalog::Application::Ports::CommercialAuditGateway

  def initialize(
    registration_registry: Platform::AuditEvidence::Infrastructure::CatalogRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid }
  )
    @registration_registry = registration_registry
    @identifier_source = identifier_source
  end

  def append(transaction:, change:, authorization:, scope:, evidence:)
    if evidence
      return Platform::AuditEvidence::Infrastructure::PostgresqlCatalogRuntimeAppender.new(
        connection: transaction.connection,
        transaction: transaction.transaction,
        capability: transaction.capability
      ).append(context_id: evidence.attempt_id, reason: change.reason || "none")
    end

    append_use_case(transaction:, identifier_source:).call(
      request: append_request(change:, authorization:, scope:)
    )
  end

  def find_receipt(transaction:, change:, authorization:)
    registration_registry.fetch(change.target_type.tr(".", "_").to_sym) ||
      raise(Platform::AuditEvidence::Application::Errors::EventNotApproved)
    receipt = Platform::AuditEvidence::Application::FindCatalogAppendReceipt.new(
      reader: Platform::AuditEvidence::Infrastructure::PostgresqlCatalogAppendReceiptReader.new(
        connection: transaction.connection
      )
    ).call(
      lookup: Platform::AuditEvidence::Application::Contracts::CatalogAppendReceiptLookup.new(
        organization_id: authorization.organization_id,
        actor_id: authorization.actor_id,
        target_type: change.target_type,
        target_id: change.target_id,
        operation: change.operation,
        stable_attempt_key: stable_attempt_key(change)
      )
    )
    receipt || raise(Platform::AuditEvidence::Application::Errors::StorageUnavailable)
  end

  private

  attr_reader :registration_registry, :identifier_source

  def append_use_case(transaction:, identifier_source:)
    Platform::AuditEvidence::Application::Append.new(
      registration_registry:,
      appender: Platform::AuditEvidence::Infrastructure::PostgresqlAppender.new(
        connection: transaction.connection,
        transaction: transaction.transaction,
        capability: transaction.capability
      ),
      identifier_source:
    )
  end

  def append_request(change:, authorization:, scope:)
    before_state = canonical_json(change.before_state)
    after_state = canonical_json(change.after_state)
    Platform::AuditEvidence::Application::Contracts::AppendRequest.new(
      organization_reference: Platform::AuditEvidence::Domain::OrganizationReference.new(
        authorization.organization_id
      ),
      actor_evidence: Platform::AuditEvidence::Domain::HumanActorEvidence.new(
        user_id: authorization.actor_id,
        session_id: authorization.session_id
      ),
      producer_operation: change.target_type.tr(".", "_").to_sym,
      event_draft: Platform::AuditEvidence::Domain::EventDraft.new(
        stable_attempt_key: stable_attempt_key(change),
        occurred_at: authorization.authorized_at,
        target_type: change.target_type,
        target_id: change.target_id,
        correlation_id: authorization.correlation_id,
        causation_id: nil,
        outcome: "succeeded",
        metadata: {
          "operation" => change.operation,
          "brand_reference" => scope.brand_id,
          "branch_reference" => scope.branch_id || "none",
          "capability" => Catalog::Application::OperationRegistry.fetch_code(change.operation).capability,
          "assurance_reference" => authorization.assurance_reference,
          "role_assignment_reference" => authorization.role_assignment_reference,
          "mutation_attempt_id" => authorization.correlation_id,
          "before_state" => before_state,
          "before_state_digest" => Digest::SHA256.hexdigest(before_state),
          "after_state" => after_state,
          "after_state_digest" => Digest::SHA256.hexdigest(after_state),
          "reason" => change.reason || "none"
        }
      )
    )
  end

  def stable_attempt_key(change)
    if change.operation == Catalog::Application::OperationRegistry.fetch(:price_create).code
      return "catalog.price.create/#{change.target_id}/#{change.record.fetch(:creation_request_id)}"
    end

    "catalog.#{change.operation}/#{change.target_id}/#{change.after_state.fetch(:lock_version, 0)}"
  end

  def canonical_json(state)
    return "null" if state.nil?

    JSON.generate(state.sort.to_h.transform_values { |value| value.is_a?(Time) ? value.iso8601(6) : value })
  end
end
