module Customers
  module Domain
    module ValueObjects
      class VietnameseMobileNumber
        # Allocations selected from the Ministry of Information and Communications'
        # public 10-digit migration plan and numbering-plan material. Changes are
        # reviewed as policy data; unknown ranges fail closed.
        ALLOCATED_PREFIXES = %w[
          032 033 034 035 036 037 038 039
          052 055 056 058 059
          070 076 077 078 079
          081 082 083 084 085 086 087 088 089
          090 091 092 093 094 096 097 098 099
        ].freeze

        attr_reader :value

        def self.parse(input)
          normalized = input.to_s.strip.gsub(/[ .-]/, "")
          unless normalized.match?(/\A0\d{9}\z/) && ALLOCATED_PREFIXES.include?(normalized[0, 3])
            raise Errors::RuleViolation.new(
              "invalid_mobile_number",
              "A valid 10-digit Vietnamese mobile number is required"
            )
          end

          new(normalized)
        end

        def initialize(value)
          @value = value.freeze
          freeze
        end
        private_class_method :new

        def last_four = value[-4, 4]
        def to_s = value
      end
    end
  end
end
