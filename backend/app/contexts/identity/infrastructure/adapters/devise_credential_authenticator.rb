module Identity
  module Infrastructure
    module Adapters
      class DeviseCredentialAuthenticator
        include Application::Ports::CredentialAuthenticator

        def initialize(authority: PostgresqlAuthenticationAuthority.new)
          @authority = authority
        end

        def call(brand_id:, username:, password:)
          row = authority.sign_in(
            brand_id:,
            username: username.to_s.strip,
            password: password.to_s.unicode_normalize(:nfc)
          )
          return unless row

          actor = Application::Contracts::AuthenticatedActor.new(
            user_id: row.fetch("user_id"),
            brand_id: row.fetch("brand_id"),
            session_id: row.fetch("session_id")
          )
          Application::Contracts::IssuedSession.new(
            actor:,
            cookie_value: "#{actor.session_id}.#{row.fetch('session_secret')}",
            csrf_token: row.fetch("csrf_token"),
            idle_expires_at: time(row.fetch("idle_expires_at")),
            absolute_expires_at: time(row.fetch("absolute_expires_at"))
          )
        rescue KeyError, ArgumentError
          raise PostgresqlAuthenticationAuthority::Unavailable,
            "Identity authentication authority returned invalid Session evidence"
        end

        private

        def time(value)
          value.is_a?(Time) ? value.utc : Time.iso8601(value).utc
        end

        attr_reader :authority
      end
    end
  end
end
