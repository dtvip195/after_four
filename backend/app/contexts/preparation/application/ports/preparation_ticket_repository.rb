module Preparation
  module Application
    module Ports
      module PreparationTicketRepository
        class NotFound < StandardError; end
        class TicketNotLocked < StandardError; end

        def find_by_dispatch_id(_dispatch_id)
          raise NotImplementedError
        end

        def add(_ticket)
          raise NotImplementedError
        end

        def lock(_ticket_id)
          raise NotImplementedError
        end

        def save(_ticket)
          raise NotImplementedError
        end
      end
    end
  end
end
