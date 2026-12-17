require "set"

module AccessControl
  module Infrastructure
    module Adapters
      class ActiveRecordManagerAssignmentReadiness
        include BrandManagement::Application::Ports::ManagerAssignmentReadiness

        def initialize(administration_directory:)
          @administration_directory = administration_directory
        end

        def assigned?(brand_id:, branch_id:)
          user_ids = Persistence::WorkforceBranchMembershipRecord.where(
            brand_id:,
            branch_id:,
            status: "active"
          ).pluck(:user_id).map(&:to_s).to_set
          administration_directory.accounts(brand_id:).any? do |account|
            user_ids.include?(account.fetch(:id)) &&
              account.fetch(:classification) == "manager" &&
              account.fetch(:status) == "active"
          end
        end

        private

        attr_reader :administration_directory
      end
    end
  end
end
