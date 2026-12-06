module Identity
  module Application
    module Ports
      module PlatformSecurityAuditLog
        def append!(event)
          raise NotImplementedError
        end
      end
    end
  end
end
