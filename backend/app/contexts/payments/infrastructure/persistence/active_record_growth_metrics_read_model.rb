module Payments
  module Infrastructure
    module Persistence
      class ActiveRecordGrowthMetricsReadModel
        include Application::Ports::GrowthMetricsReadModel

        Totals = Application::Ports::GrowthMetricsReadModel::Totals

        def initialize(record_class: PaymentRecord)
          @record_class = record_class
        end

        def call(order_ids:)
          return {}.freeze if order_ids.empty?

          record_class
            .where(order_id: order_ids)
            .group(:order_id)
            .pluck(
              :order_id,
              Arel.sql("COALESCE(SUM(successful_amount), 0)"),
              Arel.sql("COALESCE(SUM(refunded_amount), 0)")
            )
            .to_h do |order_id, successful_amount, refunded_amount|
              [
                order_id.to_s,
                Totals.new(
                  successful_payment_vnd: successful_amount,
                  refunded_vnd: refunded_amount
                )
              ]
            end
            .freeze
        end

        private

        attr_reader :record_class
      end
    end
  end
end
