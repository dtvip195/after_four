class OrderingCommandAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::PosCapability
  CAPABILITIES = {
    draft_create: Capability::ORDERS_CREATE,
    item_add: Capability::ORDERS_UPDATE,
    item_update: Capability::ORDERS_UPDATE,
    item_remove: Capability::ORDERS_UPDATE,
    draft_reprice: Capability::ORDERS_UPDATE,
    table_reference_change: Capability::ORDERS_UPDATE,
    confirm: Capability::ORDERS_CONFIRM
  }.freeze

  def call(identity_authorization:, operation:)
    capability = CAPABILITIES.fetch(operation)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Orders::Domain::Errors::RuleViolation.new(
        "forbidden",
        "Identity authorization does not grant the Order operation"
      )
    end

    Orders::Application::Contracts::CommandAuthorization.__send__(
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
    raise Orders::Domain::Errors::RuleViolation.new(
      "forbidden",
      "Identity authorization does not grant the Order operation"
    )
  end
end
