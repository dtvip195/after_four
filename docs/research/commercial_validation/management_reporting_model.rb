# frozen_string_literal: true

# Read-only management-reporting semantics for Commercial validation. This is
# not an accounting ledger, tax engine, invoice workflow, or application
# feature. It makes the current internal-reporting formulas and evidence labels
# executable without accepting or inventing business evidence.

require "bigdecimal"

module AfterFour
  module CommercialValidation
    ManagementReportingResult = Data.define(
      :status,
      :gross_sales,
      :discounts,
      :refunds,
      :cancellation_reversals,
      :net_sales,
      :completed_order_count,
      :cancelled_order_count,
      :average_order_value,
      :cash_receipts,
      :bank_transfer_receipts,
      :total_receipts,
      :unreconciled_payment_difference,
      :cogs,
      :gross_profit,
      :operating_expenses,
      :estimated_net_operating_profit,
      :gross_margin_rate,
      :estimated_operating_margin_rate,
      :result_classification,
      :input_classifications,
      :missing_inputs,
      :limitations
    )

    class ManagementReportingScenario
      REQUIRED_INPUTS = %w[
        gross_sales discounts refunds cancellation_reversals
        completed_order_count cancelled_order_count cash_receipts
        bank_transfer_receipts cogs operating_expenses
      ].freeze
      INPUT_CLASSIFICATIONS = %w[
        VERIFIED_INTERNAL_SOURCE PROVISIONAL_ESTIMATE MISSING_INPUT
      ].freeze
      LIMITATIONS = %w[
        INTERNAL_MANAGEMENT_USE_ONLY
        NOT_FORMAL_ACCOUNTING_PROFIT
        NOT_AUDITED_PROFIT
        NOT_AFTER_TAX_PROFIT
      ].freeze

      def initialize(gross_sales:, discounts:, refunds:, cancellation_reversals:,
                     completed_order_count:, cancelled_order_count:, cash_receipts:,
                     bank_transfer_receipts:, cogs:, operating_expenses:,
                     input_classifications:)
        @input_classifications = normalize_classifications(input_classifications)
        @gross_sales = amount(gross_sales, "gross_sales")
        @discounts = amount(discounts, "discounts")
        @refunds = amount(refunds, "refunds")
        @cancellation_reversals = amount(cancellation_reversals, "cancellation_reversals")
        @completed_order_count = count(completed_order_count, "completed_order_count")
        @cancelled_order_count = count(cancelled_order_count, "cancelled_order_count")
        @cash_receipts = amount(cash_receipts, "cash_receipts")
        @bank_transfer_receipts = amount(bank_transfer_receipts, "bank_transfer_receipts")
        @cogs = amount(cogs, "cogs")
        @operating_expenses = amount(operating_expenses, "operating_expenses")
        freeze
      end

      def calculate
        missing = REQUIRED_INPUTS.select do |name|
          input_classifications.fetch(name) == "MISSING_INPUT"
        end
        return missing_result(missing) unless missing.empty?

        derived = derived_values
        classification = if input_classifications.value?("PROVISIONAL_ESTIMATE")
          "INTERNAL_MANAGEMENT_ESTIMATE"
        else
          "INTERNAL_MANAGEMENT_FIGURE"
        end

        ManagementReportingResult.new(
          status: "COMPLETE_MANAGEMENT_REPORT",
          gross_sales: gross_sales,
          discounts: discounts,
          refunds: refunds,
          cancellation_reversals: cancellation_reversals,
          net_sales: derived.fetch(:net_sales),
          completed_order_count: completed_order_count,
          cancelled_order_count: cancelled_order_count,
          average_order_value: derived.fetch(:average_order_value),
          cash_receipts: cash_receipts,
          bank_transfer_receipts: bank_transfer_receipts,
          total_receipts: derived.fetch(:total_receipts),
          unreconciled_payment_difference: derived.fetch(:unreconciled_payment_difference),
          cogs: cogs,
          gross_profit: derived.fetch(:gross_profit),
          operating_expenses: operating_expenses,
          estimated_net_operating_profit: derived.fetch(:estimated_net_operating_profit),
          gross_margin_rate: derived.fetch(:gross_margin_rate),
          estimated_operating_margin_rate: derived.fetch(:estimated_operating_margin_rate),
          result_classification: classification,
          input_classifications: input_classifications,
          missing_inputs: [].freeze,
          limitations: LIMITATIONS
        ).freeze
      end

      private

      attr_reader :gross_sales, :discounts, :refunds, :cancellation_reversals,
                  :completed_order_count, :cancelled_order_count, :cash_receipts,
                  :bank_transfer_receipts, :cogs, :operating_expenses,
                  :input_classifications

      def normalize_classifications(value)
        raise ArgumentError, "input_classifications must be a Hash" unless value.is_a?(Hash)

        normalized = value.to_h do |name, classification|
          [ name.to_s.dup.freeze, classification.to_s.dup.freeze ]
        end
        unless normalized.keys.sort == REQUIRED_INPUTS.sort
          raise ArgumentError, "input_classifications must contain the exact required inputs"
        end
        unless normalized.values.all? { |classification| INPUT_CLASSIFICATIONS.include?(classification) }
          raise ArgumentError, "unsupported input classification"
        end

        normalized.freeze
      end

      def amount(value, name)
        return nil if missing_value?(value, name)

        decimal = BigDecimal(value.to_s)
        raise ArgumentError, "#{name} must be finite" unless decimal.finite?
        raise ArgumentError, "#{name} must not be negative" if decimal.negative?

        decimal
      rescue ArgumentError => error
        raise error if error.message.start_with?(name)

        raise ArgumentError, "#{name} must be numeric"
      end

      def count(value, name)
        return nil if missing_value?(value, name)

        integer = Integer(value.to_s, 10)
        raise ArgumentError, "#{name} must not be negative" if integer.negative?

        integer
      rescue ArgumentError => error
        raise error if error.message.start_with?(name)

        raise ArgumentError, "#{name} must be an integer"
      end

      def missing_value?(value, name)
        classification = input_classifications.fetch(name)
        if classification == "MISSING_INPUT"
          raise ArgumentError, "#{name} must be nil when classified missing" unless value.nil?

          return true
        end
        raise ArgumentError, "#{name} is required" if value.nil?

        false
      end

      def ratio(numerator, denominator)
        return nil if denominator.zero?

        numerator / denominator
      end

      def derived_values
        net_sales = unless [ gross_sales, discounts, refunds, cancellation_reversals ].any?(&:nil?)
          gross_sales - discounts - refunds - cancellation_reversals
        end
        total_receipts = unless [ cash_receipts, bank_transfer_receipts ].any?(&:nil?)
          cash_receipts + bank_transfer_receipts
        end
        gross_profit = net_sales - cogs if net_sales && cogs
        estimated_profit = gross_profit - operating_expenses if gross_profit && operating_expenses

        {
          net_sales: net_sales,
          average_order_value: net_sales && completed_order_count ? ratio(net_sales, completed_order_count) : nil,
          total_receipts: total_receipts,
          unreconciled_payment_difference: net_sales && total_receipts ? total_receipts - net_sales : nil,
          gross_profit: gross_profit,
          estimated_net_operating_profit: estimated_profit,
          gross_margin_rate: net_sales && gross_profit ? ratio(gross_profit, net_sales) : nil,
          estimated_operating_margin_rate: net_sales && estimated_profit ? ratio(estimated_profit, net_sales) : nil
        }.freeze
      end

      def missing_result(missing)
        derived = derived_values
        ManagementReportingResult.new(
          status: "MISSING_INPUT",
          gross_sales: gross_sales,
          discounts: discounts,
          refunds: refunds,
          cancellation_reversals: cancellation_reversals,
          net_sales: derived.fetch(:net_sales),
          completed_order_count: completed_order_count,
          cancelled_order_count: cancelled_order_count,
          average_order_value: derived.fetch(:average_order_value),
          cash_receipts: cash_receipts,
          bank_transfer_receipts: bank_transfer_receipts,
          total_receipts: derived.fetch(:total_receipts),
          unreconciled_payment_difference: derived.fetch(:unreconciled_payment_difference),
          cogs: cogs,
          gross_profit: derived.fetch(:gross_profit),
          operating_expenses: operating_expenses,
          estimated_net_operating_profit: derived.fetch(:estimated_net_operating_profit),
          gross_margin_rate: derived.fetch(:gross_margin_rate),
          estimated_operating_margin_rate: derived.fetch(:estimated_operating_margin_rate),
          result_classification: "MISSING_INPUT",
          input_classifications: input_classifications,
          missing_inputs: missing.freeze,
          limitations: LIMITATIONS
        ).freeze
      end
    end
  end
end
