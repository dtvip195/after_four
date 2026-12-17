module AccessControl
  module Application
    module Ports
      module DefaultRoleRepository
        def provision(brand_id:, created_by_platform_root_identity_id:, roles:)
          raise NotImplementedError
        end
      end
    end
  end
end
