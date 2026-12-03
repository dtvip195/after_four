module Catalog
  module Application
    module Ports
      module RuntimeMutationBoundary
        def open(**) = raise NotImplementedError
        def evidence(**) = raise NotImplementedError
        def complete(**) = raise NotImplementedError
      end
    end
  end
end
