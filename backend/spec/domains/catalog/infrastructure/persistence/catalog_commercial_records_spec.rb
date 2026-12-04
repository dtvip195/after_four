require "rails_helper"

RSpec.describe "Catalog commercial persistence" do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:category) { create(:category_record, brand_record: brand) }
  let(:product) { create(:product_record, category: category) }
  let(:variant) { create(:product_variant_record, product: product) }
  let(:actor) { create(:identity_user_record, organization_id: organization.id) }
  let(:decision_reference) { SecureRandom.uuid }
  let(:now) { Time.utc(2026, 12, 3, 4) }

  def create_published_price(from:, until_time: nil, amount: 33_000)
    create(
      :catalog_price_version_record,
      branch_record: branch,
      variant_record: variant,
      amount_minor: amount,
      lifecycle_status: "published",
      effective_from: from,
      effective_until: until_time,
      submitted_at: from - 2.hours,
      published_at: from - 1.hour,
      publication_decision_reference: decision_reference
    )
  end

  it "resolves exactly one effective published Branch Price and excludes boundaries" do
    historical = create_published_price(from: now - 2.days, until_time: now)
    current = create_published_price(from: now, until_time: now + 1.day, amount: 39_000)
    reader = Catalog::Infrastructure::Persistence::ActiveRecordEffectiveVariantPriceReader.new

    result = reader.resolve(
      branch_reference: Catalog::Application::Contracts::BranchReference.new(branch.id),
      variant_reference: Catalog::Application::Contracts::VariantReference.new(variant.id),
      at: now
    )

    expect(result).to be_found
    expect(result.fact.price_version_id).to eq(current.id)
    expect(result.fact.amount).to eq(39_000)
    expect(result.fact.price_version_id).not_to eq(historical.id)
  end

  it "rejects overlapping published periods for the same Branch and Variant" do
    create_published_price(from: now, until_time: now + 2.days)

    expect do
      create_published_price(from: now + 1.day, until_time: now + 3.days)
    end.to raise_error(ActiveRecord::StatementInvalid, /catalog_price_versions_no_published_overlap/)
  end

  it "allows overlapping drafts but protects published commercial history" do
    published = create_published_price(from: now)
    create(
      :catalog_price_version_record,
      branch_record: branch,
      variant_record: variant,
      effective_from: now,
      amount_minor: 45_000
    )

    expect { published.update!(amount_minor: 1) }
      .to raise_error(ActiveRecord::StatementInvalid, /Published Price history is immutable/)
    expect { published.delete }
      .to raise_error(ActiveRecord::StatementInvalid, /Catalog commercial history cannot be deleted/)
  end

  it "rejects cross-Brand Branch, Variant, and Organization scope" do
    other_organization = create(:organization_record)
    other_brand = create(:brand_record, organization: other_organization)
    other_branch = create(:branch_record, brand: other_brand)

    expect do
      create(
        :catalog_price_version_record,
        branch_record: other_branch,
        variant_record: variant,
        organization_id: organization.id,
        brand_id: brand.id,
        effective_from: now
      )
    end.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "rejects forged Price replay metadata at the database boundary" do
    id = SecureRandom.uuid

    expect do
      Catalog::Infrastructure::Persistence::PriceVersionRecord.insert_all!([ {
        id:,
        organization_id: organization.id,
        brand_id: brand.id,
        branch_id: branch.id,
        variant_id: variant.id,
        created_by_actor_id: actor.id,
        creation_request_id: SecureRandom.uuid,
        creation_request_fingerprint: "0" * 64,
        creation_result: { "id" => id },
        amount_minor: 33_000,
        currency_code: "VND",
        lifecycle_status: "draft",
        effective_from: now,
        lock_version: 0,
        created_at: now,
        updated_at: now
      } ])
    end.to raise_error(
      ActiveRecord::StatementInvalid,
      /catalog_price_versions_creation_integrity|Price creation replay evidence is inconsistent/
    )
  end

  it "requires exact JSON scalar types and canonical UTC timestamps in Price creation results" do
    valid = create(
      :catalog_price_version_record,
      branch_record: branch,
      variant_record: variant,
      actor_record: actor,
      effective_from: now
    )

    invalid_results = [
      valid.creation_result.merge("amount_minor" => valid.amount_minor),
      valid.creation_result.merge("lock_version" => "0"),
      valid.creation_result.merge("effective_from" => "2026-12-03T04:00:00+00:00"),
      valid.creation_result.except("submitted_at"),
      valid.creation_result.merge("unexpected" => "field")
    ]

    invalid_results.each do |creation_result|
      id = SecureRandom.uuid
      request_id = "canonical-price-test-#{SecureRandom.hex(8)}"
      candidate_result = creation_result.merge(
        "id" => id,
        "creation_request_id" => request_id
      )
      expect do
        ActiveRecord::Base.transaction(requires_new: true) do
          Catalog::Infrastructure::Persistence::PriceVersionRecord.insert_all!([ {
            id:,
            organization_id: valid.organization_id,
            brand_id: valid.brand_id,
            branch_id: valid.branch_id,
            variant_id: valid.variant_id,
            created_by_actor_id: valid.created_by_actor_id,
            creation_request_id: request_id,
            creation_request_fingerprint: valid.creation_request_fingerprint,
            creation_result: candidate_result,
            amount_minor: valid.amount_minor,
            currency_code: "VND",
            lifecycle_status: "draft",
            effective_from: valid.effective_from,
            lock_version: 0,
            created_at: now,
            updated_at: now
          } ])
        end
      end.to raise_error(
        ActiveRecord::StatementInvalid,
        /catalog_price_versions_creation_integrity|Price creation replay evidence is inconsistent/
      )
    end
  end

  it "keeps the validated Price request fingerprint immutable" do
    price = create(
      :catalog_price_version_record,
      branch_record: branch,
      variant_record: variant,
      effective_from: now
    )

    expect do
      price.update_columns(creation_request_fingerprint: "0" * 64)
    end.to raise_error(ActiveRecord::StatementInvalid, /replay evidence are immutable/)
  end

  it "keeps the validated Price creation result immutable" do
    price = create(
      :catalog_price_version_record,
      branch_record: branch,
      variant_record: variant,
      effective_from: now
    )

    expect do
      price.update_columns(creation_result: price.creation_result.merge("id" => SecureRandom.uuid))
    end.to raise_error(ActiveRecord::StatementInvalid, /replay evidence are immutable/)
  end

  it "retains Branch assortment identity instead of deleting it" do
    assortment = create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: variant
    )

    expect { assortment.delete }
      .to raise_error(ActiveRecord::StatementInvalid, /Catalog commercial history cannot be deleted/)
  end
end
