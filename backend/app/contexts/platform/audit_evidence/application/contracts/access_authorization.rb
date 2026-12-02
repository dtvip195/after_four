module Platform
  module AuditEvidence
    module Application
      module Contracts
        class AccessAuthorization
          OPERATIONS = %i[read export integrity_manifest].freeze
          ISSUANCE_MARKER = Object.new.freeze
          private_constant :ISSUANCE_MARKER

          attr_reader :operation, :organization_reference, :actor_user_id,
            :actor_session_id, :authorization_reference, :assurance_reference,
            :authorized_at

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
            actor_user_id:,
            actor_session_id:,
            authorization_reference:,
            assurance_reference:,
            authorized_at:,
            issuance_marker:
          )
            raise ArgumentError, "untrusted access authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)
            raise ArgumentError, "operation is not registered" unless OPERATIONS.include?(operation)
            unless organization_reference.is_a?(Domain::OrganizationReference)
              raise ArgumentError, "organization_reference must be Audit-owned"
            end
            unless authorized_at.instance_of?(Time) && authorized_at.utc?
              raise ArgumentError, "authorized_at must be a UTC Time"
            end

            @operation = operation
            @organization_reference = organization_reference
            @actor_user_id = Domain::UuidReference.new(actor_user_id)
            @actor_session_id = Domain::UuidReference.new(actor_session_id)
            @authorization_reference = Domain::UuidReference.new(authorization_reference)
            @assurance_reference = Domain::UuidReference.new(assurance_reference)
            @authorized_at = authorized_at.dup.freeze
            @issuance_marker = issuance_marker
            freeze
          end

          def issued_with?(marker)
            @issuance_marker.equal?(marker)
          end

          def initialize_copy(_source)
            raise TypeError, "AccessAuthorization cannot be copied"
          end
        end
      end
    end
  end
end
