module Payments
  module Application
    module Contracts
      class PaymentActivityCursor
        ACTIVITY_TYPES = %w[
          payment_attempt
          payment_reconciliation_decision
          payment_reconciliation_evidence
          payment_refund_approval
          payment_refund_execution
          payment_refund_requested
        ].freeze

        attr_reader :occurred_at, :activity_type, :id

        def initialize(occurred_at:, activity_type:, id:)
          converted_time = occurred_at.to_time.utc if occurred_at.respond_to?(:to_time)
          unless converted_time.instance_of?(Time) && ACTIVITY_TYPES.include?(activity_type) &&
              id.is_a?(String) && Domain::Aggregates::Payment::UUID_FORMAT.match?(id)
            raise ArgumentError, "invalid Payment activity cursor"
          end

          @occurred_at = converted_time.freeze
          @activity_type = activity_type.dup.freeze
          @id = id.dup.freeze
          freeze
        end
      end
    end
  end
end
