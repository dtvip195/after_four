module BrandManagement
  module Application
    module Ports
      module ManagerAssignmentReadiness
        def assigned?(brand_id:, branch_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
