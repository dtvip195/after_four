module Identity
  module Infrastructure
    module Adapters
      class DeviseCredentialAuthenticator
        include Application::Ports::CredentialAuthenticator

        DUMMY_PASSWORD_DIGEST = Devise::Encryptor.digest(
          Persistence::UserRecord,
          "not-a-real-after-four-password"
        ).freeze

        def initialize(authority: PostgresqlAuthenticationAuthority.new)
          @authority = authority
        end

        def call(organization_id:, username:, password:)
          user = find_user(organization_id, username)
          normalized_password = password.to_s.unicode_normalize(:nfc)
          password_digest = user ? user.encrypted_password : DUMMY_PASSWORD_DIGEST
          password_valid = Devise::Encryptor.compare(
            Persistence::UserRecord,
            password_digest,
            normalized_password
          )
          return nil unless user
          return nil unless user.active_for_authentication?
          return nil if user.access_locked?

          return successful_authentication(user) if password_valid

          failed_authentication(user)
          nil
        end

        private

        def find_user(organization_id, username)
          return nil unless organization_id.to_s.match?(Application::Contracts::IdentityOrganizationReference::UUID_PATTERN)
          return nil if username.to_s.empty?

          Persistence::UserRecord
            .where(organization_id: organization_id)
            .find_by("LOWER(username) = ?", username.to_s.strip.downcase)
        end

        def successful_authentication(user)
          if user.locked_at || user.failed_attempts.positive?
            authority.record_attempt(
              user_id: user.id,
              succeeded: true,
              attempted_at: Time.current,
              maximum_attempts: Devise.maximum_attempts
            )
          end
          Application::Contracts::AuthenticatedIdentity.new(
            user_id: user.id,
            organization_id: user.organization_id
          )
        end

        def failed_authentication(user)
          authority.record_attempt(
            user_id: user.id,
            succeeded: false,
            attempted_at: Time.current,
            maximum_attempts: Devise.maximum_attempts
          )
        end

        attr_reader :authority
      end
    end
  end
end
