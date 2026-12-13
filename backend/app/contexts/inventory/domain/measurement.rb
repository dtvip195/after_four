require "bigdecimal"

module Inventory
  module Domain
    class Measurement
      Unit = Data.define(:code, :dimension, :base_unit, :factor)

      UNITS = {
        "g" => Unit.new(code: "g", dimension: "mass", base_unit: "g", factor: BigDecimal("1")),
        "kg" => Unit.new(code: "kg", dimension: "mass", base_unit: "g", factor: BigDecimal("1000")),
        "ml" => Unit.new(code: "ml", dimension: "volume", base_unit: "ml", factor: BigDecimal("1")),
        "l" => Unit.new(code: "l", dimension: "volume", base_unit: "ml", factor: BigDecimal("1000")),
        "each" => Unit.new(code: "each", dimension: "count", base_unit: "each", factor: BigDecimal("1"))
      }.freeze

      attr_reader :quantity, :unit, :dimension, :base_unit, :base_quantity

      def self.convert(quantity:, from:, to:)
        source = fetch_unit(from)
        target = fetch_unit(to)
        unless source.dimension == target.dimension
          raise Errors::RuleViolation.new("incompatible_unit", "Units are incompatible")
        end

        decimal(quantity) * source.factor / target.factor
      end

      def self.normalize_purchase(quantity:, factor:, base_unit:)
        unit = fetch_unit(base_unit)
        if factor.nil? || factor.to_s.strip.empty?
          raise Errors::RuleViolation.new(
            "invalid_conversion_factor", "Purchase conversion factor is required"
          )
        end
        normalized_factor = decimal(factor)
        unless normalized_factor.positive?
          raise Errors::RuleViolation.new("invalid_conversion_factor", "Purchase conversion factor must be positive")
        end

        normalized_quantity = decimal(quantity)
        unless normalized_quantity.positive?
          raise Errors::RuleViolation.new("invalid_quantity", "Quantity must be positive")
        end

        new(quantity: normalized_quantity * normalized_factor, unit: unit.code)
      rescue ArgumentError, TypeError
        raise Errors::RuleViolation.new("invalid_conversion_factor", "Purchase conversion factor is required")
      end

      def self.fetch_unit(value)
        UNITS.fetch(value.to_s.downcase)
      rescue KeyError
        raise Errors::RuleViolation.new("invalid_unit", "Unit is not supported")
      end

      def self.decimal(value)
        number = BigDecimal(value.to_s)
        raise ArgumentError unless number.finite?

        number
      rescue ArgumentError, TypeError
        raise Errors::RuleViolation.new("invalid_decimal", "Quantity must be an exact decimal")
      end

      def initialize(quantity:, unit:)
        definition = self.class.fetch_unit(unit)
        amount = self.class.decimal(quantity)
        unless amount.positive?
          raise Errors::RuleViolation.new("invalid_quantity", "Quantity must be positive")
        end

        @quantity = amount
        @unit = definition.code
        @dimension = definition.dimension
        @base_unit = definition.base_unit
        @base_quantity = amount * definition.factor
        freeze
      end
    end
  end
end
