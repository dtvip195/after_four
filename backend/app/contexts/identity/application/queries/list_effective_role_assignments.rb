module Identity
  module Application
    module Queries
      class ListEffectiveRoleAssignments
        Result = Contracts::EffectiveRoleAssignmentsResult

        def initialize(reader:)
          @reader = reader
        end

        def call(context:, evaluated_at:)
          return Result.inconsistent unless Contracts::TrustedAuthorizationContext.trusted?(context)
          return Result.inconsistent unless evaluated_at.instance_of?(Time)

          result = reader.call(
            user_id: context.user_id,
            organization_id: context.organization_id,
            evaluated_at:
          )
          return Result.inconsistent unless result.instance_of?(Result)

          result
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :reader
      end
    end
  end
end
