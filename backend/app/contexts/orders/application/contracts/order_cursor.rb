module Orders
  module Application
    module Contracts
      class OrderCursor
        attr_reader :updated_at, :id

        def initialize(updated_at:, id:)
          converted_time = updated_at.to_time.utc if updated_at.respond_to?(:to_time)
          unless converted_time.instance_of?(Time) && id.is_a?(String) && BranchReference::UUID_PATTERN.match?(id)
            raise ArgumentError, "invalid Order cursor"
          end

          @updated_at = converted_time.freeze
          @id = id.dup.freeze
          freeze
        end
      end
    end
  end
end
