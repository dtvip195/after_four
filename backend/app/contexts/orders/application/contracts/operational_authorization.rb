module Orders
  module Application
    module Contracts
      class OperationalAuthorization
        OPERATIONS = %i[exception_read cancel_request cancel_approve exception_close].freeze
        CAPABILITIES = {
          exception_read: "pos.orders.exceptions.read",
          cancel_request: "pos.orders.cancel",
          cancel_approve: "pos.orders.cancel.approve",
          exception_close: "pos.orders.exceptions.close"
        }.freeze
        UUID_FORMAT = Domain::Aggregates::Order::UUID_FORMAT
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :operation, :actor_id, :organization_id, :branch_id, :session_id,
          :correlation_id, :capability, :authority_kind, :role_assignment_reference,
          :employee_reference, :assurance_reference, :authorized_at

        def self.trusted?(value, operation: nil)
          value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER) &&
            (operation.nil? || value.operation == operation)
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
          operation:, actor_id:, organization_id:, branch_id:, session_id:, correlation_id:,
          capability:, authority_kind:, role_assignment_reference:, employee_reference:,
          assurance_reference:, authorized_at:, issuance_marker:
        )
          raise ArgumentError, "untrusted operational authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "operational command is invalid" unless OPERATIONS.include?(operation)
          raise ArgumentError, "operational capability is invalid" unless capability == CAPABILITIES.fetch(operation)
          raise ArgumentError, "operational authority is invalid" unless %i[owner branch_manager staff].include?(authority_kind)

          @operation = operation
          @actor_id = uuid(actor_id)
          @organization_id = uuid(organization_id)
          @branch_id = uuid(branch_id)
          @session_id = uuid(session_id)
          @correlation_id = uuid(correlation_id)
          @capability = capability.dup.freeze
          @authority_kind = authority_kind
          @role_assignment_reference = uuid(role_assignment_reference)
          @employee_reference = optional_uuid(employee_reference)
          @assurance_reference = optional_uuid(assurance_reference)
          raise ArgumentError, "operational authorization time is required" unless authorized_at.respond_to?(:to_time)
          @authorized_at = authorized_at.to_time.utc.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def uuid(value)
          canonical = value.to_s.downcase
          raise ArgumentError, "operational identifier must be a UUID" unless canonical.match?(UUID_FORMAT)
          canonical.freeze
        end

        def optional_uuid(value) = value.nil? ? nil : uuid(value)
        def issued_with?(marker) = @issuance_marker.equal?(marker)
      end
    end
  end
end
