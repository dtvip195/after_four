module Identity
  module Application
    module UseCases
      class AuthorizeBrandOperation
        Contracts = Application::Contracts
        Result = Contracts::BrandAuthorizationResult

        def initialize(authority:, clock:)
          @authority = authority
          @clock = clock
        end

        def call(context:, request:)
          return Result.denied(:authority_absent) unless valid_request_context?(context, request)

          evaluated_at = clock.call
          return Result.dependency_unavailable unless evaluated_at.instance_of?(Time)

          evidence = authority.resolve(
            user_id: context.user_id,
            session_id: context.session_id,
            security_version: context.security_version,
            brand_id: context.brand_id,
            membership_id: context.workforce_branch_membership_id,
            branch_id: context.branch_id,
            capability_code: request.capability.value
          )
          return Result.denied(:authority_absent) unless valid_evidence?(evidence, context)

          Result.allowed(
            Contracts::BrandAuthorization.__send__(
              :issue,
              user_id: context.user_id,
              session_id: context.session_id,
              brand_id: context.brand_id,
              capability: request.capability,
              membership_id: evidence.fetch(:membership_id),
              evaluated_at: evaluated_at.utc,
              assurance_reference: evidence.fetch(:membership_id),
              correlation_reference: request.correlation_reference
            )
          )
        rescue KeyError, ArgumentError, TypeError
          Result.denied(:authority_absent)
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :authority, :clock

        def valid_request_context?(context, request)
          Contracts::TrustedAuthorizationContext.trusted?(context) &&
            context.brand_id && context.branch_id && context.workforce_branch_membership_id &&
            request.is_a?(Contracts::BrandAuthorizationRequest) &&
            request.context.equal?(context)
        end

        def valid_evidence?(evidence, context)
          evidence.is_a?(Hash) &&
            evidence[:brand_id] == context.brand_id &&
            evidence[:branch_id] == context.branch_id &&
            evidence[:membership_id] == context.workforce_branch_membership_id
        end
      end
    end
  end
end
