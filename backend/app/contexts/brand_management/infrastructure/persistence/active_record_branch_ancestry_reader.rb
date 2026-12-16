require "securerandom"

module BrandManagement
  module Infrastructure
    module Persistence
      class ActiveRecordBranchAncestryReader
        include Application::Ports::BranchAncestryReader

        Result = Application::Ports::BranchAncestryReader::Result
        Fact = Application::Ports::BranchAncestryReader::PersistedBranchAncestryFact
        BranchReference = Application::Contracts::BranchReference
        BrandReference = Application::Contracts::BrandReference
        SafeFailureReference = Application::Contracts::SafeFailureReference

        def initialize(record_class: BranchRecord,
          failure_reference_generator: -> { SecureRandom.uuid })
          @record_class = record_class
          @failure_reference_generator = failure_reference_generator
        end

        def read(branch_reference)
          raise ArgumentError, "branch_reference must be typed" unless branch_reference.is_a?(BranchReference)

          row = record_class.joins(:brand)
            .where(id: branch_reference.value)
            .pick(:id, :brand_id)
          return Result.not_found unless row

          branch_id, brand_id = row
          return Result.inconsistent unless branch_id == branch_reference.value
          return Result.inconsistent unless BrandReference.valid_value?(brand_id)

          Result.found(Fact.new(
            branch_id: BranchReference.new(branch_id),
            brand_id: BrandReference.new(brand_id)
          ))
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Result.unavailable(SafeFailureReference.new(failure_reference_generator.call))
        end

        private

        attr_reader :record_class, :failure_reference_generator
      end
    end
  end
end
