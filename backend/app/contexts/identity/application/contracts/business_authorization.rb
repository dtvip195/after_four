module Identity
  module Application
    module Contracts
      class BusinessAuthorization
        AUTHORITY_KINDS = %i[permission_profile brand_ownership].freeze
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :user_id, :session_id, :brand_id, :branch_id, :capability,
          :authority_kind, :membership_id, :granted_capabilities, :employee_id, :evaluated_at,
          :assurance_reference, :correlation_reference, :role_key

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER)
        end

        alias actor_id user_id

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
          brand_id:,
          branch_id:,
          capability:,
          authority_kind:,
          membership_id:,
          granted_capabilities:,
          employee_id:,
          evaluated_at:,
          assurance_reference:,
          correlation_reference:,
          role_key: nil,
          issuance_marker:
        )
          raise ArgumentError, "untrusted business authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "invalid authority kind" unless AUTHORITY_KINDS.include?(authority_kind)

          @user_id = user_id.dup.freeze
          @session_id = session_id.dup.freeze
          @brand_id = brand_id.dup.freeze
          @branch_id = branch_id.dup.freeze
          @capability = capability
          @authority_kind = authority_kind
          @membership_id = membership_id.dup.freeze
          capabilities = Array(granted_capabilities).map(&:to_s).uniq.sort
          unless capabilities.include?(capability.value)
            raise ArgumentError, "authorized capability must be present in the effective grants"
          end
          @granted_capabilities = capabilities.map(&:freeze).freeze
          @employee_id = employee_id&.dup&.freeze
          @evaluated_at = evaluated_at.dup.utc.freeze
          @assurance_reference = assurance_reference
          @correlation_reference = correlation_reference
          unless role_key.nil? || %w[staff manager owner].include?(role_key)
            raise ArgumentError, "invalid operational role key"
          end
          @role_key = role_key&.dup&.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        private

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "BusinessAuthorization cannot be copied"
        end
      end
    end
  end
end
