module Orders
  module Application
    module Queries
      class ReadGrowthMetrics
        MAX_BATCH_SIZE = 1_000

        def initialize(reader:)
          @reader = reader
        end

        def each_batch(branch_ids:, batch_size: MAX_BATCH_SIZE)
          return enum_for(__method__, branch_ids:, batch_size:) unless block_given?

          normalized_branch_ids = normalize_ids(branch_ids, "branch_ids")
          validate_batch_size!(batch_size)
          cursor = nil

          loop do
            batch = reader.fetch(
              branch_ids: normalized_branch_ids,
              after_id: cursor,
              limit: batch_size
            )
            break if batch.facts.empty?

            yield batch.facts
            cursor = batch.next_cursor
            break unless cursor
          end
        end

        private

        attr_reader :reader

        def normalize_ids(values, name)
          ids = Array(values).map { |value| String(value) }.uniq.freeze
          raise ArgumentError, "#{name} contains a blank identifier" if ids.any? { |id| id.strip.empty? }

          ids
        end

        def validate_batch_size!(batch_size)
          return if batch_size.is_a?(Integer) && batch_size.between?(1, MAX_BATCH_SIZE)

          raise ArgumentError, "batch_size must be between 1 and #{MAX_BATCH_SIZE}"
        end
      end
    end
  end
end
