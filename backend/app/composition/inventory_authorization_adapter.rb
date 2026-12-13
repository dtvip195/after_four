class InventoryAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::PosCapability
  CAPABILITIES = {
    read: Capability::INVENTORY_READ,
    record: Capability::INVENTORY_RECORD,
    manage: Capability::INVENTORY_MANAGE,
    approve: Capability::INVENTORY_APPROVE,
    cost_read: Capability::INVENTORY_COST_READ
  }.freeze

  def call(identity_authorization:, operation:)
    capability = CAPABILITIES.fetch(operation)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Inventory::Domain::Errors::RuleViolation.new(
        "forbidden", "Inventory authorization is invalid"
      )
    end

    Inventory::Application::Contracts::Authorization.__send__(
      :issue,
      operation: operation,
      organization_id: identity_authorization.organization_id,
      branch_id: identity_authorization.branch_id,
      actor_id: identity_authorization.user_id,
      authority_kind: identity_authorization.authority_kind,
      capability: capability.value,
      session_id: identity_authorization.session_id,
      authorized_at: identity_authorization.evaluated_at
    )
  rescue KeyError, ArgumentError
    raise Inventory::Domain::Errors::RuleViolation.new(
      "forbidden", "Inventory authorization is invalid"
    )
  end
end
