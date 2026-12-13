module Catalog
  module Application
    module Ports
      module BranchAvailabilityRepository
        Snapshot = Data.define(
          :assortment_id, :organization_id, :branch_id, :variant_id, :product_name,
          :variant_name, :available, :version, :last_reason, :expected_restored_at,
          :changed_by_actor_id, :changed_at
        )
        Event = Data.define(
          :id, :organization_id, :branch_id, :assortment_id, :variant_id,
          :previous_available, :available, :reason, :expected_restored_at,
          :actor_id, :idempotency_key, :occurred_at
        )

        class NotFound < StandardError; end
        class Stale < StandardError
          attr_reader :current_version

          def initialize(current_version)
            @current_version = current_version
            super("Branch availability version is stale")
          end
        end
        class DuplicateRequest < StandardError; end

        def list(**) = raise NotImplementedError
        def find_event(**) = raise NotImplementedError
      end
    end
  end
end
