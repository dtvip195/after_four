module BrandManagement
  module Application
    module Contracts
      OperationalContextDirectory = Data.define(:id, :name, :brands) do
        def initialize(brands:, **attributes)
          super(brands: brands.dup.freeze, **attributes)
        end
      end
    end
  end
end
