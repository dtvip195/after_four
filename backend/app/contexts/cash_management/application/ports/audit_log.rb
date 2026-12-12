module CashManagement
  module Application
    module Ports
      module AuditLog
        def append(
          branch_id:, actor_id:, operation:, session_id:, command_key:, metadata:, occurred_at:
        )
          raise NotImplementedError
        end
      end
    end
  end
end
