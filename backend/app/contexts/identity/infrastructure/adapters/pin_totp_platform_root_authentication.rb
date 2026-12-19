require "base64"
require "bcrypt"
require "openssl"
require "rqrcode"
require "rotp"
require "securerandom"

module Identity
  module Infrastructure
    module Adapters
      class PinTotpPlatformRootAuthentication
        include Application::Ports::PrivilegedAuthentication
        include Security::SecretVerifier

        Result = Application::Contracts::PrivilegedAuthenticationResult
        RootRecord = Persistence::PlatformRootIdentityRecord
        SessionRecord = Persistence::PlatformRootAuthenticationSessionRecord
        AssuranceRecord = Persistence::PlatformRootStepUpAssuranceRecord
        RecoveryCredentialRecord = Persistence::PlatformRootRecoveryCredentialRecord
        RecoveryCeremonyRecord = Persistence::PlatformRootRecoveryCeremonyRecord

        POLICY_VERSION = "root-pin-totp-v1"
        TOTP_ISSUER = "AFTER FOUR"
        TOTP_DIGITS = 6
        TOTP_INTERVAL = 30
        PIN_MINIMUM_LENGTH = 8
        PIN_MAXIMUM_LENGTH = 32
        MAXIMUM_FAILED_ATTEMPTS = 5
        PIN_LOCK_SECONDS = 15.minutes.to_i
        RECOVERY_CEREMONY_SECONDS = 15.minutes.to_i
        RECOVERY_KEY_BYTES = 20
        BOOTSTRAP_PURPOSE = "initial_bootstrap"
        RECOVERY_PREFIXES = {
          "pin_reset" => "AF-PR",
          "totp_recovery" => "AF-TR"
        }.freeze
        WEAK_PINS = %w[
          00000000 11111111 12345678 23456789 87654321 98765432
          11223344 12121212 12341234 123456789 1234567890
        ].freeze

        def initialize(
          audit_log:,
          clock: -> { Time.now.utc },
          root_pin_pepper: Rails.configuration.x.platform_auth.root_pin_pepper,
          pin_reset_verifier_key: Rails.configuration.x.platform_auth.pin_reset_verifier_key,
          totp_recovery_verifier_key: Rails.configuration.x.platform_auth.totp_recovery_verifier_key
        )
          raise ArgumentError, "Platform Root authentication secrets are unavailable" if
            [ root_pin_pepper, pin_reset_verifier_key, totp_recovery_verifier_key ].any?(&:blank?)

          @audit_log = audit_log
          @clock = clock
          @root_pin_pepper = root_pin_pepper
          @pin_reset_verifier_key = pin_reset_verifier_key
          @totp_recovery_verifier_key = totp_recovery_verifier_key
          @dummy_pin_digest = BCrypt::Password.create(
            pin_binding("00000000"),
            cost: bcrypt_cost
          )
        end

        def call(operation:, input:)
          public_send(operation, **input)
        rescue ActiveRecord::ActiveRecordError, ArgumentError, KeyError, TypeError,
          BCrypt::Errors::InvalidHash, OpenSSL::OpenSSLError
          Result.failure
        end

        def issue_bootstrap(email:, display_name:, lifetime_seconds: 30.minutes.to_i)
          lifetime = Integer(lifetime_seconds)
          return Result.failure unless lifetime.between?(1, 30.minutes.to_i)

          raw_token = SecureRandom.urlsafe_base64(32)
          root = RootRecord.transaction do
            created = RootRecord.create!(
              singleton_key: 1,
              email: email.to_s.strip.downcase,
              display_name: display_name.to_s.strip,
              webauthn_user_handle: SecureRandom.urlsafe_base64(32),
              status: "pending_bootstrap",
              bootstrap_token_digest: digest(raw_token),
              bootstrap_expires_at: now + lifetime,
              bootstrap_token_purpose: BOOTSTRAP_PURPOSE,
              bootstrap_token_generation: 1
            )
            append_event!(
              actor_type: "system",
              action: "platform.root.bootstrap.issued",
              outcome: "succeeded",
              target_type: "platform_root_identity",
              target_id: created.id,
              metadata: { expires_at: created.bootstrap_expires_at.iso8601 }
            )
            created
          end
          Result.success(
            root_identity_id: root.id,
            bootstrap_token: raw_token,
            expires_at: root.bootstrap_expires_at
          )
        end

        def bootstrap_initialize(token:, account_identifier:, pin:, pin_confirmation:)
          account = normalize_account_identifier(account_identifier)
          return Result.failure unless valid_account_identifier?(account)
          return Result.failure unless pin.to_s == pin_confirmation.to_s
          return Result.failure unless acceptable_pin?(pin, account_identifier: account)

          recovery_materials = nil
          enrollment_secret = nil
          payload = RootRecord.transaction do
            root = root_for_bootstrap(token, lock: true)
            break nil unless root && root.pin_digest.nil? && root.pending_totp_secret.nil?

            enrollment_secret = ROTP::Base32.random
            recovery_materials = issue_recovery_credentials!(root)
            root.update!(
              account_identifier: account,
              pin_digest: create_pin_digest(pin),
              pending_totp_secret: enrollment_secret,
              authentication_policy_version: POLICY_VERSION
            )
            append_event!(
              actor_type: "system",
              action: "platform.root.bootstrap.initialized",
              outcome: "succeeded",
              target_type: "platform_root_identity",
              target_id: root.id,
              metadata: { recovery_credential_count: recovery_materials.length }
            )
            { root_identity_id: root.id, account_identifier: account }
          end
          return Result.failure unless payload

          Result.success(payload.merge(
            manual_entry_key: enrollment_secret,
            provisioning_uri: provisioning_uri(enrollment_secret, account),
            qr_code_data_url: qr_code_data_url(enrollment_secret, account),
            recovery_credentials: recovery_materials
          ))
        end

        def bootstrap_restart(token:)
          payload = RootRecord.transaction do
            root = root_for_bootstrap(token, lock: true)
            break nil unless root&.pin_digest && root.pending_totp_secret
            break nil unless root.totp_secret.nil? && root.totp_confirmed_at.nil?

            RecoveryCredentialRecord.where(platform_root_identity_id: root.id).delete_all
            root.update!(
              account_identifier: nil,
              pin_digest: nil,
              pin_failed_attempts: 0,
              pin_locked_until: nil,
              pending_totp_secret: nil,
              recovery_materials_acknowledged_at: nil,
              authentication_policy_version: nil
            )
            append_event!(
              actor_type: "system",
              action: "platform.root.bootstrap.restarted",
              outcome: "succeeded",
              target_type: "platform_root_identity",
              target_id: root.id,
              metadata: { staged_recovery_credentials_revoked: true }
            )
            { root_identity_id: root.id, restarted: true }
          end
          payload ? Result.success(payload) : Result.failure
        end

        def bootstrap_confirm(token:, totp_code:, recovery_materials_acknowledged:)
          return Result.failure unless recovery_materials_acknowledged == true

          payload = RootRecord.transaction do
            root = root_for_bootstrap(token, lock: true)
            break nil unless root&.pin_digest && root.pending_totp_secret
            break nil unless root.recovery_credentials.where(status: "active").count == 2
            step = verify_totp(root.pending_totp_secret, totp_code)
            break nil unless step

            root.update!(
              status: "active",
              totp_secret: root.pending_totp_secret,
              pending_totp_secret: nil,
              totp_confirmed_at: now,
              totp_last_consumed_step: step,
              recovery_materials_acknowledged_at: now,
              activated_at: now,
              bootstrap_token_digest: nil,
              bootstrap_expires_at: nil,
              bootstrap_token_purpose: nil,
              authentication_policy_version: POLICY_VERSION
            )
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              action: "platform.root.bootstrap.completed",
              outcome: "succeeded",
              target_type: "platform_root_identity",
              target_id: root.id
            )
            { root_identity_id: root.id, activated: true }
          end
          payload ? Result.success(payload) : Result.failure
        end

        def migration_initialize(context:, account_identifier:, pin:, pin_confirmation:)
          return Result.failure unless valid_context?(context)
          account = normalize_account_identifier(account_identifier)
          return Result.failure unless valid_account_identifier?(account)
          return Result.failure unless pin.to_s == pin_confirmation.to_s
          return Result.failure unless acceptable_pin?(pin, account_identifier: account)

          recovery_materials = nil
          enrollment_secret = nil
          payload = RootRecord.transaction do
            root = RootRecord.lock.find_by(id: context.root_identity_id, status: "active")
            break nil unless root
            break nil unless root.pin_digest.nil? && root.pending_totp_secret.nil?
            break nil unless root.recovery_credentials.empty?

            enrollment_secret = ROTP::Base32.random
            recovery_materials = issue_recovery_credentials!(root)
            root.update!(
              account_identifier: account,
              pin_digest: create_pin_digest(pin),
              pending_totp_secret: enrollment_secret
            )
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              session_id: context.session_id,
              action: "platform.root.authentication_migration.initialized",
              outcome: "succeeded",
              target_type: "platform_root_identity",
              target_id: root.id,
              metadata: { from_policy: "root-webauthn-v1", to_policy: POLICY_VERSION }
            )
            { root_identity_id: root.id, account_identifier: account }
          end
          return Result.failure unless payload

          Result.success(payload.merge(
            manual_entry_key: enrollment_secret,
            provisioning_uri: provisioning_uri(enrollment_secret, account),
            qr_code_data_url: qr_code_data_url(enrollment_secret, account),
            recovery_credentials: recovery_materials
          ))
        end

        def migration_restart(context:)
          return Result.failure unless valid_context?(context)

          payload = RootRecord.transaction do
            root = RootRecord.lock.find_by(id: context.root_identity_id, status: "active")
            break nil unless root&.pin_digest && root.pending_totp_secret
            break nil if root.authentication_policy_version == POLICY_VERSION

            RecoveryCredentialRecord.where(platform_root_identity_id: root.id).delete_all
            root.update!(
              account_identifier: nil,
              pin_digest: nil,
              pin_failed_attempts: 0,
              pin_locked_until: nil,
              pending_totp_secret: nil,
              recovery_materials_acknowledged_at: nil
            )
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              session_id: context.session_id,
              action: "platform.root.authentication_migration.restarted",
              outcome: "succeeded",
              target_type: "platform_root_identity",
              target_id: root.id,
              metadata: { staged_recovery_credentials_revoked: true }
            )
            { root_identity_id: root.id, restarted: true }
          end
          payload ? Result.success(payload) : Result.failure
        end

        def migration_confirm(context:, totp_code:, recovery_materials_acknowledged:)
          return Result.failure unless valid_context?(context)
          return Result.failure unless recovery_materials_acknowledged == true

          payload = RootRecord.transaction do
            root = RootRecord.lock.find_by(id: context.root_identity_id, status: "active")
            break nil unless root&.pin_digest && root.pending_totp_secret
            break nil unless root.recovery_credentials.where(status: "active").count == 2
            step = verify_totp(root.pending_totp_secret, totp_code)
            break nil unless step

            root.update!(
              totp_secret: root.pending_totp_secret,
              pending_totp_secret: nil,
              totp_confirmed_at: now,
              totp_last_consumed_step: step,
              recovery_materials_acknowledged_at: now,
              authentication_policy_version: POLICY_VERSION,
              security_version: root.security_version + 1
            )
            revoke_root_sessions!(root, reason: "authentication_policy_migrated")
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              session_id: context.session_id,
              action: "platform.root.authentication_migration.completed",
              outcome: "succeeded",
              target_type: "platform_root_identity",
              target_id: root.id,
              metadata: { sessions_revoked: true, policy_version: POLICY_VERSION }
            )
            { root_identity_id: root.id, migrated: true, sessions_revoked: true }
          end
          payload ? Result.success(payload) : Result.failure
        end

        def authentication_verify(
          account_identifier:, pin:, totp_code:, client_label: nil, managed_device_id: nil
        )
          return Result.failure unless managed_device_id.present? && active_managed_device?(managed_device_id)

          raw_secret = nil
          raw_csrf = nil
          payload = RootRecord.transaction do
            root = RootRecord.lock.find_by(
              "lower(account_identifier) = ? AND status = 'active'",
              normalize_account_identifier(account_identifier)
            )
            unless root
              verify_pin_digest(@dummy_pin_digest, pin)
              break nil
            end
            break nil if root.pin_locked_until && root.pin_locked_until > now

            pin_valid = verify_pin_digest(root.pin_digest, pin)
            step = pin_valid && verify_totp(
              root.totp_secret,
              totp_code,
              after: root.totp_last_consumed_step
            )
            unless pin_valid && step
              record_failed_authentication!(root)
              append_event!(
                actor_type: "anonymous",
                action: "platform.root.authentication.denied",
                outcome: "denied",
                target_type: "platform_root_identity",
                target_id: root.id,
                metadata: { reason_code: "invalid_credentials" }
              )
              break nil
            end

            root.update!(
              pin_failed_attempts: 0,
              pin_locked_until: nil,
              totp_last_consumed_step: step
            )
            raw_secret = SecureRandom.urlsafe_base64(32)
            raw_csrf = SecureRandom.urlsafe_base64(32)
            session = SessionRecord.create!(
              platform_root_identity_id: root.id,
              authenticated_credential_id: nil,
              authentication_method: "pin_totp",
              totp_step: step,
              secret_verifier_digest: digest(raw_secret),
              csrf_verifier_digest: digest(raw_csrf),
              authenticated_at: now,
              last_seen_at: now,
              idle_expires_at: now + idle_seconds,
              absolute_expires_at: now + absolute_seconds,
              client_label: client_label.to_s.first(120).presence,
              platform_root_managed_device_id: managed_device_id,
              security_version: root.security_version
            )
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              session_id: session.id,
              action: "platform.root.authentication.succeeded",
              outcome: "succeeded",
              target_type: "platform_root_session",
              target_id: session.id
            )
            { root_identity_id: root.id, session_id: session.id }
          end
          return Result.failure unless payload

          Result.success(payload.merge(
            cookie_value: "#{payload.fetch(:session_id)}.#{raw_secret}",
            csrf_token: raw_csrf
          ))
        end

        def authenticate_session(cookie_value:, managed_device_id: nil)
          session_id, secret = split_cookie(cookie_value)
          return Result.failure unless session_id && secret

          session = SessionRecord.includes(:platform_root_identity).find_by(id: session_id)
          return Result.failure unless active_session?(session, secret)
          return Result.failure unless managed_device_id.present? && active_managed_device?(managed_device_id) &&
            session.platform_root_managed_device_id.to_s == managed_device_id.to_s

          next_idle = [ now + idle_seconds, session.absolute_expires_at ].min
          session.update_columns(last_seen_at: now, idle_expires_at: next_idle, updated_at: now)
          context = Application::Contracts::TrustedPlatformContext.__send__(
            :issue,
            root_identity_id: session.platform_root_identity_id,
            session_id: session.id,
            security_version: session.security_version
          )
          Result.success(context: context)
        end

        def active_managed_device?(managed_device_id)
          Persistence::PlatformRootManagedDeviceRecord.where(
            id: managed_device_id, status: "active"
          ).where.not(approved_at: nil, registered_by_platform_root_identity_id: nil,
            approved_by_platform_root_identity_id: nil, approval_reason: nil)
            .where(revoked_at: nil)
            .where("NULLIF(BTRIM(approval_reason), '') IS NOT NULL")
            .exists?
        end

        def verify_csrf(context:, cookie_value:, token:)
          return Result.failure unless Application::Contracts::TrustedPlatformContext.trusted?(context)
          session_id, secret = split_cookie(cookie_value)
          return Result.failure unless session_id == context.session_id && secret

          session = SessionRecord.includes(:platform_root_identity).find_by(id: session_id)
          valid = active_session?(session, secret) &&
            secure_digest_match?(session.csrf_verifier_digest, token)
          valid ? Result.success : Result.failure("invalid_csrf")
        end

        def sign_out(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return Result.success(revoked: false) unless session_id && secret

          revoked = SessionRecord.transaction do
            session = SessionRecord.lock.find_by(id: session_id)
            next false unless session && session.revoked_at.nil?
            next false unless secure_digest_match?(session.secret_verifier_digest, secret)

            session.update!(revoked_at: now, revocation_reason: "signed_out")
            true
          end
          Result.success(revoked: revoked)
        end

        def step_up_options(context:, action_code:, target_id: nil)
          return Result.failure unless valid_context?(context)
          return Result.failure unless valid_action_code?(action_code)

          Result.success(
            action_code: action_code,
            target_id: target_id.presence,
            authentication_method: "totp"
          )
        end

        def step_up_verify(context:, action_code:, totp_code:, target_id: nil)
          return Result.failure unless valid_context?(context)
          return Result.failure unless valid_action_code?(action_code)

          payload = RootRecord.transaction do
            root = RootRecord.lock.find_by(id: context.root_identity_id, status: "active")
            break nil unless root
            session = SessionRecord.find_by(
              id: context.session_id,
              platform_root_identity_id: root.id,
              revoked_at: nil
            )
            break nil unless session && session.security_version == root.security_version
            step = verify_totp(root.totp_secret, totp_code, after: root.totp_last_consumed_step)
            break nil unless step

            root.update!(totp_last_consumed_step: step)
            assurance = AssuranceRecord.create!(
              platform_root_identity_id: root.id,
              session_id: session.id,
              credential_id: nil,
              authentication_method: "totp",
              totp_step: step,
              action_code: action_code,
              target_id: target_id.presence,
              verified_at: now,
              expires_at: now + step_up_seconds,
              policy_version: POLICY_VERSION
            )
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              session_id: session.id,
              action: "platform.root.step_up.succeeded",
              outcome: "succeeded",
              target_type: "platform_root_step_up_assurance",
              target_id: assurance.id,
              metadata: { action_code: action_code }
            )
            {
              assurance_id: assurance.id,
              action_code: action_code,
              expires_at: assurance.expires_at
            }
          end
          payload ? Result.success(payload) : Result.failure
        end

        def assurance_valid(context:, action_code:, target_id: nil)
          assurance = valid_assurance(context:, action_code:, target_id:)
          assurance ? Result.success(assurance_reference: assurance.id) : Result.failure("step_up_required")
        end

        def pin_reset_start(account_identifier:, pin_reset_key:)
          start_recovery(
            account_identifier:,
            raw_key: pin_reset_key,
            purpose: "pin_reset"
          )
        end

        def pin_reset_complete(ceremony_id:, ceremony_token:, new_pin:, new_pin_confirmation:)
          return Result.failure unless new_pin.to_s == new_pin_confirmation.to_s

          payload = RecoveryCeremonyRecord.transaction do
            ceremony = live_ceremony(ceremony_id, ceremony_token, purpose: "pin_reset")
            break nil unless ceremony
            root = RootRecord.lock.find(ceremony.platform_root_identity_id)
            break nil unless acceptable_pin?(new_pin, account_identifier: root.account_identifier)

            root.update!(
              pin_digest: create_pin_digest(new_pin),
              pin_failed_attempts: 0,
              pin_locked_until: nil,
              security_version: root.security_version + 1
            )
            revoke_root_sessions!(root, reason: "pin_reset")
            complete_recovery!(ceremony)
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              action: "platform.root.pin_reset.completed",
              outcome: "succeeded",
              target_type: "platform_root_identity",
              target_id: root.id,
              metadata: { sessions_revoked: true }
            )
            { root_identity_id: root.id, sessions_revoked: true }
          end
          payload ? Result.success(payload) : Result.failure
        end

        def totp_recovery_start(account_identifier:, totp_recovery_key:)
          start_recovery(
            account_identifier:,
            raw_key: totp_recovery_key,
            purpose: "totp_recovery"
          )
        end

        def totp_recovery_confirm(ceremony_id:, ceremony_token:, totp_code:)
          payload = RecoveryCeremonyRecord.transaction do
            ceremony = live_ceremony(ceremony_id, ceremony_token, purpose: "totp_recovery")
            break nil unless ceremony
            root = RootRecord.lock.find(ceremony.platform_root_identity_id)
            step = verify_totp(ceremony.pending_totp_secret, totp_code)
            unless step
              fail_recovery_attempt!(ceremony)
              break nil
            end

            root.update!(
              totp_secret: ceremony.pending_totp_secret,
              totp_confirmed_at: now,
              totp_last_consumed_step: step,
              security_version: root.security_version + 1
            )
            revoke_root_sessions!(root, reason: "totp_recovery")
            complete_recovery!(ceremony)
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              action: "platform.root.totp_recovery.completed",
              outcome: "succeeded",
              target_type: "platform_root_identity",
              target_id: root.id,
              metadata: { sessions_revoked: true }
            )
            { root_identity_id: root.id, sessions_revoked: true }
          end
          payload ? Result.success(payload) : Result.failure
        end

        private

        attr_reader :audit_log, :clock

        def now
          clock.call.utc
        end

        def idle_seconds
          Integer(Rails.configuration.x.platform_auth.session_idle_seconds)
        end

        def absolute_seconds
          Integer(Rails.configuration.x.platform_auth.session_absolute_seconds)
        end

        def step_up_seconds
          Integer(Rails.configuration.x.platform_auth.step_up_seconds)
        end

        def bcrypt_cost
          Rails.env.test? ? BCrypt::Engine::MIN_COST : BCrypt::Engine.cost
        end

        def normalize_account_identifier(value)
          value.to_s.strip.downcase
        end

        def valid_account_identifier?(value)
          value.match?(/\A[A-Za-z0-9][A-Za-z0-9._-]{2,99}\z/)
        end

        def acceptable_pin?(value, account_identifier:)
          pin = value.to_s
          return false unless pin.match?(/\A\d{#{PIN_MINIMUM_LENGTH},#{PIN_MAXIMUM_LENGTH}}\z/)
          return false if WEAK_PINS.include?(pin)
          return false if pin.chars.uniq.one?
          return false if "012345678901234567890123456789".include?(pin)
          return false if "987654321098765432109876543210".include?(pin)

          account_digits = account_identifier.to_s.gsub(/\D/, "")
          account_digits.length < PIN_MINIMUM_LENGTH || !account_digits.include?(pin)
        end

        def pin_binding(pin)
          "platform-root-pin-v1:#{pin}:#{@root_pin_pepper}"
        end

        def create_pin_digest(pin)
          BCrypt::Password.create(pin_binding(pin.to_s), cost: bcrypt_cost).to_s
        end

        def verify_pin_digest(pin_digest, pin)
          BCrypt::Password.new(pin_digest.to_s).is_password?(pin_binding(pin.to_s))
        rescue BCrypt::Errors::InvalidHash
          false
        end

        def root_for_bootstrap(token, lock: false)
          scope = lock ? RootRecord.lock : RootRecord
          root = scope.find_by(singleton_key: 1, status: "pending_bootstrap")
          return unless root&.bootstrap_expires_at && root.bootstrap_expires_at > now
          return unless root.bootstrap_token_purpose == BOOTSTRAP_PURPOSE
          return unless secure_digest_match?(root.bootstrap_token_digest, token)

          root
        end

        def issue_recovery_credentials!(root)
          {
            pin_reset_key: create_recovery_credential!(root, "pin_reset"),
            totp_recovery_key: create_recovery_credential!(root, "totp_recovery")
          }
        end

        def create_recovery_credential!(root, purpose)
          raw_key = generate_recovery_key(purpose)
          RecoveryCredentialRecord.create!(
            platform_root_identity_id: root.id,
            purpose:,
            verifier_digest: recovery_verifier(root.id, purpose, raw_key),
            verifier_version: 1,
            status: "active"
          )
          raw_key
        end

        def generate_recovery_key(purpose)
          prefix = RECOVERY_PREFIXES.fetch(purpose)
          payload = SecureRandom.hex(RECOVERY_KEY_BYTES).upcase
          checksum = digest("#{purpose}\0#{payload}").first(8).upcase
          "#{prefix}-#{(payload + checksum).scan(/.{4}/).join("-")}"
        end

        def canonical_recovery_key(value, purpose)
          prefix = RECOVERY_PREFIXES.fetch(purpose)
          normalized = value.to_s.strip.upcase
          return unless normalized.start_with?("#{prefix}-")

          encoded = normalized.delete("-").delete_prefix(prefix.delete("-"))
          return unless encoded.match?(/\A[0-9A-F]{48}\z/)

          payload = encoded.first(40)
          supplied_checksum = encoded.last(8)
          expected_checksum = digest("#{purpose}\0#{payload}").first(8).upcase
          return unless ActiveSupport::SecurityUtils.secure_compare(
            supplied_checksum,
            expected_checksum
          )

          "#{prefix}:#{payload}:#{supplied_checksum}"
        end

        def recovery_verifier(root_id, purpose, raw_key)
          canonical = canonical_recovery_key(raw_key, purpose)
          return unless canonical

          OpenSSL::HMAC.hexdigest(
            "SHA256",
            recovery_verifier_key(purpose),
            "platform-root-recovery-v1\0#{root_id}\0#{purpose}\0#{canonical}"
          )
        end

        def recovery_verifier_key(purpose)
          case purpose
          when "pin_reset"
            @pin_reset_verifier_key
          when "totp_recovery"
            @totp_recovery_verifier_key
          else
            raise ArgumentError, "unsupported recovery purpose"
          end
        end

        def recovery_credential_for(root, purpose, raw_key)
          candidate = recovery_verifier(root.id, purpose, raw_key)
          return unless candidate

          credential = root.recovery_credentials.find_by(purpose:, status: "active")
          return unless credential
          return unless ActiveSupport::SecurityUtils.secure_compare(
            credential.verifier_digest,
            candidate
          )

          credential
        end

        def start_recovery(account_identifier:, raw_key:, purpose:)
          raw_token = SecureRandom.urlsafe_base64(32)
          enrollment_secret = purpose == "totp_recovery" ? ROTP::Base32.random : nil
          payload = RecoveryCeremonyRecord.transaction do
            root = RootRecord.lock.find_by(
              "lower(account_identifier) = ? AND status = 'active'",
              normalize_account_identifier(account_identifier)
            )
            break nil unless root
            credential = recovery_credential_for(root, purpose, raw_key)
            break nil unless credential

            cancel_pending_recovery!(root, purpose)
            ceremony = RecoveryCeremonyRecord.create!(
              platform_root_identity_id: root.id,
              recovery_credential_id: credential.id,
              purpose:,
              token_digest: digest(raw_token),
              pending_totp_secret: enrollment_secret,
              status: "pending",
              expires_at: now + RECOVERY_CEREMONY_SECONDS
            )
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              action: "platform.root.#{purpose}.started",
              outcome: "succeeded",
              target_type: "platform_root_recovery_ceremony",
              target_id: ceremony.id,
              metadata: { expires_at: ceremony.expires_at.iso8601 }
            )
            {
              root_identity_id: root.id,
              ceremony_id: ceremony.id,
              ceremony_token: raw_token,
              expires_at: ceremony.expires_at
            }
          end
          return Result.failure unless payload

          if enrollment_secret
            account = normalize_account_identifier(account_identifier)
            payload.merge!(
              manual_entry_key: enrollment_secret,
              provisioning_uri: provisioning_uri(enrollment_secret, account),
              qr_code_data_url: qr_code_data_url(enrollment_secret, account)
            )
          end
          Result.success(payload)
        end

        def cancel_pending_recovery!(root, purpose)
          root.pin_totp_recovery_ceremonies.where(purpose:, status: "pending").update_all(
            status: "cancelled",
            cancelled_at: now,
            pending_totp_secret: nil,
            updated_at: now
          )
        end

        def live_ceremony(ceremony_id, raw_token, purpose:)
          ceremony = RecoveryCeremonyRecord.lock.find_by(
            id: ceremony_id,
            purpose:,
            status: "pending"
          )
          return unless ceremony
          unless ceremony.expires_at > now
            ceremony.update!(
              status: "expired",
              cancelled_at: now,
              pending_totp_secret: nil
            )
            return
          end
          unless secure_digest_match?(ceremony.token_digest, raw_token)
            fail_recovery_attempt!(ceremony)
            return
          end

          ceremony
        end

        def fail_recovery_attempt!(ceremony)
          attempts = ceremony.failed_attempts + 1
          attributes = { failed_attempts: attempts }
          if attempts >= MAXIMUM_FAILED_ATTEMPTS
            attributes.merge!(
              status: "cancelled",
              cancelled_at: now,
              pending_totp_secret: nil
            )
          end
          ceremony.update!(attributes)
        end

        def complete_recovery!(ceremony)
          ceremony.recovery_credential.update!(last_used_at: now)
          ceremony.update!(
            status: "completed",
            completed_at: now,
            pending_totp_secret: nil
          )
        end

        def provisioning_uri(secret, account_identifier)
          totp(secret).provisioning_uri(account_identifier)
        end

        def qr_code_data_url(secret, account_identifier)
          svg = RQRCode::QRCode.new(provisioning_uri(secret, account_identifier)).as_svg(
            module_size: 4,
            use_path: true,
            viewbox: true
          )
          "data:image/svg+xml;base64,#{Base64.strict_encode64(svg)}"
        end

        def totp(secret)
          ROTP::TOTP.new(
            secret,
            issuer: TOTP_ISSUER,
            digits: TOTP_DIGITS,
            interval: TOTP_INTERVAL
          )
        end

        def verify_totp(secret, code, after: nil)
          return if secret.to_s.empty?
          return unless code.to_s.match?(/\A\d{#{TOTP_DIGITS}}\z/)

          totp(secret).verify(
            code.to_s,
            drift_behind: TOTP_INTERVAL,
            drift_ahead: 0,
            after:,
            at: now.to_i
          )
        end

        def record_failed_authentication!(root)
          attempts = root.pin_failed_attempts + 1
          locked_until = attempts >= MAXIMUM_FAILED_ATTEMPTS ? now + PIN_LOCK_SECONDS : nil
          root.update!(pin_failed_attempts: attempts, pin_locked_until: locked_until)
        end

        def revoke_root_sessions!(root, reason:)
          root.authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: now,
            revocation_reason: reason,
            updated_at: now
          )
          AssuranceRecord.where(
            platform_root_identity_id: root.id,
            invalidated_at: nil
          ).update_all(invalidated_at: now, updated_at: now)
        end

        def active_session?(session, secret)
          return false unless session && secret
          root = session.platform_root_identity
          session.revoked_at.nil? &&
            session.idle_expires_at > now &&
            session.absolute_expires_at > now &&
            root.status == "active" &&
            root.security_version == session.security_version &&
            secure_digest_match?(session.secret_verifier_digest, secret)
        end

        def valid_context?(context)
          Application::Contracts::TrustedPlatformContext.trusted?(context)
        end

        def valid_action_code?(value)
          value.to_s.match?(/\A[a-z][a-z0-9_.:-]{2,119}\z/)
        end

        def valid_assurance(context:, action_code:, target_id: nil)
          return unless valid_context?(context)
          return unless valid_action_code?(action_code)

          AssuranceRecord.where(
            platform_root_identity_id: context.root_identity_id,
            session_id: context.session_id,
            action_code: action_code,
            target_id: target_id.presence,
            authentication_method: "totp",
            policy_version: POLICY_VERSION,
            invalidated_at: nil,
            expires_at: now..
          ).order(expires_at: :desc).first
        end

        def append_event!(actor_type:, action:, outcome:, actor_id: nil, session_id: nil,
          target_type: nil, target_id: nil, metadata: {})
          audit_log.append!(
            actor_type:,
            actor_id:,
            session_id:,
            action:,
            target_type:,
            target_id:,
            outcome:,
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
