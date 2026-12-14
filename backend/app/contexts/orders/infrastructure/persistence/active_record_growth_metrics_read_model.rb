module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordGrowthMetricsReadModel
        include Application::Ports::GrowthMetricsReadModel

        Port = Application::Ports::GrowthMetricsReadModel

        def initialize(record_class: OrderRecord)
          @record_class = record_class
        end

        def fetch(branch_ids:, after_id:, limit:)
          relation = record_class.where(branch_id: branch_ids).order(:id)
          relation = relation.where("id > ?", after_id) if after_id
          rows = relation.limit(limit).pluck(
            :id,
            :branch_id,
            :status,
            :gross_total_amount,
            :loyalty_redemption_amount
          )
          facts = rows.map do |id, branch_id, status, gross_sales, loyalty_redemption|
            Port::Fact.new(
              id: id.to_s,
              branch_id: branch_id.to_s,
              status: status,
              gross_sales_vnd: gross_sales,
              loyalty_redemption_vnd: loyalty_redemption
            )
          end.freeze

          Port::Batch.new(
            facts: facts,
            next_cursor: rows.length == limit ? rows.last.first.to_s : nil
          )
        end

        private

        attr_reader :record_class
      end
    end
  end
end
