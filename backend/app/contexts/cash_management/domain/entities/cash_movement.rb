module CashManagement
  module Domain
    module Entities
      class CashMovement
        TYPES = %w[customer_receipt cash_refund top_up correction].freeze
        DIRECTIONS = {
          "customer_receipt" => 1,
          "top_up" => 1,
          "cash_refund" => -1,
          "correction" => nil
        }.freeze
        UUID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

        attr_reader :id, :movement_type, :amount, :direction, :occurred_at

        def initialize(id:, movement_type:, amount:, occurred_at:, direction: nil)
          @id = id.to_s.downcase
          raise ArgumentError, "Cash Movement identity is invalid" unless @id.match?(UUID_FORMAT)
          raise ArgumentError, "Cash Movement type is invalid" unless TYPES.include?(movement_type)
          raise ArgumentError, "Cash Movement amount must be positive" unless amount.is_a?(Integer) && amount.positive?
          raise ArgumentError, "Cash Movement time is required" unless occurred_at.is_a?(Time)

          expected_direction = DIRECTIONS.fetch(movement_type)
          @direction = direction || expected_direction
          unless [ -1, 1 ].include?(@direction) && (expected_direction.nil? || expected_direction == @direction)
            raise ArgumentError, "Cash Movement direction is invalid"
          end
          @movement_type = movement_type.freeze
          @amount = amount
          @occurred_at = occurred_at
          freeze
        end

        def signed_amount
          amount * direction
        end
      end
    end
  end
end
