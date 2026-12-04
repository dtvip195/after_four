module Orders
  module Domain
    module ValueObjects
      class OrderTotal
        include Comparable

        attr_reader :amount, :currency_code

        def initialize(amount:, currency_code:)
          @amount = Integer(amount)
          @currency_code = currency_code.to_s.upcase.freeze
          raise ArgumentError, "Order total amount must be nonnegative" if @amount.negative?
          raise ArgumentError, "Order total currency must be a three-letter code" unless @currency_code.match?(/\A[A-Z]{3}\z/)

          freeze
        end

        def positive?
          amount.positive?
        end

        def <=>(other)
          unless other.is_a?(self.class) && other.currency_code == currency_code
            raise ArgumentError, "Order total currencies must match"
          end

          amount <=> other.amount
        end

        def ==(other)
          other.instance_of?(self.class) && other.amount == amount && other.currency_code == currency_code
        end
        alias eql? ==

        def hash
          [ self.class, amount, currency_code ].hash
        end
      end
    end
  end
end
