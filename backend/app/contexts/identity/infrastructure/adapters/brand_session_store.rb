module Identity
  module Infrastructure
    module Adapters
      class BrandSessionStore
        include Application::Ports::SessionStore

        def initialize(authority: PostgresqlAuthenticationAuthority.new)
          @authority = authority
        end

        def authenticate(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return unless session_id && secret

          actor_from_row(authority.authenticate_brand(
            session_id:,
            session_secret: secret
          ))
        end

        def validate(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return unless session_id && secret

          actor_from_row(authority.validate_brand(
            session_id:,
            session_secret: secret
          ))
        end

        def verify_csrf(actor:, cookie_value:, token:)
          return false unless Application::Contracts::TrustedAuthorizationContext.trusted?(actor)
          return false if token.to_s.empty?
          session_id, secret = split_cookie(cookie_value)
          return false unless session_id == actor.session_id && secret

          authority.verify_brand_csrf(
            session_id: actor.session_id,
            user_id: actor.user_id,
            session_secret: secret,
            csrf_token: token
          )
        end

        def select_branch(cookie_value:, membership_id:)
          session_id, secret = split_cookie(cookie_value)
          return false unless session_id && secret

          authority.select_branch(session_id:, session_secret: secret, membership_id:)
        end

        def revoke(cookie_value:, reason:)
          session_id, secret = split_cookie(cookie_value)
          return false unless session_id && secret

          authority.revoke(session_id:, session_secret: secret, reason:)
        end

        def revoke_all(cookie_value:, reason:)
          session_id, secret = split_cookie(cookie_value)
          return 0 unless session_id && secret

          authority.revoke_all(session_id:, session_secret: secret, reason:)
        end

        private

        attr_reader :authority

        def actor_from_row(row)
          return unless row

          Application::Contracts::BrandAuthenticatedActor.new(
            user_id: row.fetch("user_id"),
            organization_id: retained_legacy_organization_id(row),
            brand_id: row.fetch("brand_id"),
            branch_id: row["branch_id"],
            workforce_branch_membership_id: row["workforce_branch_membership_id"],
            session_id: row.fetch("session_id"),
            security_version: row.fetch("security_version").to_i
          )
        end

        def retained_legacy_organization_id(row)
          return row["organization_id"] if row["organization_id"].present?
          return if row["workforce_branch_membership_id"].present?

          Persistence::UserRecord.where(id: row.fetch("user_id")).pick(:organization_id)
        end

        def split_cookie(value)
          session_id, secret, extra = value.to_s.split(".", 3)
          return [ nil, nil ] if extra || secret.to_s.empty?
          unless Application::Contracts::SafeFailureReference.valid_value?(session_id)
            return [ nil, nil ]
          end

          [ session_id, secret ]
        end
      end
    end
  end
end
