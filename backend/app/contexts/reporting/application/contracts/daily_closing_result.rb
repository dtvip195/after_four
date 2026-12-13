module Reporting
  module Application
    module Contracts
      DailyClosingResult = Data.define(:report, :history, :replayed)
    end
  end
end
