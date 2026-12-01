module Identity
  module Application
    module UseCases
      class AuthorizeOrganizationOperation
        Contracts = Application::Contracts
        Ports = Application::Ports
        Roles = Domain::ValueObjects::RoleCode
        Result = Contracts::OrganizationAuthorizationResult

        def initialize(role_assignment_reader:, session_mfa_assurance:, clock:)
          @role_assignment_reader = role_assignment_reader
          @session_mfa_assurance = session_mfa_assurance
          @clock = clock
        end

        def call(context:, request:)
          return Result.denied(:authority_absent) unless valid_request_context?(context, request)

          evaluated_at = clock.call
          return Result.dependency_unavailable unless evaluated_at.instance_of?(Time)

          role_result = role_assignment_reader.call(
            user_id: context.user_id,
            organization_id: context.organization_id,
            branch_id: nil,
            evaluated_at: evaluated_at
          )
          return Result.dependency_unavailable if role_result?(role_result) && role_result.unavailable?
          return Result.denied(:authority_absent) unless valid_owner_role?(role_result, context, evaluated_at)

          assurance_result = session_mfa_assurance.call(
            user_id: context.user_id,
            session_id: context.session_id,
            organization_id: context.organization_id,
            branch_id: nil,
            action_code: request.capability.value,
            organization_scoped: true,
            evaluated_at: evaluated_at
          )
          return Result.dependency_unavailable if assurance_result?(assurance_result) && assurance_result.unavailable?
          return Result.denied(:assurance_insufficient) unless valid_assurance?(
            assurance_result,
            context,
            request,
            evaluated_at
          )

          role = role_result.evidence
          assurance = assurance_result.evidence
          Result.allowed(
            Contracts::OrganizationAuthorization.__send__(
              :issue,
              user_id: context.user_id,
              session_id: context.session_id,
              organization_id: context.organization_id,
              capability: request.capability,
              role_assignment_id: role.id,
              evaluated_at: evaluated_at,
              assurance_reference: assurance.assurance_reference,
              correlation_reference: request.correlation_reference
            )
          )
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :role_assignment_reader, :session_mfa_assurance, :clock

        def valid_request_context?(context, request)
          Contracts::TrustedAuthorizationContext.trusted?(context) &&
            request.is_a?(Contracts::OrganizationAuthorizationRequest) &&
            request.context.equal?(context)
        end

        def role_result?(result)
          result.is_a?(Ports::RoleAssignmentReader::Result)
        end

        def valid_owner_role?(result, context, evaluated_at)
          return false unless role_result?(result) && result.found?

          evidence = result.evidence
          evidence.is_a?(Contracts::RoleAssignmentEvidence) &&
            evidence.user_id == context.user_id &&
            evidence.organization_id == context.organization_id &&
            evidence.role_code.equal?(Roles::OWNER) &&
            evidence.organization_scoped? &&
            evidence.effective_at?(evaluated_at)
        end

        def assurance_result?(result)
          result.is_a?(Ports::SessionMfaAssurance::Result)
        end

        def valid_assurance?(result, context, request, evaluated_at)
          return false unless assurance_result?(result) && result.satisfied?

          evidence = result.evidence
          evidence.instance_of?(Contracts::SessionMfaAssuranceEvidence) &&
            evidence.valid_for?(
              user_id: context.user_id,
              session_id: context.session_id,
              organization_id: context.organization_id,
              branch_id: nil,
              action_code: request.capability.value,
              organization_scoped: true,
              evaluated_at: evaluated_at
            )
        end
      end
    end
  end
end
