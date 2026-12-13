require "bigdecimal"

module Inventory
  module Domain
    class ManagementCostReport
      class << self
        def build(inventory:, sales:)
          report = inventory.merge(sales)
          report.merge(
            product_cost_visibility: product_visibility(inventory, sales),
            **margin_fields(inventory, sales)
          ).freeze
        end

        private

        def margin_fields(inventory, sales)
          unless verified?(inventory, :actual_consumption_assurance) &&
              verified?(sales, :sales_assurance)
            return {
              management_margin_vnd: nil,
              management_margin_assurance: "missing_input",
              management_margin_reason: missing_reason(inventory, sales),
              management_contribution_after_waste_vnd: nil,
              management_contribution_assurance: "missing_input"
            }
          end

          margin = decimal(sales.fetch(:net_sales_vnd)) -
            decimal(inventory.fetch(:actual_consumption_cost_vnd))
          contribution = if verified?(inventory, :waste_cost_assurance)
            margin - decimal(inventory.fetch(:waste_cost_vnd))
          end
          {
            management_margin_vnd: output(margin),
            management_margin_assurance: "verified_internal_source",
            management_margin_reason: "Net historical sales less actual Inventory consumption cost; management estimate, not accounting profit",
            management_contribution_after_waste_vnd: output(contribution),
            management_contribution_assurance: contribution ? "verified_internal_source" : "missing_input"
          }
        end

        def product_visibility(inventory, sales)
          costs = inventory.fetch(:product_consumption_costs).to_h do |item|
            [ item.fetch(:catalog_variant_id).to_s, item ]
          end
          product_sales = sales.fetch(:product_sales).to_h do |item|
            [ item.fetch(:catalog_variant_id).to_s, item ]
          end
          (costs.keys | product_sales.keys).sort.map do |variant_id|
            cost = costs[variant_id]
            revenue = product_sales[variant_id]
            available = cost && revenue && cost.fetch(:assurance) == "verified_internal_source"
            margin = if available
              decimal(revenue.fetch(:net_sales_vnd)) - decimal(cost.fetch(:actual_consumption_cost_vnd))
            end
            {
              catalog_variant_id: variant_id,
              gross_sales_vnd: revenue&.fetch(:gross_sales_vnd),
              allocated_successful_refunds_vnd: revenue&.fetch(:allocated_successful_refunds_vnd),
              net_sales_vnd: revenue&.fetch(:net_sales_vnd),
              actual_consumption_cost_vnd: cost&.fetch(:actual_consumption_cost_vnd),
              management_margin_vnd: output(margin),
              assurance: available ? "verified_internal_source" : "missing_input",
              source_order_item_count: revenue&.fetch(:source_order_item_count).to_i,
              consumption_count: cost&.fetch(:consumption_count).to_i
            }
          end
        end

        def missing_reason(inventory, sales)
          return sales.fetch(:sales_reason) unless verified?(sales, :sales_assurance)
          return "Actual Inventory consumption cost contains unvalued evidence" unless verified?(inventory, :actual_consumption_assurance)

          "Required management margin inputs are unavailable"
        end

        def verified?(source, key)
          source.fetch(key) == "verified_internal_source"
        end

        def decimal(value)
          BigDecimal(value.to_s)
        end

        def output(value)
          value&.to_s("F")
        end
      end
    end
  end
end
