module Identity
  module Infrastructure
    module Persistence
      class UserRecord < ApplicationRecord
        self.table_name = "users"

        devise :database_authenticatable, :recoverable, :lockable, :timeoutable

        has_many :authentication_sessions,
          class_name: "Identity::Infrastructure::Persistence::AuthenticationSessionRecord",
          foreign_key: :user_id,
          inverse_of: :user,
          dependent: :restrict_with_exception

        has_many :role_assignments,
          class_name: "Identity::Infrastructure::Persistence::RoleAssignmentRecord",
          foreign_key: :user_id,
          inverse_of: :user,
          dependent: :restrict_with_exception

        has_many :user_employee_links,
          class_name: "Identity::Infrastructure::Persistence::UserEmployeeLinkRecord",
          foreign_key: :user_id,
          inverse_of: :user,
          dependent: :restrict_with_exception

        validates :brand_id, :username, :account_name, :classification, :status, presence: true
        validates :username, length: { maximum: 100 }
        validates :username, format: { with: /\A[A-Za-z0-9][A-Za-z0-9._-]{2,99}\z/ }
        validates :account_name, length: { maximum: 120 }
        validates :classification, inclusion: { in: %w[manager staff] }
        validates :email, length: { maximum: 254 }, allow_nil: true
        validates :status, inclusion: { in: %w[invited active suspended deactivated] }

        before_validation :populate_brand_account_defaults, on: :create
        after_update :revoke_sessions_after_security_change, if: :security_state_changed?

        def password=(new_password)
          super(normalize_password(new_password))
        end

        def password_confirmation=(new_password)
          @password_confirmation = normalize_password(new_password)
        end

        def active_for_authentication?
          super && status == "active"
        end

        def inactive_message
          :invalid
        end

        private

        def populate_brand_account_defaults
          self.account_name ||= username
          self.classification ||= "staff"
          return if brand_id.present? || organization_id.blank?

          self.brand_id = ApplicationRecord.connection.select_value(
            ApplicationRecord.sanitize_sql_array([
              "SELECT brand_id FROM organizations WHERE id = ?",
              organization_id
            ])
          )
        end

        def normalize_password(value)
          value.is_a?(String) ? value.unicode_normalize(:nfc) : value
        end

        def security_state_changed?
          saved_change_to_encrypted_password? ||
            (saved_change_to_status? && status != "active")
        end

        def revoke_sessions_after_security_change
          reason = saved_change_to_encrypted_password? ? "credential_changed" : "account_#{status}"
          authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: Time.current,
            revocation_reason: reason,
            updated_at: Time.current
          )
        end
      end
    end
  end
end
