require "securerandom"

module Identity
  module Infrastructure
    module Adapters
      class WebauthnPlatformRootAuthentication
        include Application::Ports::PrivilegedAuthentication
        include Security::SecretVerifier

        Result = Application::Contracts::PrivilegedAuthenticationResult
        RootRecord = Persistence::PlatformRootIdentityRecord
        CredentialRecord = Persistence::PlatformRootWebauthnCredentialRecord
        SessionRecord = Persistence::PlatformRootAuthenticationSessionRecord
        CeremonyRecord = Persistence::PlatformRootWebauthnCeremonyRecord
        AssuranceRecord = Persistence::PlatformRootStepUpAssuranceRecord
        RecoveryMaterialRecord = Persistence::PlatformRootRecoveryMaterialRecord
        RecoveryRequestRecord = Persistence::PlatformRootRecoveryRequestRecord
        RecoveryApprovalRecord = Persistence::PlatformRootRecoveryApprovalRecord
        POLICY_VERSION = "root-webauthn-v1"
        RECOVERY_CUSTODIAN_LABELS = %w[offline-custodian-a offline-custodian-b].freeze

        def initialize(audit_log:, clock: -> { Time.now.utc },
          factor_policy: Domain::Policies::PlatformRootFactorPolicy.new)
          @audit_log = audit_log
          @clock = clock
          @factor_policy = factor_policy
        end

        def call(operation:, input:)
          public_send(operation, **input)
        rescue WebAuthn::Error, ActiveRecord::ActiveRecordError, ArgumentError, KeyError, TypeError
          mark_claimed_ceremony_failed(input[:ceremony_id])
          Result.failure
        end

        def issue_bootstrap(email:, display_name:, lifetime_seconds: 30.minutes.to_i)
          raw_token = SecureRandom.urlsafe_base64(32)
          root = RootRecord.create!(
            singleton_key: 1,
            email: email.to_s.strip.downcase,
            display_name: display_name.to_s.strip,
            webauthn_user_handle: WebAuthn.generate_user_id,
            status: "pending_bootstrap",
            bootstrap_token_digest: digest(raw_token),
            bootstrap_expires_at: now + Integer(lifetime_seconds)
          )
          append_event!(
            actor_type: "system",
            action: "platform.root.bootstrap.issued",
            target_type: "platform_root_identity",
            target_id: root.id,
            outcome: "succeeded",
            metadata: { expires_at: root.bootstrap_expires_at.iso8601 }
          )
          Result.success(root_identity_id: root.id, bootstrap_token: raw_token,
            expires_at: root.bootstrap_expires_at)
        end

        def bootstrap_options(token:)
          root = root_for_bootstrap(token)
          return Result.failure unless root

          options = registration_options(root)
          ceremony = CeremonyRecord.create!(
            platform_root_identity_id: root.id,
            purpose: "bootstrap_registration",
            challenge: options.challenge,
            policy_version: POLICY_VERSION,
            expires_at: now + ceremony_seconds
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def bootstrap_verify(token:, ceremony_id:, credential:, nickname:, transports: [], authenticator_attachment: nil)
          recovery_materials = nil
          root = root_for_bootstrap(token)
          return Result.failure unless root
          ceremony = claim_ceremony(
            root_id: root.id, ceremony_id:, purpose: "bootstrap_registration"
          )
          return Result.failure unless ceremony

          payload = RootRecord.transaction do
            root = root_for_bootstrap(token, lock: true)
            break nil unless root

            verified = verify_registration(ceremony:, credential:)
            created = create_root_credential(
              root:,
              verified:,
              nickname:,
              transports:,
              authenticator_attachment:
            )
            ceremony.update!(outcome: "succeeded")

            active_credentials = root.credentials.where(revoked_at: nil).map do |item|
              {
                revoked: false,
                authenticator_attachment: item.authenticator_attachment,
                backup_eligible: item.backup_eligible
              }
            end
            activated = factor_policy.activation_allowed?(active_credentials)
            if activated
              recovery_materials = create_recovery_materials!(root)
              root.update!(
                status: "active",
                activated_at: now,
                bootstrap_token_digest: nil,
                bootstrap_expires_at: nil
              )
            end
            append_event!(
              actor_type: "platform_root",
              actor_id: root.id,
              action: "platform.root.bootstrap.factor_registered",
              target_type: "platform_root_webauthn_credential",
              target_id: created.id,
              outcome: "succeeded",
              metadata: { activated: activated, factor_count: active_credentials.length }
            )
            { activated:, factor_count: active_credentials.length }
          end
          unless payload
            mark_claimed_ceremony_failed(ceremony.id)
            return Result.failure
          end

          payload[:recovery_materials] = recovery_materials if recovery_materials
          Result.success(payload)
        end

        def authentication_options
          root = RootRecord.find_by(singleton_key: 1, status: "active")
          return Result.failure unless root

          options = WebAuthn::Credential.options_for_get(
            allow: root.credentials.where(revoked_at: nil).pluck(:credential_id),
            user_verification: "required"
          )
          ceremony = CeremonyRecord.create!(
            platform_root_identity_id: root.id,
            purpose: "authentication",
            challenge: options.challenge,
            policy_version: POLICY_VERSION,
            expires_at: now + ceremony_seconds
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def authentication_verify(ceremony_id:, credential:, client_label: nil)
          raw_secret = nil
          raw_csrf = nil
          root = RootRecord.find_by(singleton_key: 1, status: "active")
          return Result.failure unless root
          ceremony = claim_ceremony(root_id: root.id, ceremony_id:, purpose: "authentication")
          return Result.failure unless ceremony

          payload = RootRecord.transaction do
            root = RootRecord.lock.find_by(singleton_key: 1, status: "active")
            break nil unless root
            stored, verified = verify_assertion(root:, ceremony:, credential:)
            break nil unless stored

            raw_secret = SecureRandom.urlsafe_base64(32)
            raw_csrf = SecureRandom.urlsafe_base64(32)
            session = SessionRecord.create!(
              platform_root_identity_id: root.id,
              authenticated_credential_id: stored.id,
              secret_verifier_digest: digest(raw_secret),
              csrf_verifier_digest: digest(raw_csrf),
              authenticated_at: now,
              last_seen_at: now,
              idle_expires_at: now + idle_seconds,
              absolute_expires_at: now + absolute_seconds,
              client_label: client_label.to_s.first(120).presence,
              security_version: root.security_version
            )
            stored.update!(sign_count: verified.sign_count, last_used_at: now)
            ceremony.update!(outcome: "succeeded")
            append_event!(
              actor_type: "platform_root", actor_id: root.id, session_id: session.id,
              action: "platform.root.authentication.succeeded",
              target_type: "platform_root_session", target_id: session.id,
              outcome: "succeeded"
            )
            { root_identity_id: root.id, session_id: session.id }
          end
          unless payload
            mark_claimed_ceremony_failed(ceremony.id)
            return Result.failure
          end

          Result.success(
            payload.merge(
              cookie_value: "#{payload.fetch(:session_id)}.#{raw_secret}",
              csrf_token: raw_csrf
            )
          )
        end

        def authenticate_session(cookie_value:)
          session_id, secret = split_cookie(cookie_value)
          return Result.failure unless session_id && secret

          session = SessionRecord.includes(:platform_root_identity).find_by(id: session_id)
          return Result.failure unless active_session?(session, secret)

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

        def verify_csrf(context:, cookie_value:, token:)
          return Result.failure unless Application::Contracts::TrustedPlatformContext.trusted?(context)
          session_id, secret = split_cookie(cookie_value)
          return Result.failure unless session_id == context.session_id && secret

          session = SessionRecord.find_by(id: session_id)
          verified = active_session?(session, secret) && secure_digest_match?(session.csrf_verifier_digest, token)
          verified ? Result.success : Result.failure("invalid_csrf")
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

        def step_up_options(context:, action_code:, target_id: nil)
          return Result.failure unless Application::Contracts::TrustedPlatformContext.trusted?(context)
          return Result.failure unless valid_action_code?(action_code)
          root = RootRecord.find_by(id: context.root_identity_id, status: "active")
          return Result.failure unless root

          options = WebAuthn::Credential.options_for_get(
            allow: root.credentials.where(revoked_at: nil).pluck(:credential_id),
            user_verification: "required"
          )
          ceremony = CeremonyRecord.create!(
            platform_root_identity_id: root.id,
            session_id: context.session_id,
            purpose: "step_up",
            action_code: action_code,
            target_id: target_id.presence,
            challenge: options.challenge,
            policy_version: POLICY_VERSION,
            expires_at: now + ceremony_seconds
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json, target_id: target_id)
        end

        def step_up_verify(context:, ceremony_id:, credential:, target_id: nil)
          return Result.failure unless Application::Contracts::TrustedPlatformContext.trusted?(context)
          root = RootRecord.find_by(id: context.root_identity_id, status: "active")
          return Result.failure unless root
          ceremony = claim_ceremony(
            root_id: root.id, ceremony_id:, purpose: "step_up", session_id: context.session_id
          )
          return Result.failure unless ceremony

          payload = RootRecord.transaction do
            root = RootRecord.lock.find_by(id: context.root_identity_id, status: "active")
            break nil unless root
            break nil unless ceremony.target_id == target_id.presence
            stored, verified = verify_assertion(root:, ceremony:, credential:)
            break nil unless stored

            assurance = AssuranceRecord.create!(
              platform_root_identity_id: root.id,
              session_id: context.session_id,
              credential_id: stored.id,
              action_code: ceremony.action_code,
              target_id: ceremony.target_id,
              verified_at: now,
              expires_at: now + step_up_seconds,
              policy_version: POLICY_VERSION
            )
            stored.update!(sign_count: verified.sign_count, last_used_at: now)
            ceremony.update!(outcome: "succeeded")
            append_event!(
              actor_type: "platform_root", actor_id: root.id, session_id: context.session_id,
              action: "platform.root.step_up.succeeded",
              target_type: "platform_root_step_up_assurance", target_id: assurance.id,
              outcome: "succeeded", metadata: { action_code: ceremony.action_code }
            )
            { assurance_id: assurance.id, action_code: ceremony.action_code, expires_at: assurance.expires_at }
          end
          mark_claimed_ceremony_failed(ceremony.id) unless payload
          payload ? Result.success(payload) : Result.failure
        end

        def factor_options(context:)
          return Result.failure unless Application::Contracts::TrustedPlatformContext.trusted?(context)
          return Result.failure unless assurance_valid_value?(context:, action_code: "platform.root.factor.manage")

          root = RootRecord.find(context.root_identity_id)
          options = registration_options(root)
          ceremony = CeremonyRecord.create!(
            platform_root_identity_id: root.id,
            session_id: context.session_id,
            purpose: "factor_registration",
            action_code: "platform.root.factor.manage",
            challenge: options.challenge,
            policy_version: POLICY_VERSION,
            expires_at: now + ceremony_seconds
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def factor_verify(context:, ceremony_id:, credential:, nickname:, transports: [], authenticator_attachment: nil)
          return Result.failure unless Application::Contracts::TrustedPlatformContext.trusted?(context)
          root = RootRecord.find_by(id: context.root_identity_id, status: "active")
          return Result.failure unless root
          ceremony = claim_ceremony(
            root_id: root.id, ceremony_id:, purpose: "factor_registration", session_id: context.session_id
          )
          return Result.failure unless ceremony

          created = RootRecord.transaction do
            root = RootRecord.lock.find_by(id: context.root_identity_id, status: "active")
            break nil unless root
            verified = verify_registration(ceremony:, credential:)
            value = create_root_credential(
              root:, verified:, nickname:, transports:, authenticator_attachment:
            )
            ceremony.update!(outcome: "succeeded")
            append_event!(
              actor_type: "platform_root", actor_id: root.id, session_id: context.session_id,
              action: "platform.root.factor.added",
              target_type: "platform_root_webauthn_credential", target_id: value.id,
              outcome: "succeeded", metadata: { nickname: value.nickname }
            )
            value
          end
          mark_claimed_ceremony_failed(ceremony.id) unless created
          created ? Result.success(credential_id: created.id) : Result.failure
        end

        def factor_revoke(context:, credential_id:, reason:)
          return Result.failure unless Application::Contracts::TrustedPlatformContext.trusted?(context)
          return Result.failure("step_up_required") unless assurance_valid_value?(
            context:, action_code: "platform.root.factor.revoke", target_id: credential_id
          )

          revoked = RootRecord.transaction do
            root = RootRecord.lock.find_by(id: context.root_identity_id, status: "active")
            break nil unless root
            credential = root.credentials.lock.find_by(id: credential_id, revoked_at: nil)
            break nil unless credential

            remaining = root.credentials.where(revoked_at: nil).where.not(id: credential.id).map do |item|
              credential_policy_attributes(item)
            end
            break nil unless factor_policy.activation_allowed?(remaining)

            credential.update!(revoked_at: now, revocation_reason: normalized_reason(reason))
            root.update!(security_version: root.security_version + 1)
            invalidate_root_access!(root:, reason: "root_factor_revoked")
            CeremonyRecord.where(
              platform_root_identity_id: root.id,
              purpose: "factor_registration",
              consumed_at: nil
            ).update_all(consumed_at: now, outcome: "factor_revoked", updated_at: now)
            append_event!(
              actor_type: "platform_root", actor_id: root.id, session_id: context.session_id,
              action: "platform.root.factor.revoked",
              target_type: "platform_root_webauthn_credential", target_id: credential.id,
              outcome: "revoked", metadata: { reason: normalized_reason(reason) }
            )
            credential
          end
          revoked ? Result.success(credential_id: revoked.id, revoked_at: revoked.revoked_at) : Result.failure
        end

        def rotate_recovery_materials(context:, reason:)
          return Result.failure unless Application::Contracts::TrustedPlatformContext.trusted?(context)
          return Result.failure("step_up_required") unless assurance_valid_value?(
            context:, action_code: "platform.root.recovery_material.rotate"
          )

          materials = RootRecord.transaction do
            root = RootRecord.lock.find_by(id: context.root_identity_id, status: "active")
            break nil unless root
            break nil if open_recovery_request?(root)

            active_materials = RecoveryMaterialRecord.lock.where(
              platform_root_identity_id: root.id,
              status: "active"
            ).to_a
            active_material_count = active_materials.length
            break nil unless active_material_count == RECOVERY_CUSTODIAN_LABELS.length

            RecoveryMaterialRecord.where(id: active_materials.map(&:id)).update_all(
              status: "revoked", revoked_at: now, updated_at: now
            )
            replacement_materials = create_recovery_materials!(root)
            append_event!(
              actor_type: "platform_root", actor_id: root.id, session_id: context.session_id,
              action: "platform.root.recovery_material.rotated",
              target_type: "platform_root_identity", target_id: root.id,
              outcome: "succeeded",
              metadata: {
                reason: normalized_reason(reason, limit: 500),
                custodian_labels: RECOVERY_CUSTODIAN_LABELS,
                prior_materials_revoked: active_material_count
              }
            )
            replacement_materials
          end

          materials ? Result.success(recovery_materials: materials) : Result.failure
        end

        def initiate_recovery(recovery_code:, reason:)
          request = RootRecord.transaction do
            root = RootRecord.lock.find_by(singleton_key: 1, status: "active")
            break nil unless root
            material = recovery_material_for_code(root:, recovery_code:, lock: true)
            unless material
              append_recovery_denial!(root:, action: "platform.root.recovery.initiation_denied")
              break nil
            end
            break nil if open_recovery_request?(root)

            value = RecoveryRequestRecord.create!(
              platform_root_identity_id: root.id,
              recovery_material_id: material.id,
              status: "pending",
              reason: normalized_reason(reason, limit: 500),
              available_at: now + recovery_delay_seconds
            )
            root.update!(
              status: "recovery_locked",
              recovery_locked_at: now,
              security_version: root.security_version + 1
            )
            invalidate_root_access!(root:, reason: "root_recovery_initiated")
            append_event!(
              actor_type: "system", action: "platform.root.recovery.initiated",
              target_type: "platform_root_recovery_request", target_id: value.id,
              outcome: "requested",
              metadata: {
                initiating_custodian: material.custodian_label,
                available_at: value.available_at.iso8601,
                expires_at: recovery_request_expires_at(value).iso8601,
                sessions_invalidated: true
              }
            )
            value
          end
          request ? Result.success(recovery_request_payload(request)) : Result.failure
        end

        def approve_recovery(request_id:, recovery_code:)
          approval = RecoveryRequestRecord.transaction do
            request = locked_recovery_request(request_id, statuses: %w[pending approved])
            break nil unless request && recovery_request_unexpired?(request)
            root = RootRecord.lock.find_by(id: request.platform_root_identity_id, status: "recovery_locked")
            break nil unless root
            material = recovery_material_for_code(root:, recovery_code:, lock: true)
            if !material || material.id == request.recovery_material_id
              append_recovery_denial!(
                root:, action: "platform.root.recovery.approval_denied", request_id: request.id
              )
              break nil
            end
            break nil if request.approvals.where(custodian_label: material.custodian_label).exists?

            value = RecoveryApprovalRecord.create!(
              recovery_request_id: request.id,
              custodian_label: material.custodian_label,
              decision: "approve",
              approval_reference_digest: recovery_approval_digest(request:, material:, decision: "approve"),
              decided_at: now
            )
            request.update!(status: "approved")
            append_event!(
              actor_type: "system", action: "platform.root.recovery.approved",
              target_type: "platform_root_recovery_request", target_id: request.id,
              outcome: "approved", metadata: { approving_custodian: material.custodian_label }
            )
            value
          end
          approval ? Result.success(approved: true, decided_at: approval.decided_at) : Result.failure
        end

        def authorize_recovery(request_id:, initiating_code:, approving_code:)
          raw_token = nil
          request = RecoveryRequestRecord.transaction do
            value = locked_recovery_request(request_id, statuses: [ "approved" ])
            break nil unless value && recovery_request_unexpired?(value) && value.available_at <= now
            root = RootRecord.lock.find_by(id: value.platform_root_identity_id, status: "recovery_locked")
            break nil unless root
            initiating_material = recovery_material_for_code(root:, recovery_code: initiating_code, lock: true)
            approving_material = recovery_material_for_code(root:, recovery_code: approving_code, lock: true)
            break nil unless initiating_material&.id == value.recovery_material_id
            break nil unless approving_material && approving_material.id != initiating_material.id
            break nil unless valid_recovery_approval?(
              request: value, material: approving_material, decision: "approve"
            )

            raw_token = SecureRandom.urlsafe_base64(32)
            value.update!(
              status: "ready",
              enrollment_token_digest: digest(raw_token),
              enrollment_token_expires_at: now + recovery_enrollment_seconds
            )
            append_event!(
              actor_type: "system", action: "platform.root.recovery.enrollment_authorized",
              target_type: "platform_root_recovery_request", target_id: value.id,
              outcome: "approved",
              metadata: { enrollment_expires_at: value.enrollment_token_expires_at.iso8601 }
            )
            value
          end
          return Result.failure unless request

          Result.success(
            recovery_request_id: request.id,
            enrollment_token: raw_token,
            expires_at: request.enrollment_token_expires_at
          )
        end

        def cancel_recovery(request_id:, initiating_code:, approving_code:, reason:)
          request = RecoveryRequestRecord.transaction do
            value = locked_recovery_request(request_id, statuses: %w[pending approved ready])
            break nil unless value
            root = RootRecord.lock.find_by(id: value.platform_root_identity_id, status: "recovery_locked")
            break nil unless root
            initiating_material = recovery_material_for_code(root:, recovery_code: initiating_code, lock: true)
            approving_material = recovery_material_for_code(root:, recovery_code: approving_code, lock: true)
            break nil unless initiating_material&.id == value.recovery_material_id
            break nil unless approving_material && approving_material.id != initiating_material.id

            root.credentials.where(recovery_request_id: value.id, revoked_at: nil).update_all(
              revoked_at: now, revocation_reason: "recovery_cancelled", updated_at: now
            )
            invalidate_recovery_ceremonies!(root:, request: value, outcome: "cancelled")
            value.update!(
              status: "cancelled",
              cancelled_at: now,
              enrollment_token_digest: nil,
              enrollment_token_expires_at: nil
            )
            root.update!(
              status: "active",
              recovery_locked_at: nil,
              security_version: root.security_version + 1
            )
            append_event!(
              actor_type: "system", action: "platform.root.recovery.cancelled",
              target_type: "platform_root_recovery_request", target_id: value.id,
              outcome: "denied", metadata: { reason: normalized_reason(reason, limit: 500) }
            )
            value
          end
          request ? Result.success(cancelled: true, restored: true) : Result.failure
        end

        def recovery_options(token:)
          request = recovery_request_for_token(token)
          return Result.failure unless request

          root = request.platform_root_identity
          options = registration_options(root)
          ceremony = CeremonyRecord.create!(
            platform_root_identity_id: root.id,
            purpose: "recovery_registration",
            action_code: request.id,
            challenge: options.challenge,
            policy_version: POLICY_VERSION,
            expires_at: now + ceremony_seconds
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def recovery_verify(token:, ceremony_id:, credential:, nickname:, transports: [],
          authenticator_attachment: nil)
          rotated_materials = nil
          request = recovery_request_for_token(token)
          return Result.failure unless request
          ceremony = claim_ceremony(
            root_id: request.platform_root_identity_id,
            ceremony_id:,
            purpose: "recovery_registration",
            action_code: request.id
          )
          return Result.failure unless ceremony

          payload = RecoveryRequestRecord.transaction do
            request = recovery_request_for_token(token, lock: true)
            break nil unless request
            root = RootRecord.lock.find_by(id: request.platform_root_identity_id, status: "recovery_locked")
            break nil unless root
            verified = verify_registration(ceremony:, credential:)
            created = create_root_credential(
              root:, verified:, nickname:, transports:, authenticator_attachment:,
              recovery_request_id: request.id
            )
            ceremony.update!(outcome: "succeeded")

            recovery_credentials = root.credentials.where(
              recovery_request_id: request.id, revoked_at: nil
            ).map { |item| credential_policy_attributes(item) }
            activated = factor_policy.activation_allowed?(recovery_credentials)
            if activated
              root.credentials.where(revoked_at: nil)
                .where("recovery_request_id IS DISTINCT FROM ?", request.id).update_all(
                revoked_at: now, revocation_reason: "replaced_by_root_recovery", updated_at: now
              )
              invalidate_root_access!(root:, reason: "root_recovery_completed")
              RecoveryMaterialRecord.where(platform_root_identity_id: root.id, status: "active").update_all(
                status: "consumed", consumed_at: now, updated_at: now
              )
              request.update!(
                status: "completed", completed_at: now,
                enrollment_token_digest: nil, enrollment_token_expires_at: nil
              )
              root.update!(
                status: "active", recovery_locked_at: nil,
                security_version: root.security_version + 1
              )
              rotated_materials = create_recovery_materials!(root)
            end
            append_event!(
              actor_type: "system", action: "platform.root.recovery.factor_registered",
              target_type: "platform_root_webauthn_credential", target_id: created.id,
              outcome: "succeeded",
              metadata: {
                recovery_request_id: request.id,
                activated:,
                recovery_factor_count: recovery_credentials.length,
                old_factors_revoked: activated,
                sessions_invalidated: activated
              }
            )
            {
              activated:,
              factor_count: recovery_credentials.length,
              credential_id: created.id
            }
          end
          unless payload
            mark_claimed_ceremony_failed(ceremony.id)
            return Result.failure
          end

          payload[:recovery_materials] = rotated_materials if rotated_materials
          Result.success(payload)
        end

        def assurance_valid(context:, action_code:, target_id: nil)
          assurance_valid_value?(context:, action_code:, target_id:) ? Result.success : Result.failure("step_up_required")
        end

        private

        attr_reader :audit_log, :clock, :factor_policy

        def now
          clock.call.utc
        end

        def idle_seconds
          Rails.configuration.x.platform_auth.session_idle_seconds
        end

        def absolute_seconds
          Rails.configuration.x.platform_auth.session_absolute_seconds
        end

        def ceremony_seconds
          Rails.configuration.x.platform_auth.ceremony_seconds
        end

        def step_up_seconds
          Rails.configuration.x.platform_auth.step_up_seconds
        end

        def root_for_bootstrap(token, lock: false)
          scope = lock ? RootRecord.lock : RootRecord
          root = scope.find_by(singleton_key: 1, status: "pending_bootstrap")
          return unless root&.bootstrap_expires_at&.future?
          return unless secure_digest_match?(root.bootstrap_token_digest, token)

          root
        end

        def registration_options(root)
          WebAuthn::Credential.options_for_create(
            user: {
              id: root.webauthn_user_handle,
              name: root.email,
              display_name: root.display_name
            },
            exclude: root.credentials.pluck(:credential_id),
            authenticator_selection: {
              resident_key: "required",
              user_verification: "required"
            }
          )
        end

        def verify_registration(ceremony:, credential:)
          verified = WebAuthn::Credential.from_create(credential)
          verified.verify(ceremony.challenge, user_verification: true)
          verified
        end

        def create_root_credential(root:, verified:, nickname:, transports:, authenticator_attachment:,
          recovery_request_id: nil)
          CredentialRecord.create!(
            platform_root_identity_id: root.id,
            recovery_request_id:,
            credential_id: verified.id,
            public_key: verified.public_key,
            sign_count: verified.sign_count,
            nickname: nickname.to_s.strip.first(120).presence || "Security key",
            authenticator_attachment: authenticator_attachment.to_s.presence,
            transports: Array(transports).map(&:to_s).uniq,
            backup_eligible: verified.backup_eligible? == true,
            backed_up: verified.backed_up? == true
          )
        end

        def verify_assertion(root:, ceremony:, credential:)
          verified = WebAuthn::Credential.from_get(credential)
          stored = root.credentials.lock.find_by(credential_id: verified.id, revoked_at: nil)
          return [ nil, nil ] unless stored

          verified.verify(
            ceremony.challenge,
            public_key: stored.public_key,
            sign_count: stored.sign_count,
            user_verification: true
          )
          [ stored, verified ]
        end

        def claim_ceremony(root_id:, ceremony_id:, purpose:, session_id: nil, action_code: nil)
          attributes = {
            id: ceremony_id,
            platform_root_identity_id: root_id,
            purpose:,
            session_id:,
            consumed_at: nil,
            expires_at: now..
          }
          attributes[:action_code] = action_code if action_code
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

        def assurance_valid_value?(context:, action_code:, target_id: nil)
          return false unless Application::Contracts::TrustedPlatformContext.trusted?(context)
          return false unless valid_action_code?(action_code)

          AssuranceRecord.where(
            platform_root_identity_id: context.root_identity_id,
            session_id: context.session_id,
            action_code:,
            target_id: target_id.presence,
            invalidated_at: nil,
            expires_at: now..
          ).exists?
        end

        def valid_action_code?(value)
          value.to_s.match?(/\A[a-z][a-z0-9_.:-]{2,119}\z/)
        end

        def credential_policy_attributes(credential)
          {
            revoked: credential.revoked_at.present?,
            authenticator_attachment: credential.authenticator_attachment,
            backup_eligible: credential.backup_eligible
          }
        end

        def create_recovery_materials!(root)
          RECOVERY_CUSTODIAN_LABELS.map do |custodian_label|
            raw_code = SecureRandom.urlsafe_base64(32)
            RecoveryMaterialRecord.create!(
              platform_root_identity_id: root.id,
              code_digest: digest(raw_code),
              custodian_label:,
              status: "active"
            )
            { custodian_label:, recovery_code: raw_code }
          end
        end

        def recovery_material_for_code(root:, recovery_code:, lock: false)
          return if recovery_code.to_s.empty?

          scope = RecoveryMaterialRecord.where(
            platform_root_identity_id: root.id,
            code_digest: digest(recovery_code),
            status: "active"
          )
          scope = scope.lock if lock
          scope.first
        end

        def open_recovery_request?(root)
          RecoveryRequestRecord.where(
            platform_root_identity_id: root.id,
            status: %w[pending approved ready]
          ).exists?
        end

        def locked_recovery_request(request_id, statuses:)
          RecoveryRequestRecord.lock.find_by(id: request_id, status: statuses)
        end

        def recovery_request_payload(request)
          {
            recovery_request_id: request.id,
            status: request.status,
            available_at: request.available_at,
            expires_at: recovery_request_expires_at(request)
          }
        end

        def recovery_request_expires_at(request)
          request.created_at + recovery_request_seconds
        end

        def recovery_request_unexpired?(request)
          recovery_request_expires_at(request) > now
        end

        def recovery_request_for_token(token, lock: false)
          return if token.to_s.empty?

          scope = RecoveryRequestRecord.includes(:platform_root_identity)
          scope = scope.lock if lock
          request = scope.find_by(status: "ready", enrollment_token_digest: digest(token))
          return unless request&.enrollment_token_expires_at&.>(now)
          return unless recovery_request_unexpired?(request)
          return unless request.platform_root_identity.status == "recovery_locked"

          request
        end

        def recovery_approval_digest(request:, material:, decision:)
          digest([ POLICY_VERSION, request.id, material.code_digest, decision ].join(":"))
        end

        def valid_recovery_approval?(request:, material:, decision:)
          request.approvals.where(
            custodian_label: material.custodian_label,
            decision:,
            approval_reference_digest: recovery_approval_digest(request:, material:, decision:)
          ).exists?
        end

        def invalidate_root_access!(root:, reason:)
          root.authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: now, revocation_reason: reason, updated_at: now
          )
          AssuranceRecord.where(platform_root_identity_id: root.id, invalidated_at: nil).update_all(
            invalidated_at: now, updated_at: now
          )
          CeremonyRecord.where(platform_root_identity_id: root.id, consumed_at: nil).update_all(
            consumed_at: now, outcome: "invalidated", updated_at: now
          )
        end

        def invalidate_recovery_ceremonies!(root:, request:, outcome:)
          CeremonyRecord.where(
            platform_root_identity_id: root.id,
            purpose: "recovery_registration",
            action_code: request.id,
            consumed_at: nil
          ).update_all(consumed_at: now, outcome:, updated_at: now)
        end

        def append_recovery_denial!(root:, action:, request_id: nil)
          append_event!(
            actor_type: "anonymous", action:,
            target_type: request_id ? "platform_root_recovery_request" : "platform_root_identity",
            target_id: request_id || root.id,
            outcome: "denied", metadata: { proof_accepted: false }
          )
        end

        def normalized_reason(value, limit: 160)
          value.to_s.strip.first(limit).presence || "No reason supplied"
        end

        def recovery_delay_seconds
          Integer(Rails.configuration.x.platform_auth.recovery_delay_seconds)
        end

        def recovery_request_seconds
          Integer(Rails.configuration.x.platform_auth.recovery_request_seconds)
        end

        def recovery_enrollment_seconds
          Integer(Rails.configuration.x.platform_auth.recovery_enrollment_seconds)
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
