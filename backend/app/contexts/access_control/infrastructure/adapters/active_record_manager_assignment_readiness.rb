module AccessControl
  module Infrastructure
    module Adapters
      class ActiveRecordManagerAssignmentReadiness
        include BrandManagement::Application::Ports::ManagerAssignmentReadiness

        def assigned?(brand_id:, branch_id:)
          Persistence::WorkforceBranchMembershipRecord.joins(:user).where(
            brand_id:,
            branch_id:,
            status: "active",
            users: { classification: "manager", status: "active" }
          ).exists?
        end
      end
    end
  end
end
