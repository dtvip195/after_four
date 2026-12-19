module Platform
  module Administration
    module Application
      module Ports
        module ManagedDeviceGovernanceStore
          def register(identity_digest:, label:, platform:, actor_id:, now:)
            raise NotImplementedError
          end

          def approve(id:, actor_id:, reason:, now:)
            raise NotImplementedError
          end

          def revoke(id:, actor_id:, reason:, now:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
