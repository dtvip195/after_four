# frozen_string_literal: true

require "minitest/autorun"
require_relative "management_reporting_model"

class ManagementReportingModelTest < Minitest::Test
  Model = AfterFour::CommercialValidation

  def verified_classifications
    Model::ManagementReportingScenario::REQUIRED_INPUTS.to_h do |name|
      [ name, "VERIFIED_INTERNAL_SOURCE" ]
    end
  end

  def scenario(classifications: verified_classifications, **overrides)
    Model::ManagementReportingScenario.new(
      gross_sales: 100_000,
      discounts: 10_000,
      refunds: 5_000,
      cancellation_reversals: 0,
      completed_order_count: 2,
      cancelled_order_count: 1,
      cash_receipts: 40_000,
      bank_transfer_receipts: 50_000,
      cogs: 30_000,
      operating_expenses: 10_000,
      input_classifications: classifications,
      **overrides
    )
  end

  def test_calculation_separates_order_revenue_from_payment_receipts
    result = scenario.calculate

    assert_equal "COMPLETE_MANAGEMENT_REPORT", result.status
    assert_equal "85000.0", result.net_sales.to_s("F")
    assert_equal "90000.0", result.total_receipts.to_s("F")
    assert_equal "5000.0", result.unreconciled_payment_difference.to_s("F")
    assert_equal "42500.0", result.average_order_value.to_s("F")
    assert_equal "55000.0", result.gross_profit.to_s("F")
    assert_equal "45000.0", result.estimated_net_operating_profit.to_s("F")
  end

  def test_cancellation_count_does_not_reduce_revenue_without_an_explicit_reversal
    result = scenario(cancelled_order_count: 99).calculate

    assert_equal "85000.0", result.net_sales.to_s("F")
    assert_equal 99, result.cancelled_order_count
  end

  def test_any_provisional_input_forces_management_estimate_classification
    classifications = verified_classifications.merge("operating_expenses" => "PROVISIONAL_ESTIMATE")
    result = scenario(classifications: classifications).calculate

    assert_equal "INTERNAL_MANAGEMENT_ESTIMATE", result.result_classification
    assert_includes result.limitations, "NOT_FORMAL_ACCOUNTING_PROFIT"
    assert_includes result.limitations, "NOT_AUDITED_PROFIT"
    assert_includes result.limitations, "NOT_AFTER_TAX_PROFIT"
  end

  def test_missing_input_fails_closed_without_profit_or_margin_results
    classifications = verified_classifications.merge("cogs" => "MISSING_INPUT")
    result = scenario(classifications: classifications, cogs: nil).calculate

    assert_equal "MISSING_INPUT", result.status
    assert_equal [ "cogs" ], result.missing_inputs
    assert_equal "85000.0", result.net_sales.to_s("F")
    assert_equal "90000.0", result.total_receipts.to_s("F")
    assert_equal "5000.0", result.unreconciled_payment_difference.to_s("F")
    assert_nil result.gross_profit
    assert_nil result.estimated_net_operating_profit
    assert_nil result.gross_margin_rate
    assert_nil result.estimated_operating_margin_rate
  end

  def test_missing_operating_expenses_preserves_supported_gross_profit_only
    classifications = verified_classifications.merge("operating_expenses" => "MISSING_INPUT")
    result = scenario(classifications: classifications, operating_expenses: nil).calculate

    assert_equal "55000.0", result.gross_profit.to_s("F")
    assert_nil result.estimated_net_operating_profit
    assert_nil result.estimated_operating_margin_rate
  end

  def test_callers_cannot_supply_an_accounting_or_after_tax_result_label
    error = assert_raises(ArgumentError) do
      scenario(presentation_label: "audited after-tax profit")
    end

    assert_includes error.message, "unknown keyword"
  end

  def test_classifications_are_defensively_copied_and_deeply_immutable
    classifications = verified_classifications.transform_values(&:dup)
    model = scenario(classifications: classifications)
    classifications.fetch("gross_sales").replace("MISSING_INPUT")

    result = model.calculate

    assert_equal "VERIFIED_INTERNAL_SOURCE", result.input_classifications.fetch("gross_sales")
    assert result.input_classifications.frozen?
    assert result.input_classifications.values.all?(&:frozen?)
    assert_raises(FrozenError) do
      result.input_classifications.fetch("gross_sales").replace("MISSING_INPUT")
    end
  end
end
