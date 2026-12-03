module Catalog
  module Application
    module Contracts
      class BranchCommercialMenuCursor
        PUBLICATION_STATUSES = %w[absent draft published].freeze

        attr_reader :organization_id, :branch_id, :publication_revision,
          :publication_status, :menu_lock_version, :assortment_digest,
          :position, :assortment_id

        def initialize(
          organization_id:, branch_id:, publication_revision:, publication_status:,
          menu_lock_version:, assortment_digest:, position:, assortment_id:
        )
          unless uuid?(organization_id) && uuid?(branch_id) &&
              publication_revision.is_a?(Integer) && publication_revision >= 0 &&
              PUBLICATION_STATUSES.include?(publication_status) &&
              menu_lock_version.is_a?(Integer) && menu_lock_version >= 0 &&
              assortment_digest.is_a?(String) && assortment_digest.match?(/\A[0-9a-f]{64}\z/) &&
              position.is_a?(Integer) && position >= 0 && uuid?(assortment_id)
            raise ArgumentError, "invalid Branch commercial menu cursor"
          end

          @organization_id = organization_id.dup.freeze
          @branch_id = branch_id.dup.freeze
          @publication_revision = publication_revision
          @publication_status = publication_status.dup.freeze
          @menu_lock_version = menu_lock_version
          @assortment_digest = assortment_digest.dup.freeze
          @position = position
          @assortment_id = assortment_id.dup.freeze
          freeze
        end

        private

        def uuid?(value)
          value.is_a?(String) && BrandReference::UUID_PATTERN.match?(value)
        end
      end
    end
  end
end
