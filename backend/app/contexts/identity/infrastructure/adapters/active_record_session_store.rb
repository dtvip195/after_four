module Identity
  module Infrastructure
    module Adapters
      class ActiveRecordSessionStore
        include Application::Ports::SessionStore

        def initialize(authority: PostgresqlAuthenticationAuthority.new)
          @authority = authority
        end

        def authenticate(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return nil unless session_id && secret

          actor_from_row(authority.authenticate(
            session_id:,
            session_secret: secret
          ))
        end

        def validate(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return nil unless session_id && secret

          actor_from_row(authority.validate(
            session_id:,
            session_secret: secret
          ))
        end

        def verify_csrf(actor:, cookie_value:, token:)
          trusted_actor = actor.is_a?(Application::Contracts::AuthenticatedActor) ||
            Application::Contracts::TrustedAuthorizationContext.trusted?(actor)
          return false unless trusted_actor
          return false if token.to_s.empty?
          session_id, secret = split_cookie(cookie_value)
          return false unless session_id == actor.session_id && secret

          authority.verify_csrf(
            session_id: actor.session_id,
            user_id: actor.user_id,
            session_secret: secret,
            csrf_token: token
          )
        end

        def revoke(cookie_value:, reason:)
          session_id, secret = split_cookie(cookie_value)
          return false unless session_id && secret

          authority.revoke(
            session_id:,
            session_secret: secret,
            reason:
          )
        end

        def revoke_all(cookie_value:, reason:)
          session_id, secret = split_cookie(cookie_value)
          return 0 unless session_id && secret

          authority.revoke_all(
            session_id:,
            session_secret: secret,
            reason:
          )
        end

        private

        def actor_from_row(row)
          return nil unless row

          Application::Contracts::AuthenticatedActor.new(
            user_id: row.fetch("user_id"),
            organization_id: row.fetch("organization_id"),
            session_id: row.fetch("session_id")
          )
        end

        def split_cookie(value)
          session_id, secret, extra = value.to_s.split(".", 3)
          return [ nil, nil ] if extra || secret.to_s.empty?
          return [ nil, nil ] unless session_id.to_s.match?(Application::Contracts::IdentityOrganizationReference::UUID_PATTERN)

          [ session_id, secret ]
        end

        attr_reader :authority
      end
    end
  end
end
