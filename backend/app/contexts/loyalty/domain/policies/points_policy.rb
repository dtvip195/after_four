module Loyalty
  module Domain
    module Policies
      module PointsPolicy
        EARNING_UNIT_VND = 10_000
        REDEMPTION_VALUE_VND = 1_000
        MINIMUM_REDEMPTION_POINTS = 10

        module_function

        def earned_points(paid_amount, redeemed_value: 0)
          eligible = integer_amount(paid_amount) - integer_amount(redeemed_value)
          return 0 if eligible <= 0

          eligible / EARNING_UNIT_VND
        end

        def redemption_value(points:, order_total:)
          requested = Integer(points)
          total = integer_amount(order_total)
          if requested < MINIMUM_REDEMPTION_POINTS
            raise Errors::RuleViolation.new(
              "redemption_minimum_not_met",
              "Redemption requires at least #{MINIMUM_REDEMPTION_POINTS} points"
            )
          end
          raise_invalid! if total <= 1_000

          [ requested * REDEMPTION_VALUE_VND, total - 1_000 ].min
        rescue ArgumentError, TypeError
          raise_invalid!
        end

        def refunded_earned_points(earned_points:, paid_amount:, cumulative_refunded_amount:)
          earned = Integer(earned_points)
          paid = integer_amount(paid_amount)
          refunded = [ integer_amount(cumulative_refunded_amount), paid ].min
          raise_invalid! if earned.negative? || paid <= 0 || refunded.negative?

          (earned * refunded) / paid
        rescue ArgumentError, TypeError
          raise_invalid!
        end

        def integer_amount(value)
          amount = Integer(value)
          raise_invalid! if amount.negative?
          amount
        rescue ArgumentError, TypeError
          raise_invalid!
        end
        private_class_method :integer_amount

        def raise_invalid!
          raise Errors::RuleViolation.new("invalid_points_operation", "Points operation is invalid")
        end
        private_class_method :raise_invalid!
      end
    end
  end
end
