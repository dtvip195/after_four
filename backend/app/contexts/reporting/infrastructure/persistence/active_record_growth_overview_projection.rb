module Reporting
  module Infrastructure
    module Persistence
      class ActiveRecordGrowthOverviewProjection
        include Application::Ports::GrowthOverviewProjection

        def initialize(
          order_metrics_query:,
          payment_metrics_query:,
          customer_metrics_query:,
          loyalty_metrics_query:
        )
          @order_metrics_query = order_metrics_query
          @payment_metrics_query = payment_metrics_query
          @customer_metrics_query = customer_metrics_query
          @loyalty_metrics_query = loyalty_metrics_query
        end

        def call(branch_ids:, organization_ids:)
          branch_metrics = branch_ids.to_h do |branch_id|
            [ branch_id, empty_branch_metrics ]
          end
          project_order_and_payment_metrics(branch_ids:, branch_metrics:)
          customer_metrics = customer_metrics_query.call(branch_ids:, organization_ids:)

          {
            branches: branch_ids.to_h do |branch_id|
              metrics = branch_metrics.fetch(branch_id)
              metrics[:customer_profiles_created] =
                customer_metrics.profiles_created_by_branch.fetch(branch_id, 0)
              [ branch_id, metrics.freeze ]
            end.freeze,
            totals: {
              active_customers: customer_metrics.active_customers,
              open_privacy_cases: customer_metrics.open_privacy_cases,
              outstanding_loyalty_points:
                loyalty_metrics_query.call(organization_ids: organization_ids)
            }.freeze
          }.freeze
        end

        private

        attr_reader :order_metrics_query, :payment_metrics_query,
          :customer_metrics_query, :loyalty_metrics_query

        def project_order_and_payment_metrics(branch_ids:, branch_metrics:)
          order_metrics_query.each_batch(branch_ids:) do |order_facts|
            payment_totals = payment_metrics_query.call(order_ids: order_facts.map(&:id))

            order_facts.each do |order|
              metrics = branch_metrics.fetch(order.branch_id)
              metrics[:orders] += 1
              unless order.status == "cancelled"
                metrics[:gross_sales_vnd] += order.gross_sales_vnd
                metrics[:loyalty_redemption_vnd] += order.loyalty_redemption_vnd
              end

              payment = payment_totals[order.id]
              next unless payment

              metrics[:successful_payment_vnd] += payment.successful_payment_vnd
              metrics[:refunded_vnd] += payment.refunded_vnd
            end
          end
        end

        def empty_branch_metrics
          {
            customer_profiles_created: 0,
            orders: 0,
            gross_sales_vnd: 0,
            loyalty_redemption_vnd: 0,
            successful_payment_vnd: 0,
            refunded_vnd: 0
          }
        end
      end
    end
  end
end
