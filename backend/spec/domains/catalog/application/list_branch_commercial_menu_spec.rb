require "rails_helper"

RSpec.describe Catalog::Application::Queries::ListBranchCommercialMenu do
  let(:contracts) { Catalog::Application::Contracts }
  let(:reader_port) { Catalog::Application::Ports::BranchCommercialMenuReader }

  let(:scope) do
    contracts::CatalogScope.new(
      organization_id: SecureRandom.uuid,
      brand_id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid
    )
  end
  let(:at) { Time.utc(2026, 12, 22, 4) }
  let(:variant_a) { SecureRandom.uuid }
  let(:variant_b) { SecureRandom.uuid }
  let(:snapshot) do
    reader_port::Snapshot.new(
      organization_id: scope.organization_id,
      branch_id: scope.branch_id,
      publication_revision: 3,
      publication_status: "published",
      menu_lock_version: 7,
      assortment_digest: Digest::SHA256.hexdigest("menu")
    )
  end

  it "returns a bounded page of authoritative Variant quotes and a stable cursor" do
    rows = [
      reader_port::Item.new(variant_id: variant_a, position: 1, assortment_id: SecureRandom.uuid),
      reader_port::Item.new(variant_id: variant_b, position: 2, assortment_id: SecureRandom.uuid)
    ]
    reader = fake_reader(reader_port::Result.found(items: rows, snapshot:))
    query = described_class.new(reader:, quote_query: fake_quote_query)

    result = query.call(
      scope:,
      page_request: contracts::BranchCommercialMenuPageRequest.new(cursor: nil, limit: 1),
      at:
    )

    expect(result).to be_found
    expect(result.page.quotes.map(&:variant_id)).to eq([ variant_a ])
    expect(result.page.next_cursor).to have_attributes(
      position: rows.first.position,
      assortment_id: rows.first.assortment_id,
      publication_revision: 3,
      publication_status: "published"
    )
  end

  it "returns exactly a full page without inventing a continuation cursor" do
    rows = 50.times.map do |index|
      reader_port::Item.new(
        variant_id: SecureRandom.uuid,
        position: index,
        assortment_id: SecureRandom.uuid
      )
    end
    query = described_class.new(
      reader: fake_reader(reader_port::Result.found(items: rows, snapshot:)),
      quote_query: fake_quote_query
    )

    result = query.call(
      scope:,
      page_request: contracts::BranchCommercialMenuPageRequest.new(cursor: nil, limit: 50),
      at:
    )

    expect(result).to be_found
    expect(result.page.quotes.length).to eq(50)
    expect(result.page.next_cursor).to be_nil
  end

  it "returns an empty complete page for an empty Branch menu" do
    query = described_class.new(
      reader: fake_reader(reader_port::Result.found(items: [], snapshot:)),
      quote_query: fake_quote_query
    )

    result = query.call(
      scope:,
      page_request: contracts::BranchCommercialMenuPageRequest.new(cursor: nil, limit: 50),
      at:
    )

    expect(result).to be_found
    expect(result.page.quotes).to be_empty
    expect(result.page.next_cursor).to be_nil
  end

  it "fails closed when a quote dependency does not return a found result" do
    row = reader_port::Item.new(variant_id: variant_a, position: 1, assortment_id: SecureRandom.uuid)
    query = described_class.new(
      reader: fake_reader(reader_port::Result.found(items: [ row ], snapshot:)),
      quote_query: fake_quote_query(result: contracts::CommercialQuoteResult.inconsistent)
    )

    result = query.call(
      scope:,
      page_request: contracts::BranchCommercialMenuPageRequest.new(cursor: nil, limit: 10),
      at:
    )

    expect(result).to be_inconsistent
  end

  it "propagates publication snapshot drift as a restartable result" do
    query = described_class.new(
      reader: fake_reader(reader_port::Result.snapshot_changed),
      quote_query: fake_quote_query
    )

    result = query.call(
      scope:,
      page_request: contracts::BranchCommercialMenuPageRequest.new(cursor: nil, limit: 10),
      at:
    )

    expect(result).to be_snapshot_changed
  end

  private

  def fake_reader(result)
    Class.new do
      define_method(:initialize) { |value| @value = value }
      define_method(:read) { |**| @value }
    end.new(result)
  end

  def fake_quote_query(result: nil)
    default_result = result
    branch_id = scope.branch_id
    Class.new do
      define_method(:initialize) { |fixed, expected_branch, timestamp| @fixed, @branch, @at = fixed, expected_branch, timestamp }
      define_method(:call) do |variant_reference:, **|
        @fixed || Catalog::Application::Contracts::CommercialQuoteResult.found(
          Catalog::Application::Contracts::CommercialQuote.new(
            variant_id: variant_reference.value,
            branch_id: @branch,
            category_id: SecureRandom.uuid,
            category_name: "Coffee",
            product_id: SecureRandom.uuid,
            product_name: "Coffee",
            variant_name: "Regular",
            sellable: false,
            accepted: false,
            rejection_reasons: [ :menu_not_published ],
            price: nil,
            modifier_groups: [],
            selections_valid: true,
            selection_reasons: [],
            menu_revision: 0,
            evaluated_at: @at
          )
        )
      end
    end.new(default_result, branch_id, at)
  end
end
