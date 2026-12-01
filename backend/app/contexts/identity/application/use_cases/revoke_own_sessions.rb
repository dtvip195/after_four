module Identity
  module Application
    module UseCases
      class RevokeOwnSessions
        def initialize(session_store:, clock: -> { Time.now.utc })
          @session_store = session_store
          @clock = clock
        end

        def call(context:)
          return unless Contracts::TrustedAuthorizationContext.trusted?(context)

          session_store.revoke_all(
            user_id: context.user_id,
            organization_id: context.organization_id,
            now: clock.call,
            reason: "user_revoked_all"
          )
        end

        private

        attr_reader :session_store, :clock
      end
    end
  end
end
