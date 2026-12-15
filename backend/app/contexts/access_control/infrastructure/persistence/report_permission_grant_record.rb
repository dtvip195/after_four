module AccessControl
  module Infrastructure
    module Persistence
      class ReportPermissionGrantRecord < ApplicationRecord
        self.table_name = "report_permission_grants"

        belongs_to :permission_profile_revision,
          class_name: "AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord",
          inverse_of: :report_permission_grants

        validates :report_category,
          inclusion: { in: %w[sales cashier_shift preparation staff inventory_cost all] }
        validates :period_scope, inclusion: { in: %w[daily monthly custom] }
        validates :branch_scope,
          inclusion: { in: %w[current_branch assigned_branches all_brand_branches] }
      end
    end
  end
end
