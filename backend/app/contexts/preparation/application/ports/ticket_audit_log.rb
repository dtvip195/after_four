module Preparation
  module Application
    module Ports
      module TicketAuditLog
        def ticket_created(
          transaction:, transition_context:, ticket:, dispatch:, outbox_event:,
          system_invocation_id:, now:
        )
          raise NotImplementedError
        end
      end
    end
  end
end
