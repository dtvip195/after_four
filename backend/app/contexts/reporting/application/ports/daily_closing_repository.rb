module Reporting
  module Application
    module Ports
      module DailyClosingRepository
        Result = Data.define(:report, :replayed)

        def history(**)
          raise NotImplementedError
        end

        def append(**)
          raise NotImplementedError
        end
      end
    end
  end
end
