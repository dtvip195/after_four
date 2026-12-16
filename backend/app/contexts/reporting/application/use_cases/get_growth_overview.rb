module Reporting
  module Application
    module UseCases
      class GetGrowthOverview
        def initialize(projection:)
          @projection = projection
        end

        def call(branch_ids:, brand_ids:)
          normalized_branch_ids = normalize_ids(branch_ids, "branch_ids")
          normalized_brand_ids = normalize_ids(brand_ids, "brand_ids")
          projection.call(
            branch_ids: normalized_branch_ids,
            brand_ids: normalized_brand_ids
          )
        end

        private

        attr_reader :projection

        def normalize_ids(values, name)
          ids = Array(values).map { |value| String(value) }.uniq.freeze
          raise ArgumentError, "#{name} contains a blank identifier" if ids.any? { |id| id.strip.empty? }

          ids
        end
      end
    end
  end
end
