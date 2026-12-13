module Orders
  module Domain
    module ValueObjects
      class TableReference
        MAX_LENGTH = 32
        CONTROL_CHARACTERS = /[\u0000-\u001f\u007f]/

        attr_reader :value

        def self.optional(candidate)
          return nil if candidate.nil? || candidate.to_s.strip.empty?

          new(candidate)
        end

        def initialize(candidate)
          raw = candidate.to_s
          raise ArgumentError, "Table reference contains control characters" if raw.match?(CONTROL_CHARACTERS)

          @value = raw.strip.gsub(/\s+/, " ")
          unless value.length.between?(1, MAX_LENGTH)
            raise ArgumentError, "Table reference must contain 1 to #{MAX_LENGTH} characters"
          end
          freeze
        end

        def to_s
          value
        end
      end
    end
  end
end
