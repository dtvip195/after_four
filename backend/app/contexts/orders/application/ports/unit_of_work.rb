module Orders
  module Application
    module Ports
      module UnitOfWork
        class Conflict < StandardError; end

        def call(&)
          raise NotImplementedError
        end
      end
    end
  end
end
