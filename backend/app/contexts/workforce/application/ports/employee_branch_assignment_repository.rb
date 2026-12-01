module Workforce
  module Application
    module Ports
      module EmployeeBranchAssignmentRepository
        class NotFound < StandardError; end
        class NotLocked < StandardError; end
        class DuplicateAssignmentId < StandardError; end
        class DuplicateApprovalReference < StandardError; end
        class ScheduleConflict < StandardError; end
        class ScopeMismatch < StandardError; end
        class ConcurrentModification < StandardError; end

        def transaction
          raise NotImplementedError
        end

        def add(_assignment)
          raise NotImplementedError
        end

        def lock(organization_reference:, assignment_id:)
          raise NotImplementedError
        end

        def save(_assignment)
          raise NotImplementedError
        end

        def supersede(predecessor:, successor:)
          raise NotImplementedError
        end
      end
    end
  end
end
