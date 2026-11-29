module Workforce
  module Application
    module Queries
      class ResolveEffectiveEmployeeBranchAccess
        Result = Contracts::ResolveEffectiveEmployeeBranchAccessResult
        Assignment = Domain::Aggregates::EmployeeBranchAssignment

        def initialize(reader:)
          @reader = reader
        end

        def call(organization_reference:, employee_id:, branch_reference:, evaluated_at:)
          return Result.invalid unless evaluated_at.instance_of?(Time) && evaluated_at.utc?

          begin
            organization_reference = normalize_reference(
              organization_reference, Domain::ValueObjects::OrganizationReference
            )
            employee_id = normalize_reference(employee_id, Domain::ValueObjects::EmployeeId)
            branch_reference = normalize_reference(branch_reference, Domain::ValueObjects::BranchReference)
          rescue ArgumentError
            return Result.invalid
          end

          rows = reader.read_complete_lineage(
            organization_reference: organization_reference,
            employee_id: employee_id,
            branch_reference: branch_reference
          )
          return Result.inconsistent unless valid_graph?(
            rows,
            organization_reference: organization_reference,
            employee_id: employee_id,
            branch_reference: branch_reference
          )

          effective = rows.select do |assignment|
            assignment.branch_reference == branch_reference && assignment.effective_at?(as_of: evaluated_at)
          end
          return Result.not_effective if effective.empty?
          return Result.inconsistent unless effective.one?

          Result.effective(
            Contracts::EffectiveEmployeeBranchAccess.build(
              assignment: effective.first,
              evaluated_at: evaluated_at
            )
          )
        rescue Ports::EmployeeBranchAssignmentReader::IncompleteRead => error
          Result.unavailable(error.reference)
        rescue Ports::EmployeeBranchAssignmentReader::InvalidPersistedGraph
          Result.inconsistent
        end

        private

        attr_reader :reader

        def normalize_reference(value, type)
          return value if value.instance_of?(type)
          raise ArgumentError unless value.instance_of?(String)

          type.new(value)
        end

        def valid_graph?(rows, organization_reference:, employee_id:, branch_reference:)
          return false unless rows.instance_of?(Array)
          return true if rows.empty?
          return false unless rows.all? { |row| row.instance_of?(Assignment) }
          return false unless rows.all? do |row|
            row.organization_reference == organization_reference && row.employee_id == employee_id
          end
          return false unless rows.any? { |row| row.branch_reference == branch_reference }

          by_id = rows.to_h { |row| [ row.id.to_s, row ] }
          return false unless by_id.length == rows.length

          incoming = Hash.new { |hash, key| hash[key] = [] }
          rows.each do |row|
            next unless row.superseded_by_assignment_id

            successor = by_id[row.superseded_by_assignment_id.to_s]
            return false unless successor
            return false if successor.id == row.id
            return false unless successor.supersession_generation == row.supersession_generation + 1

            incoming[successor.id.to_s] << row
          end

          return false if incoming.any? { |_id, predecessors| predecessors.length > 1 }
          rows.each do |row|
            predecessor_count = incoming[row.id.to_s].length
            return false if row.supersession_generation.zero? ? predecessor_count != 0 : predecessor_count != 1
          end

          acyclic?(rows, by_id)
        end

        def acyclic?(rows, by_id)
          rows.all? do |start|
            seen = {}
            cursor = start
            while cursor&.superseded_by_assignment_id
              return false if seen[cursor.id.to_s]

              seen[cursor.id.to_s] = true
              cursor = by_id[cursor.superseded_by_assignment_id.to_s]
            end
            true
          end
        end
      end
    end
  end
end
