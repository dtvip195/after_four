module Identity
  module Application
    module Contracts
      class BusinessActionAssuranceEvidence
        attr_reader :user_id, :session_id, :organization_id, :branch_id,
          :action_code, :intent, :verified_at, :expires_at, :assurance_reference

        def initialize(user_id:, session_id:, organization_id:, branch_id:, action_code:,
          intent:, verified_at:, expires_at:, assurance_reference:)
          @user_id = user_id
          @session_id = session_id
          @organization_id = organization_id
          @branch_id = branch_id
          @action_code = action_code
          @intent = intent
          @verified_at = verified_at
          @expires_at = expires_at
          @assurance_reference = assurance_reference
          unless intent.is_a?(BusinessActionIntent) && assurance_reference.is_a?(SafeFailureReference)
            raise ArgumentError, "action assurance evidence is malformed"
          end
          freeze
        end
      end
    end
  end
end
