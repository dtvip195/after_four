module Identity
  module Infrastructure
    module Adapters
      class ActiveRecordEffectiveRoleAssignmentsReader
        include Application::Ports::EffectiveRoleAssignmentsReader

        Result = Application::Contracts::EffectiveRoleAssignmentsResult

        def call(user_id:, organization_id:, evaluated_at:)
          return Result.inconsistent unless valid_inputs?(user_id, organization_id, evaluated_at)

          assignments = Persistence::RoleAssignmentRecord
            .where(user_id:, organization_id:)
            .where("effective_from <= ?", evaluated_at)
            .where("effective_until IS NULL OR effective_until > ?", evaluated_at)
            .where("terminated_at IS NULL OR terminated_at > ?", evaluated_at)
            .order(:id)
            .map do |record|
              Application::Contracts::RoleAssignmentEvidence.new(
                assignment: Persistence::RoleAssignmentMapper.to_domain(record)
              )
            end
          Result.found(assignments)
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Result.unavailable(Application::Contracts::SafeFailureReference.new(SecureRandom.uuid))
        rescue ActiveRecord::ActiveRecordError, ArgumentError
          raise Application::Errors::UnexpectedFailure,
            Application::Errors::UnexpectedFailure::MESSAGE,
            [],
            cause: nil
        end

        private

        def valid_inputs?(user_id, organization_id, evaluated_at)
          pattern = Application::Contracts::IdentityOrganizationReference::UUID_PATTERN
          user_id.is_a?(String) && pattern.match?(user_id) &&
            organization_id.is_a?(String) && pattern.match?(organization_id) &&
            evaluated_at.instance_of?(Time)
        end
      end
    end
  end
end
