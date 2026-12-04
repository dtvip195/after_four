module Catalog
  module Domain
    module ValueObjects
      class ChangeReason
        MAXIMUM_LENGTH = 500

        attr_reader :value

        def initialize(value)
          unless value.instance_of?(String) && value.strip.present? && value.length <= MAXIMUM_LENGTH
            raise ArgumentError, "reason must be nonblank and at most 500 characters"
          end

          @value = value.strip.freeze
          freeze
        end

        def to_s = value
      end
    end
  end
end
