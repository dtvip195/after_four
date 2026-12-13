module Reporting
  module Infrastructure
    module Persistence
      class DailyClosingReportRecord < ApplicationRecord
        self.table_name = "daily_closing_reports"
      end
    end
  end
end
