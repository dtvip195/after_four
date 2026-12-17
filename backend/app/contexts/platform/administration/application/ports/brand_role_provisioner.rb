module Platform
  module Administration
    module Application
      module Ports
        module BrandRoleProvisioner
          def call(brand_id:, created_by_platform_root_identity_id:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
