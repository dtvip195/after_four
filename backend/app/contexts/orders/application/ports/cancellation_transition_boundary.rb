module Orders
  module Application
    module Ports
      module CancellationTransitionBoundary
        class RuntimeSecurityControlFailure < StandardError; end

        def open(**) = raise NotImplementedError
        def complete(**) = raise NotImplementedError
      end
    end
  end
end
