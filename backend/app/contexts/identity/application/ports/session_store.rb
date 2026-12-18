module Identity
  module Application
    module Ports
      module SessionStore
        def authenticate(cookie_value:)
          raise NotImplementedError
        end

        def validate(cookie_value:)
          raise NotImplementedError
        end

        def verify_csrf(actor:, cookie_value:, token:)
          raise NotImplementedError
        end

        def revoke(cookie_value:, reason:)
          raise NotImplementedError
        end

        def revoke_all(cookie_value:, reason:)
          raise NotImplementedError
        end

        def branch_context(session_id:)
          raise NotImplementedError
        end

        def select_branch(cookie_value:, membership_id:, expected_version:)
          raise NotImplementedError
        end
      end
    end
  end
end
