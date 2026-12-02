# frozen_string_literal: true

require "minitest/autorun"
require_relative "management_reporting_period_model"

class ManagementReportingPeriodModelTest < Minitest::Test
  Model = AfterFour::CommercialValidation
  CLASSIFICATION_FIELDS = Model::ManagementReportingPeriodModel::ORDER_CLASSIFICATION_KEYS

  def test_synthetic_period_reconciles_sales_receipts_costs_and_all_dimensions
    result = scenario.calculate

    assert_equal "COMPLETE_MANAGEMENT_REPORT", result.status
    assert_equal "SYNTHETIC_TEST_RESULT", result.result_classification
    assert_decimal "190000", result.gross_sales
    assert_decimal "10000", result.discounts
    assert_decimal "5000", result.refunds
    assert_decimal "40000", result.cancellation_reversals
    assert_decimal "135000", result.net_sales
    assert_equal 2, result.completed_order_count
    assert_equal 2, result.cancelled_order_count
    assert_decimal "67500", result.average_order_value

    assert_equal({ "Bánh croissant" => 1, "Cà phê muối" => 2 }, result.product_mix)
    assert_decimal "85000", result.channel_mix.fetch("DINE_IN").fetch(:net_sales)
    assert_decimal "50000", result.channel_mix.fetch("TAKEAWAY").fetch(:net_sales)
    assert_decimal "85000", result.time_of_day.fetch("BREAKFAST").fetch(:net_sales)
    assert_decimal "50000", result.time_of_day.fetch("AFTERNOON").fetch(:net_sales)
    assert_decimal "135000", result.daily_comparison.fetch("2026-12-01").fetch(:net_sales)
    assert_decimal "0", result.daily_comparison.fetch("2026-12-02").fetch(:net_sales)
    assert_decimal "135000", result.monthly_comparison.fetch("2026-12").fetch(:net_sales)

    assert_decimal "85000", result.receipt_by_method.fetch("CASH")
    assert_decimal "50000", result.receipt_by_method.fetch("BANK_TRANSFER")
    assert_decimal "0", result.receipt_by_method.fetch("MOBILE_WALLET")
    assert_decimal "135000", result.total_receipts
    assert_decimal "0", result.unreconciled_payment_difference
    assert_decimal "30000", result.ingredient_costs
    assert_decimal "7000", result.packaging_costs
    assert_decimal "20000", result.buy_finished_costs
    assert_decimal "57000", result.cogs
    assert_decimal "78000", result.gross_profit
    assert_decimal "0.577778", result.gross_margin_rate
    assert_decimal "20000", result.operating_expenses
    assert_decimal "58000", result.estimated_net_operating_profit
    assert_decimal "0.42963", result.estimated_operating_margin_rate
    assert_equal "SYNTHETIC_TEST_FIXTURE",
                 result.input_provenance.fetch(:adjustments).fetch("ADJ-REF-001").fetch(:classification)
    assert_equal "SYNTHETIC-ADJ-REF-001",
                 result.input_provenance.fetch(:adjustments).fetch("ADJ-REF-001").fetch(:evidence_reference)
    assert_equal 64, result.input_digest.length
    assert result.frozen?
    assert result.policy_version.frozen?
    assert result.dataset_evidence_reference.frozen?
    assert result.input_provenance.frozen?
    assert result.product_mix.frozen?
    assert result.channel_mix.values.all?(&:frozen?)
    assert_raises(FrozenError) { result.dataset_evidence_reference << "-MUTATED" }
  end

  def test_cancelled_count_never_reduces_revenue_without_explicit_recognized_reversal
    row = order_rows.fetch(2).merge(gross_sales: 1)

    error = assert_raises(ArgumentError) { scenario(order_rows: order_rows.tap { |rows| rows[2] = row }) }

    assert_includes error.message, "unrecognized cancellation must contribute zero amounts"
  end

  def test_recognized_cancellation_requires_explicit_full_reversal
    error = assert_raises(ArgumentError) do
      scenario(adjustment_rows: adjustment_rows.reject { |row| row[:kind] == "CANCELLATION_REVERSAL" })
    end

    assert_includes error.message, "recognized cancellation requires an explicit reversal"

    partial = adjustment_rows.last.merge(amount: 30_000)
    error = assert_raises(ArgumentError) do
      scenario(adjustment_rows: adjustment_rows.tap { |rows| rows[-1] = partial })
    end
    assert_includes error.message, "recognized cancellation must fully reverse net sales"
  end

  def test_receipt_correction_requires_same_order_method_base_and_nonnegative_result
    bad_target = receipt_rows.fetch(1).merge(order_id: "ORD-002")
    error = assert_raises(ArgumentError) do
      scenario(receipt_rows: receipt_rows.tap { |rows| rows[1] = bad_target })
    end
    assert_includes error.message, "correction target mismatch"

    excessive = receipt_rows.fetch(1).merge(amount: 95_000)
    error = assert_raises(ArgumentError) do
      scenario(receipt_rows: receipt_rows.tap { |rows| rows[1] = excessive })
    end
    assert_includes error.message, "must not make a base receipt negative"

    temporarily_negative = receipt_rows
    temporarily_negative[1] = temporarily_negative.fetch(1).merge(amount: 100_000)
    temporarily_negative << receipt_row(
      "REC-001-C2", "ORD-001", "2026-12-01T10:00:00+07:00", "CASH", 10_000,
      direction: "CORRECTION_INCREASE", correction_of_receipt_id: "REC-001"
    )
    error = assert_raises(ArgumentError) do
      scenario(receipt_rows: temporarily_negative)
    end
    assert_includes error.message, "must not make a base receipt negative"
  end

  def test_cross_period_receipt_correction_uses_prior_correction_history
    receipts = [
      receipt_row(
        "REC-HISTORICAL", "ORD-001", "2026-11-29T08:00:00+07:00", "CASH", 100_000
      ),
      receipt_row(
        "REC-HISTORICAL-C1", "ORD-001", "2026-11-30T08:00:00+07:00", "CASH", 80_000,
        direction: "CORRECTION_DECREASE", correction_of_receipt_id: "REC-HISTORICAL"
      ),
      receipt_row(
        "REC-HISTORICAL-C2", "ORD-001", "2026-12-01T08:00:00+07:00", "CASH", 50_000,
        direction: "CORRECTION_DECREASE", correction_of_receipt_id: "REC-HISTORICAL"
      )
    ]

    error = assert_raises(ArgumentError) { scenario(receipt_rows: receipts) }

    assert_includes error.message, "must not make a base receipt negative"
  end

  def test_missing_actual_period_fails_closed_instead_of_reporting_zero
    result = Model::ManagementReportingPeriodModel.new(
      period_start: "2026-12-01T00:00:00+07:00",
      period_end: "2026-12-02T00:00:00+07:00",
      utc_offset: "+07:00",
      order_rows: [],
      adjustment_rows: [],
      receipt_rows: [],
      operating_expenses: {
        amount: nil, classification: "MISSING_INPUT", evidence_reference: "NONE_ACCEPTED"
      },
      supported_payment_methods: %w[CASH BANK_TRANSFER],
      dataset_status: "MISSING_INPUT",
      dataset_evidence_reference: "NONE_ACCEPTED",
      history_status: "MISSING_INPUT",
      history_evidence_reference: "NONE_ACCEPTED"
    ).calculate

    assert_equal "MISSING_INPUT", result.status
    assert_equal "MISSING_INPUT", result.result_classification
    assert_equal [ "actual_period_dataset" ], result.missing_inputs
    assert_nil result.gross_sales
    assert_nil result.completed_order_count
    assert_nil result.total_receipts
    assert_nil result.cogs
    assert_nil result.estimated_net_operating_profit
    refute_equal 0, result.net_sales
  end

  def test_missing_cogs_preserves_sales_but_blocks_profit_and_margin
    rows = order_rows
    row = rows.first.dup
    row[:ingredient_cost] = nil
    row[:input_classifications] = row.fetch(:input_classifications).merge(
      ingredient_cost: "MISSING_INPUT"
    )
    row[:evidence_references] = row.fetch(:evidence_references).merge(
      ingredient_cost: "NONE_ACCEPTED"
    )
    rows[0] = row

    result = scenario(order_rows: rows).calculate

    assert_equal "MISSING_INPUT", result.status
    assert_includes result.missing_inputs, "order:ORD-001:ingredient_cost"
    assert_decimal "135000", result.net_sales
    assert_nil result.ingredient_costs
    assert_nil result.cogs
    assert_nil result.gross_profit
    assert_nil result.gross_margin_rate
    assert_nil result.estimated_net_operating_profit
  end

  def test_period_is_half_open_and_uses_the_declared_reporting_offset
    row = adjustment_rows.first.merge(event_time: "2026-12-03T00:00:00+07:00")
    error = assert_raises(ArgumentError) do
      scenario(adjustment_rows: adjustment_rows.tap { |rows| rows[0] = row })
    end
    assert_includes error.message, "outside the half-open reporting period"

    error = assert_raises(ArgumentError) do
      scenario(period_start: "2026-12-01T00:00:00Z")
    end
    assert_includes error.message, "must use reporting utc_offset"

    error = assert_raises(ArgumentError) do
      scenario(
        utc_offset: "+09:00",
        period_start: "2026-12-01T00:00:00+09:00",
        period_end: "2026-12-03T00:00:00+09:00"
      )
    end
    assert_includes error.message, "must be +07:00"
  end

  def test_synthetic_dataset_cannot_be_relabelled_as_verified_or_mixed_with_actual_classification
    error = assert_raises(ArgumentError) do
      scenario(dataset_status: "COMPLETE_VERIFIED_PERIOD")
    end
    assert_includes error.message, "must not mix synthetic observations"

    rows = order_rows
    row = rows.first.dup
    row[:input_classifications] = row.fetch(:input_classifications).merge(
      gross_sales: "VERIFIED_INTERNAL_SOURCE"
    )
    rows[0] = row
    error = assert_raises(ArgumentError) { scenario(order_rows: rows) }
    assert_includes error.message, "evidence reference conflicts with classification"
  end

  def test_evidence_reference_must_match_missing_synthetic_or_verified_classification
    rows = order_rows
    row = rows.first.dup
    row[:evidence_references] = row.fetch(:evidence_references).merge(
      gross_sales: "ACTUAL-LOOKING-REFERENCE"
    )
    rows[0] = row
    error = assert_raises(ArgumentError) { scenario(order_rows: rows) }
    assert_includes error.message, "synthetic evidence must be explicitly labelled"

    receipts = receipt_rows
    receipts[0] = receipts.first.merge(evidence_reference: "NONE_ACCEPTED")
    error = assert_raises(ArgumentError) { scenario(receipt_rows: receipts) }
    assert_includes error.message, "synthetic evidence must be explicitly labelled"
  end

  def test_verified_period_requires_attributable_non_synthetic_dataset_evidence
    base = {
      period_start: "2026-12-01T00:00:00+07:00",
      period_end: "2026-12-02T00:00:00+07:00",
      utc_offset: "+07:00",
      order_rows: [],
      adjustment_rows: [],
      receipt_rows: [],
      operating_expenses: {
        amount: 0,
        classification: "VERIFIED_INTERNAL_SOURCE",
        evidence_reference: "EXPENSE-LEDGER-PERIOD-001"
      },
      supported_payment_methods: %w[CASH BANK_TRANSFER],
      dataset_status: "COMPLETE_VERIFIED_PERIOD",
      history_status: "COMPLETE_THROUGH_PERIOD_START",
      history_evidence_reference: "HISTORY-EVIDENCE-001"
    }

    [ "NONE_ACCEPTED", "SYNTHETIC-PERIOD-001" ].each do |reference|
      error = assert_raises(ArgumentError) do
        Model::ManagementReportingPeriodModel.new(
          **base, dataset_evidence_reference: reference
        )
      end
      assert_includes error.message, "requires an attributable dataset evidence reference"
    end

    result = Model::ManagementReportingPeriodModel.new(
      **base, dataset_evidence_reference: "PERIOD-EVIDENCE-001"
    ).calculate
    assert_equal "COMPLETE_MANAGEMENT_REPORT", result.status
    assert_equal "INTERNAL_MANAGEMENT_FIGURE", result.result_classification
    assert_decimal "0", result.net_sales

    error = assert_raises(ArgumentError) do
      Model::ManagementReportingPeriodModel.new(
        **base,
        dataset_evidence_reference: "PERIOD-EVIDENCE-001",
        history_status: "MISSING_INPUT",
        history_evidence_reference: "NONE_ACCEPTED"
      )
    end
    assert_includes error.message, "requires attributable complete-history evidence"
  end

  def test_refund_is_attributed_to_its_own_period_without_restating_original_order
    historical_order = order_row(
      order_id: "ORD-HISTORICAL", event_time: "2026-11-30T18:00:00+07:00",
      product_quantities: { "Cà phê muối" => 1 }, gross_sales: 100_000,
      ingredient_cost: 20_000
    )
    refund = adjustment_row(
      "ADJ-HISTORICAL-REFUND", "ORD-HISTORICAL", "2026-12-01T14:15:00+07:00",
      "REFUND", 5_000
    )

    result = scenario(
      order_rows: [ historical_order ], adjustment_rows: [ refund ], receipt_rows: []
    ).calculate

    assert_decimal "0", result.gross_sales
    assert_decimal "5000", result.refunds
    assert_decimal "-5000", result.net_sales
    assert_equal 0, result.completed_order_count
    assert_decimal "-5000", result.daily_comparison.fetch("2026-12-01").fetch(:net_sales)
    assert_decimal "-5000", result.time_of_day.fetch("AFTERNOON").fetch(:net_sales)

    future_order = historical_order.merge(event_time: "2026-12-04T18:00:00+07:00")
    error = assert_raises(ArgumentError) do
      scenario(order_rows: [ future_order ], adjustment_rows: [ refund ], receipt_rows: [])
    end
    assert_includes error.message, "precedes its source Order"

    cancelled_order = historical_order.merge(
      event_time: "2026-11-28T18:00:00+07:00", status: "CANCELLED_AFTER_RECOGNITION"
    )
    prior_refund = adjustment_row(
      "ADJ-PRIOR-REFUND", "ORD-HISTORICAL", "2026-11-30T14:15:00+07:00",
      "REFUND", 20_000
    )
    current_reversal = adjustment_row(
      "ADJ-CURRENT-REVERSAL", "ORD-HISTORICAL", "2026-12-01T14:15:00+07:00",
      "CANCELLATION_REVERSAL", 80_000
    )
    result = scenario(
      order_rows: [ cancelled_order ],
      adjustment_rows: [ prior_refund, current_reversal ],
      receipt_rows: []
    ).calculate
    assert_decimal "0", result.refunds
    assert_decimal "80000", result.cancellation_reversals
    assert_decimal "-80000", result.net_sales

    over_reversal = current_reversal.merge(amount: 100_000)
    error = assert_raises(ArgumentError) do
      scenario(
        order_rows: [ cancelled_order ],
        adjustment_rows: [ prior_refund, over_reversal ],
        receipt_rows: []
      )
    end
    assert_includes error.message, "deductions must not exceed gross sales"
  end

  def test_provisional_input_forces_estimate_and_rates_use_documented_rounding
    order = verified_order_row(
      order_id: "ORD-ACTUAL-001", event_time: "2026-12-01T08:00:00+07:00",
      product_quantities: { "Cà phê muối" => 1 }, gross_sales: 100_000,
      ingredient_cost: 20_000, packaging_cost: 10_000
    )
    refund = adjustment_row(
      "ADJ-ACTUAL-001", "ORD-ACTUAL-001", "2026-12-01T09:00:00+07:00",
      "REFUND", 10_000, classification: "PROVISIONAL_ESTIMATE",
      evidence_reference: "PROVISIONAL-REFUND-001"
    )
    receipt = receipt_row(
      "REC-ACTUAL-001", "ORD-ACTUAL-001", "2026-12-01T08:05:00+07:00",
      "CASH", 90_000, classification: "VERIFIED_INTERNAL_SOURCE",
      evidence_reference: "RECEIPT-EVIDENCE-001"
    )

    result = Model::ManagementReportingPeriodModel.new(
      period_start: "2026-12-01T00:00:00+07:00",
      period_end: "2026-12-02T00:00:00+07:00",
      utc_offset: "+07:00",
      order_rows: [ order ],
      adjustment_rows: [ refund ],
      receipt_rows: [ receipt ],
      operating_expenses: {
        amount: 10_000,
        classification: "VERIFIED_INTERNAL_SOURCE",
        evidence_reference: "EXPENSE-EVIDENCE-001"
      },
      supported_payment_methods: %w[CASH BANK_TRANSFER],
      dataset_status: "COMPLETE_VERIFIED_PERIOD",
      dataset_evidence_reference: "PERIOD-EVIDENCE-001",
      history_status: "COMPLETE_THROUGH_PERIOD_START",
      history_evidence_reference: "HISTORY-EVIDENCE-001"
    ).calculate

    assert_equal "INTERNAL_MANAGEMENT_ESTIMATE", result.result_classification
    assert_decimal "0.666667", result.gross_margin_rate
    assert_decimal "0.555556", result.estimated_operating_margin_rate
    assert_equal "PROVISIONAL_ESTIMATE",
                 result.input_provenance.fetch(:adjustments).fetch("ADJ-ACTUAL-001").fetch(:classification)
  end

  def test_constructor_defensively_copies_and_deeply_freezes_inputs
    rows = order_rows
    model = scenario(order_rows: rows)
    rows.first.fetch(:product_quantities)["Cà phê muối"] = 99

    result = model.calculate

    assert_equal 2, result.product_mix.fetch("Cà phê muối")
    assert_raises(FrozenError) do
      result.product_mix["Cà phê muối"] = 3
    end
  end

  private

  def scenario(**overrides)
    Model::ManagementReportingPeriodModel.new(
      period_start: "2026-12-01T00:00:00+07:00",
      period_end: "2026-12-03T00:00:00+07:00",
      utc_offset: "+07:00",
      order_rows: order_rows,
      adjustment_rows: adjustment_rows,
      receipt_rows: receipt_rows,
      operating_expenses: synthetic_expenses,
      supported_payment_methods: %w[CASH BANK_TRANSFER MOBILE_WALLET],
      dataset_status: "SYNTHETIC_TEST_FIXTURE",
      dataset_evidence_reference: "SYNTHETIC-MRP-PERIOD-001",
      history_status: "SYNTHETIC_COMPLETE_HISTORY",
      history_evidence_reference: "SYNTHETIC-HISTORY-COMPLETE-001",
      **overrides
    )
  end

  def order_rows
    [
      order_row(
        order_id: "ORD-001", event_time: "2026-12-01T08:00:00+07:00",
        channel: "DINE_IN", product_quantities: { "Cà phê muối" => 2 },
        gross_sales: 100_000, discounts: 10_000,
        ingredient_cost: 20_000, packaging_cost: 2_000
      ),
      order_row(
        order_id: "ORD-002", event_time: "2026-12-01T15:00:00+07:00",
        channel: "TAKEAWAY", product_quantities: { "Bánh croissant" => 1 },
        gross_sales: 50_000, ingredient_cost: 0, packaging_cost: 5_000,
        buy_finished_cost: 20_000
      ),
      order_row(
        order_id: "ORD-003", event_time: "2026-12-01T20:00:00+07:00",
        status: "CANCELLED_UNRECOGNIZED", channel: "TAKEAWAY",
        product_quantities: { "Muffin" => 1 }
      ),
      order_row(
        order_id: "ORD-004", event_time: "2026-12-02T11:00:00+07:00",
        status: "CANCELLED_AFTER_RECOGNITION", channel: "DINE_IN",
        product_quantities: { "Trà đào cam sả" => 1 }, gross_sales: 40_000,
        ingredient_cost: 10_000
      )
    ]
  end

  def order_row(order_id:, event_time:, product_quantities:, status: "COMPLETED",
                channel: "DINE_IN", gross_sales: 0, discounts: 0,
                ingredient_cost: 0, packaging_cost: 0, buy_finished_cost: 0)
    {
      order_id: order_id,
      event_time: event_time,
      status: status,
      channel: channel,
      product_quantities: product_quantities,
      gross_sales: gross_sales,
      discounts: discounts,
      ingredient_cost: ingredient_cost,
      packaging_cost: packaging_cost,
      buy_finished_cost: buy_finished_cost,
      input_classifications: CLASSIFICATION_FIELDS.to_h do |field|
        [ field, "SYNTHETIC_TEST_FIXTURE" ]
      end,
      evidence_references: CLASSIFICATION_FIELDS.to_h do |field|
        [ field, "SYNTHETIC-#{order_id}-#{field}" ]
      end
    }
  end

  def adjustment_rows
    [
      adjustment_row(
        "ADJ-REF-001", "ORD-001", "2026-12-01T08:30:00+07:00", "REFUND", 5_000
      ),
      adjustment_row(
        "ADJ-CAN-004", "ORD-004", "2026-12-02T11:00:00+07:00",
        "CANCELLATION_REVERSAL", 40_000
      )
    ]
  end

  def adjustment_row(adjustment_id, order_id, event_time, kind, amount,
                     classification: "SYNTHETIC_TEST_FIXTURE", evidence_reference: nil)
    {
      adjustment_id: adjustment_id,
      order_id: order_id,
      event_time: event_time,
      kind: kind,
      amount: amount,
      classification: classification,
      evidence_reference: evidence_reference || "SYNTHETIC-#{adjustment_id}"
    }
  end

  def receipt_rows
    [
      receipt_row("REC-001", "ORD-001", "2026-12-01T08:05:00+07:00", "CASH", 90_000),
      receipt_row(
        "REC-001-C1", "ORD-001", "2026-12-01T09:00:00+07:00", "CASH", 5_000,
        direction: "CORRECTION_DECREASE", correction_of_receipt_id: "REC-001"
      ),
      receipt_row(
        "REC-002", "ORD-002", "2026-12-01T15:05:00+07:00", "BANK_TRANSFER", 50_000
      ),
      receipt_row(
        "REC-004", "ORD-004", "2026-12-02T10:55:00+07:00", "BANK_TRANSFER", 40_000
      ),
      receipt_row(
        "REC-004-C1", "ORD-004", "2026-12-02T11:05:00+07:00", "BANK_TRANSFER", 40_000,
        direction: "CORRECTION_DECREASE", correction_of_receipt_id: "REC-004"
      )
    ]
  end

  def receipt_row(receipt_id, order_id, event_time, method, amount, direction: "RECEIPT",
                  correction_of_receipt_id: nil, classification: "SYNTHETIC_TEST_FIXTURE",
                  evidence_reference: nil)
    {
      receipt_id: receipt_id,
      order_id: order_id,
      event_time: event_time,
      method: method,
      direction: direction,
      amount: amount,
      classification: classification,
      evidence_reference: evidence_reference || "SYNTHETIC-#{receipt_id}",
      correction_of_receipt_id: correction_of_receipt_id
    }
  end


  def verified_order_row(**attributes)
    row = order_row(**attributes)
    row.merge(
      input_classifications: CLASSIFICATION_FIELDS.to_h do |field|
        [ field, "VERIFIED_INTERNAL_SOURCE" ]
      end,
      evidence_references: CLASSIFICATION_FIELDS.to_h do |field|
        [ field, "ORDER-EVIDENCE-#{attributes.fetch(:order_id)}-#{field}" ]
      end
    )
  end

  def synthetic_expenses
    {
      amount: 20_000,
      classification: "SYNTHETIC_TEST_FIXTURE",
      evidence_reference: "SYNTHETIC-EXPENSE-001"
    }
  end

  def assert_decimal(expected, actual)
    assert_equal expected, actual.to_s("F").sub(/\.0\z/, "")
  end
end
