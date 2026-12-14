module Payments
  module Application
    module Queries
      class ReadGrowthMetrics
        def initialize(reader:)
          @reader = reader
        end

        def call(order_ids:)
          reader.call(order_ids: normalize_ids(order_ids, "order_ids"))
        end

        private

        attr_reader :reader

        def normalize_ids(values, name)
          ids = Array(values).map { |value| String(value) }.uniq.freeze
          raise ArgumentError, "#{name} contains a blank identifier" if ids.any? { |id| id.strip.empty? }

          ids
        end
      end
    end
  end
end
