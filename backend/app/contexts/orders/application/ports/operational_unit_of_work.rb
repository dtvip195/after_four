module Orders
  module Application
    module Ports
      module OperationalUnitOfWork
        def call(&) = raise NotImplementedError
      end
    end
  end
end
