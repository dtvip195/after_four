class RemakeAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::PosCapability
  CAPABILITIES = {
    read: Capability::PREPARATION_REMAKES_READ,
    request: Capability::PREPARATION_REMAKES_REQUEST,
    approve: Capability::PREPARATION_REMAKES_APPROVE,
    queue: Capability::PREPARATION_REMAKES_EXECUTE,
    complete: Capability::PREPARATION_REMAKES_EXECUTE
  }.freeze

  def call(identity_authorization:, operation:)
    capability = CAPABILITIES.fetch(operation)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Preparation::Domain::Errors::RuleViolation.new("forbidden", "Remake authorization is invalid")
    end
    Preparation::Application::Contracts::RemakeAuthorization.__send__(
      :issue,
      operation: operation,
      actor_id: identity_authorization.user_id,
      organization_id: identity_authorization.organization_id,
      branch_id: identity_authorization.branch_id,
      session_id: identity_authorization.session_id,
      correlation_id: identity_authorization.correlation_reference.to_s,
      capability: identity_authorization.capability.value,
      authority_kind: identity_authorization.authority_kind,
      role_assignment_reference: identity_authorization.role_assignment_id,
      employee_reference: identity_authorization.employee_id,
      assurance_reference: identity_authorization.assurance_reference&.to_s,
      authorized_at: identity_authorization.evaluated_at
    )
  rescue KeyError, ArgumentError
    raise Preparation::Domain::Errors::RuleViolation.new("forbidden", "Remake authorization is invalid")
  end
end
