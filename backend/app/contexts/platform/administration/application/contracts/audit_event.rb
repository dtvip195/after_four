module Platform
  module Administration
    module Application
      module Contracts
        AuditEvent = Data.define(
          :id,
          :actor_type,
          :actor_id,
          :session_id,
          :action,
          :target_type,
          :target_id,
          :outcome,
          :correlation_id,
          :policy_version,
          :metadata,
          :occurred_at,
          :recorded_at
        )
      end
    end
  end
end
