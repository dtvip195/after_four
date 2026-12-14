module Customers
  module Application
    module Queries
      class ReadGrowthMetrics
        def initialize(reader:)
          @reader = reader
        end

        def call(branch_ids:, organization_ids:)
          reader.call(
            branch_ids: normalize_ids(branch_ids, "branch_ids"),
            organization_ids: normalize_ids(organization_ids, "organization_ids")
          )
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
