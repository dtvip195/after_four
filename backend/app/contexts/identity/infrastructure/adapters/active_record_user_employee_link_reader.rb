module Identity
  module Infrastructure
    module Adapters
      class ActiveRecordUserEmployeeLinkReader
        include Application::Ports::UserEmployeeLinkReader

        Result = Application::Ports::UserEmployeeLinkReader::Result

        def call(user_id:, organization_id:, evaluated_at:)
          return Result.inconsistent unless valid_inputs?(user_id, organization_id, evaluated_at)

          records = Persistence::UserEmployeeLinkRecord
            .where(user_id: user_id, organization_id: organization_id)
            .where("effective_from <= ?", evaluated_at)
            .where("effective_until IS NULL OR effective_until > ?", evaluated_at)
            .where("terminated_at IS NULL OR terminated_at > ?", evaluated_at)
            .order(:id)
            .limit(2)
            .to_a

          return Result.absent if records.empty?
          return Result.inconsistent unless records.one?

          link = Persistence::UserEmployeeLinkMapper.to_domain(records.first)
          Result.found(Application::Contracts::UserEmployeeLinkEvidence.new(link: link))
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
