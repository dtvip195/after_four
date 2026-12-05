module Payments
  module Application
    module Contracts
      class SettlementAuthorization
        CAPABILITIES = {
          "pos.payments.cash.confirm" => "cash",
          "pos.payments.reconciliation.approve" => "bank_transfer"
        }.freeze
        AUTHORITY_KINDS = %i[owner branch_manager staff].freeze
        UUID_FORMAT = Domain::Aggregates::Payment::UUID_FORMAT
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :actor_id, :organization_id, :branch_id, :session_id, :correlation_id,
          :capability, :authority_kind, :role_assignment_reference, :employee_reference,
          :assurance_reference, :authorized_at, :payment_method

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? &&
            value.__send__(:issued_with?, ISSUANCE_MARKER)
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
          actor_id:, organization_id:, branch_id:, session_id:, correlation_id:, capability:,
          authority_kind:, role_assignment_reference:, employee_reference:, assurance_reference:,
          authorized_at:, issuance_marker:
        )
          raise ArgumentError, "untrusted Payment settlement authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)
          payment_method = CAPABILITIES[capability]
          raise ArgumentError, "Payment settlement capability is invalid" unless payment_method
          raise ArgumentError, "Payment settlement authority kind is invalid" unless AUTHORITY_KINDS.include?(authority_kind)

          @actor_id = uuid(actor_id)
          @organization_id = uuid(organization_id)
          @branch_id = uuid(branch_id)
          @session_id = uuid(session_id)
          @correlation_id = uuid(correlation_id)
          @capability = capability.dup.freeze
          @payment_method = payment_method.freeze
          @authority_kind = authority_kind
          @role_assignment_reference = uuid(role_assignment_reference)
          @employee_reference = optional_uuid(employee_reference)
          @assurance_reference = optional_uuid(assurance_reference)
          raise ArgumentError, "Payment settlement authorization time is required" unless authorized_at.respond_to?(:to_time)

          @authorized_at = authorized_at.to_time.utc.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def uuid(value)
          canonical = value.to_s.downcase
          raise ArgumentError, "Payment settlement identifiers must be UUIDs" unless canonical.match?(UUID_FORMAT)

          canonical.freeze
        end

        def optional_uuid(value)
          value.nil? ? nil : uuid(value)
        end

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "SettlementAuthorization cannot be copied"
        end
      end
    end
  end
end
