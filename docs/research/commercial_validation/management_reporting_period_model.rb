# frozen_string_literal: true

# Read-only period reporting model for Commercial Workstream 03.
#
# The model consumes attributable order and receipt observations and produces
# internal management metrics. It is not an accounting ledger, tax engine,
# invoice workflow, operational database, or source of actual AFTER FOUR data.

require "bigdecimal"
require "digest"
require "json"
require "time"

module AfterFour
  module CommercialValidation
    ManagementReportingPeriodResult = Data.define(
      :status,
      :period_start,
      :period_end,
      :utc_offset,
      :policy_version,
      :gross_sales,
      :discounts,
      :refunds,
      :cancellation_reversals,
      :net_sales,
      :completed_order_count,
      :cancelled_order_count,
      :average_order_value,
      :product_mix,
      :channel_mix,
      :time_of_day,
      :daily_comparison,
      :monthly_comparison,
      :receipt_by_method,
      :total_receipts,
      :unreconciled_payment_difference,
      :ingredient_costs,
      :packaging_costs,
      :buy_finished_costs,
      :cogs,
      :gross_profit,
      :gross_margin_rate,
      :operating_expenses,
      :estimated_net_operating_profit,
      :estimated_operating_margin_rate,
      :result_classification,
      :missing_inputs,
      :dataset_evidence_reference,
      :input_provenance,
      :input_digest,
      :limitations
    )

    class ManagementReportingPeriodModel
      POLICY_VERSION = "AF-COM-MRP-2026-12-03-v1"
      ORDER_KEYS = %i[
        order_id event_time status channel product_quantities gross_sales discounts
        ingredient_cost packaging_cost buy_finished_cost
        input_classifications evidence_references
      ].freeze
      ADJUSTMENT_KEYS = %i[
        adjustment_id order_id event_time kind amount classification evidence_reference
      ].freeze
      RECEIPT_KEYS = %i[
        receipt_id order_id event_time method direction amount classification
        evidence_reference correction_of_receipt_id
      ].freeze
      OPERATING_EXPENSE_KEYS = %i[amount classification evidence_reference].freeze
      ORDER_CLASSIFICATION_KEYS = %i[
        gross_sales discounts ingredient_cost packaging_cost buy_finished_cost
      ].freeze
      ADJUSTMENT_KINDS = %w[REFUND CANCELLATION_REVERSAL].freeze
      DATASET_STATUSES = %w[
        COMPLETE_VERIFIED_PERIOD SYNTHETIC_TEST_FIXTURE MISSING_INPUT
      ].freeze
      HISTORY_STATUSES = %w[
        COMPLETE_THROUGH_PERIOD_START SYNTHETIC_COMPLETE_HISTORY MISSING_INPUT
      ].freeze
      INPUT_CLASSIFICATIONS = %w[
        VERIFIED_INTERNAL_SOURCE PROVISIONAL_ESTIMATE SYNTHETIC_TEST_FIXTURE MISSING_INPUT
      ].freeze
      ORDER_STATUSES = %w[
        COMPLETED CANCELLED_UNRECOGNIZED CANCELLED_AFTER_RECOGNITION
      ].freeze
      CHANNELS = %w[DINE_IN TAKEAWAY].freeze
      RECEIPT_DIRECTIONS = %w[RECEIPT CORRECTION_INCREASE CORRECTION_DECREASE].freeze
      REQUIRED_PAYMENT_METHODS = %w[CASH BANK_TRANSFER].freeze
      TIME_BUCKETS = %w[BREAKFAST MIDDAY AFTERNOON EVENING OVERNIGHT].freeze
      REPORTING_UTC_OFFSET = "+07:00"
      RATIO_SCALE = 6
      LIMITATIONS = %w[
        INTERNAL_MANAGEMENT_USE_ONLY
        NOT_FORMAL_ACCOUNTING_PROFIT
        NOT_AUDITED_PROFIT
        NOT_AFTER_TAX_PROFIT
        NO_ACTUAL_AFTER_FOUR_DATA_SUPPLIED_BY_MODEL
      ].freeze

      def initialize(period_start:, period_end:, utc_offset:, order_rows:, adjustment_rows:,
                     receipt_rows:, operating_expenses:, supported_payment_methods:,
                     dataset_status:, dataset_evidence_reference:, history_status:,
                     history_evidence_reference:, policy_version: POLICY_VERSION)
        @utc_offset = validate_offset(utc_offset)
        @period_start = period_time(period_start, "period_start")
        @period_end = period_time(period_end, "period_end")
        raise ArgumentError, "period_end must be after period_start" unless @period_end > @period_start

        @dataset_status = enum(dataset_status, DATASET_STATUSES, "dataset_status")
        @dataset_evidence_reference = required_string(
          dataset_evidence_reference, "dataset_evidence_reference"
        ).freeze
        @history_status = enum(history_status, HISTORY_STATUSES, "history_status")
        @history_evidence_reference = required_string(
          history_evidence_reference, "history_evidence_reference"
        ).freeze
        @policy_version = required_string(policy_version, "policy_version").freeze
        @supported_payment_methods = normalize_payment_methods(supported_payment_methods)
        @order_rows = normalize_order_rows(order_rows)
        @adjustment_rows = normalize_adjustment_rows(adjustment_rows)
        @receipt_rows = normalize_receipt_rows(receipt_rows)
        @operating_expenses = normalize_operating_expenses(operating_expenses)
        validate_dataset_boundary
        validate_cross_references
        freeze
      end

      def calculate
        return missing_dataset_result if dataset_status == "MISSING_INPUT"

        missing = missing_inputs
        sales = sales_metrics
        receipts = receipt_metrics
        costs = cost_metrics
        profit = profit_metrics(sales, costs)
        classification = result_classification(missing)

        build_result(
          status: missing.empty? ? "COMPLETE_MANAGEMENT_REPORT" : "MISSING_INPUT",
          sales: sales,
          receipts: receipts,
          costs: costs,
          profit: profit,
          result_classification: classification,
          missing_inputs: missing
        )
      end

      private

      attr_reader :period_start, :period_end, :utc_offset, :order_rows, :adjustment_rows,
                  :receipt_rows, :operating_expenses, :supported_payment_methods,
                  :dataset_status, :dataset_evidence_reference, :policy_version,
                  :history_status, :history_evidence_reference

      def validate_offset(value)
        offset = required_string(value, "utc_offset")
        raise ArgumentError, "utc_offset must use ±HH:MM" unless offset.match?(/\A[+-]\d{2}:\d{2}\z/)
        unless offset == REPORTING_UTC_OFFSET
          raise ArgumentError, "utc_offset must be #{REPORTING_UTC_OFFSET} for #{POLICY_VERSION}"
        end

        Time.now.getlocal(offset)
        offset.freeze
      rescue ArgumentError => error
        raise error if error.message.start_with?("utc_offset")

        raise ArgumentError, "utc_offset is invalid"
      end

      def period_time(value, name)
        parsed = Time.iso8601(required_string(value, name))
        expected_offset = Time.now.getlocal(utc_offset).utc_offset
        raise ArgumentError, "#{name} must use reporting utc_offset" unless parsed.utc_offset == expected_offset

        parsed.freeze
      rescue ArgumentError => error
        raise error if error.message.start_with?(name)

        raise ArgumentError, "#{name} must be ISO 8601"
      end

      def normalize_payment_methods(value)
        raise ArgumentError, "supported_payment_methods must be an Array" unless value.is_a?(Array)

        methods = value.map { |item| required_string(item, "payment method").upcase.freeze }
        raise ArgumentError, "supported_payment_methods must be unique" unless methods.uniq == methods
        unless (REQUIRED_PAYMENT_METHODS - methods).empty?
          raise ArgumentError, "supported_payment_methods must include CASH and BANK_TRANSFER"
        end
        unless methods.all? { |method| method.match?(/\A[A-Z][A-Z0-9_]*\z/) }
          raise ArgumentError, "unsupported payment method format"
        end

        methods.freeze
      end

      def normalize_order_rows(value)
        raise ArgumentError, "order_rows must be an Array" unless value.is_a?(Array)

        rows = value.map.with_index { |row, index| normalize_order_row(row, index) }
        assert_unique(rows, :order_id, "order_id")
        rows.freeze
      end

      def normalize_order_row(value, index)
        row = exact_hash(value, ORDER_KEYS, "order row #{index + 1}")
        normalized = {
          order_id: required_string(row.fetch(:order_id), "order row #{index + 1} order_id").freeze,
          event_time: source_event_time(row.fetch(:event_time), "order row #{index + 1}"),
          status: enum(row.fetch(:status), ORDER_STATUSES, "order row #{index + 1} status"),
          channel: enum(row.fetch(:channel), CHANNELS, "order row #{index + 1} channel"),
          product_quantities: product_quantities(row.fetch(:product_quantities), index),
          input_classifications: exact_classifications(row.fetch(:input_classifications), index),
          evidence_references: exact_evidence_references(row.fetch(:evidence_references), index)
        }
        ORDER_CLASSIFICATION_KEYS.each do |field|
          normalized[field] = classified_amount(
            row.fetch(field), normalized.fetch(:input_classifications).fetch(field),
            "order row #{index + 1} #{field}"
          )
        end
        validate_evidence_classifications(
          normalized.fetch(:input_classifications), normalized.fetch(:evidence_references),
          "order row #{index + 1}"
        )
        validate_order_semantics(normalized, index)
        deep_freeze(normalized)
      end

      def product_quantities(value, index)
        unless value.is_a?(Hash) && !value.empty?
          raise ArgumentError, "order row #{index + 1} product_quantities must be a non-empty Hash"
        end

        normalized = value.to_h do |product, quantity|
          name = required_string(product, "order row #{index + 1} product").freeze
          count = Integer(quantity.to_s, 10)
          raise ArgumentError, "order row #{index + 1} Product quantity must be positive" unless count.positive?

          [ name, count ]
        rescue ArgumentError => error
          raise error if error.message.start_with?("order row")

          raise ArgumentError, "order row #{index + 1} Product quantity must be an integer"
        end
        raise ArgumentError, "order row #{index + 1} duplicate Product" unless normalized.size == value.size

        normalized.freeze
      end

      def exact_classifications(value, index)
        row = exact_hash(value, ORDER_CLASSIFICATION_KEYS, "order row #{index + 1} classifications")
        row.transform_values do |classification|
          enum(classification, INPUT_CLASSIFICATIONS, "order row #{index + 1} classification")
        end.freeze
      end

      def exact_evidence_references(value, index)
        row = exact_hash(value, ORDER_CLASSIFICATION_KEYS, "order row #{index + 1} evidence references")
        row.transform_values do |reference|
          required_string(reference, "order row #{index + 1} evidence reference").freeze
        end.freeze
      end

      def classified_amount(value, classification, name)
        if classification == "MISSING_INPUT"
          raise ArgumentError, "#{name} must be nil when classified missing" unless value.nil?

          return nil
        end
        raise ArgumentError, "#{name} is required" if value.nil?

        amount(value, name)
      end

      def validate_order_semantics(row, index)
        label = "order row #{index + 1}"
        financial = ORDER_CLASSIFICATION_KEYS.first(2).map { |field| row.fetch(field) }
        costs = ORDER_CLASSIFICATION_KEYS.last(3).map { |field| row.fetch(field) }
        if row.fetch(:status) == "CANCELLED_UNRECOGNIZED"
          unless (financial + costs).all? { |value| value == 0 }
            raise ArgumentError, "#{label} unrecognized cancellation must contribute zero amounts"
          end
        end

        return if financial.any?(&:nil?)

        return unless row.fetch(:discounts) > row.fetch(:gross_sales)

        raise ArgumentError, "#{label} discounts must not exceed gross sales"
      end

      def normalize_adjustment_rows(value)
        raise ArgumentError, "adjustment_rows must be an Array" unless value.is_a?(Array)

        rows = value.map.with_index { |row, index| normalize_adjustment_row(row, index) }
        assert_unique(rows, :adjustment_id, "adjustment_id")
        rows.freeze
      end

      def normalize_adjustment_row(value, index)
        row = exact_hash(value, ADJUSTMENT_KEYS, "adjustment row #{index + 1}")
        classification = enum(
          row.fetch(:classification), INPUT_CLASSIFICATIONS,
          "adjustment row #{index + 1} classification"
        )
        normalized = {
          adjustment_id: required_string(
            row.fetch(:adjustment_id), "adjustment row #{index + 1} adjustment_id"
          ).freeze,
          order_id: required_string(
            row.fetch(:order_id), "adjustment row #{index + 1} order_id"
          ).freeze,
          event_time: source_event_time(row.fetch(:event_time), "adjustment row #{index + 1}"),
          kind: enum(row.fetch(:kind), ADJUSTMENT_KINDS, "adjustment row #{index + 1} kind"),
          amount: classified_amount(
            row.fetch(:amount), classification, "adjustment row #{index + 1} amount"
          ),
          classification: classification,
          evidence_reference: required_string(
            row.fetch(:evidence_reference), "adjustment row #{index + 1} evidence_reference"
          ).freeze
        }
        validate_evidence_classification(
          normalized.fetch(:classification), normalized.fetch(:evidence_reference),
          "adjustment row #{index + 1}"
        )
        deep_freeze(normalized)
      end

      def normalize_receipt_rows(value)
        raise ArgumentError, "receipt_rows must be an Array" unless value.is_a?(Array)

        rows = value.map.with_index { |row, index| normalize_receipt_row(row, index) }
        assert_unique(rows, :receipt_id, "receipt_id")
        rows.freeze
      end

      def normalize_receipt_row(value, index)
        row = exact_hash(value, RECEIPT_KEYS, "receipt row #{index + 1}")
        classification = enum(
          row.fetch(:classification), INPUT_CLASSIFICATIONS, "receipt row #{index + 1} classification"
        )
        correction_id = row.fetch(:correction_of_receipt_id)
        normalized = {
          receipt_id: required_string(row.fetch(:receipt_id), "receipt row #{index + 1} receipt_id").freeze,
          order_id: required_string(row.fetch(:order_id), "receipt row #{index + 1} order_id").freeze,
          event_time: source_event_time(row.fetch(:event_time), "receipt row #{index + 1}"),
          method: enum(row.fetch(:method), supported_payment_methods, "receipt row #{index + 1} method"),
          direction: enum(row.fetch(:direction), RECEIPT_DIRECTIONS, "receipt row #{index + 1} direction"),
          amount: classified_amount(row.fetch(:amount), classification, "receipt row #{index + 1} amount"),
          classification: classification,
          evidence_reference: required_string(
            row.fetch(:evidence_reference), "receipt row #{index + 1} evidence_reference"
          ).freeze,
          correction_of_receipt_id: correction_id.nil? ? nil :
            required_string(correction_id, "receipt row #{index + 1} correction_of_receipt_id").freeze
        }
        if normalized.fetch(:direction) == "RECEIPT" && normalized.fetch(:correction_of_receipt_id)
          raise ArgumentError, "receipt row #{index + 1} base receipt cannot reference a correction target"
        end
        if normalized.fetch(:direction) != "RECEIPT" && normalized.fetch(:correction_of_receipt_id).nil?
          raise ArgumentError, "receipt row #{index + 1} correction requires its base receipt ID"
        end
        validate_evidence_classification(
          normalized.fetch(:classification), normalized.fetch(:evidence_reference),
          "receipt row #{index + 1}"
        )

        deep_freeze(normalized)
      end

      def normalize_operating_expenses(value)
        row = exact_hash(value, OPERATING_EXPENSE_KEYS, "operating_expenses")
        classification = enum(
          row.fetch(:classification), INPUT_CLASSIFICATIONS, "operating_expenses classification"
        )
        normalized = {
          amount: classified_amount(row.fetch(:amount), classification, "operating_expenses amount"),
          classification: classification,
          evidence_reference: required_string(
            row.fetch(:evidence_reference), "operating_expenses evidence_reference"
          ).freeze
        }
        validate_evidence_classification(
          normalized.fetch(:classification), normalized.fetch(:evidence_reference),
          "operating_expenses"
        )
        deep_freeze(normalized)
      end

      def validate_evidence_classifications(classifications, references, label)
        classifications.each do |field, classification|
          validate_evidence_classification(
            classification, references.fetch(field), "#{label} #{field}"
          )
        end
      end

      def validate_evidence_classification(classification, reference, label)
        case classification
        when "SYNTHETIC_TEST_FIXTURE"
          raise ArgumentError, "#{label} synthetic evidence must be explicitly labelled" unless reference.start_with?("SYNTHETIC-")
        when "MISSING_INPUT"
          raise ArgumentError, "#{label} missing evidence reference must be NONE_ACCEPTED" unless reference == "NONE_ACCEPTED"
        else
          if reference == "NONE_ACCEPTED" || reference.start_with?("SYNTHETIC-")
            raise ArgumentError, "#{label} evidence reference conflicts with classification"
          end
        end
      end

      def validate_dataset_boundary
        classifications = order_rows.flat_map { |row| row.fetch(:input_classifications).values } +
          adjustment_rows.map { |row| row.fetch(:classification) } +
          receipt_rows.map { |row| row.fetch(:classification) } +
          [ operating_expenses.fetch(:classification) ]
        if dataset_status == "MISSING_INPUT"
          unless order_rows.empty? && adjustment_rows.empty? && receipt_rows.empty? &&
                 classifications == [ "MISSING_INPUT" ] &&
                 dataset_evidence_reference == "NONE_ACCEPTED" &&
                 history_status == "MISSING_INPUT" &&
                 history_evidence_reference == "NONE_ACCEPTED"
            raise ArgumentError, "missing dataset must contain no observations and no accepted evidence"
          end
        elsif dataset_status == "SYNTHETIC_TEST_FIXTURE"
          unless classifications.all? { |item| %w[SYNTHETIC_TEST_FIXTURE MISSING_INPUT].include?(item) } &&
                 dataset_evidence_reference.start_with?("SYNTHETIC-") &&
                 history_status == "SYNTHETIC_COMPLETE_HISTORY" &&
                 history_evidence_reference.start_with?("SYNTHETIC-")
            raise ArgumentError, "synthetic dataset must remain entirely synthetic"
          end
        else
          if classifications.include?("SYNTHETIC_TEST_FIXTURE")
            raise ArgumentError, "verified period must not mix synthetic observations"
          end
          if dataset_evidence_reference == "NONE_ACCEPTED" ||
             dataset_evidence_reference.start_with?("SYNTHETIC-")
            raise ArgumentError, "verified period requires an attributable dataset evidence reference"
          end
          unless history_status == "COMPLETE_THROUGH_PERIOD_START" &&
                 history_evidence_reference != "NONE_ACCEPTED" &&
                 !history_evidence_reference.start_with?("SYNTHETIC-")
            raise ArgumentError, "verified period requires attributable complete-history evidence"
          end
        end
      end

      def validate_cross_references
        orders_by_id = order_rows.to_h { |row| [ row.fetch(:order_id), row ] }
        adjustments_by_order = adjustment_rows.group_by { |row| row.fetch(:order_id) }
        adjustment_rows.each_with_index do |row, index|
          order = orders_by_id[row.fetch(:order_id)]
          unless order
            raise ArgumentError, "adjustment row #{index + 1} references unknown Order"
          end
          if order.fetch(:event_time) > row.fetch(:event_time)
            raise ArgumentError, "adjustment row #{index + 1} precedes its source Order"
          end
        end
        order_rows.each do |order|
          adjustments = adjustments_by_order.fetch(order.fetch(:order_id), [])
          validate_order_adjustments(order, adjustments)
        end

        receipts_by_id = receipt_rows.to_h { |row| [ row.fetch(:receipt_id), row ] }
        receipt_rows.each_with_index do |row, index|
          order = orders_by_id[row.fetch(:order_id)]
          raise ArgumentError, "receipt row #{index + 1} references unknown Order" unless order

          target_id = row.fetch(:correction_of_receipt_id)
          next unless target_id

          target = receipts_by_id[target_id]
          unless target && target.fetch(:direction) == "RECEIPT" &&
                 target.fetch(:order_id) == row.fetch(:order_id) &&
                 target.fetch(:method) == row.fetch(:method) &&
                 target.fetch(:event_time) <= row.fetch(:event_time)
            raise ArgumentError, "receipt row #{index + 1} correction target mismatch"
          end
        end
        receipt_rows.select { |row| row.fetch(:direction) == "RECEIPT" }.each do |base|
          corrections = receipt_rows
            .select { |row| row.fetch(:correction_of_receipt_id) == base.fetch(:receipt_id) }
            .sort_by { |row| [ row.fetch(:event_time), row.fetch(:receipt_id) ] }
          next if ([ base ] + corrections).any? { |row| row.fetch(:amount).nil? }

          balance = base.fetch(:amount)
          corrections.each do |row|
            balance += row.fetch(:direction) == "CORRECTION_DECREASE" ?
              -row.fetch(:amount) : row.fetch(:amount)
            if balance.negative?
              raise ArgumentError, "receipt corrections must not make a base receipt negative"
            end
          end
        end
        receipt_rows.group_by { |row| row.fetch(:order_id) }.each do |order_id, rows|
          order = orders_by_id.fetch(order_id)
          next unless order.fetch(:status) == "CANCELLED_UNRECOGNIZED"
          next if rows.any? { |row| row.fetch(:amount).nil? }

          net = rows.sum(BigDecimal("0")) do |row|
            row.fetch(:direction) == "CORRECTION_DECREASE" ? -row.fetch(:amount) : row.fetch(:amount)
          end
          raise ArgumentError, "unrecognized cancellation must have zero net receipts" unless net.zero?
        end
        validate_reference_only_rows
      end

      def validate_order_adjustments(order, adjustments)
        status = order.fetch(:status)
        if status == "COMPLETED" && adjustments.any? { |row| row.fetch(:kind) == "CANCELLATION_REVERSAL" }
          raise ArgumentError, "completed Order cannot contain a cancellation reversal"
        end
        if status == "CANCELLED_UNRECOGNIZED" && adjustments.any?
          raise ArgumentError, "unrecognized cancellation cannot contain financial adjustments"
        end
        if status == "CANCELLED_AFTER_RECOGNITION" &&
           adjustments.none? { |row| row.fetch(:kind) == "CANCELLATION_REVERSAL" }
          raise ArgumentError, "recognized cancellation requires an explicit reversal"
        end

        values = [ order.fetch(:gross_sales), order.fetch(:discounts) ] +
          adjustments.map { |row| row.fetch(:amount) }
        return if values.any?(&:nil?)

        deductions = order.fetch(:discounts) + adjustments.sum(BigDecimal("0")) do |row|
          row.fetch(:amount)
        end
        if deductions > order.fetch(:gross_sales)
          raise ArgumentError, "Order deductions must not exceed gross sales"
        end
        return unless status == "CANCELLED_AFTER_RECOGNITION" &&
                      deductions != order.fetch(:gross_sales)

        raise ArgumentError, "recognized cancellation must fully reverse net sales"
      end

      def validate_reference_only_rows
        order_references = adjustment_rows.map { |row| row.fetch(:order_id) } +
          receipt_rows.select { |row| in_period?(row.fetch(:event_time)) }
            .map { |row| row.fetch(:order_id) }
        order_rows.reject { |row| in_period?(row.fetch(:event_time)) }.each do |row|
          unless order_references.include?(row.fetch(:order_id))
            raise ArgumentError, "out-of-period Order must support an in-period adjustment or receipt"
          end
        end

        adjustment_rows.reject { |row| in_period?(row.fetch(:event_time)) }.each do |row|
          if row.fetch(:event_time) >= period_end
            raise ArgumentError, "adjustment event_time is outside the half-open reporting period"
          end
          referenced = adjustment_rows.any? do |candidate|
            in_period?(candidate.fetch(:event_time)) &&
              candidate.fetch(:order_id) == row.fetch(:order_id)
          end
          unless referenced
            raise ArgumentError, "out-of-period adjustment history must support an in-period adjustment"
          end
        end

        receipt_rows.reject { |row| in_period?(row.fetch(:event_time)) }.each do |row|
          base_id = row.fetch(:direction) == "RECEIPT" ?
            row.fetch(:receipt_id) : row.fetch(:correction_of_receipt_id)
          referenced = receipt_rows.any? do |candidate|
            in_period?(candidate.fetch(:event_time)) &&
              candidate.fetch(:correction_of_receipt_id) == base_id
          end
          unless row.fetch(:event_time) < period_start && referenced
            raise ArgumentError, "out-of-period receipt history must support an in-period correction"
          end
        end
      end

      def source_event_time(value, label)
        Time.iso8601(required_string(value, "#{label} event_time")).freeze
      rescue ArgumentError => error
        raise error if error.message.start_with?(label)

        raise ArgumentError, "#{label} event_time must be ISO 8601"
      end

      def in_period?(time)
        time >= period_start && time < period_end
      end

      def sales_metrics
        period_orders = order_rows.select { |row| in_period?(row.fetch(:event_time)) }
        active = period_orders.reject { |row| row.fetch(:status) == "CANCELLED_UNRECOGNIZED" }
        gross_sales = sum_or_nil(active, :gross_sales)
        discounts = sum_or_nil(active, :discounts)
        refunds = sum_adjustments("REFUND")
        reversals = sum_adjustments("CANCELLATION_REVERSAL")
        net_sales = if [ gross_sales, discounts, refunds, reversals ].none?(&:nil?)
          gross_sales - discounts - refunds - reversals
        end
        completed = period_orders.count { |row| row.fetch(:status) == "COMPLETED" }
        cancelled = period_orders.size - completed

        {
          gross_sales: gross_sales,
          discounts: discounts,
          refunds: refunds,
          cancellation_reversals: reversals,
          net_sales: net_sales,
          completed_order_count: completed,
          cancelled_order_count: cancelled,
          average_order_value: net_sales && completed.positive? ? net_sales / completed : nil,
          product_mix: product_mix,
          channel_mix: breakdown(:channel),
          time_of_day: breakdown(:time_bucket),
          daily_comparison: breakdown(:day),
          monthly_comparison: breakdown(:month)
        }.freeze
      end

      def product_mix
        counts = Hash.new(0)
        order_rows.select do |row|
          in_period?(row.fetch(:event_time)) && row.fetch(:status) == "COMPLETED"
        end.each do |row|
          row.fetch(:product_quantities).each { |product, quantity| counts[product] += quantity }
        end
        deep_freeze(counts.sort.to_h)
      end

      def breakdown(dimension)
        period_orders = order_rows.select { |row| in_period?(row.fetch(:event_time)) }
        keys = case dimension
        when :channel then CHANNELS
        when :time_bucket then TIME_BUCKETS
        else
          (period_orders.map { |row| dimension_key(row, dimension) } +
            period_adjustments.map { |row| adjustment_dimension_key(row, dimension) }).uniq.sort
        end
        rows_by_key = period_orders.group_by { |row| dimension_key(row, dimension) }
        adjustments_by_key = period_adjustments.group_by do |row|
          adjustment_dimension_key(row, dimension)
        end
        deep_freeze(keys.to_h do |key|
          rows = rows_by_key.fetch(key, [])
          adjustments = adjustments_by_key.fetch(key, [])
          active = rows.reject { |row| row.fetch(:status) == "CANCELLED_UNRECOGNIZED" }
          gross = sum_or_nil(active, :gross_sales)
          discounts = sum_or_nil(active, :discounts)
          refunds = sum_adjustment_rows(adjustments, "REFUND")
          reversals = sum_adjustment_rows(adjustments, "CANCELLATION_REVERSAL")
          net = gross - discounts - refunds - reversals if [ gross, discounts, refunds, reversals ].none?(&:nil?)
          [
            key,
            {
              completed_order_count: rows.count { |row| row.fetch(:status) == "COMPLETED" },
              cancelled_order_count: rows.count { |row| row.fetch(:status) != "COMPLETED" },
              net_sales: net
            }
          ]
        end)
      end

      def dimension_key(row, dimension)
        local = row.fetch(:event_time).getlocal(utc_offset)
        case dimension
        when :channel then row.fetch(:channel)
        when :time_bucket then time_bucket(local.hour)
        when :day then local.strftime("%Y-%m-%d")
        when :month then local.strftime("%Y-%m")
        else raise ArgumentError, "unknown reporting dimension"
        end
      end

      def adjustment_dimension_key(row, dimension)
        return order_rows.find { |order| order.fetch(:order_id) == row.fetch(:order_id) }
          .fetch(:channel) if dimension == :channel

        dimension_key(row, dimension)
      end

      def time_bucket(hour)
        case hour
        when 5...10 then "BREAKFAST"
        when 10...14 then "MIDDAY"
        when 14...18 then "AFTERNOON"
        when 18...23 then "EVENING"
        else "OVERNIGHT"
        end
      end

      def receipt_metrics
        period_receipts = receipt_rows.select { |row| in_period?(row.fetch(:event_time)) }
        missing = period_receipts.any? { |row| row.fetch(:amount).nil? }
        by_method = supported_payment_methods.to_h do |method|
          rows = period_receipts.select { |row| row.fetch(:method) == method }
          amount = unless missing
            rows.sum(BigDecimal("0")) do |row|
              row.fetch(:direction) == "CORRECTION_DECREASE" ? -row.fetch(:amount) : row.fetch(:amount)
            end
          end
          [ method, amount ]
        end
        total = by_method.values.sum(BigDecimal("0")) unless missing
        deep_freeze({ receipt_by_method: by_method, total_receipts: total })
      end

      def cost_metrics
        cost_incurred = order_rows.select do |row|
          in_period?(row.fetch(:event_time)) && row.fetch(:status) != "CANCELLED_UNRECOGNIZED"
        end
        ingredient = sum_or_nil(cost_incurred, :ingredient_cost)
        packaging = sum_or_nil(cost_incurred, :packaging_cost)
        buy_finished = sum_or_nil(cost_incurred, :buy_finished_cost)
        cogs = ingredient + packaging + buy_finished if [ ingredient, packaging, buy_finished ].none?(&:nil?)
        deep_freeze({
          ingredient_costs: ingredient,
          packaging_costs: packaging,
          buy_finished_costs: buy_finished,
          cogs: cogs,
          operating_expenses: operating_expenses.fetch(:amount)
        })
      end

      def profit_metrics(sales, costs)
        net = sales.fetch(:net_sales)
        cogs = costs.fetch(:cogs)
        expenses = costs.fetch(:operating_expenses)
        gross_profit = net - cogs if net && cogs
        estimated_profit = gross_profit - expenses if gross_profit && expenses
        deep_freeze({
          gross_profit: gross_profit,
          gross_margin_rate: ratio(gross_profit, net),
          estimated_net_operating_profit: estimated_profit,
          estimated_operating_margin_rate: ratio(estimated_profit, net)
        })
      end

      def ratio(numerator, denominator)
        return nil unless numerator && denominator && !denominator.zero?

        (numerator / denominator).round(RATIO_SCALE, BigDecimal::ROUND_HALF_UP)
      end

      def missing_inputs
        missing = []
        order_rows.each do |row|
          row.fetch(:input_classifications).each do |field, classification|
            missing << "order:#{row.fetch(:order_id)}:#{field}" if classification == "MISSING_INPUT"
          end
        end
        adjustment_rows.each do |row|
          if row.fetch(:classification) == "MISSING_INPUT"
            missing << "adjustment:#{row.fetch(:adjustment_id)}:amount"
          end
        end
        receipt_rows.each do |row|
          missing << "receipt:#{row.fetch(:receipt_id)}:amount" if row.fetch(:classification) == "MISSING_INPUT"
        end
        if operating_expenses.fetch(:classification) == "MISSING_INPUT"
          missing << "period:operating_expenses"
        end
        missing.sort.freeze
      end

      def result_classification(missing)
        return "MISSING_INPUT" unless missing.empty?
        return "SYNTHETIC_TEST_RESULT" if dataset_status == "SYNTHETIC_TEST_FIXTURE"

        classifications = order_rows.flat_map { |row| row.fetch(:input_classifications).values } +
          adjustment_rows.map { |row| row.fetch(:classification) } +
          receipt_rows.map { |row| row.fetch(:classification) } +
          [ operating_expenses.fetch(:classification) ]
        classifications.include?("PROVISIONAL_ESTIMATE") ?
          "INTERNAL_MANAGEMENT_ESTIMATE" : "INTERNAL_MANAGEMENT_FIGURE"
      end

      def missing_dataset_result
        empty = {}.freeze
        build_result(
          status: "MISSING_INPUT",
          sales: {
            gross_sales: nil, discounts: nil, refunds: nil, cancellation_reversals: nil,
            net_sales: nil, completed_order_count: nil, cancelled_order_count: nil,
            average_order_value: nil, product_mix: empty, channel_mix: empty,
            time_of_day: empty, daily_comparison: empty, monthly_comparison: empty
          },
          receipts: { receipt_by_method: empty, total_receipts: nil },
          costs: {
            ingredient_costs: nil, packaging_costs: nil, buy_finished_costs: nil,
            cogs: nil, operating_expenses: nil
          },
          profit: {
            gross_profit: nil, gross_margin_rate: nil, estimated_net_operating_profit: nil,
            estimated_operating_margin_rate: nil
          },
          result_classification: "MISSING_INPUT",
          missing_inputs: [ "actual_period_dataset" ].freeze
        )
      end

      def build_result(status:, sales:, receipts:, costs:, profit:, result_classification:,
                       missing_inputs:)
        net = sales.fetch(:net_sales)
        total_receipts = receipts.fetch(:total_receipts)
        ManagementReportingPeriodResult.new(
          status: status,
          period_start: period_start.iso8601.freeze,
          period_end: period_end.iso8601.freeze,
          utc_offset: utc_offset,
          policy_version: policy_version,
          gross_sales: sales.fetch(:gross_sales),
          discounts: sales.fetch(:discounts),
          refunds: sales.fetch(:refunds),
          cancellation_reversals: sales.fetch(:cancellation_reversals),
          net_sales: net,
          completed_order_count: sales.fetch(:completed_order_count),
          cancelled_order_count: sales.fetch(:cancelled_order_count),
          average_order_value: sales.fetch(:average_order_value),
          product_mix: sales.fetch(:product_mix),
          channel_mix: sales.fetch(:channel_mix),
          time_of_day: sales.fetch(:time_of_day),
          daily_comparison: sales.fetch(:daily_comparison),
          monthly_comparison: sales.fetch(:monthly_comparison),
          receipt_by_method: receipts.fetch(:receipt_by_method),
          total_receipts: total_receipts,
          unreconciled_payment_difference: net && total_receipts ? total_receipts - net : nil,
          ingredient_costs: costs.fetch(:ingredient_costs),
          packaging_costs: costs.fetch(:packaging_costs),
          buy_finished_costs: costs.fetch(:buy_finished_costs),
          cogs: costs.fetch(:cogs),
          gross_profit: profit.fetch(:gross_profit),
          gross_margin_rate: profit.fetch(:gross_margin_rate),
          operating_expenses: costs.fetch(:operating_expenses),
          estimated_net_operating_profit: profit.fetch(:estimated_net_operating_profit),
          estimated_operating_margin_rate: profit.fetch(:estimated_operating_margin_rate),
          result_classification: result_classification,
          missing_inputs: missing_inputs,
          dataset_evidence_reference: dataset_evidence_reference,
          input_provenance: input_provenance,
          input_digest: input_digest,
          limitations: LIMITATIONS
        ).freeze
      end

      def input_digest
        payload = {
          policy_version: policy_version,
          period_start: period_start.iso8601,
          period_end: period_end.iso8601,
          utc_offset: utc_offset,
          dataset_status: dataset_status,
          dataset_evidence_reference: dataset_evidence_reference,
          history_status: history_status,
          history_evidence_reference: history_evidence_reference,
          supported_payment_methods: supported_payment_methods,
          order_rows: canonical(order_rows),
          adjustment_rows: canonical(adjustment_rows),
          receipt_rows: canonical(receipt_rows),
          operating_expenses: canonical(operating_expenses)
        }
        Digest::SHA256.hexdigest(JSON.generate(payload)).freeze
      end

      def input_provenance
        deep_freeze({
          dataset: {
            status: dataset_status,
            evidence_reference: dataset_evidence_reference,
            history_status: history_status,
            history_evidence_reference: history_evidence_reference,
            policy_version: policy_version
          },
          orders: order_rows.to_h do |row|
            [
              row.fetch(:order_id),
              {
                input_classifications: row.fetch(:input_classifications),
                evidence_references: row.fetch(:evidence_references)
              }
            ]
          end,
          adjustments: adjustment_rows.to_h do |row|
            [
              row.fetch(:adjustment_id),
              {
                classification: row.fetch(:classification),
                evidence_reference: row.fetch(:evidence_reference)
              }
            ]
          end,
          receipts: receipt_rows.to_h do |row|
            [
              row.fetch(:receipt_id),
              {
                classification: row.fetch(:classification),
                evidence_reference: row.fetch(:evidence_reference)
              }
            ]
          end,
          operating_expenses: {
            classification: operating_expenses.fetch(:classification),
            evidence_reference: operating_expenses.fetch(:evidence_reference)
          }
        })
      end

      def canonical(value)
        case value
        when Hash
          value.sort_by { |key, _item| key.to_s }.to_h do |key, item|
            [ key.to_s, canonical(item) ]
          end
        when Array then value.map { |item| canonical(item) }
        when BigDecimal then value.to_s("F")
        when Time then value.iso8601
        else value
        end
      end

      def sum_or_nil(rows, field)
        values = rows.map { |row| row.fetch(field) }
        values.sum(BigDecimal("0")) unless values.any?(&:nil?)
      end

      def sum_adjustments(kind)
        sum_adjustment_rows(period_adjustments, kind)
      end

      def period_adjustments
        adjustment_rows.select { |row| in_period?(row.fetch(:event_time)) }
      end

      def sum_adjustment_rows(rows, kind)
        matching = rows.select { |row| row.fetch(:kind) == kind }
        values = matching.map { |row| row.fetch(:amount) }
        values.sum(BigDecimal("0")) unless values.any?(&:nil?)
      end

      def amount(value, name)
        decimal = BigDecimal(value.to_s)
        raise ArgumentError, "#{name} must be finite" unless decimal.finite?
        raise ArgumentError, "#{name} must not be negative" if decimal.negative?

        decimal.freeze
      rescue ArgumentError => error
        raise error if error.message.start_with?(name)

        raise ArgumentError, "#{name} must be numeric"
      end

      def enum(value, allowed, name)
        candidate = required_string(value, name)
        raise ArgumentError, "#{name} is unsupported" unless allowed.include?(candidate)

        candidate.freeze
      end

      def required_string(value, name)
        raise ArgumentError, "#{name} must be a non-empty String" unless value.is_a?(String) && !value.strip.empty?

        value.dup
      end

      def exact_hash(value, keys, name)
        raise ArgumentError, "#{name} must be a Hash" unless value.is_a?(Hash)
        raise ArgumentError, "#{name} must contain exact keys" unless value.keys.sort == keys.sort

        value
      end

      def assert_unique(rows, field, label)
        values = rows.map { |row| row.fetch(field) }
        raise ArgumentError, "#{label} must be unique" unless values.uniq == values
      end

      def deep_freeze(value)
        case value
        when Hash
          value.each { |key, item| deep_freeze(key); deep_freeze(item) }
        when Array
          value.each { |item| deep_freeze(item) }
        end
        value.freeze
      end
    end
  end
end
