module Catalog
  module Application
    module Contracts
      CommercialModifierGroup = Data.define(
        :id, :code, :name, :minimum_selections, :maximum_selections, :position, :options
      ) do
        def initialize(options:, **attributes)
          super(options: options.dup.freeze, **attributes)
        end

        def active? = true
        def option_ids = options.map(&:id)
      end
    end
  end
end
