module AccessControl
  module Application
    module UseCases
      class AuthorizeOwnerBranchOperation
        Result = Identity::Application::Contracts::BusinessAuthorizationResult
        Authorization = Identity::Application::Contracts::BusinessAuthorization
        Request = Identity::Application::Contracts::OwnerBusinessAuthorizationRequest

        def initialize(authority:, clock: -> { Time.current })
          @authority = authority
          @clock = clock
        end

        def call(context:, request:)
          return Result.denied(:authority_absent) unless trusted_context?(context)
          return Result.denied(:authority_absent) unless valid_request?(request, context)

          evidence = authority.resolve(
            owner_identity_id: context.owner_identity_id,
            session_id: context.session_id,
            security_version: context.security_version,
            brand_id: context.brand_id,
            owner_brand_assignment_id: context.owner_brand_assignment_id,
            branch_id: request.branch_id.value,
            capability_code: request.capability.value
          )
          return Result.denied(:authority_absent) unless valid_evidence?(evidence, context, request)

          authorization = Authorization.__send__(
            :issue,
            user_id: context.owner_brand_assignment_id,
            session_id: context.session_id,
            brand_id: context.brand_id,
            branch_id: request.branch_id.value,
            capability: request.capability,
            authority_kind: :brand_ownership,
            membership_id: context.owner_brand_assignment_id,
            granted_capabilities: evidence.fetch(:granted_capabilities),
            employee_id: nil,
            evaluated_at: clock.call.utc,
            assurance_reference: context.owner_brand_assignment_id,
            correlation_reference: request.correlation_reference.value,
            role_key: "owner"
          )
          Result.allowed(authorization)
        rescue KeyError, ArgumentError, TypeError
          Result.denied(:authority_absent)
        end

        private

        attr_reader :authority, :clock

        def trusted_context?(context)
          Identity::Application::Contracts::TrustedOwnerContext.trusted?(context) &&
            context.brand_id.present? && context.owner_brand_assignment_id.present?
        end

        def valid_request?(request, context)
          request.is_a?(Request) && request.context.equal?(context) &&
            context.selected_branch_id == request.branch_id.value &&
            (request.resource_branch_id.nil? ||
              request.resource_branch_id.value == request.branch_id.value)
        end

        def valid_evidence?(evidence, context, request)
          evidence.is_a?(Hash) && evidence[:brand_id] == context.brand_id &&
            evidence[:branch_id] == request.branch_id.value &&
            evidence[:owner_brand_assignment_id] == context.owner_brand_assignment_id
        end
      end
    end
  end
end
