module Reporting
  module Application
    module Ports
      module AuditLog
        def append(
          branch_id:, actor_id:, report_kind:, report_id:, command_key:, metadata:, occurred_at:
        )
          raise NotImplementedError
        end
      end
    end
  end
end
