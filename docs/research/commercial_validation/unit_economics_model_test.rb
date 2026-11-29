# frozen_string_literal: true

# All numbers in this file are synthetic test fixtures. They are not AFTER FOUR
# evidence, supplier prices, approved Recipe/BOM values, or canonical inputs.

require "minitest/autorun"
require_relative "unit_economics_model"

class UnitEconomicsModelTest < Minitest::Test
  Model = AfterFour::CommercialValidation

  def reference(classification:, amount:, source: "SYNTHETIC-TEST",
                currency: "VND", effective_from: "2026-01-01", effective_to: nil)
    Model::PriceReference.new(
      classification: classification,
      amount: amount,
      currency: amount.nil? ? nil : currency,
      source_reference: source,
      effective_from: amount.nil? ? nil : effective_from,
      effective_to: effective_to
    )
  end

  def line(label:, classification:, amount:, pack: 1, conversion: 1, consumed: 1,
           waste: 0, waste_source: "SYNTHETIC-WASTE")
    Model::CostLine.new(
      label: label,
      role: "INGREDIENT",
      price: reference(classification: classification, amount: amount),
      purchase_quantity: pack,
      purchase_unit: "item",
      preparation_units_per_purchase_unit: conversion,
      preparation_unit: "item",
      consumed_quantity: consumed,
      waste_quantity: waste,
      waste_source_reference: waste_source
    )
  end

  def identity(sourcing_method: "MAKE_IN_HOUSE")
    Model::CombinationIdentity.new(
      product: "Synthetic Product",
      variant: "Synthetic Variant",
      sourcing_method: sourcing_method,
      channel_scope: "Dine-in + Takeaway",
      price_scope: "Synthetic scope"
    )
  end

  def scenario(lines:, portions: 1, selling_amount: 100,
               selling_classification: "SCENARIO_ASSUMPTION",
               sourcing_method: "MAKE_IN_HOUSE", costing_date: "2026-06-01")
    Model::UnitEconomicsScenario.new(
      identity: identity(sourcing_method: sourcing_method),
      lines: lines,
      saleable_portions: portions,
      selling_price: reference(classification: selling_classification, amount: selling_amount),
      costing_date: costing_date
    )
  end

  def test_asserted_cost_input_never_becomes_verified_actual
    result = Model::UnitEconomicsScenario.new(
      identity: identity,
      lines: [
        line(label: "synthetic ingredient", classification: "ASSERTED_COST_INPUT", amount: 120, pack: 1, conversion: 1, consumed: 1),
        Model::CostLine.new(
          label: "synthetic packaging",
          role: "PACKAGING",
          price: reference(classification: "ASSERTED_COST_INPUT", amount: 80),
          purchase_quantity: 1,
          purchase_unit: "item",
          preparation_units_per_purchase_unit: 1,
          preparation_unit: "item",
          consumed_quantity: 1,
          waste_quantity: 0,
          waste_source_reference: "SYNTHETIC-WASTE"
        )
      ],
      saleable_portions: 4,
      selling_price: reference(classification: "SCENARIO_ASSUMPTION", amount: 100),
      costing_date: "2026-06-01"
    ).calculate

    assert result.complete?
    refute result.verified_actual?
    assert_equal "ASSERTED_COST_INPUT", result.cost_classification
    assert_equal "SCENARIO_ASSUMPTION", result.margin_classification
    assert_equal "SCENARIO_ASSUMPTION", result.result_classification
    assert_equal BigDecimal("50"), result.unit_cost
    assert_equal BigDecimal("50"), result.gross_profit
    assert_equal BigDecimal("0.5"), result.gross_margin_rate
  end

  def test_public_or_provisional_input_can_never_be_reported_as_verified_actual
    result = Model::UnitEconomicsScenario.new(
      identity: identity,
      lines: [line(label: "public benchmark", classification: "PUBLIC_REFERENCE_PRICE", amount: 100)],
      saleable_portions: 1,
      selling_price: reference(classification: "PROVISIONAL_ESTIMATE", amount: 200),
      costing_date: "2026-06-01"
    ).calculate

    refute result.verified_actual?
    assert_equal "PUBLIC_REFERENCE_PRICE", result.cost_classification
    assert_equal "PROVISIONAL_ESTIMATE", result.result_classification
    assert_equal ["PROVISIONAL_ESTIMATE", "PUBLIC_REFERENCE_PRICE"], result.input_classifications
  end

  def test_scenario_assumption_is_the_most_cautious_result_classification
    result = Model::UnitEconomicsScenario.new(
      identity: identity,
      lines: [line(label: "assumed quantity", classification: "SCENARIO_ASSUMPTION", amount: 100)],
      saleable_portions: 1,
      selling_price: reference(classification: "ASSERTED_COST_INPUT", amount: 200),
      costing_date: "2026-06-01"
    ).calculate

    assert_equal "SCENARIO_ASSUMPTION", result.result_classification
    assert_equal "SCENARIO_ASSUMPTION", result.cost_classification
    refute result.verified_actual?
  end

  def test_missing_input_blocks_calculation
    result = Model::UnitEconomicsScenario.new(
      identity: identity,
      lines: [line(label: "unknown ingredient", classification: "MISSING_INPUT", amount: nil)],
      saleable_portions: 1,
      selling_price: reference(classification: "PROVISIONAL_ESTIMATE", amount: 200),
      costing_date: "2026-06-01"
    ).calculate

    refute result.complete?
    assert_equal "MISSING_INPUT", result.status
    assert_nil result.unit_cost
    assert_equal ["unknown ingredient"], result.missing_lines
  end

  def test_unit_conversion
    converted = Model::CostLine.new(
      label: "synthetic 1 kg package",
      role: "INGREDIENT",
      price: reference(classification: "PUBLIC_REFERENCE_PRICE", amount: 100_000),
      purchase_quantity: 1,
      purchase_unit: "kg",
      preparation_units_per_purchase_unit: 1_000,
      preparation_unit: "g",
      consumed_quantity: 25,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE"
    )
    result = Model::UnitEconomicsScenario.new(
      identity: identity,
      lines: [converted],
      saleable_portions: 5,
      selling_price: reference(classification: "SCENARIO_ASSUMPTION", amount: 10_000),
      costing_date: "2026-06-01"
    ).calculate

    assert_equal BigDecimal("2500"), result.batch_cost
    assert_equal BigDecimal("500"), result.unit_cost
  end

  def test_zero_saleable_portions_fail_closed
    error = assert_raises(Model::InvalidInput) do
      Model::UnitEconomicsScenario.new(
        identity: identity,
        lines: [line(label: "synthetic", classification: "SCENARIO_ASSUMPTION", amount: 1)],
        saleable_portions: 0,
        selling_price: reference(classification: "SCENARIO_ASSUMPTION", amount: 2),
        costing_date: "2026-06-01"
      )
    end

    assert_equal "saleable_portions must be greater than zero", error.message
  end

  def test_zero_selling_price_fails_closed_as_unresolved_policy
    scenario = Model::UnitEconomicsScenario.new(
      identity: identity,
      lines: [line(label: "synthetic", classification: "SCENARIO_ASSUMPTION", amount: 1)],
      saleable_portions: 1,
      selling_price: reference(classification: "SCENARIO_ASSUMPTION", amount: 0),
      costing_date: "2026-06-01"
    )

    error = assert_raises(Model::InvalidInput) { scenario.calculate }
    assert_match(/zero\/free-item policy is unresolved/, error.message)
  end

  def test_non_finite_amount_fails_closed
    error = assert_raises(Model::InvalidInput) do
      reference(classification: "SCENARIO_ASSUMPTION", amount: "NaN")
    end

    assert_equal "amount must be finite", error.message
  end

  def test_currency_mismatch_fails_closed
    eur = Model::PriceReference.new(
      classification: "PUBLIC_REFERENCE_PRICE",
      amount: 2,
      currency: "EUR",
      source_reference: "SYNTHETIC-TEST",
      effective_from: "2026-01-01"
    )
    scenario = Model::UnitEconomicsScenario.new(
      lines: [
        Model::CostLine.new(
          label: "synthetic",
          role: "OTHER_DIRECT",
          price: eur,
          purchase_quantity: 1,
          purchase_unit: "item",
          preparation_units_per_purchase_unit: 1,
          preparation_unit: "item",
          consumed_quantity: 1,
          waste_quantity: 0,
          waste_source_reference: "SYNTHETIC-WASTE"
        )
      ],
      saleable_portions: 1,
      selling_price: reference(classification: "SCENARIO_ASSUMPTION", amount: 100),
      identity: identity,
      costing_date: "2026-06-01"
    )

    assert_raises(Model::InvalidInput) { scenario.calculate }
  end

  def test_sensitivity_comparison
    baseline = Model::UnitEconomicsScenario.new(
      identity: identity,
      lines: [line(label: "baseline", classification: "SCENARIO_ASSUMPTION", amount: 50)],
      saleable_portions: 1,
      selling_price: reference(classification: "SCENARIO_ASSUMPTION", amount: 100),
      costing_date: "2026-06-01"
    ).calculate
    alternative = Model::UnitEconomicsScenario.new(
      identity: identity,
      lines: [line(label: "alternative", classification: "SCENARIO_ASSUMPTION", amount: 60)],
      saleable_portions: 1,
      selling_price: reference(classification: "SCENARIO_ASSUMPTION", amount: 100),
      costing_date: "2026-06-01"
    ).calculate

    comparison = Model::ScenarioComparator.compare(
      baseline: baseline,
      alternatives: { "higher input" => alternative }
    ).first

    assert_equal BigDecimal("10"), comparison.unit_cost_delta
    assert_equal BigDecimal("-0.1"), comparison.gross_margin_rate_delta
  end

  def test_representative_make_scenario_preserves_waste_yield_packaging_tax_and_roles
    ingredient = Model::CostLine.new(
      label: "synthetic ingredient",
      role: "INGREDIENT",
      price: reference(classification: "PUBLIC_REFERENCE_PRICE", amount: 100_000),
      purchase_quantity: 1,
      purchase_unit: "kg",
      preparation_units_per_purchase_unit: 1_000,
      preparation_unit: "g",
      consumed_quantity: 110,
      waste_quantity: 10,
      waste_source_reference: "SYNTHETIC-WASTE",
      yield_quantity: 100,
      allocation_method: "BATCH_DIVIDED_BY_SALEABLE_PORTIONS"
    )
    packaging = Model::CostLine.new(
      label: "synthetic dine-in packaging",
      role: "PACKAGING",
      price: reference(classification: "PROVISIONAL_ESTIMATE", amount: 500),
      purchase_quantity: 1,
      purchase_unit: "item",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "item",
      consumed_quantity: 5,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE",
      channel_scope: "DINE_IN"
    )
    tax = Model::CostLine.new(
      label: "synthetic tax component",
      role: "TAX",
      price: reference(classification: "SCENARIO_ASSUMPTION", amount: 1_000),
      purchase_quantity: 1,
      purchase_unit: "batch",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "batch",
      consumed_quantity: 1,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE"
    )

    result = scenario(lines: [ingredient, packaging, tax], portions: 5, selling_amount: 10_000).calculate

    assert_equal BigDecimal("11000"), result.cost_by_role.fetch("INGREDIENT")
    assert_equal BigDecimal("2500"), result.cost_by_role.fetch("PACKAGING")
    assert_equal BigDecimal("1000"), result.cost_by_role.fetch("TAX")
    assert_equal BigDecimal("2900"), result.unit_cost
    assert_equal BigDecimal("10"), ingredient.waste_quantity
    assert_equal BigDecimal("100"), ingredient.yield_quantity
    assert_equal "DINE_IN", packaging.channel_scope
    assert_equal "SCENARIO_ASSUMPTION", result.result_classification
  end

  def test_representative_buy_scenario_preserves_finished_cost_freight_tax_discount_loss_and_packaging
    finished = Model::CostLine.new(
      label: "synthetic finished product",
      role: "BUY_FINISHED",
      price: reference(classification: "PUBLIC_REFERENCE_PRICE", amount: 200_000),
      purchase_quantity: 10,
      purchase_unit: "item",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "item",
      consumed_quantity: 10,
      waste_quantity: 1,
      waste_source_reference: "SYNTHETIC-WASTE",
      yield_quantity: 9,
      allocation_method: "BATCH_DIVIDED_BY_SALEABLE_PORTIONS"
    )
    freight = Model::CostLine.new(
      label: "synthetic freight",
      role: "FREIGHT",
      price: reference(classification: "PROVISIONAL_ESTIMATE", amount: 20_000),
      purchase_quantity: 1,
      purchase_unit: "delivery",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "delivery",
      consumed_quantity: 1,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE"
    )
    tax = Model::CostLine.new(
      label: "synthetic tax",
      role: "TAX",
      price: reference(classification: "SCENARIO_ASSUMPTION", amount: 10_000),
      purchase_quantity: 1,
      purchase_unit: "transaction",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "transaction",
      consumed_quantity: 1,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE"
    )
    discount = Model::CostLine.new(
      label: "synthetic discount",
      role: "DISCOUNT",
      price: reference(classification: "SCENARIO_ASSUMPTION", amount: 5_000),
      purchase_quantity: 1,
      purchase_unit: "transaction",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "transaction",
      consumed_quantity: 1,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE"
    )
    packaging = Model::CostLine.new(
      label: "synthetic takeaway packaging",
      role: "PACKAGING",
      price: reference(classification: "PUBLIC_REFERENCE_PRICE", amount: 1_000),
      purchase_quantity: 1,
      purchase_unit: "item",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "item",
      consumed_quantity: 9,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE",
      channel_scope: "TAKEAWAY"
    )

    result = scenario(
      lines: [finished, freight, tax, discount, packaging],
      portions: 9,
      selling_amount: 40_000,
      sourcing_method: "BUY_FINISHED"
    ).calculate

    assert_equal "BUY_FINISHED", result.identity.sourcing_method
    assert_equal BigDecimal("-5000"), result.cost_by_role.fetch("DISCOUNT")
    assert_equal BigDecimal("234000"), result.batch_cost
    assert_equal BigDecimal("26000"), result.unit_cost
    assert_equal "TAKEAWAY", packaging.channel_scope
    assert_equal BigDecimal("1"), finished.waste_quantity
  end

  def test_effective_dates_are_enforced
    dated = Model::CostLine.new(
      label: "expired synthetic reference",
      role: "OTHER_DIRECT",
      price: reference(
        classification: "PUBLIC_REFERENCE_PRICE",
        amount: 10,
        effective_from: "2026-01-01",
        effective_to: "2026-03-31"
      ),
      purchase_quantity: 1,
      purchase_unit: "item",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "item",
      consumed_quantity: 1,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE"
    )

    error = assert_raises(Model::InvalidInput) do
      scenario(lines: [dated], costing_date: "2026-06-01").calculate
    end
    assert_equal "every price must be effective on costing_date", error.message
  end

  def test_inconsistent_yield_and_waste_fail_closed
    error = assert_raises(Model::InvalidInput) do
      Model::CostLine.new(
        label: "inconsistent synthetic yield",
        role: "INGREDIENT",
        price: reference(classification: "SCENARIO_ASSUMPTION", amount: 1),
        purchase_quantity: 1,
        purchase_unit: "kg",
        preparation_units_per_purchase_unit: 1_000,
        preparation_unit: "g",
        consumed_quantity: 100,
        waste_quantity: 10,
        waste_source_reference: "SYNTHETIC-WASTE",
        yield_quantity: 95
      )
    end

    assert_equal "yield_quantity must equal consumed_quantity minus waste_quantity", error.message
  end

  def test_omitted_waste_fails_closed
    error = assert_raises(Model::InvalidInput) do
      Model::CostLine.new(
        label: "unknown waste",
        role: "INGREDIENT",
        price: reference(classification: "SCENARIO_ASSUMPTION", amount: 10),
        purchase_quantity: 1,
        purchase_unit: "item",
        preparation_units_per_purchase_unit: 1,
        preparation_unit: "item",
        consumed_quantity: 1
      )
    end

    assert_match(/waste_quantity is required/, error.message)
  end

  def test_explicit_zero_and_positive_waste_are_distinct
    zero = line(label: "explicit zero", classification: "SCENARIO_ASSUMPTION", amount: 10, waste: 0)
    positive = line(
      label: "positive waste",
      classification: "SCENARIO_ASSUMPTION",
      amount: 10,
      consumed: 2,
      waste: 1
    )

    assert_equal BigDecimal("0"), zero.waste_quantity
    assert_equal BigDecimal("1"), zero.yield_quantity
    assert_equal BigDecimal("1"), positive.waste_quantity
    assert_equal BigDecimal("1"), positive.yield_quantity
    assert_equal "SYNTHETIC-WASTE", zero.waste_source_reference
  end

  def test_explicit_zero_without_waste_source_fails_closed
    error = assert_raises(Model::InvalidInput) do
      Model::CostLine.new(
        label: "unsupported zero waste",
        role: "INGREDIENT",
        price: reference(classification: "SCENARIO_ASSUMPTION", amount: 10),
        purchase_quantity: 1,
        purchase_unit: "item",
        preparation_units_per_purchase_unit: 1,
        preparation_unit: "item",
        consumed_quantity: 1,
        waste_quantity: 0
      )
    end

    assert_equal "waste_source_reference is required", error.message
  end

  def test_verified_actual_classification_cannot_be_forged
    error = assert_raises(Model::InvalidInput) do
      reference(classification: "VERIFIED_ACTUAL_COST", amount: 10, source: "CALLER-CLAIM")
    end

    assert_equal "unknown price classification", error.message
  end

  def test_unsupported_allocation_methods_fail_closed
    %w[DIRECT_TO_VARIANT SHARED_COMPONENT].each do |method|
      error = assert_raises(Model::InvalidInput) do
        Model::CostLine.new(
          label: "unsupported allocation",
          role: "OTHER_DIRECT",
          price: reference(classification: "SCENARIO_ASSUMPTION", amount: 10),
          purchase_quantity: 1,
          purchase_unit: "item",
          preparation_units_per_purchase_unit: 1,
          preparation_unit: "item",
          consumed_quantity: 1,
          waste_quantity: 0,
          waste_source_reference: "SYNTHETIC-WASTE",
          allocation_method: method
        )
      end
      assert_match(/unsupported allocation_method/, error.message)
    end
  end

  def test_incompatible_and_ambiguous_units_fail_closed
    error = assert_raises(Model::InvalidInput) do
      Model::CostLine.new(
        label: "ambiguous case conversion",
        role: "BUY_FINISHED",
        price: reference(classification: "SCENARIO_ASSUMPTION", amount: 10),
        purchase_quantity: 1,
        purchase_unit: "case",
        preparation_units_per_purchase_unit: 12,
        preparation_unit: "item",
        consumed_quantity: 1,
        waste_quantity: 0,
        waste_source_reference: "SYNTHETIC-WASTE"
      )
    end

    assert_match(/unsupported or ambiguous unit conversion/, error.message)
  end

  def test_known_conversion_requires_exact_factor
    error = assert_raises(Model::InvalidInput) do
      Model::CostLine.new(
        label: "incorrect kg conversion",
        role: "INGREDIENT",
        price: reference(classification: "SCENARIO_ASSUMPTION", amount: 10),
        purchase_quantity: 1,
        purchase_unit: "kg",
        preparation_units_per_purchase_unit: 100,
        preparation_unit: "g",
        consumed_quantity: 1,
        waste_quantity: 0,
        waste_source_reference: "SYNTHETIC-WASTE"
      )
    end

    assert_match(/must equal 1000/, error.message)
  end

  def test_excessive_discount_cannot_create_negative_cost_or_margin_above_100_percent
    positive = Model::CostLine.new(
      label: "positive cost",
      role: "OTHER_DIRECT",
      price: reference(classification: "SCENARIO_ASSUMPTION", amount: 10),
      purchase_quantity: 1,
      purchase_unit: "item",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "item",
      consumed_quantity: 1,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE"
    )
    discount = Model::CostLine.new(
      label: "excessive discount",
      role: "DISCOUNT",
      price: reference(classification: "SCENARIO_ASSUMPTION", amount: 20),
      purchase_quantity: 1,
      purchase_unit: "item",
      preparation_units_per_purchase_unit: 1,
      preparation_unit: "item",
      consumed_quantity: 1,
      waste_quantity: 0,
      waste_source_reference: "SYNTHETIC-WASTE"
    )

    error = assert_raises(Model::InvalidInput) do
      scenario(lines: [positive, discount], selling_amount: 100).calculate
    end
    assert_equal "aggregate batch cost must not be negative", error.message
  end
end
