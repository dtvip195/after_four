module Reporting
  module Infrastructure
    module Adapters
      class ActiveRecordAuditLog
        include Application::Ports::AuditLog

        def append(
          branch_id:, actor_id:, report_kind:, report_id:, command_key:, metadata:, occurred_at:
        )
          AuditEvent.create!(
            branch_id: branch_id,
            actor_type: "user",
            actor_id: actor_id,
            event_type: "reporting.daily_close.#{report_kind}",
            subject_type: "DailyClosingReport",
            subject_id: report_id,
            idempotency_key: "reporting.daily-close:#{branch_id}:#{command_key}",
            metadata: metadata,
            occurred_at: occurred_at,
            created_at: occurred_at
          )
        end
      end
    end
  end
end
