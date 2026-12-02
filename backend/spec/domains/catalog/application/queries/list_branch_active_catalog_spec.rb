require "rails_helper"

RSpec.describe Catalog::Application::Queries::ListBranchActiveCatalog do
  Contracts = Catalog::Application::Contracts
  Resolver = Catalog::Application::Ports::BranchBrandResolver

  let(:scope) do
    Contracts::BranchCatalogScope.new(
      organization_id: "11111111-1111-1111-1111-111111111111",
      branch_id: "22222222-2222-2222-2222-222222222222"
    )
  end
  let(:brand_reference) do
    Contracts::BrandReference.new("33333333-3333-3333-3333-333333333333")
  end
  let(:page_request) do
    Contracts::BrandActiveCatalogPageRequest.new(cursor: nil, limit: 20, category_reference: nil)
  end
  let(:page) do
    Contracts::BrandActiveCatalogPage.new(products: [], limit: 20, next_cursor: nil)
  end

  it "resolves the server scope before invoking the existing Brand-active Catalog query" do
    resolver = fake_resolver(Resolver::Result.resolved(brand_reference))
    catalog_query = fake_catalog_query(Contracts::ListBrandActiveCatalogResult.found(page))

    result = described_class.new(
      branch_brand_resolver: resolver,
      catalog_query: catalog_query
    ).call(scope: scope, page_request: page_request)

    expect(result).to be_found
    expect(result.brand_id).to eq(brand_reference.value)
    expect(result.page).to equal(page)
    expect(resolver.received_scope).to equal(scope)
    expect(catalog_query.received_brand_reference).to equal(brand_reference)
    expect(catalog_query.received_page_request).to equal(page_request)
  end

  it "fails closed before Catalog access when Branch ancestry is absent" do
    catalog_query = Class.new do
      def call(**)
        raise "Catalog query must not run"
      end
    end.new

    result = described_class.new(
      branch_brand_resolver: fake_resolver(Resolver::Result.not_found),
      catalog_query: catalog_query
    ).call(scope: scope, page_request: page_request)

    expect(result).to be_not_found
  end

  it "maps unavailable and malformed cross-context evidence without exposing it" do
    failure = Contracts::SafeFailureReference.new("44444444-4444-4444-4444-444444444444")
    unavailable = described_class.new(
      branch_brand_resolver: fake_resolver(Resolver::Result.unavailable(failure)),
      catalog_query: fake_catalog_query(Contracts::ListBrandActiveCatalogResult.found(page))
    ).call(scope: scope, page_request: page_request)
    malformed = described_class.new(
      branch_brand_resolver: fake_resolver(Object.new),
      catalog_query: fake_catalog_query(Contracts::ListBrandActiveCatalogResult.found(page))
    ).call(scope: scope, page_request: page_request)

    expect(unavailable).to be_unavailable
    expect(unavailable.failure_reference).to equal(failure)
    expect(malformed).to be_inconsistent
  end

  it "rejects untyped inputs" do
    query = described_class.new(
      branch_brand_resolver: fake_resolver(Resolver::Result.resolved(brand_reference)),
      catalog_query: fake_catalog_query(Contracts::ListBrandActiveCatalogResult.found(page))
    )

    expect(query.call(scope: Object.new, page_request: page_request)).to be_invalid
    expect(query.call(scope: scope, page_request: Object.new)).to be_invalid
  end

  def fake_resolver(result)
    Class.new do
      attr_reader :received_scope

      define_method(:initialize) { |value| @result = value }

      def resolve(scope:)
        @received_scope = scope
        @result
      end
    end.new(result)
  end

  def fake_catalog_query(result)
    Class.new do
      attr_reader :received_brand_reference, :received_page_request

      define_method(:initialize) { |value| @result = value }

      def call(brand_reference:, page_request:)
        @received_brand_reference = brand_reference
        @received_page_request = page_request
        @result
      end
    end.new(result)
  end
end
