module Orders
  module Application
    module Ports
      module CancellationPreparationGateway
        Snapshot = Data.define(:state, :ticket_id, :item_count)

        def snapshot(**)
          raise NotImplementedError
        end

        def apply(**)
          raise NotImplementedError
        end

        def blockers(**)
          raise NotImplementedError
        end
      end
    end
  end
end
