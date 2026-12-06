module Identity
  module Application
    module Contracts
      class TrustedOwnerContext
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :owner_identity_id, :session_id, :security_version

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER)
        end

        def initialize(owner_identity_id:, session_id:, security_version:, issuance_marker:)
          raise ArgumentError, "untrusted Owner context" unless issuance_marker.equal?(ISSUANCE_MARKER)
          unless [ owner_identity_id, session_id ].all? { |value| SafeFailureReference.valid_value?(value) }
            raise ArgumentError, "Owner context identifiers must be canonical UUIDs"
          end
          raise ArgumentError, "security_version must be positive" unless security_version.is_a?(Integer) && security_version.positive?

          @owner_identity_id = owner_identity_id.dup.freeze
          @session_id = session_id.dup.freeze
          @security_version = security_version
          @issuance_marker = issuance_marker
          freeze
        end

        class << self
          private

          def issue(owner_identity_id:, session_id:, security_version:)
            new(owner_identity_id:, session_id:, security_version:, issuance_marker: ISSUANCE_MARKER)
          end

          private :new
        end

        private

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "TrustedOwnerContext cannot be copied"
        end
      end
    end
  end
end
