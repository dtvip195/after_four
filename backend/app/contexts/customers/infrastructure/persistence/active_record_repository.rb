require "securerandom"

module Customers
  module Infrastructure
    module Persistence
      class ActiveRecordRepository
        EMAIL_FORMAT = /\A[^\s@]+@[^\s@]+\.[^\s@]+\z/
        PURPOSES = %w[service_contact marketing_sms marketing_email marketing_call].freeze

        def initialize(protection: Infrastructure::DataProtection.new)
          @protection = protection
        end

        def register(organization_id:, brand_id:, branch_id:, actor_id:, attributes:,
          idempotency_key:, now:, id: SecureRandom.uuid)
          phone = Domain::ValueObjects::VietnameseMobileNumber.parse(attributes.fetch(:phone))
          payload = profile_payload(attributes, phone: phone.to_s)
          digest = protection.digest(phone.to_s)
          key = command_key(idempotency_key)
          result = nil

          CustomerProfileRecord.transaction do
            replay = CustomerProfileRecord.find_by(
              organization_id: organization_id,
              creation_idempotency_key: key
            )
            if replay
              result = replay_registration!(
                replay, brand_id:, branch_id:, actor_id:, phone_digest: digest, payload:
              )
              next
            end

            admission = CustomerPhoneAdmissionRecord.lock.find_by(
              organization_id: organization_id, phone_digest: digest
            )
            if admission
              raise Domain::Errors::RuleViolation.new(
                "customer_phone_unavailable",
                "The mobile number cannot be admitted to another Customer profile"
              )
            end

            profile = CustomerProfileRecord.create!(
              id: id,
              organization_id: organization_id,
              brand_id: brand_id,
              created_branch_id: branch_id,
              lifecycle_status: "active",
              profile_ciphertext: protection.encrypt(payload),
              phone_digest: digest,
              phone_last_four: phone.last_four,
              email_digest: payload.fetch("email") && protection.digest(payload.fetch("email")),
              contact_verification_state: "unverified",
              preferred_language: payload.fetch("preferred_language"),
              creation_idempotency_key: key,
              retention_review_due_at: now + 365.days,
              created_by_actor_id: actor_id,
              updated_by_actor_id: actor_id,
              created_at: now,
              updated_at: now
            )
            CustomerPhoneAdmissionRecord.create!(
              id: SecureRandom.uuid,
              organization_id: organization_id,
              phone_digest: digest,
              admission_state: "current",
              customer_profile_id: profile.id,
              created_at: now,
              updated_at: now
            )
            result = [ minimized(profile), false ]
          end
          result
        rescue ActiveRecord::RecordNotUnique
          replay = CustomerProfileRecord.find_by(
            organization_id: organization_id, creation_idempotency_key: key
          )
          return replay_registration!(
            replay, brand_id:, branch_id:, actor_id:, phone_digest: digest, payload:
          ) if replay

          raise Domain::Errors::RuleViolation.new(
            "customer_phone_unavailable",
            "The mobile number cannot be admitted to another Customer profile"
          )
        rescue KeyError, ArgumentError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Customer registration is invalid")
        end

        def search(organization_id:, branch_id:, actor_id:, query:, now:)
          text = query.to_s.strip
          scope = CustomerProfileRecord.where(organization_id: organization_id)
            .where.not(lifecycle_status: "anonymized")
          records = if uuid?(text)
            scope.where(id: text.downcase).limit(10).to_a
          else
            phone = Domain::ValueObjects::VietnameseMobileNumber.parse(text)
            scope.where(phone_digest: protection.digest(phone.to_s)).limit(10).to_a
          end
          records.each do |record|
            record_access!(record, branch_id:, actor_id:, access_kind: "search_result",
              purpose_code: "customer_service", field_set: %w[id display_name phone_last_four], now: now)
          end
          records.map { |record| minimized(record) }
        rescue Domain::Errors::RuleViolation
          []
        end

        def find(organization_id:, branch_id:, actor_id:, customer_id:, now:, reveal_contact: false)
          record = profile!(organization_id, customer_id)
          payload = protection.decrypt(record.profile_ciphertext)
          fields = %w[id display_name preferred_language lifecycle_status]
          fields.concat(%w[phone email]) if reveal_contact
          record_access!(record, branch_id:, actor_id:, access_kind: "profile_read",
            purpose_code: "customer_service", field_set: fields, now: now)
          detail(record, payload, reveal_contact: reveal_contact)
        end

        def correct(organization_id:, branch_id:, actor_id:, customer_id:, attributes:,
          expected_version:, now:)
          result = nil
          CustomerProfileRecord.transaction do
            record = CustomerProfileRecord.lock.find_by!(id: customer_id, organization_id: organization_id)
            ensure_mutable!(record)
            ensure_version!(record, expected_version)
            current = protection.decrypt(record.profile_ciphertext)
            phone = if attributes.key?(:phone)
              Domain::ValueObjects::VietnameseMobileNumber.parse(attributes.fetch(:phone))
            else
              Domain::ValueObjects::VietnameseMobileNumber.parse(current.fetch("phone"))
            end
            replacement = profile_payload(current.symbolize_keys.merge(attributes), phone: phone.to_s)
            change_phone!(record, phone, now) if record.phone_digest != protection.digest(phone.to_s)
            record.update!(
              profile_ciphertext: protection.encrypt(replacement),
              email_digest: replacement.fetch("email") && protection.digest(replacement.fetch("email")),
              preferred_language: replacement.fetch("preferred_language"),
              updated_by_actor_id: actor_id,
              updated_at: now
            )
            record_access!(record, branch_id:, actor_id:, access_kind: "profile_correction",
              purpose_code: "authorized_correction", field_set: attributes.keys.map(&:to_s).sort, now: now)
            result = detail(record, replacement, reveal_contact: true)
          end
          result
        rescue ActiveRecord::RecordNotUnique
          raise Domain::Errors::RuleViolation.new(
            "customer_phone_unavailable",
            "The mobile number cannot be admitted to another Customer profile"
          )
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        rescue KeyError, ArgumentError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Customer correction is invalid")
        end

        def record_consent(organization_id:, branch_id:, actor_id:, customer_id:, purpose_code:,
          decision:, notice_version:, collection_context:, idempotency_key:, now:)
          purpose = purpose_code.to_s
          outcome = decision.to_s
          raise_invalid! unless PURPOSES.include?(purpose)
          raise_invalid! unless %w[granted withdrawn].include?(outcome)
          notice = required_text(notice_version, 80)
          context = required_text(collection_context, 80)
          key = command_key(idempotency_key)
          profile = profile!(organization_id, customer_id)
          ensure_mutable!(profile)
          existing = CustomerConsentEventRecord.find_by(
            organization_id: organization_id, idempotency_key: key
          )
          return replay_consent!(existing, profile_id: profile.id, branch_id:, actor_id:,
            purpose:, outcome:, notice:, context:) if existing

          event = CustomerConsentEventRecord.create!(
            id: SecureRandom.uuid,
            customer_profile_id: profile.id,
            organization_id: organization_id,
            branch_id: branch_id,
            purpose_code: purpose,
            decision: outcome,
            notice_version: notice,
            collection_context: context,
            actor_id: actor_id,
            idempotency_key: key,
            occurred_at: now
          )
          [ consent_view(event), false ]
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        rescue ActiveRecord::RecordNotUnique
          existing = CustomerConsentEventRecord.find_by!(
            organization_id: organization_id, idempotency_key: key
          )
          replay_consent!(existing, profile_id: profile.id, branch_id:, actor_id:,
            purpose:, outcome:, notice:, context:)
        end

        def add_note(organization_id:, branch_id:, actor_id:, customer_id:, note:,
          idempotency_key:, now:)
          profile = profile!(organization_id, customer_id)
          ensure_mutable!(profile)
          text = required_text(note, 500)
          key = command_key(idempotency_key)
          existing = CustomerServiceNoteRecord.find_by(
            organization_id: organization_id, idempotency_key: key
          )
          return replay_note!(existing, profile_id: profile.id, branch_id:, actor_id:, text:) if existing

          record = CustomerServiceNoteRecord.create!(
            id: SecureRandom.uuid,
            customer_profile_id: profile.id,
            organization_id: organization_id,
            branch_id: branch_id,
            note_ciphertext: protection.encrypt("note" => text),
            actor_id: actor_id,
            idempotency_key: key,
            occurred_at: now
          )
          [ note_view(record), false ]
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        rescue ActiveRecord::RecordNotUnique
          existing = CustomerServiceNoteRecord.find_by!(
            organization_id: organization_id, idempotency_key: key
          )
          replay_note!(existing, profile_id: profile.id, branch_id:, actor_id:, text:)
        end

        def open_privacy_case(organization_id:, actor_id:, customer_id:, request_type:,
          policy_code:, idempotency_key:, now:, id: SecureRandom.uuid)
          profile = profile!(organization_id, customer_id)
          key = command_key(idempotency_key)
          policy = required_text(policy_code, 80)
          existing = CustomerPrivacyCaseRecord.find_by(
            organization_id: organization_id, idempotency_key: key
          )
          if existing
            unless existing.customer_profile_id == profile.id && existing.request_type == request_type.to_s &&
                existing.opened_by_actor_id == actor_id && existing.policy_code == policy
              raise Domain::Errors::RuleViolation.new(
                "idempotency_conflict", "Privacy request was already used with different input"
              )
            end
            return [ privacy_case_view(existing), true ]
          end
          record = CustomerPrivacyCaseRecord.create!(
            id: id,
            customer_profile_id: profile.id,
            organization_id: organization_id,
            request_type: request_type,
            status: "received",
            verification_state: "pending",
            policy_code: policy,
            idempotency_key: key,
            opened_by_actor_id: actor_id,
            initial_response_due_at: two_working_days_from(now),
            action_due_at: now + (request_type.to_s == "anonymization" ? 20.days : 15.days),
            created_at: now,
            updated_at: now
          )
          [ privacy_case_view(record), false ]
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        rescue ActiveRecord::RecordNotUnique
          replay_privacy_case!(
            organization_id:, customer_id:, request_type:, actor_id:, policy_code: policy,
            idempotency_key: key
          )
        end

        def decide_privacy_case(organization_id:, branch_id:, actor_id:, customer_id:,
          case_id:, decision:, verification_state:, reason:, expected_version:, now:)
          record = CustomerPrivacyCaseRecord.lock.find_by!(
            id: case_id, customer_profile_id: customer_id, organization_id: organization_id
          )
          unless record.status.in?(%w[received verifying]) &&
              verification_state.to_s.in?(%w[verified failed]) &&
              decision.to_s.in?(%w[approve reject]) &&
              !(decision.to_s == "approve" && verification_state.to_s != "verified")
            raise_invalid!
          end
          ensure_version!(record, expected_version)
          record.update!(
            status: decision.to_s == "approve" ? "approved" : "rejected",
            verification_state: verification_state,
            decision_ciphertext: protection.encrypt(
              "decision" => decision.to_s,
              "reason" => required_text(reason, 500),
              "decided_by_actor_id" => actor_id,
              "decided_at" => now.iso8601(6)
            ),
            completed_at: decision.to_s == "reject" ? now : nil,
            updated_at: now
          )
          profile = profile!(organization_id, customer_id)
          record_access!(profile, branch_id:, actor_id:, access_kind: "privacy_case_decision",
            purpose_code: "privacy_rights_review", field_set: %w[verification_state decision], now:)
          privacy_case_view(record)
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        rescue ArgumentError, TypeError
          raise_invalid!
        end

        def anonymize(organization_id:, branch_id:, actor_id:, customer_id:, privacy_case_id:,
          expected_version:, now:)
          result = nil
          CustomerProfileRecord.transaction do
            record = CustomerProfileRecord.lock.find_by!(id: customer_id, organization_id: organization_id)
            ensure_mutable!(record)
            ensure_version!(record, expected_version)
            privacy_case = CustomerPrivacyCaseRecord.lock.find_by!(
              id: privacy_case_id,
              customer_profile_id: record.id,
              organization_id: organization_id,
              request_type: "anonymization",
              status: "approved",
              verification_state: "verified"
            )
            admission = CustomerPhoneAdmissionRecord.lock.find_by!(
              organization_id: organization_id,
              customer_profile_id: record.id,
              admission_state: "current"
            )
            admission.update!(
              admission_state: "restricted",
              customer_profile_id: nil,
              restriction_reason: "profile_anonymized",
              restricted_at: now,
              updated_at: now
            )
            record.update!(
              lifecycle_status: "anonymized",
              profile_ciphertext: protection.encrypt(
                "display_name" => "Khách hàng ẩn danh",
                "phone" => nil,
                "email" => nil,
                "preferred_language" => record.preferred_language
              ),
              phone_digest: nil,
              phone_last_four: nil,
              email_digest: nil,
              anonymized_at: now,
              updated_by_actor_id: actor_id,
              updated_at: now
            )
            record_access!(record, branch_id:, actor_id:, access_kind: "profile_anonymization",
              purpose_code: "approved_privacy_case", field_set: %w[display_name phone email], now: now)
            privacy_case.update!(status: "completed", completed_at: now, updated_at: now)
            result = minimized(record)
          end
          result
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        end

        def profile_for_operation(organization_id:, customer_id:)
          record = profile!(organization_id, customer_id)
          {
            id: record.id,
            organization_id: record.organization_id,
            brand_id: record.brand_id,
            lifecycle_status: record.lifecycle_status
          }
        end

        def record_order_association(organization_id:, branch_id:, actor_id:, customer_id:, now:)
          record = profile!(organization_id, customer_id)
          record_access!(record, branch_id:, actor_id:, access_kind: "order_association",
            purpose_code: "customer_service", field_set: %w[customer_profile_id order_id], now:)
        end

        private

        attr_reader :protection

        def profile_payload(attributes, phone:)
          display_name = required_text(attributes.fetch(:display_name), 120)
          email = attributes[:email].to_s.strip.downcase.presence
          raise_invalid! if email && (email.length > 254 || !email.match?(EMAIL_FORMAT))
          language = attributes.fetch(:preferred_language, "vi").to_s
          raise_invalid! unless %w[vi en].include?(language)
          {
            "display_name" => display_name,
            "phone" => phone,
            "email" => email,
            "preferred_language" => language
          }
        end

        def change_phone!(record, phone, now)
          digest = protection.digest(phone.to_s)
          conflict = CustomerPhoneAdmissionRecord.lock.find_by(
            organization_id: record.organization_id, phone_digest: digest
          )
          if conflict
            raise Domain::Errors::RuleViolation.new(
              "customer_phone_unavailable",
              "The mobile number cannot be admitted to another Customer profile"
            )
          end
          current = CustomerPhoneAdmissionRecord.lock.find_by!(
            organization_id: record.organization_id,
            customer_profile_id: record.id,
            admission_state: "current"
          )
          current.update!(
            admission_state: "restricted",
            customer_profile_id: nil,
            restriction_reason: "customer_phone_changed",
            restricted_at: now,
            updated_at: now
          )
          CustomerPhoneAdmissionRecord.create!(
            id: SecureRandom.uuid,
            organization_id: record.organization_id,
            phone_digest: digest,
            admission_state: "current",
            customer_profile_id: record.id,
            created_at: now,
            updated_at: now
          )
          record.phone_digest = digest
          record.phone_last_four = phone.last_four
          record.contact_verification_state = "unverified"
        end

        def minimized(record)
          payload = protection.decrypt(record.profile_ciphertext)
          {
            id: record.id,
            display_name: payload.fetch("display_name"),
            phone_masked: record.phone_last_four && "••••••#{record.phone_last_four}",
            lifecycle_status: record.lifecycle_status,
            contact_verification_state: record.contact_verification_state,
            preferred_language: record.preferred_language,
            version: record.lock_version
          }
        end

        def detail(record, payload, reveal_contact:)
          minimized(record).merge(
            email_present: payload["email"].present?,
            phone: reveal_contact ? payload["phone"] : nil,
            email: reveal_contact ? payload["email"] : nil,
            consent: consent_snapshot(record.id),
            privacy_cases: privacy_case_snapshot(record.id),
            retention_policy_code: record.retention_policy_code,
            retention_review_due_at: record.retention_review_due_at
          )
        end

        def consent_snapshot(customer_id)
          CustomerConsentEventRecord.where(customer_profile_id: customer_id)
            .order(:purpose_code, occurred_at: :desc, id: :desc)
            .to_a
            .group_by(&:purpose_code)
            .transform_values { |events| events.first.decision }
        end

        def privacy_case_snapshot(customer_id)
          CustomerPrivacyCaseRecord.where(customer_profile_id: customer_id)
            .order(created_at: :desc, id: :desc).limit(50)
            .map { |record| privacy_case_view(record) }
        end

        def replay_privacy_case!(organization_id:, customer_id:, request_type:, actor_id:,
          policy_code:, idempotency_key:)
          existing = CustomerPrivacyCaseRecord.find_by!(
            organization_id: organization_id, idempotency_key: idempotency_key
          )
          unless existing.customer_profile_id == customer_id && existing.request_type == request_type.to_s &&
              existing.opened_by_actor_id == actor_id && existing.policy_code == policy_code
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Privacy request was already used with different input"
            )
          end
          [ privacy_case_view(existing), true ]
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new(
            "concurrent_modification", "Privacy request could not be replayed safely"
          )
        end

        def replay_registration!(record, brand_id:, branch_id:, actor_id:, phone_digest:, payload:)
          replay_payload = protection.decrypt(record.profile_ciphertext)
          unless record.brand_id == brand_id && record.created_branch_id == branch_id &&
              record.created_by_actor_id == actor_id && record.phone_digest == phone_digest &&
              replay_payload == payload
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Customer request was already used with different input"
            )
          end
          [ minimized(record), true ]
        end

        def consent_view(event)
          {
            id: event.id,
            customer_id: event.customer_profile_id,
            purpose_code: event.purpose_code,
            decision: event.decision,
            notice_version: event.notice_version,
            occurred_at: event.occurred_at
          }
        end

        def note_view(record)
          {
            id: record.id,
            customer_id: record.customer_profile_id,
            branch_id: record.branch_id,
            note: protection.decrypt(record.note_ciphertext).fetch("note"),
            occurred_at: record.occurred_at
          }
        end

        def privacy_case_view(record)
          {
            id: record.id,
            customer_id: record.customer_profile_id,
            request_type: record.request_type,
            status: record.status,
            verification_state: record.verification_state,
            initial_response_due_at: record.initial_response_due_at,
            action_due_at: record.action_due_at,
            completed_at: record.completed_at,
            version: record.lock_version
          }
        end

        def replay_consent!(event, profile_id:, branch_id:, actor_id:, purpose:, outcome:, notice:, context:)
          unless event.customer_profile_id == profile_id && event.branch_id == branch_id &&
              event.actor_id == actor_id && event.purpose_code == purpose &&
              event.decision == outcome && event.notice_version == notice &&
              event.collection_context == context
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Consent request was already used with different input"
            )
          end
          [ consent_view(event), true ]
        end

        def replay_note!(record, profile_id:, branch_id:, actor_id:, text:)
          same_note = protection.decrypt(record.note_ciphertext).fetch("note") == text
          unless record.customer_profile_id == profile_id && record.branch_id == branch_id &&
              record.actor_id == actor_id && same_note
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Service note request was already used with different input"
            )
          end
          [ note_view(record), true ]
        end

        def profile!(organization_id, customer_id)
          CustomerProfileRecord.find_by!(id: customer_id, organization_id: organization_id)
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        end

        def record_access!(record, branch_id:, actor_id:, access_kind:, purpose_code:, field_set:, now:)
          CustomerDataAccessEventRecord.create!(
            id: SecureRandom.uuid,
            customer_profile_id: record.id,
            organization_id: record.organization_id,
            branch_id: branch_id,
            actor_id: actor_id,
            access_kind: access_kind,
            purpose_code: purpose_code,
            field_set: field_set,
            occurred_at: now
          )
        end

        def ensure_mutable!(record)
          return unless record.lifecycle_status == "anonymized"
          raise Domain::Errors::RuleViolation.new(
            "customer_anonymized", "An anonymized Customer cannot be re-identified"
          )
        end

        def ensure_version!(record, expected)
          return if record.lock_version == Integer(expected)
          raise Domain::Errors::RuleViolation.new(
            "concurrent_modification", "Customer profile changed; reload before retrying",
            details: { current_version: record.lock_version }
          )
        rescue ArgumentError, TypeError
          raise_invalid!
        end

        def required_text(value, maximum)
          text = value.to_s.strip
          raise_invalid! unless text.length.between?(1, maximum)
          text
        end

        def command_key(value)
          text = value.to_s
          raise_invalid! unless text.length.between?(16, 200) && text.match?(/\A[\x21-\x7E]+\z/)
          text
        end

        def uuid?(value)
          value.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i)
        end

        def two_working_days_from(now)
          candidate = now
          remaining = 2
          while remaining.positive?
            candidate += 1.day
            remaining -= 1 unless candidate.saturday? || candidate.sunday?
          end
          candidate
        end

        def raise_invalid!
          raise Domain::Errors::RuleViolation.new("invalid_request", "Customer request is invalid")
        end

        def raise_not_found!
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Customer was not found")
        end
      end
    end
  end
end
