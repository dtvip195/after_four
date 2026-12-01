module Workforce
  module Application
    module AuthorizationGuard
      private

      def require_authorization!(authorization, operation)
        return authorization if Contracts::AdministrationAuthorization.trusted?(
          authorization,
          operation: operation
        )

        raise Errors::UnauthorizedAdministration
      end
    end
  end
end
