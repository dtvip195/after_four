module Catalog
  module Application
    module Ports
      module AdministrationAuthorizationResolver
        def resolve(operation:) = raise NotImplementedError
      end
    end
  end
end
