module Reporting
  module Application
    module Contracts
      class DailyClosingAuthorization
        OPERATIONS = %i[read prepare finalize].freeze
        AUTHORITY_KINDS = %i[permission_profile brand_ownership].freeze
        UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :operation, :actor_id, :brand_id, :branch_id, :session_id,
          :correlation_id, :capability, :authority_kind, :membership_reference,
          :employee_reference, :assurance_reference, :authorized_at

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER)
        end

        class << self
          private

          def issue(**attributes)
            new(**attributes, issuance_marker: ISSUANCE_MARKER)
          end

          private :new
        end

        private

        def initialize(
          operation:, actor_id:, brand_id:, branch_id:, session_id:, correlation_id:,
          capability:, authority_kind:, membership_reference:, employee_reference:,
          assurance_reference:, authorized_at:, issuance_marker:
        )
          raise ArgumentError, "untrusted Daily Closing authorization" unless
            issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "Daily Closing operation is invalid" unless OPERATIONS.include?(operation)
          raise ArgumentError, "Daily Closing authority is invalid" unless
            AUTHORITY_KINDS.include?(authority_kind)
          @operation = operation
          @actor_id = uuid(actor_id)
          @brand_id = uuid(brand_id)
          @branch_id = uuid(branch_id)
          @session_id = uuid(session_id)
          @correlation_id = uuid(correlation_id)
          @capability = capability.to_s.freeze
          @authority_kind = authority_kind
          @membership_reference = uuid(membership_reference)
          @employee_reference = employee_reference && uuid(employee_reference)
          @assurance_reference = assurance_reference && uuid(assurance_reference)
          raise ArgumentError, "Daily Closing authorization time is required" unless
            authorized_at.respond_to?(:to_time)

          @authorized_at = authorized_at.to_time.utc.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def uuid(value)
          canonical = value.to_s.downcase
          raise ArgumentError, "Daily Closing identifier is invalid" unless canonical.match?(UUID_PATTERN)

          canonical.freeze
        end

        def issued_with?(marker) = @issuance_marker.equal?(marker)
      end
    end
  end
end
