module Payments
  module Application
    module Contracts
      class PaymentActivityPageRequest
        DEFAULT_LIMIT = 50
        MAX_LIMIT = 100

        attr_reader :cursor, :limit

        def initialize(cursor:, limit:)
          unless cursor.nil? || cursor.instance_of?(PaymentActivityCursor)
            raise ArgumentError, "cursor must be a PaymentActivityCursor or nil"
          end
          unless limit.is_a?(Integer) && limit.between?(1, MAX_LIMIT)
            raise ArgumentError, "limit must be between 1 and #{MAX_LIMIT}"
          end

          @cursor = cursor
          @limit = limit
          freeze
        end
      end
    end
  end
end
