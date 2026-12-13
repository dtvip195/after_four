module CashManagement
  module Application
    module Contracts
      class CommandAuthorization
        OPERATIONS = %i[
          read open count handover_request handover_accept close force_close dispose
          authorize_movement execute_movement
        ].freeze
        CAPABILITIES = {
          read: "pos.cash.sessions.read",
          open: "pos.cash.sessions.open",
          count: "pos.cash.sessions.count",
          handover_request: "pos.cash.sessions.handover",
          handover_accept: "pos.cash.sessions.handover",
          close: "pos.cash.sessions.close",
          force_close: "pos.cash.sessions.force_close",
          dispose: "pos.cash.discrepancies.dispose",
          authorize_movement: "pos.cash.movements.authorize",
          execute_movement: "pos.cash.movements.execute"
        }.freeze
        AUTHORITY_KINDS = %i[owner branch_manager staff].freeze
        UUID_FORMAT = Domain::Entities::CashMovement::UUID_FORMAT
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :operation, :actor_id, :organization_id, :branch_id, :session_id,
          :correlation_id, :capability, :authority_kind, :role_assignment_reference,
          :employee_reference, :assurance_reference, :authorized_at

        def self.trusted?(value, operation: nil)
          value.instance_of?(self) && value.frozen? &&
            value.__send__(:issued_with?, ISSUANCE_MARKER) &&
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
          raise ArgumentError, "untrusted Cash authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "Cash operation is invalid" unless OPERATIONS.include?(operation)
          raise ArgumentError, "Cash capability is invalid" unless capability == CAPABILITIES.fetch(operation)
          raise ArgumentError, "Cash authority kind is invalid" unless AUTHORITY_KINDS.include?(authority_kind)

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
          raise ArgumentError, "Cash authorization time is required" unless authorized_at.respond_to?(:to_time)

          @authorized_at = authorized_at.to_time.utc.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def uuid(value)
          canonical = value.to_s.downcase
          raise ArgumentError, "Cash authorization identifiers must be UUIDs" unless canonical.match?(UUID_FORMAT)

          canonical.freeze
        end

        def optional_uuid(value)
          value.nil? ? nil : uuid(value)
        end

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end
      end
    end
  end
end
