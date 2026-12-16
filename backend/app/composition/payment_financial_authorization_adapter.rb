class PaymentFinancialAuthorizationAdapter
  def initialize(capability:)
    @capability = capability
  end

  def call(identity_authorization:)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Payments::Domain::Errors::RuleViolation.new(
        "forbidden", "Identity authorization does not grant the financial operation"
      )
    end

    Payments::Application::Contracts::FinancialOperationAuthorization.__send__(
      :issue,
      actor_id: identity_authorization.user_id,
      brand_id: identity_authorization.brand_id,
      branch_id: identity_authorization.branch_id,
      session_id: identity_authorization.session_id,
      correlation_id: identity_authorization.correlation_reference.to_s,
      capability: identity_authorization.capability.value,
      authority_kind: identity_authorization.authority_kind,
      membership_reference: identity_authorization.membership_id,
      granted_capabilities: identity_authorization.granted_capabilities &
        Payments::Application::Contracts::FinancialOperationAuthorization::CAPABILITIES,
      employee_reference: identity_authorization.employee_id,
      assurance_reference: identity_authorization.assurance_reference&.to_s,
      authorized_at: identity_authorization.evaluated_at
    )
  rescue ArgumentError
    raise Payments::Domain::Errors::RuleViolation.new(
      "forbidden", "Identity authorization does not grant the financial operation"
    )
  end

  private

  attr_reader :capability
end
