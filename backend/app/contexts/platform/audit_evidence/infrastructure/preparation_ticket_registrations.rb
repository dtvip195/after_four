module Platform
  module AuditEvidence
    module Infrastructure
      module PreparationTicketRegistrations
        PRODUCER_KEY = "preparation.dispatch_consumer"
        SYSTEM_PRODUCER_KEY = "preparation.dispatch_consumer"
        EVENT_VERSION = 1
        SYSTEM_PRODUCER_VERSION = 1
        HUMAN_PRODUCER_KEY = "preparation.pos_operations"
        FAILURE_CLASS = "security_critical"
        OWNER_DECISION_REFERENCE = "POS_2E_PREPARATION_EXECUTION_2026-12-05"
        OWNER_DECISION_DATE = "2026-12-05"
        METADATA_KEYS = %w[
          operation branch_reference dispatch_reference outbox_event_reference
          order_reference source_snapshot_fingerprint before_state before_state_digest
          after_state after_state_digest
        ].freeze
        SYSTEM_REGISTRATIONS = {
          ticket_created: {
            registration_id: "c5000000-0000-4000-8000-000000000201",
            failure_class: FAILURE_CLASS,
            producer_key: PRODUCER_KEY,
            event_type: "preparation.ticket.created",
            event_version: EVENT_VERSION
          }.freeze
        }.freeze
        HUMAN_EVENTS = {
          item_started: [
            "c5000000-0000-4000-8000-000000000202",
            "preparation.item.started",
            "preparation.item"
          ],
          item_completed: [
            "c5000000-0000-4000-8000-000000000203",
            "preparation.item.completed",
            "preparation.item"
          ],
          ticket_completed: [
            "c5000000-0000-4000-8000-000000000204",
            "preparation.ticket.completed",
            "preparation.ticket"
          ]
        }.freeze
        HUMAN_METADATA_KEYS = %w[
          operation branch_reference ticket_reference item_reference capability authority_kind
          membership_reference employee_reference assurance_reference authorization_reference
          idempotency_reference before_state before_state_digest after_state after_state_digest
        ].freeze
        HUMAN_REGISTRATIONS = HUMAN_EVENTS.transform_values do |registration_id, event_type, _target_type|
          {
            registration_id: registration_id,
            failure_class: FAILURE_CLASS,
            producer_key: HUMAN_PRODUCER_KEY,
            event_type: event_type,
            event_version: EVENT_VERSION
          }.freeze
        end.freeze
        REGISTRATIONS = SYSTEM_REGISTRATIONS.merge(HUMAN_REGISTRATIONS).freeze

        module_function

        def system_catalog_insert_sql(catalog_table:)
          <<~SQL.chomp
          INSERT INTO #{catalog_table} (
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

        def human_catalog_insert_sql(catalog_table:)
          HUMAN_EVENTS.map do |_operation, (registration_id, event_type, target_type)|
            <<~SQL.chomp
              INSERT INTO #{catalog_table} (
                registration_id, producer_key, event_type, event_version, actor_type,
                system_producer_key, system_producer_version, session_reference_mode,
                target_reference_mode, target_type, correlation_mode, causation_mode,
                idempotency_mode, system_invocation_mode, allowed_outcomes,
                allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
                failure_class, owner_decision_reference, owner_decision_date
              ) VALUES (
                '#{registration_id}'::uuid, '#{HUMAN_PRODUCER_KEY}', '#{event_type}',
                #{EVENT_VERSION}, 'human', NULL, NULL, 'required', 'required', '#{target_type}',
                'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
                ARRAY[#{HUMAN_METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
                ARRAY[#{HUMAN_METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
                65536, '#{FAILURE_CLASS}', '#{OWNER_DECISION_REFERENCE}', DATE '#{OWNER_DECISION_DATE}'
              );
            SQL
          end.join("\n")
        end
      end
    end
  end
end
