module Orders
  module Application
    module Contracts
      class OrderPageRequest
        DEFAULT_LIMIT = 25
        MAX_LIMIT = 100
        attr_reader :cursor, :limit, :status

        def initialize(cursor:, limit:, status:)
          unless cursor.nil? || cursor.instance_of?(OrderCursor)
            raise ArgumentError, "cursor must be an OrderCursor or nil"
          end
          unless limit.is_a?(Integer) && limit.between?(1, MAX_LIMIT)
            raise ArgumentError, "limit must be between 1 and #{MAX_LIMIT}"
          end
          unless status.nil? || Domain::Aggregates::Order::STATUSES.include?(status)
            raise ArgumentError, "status is invalid"
          end

          @cursor = cursor
          @limit = limit
          @status = status
          freeze
        end
      end
    end
  end
end
