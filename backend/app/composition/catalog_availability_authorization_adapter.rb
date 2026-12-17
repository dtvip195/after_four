class CatalogAvailabilityAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::PosCapability

  def call(business_authorization:)
    validate!(business_authorization)

    Catalog::Application::Contracts::AdministrationAuthorization.__send__(
      :issue,
      operation: :availability_transition,
      brand_id: business_authorization.brand_id,
      actor_id: business_authorization.user_id,
      session_id: business_authorization.session_id,
      correlation_id: business_authorization.correlation_reference.to_s,
      assurance_reference: business_authorization.assurance_reference.to_s,
      membership_reference: business_authorization.membership_id,
      authority_kind: business_authorization.authority_kind,
      authorized_at: business_authorization.evaluated_at.utc
    )
  end

  def availability_context(business_authorization:)
    validate!(business_authorization)

    Catalog::Application::Contracts::BranchAvailabilityAuthorization.__send__(
      :issue,
      brand_id: business_authorization.brand_id,
      branch_id: business_authorization.branch_id,
      actor_id: business_authorization.user_id
    )
  end

  private

  def validate!(business_authorization)
    return if Identity::Application::Contracts::BusinessAuthorization.trusted?(business_authorization) &&
      business_authorization.capability.equal?(Capability::CATALOG_AVAILABILITY_MANAGE)

    raise Catalog::Application::Errors::UnauthorizedAdministration
  end
end
