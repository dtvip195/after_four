require "digest"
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
          BranchAssortmentRecord.transaction(requires_new: true) do
            menu = locked_menu(scope)
            canonical_assortment = canonical_assortment_for(scope)
            snapshot = snapshot_for(scope, menu:, canonical_assortment:)
            return Port::Result.snapshot_changed if cursor && !same_snapshot?(cursor, snapshot)

            rows = if cursor
              canonical_assortment.drop_while do |row|
                row.fetch(2) < cursor.position ||
                  (row.fetch(2) == cursor.position && row.fetch(0) <= cursor.assortment_id)
              end
            else
              canonical_assortment
            end
            items = rows.first(limit).map do |row|
              Port::Item.new(variant_id: row.fetch(1), position: row.fetch(2), assortment_id: row.fetch(0))
            end
            Port::Result.found(items:, snapshot:)
          end
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Port::Result.unavailable(
            Application::Contracts::SafeFailureReference.new(@failure_reference_generator.call)
          )
        end

        private

        def locked_menu(scope)
          BranchMenuRecord.lock("FOR SHARE").find_by(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id
          )
        end

        def canonical_assortment_for(scope)
          BranchAssortmentRecord.where(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id,
            included: true
          ).order(:position, :id).pluck(:id, :variant_id, :position, :available, :lock_version)
        end

        def snapshot_for(scope, menu:, canonical_assortment:)
          Port::Snapshot.new(
            organization_id: scope.organization_id,
            branch_id: scope.branch_id,
            publication_revision: menu&.publication_revision || 0,
            publication_status: menu&.publication_status || "absent",
            menu_lock_version: menu&.lock_version || 0,
            assortment_digest: Digest::SHA256.hexdigest(JSON.generate(canonical_assortment))
          )
        end

        def same_snapshot?(cursor, snapshot)
          cursor.organization_id == snapshot.organization_id &&
            cursor.branch_id == snapshot.branch_id &&
            cursor.publication_revision == snapshot.publication_revision &&
            cursor.publication_status == snapshot.publication_status &&
            cursor.menu_lock_version == snapshot.menu_lock_version &&
            cursor.assortment_digest == snapshot.assortment_digest
        end

        def validate_input!(scope, cursor, limit)
          unless scope.instance_of?(Application::Contracts::CatalogScope) && scope.branch_id &&
              (cursor.nil? || cursor.instance_of?(Application::Contracts::BranchCommercialMenuCursor)) &&
              (cursor.nil? || (cursor.organization_id == scope.organization_id && cursor.branch_id == scope.branch_id)) &&
              limit.is_a?(Integer) &&
              limit.between?(1, Application::Contracts::BranchCommercialMenuPageRequest::MAX_LIMIT + 1)
            raise ArgumentError, "invalid Branch commercial menu read"
          end
        end
      end
    end
  end
end
