module Platform
  module AuditEvidence
    module Infrastructure
      module PosOrderRegistrations
        PRODUCER_KEY = "orders.pos_operations"
        EVENT_VERSION = 1
        FAILURE_CLASS = "security_critical"
        OWNER_DECISION_REFERENCE = "POS_2D_POST_MERGE_CORRECTIVE_2026-12-04"
        OWNER_DECISION_DATE = "2026-12-04"
        METADATA_KEYS = %w[
          operation branch_reference capability authority_kind
          role_assignment_reference employee_reference assurance_reference
          authorization_reference before_state before_state_digest
          after_state after_state_digest
        ].freeze

        EVENTS = {
          order_created: [ "c4000000-0000-4000-8000-000000000201", "orders.order.created" ],
          order_item_added: [ "c4000000-0000-4000-8000-000000000202", "orders.order.item_added" ],
          order_item_quantity_changed: [ "c4000000-0000-4000-8000-000000000203", "orders.order.item_quantity_changed" ],
          order_item_removed: [ "c4000000-0000-4000-8000-000000000204", "orders.order.item_removed" ],
          order_draft_repriced: [ "c4000000-0000-4000-8000-000000000205", "orders.order.draft_repriced" ],
          order_confirmed: [ "c4000000-0000-4000-8000-000000000206", "orders.order.confirmed" ]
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
                'human', NULL, NULL, 'required', 'required', 'orders.order',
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
