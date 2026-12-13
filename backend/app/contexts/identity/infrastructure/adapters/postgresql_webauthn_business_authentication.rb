require "json"
require "securerandom"

module Identity
  module Infrastructure
    module Adapters
      class PostgresqlWebauthnBusinessAuthentication
        Result = Application::Contracts::PrivilegedAuthenticationResult
        Intent = Application::Contracts::BusinessActionIntent
        Capability = Domain::ValueObjects::PosCapability
        Policy = Domain::Policies::PosCapabilityPolicy

        def initialize(clock: -> { Time.now.utc }, policy: Policy.new,
          connection_class: ApplicationRecord)
          @clock = clock
          @policy = policy
          @connection_class = connection_class
        end

        def call(operation:, input:)
          public_send(operation, **input)
        rescue WebAuthn::Error, PG::Error, ActiveRecord::ActiveRecordError,
          ArgumentError, KeyError, TypeError, JSON::ParserError
          mark_failed(input[:ceremony_id])
          Result.failure
        end

        def registration_options(context:, branch_id:)
          return Result.failure unless trusted_context?(context)

          row = authenticated_context(
            context:, branch_id:, mode: "registration",
            new_user_handle: WebAuthn.generate_user_handle
          )
          return Result.failure unless row

          options = WebAuthn::Credential.options_for_create(
            user: {
              id: row.fetch("user_handle"),
              name: "#{row.fetch('organization_id')}:#{row.fetch('username')}"
            },
            exclude: credential_ids(row),
            authenticator_selection: {
              resident_key: "discouraged",
              user_verification: "required"
            }
          )
          ceremony_id = create_ceremony(
            row:, context:, branch_id:, purpose: "registration",
            challenge: options.challenge
          )
          ceremony_id ? Result.success(ceremony_id:, public_key: options.as_json) : Result.failure
        end

        def registration_verify(context:, branch_id:, ceremony_id:, credential:, nickname:,
          transports: [], authenticator_attachment: nil)
          return Result.failure unless trusted_context?(context)

          ceremony = claim_ceremony(
            ceremony_id:, purpose: "registration", context:, branch_id:
          )
          return Result.failure unless ceremony

          verified = WebAuthn::Credential.from_create(credential)
          verified.verify(ceremony.fetch("challenge"), user_verification: true)
          row = complete(
            ceremony_id:,
            operation: "registration",
            credential_record_id: SecureRandom.uuid,
            external_credential_id: verified.id,
            public_key: verified.public_key,
            sign_count: verified.sign_count,
            nickname: normalized_nickname(nickname),
            authenticator_attachment: authenticator_attachment.to_s.presence,
            transports: normalized_transports(transports),
            backup_eligible: verified.backup_eligible? == true,
            backed_up: verified.backed_up? == true
          )
          row ? Result.success(credential_id: row.fetch("credential_record_id")) : Result.failure
        end

        def authentication_options(organization_id:, username:, branch_id:)
          row = first_row(<<~SQL, [ organization_id, username, branch_id ])
            SELECT * FROM public.identity_business_webauthn_authentication_context(
              $1::uuid, $2::varchar, $3::uuid
            )
          SQL
          return Result.failure unless row

          options = WebAuthn::Credential.options_for_get(
            allow: credential_ids(row),
            user_verification: "required"
          )
          ceremony_id = create_ceremony(
            row:, context: nil, branch_id:, purpose: "authentication",
            challenge: options.challenge
          )
          ceremony_id ? Result.success(ceremony_id:, public_key: options.as_json) : Result.failure
        end

        def authentication_verify(ceremony_id:, credential:)
          ceremony = claim_ceremony(ceremony_id:, purpose: "authentication")
          return Result.failure unless ceremony

          stored, assertion = verified_assertion(ceremony_id:, ceremony:, credential:)
          return Result.failure unless stored
          row = complete_assertion(
            ceremony_id:,
            operation: "authentication",
            stored:,
            assertion:
          )
          return Result.failure unless row

          Result.success(
            user_id: row.fetch("user_id"),
            organization_id: row.fetch("organization_id"),
            session_id: row.fetch("session_id"),
            cookie_value: "#{row.fetch('session_id')}.#{row.fetch('session_secret')}",
            csrf_token: row.fetch("csrf_token")
          )
        end

        def session_options(context:, branch_id:)
          return Result.failure unless trusted_context?(context)
          row = authenticated_context(context:, branch_id:, mode: "session_mfa")
          return Result.failure unless row

          options = WebAuthn::Credential.options_for_get(
            allow: credential_ids(row), user_verification: "required"
          )
          ceremony_id = create_ceremony(
            row:, context:, branch_id:, purpose: "session_mfa",
            challenge: options.challenge
          )
          ceremony_id ? Result.success(ceremony_id:, public_key: options.as_json) : Result.failure
        end

        def session_verify(context:, branch_id:, ceremony_id:, credential:)
          return Result.failure unless trusted_context?(context)
          ceremony = claim_ceremony(
            ceremony_id:, purpose: "session_mfa", context:, branch_id:
          )
          return Result.failure unless ceremony

          stored, assertion = verified_assertion(ceremony_id:, ceremony:, credential:)
          return Result.failure unless stored
          row = complete_assertion(
            ceremony_id:, operation: "session_mfa", stored:, assertion:
          )
          row ? Result.success(
            assurance_id: row.fetch("assurance_id"),
            expires_at: parsed_time(row.fetch("expires_at"))
          ) : Result.failure
        end

        def action_options(context:, branch_id:, action_code:, intent:)
          return Result.failure unless trusted_context?(context) && intent.is_a?(Intent)
          capability = Capability.resolve(action_code)
          return Result.failure unless policy.sensitive_capability?(capability)

          row = authenticated_context(context:, branch_id:, mode: "action_step_up")
          return Result.failure unless row
          options = WebAuthn::Credential.options_for_get(
            allow: credential_ids(row), user_verification: "required"
          )
          ceremony_id = create_ceremony(
            row:, context:, branch_id:, purpose: "action_step_up",
            action_code:, intent:, challenge: options.challenge
          )
          ceremony_id ? Result.success(
            ceremony_id:, intent_digest: intent.digest, public_key: options.as_json
          ) : Result.failure
        end

        def action_verify(context:, branch_id:, ceremony_id:, credential:, action_code:, intent:)
          return Result.failure unless trusted_context?(context) && intent.is_a?(Intent)
          capability = Capability.resolve(action_code)
          return Result.failure unless policy.sensitive_capability?(capability)
          return Result.failure unless authenticated_context(
            context:, branch_id:, mode: "action_step_up"
          )

          ceremony = claim_ceremony(
            ceremony_id:, purpose: "action_step_up", context:, branch_id:
          )
          return Result.failure unless ceremony && intent.matches?(
            resource_type: ceremony.fetch("resource_type"),
            resource_reference: ceremony.fetch("resource_reference"),
            approval_decision: ceremony.fetch("approval_decision"),
            intent_digest: ceremony.fetch("intent_digest")
          ) && ceremony.fetch("action_code") == action_code

          stored, assertion = verified_assertion(ceremony_id:, ceremony:, credential:)
          return Result.failure unless stored
          row = complete_assertion(
            ceremony_id:, operation: "action_step_up", stored:, assertion:
          )
          row ? Result.success(
            assurance_id: row.fetch("assurance_id"),
            expires_at: parsed_time(row.fetch("expires_at"))
          ) : Result.failure
        end

        private

        attr_reader :clock, :policy, :connection_class

        def now = clock.call.to_time.utc
        def ceremony_seconds = Rails.configuration.x.platform_auth.ceremony_seconds

        def trusted_context?(context)
          Application::Contracts::TrustedAuthorizationContext.trusted?(context)
        end

        def authenticated_context(context:, branch_id:, mode:, new_user_handle: nil)
          first_row(<<~SQL, [ context.user_id, context.session_id, branch_id, mode, new_user_handle ])
            SELECT * FROM public.identity_business_webauthn_authenticated_context(
              $1::uuid, $2::uuid, $3::uuid, $4::varchar, $5::varchar
            )
          SQL
        end

        def create_ceremony(row:, context:, branch_id:, purpose:, challenge:,
          action_code: nil, intent: nil)
          parameters = [
            row.fetch("user_id"), context&.session_id, branch_id, purpose,
            action_code, intent&.resource_type, intent&.resource_reference,
            intent&.approval_decision, intent&.digest, challenge, now + ceremony_seconds
          ]
          result = first_row(<<~SQL, parameters)
            SELECT public.identity_business_webauthn_create_ceremony(
              $1::uuid, $2::uuid, $3::uuid, $4::varchar, $5::varchar,
              $6::varchar, $7::varchar, $8::varchar, $9::varchar,
              $10::text, $11::timestamptz
            ) AS ceremony_id
          SQL
          result&.fetch("ceremony_id", nil).presence
        end

        def claim_ceremony(ceremony_id:, purpose:, context: nil, branch_id: nil)
          first_row(<<~SQL, [ ceremony_id, purpose, context&.user_id, context&.session_id, branch_id ])
            SELECT * FROM public.identity_business_webauthn_claim_ceremony(
              $1::uuid, $2::varchar, $3::uuid, $4::uuid, $5::uuid
            )
          SQL
        end

        def verified_assertion(ceremony_id:, ceremony:, credential:)
          assertion = WebAuthn::Credential.from_get(credential)
          stored = first_row(<<~SQL, [ ceremony_id, assertion.id ])
            SELECT * FROM public.identity_business_webauthn_credential(
              $1::uuid, $2::varchar
            )
          SQL
          return [ nil, nil ] unless stored

          assertion.verify(
            ceremony.fetch("challenge"),
            public_key: stored.fetch("public_key"),
            sign_count: Integer(stored.fetch("sign_count").to_s, 10),
            user_verification: true
          )
          [ stored, assertion ]
        end

        def complete_assertion(ceremony_id:, operation:, stored:, assertion:)
          complete(
            ceremony_id:,
            operation:,
            credential_record_id: stored.fetch("credential_record_id"),
            external_credential_id: nil,
            public_key: nil,
            sign_count: assertion.sign_count,
            nickname: nil,
            authenticator_attachment: nil,
            transports: [],
            backup_eligible: false,
            backed_up: assertion.backed_up? == true
          )
        end

        def complete(ceremony_id:, operation:, credential_record_id:,
          external_credential_id:, public_key:, sign_count:, nickname:,
          authenticator_attachment:, transports:, backup_eligible:, backed_up:)
          parameters = [
            ceremony_id, operation, credential_record_id, external_credential_id,
            public_key, sign_count, nickname, authenticator_attachment,
            JSON.generate(transports), backup_eligible, backed_up
          ]
          first_row(<<~SQL, parameters)
            SELECT * FROM public.identity_business_webauthn_complete(
              $1::uuid, $2::varchar, $3::uuid, $4::varchar, $5::text,
              $6::bigint, $7::varchar, $8::varchar, $9::jsonb, $10::boolean,
              $11::boolean
            )
          SQL
        end

        def mark_failed(ceremony_id)
          return if ceremony_id.to_s.empty?

          execute_rows(
            "SELECT public.identity_business_webauthn_mark_failed($1::uuid)",
            [ ceremony_id ]
          )
        rescue PG::Error, ActiveRecord::ActiveRecordError
          nil
        end

        def credential_ids(row)
          value = row.fetch("credential_ids")
          value = JSON.parse(value) if value.is_a?(String)
          Array(value).map(&:to_s)
        end

        def normalized_nickname(value)
          value.to_s.strip.first(120).presence || "Passkey"
        end

        def normalized_transports(value)
          Array(value).map(&:to_s).select { |item| item.match?(/\A[a-z-]{1,32}\z/) }.uniq.first(8)
        end

        def parsed_time(value)
          value.respond_to?(:to_time) ? value.to_time.utc : Time.iso8601(value).utc
        end

        def first_row(sql, parameters)
          execute_rows(sql, parameters).first
        end

        def execute_rows(sql, parameters)
          connection_class.connection_pool.with_connection do |connection|
            connection.raw_connection.exec_params(sql, parameters).to_a
          end
        end
      end
    end
  end
end
