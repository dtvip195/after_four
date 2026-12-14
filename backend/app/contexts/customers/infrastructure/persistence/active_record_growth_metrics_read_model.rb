module Customers
  module Infrastructure
    module Persistence
      class ActiveRecordGrowthMetricsReadModel
        include Application::Ports::GrowthMetricsReadModel

        Result = Application::Ports::GrowthMetricsReadModel::Result
        OPEN_PRIVACY_STATUSES = %w[received verifying approved].freeze

        def initialize(
          profile_record_class: CustomerProfileRecord,
          privacy_case_record_class: CustomerPrivacyCaseRecord
        )
          @profile_record_class = profile_record_class
          @privacy_case_record_class = privacy_case_record_class
        end

        def call(branch_ids:, organization_ids:)
          profiles_created_by_branch = profile_record_class
            .where(created_branch_id: branch_ids)
            .group(:created_branch_id)
            .count
            .to_h { |branch_id, count| [ branch_id.to_s, count ] }
            .freeze

          Result.new(
            profiles_created_by_branch: profiles_created_by_branch,
            active_customers: profile_record_class
              .where(organization_id: organization_ids, lifecycle_status: "active").count,
            open_privacy_cases: privacy_case_record_class
              .where(organization_id: organization_ids, status: OPEN_PRIVACY_STATUSES).count
          )
        end

        private

        attr_reader :profile_record_class, :privacy_case_record_class
      end
    end
  end
end
