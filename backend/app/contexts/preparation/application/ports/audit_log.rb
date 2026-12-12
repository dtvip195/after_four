module Preparation
  module Application
    module Ports
      module AuditLog
        def dispatch_requested(dispatch:, actor_id:, command_key:, now:)
          raise NotImplementedError
        end

        def dispatch_retry_recorded?(dispatch:, command_key:)
          raise NotImplementedError
        end

        def dispatch_retry_requested(dispatch:, actor_id:, command_key:, now:)
          raise NotImplementedError
        end

        def remake_transition(
          branch_id:, actor_id:, remake_id:, order_id:, case_id:, operation:, command_key:, now:
        )
          raise NotImplementedError
        end
      end
    end
  end
end
