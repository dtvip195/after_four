module Platform
  module Administration
    module Application
      module Contracts
        RuntimeSettings = Data.define(
          :session_idle_seconds,
          :session_absolute_seconds,
          :step_up_seconds,
          :process_role,
          :notification_delivery_enabled
        )
      end
    end
  end
end
