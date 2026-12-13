class LoyaltyAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::PosCapability
  CAPABILITIES = {
    read: Capability::LOYALTY_READ,
    redeem: Capability::LOYALTY_REDEEM,
    adjust_request: Capability::LOYALTY_ADJUST_REQUEST,
    adjust_approve: Capability::LOYALTY_ADJUST_APPROVE
  }.freeze

  def call(identity_authorization:, operation:)
    capability = CAPABILITIES.fetch(operation)
    raise ArgumentError unless
      Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)

    Loyalty::Application::Contracts::Authorization.__send__(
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
    raise Loyalty::Domain::Errors::RuleViolation.new("forbidden", "Loyalty authorization is invalid")
  end
end
