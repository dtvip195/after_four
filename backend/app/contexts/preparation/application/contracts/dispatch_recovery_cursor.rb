module Preparation
  module Application
    module Contracts
      class DispatchRecoveryCursor
        SOURCE_KINDS = %w[dispatch event].freeze

        attr_reader :observed_at, :sort_at, :source_kind, :source_id

        def initialize(observed_at:, sort_at:, source_kind:, source_id:)
          converted_observed_at = convert_time(observed_at)
          converted_sort_at = convert_time(sort_at)
          unless converted_observed_at && converted_sort_at &&
              SOURCE_KINDS.include?(source_kind) &&
              source_id.is_a?(String) && BranchReference::UUID_PATTERN.match?(source_id)
            raise ArgumentError, "invalid Preparation readiness cursor"
          end

          @observed_at = converted_observed_at.freeze
          @sort_at = converted_sort_at.freeze
          @source_kind = source_kind.dup.freeze
          @source_id = source_id.dup.freeze
          freeze
        end

        private

        def convert_time(value)
          value.to_time.utc if value.respond_to?(:to_time)
        end
      end
    end
  end
end
