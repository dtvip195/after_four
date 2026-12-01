module Workforce
  module Infrastructure
    module Persistence
      class ActiveRecordEmployeeBranchAssignmentRepository
        include Application::Ports::EmployeeBranchAssignmentRepository

        ASSIGNMENT_ID_CONSTRAINT = "employee_branch_assignments_pkey"
        CREATION_APPROVAL_CONSTRAINT = "uq_employee_branch_assignments_owner_approval"
        TERMINATION_APPROVAL_CONSTRAINT = "uq_employee_branch_assignments_termination_approval"
        SCHEDULE_CONSTRAINTS = %w[
          employee_branch_assignments_no_overlapping_primary
          employee_branch_assignments_no_overlapping_employee_branch
        ].freeze
        DEFERRED_CONSTRAINTS = (
          SCHEDULE_CONSTRAINTS + %w[
            employee_branch_assignments_supersession_consistent
            fk_employee_branch_assignments_successor
          ]
        ).freeze

        def initialize(mapper: EmployeeBranchAssignmentMapper.new)
          @mapper = mapper
          @locked_records = {}
        end

        def transaction
          EmployeeBranchAssignmentRecord.transaction(requires_new: false) do
            result = yield
            validate_deferred_constraints!
            result
          end
        rescue ActiveRecord::StaleObjectError
          raise Application::Ports::EmployeeBranchAssignmentRepository::ConcurrentModification
        rescue ActiveRecord::StatementInvalid => error
          raise_statement(error)
        end

        def add(assignment)
          mapper.build_record(assignment).save!
        rescue ActiveRecord::RecordNotUnique => error
          raise_unique(error)
        rescue ActiveRecord::InvalidForeignKey
          raise Application::Ports::EmployeeBranchAssignmentRepository::ScopeMismatch
        rescue ActiveRecord::StatementInvalid => error
          raise_statement(error)
        end

        def lock(organization_reference:, assignment_id:)
          record = EmployeeBranchAssignmentRecord.lock.find_by(
            organization_id: organization_reference.to_s,
            id: assignment_id.to_s
          )
          raise Application::Ports::EmployeeBranchAssignmentRepository::NotFound unless record

          locked_records[record.id] = record
          mapper.to_domain(record)
        end

        def save(assignment)
          record = locked_records.fetch(assignment.id.to_s) do
            raise Application::Ports::EmployeeBranchAssignmentRepository::NotLocked
          end
          mapper.apply_lifecycle(assignment, record).save!
        rescue ActiveRecord::StaleObjectError
          raise Application::Ports::EmployeeBranchAssignmentRepository::ConcurrentModification
        rescue ActiveRecord::RecordNotUnique => error
          raise_unique(error)
        rescue ActiveRecord::StatementInvalid => error
          raise_statement(error)
        end

        def supersede(predecessor:, successor:)
          transaction do
            save(predecessor)
            add(successor)
          end
        end

        private

        attr_reader :mapper, :locked_records

        def validate_deferred_constraints!
          constraints = DEFERRED_CONSTRAINTS.join(", ")
          connection = EmployeeBranchAssignmentRecord.connection
          connection.execute("SET CONSTRAINTS #{constraints} IMMEDIATE")
          connection.execute("SET CONSTRAINTS #{constraints} DEFERRED")
        end

        def raise_unique(error)
          case constraint_name(error)
          when ASSIGNMENT_ID_CONSTRAINT
            raise Application::Ports::EmployeeBranchAssignmentRepository::DuplicateAssignmentId
          when CREATION_APPROVAL_CONSTRAINT, TERMINATION_APPROVAL_CONSTRAINT
            raise Application::Ports::EmployeeBranchAssignmentRepository::DuplicateApprovalReference
          else
            raise
          end
        end

        def raise_statement(error)
          if SCHEDULE_CONSTRAINTS.include?(constraint_name(error))
            raise Application::Ports::EmployeeBranchAssignmentRepository::ScheduleConflict
          end

          raise error
        end

        def constraint_name(error)
          error.cause&.result&.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)
        end
      end
    end
  end
end
