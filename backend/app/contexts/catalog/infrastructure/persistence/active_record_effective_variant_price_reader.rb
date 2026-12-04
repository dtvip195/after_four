require "securerandom"

module Catalog
  module Infrastructure
    module Persistence
      class ActiveRecordEffectiveVariantPriceReader
        include Application::Ports::EffectiveVariantPriceReader

        Port = Application::Ports::EffectiveVariantPriceReader
        Result = Port::Result

        def initialize(record_class: PriceVersionRecord, failure_reference_generator: -> { SecureRandom.uuid })
          @record_class = record_class
          @failure_reference_generator = failure_reference_generator
        end

        def resolve(branch_reference:, variant_reference:, at:)
          validate_input!(branch_reference, variant_reference, at)
          records = record_class
            .where(
              branch_id: branch_reference.value,
              variant_id: variant_reference.value,
              lifecycle_status: "published"
            )
            .where("effective_from <= ?", at)
            .where("effective_until IS NULL OR effective_until > ?", at)
            .order(effective_from: :desc, id: :desc)
            .limit(2)
            .to_a
          return Result.price_unavailable if records.empty?
          return Result.inconsistent unless records.one?

          record = records.first
          Result.found(
            Port::Fact.new(
              variant_id: record.variant_id,
              branch_id: record.branch_id,
              price_version_id: record.id,
              amount: record.amount_minor,
              currency_code: record.currency_code,
              effective_from: record.effective_from,
              resolved_at: at,
              publication_decision_reference: record.publication_decision_reference
            )
          )
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Result.unavailable(
            Application::Contracts::SafeFailureReference.new(failure_reference_generator.call)
          )
        end

        private

        attr_reader :record_class, :failure_reference_generator

        def validate_input!(branch_reference, variant_reference, at)
          unless branch_reference.instance_of?(Application::Contracts::BranchReference) &&
              variant_reference.instance_of?(Application::Contracts::VariantReference) && at.instance_of?(Time)
            raise ArgumentError, "effective Price resolution requires typed references and Time"
          end
        end
      end
    end
  end
end
