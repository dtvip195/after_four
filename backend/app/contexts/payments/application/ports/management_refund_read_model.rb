module Payments
  module Application
    module Ports
      module ManagementRefundReadModel
        RefundTotal = Data.define(:order_id, :amount, :currency_code)

        class Result
          STATUSES = %i[found inconsistent unavailable].freeze
          attr_reader :status, :facts, :failure_reference

          class << self
            def found(facts:) = new(status: :found, facts: facts)
            def inconsistent = new(status: :inconsistent)
            def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, facts: nil, failure_reference: nil)
            @status = status
            @facts = facts&.dup&.freeze
            @failure_reference = failure_reference
            freeze
          end
        end

        def succeeded_totals(**) = raise NotImplementedError
      end
    end
  end
end
