module Identity
  module Application
    module Contracts
      class OrganizationAuthorization
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :user_id, :session_id, :organization_id, :capability,
          :role_assignment_id, :evaluated_at, :assurance_reference,
          :correlation_reference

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
          user_id:,
          session_id:,
          organization_id:,
          capability:,
          role_assignment_id:,
          evaluated_at:,
          assurance_reference:,
          correlation_reference:,
          issuance_marker:
        )
          raise ArgumentError, "untrusted organization authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)

          @user_id = user_id.dup.freeze
          @session_id = session_id.dup.freeze
          @organization_id = organization_id.dup.freeze
          @capability = capability
          @role_assignment_id = role_assignment_id.dup.freeze
          @evaluated_at = evaluated_at.dup.utc.freeze
          @assurance_reference = assurance_reference
          @correlation_reference = correlation_reference
          @issuance_marker = issuance_marker
          freeze
        end

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "OrganizationAuthorization cannot be copied"
        end
      end
    end
  end
end
