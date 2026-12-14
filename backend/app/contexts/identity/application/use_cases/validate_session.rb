module Identity
  module Application
    module UseCases
      class ValidateSession
        def initialize(session_store:)
          @session_store = session_store
        end

        def call(cookie_value:)
          actor = session_store.validate(cookie_value: cookie_value)
          return unless actor

          # Validation is a database authority result just like authentication,
          # but deliberately does not renew the session's idle deadline.
          Contracts::TrustedAuthorizationContext.__send__(:issue_from_verified_actor, actor)
        end

        private

        attr_reader :session_store
      end
    end
  end
end
