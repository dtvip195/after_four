module Preparation
  module Application
    module Contracts
      class PreparationTicketPageRequest
        DEFAULT_LIMIT = 25
        MAX_LIMIT = 100

        attr_reader :cursor, :limit, :status, :updated_since

        def initialize(cursor:, limit:, status:, updated_since: nil)
          unless cursor.nil? || cursor.instance_of?(PreparationTicketCursor)
            raise ArgumentError, "cursor must be a PreparationTicketCursor or nil"
          end
          unless limit.is_a?(Integer) && limit.between?(1, MAX_LIMIT)
            raise ArgumentError, "limit must be between 1 and #{MAX_LIMIT}"
          end
          unless status.nil? || Domain::Aggregates::PreparationTicket::STATUSES.include?(status)
            raise ArgumentError, "status is invalid"
          end
          unless updated_since.nil? || updated_since.respond_to?(:iso8601)
            raise ArgumentError, "updated_since must be a timestamp or nil"
          end

          @cursor = cursor
          @limit = limit
          @status = status
          @updated_since = updated_since&.to_time&.utc
          freeze
        end
      end
    end
  end
end
