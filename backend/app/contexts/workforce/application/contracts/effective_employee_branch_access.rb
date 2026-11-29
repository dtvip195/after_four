module Workforce
  module Application
    module Contracts
      class EffectiveEmployeeBranchAccess
        attr_reader :assignment_id, :organization_reference, :brand_reference,
          :employee_id, :branch_reference, :assignment_kind, :effective_from,
          :effective_upper_bound, :owner_approval_reference,
          :approved_by_actor_reference, :supersession_generation, :evaluated_at

        class << self
          def build(assignment:, evaluated_at:)
            unless assignment.instance_of?(Domain::Aggregates::EmployeeBranchAssignment)
              raise ArgumentError, "assignment must be EmployeeBranchAssignment"
            end
            unless evaluated_at.instance_of?(Time) && evaluated_at.utc?
              raise ArgumentError, "evaluated_at must be a UTC Time"
            end
            unless assignment.effective_at?(as_of: evaluated_at)
              raise ArgumentError, "assignment must be effective at evaluated_at"
            end

            new(
              assignment_id: assignment.id,
              organization_reference: assignment.organization_reference,
              brand_reference: assignment.brand_reference,
              employee_id: assignment.employee_id,
              branch_reference: assignment.branch_reference,
              assignment_kind: assignment.assignment_kind,
              effective_from: assignment.effective_from,
              effective_upper_bound: assignment.terminated_at || assignment.effective_until,
              owner_approval_reference: assignment.owner_approval_reference,
              approved_by_actor_reference: assignment.approved_by_actor_reference,
              supersession_generation: assignment.supersession_generation,
              evaluated_at: evaluated_at
            )
          end

          private :new
        end

        private

        def initialize(**attributes)
          attributes.each { |name, value| instance_variable_set("@#{name}", duplicate(value)) }
          freeze
        end

        def duplicate(value)
          value.instance_of?(Time) ? value.dup.utc.freeze : value
        end
      end
    end
  end
end
