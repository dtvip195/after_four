module Identity
  module Application
    module UseCases
      class RevokeOwnSessions
        def initialize(session_store:)
          @session_store = session_store
        end

        def call(context:, cookie_value:)
          return unless Contracts::TrustedAuthorizationContext.trusted?(context)

          session_store.revoke_all(
            cookie_value:,
            reason: "user_revoked_all"
          )
        end

        private

        attr_reader :session_store
      end
    end
  end
end
