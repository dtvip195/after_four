FactoryBot.define do
  factory :organization_record, class: "Organization::Infrastructure::Persistence::OrganizationRecord" do
    sequence(:name) { |number| "Test Organization #{number}" }
    platform_status { "active" }

    after(:build) do |organization|
      next if organization.brand_id.present?

      organization.id ||= SecureRandom.uuid
      brand = Organization::Infrastructure::Persistence::BrandRecord.new(
        id: SecureRandom.uuid,
        organization_id: organization.id,
        name: "#{organization.name} Brand",
        slug: "test-brand-#{SecureRandom.hex(8)}",
        platform_status: "active"
      )
      organization.brand_id = brand.id
      organization.owning_brand = brand
    end

    before(:create) do |organization|
      organization.owning_brand.save!(validate: false) unless organization.owning_brand.persisted?
    end
  end

  factory :brand_record, class: "Organization::Infrastructure::Persistence::BrandRecord" do
    association :organization, factory: :organization_record
    sequence(:name) { |number| "Test Brand #{number}" }
    slug { "test-brand-factory-#{SecureRandom.hex(8)}" }
    platform_status { "active" }

    initialize_with { organization.owning_brand }
  end

  factory :branch_record, class: "Organization::Infrastructure::Persistence::BranchRecord" do
    association :brand, factory: :brand_record
    organization { brand.organization }
    sequence(:name) { |number| "Test Branch #{number}" }
    timezone_name { "UTC" }
    platform_status { "active" }
  end
end
