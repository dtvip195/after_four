module BrandManagement
  module Application
    module Ports
      module AccessControlDirectory
        def branches(**) = raise NotImplementedError
        def branch(**) = raise NotImplementedError
        def synchronize_brand(**) = raise NotImplementedError
      end
    end
  end
end
