module Catalog
  module Infrastructure
    module Persistence
      class ActiveRecordMobileCommandLookup
        SUPPORTED_OPERATIONS = %w[catalog.availability.change].freeze

        def call(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          return unless operation == "catalog.availability.change"
          event = BranchAvailabilityEventRecord.find_by(
            organization_id:, branch_id:, actor_id:, idempotency_key:,
            catalog_variant_id: target["variant_id"]
          )
          return unless event
          assortment = BranchAssortmentRecord.find_by(
            id: event.catalog_branch_assortment_id, organization_id:, branch_id:, variant_id: target["variant_id"]
          )
          return unless assortment

          {
            type: "branch_availability", id: event.catalog_variant_id,
            version: assortment.lock_version, committed_at: event.occurred_at
          }
        end
      end
    end
  end
end
