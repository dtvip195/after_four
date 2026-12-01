module Platform
  module RestoreControl
    module Application
      module Contracts
        class ExposureResult
          STATES = %i[exposed withheld withdrawn].freeze

          attr_reader :state, :reference

          def initialize(state:, reference:)
            raise ArgumentError, "invalid exposure state" unless STATES.include?(state)
            unless reference.is_a?(String) && !reference.empty? && reference.length <= 240
              raise ArgumentError, "invalid exposure reference"
            end

            @state = state
            @reference = reference.dup.freeze
            freeze
          end
        end
      end
    end
  end
end
