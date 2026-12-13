require "securerandom"

module Identity
  module Infrastructure
    module Persistence
      class ActiveRecordWorkforceIdentityAdministration
        include Application::Ports::WorkforceIdentityAdministration

        Snapshot = Application::Contracts::AdministrationSnapshot

        def users(organization_ids:, limit: 500)
          UserRecord.where(organization_id: organization_ids).includes(:role_assignments)
            .order(:username).limit(limit).map { |record| user_snapshot(record) }
        end

        def user(id:)
          record = UserRecord.find_by(id:)
          record && user_snapshot(record)
        end

        def user_by_email(organization_id:, email:)
          record = UserRecord.find_by(organization_id:, email: email.to_s.downcase)
          record && user_snapshot(record)
        end

        def active_manager?(user_id:, organization_id:, brand_id:, branch_id:, now:)
          user = UserRecord.lock.find_by(id: user_id, organization_id:, status: "active")
          return false unless user

          RoleAssignmentRecord.where(
            user_id: user.id,
            organization_id:,
            brand_id:,
            branch_id:,
            role_code: "branch_manager",
            terminated_at: nil
          ).where("effective_from <= ? AND (effective_until IS NULL OR effective_until > ?)", now, now)
            .exists?
        end

        def transition_access(user_id:, organization_ids:, status:, owner_membership_id:, now:)
          record = UserRecord.lock.find_by(
            id: user_id,
            organization_id: organization_ids,
            status: "active"
          )
          return unless record

          approval_reference = SecureRandom.uuid
          active_roles = record.role_assignments.where(terminated_at: nil)
            .where("effective_from <= ? AND (effective_until IS NULL OR effective_until > ?)", now, now)
          active_links = record.user_employee_links.where(terminated_at: nil)
            .where("effective_from <= ? AND (effective_until IS NULL OR effective_until > ?)", now, now)
          employee_ids = active_links.pluck(:employee_id)
          active_roles.find_each do |role|
            role.update!(
              terminated_at: now,
              termination_approval_reference: approval_reference,
              terminated_by_owner_membership_id: owner_membership_id
            )
          end
          active_links.find_each do |link|
            link.update!(
              terminated_at: now,
              termination_approval_reference: approval_reference,
              terminated_by_owner_membership_id: owner_membership_id
            )
          end
          record.update!(status:)
          record.authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: now,
            revocation_reason: "workforce_account_#{status}",
            updated_at: now
          )
          Snapshot::WorkforceTransition.new(
            user: user_snapshot(record),
            employee_ids: employee_ids.freeze,
            approval_reference:
          )
        end

        def issue_recovery(user_id:, organization_ids:, brand_id:, owner_identity_id:,
          owner_session_id:, assurance_reference:, command_intent_digest:, now:)
          record = UserRecord.lock.find_by(
            id: user_id,
            organization_id: organization_ids,
            status: "active"
          )
          return unless record

          raw_token, encrypted_token = Devise.token_generator.generate(
            UserRecord,
            :reset_password_token
          )
          record.update_columns(
            reset_password_token: encrypted_token,
            reset_password_sent_at: now,
            updated_at: now
          )
          record.authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: now,
            revocation_reason: "workforce_recovery_issued",
            updated_at: now
          )
          revoke_business_authentication_for_recovery!(
            record:,
            brand_id:,
            owner_identity_id:,
            owner_session_id:,
            assurance_reference:,
            command_intent_digest:,
            now:
          )
          Snapshot::WorkforceRecovery.new(
            user: user_snapshot(record),
            delivery_token: raw_token
          )
        end

        def create_invited_identity(organization_id:, brand_id:, branch_id:, role_code:,
          username:, email:, password:, password_confirmation:, employee_id:,
          owner_membership_id:, now:)
          user = UserRecord.create!(
            organization_id:,
            username:,
            email:,
            status: "active",
            password:,
            password_confirmation:
          )
          UserEmployeeLinkRecord.create!(
            user_id: user.id,
            employee_id:,
            organization_id:,
            effective_from: now,
            owner_approval_reference: SecureRandom.uuid,
            approved_by_owner_membership_id: owner_membership_id
          )
          role = RoleAssignmentRecord.create!(
            user_id: user.id,
            organization_id:,
            brand_id: role_code == "owner" ? nil : brand_id,
            branch_id: role_code == "owner" ? nil : branch_id,
            role_code:,
            effective_from: now,
            owner_approval_reference: SecureRandom.uuid,
            approved_by_owner_membership_id: owner_membership_id
          )
          Snapshot::ProvisionedWorkforceIdentity.new(
            user: user_snapshot(user),
            role_assignment_id: role.id
          )
        end

        def complete_recovery(token:, password:, password_confirmation:)
          encrypted_token = Devise.token_generator.digest(
            UserRecord,
            :reset_password_token,
            token.to_s
          )
          return unless UserRecord.where(
            reset_password_token: encrypted_token,
            status: "active"
          ).exists?

          user = UserRecord.reset_password_by_token(
            reset_password_token: token,
            password:,
            password_confirmation:
          )
          return unless user.persisted? && user.errors.empty?

          user_snapshot(user)
        end

        private

        def revoke_business_authentication_for_recovery!(record:, brand_id:, owner_identity_id:,
          owner_session_id:, assurance_reference:, command_intent_digest:, now:)
          parameters = [
            record.id, brand_id, owner_identity_id, owner_session_id,
            assurance_reference, command_intent_digest, now
          ]
          ApplicationRecord.connection_pool.with_connection do |connection|
            connection.raw_connection.exec_params(<<~SQL, parameters)
              SELECT public.identity_revoke_business_webauthn_for_recovery(
                $1::uuid, $2::uuid, $3::uuid, $4::uuid, $5::uuid,
                $6::varchar, $7::timestamptz
              )
            SQL
          end
        end

        def user_snapshot(record)
          Snapshot::WorkforceUser.new(
            id: record.id,
            organization_id: record.organization_id,
            username: record.username,
            email: record.email,
            status: record.status,
            roles: record.role_assignments.map do |role|
              Snapshot::Role.new(
                id: role.id,
                role_code: role.role_code,
                brand_id: role.brand_id,
                branch_id: role.branch_id,
                effective_from: role.effective_from,
                effective_until: role.effective_end
              )
            end.freeze,
            updated_at: record.updated_at
          )
        end
      end
    end
  end
end
