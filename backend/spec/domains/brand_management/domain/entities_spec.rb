require "rails_helper"

RSpec.describe "Brand Management domain entities" do
  it "models a Brand and its directly owned Branch without framework dependencies" do
    brand = BrandManagement::Domain::Entities::Brand.new(
      id: "brand-id", name: "AFTER FOUR", slug: "after-four", status: "active"
    )
    branch = BrandManagement::Domain::Entities::Branch.new(
      id: "branch-id", brand_id: brand.id, name: "Main Branch",
      timezone_name: "Asia/Ho_Chi_Minh", status: "active"
    )

    expect(brand).to be_active
    expect(branch).to be_active
    expect(branch.brand_id).to eq(brand.id)
    expect([ brand, branch ].map(&:class).flat_map(&:ancestors).map(&:name))
      .not_to include("ApplicationRecord")
  end
end
