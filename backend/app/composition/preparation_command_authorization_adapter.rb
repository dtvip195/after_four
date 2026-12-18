class PreparationCommandAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::PosCapability
  CAPABILITIES = {
    item_start: Capability::PREPARATION_WORK_EXECUTE,
    item_complete: Capability::PREPARATION_WORK_EXECUTE,
    ticket_complete: Capability::PREPARATION_WORK_EXECUTE
  }.freeze

  def call(identity_authorization:, operation:, visibility_scope:)
    capability = CAPABILITIES.fetch(operation)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Preparation::Domain::Errors::RuleViolation.new(
        "forbidden",
        "Identity authorization does not grant the Preparation operation"
      )
    end

    Preparation::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: operation,
      actor_id: identity_authorization.user_id,
      brand_id: identity_authorization.brand_id,
      branch_id: identity_authorization.branch_id,
      session_id: identity_authorization.session_id,
      correlation_id: identity_authorization.correlation_reference.to_s,
      capability: identity_authorization.capability.value,
      authority_kind: identity_authorization.authority_kind,
      membership_reference: identity_authorization.membership_id,
      employee_reference: identity_authorization.employee_id,
      assurance_reference: identity_authorization.assurance_reference&.to_s,
      authorized_at: identity_authorization.evaluated_at,
      visibility_scope:,
    )
  rescue KeyError, ArgumentError
    raise Preparation::Domain::Errors::RuleViolation.new(
      "forbidden",
      "Identity authorization does not grant the Preparation operation"
    )
  end
end
