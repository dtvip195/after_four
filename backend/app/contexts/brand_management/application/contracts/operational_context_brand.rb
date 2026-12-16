module BrandManagement
  module Application
    module Contracts
      OperationalContextBrand = Data.define(:id, :name, :branches) do
        def initialize(branches:, **attributes)
          super(branches: branches.dup.freeze, **attributes)
        end
      end
    end
  end
end
