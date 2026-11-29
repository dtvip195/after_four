module Workforce
  module Domain
    module ValueObjects
      class OwnerApprovalReference
        UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/
        ZERO_UUID = "00000000-0000-0000-0000-000000000000"

        attr_reader :value

        def initialize(value)
          unless value.is_a?(String) && value.match?(UUID_PATTERN) && value != ZERO_UUID
            raise ArgumentError, "Owner approval reference must be a canonical nonzero UUID"
          end

          @value = value.dup.freeze
          freeze
        end

        def ==(other) = other.instance_of?(self.class) && other.value == value
        alias eql? ==
        def hash = [ self.class, value ].hash
        def to_s = value
      end
    end
  end
end
