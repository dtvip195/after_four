require "rails_helper"

RSpec.describe BranchOnboardingService do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) do
    create(:branch_record, brand: brand, organization: organization, platform_status: "suspended")
  end
  let(:actor_id) { SecureRandom.uuid }
  let(:service) { described_class.new }

  it "keeps a new Branch suspended until every operational prerequisite is present" do
    profile = service.create(
      branch: branch, actor_type: "brand_owner", actor_id: actor_id
    )

    configured = service.configure(
      branch_id: branch.id, brand_id: brand.id, actor_type: "brand_owner", actor_id: actor_id,
      settings: { service_mode: "counter_service", opening_time: "07:00", closing_time: "22:00" },
      expected_version: profile.fetch(:version)
    )
    expect(configured).to include(onboarding_status: "configuring", ready: false)
    expect(branch.reload.platform_status).to eq("suspended")
    expect do
      service.activate(
        branch_id: branch.id, brand_id: brand.id, actor_type: "brand_owner", actor_id: actor_id,
        expected_version: configured.fetch(:version)
      )
    end.to raise_error(ArgumentError, /prerequisites/)

    manager = create(:identity_user_record, organization_id: organization.id)
    approver = create(:identity_user_record, organization_id: organization.id)
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: manager.id, organization_id: organization.id, brand_id: brand.id,
      branch_id: branch.id, role_code: "branch_manager", effective_from: 1.minute.ago,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
    variant = create(:product_variant_record,
      product: create(:product_record, category: create(:category_record, brand_record: brand)))
    create(:catalog_branch_assortment_record,
      branch_record: branch, variant_record: variant, included: true, available: true)
    Catalog::Infrastructure::Persistence::BranchMenuRecord.create!(
      organization_id: organization.id, brand_id: brand.id, branch_id: branch.id,
      publication_status: "published", publication_revision: 1, published_at: Time.current
    )

    ready = service.configure(
      branch_id: branch.id, brand_id: brand.id, actor_type: "brand_owner", actor_id: actor_id,
      settings: { service_mode: "counter_service", opening_time: "07:00", closing_time: "22:00" },
      expected_version: configured.fetch(:version)
    )
    active = service.activate(
      branch_id: branch.id, brand_id: brand.id, actor_type: "brand_owner", actor_id: actor_id,
      expected_version: ready.fetch(:version)
    )

    expect(ready).to include(onboarding_status: "ready", ready: true)
    expect(active).to include(onboarding_status: "active", ready: true)
    expect(branch.reload.platform_status).to eq("active")
    expect(
      Organization::Infrastructure::Persistence::BranchOperationalProfileRecord.find_by!(branch_id: branch.id)
    ).to have_attributes(
      created_by_actor_type: "brand_owner", created_by_actor_id: actor_id,
      updated_by_actor_type: "brand_owner", updated_by_actor_id: actor_id
    )
  end
end
