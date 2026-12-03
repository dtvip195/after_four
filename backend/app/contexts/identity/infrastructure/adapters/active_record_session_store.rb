require "digest"

module Identity
  module Infrastructure
    module Adapters
      class ActiveRecordSessionStore
        include Application::Ports::SessionStore

        IDLE_LIFETIME = 30.minutes
        ABSOLUTE_LIFETIME = 12.hours

        def initialize(authority: PostgresqlAuthenticationAuthority.new)
          @authority = authority
        end

        def issue(identity:, now:)
          session_id = SecureRandom.uuid
          secret = SecureRandom.urlsafe_base64(32, padding: false)
          csrf_token = SecureRandom.urlsafe_base64(32, padding: false)
          row = authority.issue(
            user_id: identity.user_id,
            session_id:,
            secret_digest: digest(secret),
            csrf_digest: digest(csrf_token),
            authenticated_at: now
          )
          unless row && row.fetch("user_id") == identity.user_id &&
              row.fetch("organization_id") == identity.organization_id &&
              row.fetch("session_id") == session_id
            raise PostgresqlAuthenticationAuthority::Unavailable,
              "Identity authentication authority returned inconsistent Session evidence"
          end
          idle_expires_at = time(row.fetch("idle_expires_at"))
          absolute_expires_at = time(row.fetch("absolute_expires_at"))

          actor = Application::Contracts::AuthenticatedActor.new(
            user_id: identity.user_id,
            organization_id: identity.organization_id,
            session_id: session_id
          )
          Application::Contracts::IssuedSession.new(
            actor: actor,
            cookie_value: "#{session_id}.#{secret}",
            csrf_token: csrf_token,
            idle_expires_at: idle_expires_at,
            absolute_expires_at: absolute_expires_at
          )
        end

        def authenticate(cookie_value:, now:)
          session_id, secret = split_cookie(cookie_value)
          return nil unless session_id && secret

          row = authority.authenticate(
            session_id:,
            secret_digest: digest(secret),
            authenticated_at: now,
            unlock_interval: Devise.unlock_in.to_i
          )
          return nil unless row

          Application::Contracts::AuthenticatedActor.new(
            user_id: row.fetch("user_id"),
            organization_id: row.fetch("organization_id"),
            session_id: row.fetch("session_id")
          )
        end

        def verify_csrf(actor:, token:)
          trusted_actor = actor.is_a?(Application::Contracts::AuthenticatedActor) ||
            Application::Contracts::TrustedAuthorizationContext.trusted?(actor)
          return false unless trusted_actor
          return false if token.to_s.empty?

          authority.verify_csrf(
            session_id: actor.session_id,
            user_id: actor.user_id,
            csrf_digest: digest(token),
            verified_at: Time.now.utc,
            unlock_interval: Devise.unlock_in.to_i
          )
        end

        def revoke(cookie_value:, now:, reason:)
          session_id, secret = split_cookie(cookie_value)
          return false unless session_id && secret

          authority.revoke(
            session_id:,
            secret_digest: digest(secret),
            revoked_at: now,
            reason:
          )
        end

        def revoke_all(user_id:, organization_id:, now:, reason:)
          authority.revoke_all(
            user_id:,
            organization_id:,
            revoked_at: now,
            reason:,
            invalidation_reference: SecureRandom.uuid
          )
        end

        private

        def split_cookie(value)
          session_id, secret, extra = value.to_s.split(".", 3)
          return [ nil, nil ] if extra || secret.to_s.empty?
          return [ nil, nil ] unless session_id.to_s.match?(Application::Contracts::IdentityOrganizationReference::UUID_PATTERN)

          [ session_id, secret ]
        end

        def digest(value)
          Digest::SHA256.hexdigest(value)
        end

        def time(value)
          value.is_a?(Time) ? value.utc : Time.iso8601(value).utc
        end

        attr_reader :authority
      end
    end
  end
end
