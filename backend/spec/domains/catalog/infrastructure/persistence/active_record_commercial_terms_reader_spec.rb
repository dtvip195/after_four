require "rails_helper"

RSpec.describe Catalog::Infrastructure::Persistence::ActiveRecordCommercialTermsReader do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization:) }
  let(:branch) { create(:branch_record, brand:) }
  let(:category) do
    create(:category_record, brand_record: brand, name: "Coffee").tap do |record|
      record.update!(lifecycle_status: "active")
    end
  end
  let(:product) do
    create(:product_record, category:, name: "Salt Coffee").tap do |record|
      record.update!(lifecycle_status: "active")
    end
  end
  let(:variant) do
    create(
      :product_variant_record,
      product:,
      name: "Regular",
      customer_visible: true
    ).tap { |record| record.update!(lifecycle_status: "active") }
  end
  let(:at) { Time.utc(2026, 12, 21, 3) }
  let(:scope) do
    Catalog::Application::Contracts::CatalogScope.new(
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id
    )
  end
  let(:variant_reference) { Catalog::Application::Contracts::VariantReference.new(variant.id) }

  it "loads a complete immutable commercial snapshot from the Branch scope" do
    assortment = create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: variant,
      included: true,
      available: true
    )
    price = create(
      :catalog_price_version_record,
      branch_record: branch,
      variant_record: variant,
      lifecycle_status: "published",
      effective_from: at - 1.hour,
      submitted_at: at - 3.hours,
      published_at: at - 2.hours,
      publication_decision_reference: SecureRandom.uuid
    )
    Catalog::Infrastructure::Persistence::BranchMenuRecord.create!(
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id,
      publication_status: "published",
      published_at: at - 30.minutes,
      publication_revision: 2
    )
    group, option = create_applied_modifier

    result = described_class.new.read(scope:, variant_reference:, at:)

    expect(result).to be_found
    expect(result.snapshot).to have_attributes(
      variant_id: variant.id,
      branch_id: branch.id,
      assigned_to_branch: true,
      branch_available: true,
      published_menu: true,
      menu_revision: 2,
      modifier_configuration_valid: true
    )
    expect(result.snapshot.price).to have_attributes(
      price_version_id: price.id,
      amount: 33_000,
      resolved_at: at
    )
    expect(result.snapshot.modifier_groups.first).to have_attributes(id: group.id)
    expect(result.snapshot.modifier_groups.first.options.first.id).to eq(option.id)
    expect(assortment).to be_persisted
  end

  it "returns explicit absent commercial evidence without falling back" do
    result = described_class.new.read(scope:, variant_reference:, at:)

    expect(result).to be_found
    expect(result.snapshot).to have_attributes(
      assigned_to_branch: false,
      branch_available: false,
      published_menu: false,
      menu_revision: 0,
      price: nil
    )
  end

  it "does not resolve a Variant from another Brand" do
    other_brand = create(:brand_record, organization:)
    other_category = create(:category_record, brand_record: other_brand)
    other_product = create(:product_record, category: other_category)
    other_variant = create(:product_variant_record, product: other_product)

    result = described_class.new.read(
      scope:,
      variant_reference: Catalog::Application::Contracts::VariantReference.new(other_variant.id),
      at:
    )

    expect(result).to be_not_found
  end

  private

  def create_applied_modifier
    group = Catalog::Infrastructure::Persistence::ModifierGroupRecord.create!(
      brand_id: brand.id,
      code: "SUGAR",
      name: "Sugar",
      minimum_selections: 1,
      maximum_selections: 1,
      position: 0,
      lifecycle_status: "active"
    )
    option = Catalog::Infrastructure::Persistence::ModifierOptionRecord.create!(
      brand_id: brand.id,
      modifier_group_id: group.id,
      code: "NORMAL",
      name: "Normal",
      position: 0,
      lifecycle_status: "active"
    )
    Catalog::Infrastructure::Persistence::ModifierApplicationRecord.create!(
      brand_id: brand.id,
      modifier_group_id: group.id,
      product_id: product.id,
      variant_id: variant.id,
      enabled: true,
      position: 0
    )
    [ group, option ]
  end
end
