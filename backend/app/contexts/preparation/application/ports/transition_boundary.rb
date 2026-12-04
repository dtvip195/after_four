module Preparation
  module Application
    module Ports
      module TransitionBoundary
        class RuntimeSecurityControlFailure < StandardError; end

        def open_intake(**) = raise NotImplementedError
        def bind_intake_snapshot(**) = raise NotImplementedError
        def complete_intake(**) = raise NotImplementedError
        def open_execution(**) = raise NotImplementedError
        def complete_execution(**) = raise NotImplementedError
      end
    end
  end
end
