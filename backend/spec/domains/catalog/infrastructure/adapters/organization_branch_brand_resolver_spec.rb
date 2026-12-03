require "rails_helper"

RSpec.describe Catalog::Infrastructure::Adapters::OrganizationBranchBrandResolver do
  CatalogContracts = Catalog::Application::Contracts
  OrganizationContracts = Organization::Application::Contracts

  let(:scope) do
    CatalogContracts::BranchCatalogScope.new(
      organization_id: "11111111-1111-1111-1111-111111111111",
      branch_id: "22222222-2222-2222-2222-222222222222"
    )
  end
  let(:brand_id) { "33333333-3333-3333-3333-333333333333" }

  it "maps matching Organization ancestry into a Catalog-owned Brand reference" do
    ancestry = OrganizationContracts::BranchAncestry.new(
      branch_id: OrganizationContracts::BranchReference.new(scope.branch_id),
      brand_id: OrganizationContracts::BrandReference.new(brand_id),
      organization_id: OrganizationContracts::OrganizationReference.new(scope.organization_id)
    )

    result = resolver(OrganizationContracts::ResolveBranchAncestryResult.resolved(ancestry)).resolve(scope: scope)

    expect(result).to be_resolved
    expect(result.brand_reference).to be_a(CatalogContracts::BrandReference)
    expect(result.brand_reference.value).to eq(brand_id)
  end

  it "rejects mismatched Organization ancestry" do
    ancestry = OrganizationContracts::BranchAncestry.new(
      branch_id: OrganizationContracts::BranchReference.new(scope.branch_id),
      brand_id: OrganizationContracts::BrandReference.new(brand_id),
      organization_id: OrganizationContracts::OrganizationReference.new(
        "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
      )
    )

    result = resolver(OrganizationContracts::ResolveBranchAncestryResult.resolved(ancestry)).resolve(scope: scope)

    expect(result).to be_inconsistent
  end

  it "maps not-found and unavailable Organization results without leaking its contracts" do
    failure = OrganizationContracts::SafeFailureReference.new(
      "44444444-4444-4444-4444-444444444444"
    )

    not_found = resolver(OrganizationContracts::ResolveBranchAncestryResult.not_found).resolve(scope: scope)
    unavailable = resolver(
      OrganizationContracts::ResolveBranchAncestryResult.unavailable(failure)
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
    described_class.new(organization_query: query)
  end
end
