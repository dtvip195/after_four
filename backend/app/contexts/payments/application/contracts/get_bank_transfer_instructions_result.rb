module Payments
  module Application
    module Contracts
      class GetBankTransferInstructionsResult
        STATUSES = %i[found not_found invalid inconsistent unavailable].freeze
        attr_reader :status, :instructions, :failure_reference

        class << self
          def found(instructions) = new(status: :found, instructions: instructions)
          def not_found = new(status: :not_found)
          def invalid = new(status: :invalid)
          def inconsistent = new(status: :inconsistent)
          def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

        private

        def initialize(status:, instructions: nil, failure_reference: nil)
          @status = status
          @instructions = instructions
          @failure_reference = failure_reference
          freeze
        end
      end
    end
  end
end
