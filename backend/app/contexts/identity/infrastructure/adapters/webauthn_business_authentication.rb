require "securerandom"

module Identity
  module Infrastructure
    module Adapters
      class WebauthnBusinessAuthentication
        include Security::SecretVerifier

        Result = Application::Contracts::PrivilegedAuthenticationResult
        AccountRecord = Persistence::BusinessWebauthnAccountRecord
        CredentialRecord = Persistence::BusinessWebauthnCredentialRecord
        CeremonyRecord = Persistence::BusinessWebauthnCeremonyRecord
        AssuranceRecord = Persistence::BusinessActionAssuranceRecord
        EventRecord = Persistence::BusinessAuthenticationEventRecord
        UserRecord = Persistence::UserRecord
        SessionRecord = Persistence::AuthenticationSessionRecord
        RoleRecord = Persistence::RoleAssignmentRecord
        SessionMfaRecord = Persistence::SessionMfaAssuranceRecord
        Intent = Application::Contracts::BusinessActionIntent
        Capability = Domain::ValueObjects::PosCapability
        Policy = Domain::Policies::PosCapabilityPolicy
        SESSION_ACTION_CODE = Application::Contracts::SessionMfaAssuranceEvidence::SESSION_ACTION_CODE
        POLICY_VERSION = "business-webauthn-step-up-v1".freeze

        def initialize(branch_eligibility:, clock: -> { Time.now.utc }, policy: Policy.new)
          unless branch_eligibility.is_a?(Application::Ports::BusinessAuthenticationBranchEligibility)
            raise ArgumentError, "branch eligibility port is required"
          end

          @branch_eligibility = branch_eligibility
          @clock = clock
          @policy = policy
        end

        def call(operation:, input:)
          public_send(operation, **input)
        rescue WebAuthn::Error, ActiveRecord::ActiveRecordError, ArgumentError, KeyError, TypeError
          mark_claimed_ceremony_failed(input[:ceremony_id])
          Result.failure
        end

        def registration_options(context:, branch_id:)
          user, role = current_user_and_role(context:, branch_id:)
          return Result.failure unless user && role
          return Result.failure unless initial_registration_allowed?(user:, context:, role:, branch_id:)

          account = AccountRecord.find_or_create_by!(user_id: user.id) do |record|
            record.user_handle = WebAuthn.generate_user_handle
          end
          options = WebAuthn::Credential.options_for_create(
            user: { id: account.user_handle, name: "#{user.organization_id}:#{user.username}" },
            exclude: CredentialRecord.where(user_id: user.id, revoked_at: nil).pluck(:credential_id),
            authenticator_selection: { resident_key: "discouraged", user_verification: "required" }
          )
          ceremony = create_ceremony(
            user:, context:, branch_id:, purpose: "registration", challenge: options.challenge
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def registration_verify(context:, branch_id:, ceremony_id:, credential:, nickname:,
          transports: [], authenticator_attachment: nil)
          user, role = current_user_and_role(context:, branch_id:)
          return Result.failure unless user && role
          ceremony = claim_ceremony(
            user_id: user.id, ceremony_id:, purpose: "registration",
            session_id: context.session_id, branch_id:
          )
          return Result.failure unless ceremony

          created = UserRecord.transaction do
            locked_user = UserRecord.lock.find_by(id: user.id, status: "active")
            break nil unless locked_user
            verified = WebAuthn::Credential.from_create(credential)
            verified.verify(ceremony.challenge, user_verification: true)
            record = CredentialRecord.create!(
              user_id: locked_user.id,
              credential_id: verified.id,
              public_key: verified.public_key,
              sign_count: verified.sign_count,
              nickname: normalized_nickname(nickname),
              authenticator_attachment: authenticator_attachment.to_s.presence,
              transports: normalized_transports(transports),
              backup_eligible: verified.backup_eligible? == true,
              backed_up: verified.backed_up? == true
            )
            issue_session_assurance!(
              user: locked_user, session_id: context.session_id, role:, branch_id:
            )
            ceremony.update!(outcome: "succeeded")
            append_event!(
              user: locked_user, session_id: context.session_id, branch_id:,
              action: "identity.business.webauthn.registered",
              target_type: "business_webauthn_credential", target_reference: record.id,
              metadata: { "policy_version" => POLICY_VERSION }
            )
            record
          end
          mark_claimed_ceremony_failed(ceremony.id) unless created
          created ? Result.success(credential_id: created.id) : Result.failure
        end

        def authentication_options(organization_id:, username:, branch_id:)
          user = authentication_user_scope.where(organization_id:, status: "active")
            .where("lower(username) = ?", username.to_s.strip.downcase).first
          return Result.failure unless user
          role = effective_role(user:, branch_id:)
          return Result.failure unless role
          credential_ids = CredentialRecord.where(user_id: user.id, revoked_at: nil).pluck(:credential_id)
          return Result.failure if credential_ids.empty?

          options = WebAuthn::Credential.options_for_get(
            allow: credential_ids,
            user_verification: "required"
          )
          created_at = now
          ceremony = CeremonyRecord.create!(
            user_id: user.id,
            organization_id: user.organization_id,
            branch_id:,
            purpose: "authentication",
            challenge: options.challenge,
            expires_at: created_at + ceremony_seconds,
            created_at:,
            updated_at: created_at
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def authentication_verify(ceremony_id:, credential:)
          ceremony = claim_ceremony(ceremony_id:, purpose: "authentication")
          return Result.failure unless ceremony

          raw = UserRecord.transaction do
            user = authentication_user_scope.lock.find_by(id: ceremony.user_id, status: "active")
            break nil unless user
            role = effective_role(user:, branch_id: ceremony.branch_id)
            break nil unless role
            stored, assertion = verify_assertion(user:, ceremony:, credential:)
            break nil unless stored

            session = issue_webauthn_session(user.id)
            break nil unless session
            update_credential!(stored, assertion)
            issue_session_assurance!(
              user:, session_id: session.fetch("session_id"), role:,
              branch_id: ceremony.branch_id,
              absolute_expires_at: session.fetch("absolute_expires_at")
            )
            ceremony.update!(outcome: "succeeded")
            append_event!(
              user:, session_id: session.fetch("session_id"), branch_id: ceremony.branch_id,
              action: "identity.business.webauthn.authentication_succeeded",
              target_type: "authentication_session",
              target_reference: session.fetch("session_id"),
              metadata: { "credential_id" => stored.id, "policy_version" => POLICY_VERSION }
            )
            session
          end
          mark_claimed_ceremony_failed(ceremony.id) unless raw
          return Result.failure unless raw

          Result.success(
            user_id: raw.fetch("user_id"),
            organization_id: raw.fetch("organization_id"),
            session_id: raw.fetch("session_id"),
            cookie_value: "#{raw.fetch('session_id')}.#{raw.fetch('session_secret')}",
            csrf_token: raw.fetch("csrf_token")
          )
        end

        def session_options(context:, branch_id:)
          user, role = current_user_and_role(context:, branch_id:)
          return Result.failure unless user && role

          options = assertion_options(user)
          return Result.failure unless options
          ceremony = create_ceremony(
            user:, context:, branch_id:, purpose: "session_mfa", challenge: options.challenge
          )
          Result.success(ceremony_id: ceremony.id, public_key: options.as_json)
        end

        def session_verify(context:, branch_id:, ceremony_id:, credential:)
          user, role = current_user_and_role(context:, branch_id:)
          return Result.failure unless user && role
          ceremony = claim_ceremony(
            user_id: user.id, ceremony_id:, purpose: "session_mfa",
            session_id: context.session_id, branch_id:
          )
          return Result.failure unless ceremony

          verified = UserRecord.transaction do
            locked_user = UserRecord.lock.find_by(id: user.id, status: "active")
            break nil unless locked_user
            stored, assertion = verify_assertion(user: locked_user, ceremony:, credential:)
            break nil unless stored
            update_credential!(stored, assertion)
            assurance = issue_session_assurance!(
              user: locked_user, session_id: context.session_id, role:, branch_id:
            )
            ceremony.update!(outcome: "succeeded")
            append_event!(
              user: locked_user, session_id: context.session_id, branch_id:,
              action: "identity.business.session_mfa.succeeded",
              target_type: "session_mfa_assurance", target_reference: assurance.id,
              metadata: { "credential_id" => stored.id, "policy_version" => POLICY_VERSION }
            )
            assurance
          end
          mark_claimed_ceremony_failed(ceremony.id) unless verified
          verified ? Result.success(assurance_id: verified.id, expires_at: verified.expires_at) : Result.failure
        end

        def action_options(context:, branch_id:, action_code:, intent:)
          user, role = current_user_and_role(context:, branch_id:)
          capability = Capability.resolve(action_code)
          return Result.failure unless user && role && policy.sensitive_capability?(capability)
          return Result.failure unless intent.is_a?(Intent)
          return Result.failure unless session_assurance_valid?(
            user:, session_id: context.session_id, role:, branch_id:
          )

          options = assertion_options(user)
          return Result.failure unless options
          ceremony = create_ceremony(
            user:, context:, branch_id:, purpose: "action_step_up", challenge: options.challenge,
            action_code:, intent:
          )
          Result.success(
            ceremony_id: ceremony.id,
            intent_digest: intent.digest,
            public_key: options.as_json
          )
        end

        def action_verify(context:, branch_id:, ceremony_id:, credential:, action_code:, intent:)
          user, role = current_user_and_role(context:, branch_id:)
          capability = Capability.resolve(action_code)
          return Result.failure unless user && role && policy.sensitive_capability?(capability)
          return Result.failure unless intent.is_a?(Intent)
          ceremony = claim_ceremony(
            user_id: user.id, ceremony_id:, purpose: "action_step_up",
            session_id: context.session_id, branch_id:
          )
          return Result.failure unless ceremony_matches_intent?(ceremony, action_code:, intent:)

          assurance = UserRecord.transaction do
            locked_user = UserRecord.lock.find_by(id: user.id, status: "active")
            break nil unless locked_user
            break nil unless session_assurance_valid?(
              user: locked_user, session_id: context.session_id, role:, branch_id:
            )
            stored, assertion = verify_assertion(user: locked_user, ceremony:, credential:)
            break nil unless stored
            update_credential!(stored, assertion)
            verified_at = now
            record = AssuranceRecord.create!(
              ceremony_id: ceremony.id,
              credential_id: stored.id,
              user_id: locked_user.id,
              session_id: context.session_id,
              organization_id: locked_user.organization_id,
              branch_id:,
              action_code:,
              resource_type: intent.resource_type,
              resource_reference: intent.resource_reference,
              approval_decision: intent.approval_decision,
              intent_digest: intent.digest,
              verified_at:,
              expires_at: verified_at + action_assurance_seconds
            )
            ceremony.update!(outcome: "succeeded")
            append_event!(
              user: locked_user, session_id: context.session_id, branch_id:,
              action: "identity.business.action_step_up.succeeded",
              target_type: "business_action_assurance", target_reference: record.id,
              metadata: {
                "action_code" => action_code,
                "resource_type" => intent.resource_type,
                "resource_reference" => intent.resource_reference,
                "approval_decision" => intent.approval_decision,
                "intent_digest" => intent.digest,
                "credential_id" => stored.id,
                "policy_version" => POLICY_VERSION
              }
            )
            record
          end
          mark_claimed_ceremony_failed(ceremony.id) unless assurance
          assurance ? Result.success(assurance_id: assurance.id, expires_at: assurance.expires_at) : Result.failure
        end

        private

        attr_reader :branch_eligibility, :clock, :policy

        def now = clock.call.to_time.utc
        def ceremony_seconds = Rails.configuration.x.platform_auth.ceremony_seconds
        def action_assurance_seconds = [ Rails.configuration.x.platform_auth.step_up_seconds, 120 ].min

        def current_user_and_role(context:, branch_id:)
          return [ nil, nil ] unless Application::Contracts::TrustedAuthorizationContext.trusted?(context)
          return [ nil, nil ] unless valid_uuid?(branch_id)
          user = authentication_user_scope.find_by(
            id: context.user_id, organization_id: context.organization_id, status: "active"
          )
          return [ nil, nil ] unless user
          session = SessionRecord.find_by(
            id: context.session_id, user_id: user.id, revoked_at: nil
          )
          return [ nil, nil ] unless session && session.idle_expires_at > now && session.absolute_expires_at > now

          [ user, effective_role(user:, branch_id:) ]
        end

        def effective_role(user:, branch_id:)
          return unless valid_uuid?(branch_id)
          return unless branch_eligibility.active?(
            branch_id: branch_id,
            organization_id: user.organization_id
          )
          moment = now
          RoleRecord.where(user_id: user.id, organization_id: user.organization_id, terminated_at: nil)
            .where("effective_from <= ? AND (effective_until IS NULL OR effective_until > ?)", moment, moment)
            .where("(role_code = 'owner' AND branch_id IS NULL) OR " \
              "(role_code IN ('branch_manager', 'staff') AND branch_id = ?)", branch_id)
            .order(Arel.sql("CASE role_code WHEN 'owner' THEN 0 WHEN 'branch_manager' THEN 1 ELSE 2 END"))
            .first
        end

        def initial_registration_allowed?(user:, context:, role:, branch_id:)
          if CredentialRecord.where(user_id: user.id, revoked_at: nil).exists?
            return session_assurance_valid?(user:, session_id: context.session_id, role:, branch_id:)
          end

          session = SessionRecord.find_by(id: context.session_id, user_id: user.id, revoked_at: nil)
          session && session.authenticated_at >= now - 10.minutes
        end

        def session_assurance_valid?(user:, session_id:, role:, branch_id:)
          scope = role.role_code == "owner" ? { branch_id: nil } : { branch_id: }
          SessionMfaRecord.where(
            user_id: user.id,
            session_id:,
            organization_id: user.organization_id,
            action_code: SESSION_ACTION_CODE,
            invalidated_at: nil,
            **scope
          ).where("verified_at <= ? AND expires_at > ?", now, now).exists?
        end

        def assertion_options(user)
          credential_ids = CredentialRecord.where(user_id: user.id, revoked_at: nil).pluck(:credential_id)
          return if credential_ids.empty?

          WebAuthn::Credential.options_for_get(allow: credential_ids, user_verification: "required")
        end

        def create_ceremony(user:, context:, branch_id:, purpose:, challenge:, action_code: nil, intent: nil)
          created_at = now
          CeremonyRecord.create!(
            user_id: user.id,
            session_id: context.session_id,
            organization_id: user.organization_id,
            branch_id:,
            purpose:,
            action_code:,
            resource_type: intent&.resource_type,
            resource_reference: intent&.resource_reference,
            approval_decision: intent&.approval_decision,
            intent_digest: intent&.digest,
            challenge:,
            expires_at: created_at + ceremony_seconds,
            created_at:,
            updated_at: created_at
          )
        end

        def claim_ceremony(ceremony_id:, purpose:, user_id: nil, session_id: nil, branch_id: nil)
          attributes = {
            id: ceremony_id,
            purpose:,
            consumed_at: nil,
            expires_at: now..
          }
          attributes[:user_id] = user_id if user_id
          attributes[:session_id] = session_id if session_id
          attributes[:branch_id] = branch_id if branch_id
          claimed_at = now
          updated = CeremonyRecord.where(attributes).update_all(
            consumed_at: claimed_at,
            verification_started_at: claimed_at,
            outcome: "attempted",
            updated_at: claimed_at
          )
          updated == 1 ? CeremonyRecord.find_by(id: ceremony_id) : nil
        end

        def ceremony_matches_intent?(ceremony, action_code:, intent:)
          ceremony && ceremony.action_code == action_code &&
            intent.matches?(
              resource_type: ceremony.resource_type,
              resource_reference: ceremony.resource_reference,
              approval_decision: ceremony.approval_decision,
              intent_digest: ceremony.intent_digest
            )
        end

        def verify_assertion(user:, ceremony:, credential:)
          assertion = WebAuthn::Credential.from_get(credential)
          stored = CredentialRecord.lock.find_by(
            user_id: user.id, credential_id: assertion.id, revoked_at: nil
          )
          return [ nil, nil ] unless stored
          assertion.verify(
            ceremony.challenge,
            public_key: stored.public_key,
            sign_count: stored.sign_count,
            user_verification: true
          )
          [ stored, assertion ]
        end

        def update_credential!(stored, assertion)
          stored.update!(
            sign_count: assertion.sign_count,
            backed_up: assertion.backed_up? == true,
            last_used_at: now
          )
        end

        def issue_session_assurance!(user:, session_id:, role:, branch_id:, absolute_expires_at: nil)
          verified_at = now
          session_expires_at = absolute_expires_at&.to_time || SessionRecord.find(session_id).absolute_expires_at
          SessionMfaRecord.create!(
            session_id:,
            user_id: user.id,
            organization_id: user.organization_id,
            branch_id: role.role_code == "owner" ? nil : branch_id,
            action_code: SESSION_ACTION_CODE,
            factor_class: "webauthn",
            verified_at:,
            expires_at: [ verified_at + 30.minutes, session_expires_at ].min
          )
        end

        def authentication_user_scope
          UserRecord.select(:id, :organization_id, :username, :status)
        end

        def issue_webauthn_session(user_id)
          ApplicationRecord.connection.exec_query(
            "SELECT * FROM public.identity_issue_webauthn_session($1::uuid)",
            "Identity WebAuthn session",
            [ ActiveRecord::Relation::QueryAttribute.new("user_id", user_id, ActiveRecord::Type::String.new) ]
          ).first
        end

        def append_event!(user:, session_id:, branch_id:, action:, target_type:,
          target_reference:, metadata: {})
          timestamp = now
          EventRecord.create!(
            user_id: user.id,
            session_id:,
            organization_id: user.organization_id,
            branch_id:,
            action:,
            target_type:,
            target_reference:,
            outcome: "succeeded",
            metadata:,
            occurred_at: timestamp,
            created_at: timestamp
          )
        end

        def mark_claimed_ceremony_failed(ceremony_id)
          return if ceremony_id.to_s.empty?

          CeremonyRecord.where(id: ceremony_id, outcome: "attempted").update_all(
            outcome: "failed", updated_at: now
          )
        rescue ActiveRecord::ActiveRecordError
          nil
        end

        def normalized_nickname(value)
          value.to_s.strip.first(120).presence || "Passkey"
        end

        def normalized_transports(value)
          Array(value).map(&:to_s).select { |item| item.match?(/\A[a-z-]{1,32}\z/) }.uniq.first(8)
        end

        def valid_uuid?(value)
          Application::Contracts::SafeFailureReference.valid_value?(value)
        end
      end
    end
  end
end
