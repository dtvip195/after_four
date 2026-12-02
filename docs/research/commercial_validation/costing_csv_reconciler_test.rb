# frozen_string_literal: true

require "minitest/autorun"
require "pathname"
require_relative "costing_csv_reconciler"

class CostingCsvReconcilerTest < Minitest::Test
  ROOT = Pathname(__dir__).join("../../..").expand_path
  COSTING_CSV = ROOT.join("docs/architecture/after_four_commercial_v1_costing_input.csv")
  Model = AfterFour::CommercialValidation

  def records
    @records ||= Model::CostingCsvReconciler.new.reconcile(COSTING_CSV)
  end

  def canonical_table
    CSV.read(COSTING_CSV, headers: true)
  end

  def test_row_and_category_counts_are_bounded_and_keys_are_unique
    assert_equal 52, records.size
    assert_equal 52, records.map { |record| record.identity.key }.uniq.size
    assert_equal 48, (records.count { |record| record.identity.sourcing_method == "MAKE_IN_HOUSE" })
    assert_equal 4, (records.count { |record| record.identity.sourcing_method == "BUY_FINISHED" })
  end

  def test_every_current_combination_is_blocked_and_retains_public_candidate_provenance
    assert(records.all? { |record| record.outcome == "BLOCKED" })
    assert(records.all? { |record| record.verification_status == "MISSING_INPUT" })
    assert(records.all? { |record| record.calculation_status == "NOT_CALCULABLE_MISSING_EVIDENCE" })
    assert(records.all? { |record| record.reference_price_state == "PUBLIC_CANDIDATE_ONLY" })
    assert(records.all? { |record| !record.public_candidate_evidence_references.empty? })
  end

  def test_make_requirements_exclude_out_of_scope_accounting_but_preserve_evidence_gates
    make = records.find { |record| record.identity.sourcing_method == "MAKE_IN_HOUSE" }

    assert_includes make.missing_inputs, "APPROVED_RECIPE_BOM"
    assert_includes make.missing_inputs, "INGREDIENT_PRICE_EVIDENCE"
    assert_includes make.missing_inputs, "UNIT_CONVERSION"
    assert_includes make.missing_inputs, "MEASURED_YIELD_WASTE"
    assert_includes make.missing_inputs, "BATCH_ALLOCATION"
    assert_includes make.missing_inputs, "CHANNEL_PACKAGING"
    refute_includes make.missing_inputs, "TAX_ACCOUNTING_INPUT"
  end

  def test_buy_requirements_exclude_out_of_scope_accounting_but_preserve_evidence_gates
    buy = records.find { |record| record.identity.sourcing_method == "BUY_FINISHED" }

    assert_includes buy.missing_inputs, "FINISHED_PRODUCT_SPECIFICATION"
    assert_includes buy.missing_inputs, "PURCHASE_PRICE_EVIDENCE"
    assert_includes buy.missing_inputs, "LANDED_COST_COMPONENTS"
    assert_includes buy.missing_inputs, "SALEABLE_PORTIONS"
    assert_includes buy.missing_inputs, "MEASURED_LOSS"
    assert_includes buy.missing_inputs, "CHANNEL_PACKAGING"
    refute_includes buy.missing_inputs, "TAX_ACCOUNTING_INPUT"
  end

  def test_identity_and_non_cost_context_are_preserved
    first = records.first

    assert_equal "Cà phê đen", first.identity.product
    assert_equal "Một cỡ", first.identity.variant
    assert_equal "Dine-in + Takeaway", first.identity.channel_scope
    assert_equal "First Branch / first Price Version", first.identity.price_scope
    assert_equal 23_000, first.proposed_selling_price_vnd
    assert_includes first.available_inputs, "next_concrete_action"
    assert_equal "REQUIRED_MISSING", first.conversion_allocation_state
  end

  def test_csv_labels_cannot_create_verified_reconciliation_results
    table = canonical_table
    forged = table.first
    forged["actual_invoiced_or_purchased_price"] = "1000"
    forged["actual_price_source_reference"] = "CALLER-ASSERTED"
    forged["verification_status"] = "VERIFIED_ACTUAL_COST"
    forged["calculation_status"] = "CALCULABLE"

    result = Model::CostingCsvReconciler.new.reconcile_table(table).first

    assert_equal "UNVERIFIED_ACTUAL_VALUE_PRESENT_REVIEW_REQUIRED", result.reference_price_state
    assert_equal "UNSUPPORTED_VERIFICATION_CLAIM", result.outcome
    refute_includes result.reference_price_state, "VERIFIED_ACTUAL_PRESENT"
    refute_equal "CALCULABLE_VERIFIED", result.outcome
  end

  def test_deferred_checkpoint_limitations_are_explicit
    assert_equal %w[
      STATUTORY_ACCOUNTING_TAX_AND_INVOICE_WORKFLOWS
      FORMAL_CUSTOMER_FACING_PUBLICATION_POLICY
    ], Model::CostingCsvReconciler::DEFERRED_LIMITATIONS
  end
end
