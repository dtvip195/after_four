module Preparation
  module Application
    module Contracts
      class PreparationTicketReference
        attr_reader :value

        def initialize(value)
          canonical = value.to_s.downcase
          unless BranchReference::UUID_PATTERN.match?(canonical)
            raise ArgumentError, "Preparation Ticket reference must be a UUID"
          end

          @value = canonical.freeze
          freeze
        end

        def ==(other) = other.instance_of?(self.class) && other.value == value
        alias eql? ==
        def hash = [ self.class, value ].hash
      end
    end
  end
end
