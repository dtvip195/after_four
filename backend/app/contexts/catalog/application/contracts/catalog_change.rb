module Catalog
  module Application
    module Contracts
      CatalogChange = Data.define(
        :target_type, :target_id, :operation, :before_state, :after_state, :reason, :record
      )
    end
  end
end
