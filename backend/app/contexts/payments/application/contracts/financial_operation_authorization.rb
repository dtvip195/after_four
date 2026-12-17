module Payments
  module Application
    module Contracts
      class FinancialOperationAuthorization
        CAPABILITIES = %w[
          pos.payments.evidence.submit
          pos.payments.bank.observe
          pos.payments.review.read
          pos.payments.reconciliation.approve
          pos.payments.refund.request
          pos.payments.refund.approve
          pos.payments.refund.execute
        ].freeze
        AUTHORITY_KINDS = %i[permission_profile brand_ownership].freeze
        UUID_FORMAT = Domain::Aggregates::Payment::UUID_FORMAT
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :actor_id, :brand_id, :branch_id, :session_id, :correlation_id,
          :capability, :authority_kind, :membership_reference, :granted_capabilities, :employee_reference,
          :assurance_reference, :authorized_at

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
          actor_id:, brand_id:, branch_id:, session_id:, correlation_id:, capability:,
          authority_kind:, membership_reference:, employee_reference:, assurance_reference:,
          authorized_at:, issuance_marker:, granted_capabilities: [ capability ]
        )
          raise ArgumentError, "untrusted financial operation authorization" unless
            issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "financial operation capability is invalid" unless
            CAPABILITIES.include?(capability)
          raise ArgumentError, "financial operation authority kind is invalid" unless
            AUTHORITY_KINDS.include?(authority_kind)

          @actor_id = uuid(actor_id)
          @brand_id = uuid(brand_id)
          @branch_id = uuid(branch_id)
          @session_id = uuid(session_id)
          @correlation_id = uuid(correlation_id)
          @capability = capability.dup.freeze
          @authority_kind = authority_kind
          @membership_reference = uuid(membership_reference)
          capabilities = Array(granted_capabilities).map(&:to_s).uniq.sort
          unless capabilities.include?(capability) && (capabilities - CAPABILITIES).empty?
            raise ArgumentError, "financial operation grants are invalid"
          end
          @granted_capabilities = capabilities.map(&:freeze).freeze
          @employee_reference = optional_uuid(employee_reference)
          @assurance_reference = optional_uuid(assurance_reference)
          raise ArgumentError, "financial operation authorization time is required" unless
            authorized_at.respond_to?(:to_time)

          @authorized_at = authorized_at.to_time.utc.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def uuid(value)
          canonical = value.to_s.downcase
          raise ArgumentError, "financial operation identifiers must be UUIDs" unless
            canonical.match?(UUID_FORMAT)

          canonical.freeze
        end

        def optional_uuid(value)
          value.nil? ? nil : uuid(value)
        end

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "FinancialOperationAuthorization cannot be copied"
        end
      end
    end
  end
end
