module Preparation
  module Application
    module Errors
      class DispatchIntakeFailure < StandardError
        CLASSIFICATIONS = %i[transient unsupported evidence_integrity permanent].freeze

        attr_reader :code, :classification, :failure_reference

        def initialize(code, classification:, failure_reference: nil)
          raise ArgumentError, "invalid intake failure classification" unless CLASSIFICATIONS.include?(classification)

          @code = code.freeze
          @classification = classification
          @failure_reference = failure_reference
          super("Preparation Dispatch intake failed: #{code}")
        end
      end
    end
  end
end
