require "rails_helper"

RSpec.describe BrandManagement::Application::UseCases::ManageBranchOnboarding do
  let(:brand) { create(:brand_record) }
  let(:branch) do
    create(:branch_record, brand: brand, platform_status: "suspended")
  end
  let(:actor_id) { SecureRandom.uuid }
  let(:service) { BranchOnboardingComposition.use_case }

  it "keeps a new Branch suspended until every operational prerequisite is present" do
    profile = service.create(
      branch_id: branch.id, brand_id: brand.id,
      actor_type: "brand_owner", actor_id: actor_id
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

    owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "branch-onboarding-owner",
      display_name: "Branch Onboarding Owner",
      status: "active"
    )
    manager = create(:identity_user_record, brand_id: brand.id, classification: "manager")
    permission_profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: brand.id,
      name: "Branch manager",
      description: "Onboarding test profile",
      status: "active"
    )
    permission_revision = AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
      permission_profile: permission_profile,
      brand_id: brand.id,
      version: 1,
      status: "published",
      created_by_owner_identity_id: owner.id,
      published_at: Time.current
    )
    AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.create!(
      user_id: manager.id,
      brand_id: brand.id,
      branch_id: branch.id,
      permission_profile_revision: permission_revision,
      status: "active",
      assigned_at: Time.current,
      assigned_by_owner_identity_id: owner.id
    )
    variant = create(:product_variant_record,
      product: create(:product_record, category: create(:category_record, brand_record: brand)))
    create(:catalog_branch_assortment_record,
      branch_record: branch, variant_record: variant, included: true, available: true)
    Catalog::Infrastructure::Persistence::BranchMenuRecord.create!(
      brand_id: brand.id, branch_id: branch.id,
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
      BrandManagement::Infrastructure::Persistence::BranchOperationalProfileRecord.find_by!(branch_id: branch.id)
    ).to have_attributes(
      created_by_actor_type: "brand_owner", created_by_actor_id: actor_id,
      updated_by_actor_type: "brand_owner", updated_by_actor_id: actor_id
    )
  end
end
