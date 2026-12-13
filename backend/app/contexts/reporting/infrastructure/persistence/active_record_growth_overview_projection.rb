module Reporting
  module Infrastructure
    module Persistence
      class ActiveRecordGrowthOverviewProjection
        include Application::Ports::GrowthOverviewProjection

        def call(branch_ids:, organization_ids:)
          order_scope = Orders::Infrastructure::Persistence::OrderRecord.where(branch_id: branch_ids)
          eligible_order_scope = order_scope.where.not(status: "cancelled")
          payment_scope = Payments::Infrastructure::Persistence::PaymentRecord
            .joins("INNER JOIN public.orders AS growth_orders ON growth_orders.id = payments.order_id")
            .where("growth_orders.branch_id IN (?)", branch_ids)

          order_counts = order_scope.group(:branch_id).count
          gross_sales = eligible_order_scope.group(:branch_id).sum(:gross_total_amount)
          loyalty_redemptions = eligible_order_scope.group(:branch_id).sum(:loyalty_redemption_amount)
          successful_payments = payment_scope.group("growth_orders.branch_id").sum(:successful_amount)
          refunds = payment_scope.group("growth_orders.branch_id").sum(:refunded_amount)
          customer_acquisition = Customers::Infrastructure::Persistence::CustomerProfileRecord
            .where(created_branch_id: branch_ids).group(:created_branch_id).count

          {
            branches: branch_ids.to_h do |branch_id|
              [
                branch_id,
                {
                  customer_profiles_created: customer_acquisition.fetch(branch_id, 0),
                  orders: order_counts.fetch(branch_id, 0),
                  gross_sales_vnd: gross_sales.fetch(branch_id, 0),
                  loyalty_redemption_vnd: loyalty_redemptions.fetch(branch_id, 0),
                  successful_payment_vnd: successful_payments.fetch(branch_id, 0),
                  refunded_vnd: refunds.fetch(branch_id, 0)
                }.freeze
              ]
            end.freeze,
            totals: {
              active_customers: Customers::Infrastructure::Persistence::CustomerProfileRecord
                .where(organization_id: organization_ids, lifecycle_status: "active").count,
              open_privacy_cases: Customers::Infrastructure::Persistence::CustomerPrivacyCaseRecord
                .where(organization_id: organization_ids, status: %w[received verifying approved]).count,
              outstanding_loyalty_points: Loyalty::Infrastructure::Persistence::LoyaltyAccountRecord
                .where(organization_id: organization_ids).sum(:points_balance)
            }.freeze
          }.freeze
        end
      end
    end
  end
end
