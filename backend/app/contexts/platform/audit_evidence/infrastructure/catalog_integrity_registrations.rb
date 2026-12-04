module Platform
  module AuditEvidence
    module Infrastructure
      module CatalogIntegrityRegistrations
        PRODUCER_KEY = "catalog.commercial_administration"
        EVENT_VERSION = 2
        FAILURE_CLASS = "security_critical"
        OWNER_DECISION_REFERENCE = "POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03"
        OWNER_DECISION_DATE = "2026-12-03"
        METADATA_KEYS = %w[
          operation brand_reference branch_reference capability assurance_reference
          role_assignment_reference mutation_attempt_id before_state before_state_digest
          after_state after_state_digest reason
        ].freeze

        TARGETS = {
          catalog_category: [ "b4000000-0000-4000-8000-000000000101", "catalog.category.changed", "catalog.category" ],
          catalog_product: [ "b4000000-0000-4000-8000-000000000102", "catalog.product.changed", "catalog.product" ],
          catalog_variant: [ "b4000000-0000-4000-8000-000000000103", "catalog.variant.changed", "catalog.variant" ],
          catalog_modifier_group: [ "b4000000-0000-4000-8000-000000000104", "catalog.modifier_group.changed", "catalog.modifier_group" ],
          catalog_modifier_option: [ "b4000000-0000-4000-8000-000000000105", "catalog.modifier_option.changed", "catalog.modifier_option" ],
          catalog_modifier_application: [ "b4000000-0000-4000-8000-000000000106", "catalog.modifier_application.changed", "catalog.modifier_application" ],
          catalog_price_version: [ "b4000000-0000-4000-8000-000000000107", "catalog.price_version.changed", "catalog.price_version" ],
          catalog_branch_assortment: [ "b4000000-0000-4000-8000-000000000108", "catalog.branch_assortment.changed", "catalog.branch_assortment" ],
          catalog_branch_menu: [ "b4000000-0000-4000-8000-000000000109", "catalog.branch_menu.changed", "catalog.branch_menu" ]
        }.freeze

        REGISTRATIONS = TARGETS.transform_values do |registration_id, event_type, _target_type|
          {
            registration_id:,
            failure_class: FAILURE_CLASS,
            producer_key: PRODUCER_KEY,
            event_type:,
            event_version: EVENT_VERSION
          }.freeze
        end.freeze

        module_function

        def catalog_insert_sql
          TARGETS.map do |_operation, (registration_id, event_type, target_type)|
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
                'human', NULL, NULL, 'required', 'required', '#{target_type}',
                'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
                ARRAY[#{METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
                ARRAY[#{METADATA_KEYS.map { |key| "'#{key}'" }.join(', ')}]::varchar[],
                8192, '#{FAILURE_CLASS}', '#{OWNER_DECISION_REFERENCE}', DATE '#{OWNER_DECISION_DATE}'
              );
            SQL
          end.join("\n")
        end
      end
    end
  end
end
