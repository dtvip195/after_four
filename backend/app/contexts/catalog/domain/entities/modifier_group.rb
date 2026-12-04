module Catalog
  module Domain
    module Entities
      class ModifierGroup
        LIFECYCLE_STATUSES = %w[draft active inactive archived].freeze

        attr_reader :id, :brand_id, :code, :name, :minimum_selections,
          :maximum_selections, :lifecycle_status, :position, :option_ids

        def initialize(
          id:,
          brand_id:,
          code:,
          name:,
          minimum_selections:,
          maximum_selections:,
          lifecycle_status:,
          position:,
          option_ids:
        )
          unless minimum_selections.instance_of?(Integer) && minimum_selections >= 0
            raise ArgumentError, "minimum_selections must be a nonnegative integer"
          end
          unless maximum_selections.instance_of?(Integer) && maximum_selections.positive? &&
              maximum_selections >= minimum_selections
            raise ArgumentError, "maximum_selections must be positive and at least the minimum"
          end
          unless LIFECYCLE_STATUSES.include?(lifecycle_status)
            raise ArgumentError, "Modifier Group lifecycle status is invalid"
          end

          @id = id
          @brand_id = brand_id
          @code = ValueObjects::CatalogCode.new(code)
          @name = name
          @minimum_selections = minimum_selections
          @maximum_selections = maximum_selections
          @lifecycle_status = lifecycle_status.freeze
          @position = position
          @option_ids = option_ids.dup.freeze
          freeze
        end

        def active? = lifecycle_status == "active"
      end
    end
  end
end
