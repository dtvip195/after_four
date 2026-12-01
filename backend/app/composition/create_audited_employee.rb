require "securerandom"

class CreateAuditedEmployee
  Result = Data.define(:employee, :replayed, :audit_receipt)

  def initialize(
    transaction: Platform::AuditEvidence::Infrastructure::OwnedTransaction.new,
    employee_creator: Workforce::Application::UseCases::CreateEmployee.new(
      employee_repository: Workforce::Infrastructure::Persistence::ActiveRecordEmployeeRepository.new
    ),
    authorization_adapter: WorkforceAdministrationAuthorizationAdapter.new,
    registration_registry: Platform::AuditEvidence::Infrastructure::WorkforceRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid }
  )
    @transaction = transaction
    @employee_creator = employee_creator
    @authorization_adapter = authorization_adapter
    @registration_registry = registration_registry
    @identifier_source = identifier_source
  end

  def call(identity_authorization:, employee_id:)
    workforce_authorization = authorization_adapter.call(
      identity_authorization: identity_authorization,
      operation: :employee_create
    )
    result = nil
    receipt = nil
    transaction.call do |capability, connection, transaction_object|
      result = employee_creator.call(
        authorization: workforce_authorization,
        employee_id: employee_id
      )
      receipt = append_use_case(connection, transaction_object, capability).call(
        request: append_request(result.employee, workforce_authorization)
      )
    end
    Result.new(employee: result.employee, replayed: result.replayed, audit_receipt: receipt)
  end

  private

  attr_reader :transaction, :employee_creator, :authorization_adapter,
    :registration_registry, :identifier_source

  def append_use_case(connection, transaction_object, capability)
    Platform::AuditEvidence::Application::Append.new(
      registration_registry: registration_registry,
      appender: Platform::AuditEvidence::Infrastructure::PostgresqlAppender.new(
        connection: connection,
        transaction: transaction_object,
        capability: capability
      ),
      identifier_source: identifier_source
    )
  end

  def append_request(employee, authorization)
    Platform::AuditEvidence::Application::Contracts::AppendRequest.new(
      organization_reference: Platform::AuditEvidence::Domain::OrganizationReference.new(
        authorization.organization_reference.to_s
      ),
      actor_evidence: Platform::AuditEvidence::Domain::HumanActorEvidence.new(
        user_id: authorization.approving_actor_reference.to_s,
        session_id: authorization.session_reference
      ),
      producer_operation: employee_create_operation,
      event_draft: Platform::AuditEvidence::Domain::EventDraft.new(
        stable_attempt_key: "workforce.employee.create/#{employee.id}",
        occurred_at: authorization.authorized_at,
        target_type: "workforce.employee",
        target_id: employee.id.to_s,
        correlation_id: authorization.owner_approval_reference.to_s,
        causation_id: nil,
        outcome: "succeeded",
        metadata: {
          "assurance_reference" => authorization.assurance_reference,
          "role_assignment_reference" => authorization.role_assignment_reference
        }
      )
    )
  end

  def employee_create_operation
    Platform::AuditEvidence::Infrastructure::WorkforceRegistrationRegistry::EMPLOYEE_CREATE_OPERATION
  end
end
