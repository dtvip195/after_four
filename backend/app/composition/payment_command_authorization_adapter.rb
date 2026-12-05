class PaymentCommandAuthorizationAdapter
  def initialize(capability: Identity::Domain::ValueObjects::PosCapability::PAYMENTS_CASH_CONFIRM)
    @capability = capability
  end

  def call(identity_authorization:)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Payments::Domain::Errors::RuleViolation.new(
        "forbidden", "Identity authorization does not grant Payment settlement"
      )
    end

    Payments::Application::Contracts::SettlementAuthorization.__send__(
      :issue,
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
  rescue ArgumentError
    raise Payments::Domain::Errors::RuleViolation.new(
      "forbidden", "Identity authorization does not grant Payment settlement"
    )
  end

  private

  attr_reader :capability
end
