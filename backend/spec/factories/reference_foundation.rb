FactoryBot.define do
  factory :brand_record, class: "BrandManagement::Infrastructure::Persistence::BrandRecord" do
    sequence(:name) { |number| "Test Brand #{number}" }
    slug { "test-brand-factory-#{SecureRandom.hex(8)}" }
    platform_status { "active" }
  end

  factory :branch_record, class: "BrandManagement::Infrastructure::Persistence::BranchRecord" do
    association :brand, factory: :brand_record
    sequence(:name) { |number| "Test Branch #{number}" }
    timezone_name { "UTC" }
    platform_status { "active" }
  end
end
