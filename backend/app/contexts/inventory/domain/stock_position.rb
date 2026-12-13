require "bigdecimal"

module Inventory
  module Domain
    class StockPosition
      Movement = Data.define(:quantity, :unit_cost_vnd, :total_cost_vnd)

      attr_reader :material_id, :base_unit, :quantity, :average_unit_cost_vnd, :lock_version

      def self.uninitialized(material_id:, base_unit:)
        new(material_id:, base_unit:, quantity: "0", average_unit_cost_vnd: nil,
          initialized: false, lock_version: 0)
      end

      def initialize(
        material_id:, base_unit:, quantity:, average_unit_cost_vnd:, initialized:, lock_version:
      )
        @material_id = material_id.to_s.freeze
        @base_unit = Measurement.fetch_unit(base_unit).base_unit
        raise Errors::RuleViolation.new("invalid_base_unit", "Base unit is not canonical") unless @base_unit == base_unit.to_s
        @quantity = decimal(quantity)
        @average_unit_cost_vnd = optional_decimal(average_unit_cost_vnd)
        @initialized = !!initialized
        @lock_version = Integer(lock_version)
      end

      def initialized? = @initialized

      def receive(quantity:, unit_cost_vnd:)
        amount = positive(quantity)
        cost = optional_nonnegative(unit_cost_vnd)
        previous_quantity = @quantity
        @quantity += amount
        @average_unit_cost_vnd = if cost.nil? || (!previous_quantity.zero? && average_unit_cost_vnd.nil?)
          nil
        elsif previous_quantity.zero? || average_unit_cost_vnd.nil?
          cost
        else
          ((previous_quantity * average_unit_cost_vnd) + (amount * cost)) / @quantity
        end
        @initialized = true
        @lock_version += 1
        Movement.new(quantity: amount, unit_cost_vnd: cost,
          total_cost_vnd: cost && amount * cost)
      end

      def consume(quantity:)
        ensure_initialized!
        amount = positive(quantity)
        if amount > @quantity
          raise Errors::RuleViolation.new("insufficient_stock", "Stock is insufficient")
        end
        cost = average_unit_cost_vnd
        @quantity -= amount
        @average_unit_cost_vnd = nil if @quantity.zero?
        @lock_version += 1
        Movement.new(quantity: -amount, unit_cost_vnd: cost,
          total_cost_vnd: cost && amount * cost)
      end

      def reconcile(physical_quantity:, unit_cost_vnd: nil)
        amount = nonnegative(physical_quantity)
        delta = amount - quantity
        @quantity = amount
        @average_unit_cost_vnd = optional_nonnegative(unit_cost_vnd) if !unit_cost_vnd.nil?
        @average_unit_cost_vnd = nil if amount.zero?
        @initialized = true
        @lock_version += 1
        Movement.new(quantity: delta, unit_cost_vnd: average_unit_cost_vnd,
          total_cost_vnd: average_unit_cost_vnd && delta.abs * average_unit_cost_vnd)
      end

      def adjust(quantity_delta:, unit_cost_vnd: nil)
        delta = decimal(quantity_delta)
        return Movement.new(quantity: delta, unit_cost_vnd: average_unit_cost_vnd,
          total_cost_vnd: BigDecimal("0")) if delta.zero?

        if delta.positive?
          receive(quantity: delta, unit_cost_vnd: unit_cost_vnd || average_unit_cost_vnd)
        else
          consume(quantity: -delta)
        end
      end

      private

      def ensure_initialized!
        return if initialized?
        raise Errors::RuleViolation.new("stock_not_initialized", "Stock is not initialized")
      end

      def positive(value)
        number = decimal(value)
        raise Errors::RuleViolation.new("invalid_quantity", "Quantity must be positive") unless number.positive?
        number
      end

      def nonnegative(value)
        number = decimal(value)
        raise Errors::RuleViolation.new("invalid_quantity", "Quantity cannot be negative") if number.negative?
        number
      end

      def optional_nonnegative(value) = value.nil? ? nil : nonnegative(value)
      def optional_decimal(value) = value.nil? ? nil : decimal(value)

      def decimal(value)
        BigDecimal(value.to_s)
      rescue ArgumentError, TypeError
        raise Errors::RuleViolation.new("invalid_decimal", "Value must be an exact decimal")
      end
    end
  end
end
