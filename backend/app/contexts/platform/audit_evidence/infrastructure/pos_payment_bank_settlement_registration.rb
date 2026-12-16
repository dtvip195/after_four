module Platform
  module AuditEvidence
    module Infrastructure
      module PosPaymentBankSettlementRegistration
        REGISTRATION_ID = "c4000000-0000-4000-8000-000000000308"
        PRODUCER_KEY = "payments.pos_operations"
        EVENT_TYPE = "payments.bank_settlement.confirmed"
        EVENT_VERSION = 1
        FAILURE_CLASS = "security_critical"
        OWNER_DECISION_REFERENCE = "POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05"
        OWNER_DECISION_DATE = "2026-12-05"
        METADATA_KEYS = (
          PosPaymentRegistrations::METADATA_KEYS + [ "reconciliation_case_reference" ]
        ).freeze
        REGISTRATION = {
          registration_id: REGISTRATION_ID,
          failure_class: FAILURE_CLASS,
          producer_key: PRODUCER_KEY,
          event_type: EVENT_TYPE,
          event_version: EVENT_VERSION
        }.freeze

        module_function

        def catalog_insert_sql(catalog_table:)
          <<~SQL.chomp
          INSERT INTO #{catalog_table} (
            registration_id, producer_key, event_type, event_version, actor_type,
            system_producer_key, system_producer_version, session_reference_mode,
            target_reference_mode, target_type, correlation_mode, causation_mode,
            idempotency_mode, system_invocation_mode, allowed_outcomes,
            allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
            failure_class, owner_decision_reference, owner_decision_date
          ) VALUES (
            '#{REGISTRATION_ID}'::uuid, '#{PRODUCER_KEY}', '#{EVENT_TYPE}', #{EVENT_VERSION},
            'human', NULL, NULL, 'required', 'required', 'payments.payment_attempt',
            'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
            ARRAY[#{METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
            ARRAY[#{METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
            65536, '#{FAILURE_CLASS}', '#{OWNER_DECISION_REFERENCE}', DATE '#{OWNER_DECISION_DATE}'
          );
          SQL
        end
      end
    end
  end
end
