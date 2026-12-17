module Orders
  module Application
    module Ports
      module CancellationCaseRepository
        def lock_order(**) = raise NotImplementedError
        def find(**) = raise NotImplementedError
        def replay_request(**) = raise NotImplementedError
        def request(**) = raise NotImplementedError
        def approve(**) = raise NotImplementedError
        def close(**) = raise NotImplementedError
      end
    end
  end
end
