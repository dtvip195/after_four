class CatalogAdministrationAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::OrganizationCapability
  CAPABILITIES = {
    catalog_read: Capability::CATALOG_READ,
    category_create: Capability::CATALOG_CATEGORY_MANAGE,
    category_update: Capability::CATALOG_CATEGORY_MANAGE,
    category_transition: Capability::CATALOG_CATEGORY_MANAGE,
    product_create: Capability::CATALOG_PRODUCT_MANAGE,
    product_update: Capability::CATALOG_PRODUCT_MANAGE,
    variant_create: Capability::CATALOG_VARIANT_MANAGE,
    variant_update: Capability::CATALOG_VARIANT_MANAGE,
    variant_transition: Capability::CATALOG_VARIANT_MANAGE,
    modifier_group_create: Capability::CATALOG_MODIFIER_MANAGE,
    modifier_group_update: Capability::CATALOG_MODIFIER_MANAGE,
    modifier_group_transition: Capability::CATALOG_MODIFIER_MANAGE,
    modifier_option_create: Capability::CATALOG_MODIFIER_MANAGE,
    modifier_option_update: Capability::CATALOG_MODIFIER_MANAGE,
    modifier_option_transition: Capability::CATALOG_MODIFIER_MANAGE,
    modifier_application_upsert: Capability::CATALOG_MODIFIER_MANAGE,
    price_create: Capability::CATALOG_PRICE_MANAGE,
    price_update: Capability::CATALOG_PRICE_MANAGE,
    price_submit: Capability::CATALOG_PRICE_MANAGE,
    price_publish: Capability::CATALOG_PRICE_PUBLISH,
    price_cancel: Capability::CATALOG_PRICE_MANAGE,
    price_cancel_published: Capability::CATALOG_PRICE_PUBLISH,
    assortment_upsert: Capability::CATALOG_BRANCH_ASSORTMENT_MANAGE,
    menu_publish: Capability::CATALOG_BRANCH_MENU_PUBLISH
  }.freeze

  def self.capability_for(operation) = CAPABILITIES.fetch(operation)

  def call(identity_authorization:, operation:)
    capability = self.class.capability_for(operation)
    unless Identity::Application::Contracts::OrganizationAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    Catalog::Application::Contracts::AdministrationAuthorization.__send__(
      :issue,
      operation: operation,
      organization_id: identity_authorization.organization_id,
      actor_id: identity_authorization.user_id,
      session_id: identity_authorization.session_id,
      correlation_id: identity_authorization.correlation_reference.to_s,
      assurance_reference: identity_authorization.assurance_reference.to_s,
      role_assignment_reference: identity_authorization.role_assignment_id,
      authorized_at: identity_authorization.evaluated_at
    )
  rescue KeyError
    raise Catalog::Application::Errors::UnauthorizedAdministration
  end
end
