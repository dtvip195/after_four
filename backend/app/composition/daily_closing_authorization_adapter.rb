class DailyClosingAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::PosCapability
  CAPABILITIES = {
    read: Capability::REPORTING_DAILY_CLOSE_READ,
    prepare: Capability::REPORTING_DAILY_CLOSE_PREPARE,
    finalize: Capability::REPORTING_DAILY_CLOSE_FINALIZE
  }.freeze

  def call(identity_authorization:, operation:)
    capability = CAPABILITIES.fetch(operation)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Reporting::Domain::Errors::RuleViolation.new(
        "forbidden", "Daily Closing authorization is invalid"
      )
    end

    Reporting::Application::Contracts::DailyClosingAuthorization.__send__(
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
    raise Reporting::Domain::Errors::RuleViolation.new(
      "forbidden", "Daily Closing authorization is invalid"
    )
  end
end
