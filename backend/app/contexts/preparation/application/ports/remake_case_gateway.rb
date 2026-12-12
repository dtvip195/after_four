module Preparation
  module Application
    module Ports
      module RemakeCaseGateway
        Snapshot = Data.define(:id, :order_id, :status)
        def find(**) = raise NotImplementedError
      end
    end
  end
end
