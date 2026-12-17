module Identity
  module Application
    module Ports
      module AccessControlDirectory
        def active_brand_for(**) = raise NotImplementedError
        def accounts(**) = raise NotImplementedError
        def account(**) = raise NotImplementedError
        def workforce_authority_current?(**) = raise NotImplementedError
        def owner_authority_current?(**) = raise NotImplementedError
      end
    end
  end
end
