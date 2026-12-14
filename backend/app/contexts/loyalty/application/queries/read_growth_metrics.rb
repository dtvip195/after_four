module Loyalty
  module Application
    module Queries
      class ReadGrowthMetrics
        def initialize(reader:)
          @reader = reader
        end

        def call(organization_ids:)
          reader.call(organization_ids: normalize_ids(organization_ids))
        end

        private

        attr_reader :reader

        def normalize_ids(values)
          ids = Array(values).map { |value| String(value) }.uniq.freeze
          if ids.any? { |id| id.strip.empty? }
            raise ArgumentError, "organization_ids contains a blank identifier"
          end

          ids
        end
      end
    end
  end
end
