module Identity
  module Application
    module UseCases
      class AuthenticateSession
        def initialize(session_store:)
          @session_store = session_store
        end

        def call(cookie_value:)
          actor = session_store.authenticate(cookie_value: cookie_value)
          return unless actor

          # Construction is deliberately private. Ruby reflection can bypass visibility,
          # so the production trust boundary also depends on this use case receiving only
          # the verified SessionStore result from the composition root.
          Contracts::TrustedAuthorizationContext.__send__(:issue_from_verified_actor, actor)
        rescue ArgumentError, TypeError
          nil
        end

        private

        attr_reader :session_store
      end
    end
  end
end
