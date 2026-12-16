require "rails_helper"

RSpec.describe "Brand Management ancestry queries" do
  let(:contracts) { BrandManagement::Application::Contracts }

  it "resolves the Brand as the complete Brand ancestry" do
    reference = contracts::BrandReference.new(SecureRandom.uuid)
    fact = BrandManagement::Application::Ports::BrandAncestryReader::PersistedBrandAncestryFact.new(
      brand_id: reference
    )
    reader = instance_double(
      BrandManagement::Application::Ports::BrandAncestryReader,
      read: BrandManagement::Application::Ports::BrandAncestryReader::Result.found(fact)
    )

    result = BrandManagement::Application::Queries::ResolveBrandAncestry.new(reader:).call(reference)

    expect(result).to be_resolved
    expect(result.ancestry.brand_id).to eq(reference)
  end

  it "resolves a Branch directly to one Brand" do
    branch_reference = contracts::BranchReference.new(SecureRandom.uuid)
    brand_reference = contracts::BrandReference.new(SecureRandom.uuid)
    fact = BrandManagement::Application::Ports::BranchAncestryReader::PersistedBranchAncestryFact.new(
      branch_id: branch_reference,
      brand_id: brand_reference
    )
    reader = instance_double(
      BrandManagement::Application::Ports::BranchAncestryReader,
      read: BrandManagement::Application::Ports::BranchAncestryReader::Result.found(fact)
    )

    result = BrandManagement::Application::Queries::ResolveBranchAncestry.new(reader:).call(
      branch_reference
    )

    expect(result).to be_resolved
    expect(result.ancestry).to have_attributes(
      branch_id: branch_reference,
      brand_id: brand_reference
    )
  end

  it "fails closed on malformed persistence results" do
    reference = contracts::BrandReference.new(SecureRandom.uuid)
    reader = instance_double(BrandManagement::Application::Ports::BrandAncestryReader, read: Object.new)

    result = BrandManagement::Application::Queries::ResolveBrandAncestry.new(reader:).call(reference)

    expect(result).to be_inconsistent
    expect(result.ancestry).to be_nil
  end
end
