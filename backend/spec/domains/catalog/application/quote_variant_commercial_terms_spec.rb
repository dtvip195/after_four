require "rails_helper"

RSpec.describe Catalog::Application::Queries::QuoteVariantCommercialTerms do
  let(:contracts) { Catalog::Application::Contracts }
  let(:reader_port) { Catalog::Application::Ports::CommercialTermsReader }

  let(:organization_id) { SecureRandom.uuid }
  let(:brand_id) { SecureRandom.uuid }
  let(:branch_id) { SecureRandom.uuid }
  let(:variant_id) { SecureRandom.uuid }
  let(:product_id) { SecureRandom.uuid }
  let(:category_id) { SecureRandom.uuid }
  let(:group_id) { SecureRandom.uuid }
  let(:option_id) { SecureRandom.uuid }
  let(:price_id) { SecureRandom.uuid }
  let(:at) { Time.utc(2026, 12, 20, 2) }
  let(:scope) { contracts::CatalogScope.new(organization_id:, brand_id:, branch_id:) }
  let(:variant_reference) { contracts::VariantReference.new(variant_id) }
  let(:modifier_group) do
    contracts::CommercialModifierGroup.new(
      id: group_id,
      code: "SUGAR",
      name: "Sugar",
      minimum_selections: 1,
      maximum_selections: 1,
      position: 0,
      options: [
        contracts::CommercialModifierOption.new(
          id: option_id,
          code: "NORMAL",
          name: "Normal",
          position: 0
        )
      ]
    )
  end
  let(:price) do
    contracts::EffectiveVariantPrice.new(
      variant_id:,
      branch_id:,
      price_version_id: price_id,
      amount: 33_000,
      currency_code: "VND",
      effective_from: at - 1.hour,
      resolved_at: at
    )
  end

  def snapshot(**overrides)
    contracts::CommercialTermsSnapshot.new(
      variant_id:,
      branch_id:,
      category_id:,
      category_name: "Coffee",
      category_active: true,
      product_id:,
      product_name: "Salt Coffee",
      product_active: true,
      variant_name: "Regular",
      variant_active: true,
      assigned_to_branch: true,
      branch_available: true,
      published_menu: true,
      menu_revision: 3,
      price:,
      modifier_groups: [ modifier_group ],
      modifier_configuration_valid: true,
      **overrides
    )
  end

  def query_for(result)
    reader = Class.new do
      include Catalog::Application::Ports::CommercialTermsReader

      define_method(:initialize) { |value| @value = value }
      define_method(:read) { |**| @value }
    end.new(result)
    described_class.new(reader:)
  end

  it "returns authoritative price evidence and accepts permitted modifier selections" do
    result = query_for(reader_port::Result.found(snapshot)).call(
      scope:,
      variant_reference:,
      selections: { group_id => [ option_id ] },
      at:
    )

    expect(result).to be_found
    expect(result.quote).to be_sellable
    expect(result.quote).to be_accepted
    expect(result.quote.price.price_version_id).to eq(price_id)
    expect(result.quote.evaluated_at).to equal(at)
  end

  it "does not invent a price or sellability for an unpublished menu" do
    result = query_for(
      reader_port::Result.found(snapshot(price: nil, published_menu: false))
    ).call(scope:, variant_reference:, selections: { group_id => [ option_id ] }, at:)

    expect(result.quote).not_to be_sellable
    expect(result.quote).not_to be_accepted
    expect(result.quote.price).to be_nil
    expect(result.quote.rejection_reasons).to contain_exactly(
      :menu_not_published,
      :no_effective_published_price
    )
  end

  it "keeps commercial sellability separate from invalid supplied selections" do
    result = query_for(reader_port::Result.found(snapshot)).call(
      scope:,
      variant_reference:,
      selections: {},
      at:
    )

    expect(result.quote).to be_sellable
    expect(result.quote).not_to be_accepted
    expect(result.quote.selection_reasons).to eq([ :modifier_minimum_not_met ])
  end

  it "rejects untyped or client-shaped input without calling persistence" do
    result = query_for(reader_port::Result.not_found).call(
      scope:,
      variant_reference:,
      selections: { "not-a-uuid" => [] },
      at:
    )

    expect(result).to be_invalid
  end
end
