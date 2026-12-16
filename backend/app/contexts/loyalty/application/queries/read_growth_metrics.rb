module Loyalty
  module Application
    module Queries
      class ReadGrowthMetrics
        def initialize(reader:)
          @reader = reader
        end

        def call(brand_ids:)
          reader.call(brand_ids: normalize_ids(brand_ids))
        end

        private

        attr_reader :reader

        def normalize_ids(values)
          ids = Array(values).map { |value| String(value) }.uniq.freeze
          if ids.any? { |id| id.strip.empty? }
            raise ArgumentError, "brand_ids contains a blank identifier"
          end

          ids
        end
      end
    end
  end
end
