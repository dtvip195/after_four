module Workforce
  module Infrastructure
    module Persistence
      class EmployeeBranchAssignmentRecord < ApplicationRecord
        self.table_name = "employee_branch_assignments"
      end
    end
  end
end
