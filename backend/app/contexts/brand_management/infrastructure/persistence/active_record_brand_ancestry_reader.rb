require "securerandom"

module BrandManagement
  module Infrastructure
    module Persistence
      class ActiveRecordBrandAncestryReader
        include Application::Ports::BrandAncestryReader

        Result = Application::Ports::BrandAncestryReader::Result
        Fact = Application::Ports::BrandAncestryReader::PersistedBrandAncestryFact
        BrandReference = Application::Contracts::BrandReference
        SafeFailureReference = Application::Contracts::SafeFailureReference

        def initialize(record_class: BrandRecord,
          failure_reference_generator: -> { SecureRandom.uuid })
          @record_class = record_class
          @failure_reference_generator = failure_reference_generator
        end

        def read(brand_reference)
          raise ArgumentError, "brand_reference must be typed" unless brand_reference.is_a?(BrandReference)

          brand_id = record_class.where(id: brand_reference.value).pick(:id)
          return Result.not_found unless brand_id
          return Result.inconsistent unless BrandReference.valid_value?(brand_id)

          Result.found(Fact.new(brand_id: BrandReference.new(brand_id)))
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
