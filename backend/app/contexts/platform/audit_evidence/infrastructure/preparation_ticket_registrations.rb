module Platform
  module AuditEvidence
    module Infrastructure
      module PreparationTicketRegistrations
        PRODUCER_KEY = "preparation.dispatch_consumer"
        SYSTEM_PRODUCER_KEY = "preparation.dispatch_consumer"
        EVENT_VERSION = 1
        SYSTEM_PRODUCER_VERSION = 1
        FAILURE_CLASS = "security_critical"
        OWNER_DECISION_REFERENCE = "POS_2E_PREPARATION_EXECUTION_2026-12-05"
        OWNER_DECISION_DATE = "2026-12-05"
        METADATA_KEYS = %w[
          operation branch_reference dispatch_reference outbox_event_reference
          order_reference source_snapshot_fingerprint before_state before_state_digest
          after_state after_state_digest
        ].freeze
        REGISTRATIONS = {
          ticket_created: {
            registration_id: "c5000000-0000-4000-8000-000000000201",
            failure_class: FAILURE_CLASS,
            producer_key: PRODUCER_KEY,
            event_type: "preparation.ticket.created",
            event_version: EVENT_VERSION
          }.freeze
        }.freeze

        CATALOG_INSERT_SQL = <<~SQL.chomp.freeze
          INSERT INTO public.organization_audit_event_catalog (
            registration_id, producer_key, event_type, event_version, actor_type,
            system_producer_key, system_producer_version, session_reference_mode,
            target_reference_mode, target_type, correlation_mode, causation_mode,
            idempotency_mode, system_invocation_mode, allowed_outcomes,
            allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
            failure_class, owner_decision_reference, owner_decision_date
          ) VALUES (
            'c5000000-0000-4000-8000-000000000201'::uuid,
            '#{PRODUCER_KEY}', 'preparation.ticket.created', #{EVENT_VERSION}, 'system',
            '#{SYSTEM_PRODUCER_KEY}', #{SYSTEM_PRODUCER_VERSION}, 'forbidden',
            'required', 'preparation.ticket', 'required', 'required',
            'required', 'required', ARRAY['succeeded']::varchar[],
            ARRAY[#{METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
            ARRAY[#{METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
            65536, '#{FAILURE_CLASS}', '#{OWNER_DECISION_REFERENCE}', DATE '#{OWNER_DECISION_DATE}'
          );
        SQL
      end
    end
  end
end
