require "rails_helper"

RSpec.describe Inventory::Domain::ManagementCostReport do
  it "calculates management gross margin and contribution without hiding waste" do
    report = described_class.build(
      inventory: {
        actual_consumption_cost_vnd: "2400.0",
        actual_consumption_assurance: "verified_internal_source",
        waste_cost_vnd: "600.0",
        waste_cost_assurance: "verified_internal_source",
        product_consumption_costs: [ {
          catalog_variant_id: "variant-1", actual_consumption_cost_vnd: "2400.0",
          assurance: "verified_internal_source", consumption_count: 2
        } ]
      },
      sales: {
        gross_sales_vnd: "100000.0",
        allocated_successful_refunds_vnd: "20000.0",
        net_sales_vnd: "80000.0",
        sales_assurance: "verified_internal_source",
        sales_reason: "Synthetic authoritative sources",
        product_sales: [ {
          catalog_variant_id: "variant-1", gross_sales_vnd: "100000.0",
          allocated_successful_refunds_vnd: "20000.0", net_sales_vnd: "80000.0",
          source_order_item_count: 1
        } ]
      }
    )

    expect(report).to include(
      management_margin_vnd: "77600.0",
      management_margin_assurance: "verified_internal_source",
      management_contribution_after_waste_vnd: "77000.0",
      management_contribution_assurance: "verified_internal_source"
    )
    expect(report.fetch(:product_cost_visibility).first).to include(
      catalog_variant_id: "variant-1", management_margin_vnd: "77600.0",
      assurance: "verified_internal_source", consumption_count: 2,
      source_order_item_count: 1
    )
  end

  it "keeps margin unavailable when actual cost or sales evidence is missing" do
    report = described_class.build(
      inventory: {
        actual_consumption_cost_vnd: nil,
        actual_consumption_assurance: "missing_input",
        waste_cost_vnd: "0.0",
        waste_cost_assurance: "verified_internal_source",
        product_consumption_costs: []
      },
      sales: {
        gross_sales_vnd: "100000.0",
        allocated_successful_refunds_vnd: "0.0",
        net_sales_vnd: "100000.0",
        sales_assurance: "verified_internal_source",
        sales_reason: "Synthetic authoritative sources",
        product_sales: []
      }
    )

    expect(report).to include(
      management_margin_vnd: nil,
      management_margin_assurance: "missing_input",
      management_margin_reason: "Actual Inventory consumption cost contains unvalued evidence"
    )
  end
end
