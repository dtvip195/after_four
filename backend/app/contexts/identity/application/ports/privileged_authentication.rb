module Identity
  module Application
    module Ports
      module PrivilegedAuthentication
        def call(operation:, input:)
          raise NotImplementedError
        end
      end
    end
  end
end
