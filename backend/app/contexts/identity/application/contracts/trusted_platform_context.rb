module Identity
  module Application
    module Contracts
      class TrustedPlatformContext
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :root_identity_id, :session_id, :security_version

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER)
        end

        def initialize(root_identity_id:, session_id:, security_version:, issuance_marker:)
          raise ArgumentError, "untrusted Platform context" unless issuance_marker.equal?(ISSUANCE_MARKER)
          unless [ root_identity_id, session_id ].all? { |value| SafeFailureReference.valid_value?(value) }
            raise ArgumentError, "Platform context identifiers must be canonical UUIDs"
          end
          raise ArgumentError, "security_version must be positive" unless security_version.is_a?(Integer) && security_version.positive?

          @root_identity_id = root_identity_id.dup.freeze
          @session_id = session_id.dup.freeze
          @security_version = security_version
          @issuance_marker = issuance_marker
          freeze
        end

        class << self
          private

          def issue(root_identity_id:, session_id:, security_version:)
            new(root_identity_id:, session_id:, security_version:, issuance_marker: ISSUANCE_MARKER)
          end

          private :new
        end

        private

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "TrustedPlatformContext cannot be copied"
        end
      end
    end
  end
end
