require "securerandom"

module Catalog
  module Infrastructure
    module Persistence
      class ActiveRecordBranchCommercialMenuReader
        include Application::Ports::BranchCommercialMenuReader

        Port = Application::Ports::BranchCommercialMenuReader

        def initialize(failure_reference_generator: -> { SecureRandom.uuid })
          @failure_reference_generator = failure_reference_generator
        end

        def read(scope:, cursor:, limit:)
          validate_input!(scope, cursor, limit)
          relation = BranchAssortmentRecord.where(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id,
            included: true
          )
          if cursor
            relation = relation.where(
              "position > :position OR (position = :position AND id > :id)",
              position: cursor.position,
              id: cursor.assortment_id
            )
          end
          items = relation.order(:position, :id).limit(limit).pluck(:variant_id, :position, :id).map do |row|
            Port::Item.new(variant_id: row.fetch(0), position: row.fetch(1), assortment_id: row.fetch(2))
          end
          Port::Result.found(items:)
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Port::Result.unavailable(
            Application::Contracts::SafeFailureReference.new(@failure_reference_generator.call)
          )
        end

        private

        def validate_input!(scope, cursor, limit)
          unless scope.instance_of?(Application::Contracts::CatalogScope) && scope.branch_id &&
              (cursor.nil? || cursor.instance_of?(Application::Contracts::BranchCommercialMenuCursor)) &&
              limit.is_a?(Integer) &&
              limit.between?(1, Application::Contracts::BranchCommercialMenuPageRequest::MAX_LIMIT + 1)
            raise ArgumentError, "invalid Branch commercial menu read"
          end
        end
      end
    end
  end
end
