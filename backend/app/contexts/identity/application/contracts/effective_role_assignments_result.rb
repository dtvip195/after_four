module Identity
  module Application
    module Contracts
      class EffectiveRoleAssignmentsResult
        STATUSES = %i[found inconsistent unavailable].freeze

        attr_reader :status, :assignments, :failure_reference

        class << self
          def found(assignments)
            unless assignments.is_a?(Array) && assignments.all? { |item| item.is_a?(RoleAssignmentEvidence) }
              raise ArgumentError, "assignments must contain RoleAssignmentEvidence"
            end

            new(status: :found, assignments: assignments.dup.freeze)
          end

          def inconsistent = new(status: :inconsistent)
          def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

        private

        def initialize(status:, assignments: nil, failure_reference: nil)
          @status = status
          @assignments = assignments
          @failure_reference = failure_reference
          freeze
        end
      end
    end
  end
end
