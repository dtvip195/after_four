module Preparation
  module Application
    module Contracts
      class PreparationTicketCursor
        attr_reader :created_at, :id

        def initialize(created_at:, id:)
          converted_time = created_at.to_time.utc if created_at.respond_to?(:to_time)
          unless converted_time.instance_of?(Time) &&
              id.is_a?(String) && BranchReference::UUID_PATTERN.match?(id)
            raise ArgumentError, "invalid Preparation Ticket cursor"
          end

          @created_at = converted_time.freeze
          @id = id.dup.freeze
          freeze
        end
      end
    end
  end
end
