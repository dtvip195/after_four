module Preparation
  module Application
    module Ports
      module RemakeRepository
        def list(**) = raise NotImplementedError
        def request(**) = raise NotImplementedError
        def approve(**) = raise NotImplementedError
        def queue(**) = raise NotImplementedError
        def complete(**) = raise NotImplementedError
      end
    end
  end
end
