module Identity
  module Application
    module UseCases
      class SignOut
        def initialize(session_store:)
          @session_store = session_store
        end

        def call(cookie_value:)
          session_store.revoke(cookie_value: cookie_value, reason: "logout")
        end

        private

        attr_reader :session_store
      end
    end
  end
end
