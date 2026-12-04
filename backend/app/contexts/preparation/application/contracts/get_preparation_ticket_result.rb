module Preparation
  module Application
    module Contracts
      class GetPreparationTicketResult
        STATUSES = %i[found not_found invalid inconsistent unavailable].freeze
        attr_reader :status, :ticket, :failure_reference

        class << self
          def found(ticket) = new(status: :found, ticket: ticket)
          def not_found = new(status: :not_found)
          def invalid = new(status: :invalid)
          def inconsistent = new(status: :inconsistent)
          def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

        private

        def initialize(status:, ticket: nil, failure_reference: nil)
          @status = status
          @ticket = ticket
          @failure_reference = failure_reference
          freeze
        end
      end
    end
  end
end
