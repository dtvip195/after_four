require "securerandom"

module Identity
  module Infrastructure
    module Adapters
      class WebauthnOwnerAuthentication
        include Application::Ports::PrivilegedAuthentication
        include Security::SecretVerifier

        Result = Application::Contracts::PrivilegedAuthenticationResult
        OwnerRecord = Persistence::OwnerIdentityRecord
        CredentialRecord = Persistence::OwnerWebauthnCredentialRecord
        SessionRecord = Persistence::OwnerAuthenticationSessionRecord
        CeremonyRecord = Persistence::OwnerWebauthnCeremonyRecord
        InvitationRecord = Persistence::OwnerInvitationRecord
        MembershipRecord = Persistence::BrandOwnerMembershipRecord
        RecoveryGrantRecord = Persistence::OwnerRecoveryGrantRecord
        POLICY_VERSION = "owner-webauthn-v1"

        def initialize(audit_log:, clock: -> { Time.now.utc })
          @audit_log = audit_log
          @clock = clock
        end

        def call(operation:, input:)
          public_send(operation, **input)
        rescue WebAuthn::Error, ActiveRecord::ActiveRecordError, ArgumentError, KeyError, TypeError
          mark_claimed_ceremony_failed(input[:ceremony_id])
          Result.failure
        end

        def invitation_options(token:)
          invitation = invitation_for(token)
          return Result.failure unless invitation
          owner = OwnerRecord.find(invitation.owner_identity_id)
          return Result.failure unless %w[invited active].include?(owner.status)

          options = registration_options(owner)
          ceremony = CeremonyRecord.create!(
            owner_identity_id: owner.id,
            owner_invitation_id: invitation.id,
            purpose: "invitation_registration",
            challenge: options.challenge,
            expires_at: now + ceremony_seconds
          )
          Result.success(
            ceremony_id: ceremony.id,
            public_key: options.as_json,
            invitation: { brand_id: invitation.brand_id, email: invitation.email,
                          expires_at: invitation.expires_at }
          )
        end

        def invitation_verify(token:, ceremony_id:, credential:, nickname:,
          transports: [], authenticator_attachment: nil)
          created = InvitationRecord.transaction do
            invitation = invitation_for(token, lock: true)
            break nil unless invitation
            owner = OwnerRecord.lock.find(invitation.owner_identity_id)
            break nil unless %w[invited active].include?(owner.status)

            ceremony = CeremonyRecord.lock.find_by(
              id: ceremony_id,
              owner_identity_id: owner.id,
              owner_invitation_id: invitation.id,
              purpose: "invitation_registration",
              consumed_at: nil,
              expires_at: now..
            )
            break nil unless ceremony

            verified = WebAuthn::Credential.from_create(credential)
            verified.verify(ceremony.challenge, user_verification: true)
            credential_record = CredentialRecord.create!(
              owner_identity_id: owner.id,
              credential_id: verified.id,
              public_key: verified.public_key,
              sign_count: verified.sign_count,
              nickname: nickname.to_s.strip.first(120).presence || "Passkey",
              authenticator_attachment: authenticator_attachment.to_s.presence,
              transports: Array(transports).map(&:to_s).uniq,
              backup_eligible: verified.backup_eligible? == true,
              backed_up: verified.backed_up? == true
            )
            membership = MembershipRecord.lock.find_by(
              owner_invitation_id: invitation.id,
              owner_identity_id: owner.id,
              brand_id: invitation.brand_id,
              status: "invited"
            )
            break nil unless membership

            owner.update!(status: "active", activated_at: owner.activated_at || now)
            membership.update!(status: "active", effective_from: now)
            invitation.update!(status: "accepted", accepted_at: now)
            ceremony.update!(consumed_at: now, outcome: "succeeded")
            append_event!(
              actor_type: "brand_owner", actor_id: owner.id,
              action: "platform.owner.invitation.accepted",
              target_type: "brand_owner_membership", target_id: membership.id,
              metadata: { brand_id: invitation.brand_id }
            )
            credential_record
          end
          created ? Result.success(credential_id: created.id) : Result.failure
        end

        def authentication_options(email:)
          owner = OwnerRecord.find_by(email: email.to_s.strip.downcase, status: "active")
          return Result.failure unless owner
          return Result.failure unless owner.memberships.where(status: "active").exists?

          options = WebAuthn::Credential.options_for_get(
            allow: owner.credentials.where(revoked_at: nil).pluck(:credential_id),
            user_verification: "required"
          )
          ceremony = CeremonyRecord.create!(
            owner_identity_id: owner.id,
            purpose: "authentication",
            challenge: options.challenge,
            expires_at: now + ceremony_seconds
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def authentication_verify(ceremony_id:, credential:)
          raw_secret = nil
          raw_csrf = nil
          result = OwnerRecord.transaction do
            ceremony = CeremonyRecord.lock.find_by(
              id: ceremony_id, purpose: "authentication", consumed_at: nil, expires_at: now..
            )
            break nil unless ceremony
            owner = OwnerRecord.lock.find_by(id: ceremony.owner_identity_id, status: "active")
            break nil unless owner&.memberships&.where(status: "active")&.exists?

            verified = WebAuthn::Credential.from_get(credential)
            stored = owner.credentials.lock.find_by(credential_id: verified.id, revoked_at: nil)
            break nil unless stored
            verified.verify(
              ceremony.challenge,
              public_key: stored.public_key,
              sign_count: stored.sign_count,
              user_verification: true
            )

            raw_secret = SecureRandom.urlsafe_base64(32)
            raw_csrf = SecureRandom.urlsafe_base64(32)
            session = SessionRecord.create!(
              owner_identity_id: owner.id,
              authenticated_credential_id: stored.id,
              secret_verifier_digest: digest(raw_secret),
              csrf_verifier_digest: digest(raw_csrf),
              authenticated_at: now,
              last_seen_at: now,
              idle_expires_at: now + idle_seconds,
              absolute_expires_at: now + absolute_seconds,
              security_version: owner.security_version
            )
            stored.update!(sign_count: verified.sign_count, last_used_at: now)
            ceremony.update!(consumed_at: now, outcome: "succeeded")
            append_event!(
              actor_type: "brand_owner", actor_id: owner.id, session_id: session.id,
              action: "platform.owner.authentication.succeeded",
              target_type: "owner_authentication_session", target_id: session.id
            )
            { owner_identity_id: owner.id, session_id: session.id }
          end
          return Result.failure unless result

          Result.success(
            result.merge(
              cookie_value: "#{result.fetch(:session_id)}.#{raw_secret}",
              csrf_token: raw_csrf
            )
          )
        end

        def authenticate_session(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return Result.failure unless session_id && secret
          session = SessionRecord.includes(:owner_identity).find_by(id: session_id)
          return Result.failure unless active_session?(session, secret)

          session.update_columns(
            last_seen_at: now,
            idle_expires_at: [ now + idle_seconds, session.absolute_expires_at ].min,
            updated_at: now
          )
          context = Application::Contracts::TrustedOwnerContext.__send__(
            :issue,
            owner_identity_id: session.owner_identity_id,
            session_id: session.id,
            security_version: session.security_version
          )
          Result.success(context:)
        end

        def verify_csrf(context:, cookie_value:, token:)
          return Result.failure unless Application::Contracts::TrustedOwnerContext.trusted?(context)
          session_id, secret = split_cookie(cookie_value)
          return Result.failure unless session_id == context.session_id && secret
          session = SessionRecord.includes(:owner_identity).find_by(id: session_id)
          valid = active_session?(session, secret) && secure_digest_match?(session.csrf_verifier_digest, token)
          valid ? Result.success : Result.failure("invalid_csrf")
        end

        def sign_out(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return Result.success(revoked: false) unless session_id && secret

          SessionRecord.transaction do
            session = SessionRecord.lock.find_by(id: session_id)
            if session && secure_digest_match?(session.secret_verifier_digest, secret) && session.revoked_at.nil?
              session.update!(revoked_at: now, revocation_reason: "signed_out")
            end
          end
          Result.success(revoked: true)
        end

        def step_up_options(context:, action_code:, target_id: nil, intent: nil)
          return Result.failure unless Application::Contracts::TrustedOwnerContext.trusted?(context)
          return Result.failure unless valid_action_code?(action_code)
          return Result.failure unless valid_optional_intent?(intent)
          owner = OwnerRecord.find_by(id: context.owner_identity_id, status: "active")
          return Result.failure unless owner

          options = WebAuthn::Credential.options_for_get(
            allow: owner.credentials.where(revoked_at: nil).pluck(:credential_id),
            user_verification: "required"
          )
          ceremony = CeremonyRecord.create!(
            owner_identity_id: owner.id,
            session_id: context.session_id,
            purpose: "step_up",
            action_code:,
            target_id: target_id.presence,
            command_intent_digest: intent&.digest,
            challenge: options.challenge,
            expires_at: now + ceremony_seconds
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def step_up_verify(context:, ceremony_id:, credential:, target_id: nil, intent: nil)
          return Result.failure unless Application::Contracts::TrustedOwnerContext.trusted?(context)
          return Result.failure unless valid_optional_intent?(intent)
          owner = OwnerRecord.find_by(id: context.owner_identity_id, status: "active")
          return Result.failure unless owner
          ceremony = claim_ceremony(
            owner_id: owner.id, ceremony_id:, purpose: "step_up", session_id: context.session_id
          )
          return Result.failure unless ceremony

          verified = OwnerRecord.transaction do
            locked_owner = OwnerRecord.lock.find_by(id: owner.id, status: "active")
            break nil unless locked_owner && ceremony.target_id == target_id.presence &&
              ceremony.command_intent_digest == intent&.digest
            stored, assertion = verify_assertion(owner: locked_owner, ceremony:, credential:)
            break nil unless stored

            stored.update!(sign_count: assertion.sign_count, last_used_at: now)
            ceremony.update!(outcome: "succeeded")
            append_event!(
              actor_type: "brand_owner", actor_id: owner.id, session_id: context.session_id,
              action: "platform.owner.step_up.succeeded",
              target_type: "owner_webauthn_ceremony", target_id: ceremony.id,
              metadata: {
                action_code: ceremony.action_code,
                command_intent_digest: ceremony.command_intent_digest
              }.compact
            )
            true
          end
          mark_claimed_ceremony_failed(ceremony.id) unless verified
          verified ? Result.success(action_code: ceremony.action_code) : Result.failure
        end

        def assurance_valid(context:, action_code:, target_id: nil, intent: nil,
          consume: false, consumption_reference: nil)
          return Result.failure unless owner_assurance_valid?(
            context: context,
            action_code: action_code,
            target_id: target_id,
            intent: intent,
            consume: consume,
            consumption_reference: consumption_reference
          )

          Result.success(action_code: action_code, target_id: target_id)
        end

        def factor_options(context:)
          return Result.failure unless owner_assurance_valid?(
            context:, action_code: "platform.owner.factor.manage"
          )
          owner = OwnerRecord.find(context.owner_identity_id)
          options = registration_options(owner)
          ceremony = CeremonyRecord.create!(
            owner_identity_id: owner.id,
            session_id: context.session_id,
            purpose: "factor_registration",
            action_code: "platform.owner.factor.manage",
            challenge: options.challenge,
            expires_at: now + ceremony_seconds
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def factor_verify(context:, ceremony_id:, credential:, nickname:, transports: [],
          authenticator_attachment: nil)
          return Result.failure unless Application::Contracts::TrustedOwnerContext.trusted?(context)
          owner = OwnerRecord.find_by(id: context.owner_identity_id, status: "active")
          return Result.failure unless owner
          ceremony = claim_ceremony(
            owner_id: owner.id,
            ceremony_id:,
            purpose: "factor_registration",
            session_id: context.session_id
          )
          return Result.failure unless ceremony

          created = OwnerRecord.transaction do
            locked_owner = OwnerRecord.lock.find_by(id: owner.id, status: "active")
            break nil unless locked_owner
            verified = verify_registration(ceremony:, credential:)
            record = create_owner_credential(
              owner: locked_owner, verified:, nickname:, transports:, authenticator_attachment:
            )
            ceremony.update!(outcome: "succeeded")
            append_event!(
              actor_type: "brand_owner", actor_id: owner.id, session_id: context.session_id,
              action: "platform.owner.factor.registered",
              target_type: "owner_webauthn_credential", target_id: record.id
            )
            record
          end
          mark_claimed_ceremony_failed(ceremony.id) unless created
          created ? Result.success(credential_id: created.id) : Result.failure
        end

        def factor_revoke(context:, credential_id:, reason:)
          return Result.failure unless owner_assurance_valid?(
            context:, action_code: "platform.owner.factor.revoke", target_id: credential_id
          )
          revoked = OwnerRecord.transaction do
            owner = OwnerRecord.lock.find_by(id: context.owner_identity_id, status: "active")
            break nil unless owner
            credential = owner.credentials.lock.find_by(id: credential_id, revoked_at: nil)
            break nil unless credential
            break nil unless owner.credentials.where(revoked_at: nil).where.not(id: credential.id).exists?

            credential.update!(revoked_at: now, revocation_reason: normalized_reason(reason))
            revoke_owner_sessions!(owner, reason: "owner_factor_revoked")
            append_event!(
              actor_type: "brand_owner", actor_id: owner.id, session_id: context.session_id,
              action: "platform.owner.factor.revoked",
              target_type: "owner_webauthn_credential", target_id: credential.id
            )
            credential
          end
          revoked ? Result.success(credential_id: revoked.id) : Result.failure
        end

        def recovery_options(token:)
          grant = recovery_grant_for(token)
          return Result.failure unless grant
          owner = grant.owner_identity
          options = registration_options(owner)
          ceremony = CeremonyRecord.create!(
            owner_identity_id: owner.id,
            owner_recovery_grant_id: grant.id,
            purpose: "recovery_registration",
            challenge: options.challenge,
            expires_at: now + ceremony_seconds
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def recovery_verify(token:, ceremony_id:, credential:, nickname:, transports: [],
          authenticator_attachment: nil)
          grant = recovery_grant_for(token)
          return Result.failure unless grant
          ceremony = claim_ceremony(
            owner_id: grant.owner_identity_id,
            ceremony_id:,
            purpose: "recovery_registration",
            recovery_grant_id: grant.id
          )
          return Result.failure unless ceremony

          created = RecoveryGrantRecord.transaction do
            locked_grant = recovery_grant_for(token, lock: true)
            break nil unless locked_grant
            owner = OwnerRecord.lock.find_by(id: locked_grant.owner_identity_id, status: "active")
            break nil unless owner&.memberships&.where(status: "active")&.exists?
            verified = verify_registration(ceremony:, credential:)
            record = create_owner_credential(
              owner:, verified:, nickname:, transports:, authenticator_attachment:,
              recovery_grant_id: locked_grant.id
            )
            owner.credentials.where(revoked_at: nil).where.not(id: record.id).update_all(
              revoked_at: now, revocation_reason: "replaced_by_owner_recovery", updated_at: now
            )
            revoke_owner_sessions!(owner, reason: "owner_recovery_completed")
            locked_grant.update!(status: "completed", completed_at: now)
            ceremony.update!(outcome: "succeeded")
            append_event!(
              actor_type: "brand_owner", actor_id: owner.id,
              action: "platform.owner.recovery.completed",
              target_type: "owner_recovery_grant", target_id: locked_grant.id
            )
            record
          end
          mark_claimed_ceremony_failed(ceremony.id) unless created
          created ? Result.success(credential_id: created.id, recovered: true) : Result.failure
        end

        private

        attr_reader :audit_log, :clock

        def now
          clock.call.utc
        end

        def ceremony_seconds
          Rails.configuration.x.platform_auth.ceremony_seconds
        end

        def idle_seconds
          Rails.configuration.x.platform_auth.session_idle_seconds
        end

        def absolute_seconds
          Rails.configuration.x.platform_auth.session_absolute_seconds
        end

        def invitation_for(token, lock: false)
          scope = lock ? InvitationRecord.lock : InvitationRecord
          scope.where(token_digest: digest(token), status: "pending")
            .where("expires_at > ?", now).first
        end

        def registration_options(owner)
          WebAuthn::Credential.options_for_create(
            user: { id: owner.webauthn_user_handle, name: owner.email,
                    display_name: owner.display_name },
            exclude: owner.credentials.pluck(:credential_id),
            authenticator_selection: { resident_key: "preferred", user_verification: "required" }
          )
        end

        def verify_registration(ceremony:, credential:)
          verified = WebAuthn::Credential.from_create(credential)
          verified.verify(ceremony.challenge, user_verification: true)
          verified
        end

        def verify_assertion(owner:, ceremony:, credential:)
          verified = WebAuthn::Credential.from_get(credential)
          stored = owner.credentials.lock.find_by(credential_id: verified.id, revoked_at: nil)
          return [ nil, nil ] unless stored

          verified.verify(
            ceremony.challenge,
            public_key: stored.public_key,
            sign_count: stored.sign_count,
            user_verification: true
          )
          [ stored, verified ]
        end

        def create_owner_credential(owner:, verified:, nickname:, transports: [],
          authenticator_attachment: nil, recovery_grant_id: nil)
          CredentialRecord.create!(
            owner_identity_id: owner.id,
            owner_recovery_grant_id: recovery_grant_id,
            credential_id: verified.id,
            public_key: verified.public_key,
            sign_count: verified.sign_count,
            nickname: nickname.to_s.strip.first(120).presence || "Passkey",
            authenticator_attachment: authenticator_attachment.to_s.presence,
            transports: Array(transports).map(&:to_s).uniq,
            backup_eligible: verified.backup_eligible? == true,
            backed_up: verified.backed_up? == true
          )
        end

        def claim_ceremony(owner_id:, ceremony_id:, purpose:, session_id: nil,
          recovery_grant_id: nil)
          attributes = {
            id: ceremony_id,
            owner_identity_id: owner_id,
            purpose:,
            session_id:,
            consumed_at: nil,
            expires_at: now..
          }
          attributes[:owner_recovery_grant_id] = recovery_grant_id if recovery_grant_id
          claimed_at = now
          updated = CeremonyRecord.where(attributes).update_all(
            consumed_at: claimed_at,
            verification_started_at: claimed_at,
            outcome: "attempted",
            updated_at: claimed_at
          )
          updated == 1 ? CeremonyRecord.find_by(id: ceremony_id) : nil
        end

        def mark_claimed_ceremony_failed(ceremony_id)
          return if ceremony_id.to_s.empty?

          CeremonyRecord.where(id: ceremony_id, outcome: "attempted").update_all(
            outcome: "failed", updated_at: now
          )
        rescue ActiveRecord::ActiveRecordError
          nil
        end

        def owner_assurance_valid?(context:, action_code:, target_id: nil, intent: nil,
          consume: false, consumption_reference: nil)
          return false unless Application::Contracts::TrustedOwnerContext.trusted?(context)
          return false unless valid_optional_intent?(intent)
          return false if consume && (!intent ||
            !Application::Contracts::SafeFailureReference.valid_value?(consumption_reference))

          scope = CeremonyRecord.where(
            owner_identity_id: context.owner_identity_id,
            session_id: context.session_id,
            purpose: "step_up",
            action_code:,
            target_id: target_id.presence,
            command_intent_digest: intent&.digest,
            outcome: "succeeded",
            consumed_at: (now - Rails.configuration.x.platform_auth.step_up_seconds)..
          )
          return scope.exists? unless consume

          consumed = CeremonyRecord.transaction do
            ceremony = scope.lock.where(assurance_consumed_at: nil)
              .order(consumed_at: :desc, id: :desc).first
            break false unless ceremony

            consumed_at = now
            ceremony.update!(
              assurance_consumed_at: consumed_at,
              assurance_consumption_reference: consumption_reference,
              updated_at: [ consumed_at, ceremony.updated_at + 0.000001 ].max
            )
            append_event!(
              actor_type: "brand_owner",
              actor_id: context.owner_identity_id,
              session_id: context.session_id,
              action: "platform.owner.step_up.consumed",
              target_type: "owner_webauthn_ceremony",
              target_id: ceremony.id,
              metadata: {
                action_code: action_code,
                target_id: target_id,
                command_intent_digest: intent.digest,
                consumption_reference: consumption_reference
              }.compact
            )
            true
          end
          consumed == true
        end

        def valid_optional_intent?(intent)
          intent.nil? || intent.is_a?(Application::Contracts::BusinessActionIntent)
        end

        def recovery_grant_for(token, lock: false)
          return if token.to_s.empty?

          scope = RecoveryGrantRecord.includes(:owner_identity)
          scope = scope.lock if lock
          grant = scope.find_by(token_digest: digest(token), status: "ready", expires_at: now..)
          return unless grant&.owner_identity&.status == "active"

          grant
        end

        def revoke_owner_sessions!(owner, reason:)
          owner.update!(security_version: owner.security_version + 1)
          owner.authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: now, revocation_reason: reason, updated_at: now
          )
          CeremonyRecord.where(owner_identity_id: owner.id, consumed_at: nil).update_all(
            consumed_at: now, outcome: "invalidated", updated_at: now
          )
        end

        def valid_action_code?(value)
          value.to_s.match?(/\A[a-z][a-z0-9_.:-]{2,119}\z/)
        end

        def normalized_reason(value)
          value.to_s.strip.first(160).presence || "No reason supplied"
        end

        def active_session?(session, secret)
          return false unless session && secret
          owner = session.owner_identity
          session.revoked_at.nil? && session.idle_expires_at > now && session.absolute_expires_at > now &&
            owner.status == "active" && owner.security_version == session.security_version &&
            owner.memberships.where(status: "active").exists? &&
            secure_digest_match?(session.secret_verifier_digest, secret)
        end

        def append_event!(actor_type:, action:, target_type:, target_id:, actor_id: nil,
          session_id: nil, metadata: {})
          audit_log.append!(
            actor_type:, actor_id:, session_id:, action:, target_type:, target_id:,
            outcome: "succeeded", correlation_id: SecureRandom.uuid,
            policy_version: POLICY_VERSION, metadata:, occurred_at: now, recorded_at: now
          )
        end
      end
    end
  end
end
