module Catalog
  module Infrastructure
    module Persistence
      class PriceVersionRecord < ApplicationRecord
        self.table_name = "catalog_price_versions"

        LIFECYCLE_STATUSES = %w[draft submitted published cancelled].freeze

        validates :organization_id, :brand_id, :branch_id, :variant_id,
          :creation_request_id, presence: true
        validates :created_by_actor_id, presence: true, on: :create
        validates :creation_request_id, length: { in: 16..200 }, format: { with: /\A[\x21-\x7E]+\z/ }
        validates :creation_request_fingerprint, format: { with: /\A[0-9a-f]{64}\z/ }
        validates :creation_result, presence: true
        validates :amount_minor, numericality: { only_integer: true, greater_than: 0 }
        validates :currency_code, inclusion: { in: [ "VND" ] }
        validates :lifecycle_status, inclusion: { in: LIFECYCLE_STATUSES }
        validates :effective_from, presence: true
        validate :effective_interval_is_valid

        def creation_provenance_status
          return "historical_creator_unverified" if created_by_actor_id.nil?

          result_actor = creation_result.is_a?(Hash) && creation_result["created_by_actor_id"]
          return "future_actor_bound" if result_actor == created_by_actor_id

          "historical_actor_verified"
        end

        def to_domain
          Domain::Entities::PriceVersion.new(
            id: id,
            organization_id: organization_id,
            brand_id: brand_id,
            branch_id: branch_id,
            variant_id: variant_id,
            creation_request_id: creation_request_id,
            amount_minor: amount_minor,
            currency_code: currency_code,
            lifecycle_status: lifecycle_status,
            effective_from: effective_from,
            effective_until: effective_until,
            published_at: published_at,
            lock_version: lock_version
          )
        end

        private

        def effective_interval_is_valid
          return if effective_until.nil? || effective_from.nil? || effective_until > effective_from

          errors.add(:effective_until, "must be after effective_from")
        end
      end
    end
  end
end
