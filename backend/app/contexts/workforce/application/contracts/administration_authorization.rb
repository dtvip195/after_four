module Workforce
  module Application
    module Contracts
      class AdministrationAuthorization
        OPERATIONS = %i[
          employee_create
          assignment_create
          assignment_terminate
          assignment_supersede
        ].freeze
        UUID_PATTERN = Domain::ValueObjects::OrganizationReference::UUID_PATTERN
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :operation, :organization_reference, :approving_actor_reference,
          :session_reference, :owner_approval_reference, :assurance_reference,
          :role_assignment_reference, :authorized_at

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
          operation:,
          organization_reference:,
          approving_actor_reference:,
          session_reference:,
          owner_approval_reference:,
          assurance_reference:,
          role_assignment_reference:,
          authorized_at:,
          issuance_marker:
        )
          raise ArgumentError, "untrusted administration authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "operation is not registered" unless OPERATIONS.include?(operation)
          unless organization_reference.instance_of?(Domain::ValueObjects::OrganizationReference)
            raise ArgumentError, "organization_reference must be OrganizationReference"
          end
          unless approving_actor_reference.instance_of?(Domain::ValueObjects::ApprovingActorReference)
            raise ArgumentError, "approving_actor_reference must be ApprovingActorReference"
          end
          unless owner_approval_reference.instance_of?(Domain::ValueObjects::OwnerApprovalReference)
            raise ArgumentError, "owner_approval_reference must be OwnerApprovalReference"
          end
          unless session_reference.is_a?(String) && session_reference.match?(UUID_PATTERN)
            raise ArgumentError, "session_reference must be a canonical UUID"
          end
          unless assurance_reference.is_a?(String) && assurance_reference.match?(UUID_PATTERN)
            raise ArgumentError, "assurance_reference must be a canonical UUID"
          end
          unless role_assignment_reference.is_a?(String) && role_assignment_reference.match?(UUID_PATTERN)
            raise ArgumentError, "role_assignment_reference must be a canonical UUID"
          end
          unless authorized_at.instance_of?(Time) && authorized_at.utc?
            raise ArgumentError, "authorized_at must be a UTC Time"
          end

          @operation = operation
          @organization_reference = organization_reference
          @approving_actor_reference = approving_actor_reference
          @session_reference = session_reference.dup.freeze
          @owner_approval_reference = owner_approval_reference
          @assurance_reference = assurance_reference.dup.freeze
          @role_assignment_reference = role_assignment_reference.dup.freeze
          @authorized_at = authorized_at.dup.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "AdministrationAuthorization cannot be copied"
        end
      end
    end
  end
end
