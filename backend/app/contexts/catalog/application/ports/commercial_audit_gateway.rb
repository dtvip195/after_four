module Catalog
  module Application
    module Ports
      module CommercialAuditGateway
        def append(**) = raise NotImplementedError
        def find_receipt(**) = raise NotImplementedError
      end
    end
  end
end
