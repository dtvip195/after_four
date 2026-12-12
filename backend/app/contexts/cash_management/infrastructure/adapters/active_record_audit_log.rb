module CashManagement
  module Infrastructure
    module Adapters
      class ActiveRecordAuditLog
        include Application::Ports::AuditLog

        def append(
          branch_id:, actor_id:, operation:, session_id:, command_key:, metadata:, occurred_at:
        )
          AuditEvent.create!(
            branch_id: branch_id,
            actor_type: "user",
            actor_id: actor_id,
            event_type: "cash.session.#{operation}",
            subject_type: "CashSession",
            subject_id: session_id,
            idempotency_key: "cash.session.#{operation}:#{session_id}:#{command_key}",
            metadata: metadata,
            occurred_at: occurred_at,
            created_at: occurred_at
          )
        end
      end
    end
  end
end
