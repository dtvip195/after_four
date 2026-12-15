module BrandManagement
  module Infrastructure
    module Persistence
      class OperationalTenantRecord < ApplicationRecord
        self.table_name = "organizations"

        AmbiguousLegacyHierarchy = Class.new(ActiveRecord::ActiveRecordError)
        BRIDGE_MARKER = "brand_runtime_bridge"

        class << self
          def for_brand!(brand_id:, brand_name:)
            active = where(brand_id:, platform_status: "active")
            bridge = bridge_scope(active).first
            return bridge if bridge
            return active.first if active.one?
            if active.many?
              raise AmbiguousLegacyHierarchy,
                "Brand has multiple retained operational tenant keys"
            end

            create!(
              brand_id:,
              name: "#{brand_name} runtime scope".first(200),
              platform_status: "active",
              platform_metadata: { "technical_scope" => BRIDGE_MARKER }
            )
          rescue ActiveRecord::RecordNotUnique
            bridge_scope(where(brand_id:, platform_status: "active")).first!
          end

          private

          def bridge_scope(scope)
            scope.where("platform_metadata->>'technical_scope' = ?", BRIDGE_MARKER)
          end
        end
      end
    end
  end
end
