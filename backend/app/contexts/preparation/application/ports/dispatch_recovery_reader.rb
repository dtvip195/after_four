module Preparation
  module Application
    module Ports
      module DispatchRecoveryReader
        Page = Data.define(:candidates, :next_cursor)

        def list(limit:, cursor:, observed_at:)
          raise NotImplementedError
        end
      end
    end
  end
end
