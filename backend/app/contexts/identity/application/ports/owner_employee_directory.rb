module Identity
  module Application
    module Ports
      module OwnerEmployeeDirectory
        class ScopeViolation < StandardError; end

        def call(operation:, owner_identity_id:, brand_id:, input:)
          raise NotImplementedError
        end
      end
    end
  end
end
