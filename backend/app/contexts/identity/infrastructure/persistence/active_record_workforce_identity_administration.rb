require "securerandom"

module Identity
  module Infrastructure
    module Persistence
      class ActiveRecordWorkforceIdentityAdministration
        include Application::Ports::WorkforceIdentityAdministration

        Snapshot = Application::Contracts::AdministrationSnapshot

        def initialize(membership_administration:)
          @membership_administration = membership_administration
        end

        def users(brand_ids:, limit: 500)
          records = UserRecord.where(brand_id: brand_ids).order(:username).limit(limit).to_a
          memberships = memberships_for(records)
          records.map { |record| user_snapshot(record, memberships:) }
        end

        def user(id:)
          record = UserRecord.find_by(id:)
          record && user_snapshot(record, memberships: memberships_for([ record ]))
        end

        def user_by_email(brand_id:, email:)
          record = UserRecord.find_by(brand_id:, email: email.to_s.downcase)
          record && user_snapshot(record, memberships: memberships_for([ record ]))
        end

        def active_manager?(user_id:, brand_id:, branch_id:, now:)
          user = UserRecord.lock.find_by(id: user_id, brand_id:, status: "active")
          return false unless user

          return false unless user.classification == "manager"

          membership_administration.active_capability?(
            user_id: user.id,
            brand_id:,
            branch_id:,
            capability_code: Domain::ValueObjects::BrandCapability::WORKFORCE_STAFF_MANAGE.value
          )
        end

        def transition_access(user_id:, brand_ids:, status:, owner_assignment_id:, now:)
          record = UserRecord.lock.find_by(
            id: user_id,
            brand_id: brand_ids,
            status: "active"
          )
          return unless record

          approval_reference = SecureRandom.uuid
          active_links = record.user_employee_links.where(terminated_at: nil)
            .where("effective_from <= ? AND (effective_until IS NULL OR effective_until > ?)", now, now)
          employee_ids = active_links.pluck(:employee_id)
          membership_administration.end_for_user(
            user_id: record.id,
            brand_id: record.brand_id,
            statuses: %w[active suspended],
            ended_at: now,
            end_reason: "workforce_account_#{status}"
          )
          active_links.find_each do |link|
            link.update!(
              terminated_at: now,
              termination_approval_reference: approval_reference,
              terminated_by_owner_assignment_id: owner_assignment_id
            )
          end
          record.update!(status:)
          record.authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: now,
            revocation_reason: "workforce_account_#{status}",
            updated_at: now
          )
          Snapshot::WorkforceTransition.new(
            user: user_snapshot(record, memberships: memberships_for([ record ])),
            employee_ids: employee_ids.freeze,
            approval_reference:
          )
        end

        def issue_recovery(user_id:, brand_ids:, brand_id:, owner_identity_id:,
          owner_session_id:, assurance_reference:, command_intent_digest:, now:)
          record = UserRecord.lock.find_by(
            id: user_id,
            brand_id: brand_ids,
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
          validate_recovery_authority!(
            record:,
            brand_id:,
            owner_identity_id:,
            owner_session_id:,
            assurance_reference:,
            command_intent_digest:,
            now:
          )
          Snapshot::WorkforceRecovery.new(
            user: user_snapshot(record, memberships: memberships_for([ record ])),
            delivery_token: raw_token
          )
        end

        def create_invited_identity(brand_id:, branch_id:, permission_profile_revision_id:,
          classification:, username:, email:, password:, password_confirmation:, employee_id:,
          owner_assignment_id:, owner_identity_id:, now:)
          user = UserRecord.create!(
            brand_id:,
            username:,
            account_name: username,
            email:,
            classification:,
            status: "active",
            password:,
            password_confirmation:
          )
          UserEmployeeLinkRecord.create!(
            user_id: user.id,
            employee_id:,
            brand_id:,
            effective_from: now,
            owner_approval_reference: SecureRandom.uuid,
            approved_by_owner_assignment_id: owner_assignment_id
          )
          membership_id = membership_administration.create(
            user_id: user.id,
            brand_id:,
            branch_id:,
            permission_profile_revision_id:,
            assigned_at: now,
            assigned_by_owner_identity_id: owner_identity_id
          )
          Snapshot::ProvisionedWorkforceIdentity.new(
            user: user_snapshot(user, memberships: memberships_for([ user ])),
            membership_id:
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

          user_snapshot(user, memberships: memberships_for([ user ]))
        end

        private

        def validate_recovery_authority!(record:, brand_id:, owner_identity_id:,
          owner_session_id:, assurance_reference:, command_intent_digest:, now:)
          assurance = OwnerPasswordReauthenticationRecord.lock.find_by(
            owner_identity_id:,
            owner_authentication_session_id: owner_session_id,
            action_code: "platform.owner.workforce.recovery.issue",
            target_id: record.id,
            command_intent_digest:,
            consumption_reference: assurance_reference
          )
          session = OwnerAuthenticationSessionRecord.lock.includes(:owner_identity)
            .find_by(
              id: owner_session_id,
              owner_identity_id:,
              brand_id:,
              authentication_method: "password",
              revoked_at: nil
            )
          assignment = OwnerBrandAssignmentRecord.lock.find_by(
            id: session&.owner_brand_assignment_id,
            owner_identity_id:,
            brand_id:,
            status: "active"
          )
          unless assurance&.consumed_at && assurance.consumed_at >= now - 5.minutes &&
              assurance.consumed_at <= now && session && assignment &&
              session.idle_expires_at > now && session.absolute_expires_at > now &&
              session.security_version == session.owner_identity.security_version &&
              session.owner_identity.status == "active"
            raise ActiveRecord::RecordNotFound, "active Owner recovery authority not found"
          end
        end

        attr_reader :membership_administration

        def memberships_for(records)
          membership_administration.for_users(user_ids: records.map(&:id))
        end

        def user_snapshot(record, memberships:)
          Snapshot::WorkforceUser.new(
            id: record.id,
            brand_id: record.brand_id,
            username: record.username,
            email: record.email,
            status: record.status,
            memberships: memberships.fetch(record.id, []).freeze,
            updated_at: record.updated_at
          )
        end
      end
    end
  end
end
