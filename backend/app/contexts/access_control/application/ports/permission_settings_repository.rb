module AccessControl
  module Application
    module Ports
      module PermissionSettingsRepository
        def active_brand_for(owner_identity_id:)
          raise NotImplementedError
        end

        def call(operation:, owner_identity_id:, brand_id:, input:)
          raise NotImplementedError
        end
      end
    end
  end
end
