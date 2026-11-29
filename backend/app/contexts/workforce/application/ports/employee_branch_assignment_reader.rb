module Workforce
  module Application
    module Ports
      module EmployeeBranchAssignmentReader
        class IncompleteRead < StandardError
          attr_reader :reference

          def initialize(reference:)
            unless reference.is_a?(String) && !reference.match?(/\A[[:space:]]*\z/)
              raise ArgumentError, "reference must be a nonblank String"
            end

            @reference = reference.dup.freeze
            super("employee branch assignment read is incomplete")
          end
        end

        class InvalidPersistedGraph < StandardError; end

        def read_complete_lineage(organization_reference:, employee_id:, branch_reference:)
          raise NotImplementedError
        end
      end
    end
  end
end
