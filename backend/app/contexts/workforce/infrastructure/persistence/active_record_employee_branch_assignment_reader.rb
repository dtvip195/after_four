require "securerandom"

module Workforce
  module Infrastructure
    module Persistence
      class ActiveRecordEmployeeBranchAssignmentReader
        include Application::Ports::EmployeeBranchAssignmentReader

        SQL = <<~SQL.freeze
          WITH RECURSIVE lineage AS (
            SELECT assignments.*
            FROM public.employee_branch_assignments AS assignments
            WHERE assignments.organization_id = %<organization_id>s::uuid
              AND assignments.employee_id = %<employee_id>s::uuid
              AND assignments.branch_id = %<branch_id>s::uuid

            UNION

            SELECT neighbor.*
            FROM lineage AS current
            JOIN public.employee_branch_assignments AS neighbor
              ON neighbor.organization_id = %<organization_id>s::uuid
             AND neighbor.employee_id = %<employee_id>s::uuid
             AND (
               neighbor.id = current.superseded_by_assignment_id
               OR neighbor.superseded_by_assignment_id = current.id
             )
          )
          SELECT *
          FROM lineage
          ORDER BY supersession_generation, effective_from, id
        SQL

        def initialize(mapper: EmployeeBranchAssignmentMapper.new, failure_reference_generator: -> { SecureRandom.uuid })
          @mapper = mapper
          @failure_reference_generator = failure_reference_generator
        end

        def read_complete_lineage(organization_reference:, employee_id:, branch_reference:)
          validate_arguments!(organization_reference, employee_id, branch_reference)

          EmployeeBranchAssignmentRecord.connection_pool.with_connection do |connection|
            if connection.open_transactions.positive? || connection.transaction_open?
              raise incomplete_read
            end

            result = connection.exec_query(
              format(
                SQL,
                organization_id: connection.quote(organization_reference.to_s),
                employee_id: connection.quote(employee_id.to_s),
                branch_id: connection.quote(branch_reference.to_s)
              ),
              "B2 complete employee branch assignment lineage"
            )
            records = result.to_a.map { |attributes| EmployeeBranchAssignmentRecord.instantiate(attributes) }
            records.map { |record| mapper.to_domain(record) }.freeze
          end
        rescue EmployeeBranchAssignmentMapper::InvalidPersistedState
          raise Application::Ports::EmployeeBranchAssignmentReader::InvalidPersistedGraph,
            "persisted employee branch assignment graph is invalid"
        rescue Application::Ports::EmployeeBranchAssignmentReader::IncompleteRead
          raise
        rescue ActiveRecord::ActiveRecordError, PG::Error
          raise incomplete_read
        end

        private

        attr_reader :mapper, :failure_reference_generator

        def validate_arguments!(organization_reference, employee_id, branch_reference)
          valid = organization_reference.instance_of?(Domain::ValueObjects::OrganizationReference) &&
            employee_id.instance_of?(Domain::ValueObjects::EmployeeId) &&
            branch_reference.instance_of?(Domain::ValueObjects::BranchReference)
          raise ArgumentError, "invalid employee branch assignment reader arguments" unless valid
        end

        def incomplete_read
          reference = failure_reference_generator.call
          Application::Ports::EmployeeBranchAssignmentReader::IncompleteRead.new(reference: reference)
        end
      end
    end
  end
end
