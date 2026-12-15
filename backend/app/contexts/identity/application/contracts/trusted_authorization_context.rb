module Identity
  module Application
    module Contracts
      class TrustedAuthorizationContext
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :user_id, :organization_id, :session_id, :brand_id, :branch_id,
          :workforce_branch_membership_id, :security_version

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER)
        end

        def initialize(user_id:, organization_id:, session_id:, issuance_marker:,
          brand_id: nil, branch_id: nil, workforce_branch_membership_id: nil,
          security_version: nil)
          raise ArgumentError, "untrusted authorization context" unless issuance_marker.equal?(ISSUANCE_MARKER)
          unless [ user_id, session_id ].all? { |value| SafeFailureReference.valid_value?(value) }
            raise ArgumentError, "authorization context identifiers must be canonical UUIDs"
          end
          if organization_id && !SafeFailureReference.valid_value?(organization_id)
            raise ArgumentError, "organization_id must be a canonical UUID"
          end
          if brand_id && !SafeFailureReference.valid_value?(brand_id)
            raise ArgumentError, "brand_id must be a canonical UUID"
          end
          if branch_id.nil? != workforce_branch_membership_id.nil?
            raise ArgumentError, "Branch and membership context must be supplied together"
          end
          valid_branch_context = [ branch_id, workforce_branch_membership_id ].compact.all? do |value|
            SafeFailureReference.valid_value?(value)
          end
          if branch_id && !valid_branch_context
            raise ArgumentError, "Branch context identifiers must be canonical UUIDs"
          end
          if security_version && (!security_version.is_a?(Integer) || !security_version.positive?)
            raise ArgumentError, "security_version must be positive"
          end
          raise ArgumentError, "authorization scope is required" unless organization_id || brand_id

          @user_id = user_id.dup.freeze
          @organization_id = organization_id&.dup&.freeze
          @session_id = session_id.dup.freeze
          @brand_id = brand_id&.dup&.freeze
          @branch_id = branch_id&.dup&.freeze
          @workforce_branch_membership_id = workforce_branch_membership_id&.dup&.freeze
          @security_version = security_version
          @issuance_marker = issuance_marker
          freeze
        end

        class << self
          private

          def issue_from_verified_actor(actor)
            case actor
            when BrandAuthenticatedActor
              new(
                user_id: actor.user_id,
                organization_id: actor.organization_id,
                brand_id: actor.brand_id,
                branch_id: actor.branch_id,
                workforce_branch_membership_id: actor.workforce_branch_membership_id,
                session_id: actor.session_id,
                security_version: actor.security_version,
                issuance_marker: ISSUANCE_MARKER
              )
            when AuthenticatedActor
              new(
                user_id: actor.user_id,
                organization_id: actor.organization_id,
                session_id: actor.session_id,
                issuance_marker: ISSUANCE_MARKER
              )
            end
          end

          private :new
        end

        private

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "TrustedAuthorizationContext cannot be copied"
        end
      end
    end
  end
end
