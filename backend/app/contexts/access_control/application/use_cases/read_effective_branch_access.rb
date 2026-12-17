module AccessControl
  module Application
    module UseCases
      class ReadEffectiveBranchAccess
        Context = Identity::Application::Contracts::TrustedAuthorizationContext

        def initialize(authority:)
          @authority = authority
        end

        def call(context:)
          return unless Context.trusted?(context)
          return unless context.brand_id.present? && context.branch_id.present? &&
            context.workforce_branch_membership_id.present?

          evidence = authority.effective_access(
            user_id: context.user_id,
            session_id: context.session_id,
            security_version: context.security_version,
            brand_id: context.brand_id,
            membership_id: context.workforce_branch_membership_id,
            branch_id: context.branch_id
          )
          return unless evidence && evidence.fetch(:brand_id) == context.brand_id &&
            evidence.fetch(:branch_id) == context.branch_id &&
            evidence.fetch(:membership_id) == context.workforce_branch_membership_id

          {
            role_key: evidence.fetch(:role_key),
            capabilities: evidence.fetch(:granted_capabilities)
          }.freeze
        rescue KeyError, ArgumentError, TypeError
          nil
        end

        private

        attr_reader :authority
      end
    end
  end
end
