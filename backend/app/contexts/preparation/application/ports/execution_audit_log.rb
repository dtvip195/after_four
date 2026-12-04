module Preparation
  module Application
    module Ports
      module ExecutionAuditLog
        def item_started(**) = raise NotImplementedError
        def item_completed(**) = raise NotImplementedError
        def ticket_completed(**) = raise NotImplementedError
      end
    end
  end
end
