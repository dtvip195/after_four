module Platform
  module AuditEvidence
    module Infrastructure
      module PosPaymentRefundRegistrations
        PRODUCER_KEY = "payments.refunds"
        EVENT_VERSION = 1
        FAILURE_CLASS = "security_critical"
        OWNER_DECISION_REFERENCE = "POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05"
        OWNER_DECISION_DATE = "2026-12-05"
        TARGET_TYPE = "payments.refund"
        METADATA_KEYS = %w[
          operation branch_reference capability authority_kind
          role_assignment_reference employee_reference assurance_reference
          authorization_reference order_reference payment_reference refund_reference
          amount currency_code refund_method execution_attempt_reference
          evidence_digest external_reference_digest failure_code
          before_state before_state_digest after_state after_state_digest
        ].freeze
        EVENTS = {
          refund_requested: [
            "c4000000-0000-4000-8000-000000000309", "payments.refund.requested"
          ],
          refund_approved: [
            "c4000000-0000-4000-8000-000000000310", "payments.refund.approved"
          ],
          execution_succeeded: [
            "c4000000-0000-4000-8000-000000000311",
            "payments.refund.execution_succeeded"
          ],
          execution_failed: [
            "c4000000-0000-4000-8000-000000000312",
            "payments.refund.execution_failed"
          ],
          execution_pending: [
            "c4000000-0000-4000-8000-000000000313",
            "payments.refund.execution_pending"
          ]
        }.freeze
        REGISTRATIONS = EVENTS.transform_values do |registration_id, event_type|
          {
            registration_id: registration_id,
            failure_class: FAILURE_CLASS,
            producer_key: PRODUCER_KEY,
            event_type: event_type,
            event_version: EVENT_VERSION
          }.freeze
        end.freeze

        module_function

        def catalog_insert_sql
          EVENTS.map do |_operation, (registration_id, event_type)|
            <<~SQL.chomp
              INSERT INTO public.organization_audit_event_catalog (
                registration_id, producer_key, event_type, event_version, actor_type,
                system_producer_key, system_producer_version, session_reference_mode,
                target_reference_mode, target_type, correlation_mode, causation_mode,
                idempotency_mode, system_invocation_mode, allowed_outcomes,
                allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
                failure_class, owner_decision_reference, owner_decision_date
              ) VALUES (
                '#{registration_id}'::uuid, '#{PRODUCER_KEY}', '#{event_type}', #{EVENT_VERSION},
                'human', NULL, NULL, 'required', 'required', '#{TARGET_TYPE}',
                'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
                ARRAY[#{METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
                ARRAY[#{METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
                65536, '#{FAILURE_CLASS}', '#{OWNER_DECISION_REFERENCE}', DATE '#{OWNER_DECISION_DATE}'
              );
            SQL
          end.join("\n")
        end
      end
    end
  end
end
