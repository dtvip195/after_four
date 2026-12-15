module BrandManagement
  module Application
    module Ports
      module OwnerBrandDirectory
        def call(operation:, owner_identity_id:, brand_id:, input:)
          raise NotImplementedError
        end
      end
    end
  end
end
