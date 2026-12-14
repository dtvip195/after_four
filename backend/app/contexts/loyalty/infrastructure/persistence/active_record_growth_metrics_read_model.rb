module Loyalty
  module Infrastructure
    module Persistence
      class ActiveRecordGrowthMetricsReadModel
        include Application::Ports::GrowthMetricsReadModel

        def initialize(record_class: LoyaltyAccountRecord)
          @record_class = record_class
        end

        def call(organization_ids:)
          record_class.where(organization_id: organization_ids).sum(:points_balance)
        end

        private

        attr_reader :record_class
      end
    end
  end
end
