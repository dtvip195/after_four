require "rails_helper"

RSpec.describe Catalog::Infrastructure::Adapters::BrandBranchBrandResolver do
  CatalogContracts = Catalog::Application::Contracts
  BrandContracts = BrandManagement::Application::Contracts

  let(:scope) do
    CatalogContracts::BranchCatalogScope.new(
      brand_id: "11111111-1111-1111-1111-111111111111",
      branch_id: "22222222-2222-2222-2222-222222222222"
    )
  end
  it "maps matching Brand ancestry into a Catalog-owned Brand reference" do
    ancestry = BrandContracts::BranchAncestry.new(
      branch_id: BrandContracts::BranchReference.new(scope.branch_id),
      brand_id: BrandContracts::BrandReference.new(scope.brand_id)
    )

    result = resolver(BrandContracts::ResolveBranchAncestryResult.resolved(ancestry)).resolve(scope: scope)

    expect(result).to be_resolved
    expect(result.brand_reference).to be_a(CatalogContracts::BrandReference)
    expect(result.brand_reference.value).to eq(scope.brand_id)
  end

  it "rejects mismatched Brand ancestry" do
    ancestry = BrandContracts::BranchAncestry.new(
      branch_id: BrandContracts::BranchReference.new(scope.branch_id),
      brand_id: BrandContracts::BrandReference.new(
        "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
      )
    )

    result = resolver(BrandContracts::ResolveBranchAncestryResult.resolved(ancestry)).resolve(scope: scope)

    expect(result).to be_inconsistent
  end

  it "maps not-found and unavailable Brand results without leaking its contracts" do
    failure = BrandContracts::SafeFailureReference.new(
      "44444444-4444-4444-4444-444444444444"
    )

    not_found = resolver(BrandContracts::ResolveBranchAncestryResult.not_found).resolve(scope: scope)
    unavailable = resolver(
      BrandContracts::ResolveBranchAncestryResult.unavailable(failure)
    ).resolve(scope: scope)

    expect(not_found).to be_not_found
    expect(unavailable).to be_unavailable
    expect(unavailable.failure_reference).to be_a(CatalogContracts::SafeFailureReference)
    expect(unavailable.failure_reference.value).to eq(failure.value)
  end

  def resolver(result)
    query = Class.new do
      define_method(:initialize) { |value| @result = value }
      define_method(:call) { |_branch_reference| @result }
    end.new(result)
    described_class.new(brand_query: query)
  end
end
