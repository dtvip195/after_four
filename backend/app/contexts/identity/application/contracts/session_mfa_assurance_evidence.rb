module Identity
  module Application
    module Contracts
      class SessionMfaAssuranceEvidence
        UUID_PATTERN = IdentityBranchReference::UUID_PATTERN
        ACTION_CODE_PATTERN = /\A[a-z][a-z0-9_.:-]{2,119}\z/
        SESSION_ACTION_CODE = "identity.session.mfa".freeze

        attr_reader :user_id, :session_id, :organization_id, :branch_id,
          :action_code, :verified_at, :expires_at, :invalidated_at,
          :assurance_reference

        def self.inherited(_subclass)
          raise TypeError, "#{name} cannot be subclassed"
        end

        def initialize(
          user_id:,
          session_id:,
          organization_id:,
          branch_id:,
          action_code:,
          organization_scoped:,
          verified_at:,
          expires_at:,
          invalidated_at:,
          assurance_reference:
        )
          @user_id = uuid(user_id, :user_id)
          @session_id = uuid(session_id, :session_id)
          @organization_id = uuid(organization_id, :organization_id)
          @organization_scoped = boolean(organization_scoped, :organization_scoped)
          @branch_id = branch_scope(branch_id)
          @action_code = action(action_code)
          @verified_at = timestamp(verified_at, :verified_at)
          @expires_at = timestamp(expires_at, :expires_at)
          @invalidated_at = invalidated_at.nil? ? nil : timestamp(invalidated_at, :invalidated_at)
          unless assurance_reference.is_a?(SafeFailureReference)
            raise ArgumentError, "assurance_reference must be a SafeFailureReference"
          end
          raise ArgumentError, "expires_at must be after verified_at" unless @expires_at > @verified_at
          if @invalidated_at && @invalidated_at < @verified_at
            raise ArgumentError, "invalidated_at must not predate verified_at"
          end

          @assurance_reference = assurance_reference
          freeze
        end

        def organization_scoped? = @organization_scoped

        def valid_for?(
          user_id:,
          session_id:,
          organization_id:,
          branch_id:,
          action_code:,
          organization_scoped:,
          evaluated_at:
        )
          evaluated_at.instance_of?(Time) && evaluated_at.utc? &&
            self.user_id == user_id && self.session_id == session_id &&
            self.organization_id == organization_id && self.branch_id == branch_id &&
            self.action_code == action_code && organization_scoped? == organization_scoped &&
            invalidated_at.nil? && verified_at <= evaluated_at && evaluated_at < expires_at
        end

        private

        def uuid(value, name)
          unless value.is_a?(String) && UUID_PATTERN.match?(value)
            raise ArgumentError, "#{name} must be a canonical UUID"
          end

          value.dup.freeze
        end

        def boolean(value, name)
          raise ArgumentError, "#{name} must be boolean" unless [ true, false ].include?(value)

          value
        end

        def branch_scope(value)
          if organization_scoped?
            raise ArgumentError, "Organization-scoped evidence cannot name a Branch" unless value.nil?

            return nil
          end

          uuid(value, :branch_id)
        end

        def action(value)
          unless value.is_a?(String) && value.match?(ACTION_CODE_PATTERN)
            raise ArgumentError, "action_code is malformed"
          end

          value.dup.freeze
        end

        def timestamp(value, name)
          value = value.to_time.utc if value.respond_to?(:to_time)
          raise ArgumentError, "#{name} must be a UTC Time" unless value.instance_of?(Time) && value.utc?

          value.dup.freeze
        end
      end
    end
  end
end
