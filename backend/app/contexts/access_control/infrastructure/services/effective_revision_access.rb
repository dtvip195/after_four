require "set"

module AccessControl
  module Infrastructure
    module Services
      class EffectiveRevisionAccess
        Grant = Persistence::PermissionGrantRecord
        ReportGrant = Persistence::ReportPermissionGrantRecord
        REPORT_DIMENSIONS = {
          "pos.reporting.daily_close.read" => %w[sales daily],
          "pos.reporting.daily_close.prepare" => %w[sales daily],
          "pos.reporting.daily_close.finalize" => %w[sales daily],
          "pos.inventory.cost.read" => %w[inventory_cost custom]
        }.freeze

        def resolve(revision:, brand_id:)
          revision_ids = revision_chain(revision, brand_id:)
          return unless revision_ids

          capabilities = Grant.where(permission_profile_revision_id: revision_ids)
            .order(:capability_code).distinct.pluck(:capability_code)
            .select { |code| report_dimension_allowed?(revision_ids, code) }
            .freeze
          {
            revision_ids:,
            role_key: revision.permission_profile.system_key,
            capabilities:
          }.freeze
        end

        private

        def revision_chain(revision, brand_id:)
          revisions = []
          visited = Set.new
          current = revision

          while current
            return unless current.brand_id == brand_id
            return unless %w[published superseded].include?(current.status)
            return unless current.permission_profile.status == "active"
            return if visited.include?(current.id)

            visited << current.id
            revisions << current.id
            current = current.parent_permission_profile_revision
          end
          revisions.freeze
        end

        def report_dimension_allowed?(revision_ids, capability_code)
          dimension = REPORT_DIMENSIONS[capability_code]
          return true unless dimension

          category, period = dimension
          ReportGrant.where(
            permission_profile_revision_id: revision_ids,
            report_category: [ category, "all" ],
            period_scope: period,
            branch_scope: %w[current_branch assigned_branches all_brand_branches]
          ).exists?
        end
      end
    end
  end
end
