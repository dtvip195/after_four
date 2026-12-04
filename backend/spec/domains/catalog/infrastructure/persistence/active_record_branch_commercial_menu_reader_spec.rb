require "rails_helper"

RSpec.describe Catalog::Infrastructure::Persistence::ActiveRecordBranchCommercialMenuReader do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization:) }
  let(:branch) { create(:branch_record, brand:) }
  let(:category) { create(:category_record, brand_record: brand) }
  let(:product) { create(:product_record, category:) }
  let(:scope) do
    Catalog::Application::Contracts::CatalogScope.new(
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id
    )
  end

  it "returns included assortment rows in deterministic position and identity order" do
    first_variant = create(:product_variant_record, product:)
    second_variant = create(:product_variant_record, product:)
    excluded_variant = create(:product_variant_record, product:)
    second = create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: second_variant,
      included: true,
      position: 2
    )
    first = create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: first_variant,
      included: true,
      position: 1
    )
    create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: excluded_variant,
      included: false,
      position: 0
    )

    page = described_class.new.read(scope:, cursor: nil, limit: 2)
    cursor = Catalog::Application::Contracts::BranchCommercialMenuCursor.new(
      organization_id: page.snapshot.organization_id,
      branch_id: page.snapshot.branch_id,
      publication_revision: page.snapshot.publication_revision,
      publication_status: page.snapshot.publication_status,
      menu_lock_version: page.snapshot.menu_lock_version,
      assortment_digest: page.snapshot.assortment_digest,
      position: first.position,
      assortment_id: first.id
    )
    following = described_class.new.read(scope:, cursor:, limit: 2)

    expect(page.items.map(&:variant_id)).to eq([ first_variant.id, second_variant.id ])
    expect(following.items.map(&:assortment_id)).to eq([ second.id ])
  end

  it "rejects a continuation when the Branch menu publication snapshot changes" do
    first_variant = create(:product_variant_record, product:)
    second_variant = create(:product_variant_record, product:)
    first = create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: first_variant,
      included: true,
      position: 1
    )
    create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: second_variant,
      included: true,
      position: 2
    )
    menu = Catalog::Infrastructure::Persistence::BranchMenuRecord.create!(
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id,
      publication_status: "published",
      publication_revision: 1,
      published_at: Time.current
    )
    first_page = described_class.new.read(scope:, cursor: nil, limit: 2)
    cursor = Catalog::Application::Contracts::BranchCommercialMenuCursor.new(
      **first_page.snapshot.to_h,
      position: first.position,
      assortment_id: first.id
    )

    menu.update!(publication_status: "draft", published_at: nil)

    expect(described_class.new.read(scope:, cursor:, limit: 2)).to be_snapshot_changed
  end

  it "cannot read assortment rows from another Organization scope" do
    other_organization = create(:organization_record)
    other_brand = create(:brand_record, organization: other_organization)
    other_branch = create(:branch_record, brand: other_brand)
    other_category = create(:category_record, brand_record: other_brand)
    other_product = create(:product_record, category: other_category)
    other_variant = create(:product_variant_record, product: other_product)
    create(
      :catalog_branch_assortment_record,
      branch_record: other_branch,
      variant_record: other_variant,
      included: true
    )

    expect(described_class.new.read(scope:, cursor: nil, limit: 2).items).to eq([])
  end
end
