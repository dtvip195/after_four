module Workforce
  module Application
    module Contracts
      class ResolveEffectiveEmployeeBranchAccessResult
        STATUSES = %i[effective not_effective invalid inconsistent unavailable].freeze

        attr_reader :status, :access, :failure_reference

        class << self
          def effective(access)
            unless access.instance_of?(EffectiveEmployeeBranchAccess)
              raise ArgumentError, "access must be EffectiveEmployeeBranchAccess"
            end

            new(status: :effective, access: access)
          end

          def not_effective = new(status: :not_effective)
          def invalid = new(status: :invalid)
          def inconsistent = new(status: :inconsistent)

          def unavailable(failure_reference)
            unless failure_reference.is_a?(String) && !failure_reference.match?(/\A[[:space:]]*\z/)
              raise ArgumentError, "failure_reference must be a nonblank String"
            end

            new(status: :unavailable, failure_reference: failure_reference.dup.freeze)
          end
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

        private

        def initialize(status:, access: nil, failure_reference: nil)
          raise ArgumentError, "invalid status" unless STATUSES.include?(status)
          if status == :effective
            raise ArgumentError, "effective access is required" unless access
            raise ArgumentError, "failure reference is forbidden" if failure_reference
          elsif status == :unavailable
            raise ArgumentError, "failure reference is required" unless failure_reference
            raise ArgumentError, "access is forbidden" if access
          elsif access || failure_reference
            raise ArgumentError, "result payload is forbidden"
          end

          @status = status
          @access = access
          @failure_reference = failure_reference
          freeze
        end
      end
    end
  end
end
