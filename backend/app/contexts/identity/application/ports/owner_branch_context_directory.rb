module Identity
  module Application
    module Ports
      module OwnerBranchContextDirectory
        def active_for(brand_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
