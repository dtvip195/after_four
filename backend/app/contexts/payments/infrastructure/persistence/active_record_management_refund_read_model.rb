require "securerandom"

module Payments
  module Infrastructure
    module Persistence
      class ActiveRecordManagementRefundReadModel
        include Application::Ports::ManagementRefundReadModel

        Port = Application::Ports::ManagementRefundReadModel
        Result = Port::Result
        RefundTotal = Port::RefundTotal
        BranchReference = Application::Contracts::BranchReference
        OrderReference = Application::Contracts::OrderReference
        FailureReference = Application::Contracts::SafeFailureReference

        def initialize(
          record_class: RefundRecord,
          failure_reference_generator: -> { SecureRandom.uuid }
        )
          @record_class = record_class
          @failure_reference_generator = failure_reference_generator
        end

        def succeeded_totals(branch_reference:, order_references:, before:)
          validate!(branch_reference, order_references, before)
          ids = order_references.map(&:value).uniq
          return Result.found(facts: []) if ids.empty?

          rows = record_class.where(
            branch_id: branch_reference.value,
            order_id: ids,
            status: "succeeded"
          ).where("succeeded_at < ?", before).group(:order_id, :currency_code).sum(:amount)
          facts = rows.map do |(order_id, currency_code), amount|
            RefundTotal.new(
              order_id: order_id.to_s,
              amount: Integer(amount),
              currency_code: currency_code
            )
          end
          return Result.inconsistent unless facts.all? { |fact| fact.currency_code == "VND" }

          Result.found(facts: facts)
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Result.unavailable(FailureReference.new(failure_reference_generator.call))
        end

        private

        attr_reader :record_class, :failure_reference_generator

        def validate!(branch_reference, order_references, before)
          unless branch_reference.instance_of?(BranchReference)
            raise ArgumentError, "branch_reference must be typed"
          end
          unless order_references.is_a?(Array) &&
              order_references.all? { |reference| reference.instance_of?(OrderReference) }
            raise ArgumentError, "order_references must be typed"
          end
          raise ArgumentError, "before must be a Time" unless before.instance_of?(Time)
        end
      end
    end
  end
end
