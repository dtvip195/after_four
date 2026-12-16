require "rails_helper"

RSpec.describe "Audited Catalog administration", type: :integration do
  self.use_transactional_tests = false

  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:now) { Time.utc(2026, 12, 3, 6) }

  after do
    connection = ActiveRecord::Base.connection
    connection.execute(
      "ALTER TABLE brand_audit_events DISABLE TRIGGER brand_audit_events_reject_update_delete"
    )
    Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord
      .where(brand_id: brand.id).delete_all
    connection.execute(
      "ALTER TABLE brand_audit_events ENABLE TRIGGER brand_audit_events_reject_update_delete"
    )
    connection.execute("ALTER TABLE categories DISABLE TRIGGER categories_purge_forbidden")
    Catalog::Infrastructure::Persistence::CategoryRecord.where(brand_id: brand.id).delete_all
    connection.execute("ALTER TABLE categories ENABLE TRIGGER categories_purge_forbidden")
    BrandManagement::Infrastructure::Persistence::BranchRecord.where(brand_id: brand.id).delete_all
    BrandManagement::Infrastructure::Persistence::BranchRecord
      .where(brand_id: @other_brand_id).delete_all if @other_brand_id
    BrandManagement::Infrastructure::Persistence::BrandRecord
      .where(id: [ brand.id, @other_brand_id ].compact).delete_all
  end

  def identity_authorization(capability)
    Identity::Application::Contracts::BrandAuthorization.__send__(
      :issue,
      user_id: SecureRandom.uuid,
      session_id: SecureRandom.uuid,
      brand_id: brand.id,
      capability:,
      membership_id: SecureRandom.uuid,
      evaluated_at: now,
      assurance_reference: SecureRandom.uuid,
      correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
        SecureRandom.uuid
      )
    )
  end

  it "commits a material Catalog change and its registered Brand Audit event atomically" do
    identity = identity_authorization(
      Identity::Domain::ValueObjects::BrandCapability::CATALOG_CATEGORY_MANAGE
    )
    scope = CatalogCommercialComposition.scope_for(
      identity_authorization: identity,
      brand_id: brand.id,
      branch_id: branch.id
    )

    result = CatalogCommercialComposition.execute(
      identity_authorization: identity,
      operation: :category_create,
      scope:,
      arguments: { attributes: { code: "COFFEE", name: "Coffee", position: 0 } }
    )

    category = Catalog::Infrastructure::Persistence::CategoryRecord.find(result.change.target_id)
    event = Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.find(
      result.audit_receipt.event_id
    )
    expect(category).to have_attributes(brand_id: brand.id, lifecycle_status: "draft")
    expect(event).to have_attributes(
      brand_id: brand.id,
      producer_key: "catalog.commercial_administration",
      event_type: "catalog.category.changed",
      target_type: "catalog.category",
      target_id: category.id,
      actor_user_id: identity.user_id,
      actor_session_id: identity.session_id
    )
    expect(event.metadata).to include(
        "operation" => "category_create",
      "brand_reference" => brand.id,
      "branch_reference" => branch.id
    )
  end

  it "rolls back the business mutation when Audit registration is unavailable" do
    identity = identity_authorization(
      Identity::Domain::ValueObjects::BrandCapability::CATALOG_CATEGORY_MANAGE
    )
    scope = Catalog::Application::Contracts::CatalogScope.new(
      brand_id: brand.id,
      branch_id: branch.id
    )
    rejecting_registry = Class.new do
      def fetch(*) = nil
    end.new

    expect do
      CatalogCommercialComposition.execute(
        identity_authorization: identity,
        operation: :category_create,
        scope:,
        arguments: { attributes: { code: "TEA", name: "Tea" } },
        registration_registry: rejecting_registry
      )
    end.to raise_error(Platform::AuditEvidence::Application::Errors::EventNotApproved)

    expect(Catalog::Infrastructure::Persistence::CategoryRecord.where(brand_id: brand.id)).to be_empty
  end

  it "conceals a Brand or Branch outside the trusted Brand" do
    other_brand = create(:brand_record)
    other_branch = create(:branch_record, brand: other_brand)
    @other_brand_id = other_brand.id
    identity = identity_authorization(
      Identity::Domain::ValueObjects::BrandCapability::CATALOG_READ
    )

    expect do
      CatalogCommercialComposition.scope_for(
        identity_authorization: identity,
        brand_id: other_brand.id,
        branch_id: other_branch.id
      )
    end.to raise_error(Catalog::Application::Errors::ResourceNotFound)
  end
end
