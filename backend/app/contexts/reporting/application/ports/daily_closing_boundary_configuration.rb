module Reporting
  module Application
    module Ports
      module DailyClosingBoundaryConfiguration
        def cutoff_minutes(branch_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
