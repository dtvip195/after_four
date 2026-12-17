module Catalog
  module Application
    module Contracts
      class AdministrationAuthorization
        OPERATIONS = [ :catalog_read, *Application::OperationRegistry.keys ].freeze
        AUTHORITY_KINDS = %i[permission_profile brand_ownership].freeze
        UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :operation, :brand_id, :actor_id, :session_id,
          :correlation_id, :assurance_reference, :membership_reference,
          :authority_kind, :authorized_at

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
          operation:, brand_id:, actor_id:, session_id:, correlation_id:,
          assurance_reference:, membership_reference:, authority_kind:, authorized_at:,
          issuance_marker:
        )
          raise ArgumentError, "untrusted Catalog authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "Catalog operation is not registered" unless OPERATIONS.include?(operation)
          identifiers = [ brand_id, actor_id, session_id, correlation_id,
            assurance_reference, membership_reference ]
          unless identifiers.all? { |value| value.is_a?(String) && value.match?(UUID_PATTERN) }
            raise ArgumentError, "Catalog authorization identifiers must be canonical UUIDs"
          end
          unless authorized_at.instance_of?(Time) && authorized_at.utc?
            raise ArgumentError, "authorized_at must be UTC Time"
          end
          unless AUTHORITY_KINDS.include?(authority_kind)
            raise ArgumentError, "Catalog authority kind is invalid"
          end

          @operation = operation
          @brand_id = brand_id.dup.freeze
          @actor_id = actor_id.dup.freeze
          @session_id = session_id.dup.freeze
          @correlation_id = correlation_id.dup.freeze
          @assurance_reference = assurance_reference.dup.freeze
          @membership_reference = membership_reference.dup.freeze
          @authority_kind = authority_kind
          @authorized_at = authorized_at.dup.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def issued_with?(marker) = @issuance_marker.equal?(marker)

        def initialize_copy(_source)
          raise TypeError, "AdministrationAuthorization cannot be copied"
        end
      end
    end
  end
end
