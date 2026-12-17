module AccessControl
  module Application
    module UseCases
      class AuthorizeBranchOperation
        Result = Identity::Application::Contracts::BusinessAuthorizationResult
        Authorization = Identity::Application::Contracts::BusinessAuthorization

        def initialize(authority:, clock: -> { Time.current })
          @authority = authority
          @clock = clock
        end

        def call(context:, request:)
          return Result.denied(:authority_absent) unless trusted_brand_context?(context)
          return Result.denied(:authority_absent) unless valid_request?(request, context)

          evidence = authority.resolve(
            user_id: context.user_id,
            session_id: context.session_id,
            security_version: context.security_version,
            brand_id: context.brand_id,
            membership_id: context.workforce_branch_membership_id,
            branch_id: request.branch_id.value,
            capability_code: request.capability.value
          )
          return Result.denied(:authority_absent) unless evidence
          return Result.dependency_unavailable unless evidence.fetch(:brand_id)

          authorization = Authorization.__send__(
            :issue,
            user_id: context.user_id,
            session_id: context.session_id,
            brand_id: evidence.fetch(:brand_id),
            branch_id: evidence.fetch(:branch_id),
            capability: request.capability,
            authority_kind: :permission_profile,
            membership_id: evidence.fetch(:membership_id),
            granted_capabilities: evidence.fetch(:granted_capabilities),
            employee_id: nil,
            evaluated_at: clock.call.utc,
            assurance_reference: evidence.fetch(:membership_id),
            correlation_reference: request.correlation_reference.value,
            role_key: evidence.fetch(:role_key)
          )
          Result.allowed(authorization)
        rescue KeyError, ArgumentError, TypeError
          Result.denied(:authority_absent)
        end

        private

        attr_reader :authority, :clock

        def trusted_brand_context?(context)
          Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context) &&
            context.brand_id.present? && context.branch_id.present? &&
            context.workforce_branch_membership_id.present?
        end

        def valid_request?(request, context)
          request.is_a?(Identity::Application::Contracts::BusinessAuthorizationRequest) &&
            request.branch_id.value == context.branch_id &&
            (request.resource_branch_id.nil? || request.resource_branch_id.value == context.branch_id)
        end
      end
    end
  end
end
