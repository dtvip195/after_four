class CatalogAvailabilityAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::PosCapability

  def call(business_authorization:)
    validate!(business_authorization)

    Catalog::Application::Contracts::AdministrationAuthorization.__send__(
      :issue,
      operation: :availability_transition,
      organization_id: business_authorization.organization_id,
      actor_id: business_authorization.user_id,
      session_id: business_authorization.session_id,
      correlation_id: business_authorization.correlation_reference.to_s,
      assurance_reference: business_authorization.assurance_reference.to_s,
      role_assignment_reference: business_authorization.role_assignment_id,
      authorized_at: business_authorization.evaluated_at.utc
    )
  end

  def availability_context(business_authorization:)
    validate!(business_authorization)

    Catalog::Application::Contracts::BranchAvailabilityAuthorization.__send__(
      :issue,
      organization_id: business_authorization.organization_id,
      branch_id: business_authorization.branch_id,
      actor_id: business_authorization.user_id
    )
  end

  private

  def validate!(business_authorization)
    return if Identity::Application::Contracts::BusinessAuthorization.trusted?(business_authorization) &&
      business_authorization.capability.equal?(Capability::CATALOG_AVAILABILITY_MANAGE) &&
      %i[owner branch_manager].include?(business_authorization.authority_kind)

    raise Catalog::Application::Errors::UnauthorizedAdministration
  end
end
