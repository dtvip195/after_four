module AccessControl
  module Application
    module Ports
      module IdentityAuthority
        def workforce_current?(**) = raise NotImplementedError
        def owner_current?(**) = raise NotImplementedError
      end
    end
  end
end
