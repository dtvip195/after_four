class WorkforceAdministrationAuthorizationAdapter
  CAPABILITIES = {
    employee_create: Identity::Domain::ValueObjects::BrandCapability::WORKFORCE_EMPLOYEE_CREATE,
    assignment_create: Identity::Domain::ValueObjects::BrandCapability::WORKFORCE_ASSIGNMENT_CREATE,
    assignment_terminate: Identity::Domain::ValueObjects::BrandCapability::WORKFORCE_ASSIGNMENT_TERMINATE,
    assignment_supersede: Identity::Domain::ValueObjects::BrandCapability::WORKFORCE_ASSIGNMENT_SUPERSEDE
  }.freeze

  def call(identity_authorization:, operation:)
    capability = CAPABILITIES.fetch(operation)
    unless Identity::Application::Contracts::BrandAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Workforce::Application::Errors::UnauthorizedAdministration
    end

    Workforce::Application::Contracts::AdministrationAuthorization.__send__(
      :issue,
      operation: operation,
      brand_reference: Workforce::Domain::ValueObjects::BrandReference.new(
        identity_authorization.brand_id
      ),
      approving_actor_reference: Workforce::Domain::ValueObjects::ApprovingActorReference.new(
        identity_authorization.user_id
      ),
      session_reference: identity_authorization.session_id,
      owner_approval_reference: Workforce::Domain::ValueObjects::OwnerApprovalReference.new(
        identity_authorization.correlation_reference.to_s
      ),
      assurance_reference: identity_authorization.assurance_reference.to_s,
      membership_reference: identity_authorization.membership_id,
      authorized_at: identity_authorization.evaluated_at
    )
  rescue KeyError
    raise Workforce::Application::Errors::UnauthorizedAdministration
  end
end
