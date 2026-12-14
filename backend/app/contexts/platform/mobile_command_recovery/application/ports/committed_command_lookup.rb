module Platform
  module MobileCommandRecovery
    module Application
      module Ports
        class CommittedCommandLookup
          def call(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
