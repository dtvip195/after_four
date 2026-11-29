# frozen_string_literal: true

# Read-only Commercial planning model. This module calculates synthetic or
# explicitly classified scenarios only. It does not accept evidence, approve a
# Recipe/BOM, verify actual costs, or write canonical Commercial artifacts.

require "date"
require "bigdecimal"

module AfterFour
  module CommercialValidation
    class InvalidInput < StandardError; end

    class PriceReference
      CLASSIFICATIONS = %w[
        ASSERTED_COST_INPUT
        PUBLIC_REFERENCE_PRICE
        PROVISIONAL_ESTIMATE
        SCENARIO_ASSUMPTION
        MISSING_INPUT
      ].freeze

      attr_reader :classification, :amount, :currency, :source_reference,
                  :effective_from, :effective_to

      def initialize(classification:, amount:, currency:, source_reference:,
                     effective_from:, effective_to: nil)
        @classification = classification.to_s
        raise InvalidInput, "unknown price classification" unless CLASSIFICATIONS.include?(@classification)

        if @classification == "MISSING_INPUT"
          raise InvalidInput, "missing input cannot carry an amount" unless amount.nil?

          @amount = nil
          @currency = nil
          @source_reference = source_reference.to_s.freeze
          @effective_from = nil
          @effective_to = nil
          freeze
          return
        end

        @amount = decimal(amount, "amount")
        raise InvalidInput, "amount must be finite" unless @amount.finite?
        raise InvalidInput, "amount must not be negative" if @amount.negative?

        @currency = currency.to_s.upcase.freeze
        raise InvalidInput, "currency must be a three-letter code" unless @currency.match?(/\A[A-Z]{3}\z/)

        @source_reference = source_reference.to_s.strip.freeze
        raise InvalidInput, "source reference is required" if @source_reference.empty?

        @effective_from = parse_date(effective_from, "effective_from")
        @effective_to = effective_to.nil? ? nil : parse_date(effective_to, "effective_to")
        if @effective_to && @effective_to < @effective_from
          raise InvalidInput, "effective_to must not precede effective_from"
        end

        freeze
      end

      def missing?
        classification == "MISSING_INPUT"
      end

      def effective_on?(date)
        return false if missing?

        candidate = date.is_a?(Date) ? date : parse_date(date, "costing_date")
        candidate >= effective_from && (effective_to.nil? || candidate <= effective_to)
      end

      private

      def decimal(value, name)
        BigDecimal(value.to_s)
      rescue ArgumentError
        raise InvalidInput, "#{name} must be numeric"
      end

      def parse_date(value, name)
        Date.iso8601(value.to_s)
      rescue Date::Error
        raise InvalidInput, "#{name} must be an ISO-8601 date"
      end
    end

    class CombinationIdentity
      SOURCING_METHODS = %w[MAKE_IN_HOUSE BUY_FINISHED].freeze

      attr_reader :product, :variant, :sourcing_method, :channel_scope, :price_scope

      def initialize(product:, variant:, sourcing_method:, channel_scope:, price_scope:)
        @product = required_text(product, "product")
        @variant = required_text(variant, "variant")
        @sourcing_method = sourcing_method.to_s
        unless SOURCING_METHODS.include?(@sourcing_method)
          raise InvalidInput, "sourcing_method must be MAKE_IN_HOUSE or BUY_FINISHED"
        end

        @channel_scope = required_text(channel_scope, "channel_scope")
        @price_scope = required_text(price_scope, "price_scope")
        freeze
      end

      def key
        [product, variant].freeze
      end

      private

      def required_text(value, name)
        text = value.to_s.strip
        raise InvalidInput, "#{name} is required" if text.empty?

        text.freeze
      end
    end

    class CostLine
      ROLES = %w[
        INGREDIENT
        PACKAGING
        CONSUMABLE
        BUY_FINISHED
        FREIGHT
        TAX
        DISCOUNT
        OTHER_DIRECT
      ].freeze

      CHANNEL_SCOPES = %w[DINE_IN TAKEAWAY BOTH NOT_APPLICABLE].freeze

      attr_reader :label, :role, :price, :purchase_quantity,
                  :purchase_unit, :preparation_units_per_purchase_unit,
                  :preparation_unit, :consumed_quantity, :waste_quantity,
                  :waste_source_reference, :yield_quantity, :allocation_method,
                  :channel_scope

      # A waste source reference is a caller-supplied trace label only. This
      # model cannot accept evidence or establish that the reference is valid.

      SUPPORTED_ALLOCATION_METHOD = "BATCH_DIVIDED_BY_SALEABLE_PORTIONS"
      IDENTICAL_CONVERSION_UNITS = %w[
        g kg ml l item pack batch transaction delivery
      ].freeze
      SUPPORTED_UNIT_CONVERSIONS = {
        ["kg", "g"] => BigDecimal("1000"),
        ["l", "ml"] => BigDecimal("1000")
      }.freeze

      def initialize(label:, role:, price:, purchase_quantity:,
                     purchase_unit:, preparation_units_per_purchase_unit:,
                     preparation_unit:, consumed_quantity:, waste_quantity: nil,
                     waste_source_reference: nil, yield_quantity: nil,
                     allocation_method: "BATCH_DIVIDED_BY_SALEABLE_PORTIONS",
                     channel_scope: "NOT_APPLICABLE")
        @label = label.to_s.strip.freeze
        raise InvalidInput, "cost-line label is required" if @label.empty?

        @role = role.to_s
        raise InvalidInput, "unknown cost-line role" unless ROLES.include?(@role)
        raise InvalidInput, "price must be a PriceReference" unless price.is_a?(PriceReference)

        @price = price
        @purchase_quantity = positive_decimal(purchase_quantity, "purchase_quantity")
        @purchase_unit = required_text(purchase_unit, "purchase_unit")
        @preparation_units_per_purchase_unit = positive_decimal(
          preparation_units_per_purchase_unit,
          "preparation_units_per_purchase_unit"
        )
        @preparation_unit = required_text(preparation_unit, "preparation_unit")
        validate_unit_conversion!
        @consumed_quantity = nonnegative_decimal(consumed_quantity, "consumed_quantity")
        if waste_quantity.nil?
          raise InvalidInput, "waste_quantity is required; use explicit zero only when supported"
        end
        @waste_quantity = nonnegative_decimal(waste_quantity, "waste_quantity")
        @waste_source_reference = required_text(waste_source_reference, "waste_source_reference")
        raise InvalidInput, "waste_quantity must not exceed consumed_quantity" if @waste_quantity > @consumed_quantity

        expected_yield = @consumed_quantity - @waste_quantity
        @yield_quantity = yield_quantity.nil? ? expected_yield : nonnegative_decimal(yield_quantity, "yield_quantity")
        unless @yield_quantity == expected_yield
          raise InvalidInput, "yield_quantity must equal consumed_quantity minus waste_quantity"
        end

        @allocation_method = allocation_method.to_s
        unless @allocation_method == SUPPORTED_ALLOCATION_METHOD
          raise InvalidInput,
                "unsupported allocation_method; only #{SUPPORTED_ALLOCATION_METHOD} is implemented"
        end

        @channel_scope = channel_scope.to_s
        raise InvalidInput, "unknown channel_scope" unless CHANNEL_SCOPES.include?(@channel_scope)

        freeze
      end

      def extended_cost
        return nil if price.missing?

        sign = role == "DISCOUNT" ? -1 : 1
        sign * price.amount * consumed_quantity /
          (purchase_quantity * preparation_units_per_purchase_unit)
      end

      private

      def positive_decimal(value, name)
        decimal = BigDecimal(value.to_s)
        raise InvalidInput, "#{name} must be finite" unless decimal.finite?
        raise InvalidInput, "#{name} must be greater than zero" unless decimal.positive?

        decimal
      rescue ArgumentError
        raise InvalidInput, "#{name} must be numeric"
      end

      def nonnegative_decimal(value, name)
        decimal = BigDecimal(value.to_s)
        raise InvalidInput, "#{name} must be finite" unless decimal.finite?
        raise InvalidInput, "#{name} must not be negative" if decimal.negative?

        decimal
      rescue ArgumentError
        raise InvalidInput, "#{name} must be numeric"
      end

      def validate_unit_conversion!
        pair = [purchase_unit, preparation_unit]
        expected = if purchase_unit == preparation_unit && IDENTICAL_CONVERSION_UNITS.include?(purchase_unit)
          BigDecimal("1")
        else
          SUPPORTED_UNIT_CONVERSIONS[pair]
        end
        unless expected
          raise InvalidInput, "unsupported or ambiguous unit conversion: #{purchase_unit} -> #{preparation_unit}"
        end
        return if preparation_units_per_purchase_unit == expected

        raise InvalidInput,
              "conversion factor for #{purchase_unit} -> #{preparation_unit} must equal #{expected.to_s('F')}"
      end


      def required_text(value, name)
        text = value.to_s.strip
        raise InvalidInput, "#{name} is required" if text.empty?

        text.freeze
      end
    end

    ScenarioResult = Data.define(
      :status,
      :identity,
      :costing_date,
      :currency,
      :batch_cost,
      :unit_cost,
      :gross_profit,
      :gross_margin_rate,
      :cost_by_role,
      :cost_classification,
      :margin_classification,
      :result_classification,
      :input_classifications,
      :missing_lines
    ) do
      def complete?
        status == "COMPLETE_SCENARIO"
      end

      # This four-file checkpoint has no trusted evidence-acceptance contract.
      # A calculated scenario therefore cannot establish verified actual cost.
      def verified_actual?
        false
      end
    end

    class UnitEconomicsScenario
      CAUTION_ORDER = {
        "PUBLIC_REFERENCE_PRICE" => 1,
        "PROVISIONAL_ESTIMATE" => 2,
        "ASSERTED_COST_INPUT" => 3,
        "SCENARIO_ASSUMPTION" => 4
      }.freeze

      attr_reader :identity, :lines, :saleable_portions, :selling_price, :costing_date

      def initialize(identity:, lines:, saleable_portions:, selling_price:, costing_date:)
        raise InvalidInput, "identity must be a CombinationIdentity" unless identity.is_a?(CombinationIdentity)
        raise InvalidInput, "lines must be a non-empty Array" unless lines.is_a?(Array) && !lines.empty?
        raise InvalidInput, "every line must be a CostLine" unless lines.all? { |line| line.is_a?(CostLine) }
        raise InvalidInput, "selling_price must be a PriceReference" unless selling_price.is_a?(PriceReference)

        @identity = identity
        @lines = lines.freeze
        begin
          @saleable_portions = BigDecimal(saleable_portions.to_s)
        rescue ArgumentError
          raise InvalidInput, "saleable_portions must be numeric"
        end
        raise InvalidInput, "saleable_portions must be finite" unless @saleable_portions.finite?
        raise InvalidInput, "saleable_portions must be greater than zero" unless @saleable_portions.positive?

        @selling_price = selling_price
        begin
          @costing_date = Date.iso8601(costing_date.to_s)
        rescue Date::Error
          raise InvalidInput, "costing_date must be an ISO-8601 date"
        end
        freeze
      end

      def calculate
        missing = lines.select { |line| line.price.missing? }.map(&:label)
        missing << "SELLING_PRICE" if selling_price.missing?
        return missing_result(missing) unless missing.empty?

        unless selling_price.amount.positive?
          raise InvalidInput, "selling_price must be greater than zero; zero/free-item policy is unresolved"
        end

        currencies = (lines.map { |line| line.price.currency } + [selling_price.currency]).uniq
        raise InvalidInput, "all scenario currencies must match" unless currencies.one?

        references = lines.map(&:price) + [selling_price]
        unless references.all? { |reference| reference.effective_on?(costing_date) }
          raise InvalidInput, "every price must be effective on costing_date"
        end

        cost_by_role = lines.group_by(&:role).transform_values do |role_lines|
          role_lines.sum(BigDecimal("0"), &:extended_cost)
        end.freeze
        batch_cost = cost_by_role.values.sum(BigDecimal("0"))
        raise InvalidInput, "aggregate batch cost must not be negative" if batch_cost.negative?

        unit_cost = batch_cost / saleable_portions
        gross_profit = selling_price.amount - unit_cost
        margin = gross_profit / selling_price.amount
        raise InvalidInput, "gross margin rate must not exceed 100%" if margin > BigDecimal("1")
        cost_classifications = lines.map { |line| line.price.classification }.uniq.sort
        classifications = (cost_classifications + [selling_price.classification]).uniq.sort
        cost_classification = cost_classifications.max_by { |value| CAUTION_ORDER.fetch(value) }
        margin_classification = classifications.max_by { |value| CAUTION_ORDER.fetch(value) }

        ScenarioResult.new(
          status: "COMPLETE_SCENARIO",
          identity: identity,
          costing_date: costing_date,
          currency: currencies.first,
          batch_cost: batch_cost,
          unit_cost: unit_cost,
          gross_profit: gross_profit,
          gross_margin_rate: margin,
          cost_by_role: cost_by_role,
          cost_classification: cost_classification,
          margin_classification: margin_classification,
          result_classification: margin_classification,
          input_classifications: classifications.freeze,
          missing_lines: [].freeze
        ).freeze
      end

      private

      def missing_result(missing)
        ScenarioResult.new(
          status: "MISSING_INPUT",
          identity: identity,
          costing_date: costing_date,
          currency: nil,
          batch_cost: nil,
          unit_cost: nil,
          gross_profit: nil,
          gross_margin_rate: nil,
          cost_by_role: {}.freeze,
          cost_classification: "MISSING_INPUT",
          margin_classification: "MISSING_INPUT",
          result_classification: "MISSING_INPUT",
          input_classifications: ["MISSING_INPUT"].freeze,
          missing_lines: missing.freeze
        ).freeze
      end
    end

    Comparison = Data.define(:label, :unit_cost_delta, :gross_margin_rate_delta)

    module ScenarioComparator
      module_function

      def compare(baseline:, alternatives:)
        raise InvalidInput, "baseline must be complete" unless baseline.is_a?(ScenarioResult) && baseline.complete?
        raise InvalidInput, "alternatives must be a non-empty Hash" unless alternatives.is_a?(Hash) && !alternatives.empty?

        alternatives.map do |label, result|
          raise InvalidInput, "every alternative must be complete" unless result.is_a?(ScenarioResult) && result.complete?
          raise InvalidInput, "comparison currencies must match" unless result.currency == baseline.currency
          if baseline.gross_margin_rate.nil? || result.gross_margin_rate.nil?
            raise InvalidInput, "margin comparison requires positive selling prices"
          end

          Comparison.new(
            label: label.to_s.freeze,
            unit_cost_delta: result.unit_cost - baseline.unit_cost,
            gross_margin_rate_delta: result.gross_margin_rate - baseline.gross_margin_rate
          ).freeze
        end.freeze
      end
    end
  end
end
