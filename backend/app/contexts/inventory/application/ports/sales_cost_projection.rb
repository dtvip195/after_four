module Inventory
  module Application
    module Ports
      class SalesCostProjection
        def report(**) = raise NotImplementedError
      end
    end
  end
end
