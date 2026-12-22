module Identity
  module Infrastructure
    module Adapters
      class BrandCredentialAuthenticator
        def initialize(authority: PostgresqlAuthenticationAuthority.new)
          @authority = authority
        end

        def call(brand_identifier:, username:, password:)
          row = authority.brand_sign_in(
            brand_identifier: brand_identifier.to_s.strip,
            username: username.to_s.strip,
            password: password.to_s.unicode_normalize(:nfc)
          )
          unless row
            return Application::Contracts::CredentialAuthenticationResult.failure(
              authority.classify_brand_sign_in_failure(
                brand_identifier: brand_identifier.to_s.strip,
                username: username.to_s.strip,
                password: password.to_s.unicode_normalize(:nfc)
              ) || "authentication_failed"
            )
          end

          actor = Application::Contracts::BrandAuthenticatedActor.new(
            user_id: row.fetch("user_id"),
            brand_id: row.fetch("brand_id"),
            branch_id: nil,
            workforce_branch_membership_id: nil,
            session_id: row.fetch("session_id"),
            security_version: row.fetch("security_version", 1).to_i
          )
          issued_session = Application::Contracts::IssuedSession.new(
            actor:,
            cookie_value: "#{actor.session_id}.#{row.fetch('session_secret')}",
            csrf_token: row.fetch("csrf_token"),
            idle_expires_at: time(row.fetch("idle_expires_at")),
            absolute_expires_at: time(row.fetch("absolute_expires_at"))
          )
          Application::Contracts::CredentialAuthenticationResult.success(issued_session)
        rescue KeyError, ArgumentError
          raise PostgresqlAuthenticationAuthority::Unavailable,
            "Brand authentication authority returned invalid Session evidence"
        end

        private

        attr_reader :authority

        def time(value)
          value.is_a?(Time) ? value.utc : Time.iso8601(value).utc
        end
      end
    end
  end
end
