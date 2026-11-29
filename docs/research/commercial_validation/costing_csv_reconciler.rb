# frozen_string_literal: true

# Read-only bounded snapshot of the canonical 52-row costing input. This file
# never writes the CSV and never promotes public candidates or caller-provided
# status labels to accepted or verified evidence. Exact 52-key inventory,
# complete CSV schema, scope mismatch, and rounding validation remain deferred.

require "csv"
require_relative "unit_economics_model"

module AfterFour
  module CommercialValidation
    ReconciliationRecord = Data.define(
      :row_number,
      :identity,
      :proposed_selling_price_vnd,
      :available_inputs,
      :missing_inputs,
      :reference_price_state,
      :conversion_allocation_state,
      :calculation_status,
      :verification_status,
      :outcome,
      :public_candidate_evidence_references,
      :next_action,
      :blocking_inputs
    )

    class CostingCsvReconciler
      EXPECTED_COUNT = 52
      EXPECTED_MAKE_COUNT = 48
      EXPECTED_BUY_COUNT = 4

      DEFERRED_LIMITATIONS = %w[
        EXACT_APPROVED_52_KEY_INVENTORY
        COMPLETE_CSV_HEADER_AND_ROW_SCHEMA
        SOURCING_CHANNEL_PRICE_SCOPE_MISMATCHES
        FORMAL_VND_ROUNDING_AND_PUBLICATION_POLICY
      ].freeze

      COMMON_AVAILABLE_FIELDS = %w[
        product
        approved_variant
        proposed_selling_price_vnd
        channel_scope
        price_scope
        buy_vs_make_decision
        public_candidate_evidence_references
        public_candidate_evidence_status
        remaining_evidence_classes
        future_calculation_eligibility
        next_concrete_action
        blocking_inputs
        calculation_status
        verification_status
      ].freeze

      MAKE_MISSING_REQUIREMENTS = {
        "APPROVED_RECIPE_BOM" => %w[recipe_or_bom_evidence_status],
        "INGREDIENT_PRICE_EVIDENCE" => %w[quoted_price actual_invoiced_or_purchased_price],
        "UNIT_CONVERSION" => %w[unit_conversion],
        "MEASURED_YIELD_WASTE" => %w[preparation_yield waste_quantity waste_or_remake_evidence],
        "BATCH_ALLOCATION" => %w[batch_output_quantity batch_allocation_method],
        "CHANNEL_PACKAGING" => %w[dine_in_packaging_identity takeaway_packaging_identity],
        "TAX_ACCOUNTING_INPUT" => %w[source_tax_information]
      }.freeze

      BUY_MISSING_REQUIREMENTS = {
        "FINISHED_PRODUCT_SPECIFICATION" => [],
        "PURCHASE_PRICE_EVIDENCE" => %w[quoted_price actual_invoiced_or_purchased_price],
        "LANDED_COST_COMPONENTS" => %w[freight delivery_cost landed_cost_basis],
        "SALEABLE_PORTIONS" => %w[batch_output_quantity],
        "MEASURED_LOSS" => %w[waste_quantity waste_or_remake_evidence],
        "CHANNEL_PACKAGING" => %w[dine_in_packaging_identity takeaway_packaging_identity],
        "TAX_ACCOUNTING_INPUT" => %w[source_tax_information]
      }.freeze

      def reconcile(path)
        reconcile_table(CSV.read(path, headers: true))
      end

      # Exposed for in-memory adversarial tests. This remains a bounded snapshot,
      # not evidence acceptance or exact approved-inventory reconciliation.
      def reconcile_table(table)
        raise InvalidInput, "table must be a CSV::Table" unless table.is_a?(CSV::Table)
        raise InvalidInput, "expected exactly 52 costing combinations" unless table.size == EXPECTED_COUNT

        records = table.each_with_index.map { |row, index| reconcile_row(row, index + 1) }
        validate_bounded_counts!(records)
        records.freeze
      end

      private

      def reconcile_row(row, row_number)
        identity = CombinationIdentity.new(
          product: row.fetch("product"),
          variant: row.fetch("approved_variant"),
          sourcing_method: row.fetch("buy_vs_make_decision"),
          channel_scope: row.fetch("channel_scope"),
          price_scope: row.fetch("price_scope")
        )
        requirements = if identity.sourcing_method == "MAKE_IN_HOUSE"
          MAKE_MISSING_REQUIREMENTS
        else
          BUY_MISSING_REQUIREMENTS
        end
        missing = requirements.filter_map do |name, fields|
          name if fields.empty? || fields.all? { |field| blank?(row[field]) } || explicitly_missing?(row, name)
        end

        ReconciliationRecord.new(
          row_number: row_number,
          identity: identity,
          proposed_selling_price_vnd: integer(row.fetch("proposed_selling_price_vnd"), "proposed_selling_price_vnd"),
          available_inputs: COMMON_AVAILABLE_FIELDS.select { |field| !blank?(row[field]) }.freeze,
          missing_inputs: missing.freeze,
          reference_price_state: reference_price_state(row),
          conversion_allocation_state: conversion_allocation_state(row),
          calculation_status: row.fetch("calculation_status").to_s.freeze,
          verification_status: row.fetch("verification_status").to_s.freeze,
          outcome: outcome(row),
          public_candidate_evidence_references: row.fetch("public_candidate_evidence_references").to_s.freeze,
          next_action: row.fetch("next_concrete_action").to_s.freeze,
          blocking_inputs: row.fetch("blocking_inputs").to_s.freeze
        ).freeze
      end

      def explicitly_missing?(row, requirement)
        status_field = case requirement
        when "APPROVED_RECIPE_BOM" then "recipe_or_bom_evidence_status"
        when "INGREDIENT_PRICE_EVIDENCE" then "ingredient_cost_evidence_status"
        when "CHANNEL_PACKAGING" then "packaging_cost_evidence_status"
        when "MEASURED_YIELD_WASTE", "MEASURED_LOSS" then "yield_waste_evidence_status"
        when "PURCHASE_PRICE_EVIDENCE" then "finished_product_purchase_cost_status"
        end
        status_field && row[status_field] == "MISSING_INPUT"
      end

      def reference_price_state(row)
        actual = !blank?(row["actual_invoiced_or_purchased_price"])
        quotation = !blank?(row["quoted_price"])
        public_candidate = !blank?(row["public_candidate_evidence_references"])

        return "UNVERIFIED_ACTUAL_VALUE_PRESENT_REVIEW_REQUIRED" if actual
        return "UNACCEPTED_QUOTATION_PRESENT" if quotation
        return "PUBLIC_CANDIDATE_ONLY" if public_candidate

        "NO_PRICE_REFERENCE"
      end

      def conversion_allocation_state(row)
        fields = %w[unit_conversion preparation_yield waste_quantity batch_output_quantity batch_allocation_method]
        fields.all? { |field| blank?(row[field]) } ? "REQUIRED_MISSING" : "PARTIAL_REVIEW_REQUIRED"
      end

      def outcome(row)
        return "BLOCKED" if row["verification_status"] == "MISSING_INPUT"
        return "BLOCKED" if row["calculation_status"].to_s.start_with?("NOT_CALCULABLE")
        return "UNSUPPORTED_VERIFICATION_CLAIM" if row["verification_status"] == "VERIFIED_ACTUAL_COST"

        "SCENARIO_ONLY_UNVERIFIED"
      end

      def validate_bounded_counts!(records)
        keys = records.map { |record| record.identity.key }
        raise InvalidInput, "duplicate Product/Variant combination" unless keys.uniq.size == records.size

        make_count = records.count { |record| record.identity.sourcing_method == "MAKE_IN_HOUSE" }
        buy_count = records.count { |record| record.identity.sourcing_method == "BUY_FINISHED" }
        unless make_count == EXPECTED_MAKE_COUNT && buy_count == EXPECTED_BUY_COUNT
          raise InvalidInput, "expected 48 MAKE and 4 BUY combinations"
        end
      end

      def blank?(value)
        value.nil? || value.strip.empty?
      end

      def integer(value, name)
        Integer(value, 10)
      rescue ArgumentError
        raise InvalidInput, "#{name} must be an integer"
      end
    end
  end
end
