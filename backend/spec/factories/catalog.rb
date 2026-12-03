FactoryBot.define do
  factory :category_record, class: "Catalog::Infrastructure::Persistence::CategoryRecord" do
    transient do
      brand_record { association(:brand_record) }
    end

    brand_id { brand_record.id }
    sequence(:code) { |number| "CATEGORY_#{number}" }
    sequence(:name) { |number| "Test Category #{number}" }
    position { 0 }
    lifecycle_status { "draft" }
  end

  factory :product_record, class: "Catalog::Infrastructure::Persistence::ProductRecord" do
    association :category, factory: :category_record
    brand_id { category.brand_id }
    sequence(:code) { |number| "PRODUCT_#{number}" }
    sequence(:name) { |number| "Test Product #{number}" }
    description { nil }
    lifecycle_status { "draft" }
  end

  factory :product_variant_record, class: "Catalog::Infrastructure::Persistence::ProductVariantRecord" do
    association :product, factory: :product_record
    brand_id { product.brand_id }
    sequence(:code) { |number| "VARIANT_#{number}" }
    sequence(:name) { |number| "Test Variant #{number}" }
    position { 0 }
    lifecycle_status { "draft" }
    is_default { false }
    customer_visible { false }
  end

  factory :catalog_price_version_record,
    class: "Catalog::Infrastructure::Persistence::PriceVersionRecord" do
    transient do
      branch_record { association(:branch_record) }
      variant_record do
        association(
          :product_variant_record,
          product: association(
            :product_record,
            category: association(:category_record, brand_record: branch_record.brand)
          )
        )
      end
      actor_record do
        association(:identity_user_record, organization_id: branch_record.brand.organization_id)
      end
    end

    organization_id { branch_record.brand.organization_id }
    brand_id { branch_record.brand_id }
    branch_id { branch_record.id }
    variant_id { variant_record.id }
    created_by_actor_id { actor_record.id }
    creation_request_id { SecureRandom.uuid }
    creation_request_fingerprint { "a" * 64 }
    creation_result { { "id" => id } }
    amount_minor { 33_000 }
    currency_code { "VND" }
    lifecycle_status { "draft" }
    effective_from { Time.current }
    effective_until { nil }
    submitted_at { nil }
    published_at { nil }
    cancelled_at { nil }
    publication_decision_reference { nil }

    before(:create) do |record|
      record.id ||= SecureRandom.uuid
      canonical_values = [
        record.amount_minor,
        record.branch_id,
        record.brand_id,
        record.created_by_actor_id,
        record.effective_from.utc.iso8601(6),
        record.effective_until&.utc&.iso8601(6),
        record.organization_id,
        record.variant_id
      ]
      record.creation_request_fingerprint = Digest::SHA256.hexdigest(
        canonical_values.map { |value| value.nil? ? "<null>" : value.to_s }.join("\u001F")
      )
      record.creation_result = {
        "id" => record.id,
        "organization_id" => record.organization_id,
        "brand_id" => record.brand_id,
        "branch_id" => record.branch_id,
        "variant_id" => record.variant_id,
        "created_by_actor_id" => record.created_by_actor_id,
        "creation_request_id" => record.creation_request_id,
        "amount_minor" => record.amount_minor.to_s,
        "currency_code" => "VND",
        "lifecycle_status" => "draft",
        "effective_from" => record.effective_from.utc.iso8601(6),
        "effective_until" => record.effective_until&.utc&.iso8601(6),
        "submitted_at" => nil,
        "published_at" => nil,
        "cancelled_at" => nil,
        "publication_decision_reference" => nil,
        "lock_version" => 0
      }
    end
  end

  factory :catalog_branch_assortment_record,
    class: "Catalog::Infrastructure::Persistence::BranchAssortmentRecord" do
    transient do
      branch_record { association(:branch_record) }
      variant_record do
        association(
          :product_variant_record,
          product: association(
            :product_record,
            category: association(:category_record, brand_record: branch_record.brand)
          )
        )
      end
    end

    organization_id { branch_record.brand.organization_id }
    brand_id { branch_record.brand_id }
    branch_id { branch_record.id }
    variant_id { variant_record.id }
    included { false }
    available { false }
    position { 0 }
  end
end
