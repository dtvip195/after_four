module Preparation
  module Application
    module Contracts
      PreparationTicketPage = Data.define(:tickets, :limit, :next_cursor) do
        def initialize(tickets:, **attributes)
          super(tickets: tickets.dup.freeze, **attributes)
        end
      end
    end
  end
end
