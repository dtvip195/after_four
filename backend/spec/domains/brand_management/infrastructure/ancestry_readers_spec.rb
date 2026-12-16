require "rails_helper"

RSpec.describe "Brand Management ancestry persistence" do
  it "reads direct Brand and Branch ancestry from the contracted schema" do
    brand = create(:brand_record)
    branch = create(:branch_record, brand:)

    brand_result = BrandManagement::Infrastructure::Persistence::ActiveRecordBrandAncestryReader
      .new.read(BrandManagement::Application::Contracts::BrandReference.new(brand.id))
    branch_result = BrandManagement::Infrastructure::Persistence::ActiveRecordBranchAncestryReader
      .new.read(BrandManagement::Application::Contracts::BranchReference.new(branch.id))

    expect(brand_result).to be_found
    expect(brand_result.fact.brand_id.value).to eq(brand.id)
    expect(branch_result).to be_found
    expect(branch_result.fact).to have_attributes(
      branch_id: have_attributes(value: branch.id),
      brand_id: have_attributes(value: brand.id)
    )
  end

  it "maps records to immutable Domain entities" do
    brand = create(:brand_record, name: "AFTER FOUR", slug: "after-four")
    branch = create(:branch_record, brand:, name: "Main Branch")

    expect(brand.to_domain).to have_attributes(
      id: brand.id, name: "AFTER FOUR", slug: "after-four", status: "active"
    )
    expect(branch.to_domain).to have_attributes(
      id: branch.id, brand_id: brand.id, name: "Main Branch", status: "active"
    )
    expect(brand.to_domain).to be_frozen
    expect(branch.to_domain).to be_frozen
  end
end
