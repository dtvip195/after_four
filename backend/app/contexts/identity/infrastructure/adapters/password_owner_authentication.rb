require "bcrypt"
require "securerandom"

module Identity
  module Infrastructure
    module Adapters
      class PasswordOwnerAuthentication
        include Application::Ports::PrivilegedAuthentication
        include Security::SecretVerifier

        Result = Application::Contracts::PrivilegedAuthenticationResult
        OwnerRecord = Persistence::OwnerIdentityRecord
        AssignmentRecord = Persistence::OwnerBrandAssignmentRecord
        SessionRecord = Persistence::OwnerAuthenticationSessionRecord
        ReauthenticationRecord = Persistence::OwnerPasswordReauthenticationRecord

        POLICY_VERSION = "owner-password-brand-v1"
        MAX_ATTEMPTS = 5
        LOCKOUT_SECONDS = 15.minutes
        DUMMY_PASSWORD_DIGEST = BCrypt::Password.create(
          "after-four-owner-dummy-password",
          cost: BCrypt::Engine::DEFAULT_COST
        ).to_s.freeze

        def initialize(audit_log:, brand_directory:, clock: -> { Time.current })
          @audit_log = audit_log
          @brand_directory = brand_directory
          @clock = clock
        end

        def call(operation:, input:)
          public_send(operation, **input)
        rescue ActiveRecord::ActiveRecordError, BCrypt::Errors::InvalidHash,
          ArgumentError, KeyError, TypeError
          Result.failure
        end

        def authentication_verify(brand_identifier:, owner_identifier:, password:)
          raw_secret = nil
          raw_csrf = nil
          failure_code = nil
          issued = OwnerRecord.transaction do
            brand = brand_directory.resolve(identifier: brand_identifier)
            brand_id = brand&.value
            owner = find_owner(owner_identifier)
            assignment = owner && AssignmentRecord.lock.find_by(
              owner_identity_id: owner.id,
              brand_id:,
              status: "active"
            )

            password_valid = password_matches?(owner, password)
            unless brand
              failure_code = "brand_not_found"
              break nil
            end
            unless brand.status == "active"
              failure_code = "brand_inactive"
              break nil
            end
            unless owner
              failure_code = "account_not_found"
              break nil
            end
            unless owner.status == "active" && !password_locked?(owner)
              failure_code = "account_inactive"
              record_failed_password!(owner) if owner && !password_valid
              break nil
            end
            unless password_valid
              failure_code = "invalid_password"
              record_failed_password!(owner)
              break nil
            end
            unless assignment
              failure_code = "membership_not_found"
              break nil
            end

            owner.update!(failed_password_attempts: 0, password_locked_at: nil)
            raw_secret = SecureRandom.urlsafe_base64(32)
            raw_csrf = SecureRandom.urlsafe_base64(32)
            session = SessionRecord.create!(
              owner_identity_id: owner.id,
              owner_brand_assignment_id: assignment.id,
              brand_id:,
              authentication_method: "password",
              secret_verifier_digest: digest(raw_secret),
              csrf_verifier_digest: digest(raw_csrf),
              authenticated_at: now,
              last_seen_at: now,
              idle_expires_at: now + idle_seconds,
              absolute_expires_at: now + absolute_seconds,
              security_version: owner.security_version
            )
            append_event!(
              owner:,
              session_id: session.id,
              action: "platform.owner.password_authentication.succeeded",
              target_type: "owner_authentication_session",
              target_id: session.id,
              metadata: { brand_id:, owner_brand_assignment_id: assignment.id }
            )
            { owner:, assignment:, session: }
          end
          return Result.failure(failure_code || "authentication_failed") unless issued

          Result.success(
            owner_identity_id: issued.fetch(:owner).id,
            owner_name: issued.fetch(:owner).display_name,
            brand_id: issued.fetch(:assignment).brand_id,
            owner_brand_assignment_id: issued.fetch(:assignment).id,
            session_id: issued.fetch(:session).id,
            cookie_value: "#{issued.fetch(:session).id}.#{raw_secret}",
            csrf_token: raw_csrf
          )
        end

        def owner_profile(owner_identity_id:)
          owner = OwnerRecord.find_by(id: owner_identity_id)
          return Result.failure unless owner

          Result.success(owner_name: owner.display_name)
        end

        def authenticate_session(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return Result.failure unless session_id && secret

          session = SessionRecord.includes(:owner_identity, :owner_brand_assignment)
            .find_by(id: session_id, authentication_method: "password")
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
            security_version: session.security_version,
            brand_id: session.brand_id,
            owner_brand_assignment_id: session.owner_brand_assignment_id,
            selected_branch_id: session.selected_branch_id
          )
          Result.success(context:)
        end

        def verify_csrf(context:, cookie_value:, token:)
          return Result.failure unless target_context?(context)

          session_id, secret = split_cookie(cookie_value)
          return Result.failure unless session_id == context.session_id && secret

          session = SessionRecord.includes(:owner_identity, :owner_brand_assignment)
            .find_by(id: session_id, authentication_method: "password")
          valid = active_session?(session, secret) &&
            secure_digest_match?(session.csrf_verifier_digest, token)
          valid ? Result.success : Result.failure("invalid_csrf")
        end

        def sign_out(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return Result.success(revoked: false) unless session_id && secret

          SessionRecord.transaction do
            session = SessionRecord.lock.find_by(id: session_id, authentication_method: "password")
            if session && session.revoked_at.nil? &&
              secure_digest_match?(session.secret_verifier_digest, secret)
              session.update!(revoked_at: now, revocation_reason: "signed_out")
            end
          end
          Result.success(revoked: true)
        end

        def step_up_options(context:, action_code:, target_id: nil, intent: nil)
          return Result.failure unless target_context?(context) && valid_action_code?(action_code)
          return Result.failure unless valid_optional_intent?(intent)

          Result.success(
            authentication_method: "password",
            action_code:,
            target_id: target_id.to_s.presence
          )
        end

        def step_up_verify(context:, action_code:, password:, target_id: nil, intent: nil)
          return Result.failure unless target_context?(context) && valid_action_code?(action_code)
          return Result.failure unless valid_optional_intent?(intent)

          assurance = ReauthenticationRecord.transaction do
            session = SessionRecord.lock.includes(:owner_identity, :owner_brand_assignment)
              .find_by(id: context.session_id, authentication_method: "password")
            break nil unless active_session_without_secret?(session)
            owner = session.owner_identity
            break nil if password_locked?(owner)

            unless password_matches?(owner, password)
              record_failed_password!(owner)
              break nil
            end

            owner.update!(failed_password_attempts: 0, password_locked_at: nil)
            created = ReauthenticationRecord.create!(
              owner_identity_id: owner.id,
              owner_authentication_session_id: session.id,
              action_code:,
              target_id: target_id.to_s.presence,
              command_intent_digest: intent&.digest,
              verified_at: now,
              expires_at: now + step_up_seconds
            )
            append_event!(
              owner:,
              session_id: session.id,
              action: "platform.owner.password_reauthentication.succeeded",
              target_type: "owner_password_reauthentication",
              target_id: created.id,
              metadata: { action_code:, target_id:, command_intent_digest: intent&.digest }.compact
            )
            created
          end
          assurance ? Result.success(
            assurance_reference: assurance.id,
            action_code: assurance.action_code
          ) : Result.failure
        end

        def assurance_valid(context:, action_code:, target_id: nil, intent: nil,
          consume: false, consumption_reference: nil)
          return Result.failure unless target_context?(context) && valid_action_code?(action_code)
          return Result.failure unless valid_optional_intent?(intent)
          if consume && (!intent ||
            !Application::Contracts::SafeFailureReference.valid_value?(consumption_reference))
            return Result.failure
          end

          scope = ReauthenticationRecord.where(
            owner_identity_id: context.owner_identity_id,
            owner_authentication_session_id: context.session_id,
            action_code:,
            target_id: target_id.to_s.presence,
            command_intent_digest: intent&.digest,
            expires_at: now..
          )
          assurance = if consume
            ReauthenticationRecord.transaction do
              current = scope.lock.where(consumed_at: nil).order(verified_at: :desc).first
              break nil unless current

              current.update!(
                consumed_at: now,
                consumption_reference:,
                updated_at: [ now, current.updated_at + 0.000001 ].max
              )
              current
            end
          else
            scope.order(verified_at: :desc).first
          end
          assurance ? Result.success(assurance_reference: assurance.id) :
            Result.failure("step_up_required")
        end

        private

        attr_reader :audit_log, :brand_directory, :clock

        def find_owner(identifier)
          normalized = identifier.to_s.strip
          scope = OwnerRecord.lock
          Application::Contracts::SafeFailureReference.valid_value?(normalized) ?
            scope.find_by(id: normalized) : scope.find_by("lower(owner_code) = ?", normalized.downcase)
        end

        def password_matches?(owner, raw_password)
          normalized = raw_password.to_s.unicode_normalize(:nfc)
          digest_value = owner&.password_digest.presence || DUMMY_PASSWORD_DIGEST
          valid_shape = normalized.length.between?(12, 128)
          matched = BCrypt::Password.new(digest_value).is_password?(normalized)
          owner.present? && valid_shape && matched
        end

        def password_locked?(owner)
          owner.password_locked_at && owner.password_locked_at > now - LOCKOUT_SECONDS
        end

        def record_failed_password!(owner)
          attempts = if owner.password_locked_at && owner.password_locked_at <= now - LOCKOUT_SECONDS
            1
          else
            owner.failed_password_attempts + 1
          end
          owner.update!(
            failed_password_attempts: attempts,
            password_locked_at: attempts >= MAX_ATTEMPTS ? now : nil
          )
        end

        def target_context?(context)
          Application::Contracts::TrustedOwnerContext.trusted?(context) &&
            context.brand_id.present? && context.owner_brand_assignment_id.present?
        end

        def active_session?(session, secret)
          active_session_without_secret?(session) &&
            secure_digest_match?(session.secret_verifier_digest, secret)
        end

        def active_session_without_secret?(session)
          return false unless session&.authentication_method == "password"

          owner = session.owner_identity
          assignment = session.owner_brand_assignment
          session.revoked_at.nil? && session.idle_expires_at > now &&
            session.absolute_expires_at > now && owner.status == "active" &&
            owner.security_version == session.security_version &&
            assignment&.status == "active" && assignment.brand_id == session.brand_id &&
            brand_directory.resolve_active(identifier: session.brand_id).present?
        end

        def valid_action_code?(value)
          value.to_s.match?(/\A[a-z][a-z0-9_.:-]{2,119}\z/)
        end

        def valid_optional_intent?(intent)
          intent.nil? || intent.is_a?(Application::Contracts::BusinessActionIntent)
        end

        def now
          clock.call.utc
        end

        def idle_seconds
          Rails.configuration.x.platform_auth.session_idle_seconds
        end

        def absolute_seconds
          Rails.configuration.x.platform_auth.session_absolute_seconds
        end

        def step_up_seconds
          Rails.configuration.x.platform_auth.step_up_seconds
        end

        def append_event!(owner:, action:, target_type:, target_id:, session_id: nil, metadata: {})
          audit_log.append!(
            actor_type: "brand_owner",
            actor_id: owner.id,
            session_id:,
            action:,
            target_type:,
            target_id:,
            outcome: "succeeded",
            correlation_id: SecureRandom.uuid,
            policy_version: POLICY_VERSION,
            metadata:,
            occurred_at: now,
            recorded_at: now
          )
        end
      end
    end
  end
end
