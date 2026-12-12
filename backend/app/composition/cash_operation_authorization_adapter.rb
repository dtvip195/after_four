class CashOperationAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::PosCapability
  CAPABILITIES = {
    read: Capability::CASH_SESSIONS_READ,
    open: Capability::CASH_SESSIONS_OPEN,
    count: Capability::CASH_SESSIONS_COUNT,
    handover_request: Capability::CASH_SESSIONS_HANDOVER,
    handover_accept: Capability::CASH_SESSIONS_HANDOVER,
    close: Capability::CASH_SESSIONS_CLOSE,
    force_close: Capability::CASH_SESSIONS_FORCE_CLOSE,
    dispose: Capability::CASH_DISCREPANCIES_DISPOSE,
    authorize_movement: Capability::CASH_MOVEMENTS_AUTHORIZE,
    execute_movement: Capability::CASH_MOVEMENTS_EXECUTE
  }.freeze

  def call(identity_authorization:, operation:)
    capability = CAPABILITIES.fetch(operation)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise CashManagement::Domain::Errors::RuleViolation.new("forbidden", "Cash authorization is invalid")
    end

    CashManagement::Application::Contracts::CommandAuthorization.__send__(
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
    raise CashManagement::Domain::Errors::RuleViolation.new("forbidden", "Cash authorization is invalid")
  end
end
