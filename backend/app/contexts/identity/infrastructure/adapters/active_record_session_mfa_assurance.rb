module Identity
  module Infrastructure
    module Adapters
      class ActiveRecordSessionMfaAssurance
        include Application::Ports::SessionMfaAssurance

        Result = Application::Ports::SessionMfaAssurance::Result
        SESSION_ACTION_CODE = Application::Contracts::SessionMfaAssuranceEvidence::SESSION_ACTION_CODE

        def call(
          user_id:,
          session_id:,
          organization_id:,
          branch_id:,
          action_code:,
          organization_scoped:,
          evaluated_at:
        )
          return Result.insufficient unless valid_inputs?(
            user_id, session_id, organization_id, branch_id, action_code, organization_scoped, evaluated_at
          )

          scope = organization_scoped ? { branch_id: nil } : { branch_id: branch_id }
          records = Persistence::SessionMfaAssuranceRecord
            .where(
              user_id: user_id,
              session_id: session_id,
              organization_id: organization_id,
              action_code: [ SESSION_ACTION_CODE, action_code ],
              invalidated_at: nil,
              **scope
            )
            .where("verified_at <= ? AND expires_at > ?", evaluated_at, evaluated_at)
            .order(Arel.sql("CASE WHEN action_code = '#{SESSION_ACTION_CODE}' THEN 0 ELSE 1 END"),
              verified_at: :desc, id: :desc)
            .limit(2)
            .to_a
          return Result.insufficient if records.empty?

          record = records.first
          evidence = Application::Contracts::SessionMfaAssuranceEvidence.new(
            user_id: record.user_id,
            session_id: record.session_id,
            organization_id: record.organization_id,
            branch_id: record.branch_id,
            action_code: record.action_code,
            organization_scoped: record.branch_id.nil?,
            verified_at: record.verified_at,
            expires_at: record.expires_at,
            invalidated_at: record.invalidated_at,
            assurance_reference: Application::Contracts::SafeFailureReference.new(record.id)
          )
          Result.satisfied(evidence)
        rescue ActiveRecord::ActiveRecordError, ArgumentError
          raise Application::Errors::UnexpectedFailure,
            Application::Errors::UnexpectedFailure::MESSAGE,
            [],
            cause: nil
        end

        private

        def valid_inputs?(user_id, session_id, organization_id, branch_id, action_code, organization_scoped, evaluated_at)
          pattern = Application::Contracts::IdentityOrganizationReference::UUID_PATTERN
          [ user_id, session_id, organization_id ].all? do |value|
            value.is_a?(String) && pattern.match?(value)
          end && valid_branch_scope?(branch_id, organization_scoped, pattern) &&
            action_code.is_a?(String) && action_code.match?(/\A[a-z][a-z0-9_.:-]{2,119}\z/) &&
            [ true, false ].include?(organization_scoped) &&
            evaluated_at.instance_of?(Time)
        end

        def valid_branch_scope?(branch_id, organization_scoped, pattern)
          if organization_scoped
            return branch_id.nil? || (branch_id.is_a?(String) && pattern.match?(branch_id))
          end

          branch_id.is_a?(String) && pattern.match?(branch_id)
        end
      end
    end
  end
end
