module Platform
  module AuditEvidence
    module Application
      module AccessGuard
        private

        def require_access!(authorization, operation)
          return authorization if Contracts::AccessAuthorization.trusted?(
            authorization,
            operation: operation
          )

          raise Errors::AccessDenied
        end
      end
    end
  end
end
