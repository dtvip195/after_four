module AccessControl
  module Application
    module Ports
      module AdministrationDirectory
        def active_brand_for(**) = raise NotImplementedError
        def accounts(**) = raise NotImplementedError
        def account(**) = raise NotImplementedError
        def branches(**) = raise NotImplementedError
        def branch(**) = raise NotImplementedError
      end
    end
  end
end
