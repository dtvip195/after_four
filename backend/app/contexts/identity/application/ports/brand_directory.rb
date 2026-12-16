module Identity
  module Application
    module Ports
      module BrandDirectory
        def resolve_active(identifier:, lock: false)
          raise NotImplementedError
        end
      end
    end
  end
end
