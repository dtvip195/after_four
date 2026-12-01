module Workforce
  module Domain
    module Aggregates
      class EmployeeBranchAssignment
        KINDS = %i[primary temporary].freeze
        TEMPORARY_MAXIMUM_SECONDS = 90 * 24 * 60 * 60
        MAX_GENERATION = 2_147_483_647

        attr_reader :id, :organization_reference, :brand_reference, :employee_id,
          :branch_reference, :assignment_kind, :effective_from, :effective_until,
          :terminated_at, :reason, :owner_approval_reference,
          :approved_by_actor_reference, :termination_approval_reference,
          :ended_by_actor_reference, :supersession_generation,
          :superseded_by_assignment_id, :superseded_at, :lock_version,
          :created_at, :updated_at

        class << self
          def create(
            id:, organization_reference:, brand_reference:, employee_id:, branch_reference:,
            assignment_kind:, effective_from:, effective_until:, reason:,
            owner_approval_reference:, approved_by_actor_reference:, recorded_at:
          )
            new(
              id: id,
              organization_reference: organization_reference,
              brand_reference: brand_reference,
              employee_id: employee_id,
              branch_reference: branch_reference,
              assignment_kind: assignment_kind,
              effective_from: effective_from,
              effective_until: effective_until,
              terminated_at: nil,
              reason: reason,
              owner_approval_reference: owner_approval_reference,
              approved_by_actor_reference: approved_by_actor_reference,
              termination_approval_reference: nil,
              ended_by_actor_reference: nil,
              supersession_generation: 0,
              superseded_by_assignment_id: nil,
              superseded_at: nil,
              lock_version: 0,
              created_at: recorded_at,
              updated_at: recorded_at
            )
          end

          def reconstitute(**attributes)
            new(**attributes)
          end

          private :new
        end

        def primary? = assignment_kind == :primary
        def temporary? = assignment_kind == :temporary
        def superseded? = !superseded_by_assignment_id.nil?
        def terminated? = !terminated_at.nil?

        def terminate(approval_reference:, ended_by_actor_reference:, recorded_at:)
          raise ArgumentError, "assignment lifecycle is already closed" if terminated? || superseded?
          raise ArgumentError, "termination recording time must advance" unless recorded_at > updated_at

          copy(
            terminated_at: recorded_at,
            termination_approval_reference: approval_reference,
            ended_by_actor_reference: ended_by_actor_reference,
            lock_version: lock_version + 1,
            updated_at: recorded_at
          )
        end

        def supersede_with(
          successor_id:, brand_reference:, branch_reference:, assignment_kind:,
          effective_from:, effective_until:, reason:, owner_approval_reference:,
          approved_by_actor_reference:, recorded_at:
        )
          raise ArgumentError, "assignment lifecycle is already closed" if terminated? || superseded?
          raise ArgumentError, "supersession recording time must advance" unless recorded_at > updated_at
          raise ArgumentError, "assignment generation is exhausted" if supersession_generation == MAX_GENERATION

          successor = self.class.__send__(
            :new,
            id: successor_id,
            organization_reference: organization_reference,
            brand_reference: brand_reference,
            employee_id: employee_id,
            branch_reference: branch_reference,
            assignment_kind: assignment_kind,
            effective_from: effective_from,
            effective_until: effective_until,
            terminated_at: nil,
            reason: reason,
            owner_approval_reference: owner_approval_reference,
            approved_by_actor_reference: approved_by_actor_reference,
            termination_approval_reference: nil,
            ended_by_actor_reference: nil,
            supersession_generation: supersession_generation + 1,
            superseded_by_assignment_id: nil,
            superseded_at: nil,
            lock_version: 0,
            created_at: recorded_at,
            updated_at: recorded_at
          )
          predecessor = copy(
            superseded_by_assignment_id: successor.id,
            superseded_at: recorded_at,
            lock_version: lock_version + 1,
            updated_at: recorded_at
          )

          [ predecessor, successor ].freeze
        end

        def effective_at?(as_of:)
          evaluated_at = timestamp(as_of, :as_of)
          return false if superseded?

          upper_bound = terminated_at || effective_until
          effective_from <= evaluated_at && (upper_bound.nil? || evaluated_at < upper_bound)
        end

        private

        def copy(**overrides)
          self.class.__send__(
            :new,
            **{
              id: id,
              organization_reference: organization_reference,
              brand_reference: brand_reference,
              employee_id: employee_id,
              branch_reference: branch_reference,
              assignment_kind: assignment_kind,
              effective_from: effective_from,
              effective_until: effective_until,
              terminated_at: terminated_at,
              reason: reason,
              owner_approval_reference: owner_approval_reference,
              approved_by_actor_reference: approved_by_actor_reference,
              termination_approval_reference: termination_approval_reference,
              ended_by_actor_reference: ended_by_actor_reference,
              supersession_generation: supersession_generation,
              superseded_by_assignment_id: superseded_by_assignment_id,
              superseded_at: superseded_at,
              lock_version: lock_version,
              created_at: created_at,
              updated_at: updated_at
            }.merge(overrides)
          )
        end

        def initialize(
          id:, organization_reference:, brand_reference:, employee_id:, branch_reference:,
          assignment_kind:, effective_from:, effective_until:, terminated_at:, reason:,
          owner_approval_reference:, approved_by_actor_reference:,
          termination_approval_reference:, ended_by_actor_reference:,
          supersession_generation:, superseded_by_assignment_id:, superseded_at:,
          lock_version:, created_at:, updated_at:
        )
          @id = exact(id, ValueObjects::EmployeeBranchAssignmentId, :id)
          @organization_reference = exact(organization_reference, ValueObjects::OrganizationReference, :organization_reference)
          @brand_reference = exact(brand_reference, ValueObjects::BrandReference, :brand_reference)
          @employee_id = exact(employee_id, ValueObjects::EmployeeId, :employee_id)
          @branch_reference = exact(branch_reference, ValueObjects::BranchReference, :branch_reference)
          @assignment_kind = assignment_kind
          @effective_from = timestamp(effective_from, :effective_from)
          @effective_until = optional_timestamp(effective_until, :effective_until)
          @terminated_at = optional_timestamp(terminated_at, :terminated_at)
          @reason = nonblank_text(reason, :reason)
          @owner_approval_reference = exact(owner_approval_reference, ValueObjects::OwnerApprovalReference, :owner_approval_reference)
          @approved_by_actor_reference = exact(
            approved_by_actor_reference, ValueObjects::ApprovingActorReference, :approved_by_actor_reference
          )
          @termination_approval_reference = optional_exact(
            termination_approval_reference, ValueObjects::OwnerApprovalReference, :termination_approval_reference
          )
          @ended_by_actor_reference = optional_exact(
            ended_by_actor_reference, ValueObjects::ApprovingActorReference, :ended_by_actor_reference
          )
          @supersession_generation = bounded_integer(supersession_generation, :supersession_generation, MAX_GENERATION)
          @superseded_by_assignment_id = optional_exact(
            superseded_by_assignment_id, ValueObjects::EmployeeBranchAssignmentId, :superseded_by_assignment_id
          )
          @superseded_at = optional_timestamp(superseded_at, :superseded_at)
          @lock_version = bounded_integer(lock_version, :lock_version)
          @created_at = timestamp(created_at, :created_at)
          @updated_at = timestamp(updated_at, :updated_at)

          validate_kind_and_schedule!
          validate_termination!
          validate_supersession!
          validate_recording_times!
          freeze
        end

        def exact(value, klass, name)
          raise ArgumentError, "#{name} must be #{klass.name.split('::').last}" unless value.instance_of?(klass)

          value
        end

        def optional_exact(value, klass, name)
          value.nil? ? nil : exact(value, klass, name)
        end

        def timestamp(value, name)
          raise ArgumentError, "#{name} must be a UTC Time" unless value.instance_of?(Time) && value.utc?

          value.dup.freeze
        end

        def optional_timestamp(value, name)
          value.nil? ? nil : timestamp(value, name)
        end

        def nonblank_text(value, name)
          unless value.is_a?(String) && !value.empty? && !value.match?(/\A[[:space:]]*\z/)
            raise ArgumentError, "#{name} must be a nonblank String"
          end

          value.dup.freeze
        end

        def bounded_integer(value, name, maximum = nil)
          valid = value.instance_of?(Integer) && value >= 0 && (maximum.nil? || value <= maximum)
          raise ArgumentError, "#{name} must be a nonnegative Integer" unless valid

          value
        end

        def validate_kind_and_schedule!
          raise ArgumentError, "assignment_kind is invalid" unless KINDS.include?(assignment_kind)
          raise ArgumentError, "effective_until must be after effective_from" if effective_until && effective_until <= effective_from

          return unless assignment_kind == :temporary

          raise ArgumentError, "temporary assignment requires effective_until" unless effective_until
          if effective_until - effective_from > TEMPORARY_MAXIMUM_SECONDS
            raise ArgumentError, "temporary assignment exceeds 90 consecutive 24-hour periods"
          end
        end

        def validate_termination!
          triplet = [ terminated_at, termination_approval_reference, ended_by_actor_reference ]
          unless triplet.all?(&:nil?) || triplet.none?(&:nil?)
            raise ArgumentError, "termination evidence must be complete"
          end
          return unless terminated_at

          raise ArgumentError, "termination precedes effective start" if terminated_at < effective_from
          if effective_until && terminated_at >= effective_until
            raise ArgumentError, "termination must precede scheduled end"
          end
        end

        def validate_supersession!
          pair = [ superseded_by_assignment_id, superseded_at ]
          raise ArgumentError, "supersession evidence must be complete" unless pair.all?(&:nil?) || pair.none?(&:nil?)
          if superseded_by_assignment_id == id
            raise ArgumentError, "assignment cannot supersede itself"
          end
        end

        def validate_recording_times!
          raise ArgumentError, "updated_at precedes created_at" if updated_at < created_at
          raise ArgumentError, "termination is after recording" if terminated_at && terminated_at > updated_at
          if superseded_at && superseded_at != updated_at
            raise ArgumentError, "supersession time must equal updated_at"
          end
        end
      end
    end
  end
end
