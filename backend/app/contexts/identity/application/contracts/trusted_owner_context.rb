module Identity
  module Application
    module Contracts
      class TrustedOwnerContext
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :owner_identity_id, :session_id, :security_version,
          :brand_id, :owner_brand_assignment_id, :selected_branch_id

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER)
        end

        def initialize(owner_identity_id:, session_id:, security_version:, issuance_marker:,
          brand_id: nil, owner_brand_assignment_id: nil, selected_branch_id: nil)
          raise ArgumentError, "untrusted Owner context" unless issuance_marker.equal?(ISSUANCE_MARKER)
          unless [ owner_identity_id, session_id ].all? { |value| SafeFailureReference.valid_value?(value) }
            raise ArgumentError, "Owner context identifiers must be canonical UUIDs"
          end
          raise ArgumentError, "security_version must be positive" unless security_version.is_a?(Integer) && security_version.positive?
          unless brand_id.nil? == owner_brand_assignment_id.nil?
            raise ArgumentError, "Owner Brand and assignment identifiers must be supplied together"
          end
          valid_brand_context = [ brand_id, owner_brand_assignment_id ].compact.all? do |value|
            SafeFailureReference.valid_value?(value)
          end
          if brand_id && !valid_brand_context
            raise ArgumentError, "Owner Brand context identifiers must be canonical UUIDs"
          end
          if selected_branch_id && (!brand_id || !SafeFailureReference.valid_value?(selected_branch_id))
            raise ArgumentError, "Owner selected Branch must be a canonical UUID inside a Brand context"
          end

          @owner_identity_id = owner_identity_id.dup.freeze
          @session_id = session_id.dup.freeze
          @security_version = security_version
          @brand_id = brand_id&.dup&.freeze
          @owner_brand_assignment_id = owner_brand_assignment_id&.dup&.freeze
          @selected_branch_id = selected_branch_id&.dup&.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        class << self
          private

          def issue(owner_identity_id:, session_id:, security_version:, brand_id: nil,
            owner_brand_assignment_id: nil, selected_branch_id: nil)
            new(
              owner_identity_id:,
              session_id:,
              security_version:,
              brand_id:,
              owner_brand_assignment_id:,
              selected_branch_id:,
              issuance_marker: ISSUANCE_MARKER
            )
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
