module Platform
  module DatabaseSecurity
    module Infrastructure
      class Provisioner
        class PrerequisiteMissing < StandardError; end

        AUDIT_TABLES = %w[audit_events brand_audit_event_catalog brand_audit_events].freeze
        AUDIT_OWNER_FUNCTIONS = %w[
          audit_evidence_metadata_keys_well_formed
          audit_evidence_outcomes_well_formed
          audit_evidence_reject_row_mutation
          prevent_audit_event_mutation
        ].freeze
        AUDIT_APPEND_FUNCTION = "audit_evidence_append_brand_event".freeze
        AUDIT_SYSTEM_APPEND_FUNCTION = "audit_evidence_append_system_brand_event".freeze
        AUDIT_CATALOG_RECEIPT_FUNCTION = "audit_evidence_catalog_receipt_matches".freeze
        AUDIT_CATALOG_REGISTRATION_FUNCTION = "audit_evidence_catalog_registration".freeze
        AUDIT_CATALOG_REPLAY_FUNCTION = "audit_evidence_find_catalog_append_receipt".freeze
        AUDIT_ORDER_TRANSITION_RECEIPT_FUNCTION =
          "audit_evidence_order_transition_receipt_matches".freeze
        AUDIT_PAYMENT_SETTLEMENT_RECEIPT_FUNCTION =
          "audit_evidence_payment_settlement_receipt_matches".freeze
        AUDIT_BANK_SETTLEMENT_RECEIPT_FUNCTION =
          "audit_evidence_bank_settlement_receipt_matches".freeze
        AUDIT_PREPARATION_RECEIPT_FUNCTIONS = %w[
          audit_evidence_find_preparation_system_receipt
          audit_evidence_preparation_human_receipt_matches
          audit_evidence_preparation_system_receipt_matches
        ].freeze
        CATALOG_AUDIT_APPEND_FUNCTION = "catalog_append_runtime_audit".freeze
        AUDIT_CATALOG_RECEIPT_SIGNATURE = (<<~SQL).gsub(/\s+/, " ").strip.freeze
          public.audit_evidence_catalog_receipt_matches(
            uuid, uuid, uuid, uuid, uuid, varchar, uuid, varchar, varchar, uuid, uuid,
            uuid, varchar, varchar, smallint, varchar, varchar, uuid, varchar, varchar,
            varchar, varchar, bigint
          )
        SQL
        AUDIT_ORDER_TRANSITION_RECEIPT_SIGNATURE = (<<~SQL).gsub(/\s+/, " ").strip.freeze
          public.audit_evidence_order_transition_receipt_matches(
            uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar, varchar,
            uuid, uuid, uuid, varchar, jsonb, jsonb, bigint
          )
        SQL
        AUDIT_PAYMENT_SETTLEMENT_RECEIPT_SIGNATURE = (<<~SQL).gsub(/\s+/, " ").strip.freeze
          public.audit_evidence_payment_settlement_receipt_matches(
            uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
            varchar, varchar, varchar, uuid, uuid, uuid, bigint, varchar, varchar,
            varchar, varchar, varchar, varchar, timestamptz, bigint
          )
        SQL
        AUDIT_BANK_SETTLEMENT_RECEIPT_SIGNATURE = (<<~SQL).gsub(/\s+/, " ").strip.freeze
          public.audit_evidence_bank_settlement_receipt_matches(
            uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
            uuid, uuid, uuid, bigint, varchar, varchar, varchar, varchar, timestamptz,
            bigint, uuid
          )
        SQL
        BASE_IDENTITY_CREDENTIAL_FUNCTIONS = %w[
          identity_authenticate_credentials
        ].freeze
        BRAND_IDENTITY_CREDENTIAL_FUNCTIONS = %w[
          identity_authenticate_brand_credentials
        ].freeze
        IDENTITY_CREDENTIAL_FUNCTIONS = (
          BASE_IDENTITY_CREDENTIAL_FUNCTIONS + BRAND_IDENTITY_CREDENTIAL_FUNCTIONS
        ).freeze
        BASE_IDENTITY_SESSION_FUNCTIONS = %w[
          identity_authenticate_session identity_revoke_all_authentication_sessions
          identity_revoke_authentication_session identity_verify_session_csrf
        ].freeze
        NONRENEWING_IDENTITY_SESSION_FUNCTIONS = %w[identity_validate_session].freeze
        AUTHENTICATION_PROCESS_SESSION_FUNCTIONS = %w[
          identity_authenticate_session identity_validate_session identity_verify_session_csrf
        ].freeze
        LEGACY_BRAND_IDENTITY_SESSION_FUNCTIONS = %w[
          identity_select_workforce_branch
        ].freeze
        BRAND_IDENTITY_SESSION_FUNCTIONS = (%w[
          identity_authenticate_brand_session identity_compare_and_select_workforce_branch
          identity_validate_brand_session identity_verify_brand_session_csrf
        ] + LEGACY_BRAND_IDENTITY_SESSION_FUNCTIONS).freeze
        IDENTITY_SESSION_FUNCTIONS = (
          BASE_IDENTITY_SESSION_FUNCTIONS + NONRENEWING_IDENTITY_SESSION_FUNCTIONS +
            BRAND_IDENTITY_SESSION_FUNCTIONS
        ).freeze
        BRANCH_CONTEXT_CLOCK_FUNCTIONS = %w[
          identity_enforce_workforce_branch_context_version
          identity_enforce_owner_branch_context_version
        ].freeze
        BRANCH_CONTEXT_CLOCK_MIGRATION_VERSION = "20261217137400"
        IDENTITY_AUTHORITY_FUNCTIONS = (
          IDENTITY_CREDENTIAL_FUNCTIONS + IDENTITY_SESSION_FUNCTIONS +
            BRANCH_CONTEXT_CLOCK_FUNCTIONS
        ).freeze
        IDENTITY_CREDENTIAL_FUNCTION_SIGNATURES = [
          "public.identity_authenticate_credentials(uuid, varchar, varchar)",
          "public.identity_authenticate_brand_credentials(varchar, varchar, varchar)"
        ].freeze
        IDENTITY_SESSION_FUNCTION_SIGNATURES = [
          "public.identity_authenticate_session(uuid, varchar)",
          "public.identity_verify_session_csrf(uuid, uuid, varchar, varchar)",
          "public.identity_revoke_authentication_session(uuid, varchar, varchar)",
          "public.identity_revoke_all_authentication_sessions(uuid, varchar, varchar)",
          "public.identity_validate_session(uuid, varchar)",
          "public.identity_authenticate_brand_session(uuid, varchar)",
          "public.identity_select_workforce_branch(uuid, varchar, uuid)",
          "public.identity_compare_and_select_workforce_branch(uuid, varchar, uuid, integer)",
          "public.identity_validate_brand_session(uuid, varchar)",
          "public.identity_verify_brand_session_csrf(uuid, uuid, varchar, varchar)"
        ].freeze
        IDENTITY_CRYPTO_FUNCTION_SIGNATURES = [
          "public.crypt(text, text)",
          "public.digest(bytea, text)",
          "public.gen_random_bytes(integer)"
        ].freeze
        BASE_APPLICATION_OWNER_FUNCTIONS = %w[
          assert_payment_successful_total_consistent catalog_enforce_category_initial_status
          catalog_enforce_category_transition catalog_enforce_variant_initial_status
          catalog_enforce_variant_transition catalog_reject_category_scope_change
          catalog_protect_price_version_history catalog_reject_commercial_purge
          catalog_reject_product_scope_change catalog_reject_purge catalog_reject_variant_scope_change
          catalog_open_runtime_mutation catalog_lock_runtime_authorization
          catalog_runtime_authorization_is_current catalog_guard_runtime_mutation
          catalog_require_fresh_runtime_authorization
          catalog_capture_runtime_mutation_evidence catalog_runtime_mutation_evidence
          catalog_complete_runtime_mutation catalog_require_runtime_audit
          catalog_append_runtime_audit catalog_validate_runtime_audit_insert
          catalog_validate_price_creation_integrity
          catalog_validate_active_product_category catalog_validate_active_product_default
          enforce_order_payment_contract
          enforce_payment_successful_total_from_attempt enforce_payment_successful_total_from_payment
          identity_protect_user_employee_link identity_reject_history_truncate
          identity_revoke_sessions_after_user_security_change
          protect_terminal_payment_attempt_evidence workforce_protect_employee_branch_assignment
          workforce_reject_history_truncate workforce_validate_assignment_supersession
        ].freeze
        POS2E_FOUNDATION_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_preparation_item_source_evidence protect_preparation_ticket_source_evidence
          validate_preparation_item_source_evidence validate_preparation_ticket_brand
        ].freeze
        POS2E_EXECUTION_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_preparation_execution_receipt validate_preparation_execution_receipt_insert
        ].freeze
        POS2E_RECOVERY_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_preparation_dispatch_attempt_evidence
        ].freeze
        POS2E_DELIVERY_APPLICATION_OWNER_FUNCTIONS = %w[
          preparation_claim_dispatch_delivery preparation_fail_dispatch_delivery
          preparation_heartbeat_dispatch_delivery preparation_quarantine_dispatch_event
          preparation_succeed_dispatch_delivery protect_preparation_dispatch_quarantine
        ].freeze
        POS2E_TRANSITION_APPLICATION_OWNER_FUNCTIONS = %w[
          guard_preparation_runtime_transition preparation_bind_intake_snapshot
          preparation_append_intake_audit
          preparation_complete_execution_transition preparation_complete_intake_transition
          preparation_lock_order_snapshot preparation_open_execution_transition
          preparation_open_intake_transition require_preparation_delivery_context_completion
          require_preparation_transition_completion
        ].freeze
        POS2E_AUTHORITY_APPLICATION_OWNER_FUNCTIONS = %w[
          capture_preparation_settlement_context guard_preparation_settlement_handoff_insert
          preparation_create_settlement_handoff require_preparation_settlement_completion
        ].freeze
        POS2E_COMPLETION_APPLICATION_OWNER_FUNCTIONS = %w[
          preparation_dispatch_attempt_snapshot preparation_list_dispatch_candidates
          protect_preparation_dispatch_failure_evidence
        ].freeze
        POS2E_PAYMENT_AUTHORITY_APPLICATION_OWNER_FUNCTIONS = %w[
          payment_apply_settlement_transition payment_complete_settlement_transition
          payment_create_order_target payment_open_settlement_transition
          require_payment_settlement_transition_completion
        ].freeze
        POS2F_RECONCILIATION_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_payment_reconciliation_history
        ].freeze
        POS2F_BANK_SETTLEMENT_APPLICATION_OWNER_FUNCTIONS = %w[
          payment_approve_reconciliation_case payment_decide_reconciliation_case
          payment_financial_authority_is_current payment_reconciliation_reference_state
          payment_record_reconciliation_evidence
        ].freeze
        POS2F_REFUND_FOUNDATION_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_payment_refund_history
        ].freeze
        POS2F_REFUND_AUTHORITY_APPLICATION_OWNER_FUNCTIONS = %w[
          payment_append_refund_audit payment_approve_refund
          payment_record_refund_execution payment_refund_authority_is_current
          payment_refund_execution_context payment_request_refund
        ].freeze
        POS2F_ACTIVITY_APPLICATION_OWNER_FUNCTIONS = %w[
          payment_list_activity payment_review_authority_is_current
        ].freeze
        PLATFORM_ADMINISTRATION_APPLICATION_OWNER_FUNCTIONS = %w[
          platform_protect_immutable_history platform_protect_owner_governance_policy
          platform_protect_owner_governance_proposal
        ].freeze
        CASH_MANAGEMENT_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_cash_immutable_history protect_cash_record_deletion
        ].freeze
        OPERATIONAL_RECOVERY_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_operational_recovery_history guard_cancelled_order_mutation
          guard_cancelled_payment_success guard_fenced_preparation_start
        ].freeze
        ORDER_CANCELLATION_INTEGRITY_APPLICATION_OWNER_FUNCTIONS = %w[
          enforce_safe_order_cancellation_insert protect_order_cancellation_evidence
          reject_order_delete
        ].freeze
        BRAND_OWNER_OPERATIONAL_AUTHORITY_APPLICATION_OWNER_FUNCTIONS = %w[
          access_control_business_authority_is_current sync_owner_operational_actor
          sync_workforce_operational_actor
        ].freeze
        ORDER_CANCELLATION_PROTOCOL_APPLICATION_OWNER_FUNCTIONS = %w[
          order_bind_cancellation_case order_cancellation_guarded_runtime
          order_complete_cancellation_transition order_guard_cancellation_case_execution
          order_guard_cancellation_event_insert order_open_cancellation_transition
          order_require_cancellation_transition require_order_cancellation_transition_completion
        ].freeze
        ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_APPLICATION_OWNER_FUNCTIONS = %w[
          payment_order_cancellation_financial_snapshot
        ].freeze
        STAGE_B_FINANCIAL_CONTROL_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_stage_b_financial_control_history
          payment_bind_reconciliation_beneficiary_context
          enforce_bank_observer_reviewer_separation
          enforce_refund_approver_executor_separation enforce_cash_refund_custody
        ].freeze
        DAILY_CLOSING_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_daily_closing_history reporting_daily_close_authority_is_current
          reporting_daily_close_projection
        ].freeze
        BANK_BENEFICIARY_APPLICATION_OWNER_FUNCTIONS = %w[
          payments_protect_bank_beneficiary_history
        ].freeze
        OWNER_STEP_UP_BINDING_APPLICATION_OWNER_FUNCTIONS = %w[
          identity_protect_owner_step_up_assurance
        ].freeze
        TARGET_PERMISSION_APPLICATION_OWNER_FUNCTIONS = %w[
          access_control_permission_profile_authority_is_current
        ].freeze
        BRAND_ROOTED_ARCHITECTURE_APPLICATION_OWNER_FUNCTIONS = %w[
          identity_protect_current_owner_assignment
          identity_protect_owner_assignment_history
          identity_record_owner_assignment_evidence
          identity_validate_owner_assignment_decision
        ].freeze
        PERMISSION_PROFILE_AUTHORITY_APPLICATION_OWNER_FUNCTIONS = %w[
          identity_protect_legacy_authority_evidence
        ].freeze
        INACTIVE_PERMISSION_GRANT_RECONCILIATION_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_deprecated_permission_grant_evidence
        ].freeze
        APPLICATION_OWNER_FUNCTIONS = (
          BASE_APPLICATION_OWNER_FUNCTIONS +
          POS2E_FOUNDATION_APPLICATION_OWNER_FUNCTIONS +
          POS2E_EXECUTION_APPLICATION_OWNER_FUNCTIONS +
          POS2E_RECOVERY_APPLICATION_OWNER_FUNCTIONS +
          POS2E_DELIVERY_APPLICATION_OWNER_FUNCTIONS +
          POS2E_TRANSITION_APPLICATION_OWNER_FUNCTIONS +
          POS2E_AUTHORITY_APPLICATION_OWNER_FUNCTIONS +
          POS2E_COMPLETION_APPLICATION_OWNER_FUNCTIONS +
          POS2E_PAYMENT_AUTHORITY_APPLICATION_OWNER_FUNCTIONS +
          POS2F_RECONCILIATION_APPLICATION_OWNER_FUNCTIONS +
          POS2F_BANK_SETTLEMENT_APPLICATION_OWNER_FUNCTIONS +
          POS2F_REFUND_FOUNDATION_APPLICATION_OWNER_FUNCTIONS +
          POS2F_REFUND_AUTHORITY_APPLICATION_OWNER_FUNCTIONS +
          POS2F_ACTIVITY_APPLICATION_OWNER_FUNCTIONS +
          PLATFORM_ADMINISTRATION_APPLICATION_OWNER_FUNCTIONS +
          CASH_MANAGEMENT_APPLICATION_OWNER_FUNCTIONS +
          OPERATIONAL_RECOVERY_APPLICATION_OWNER_FUNCTIONS +
          ORDER_CANCELLATION_INTEGRITY_APPLICATION_OWNER_FUNCTIONS +
          BRAND_OWNER_OPERATIONAL_AUTHORITY_APPLICATION_OWNER_FUNCTIONS +
          ORDER_CANCELLATION_PROTOCOL_APPLICATION_OWNER_FUNCTIONS +
          ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_APPLICATION_OWNER_FUNCTIONS +
          STAGE_B_FINANCIAL_CONTROL_APPLICATION_OWNER_FUNCTIONS +
          DAILY_CLOSING_APPLICATION_OWNER_FUNCTIONS +
          BANK_BENEFICIARY_APPLICATION_OWNER_FUNCTIONS +
          OWNER_STEP_UP_BINDING_APPLICATION_OWNER_FUNCTIONS +
          TARGET_PERMISSION_APPLICATION_OWNER_FUNCTIONS +
          BRAND_ROOTED_ARCHITECTURE_APPLICATION_OWNER_FUNCTIONS +
          PERMISSION_PROFILE_AUTHORITY_APPLICATION_OWNER_FUNCTIONS +
          INACTIVE_PERMISSION_GRANT_RECONCILIATION_APPLICATION_OWNER_FUNCTIONS
        ).freeze
        POS2D_COMMERCIAL_EVIDENCE_MIGRATION_VERSION = "20261204121000".freeze
        POS2D_EMPTY_DRAFT_HARDENING_MIGRATION_VERSION = "20261204123000".freeze
        POS2D_REPRICING_EVIDENCE_MIGRATION_VERSION = "20261204124000".freeze
        POS2D_PERMANENT_IDENTITY_MIGRATION_VERSION = "20261204126000".freeze
        POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION = "20261204127000".freeze
        POS2E_FOUNDATION_MIGRATION_VERSION = "20261205100000".freeze
        POS2E_SYSTEM_AUDIT_MIGRATION_VERSION = "20261205101000".freeze
        POS2E_EXECUTION_EVIDENCE_MIGRATION_VERSION = "20261205103000".freeze
        POS2E_RECOVERY_HARDENING_MIGRATION_VERSION = "20261205104000".freeze
        POS2E_DELIVERY_LEASE_MIGRATION_VERSION = "20261205105000".freeze
        POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION = "20261205106000".freeze
        POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION = "20261205107000".freeze
        POS2E_AUTHORITY_COMPLETION_MIGRATION_VERSION = "20261205108000".freeze
        POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION = "20261205109000".freeze
        POS2E_CANONICAL_PAYMENT_AUDIT_MIGRATION_VERSION = "20261205110000".freeze
        POS2F_RECONCILIATION_MIGRATION_VERSION = "20261205111000".freeze
        POS2F_BANK_SETTLEMENT_MIGRATION_VERSION = "20261205112000".freeze
        POS2F_REFUND_FOUNDATION_MIGRATION_VERSION = "20261205113000".freeze
        POS2F_REFUND_AUTHORITY_MIGRATION_VERSION = "20261205114000".freeze
        POS2F_ACTIVITY_MIGRATION_VERSION = "20261205115000".freeze
        PLATFORM_ADMINISTRATION_MIGRATION_VERSION = "20261206150000".freeze
        PLATFORM_ADMINISTRATION_LIFECYCLE_MIGRATION_VERSION = "20261206152000".freeze
        CASH_MANAGEMENT_MIGRATION_VERSION = "20261212011000".freeze
        CASH_MANAGEMENT_CONTROLS_MIGRATION_VERSION = "20261212011100".freeze
        OPERATIONAL_RECOVERY_MIGRATION_VERSION = "20261212012000".freeze
        ORDER_CANCELLATION_INTEGRITY_MIGRATION_VERSION = "20261217131000".freeze
        BRAND_OWNER_OPERATIONAL_AUTHORITY_MIGRATION_VERSION = "20261217132000".freeze
        ORDER_CANCELLATION_PROTOCOL_MIGRATION_VERSION = "20261217133000".freeze
        ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_MIGRATION_VERSION = "20261217135000".freeze
        STAGE_B_FINANCIAL_CONTROLS_MIGRATION_VERSION = "20261212013000".freeze
        DAILY_CLOSING_MIGRATION_VERSION = "20261212014000".freeze
        NONRENEWING_IDENTITY_SESSION_MIGRATION_VERSION = "20261214190000".freeze
        PLATFORM_ROOT_PIN_TOTP_MIGRATION_VERSION = "20261214200000".freeze
        BRAND_ACCOUNTS_AND_PERMISSIONS_MIGRATION_VERSION = "20261214210000".freeze
        OWNER_PASSWORD_ASSURANCE_MIGRATION_VERSION = "20261214220000".freeze
        BRAND_WORKFORCE_AUTHENTICATION_MIGRATION_VERSION = "20261214230000".freeze
        TARGET_PERMISSION_AUTHORITY_MIGRATION_VERSION = "20261214270000".freeze
        BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION = "20261216120000".freeze
        PERMISSION_PROFILE_AUTHORITY_CONTRACT_MIGRATION_VERSION = "20261216170000".freeze
        INACTIVE_PERMISSION_GRANT_RECONCILIATION_MIGRATION_VERSION = "20261216180000".freeze
        PLATFORM_ROOT_MANAGED_DEVICE_MIGRATION_VERSION = "20261217137300".freeze
        PREPARATION_VISIBILITY_RECOVERY_MIGRATION_VERSION = "20261218110100".freeze
        BANK_BENEFICIARY_MIGRATION_VERSION = "20261213012000".freeze
        OWNER_STEP_UP_BINDING_MIGRATION_VERSION = "20261213014000".freeze
        STAGE_C_FRONTLINE_OPERATIONS_MIGRATION_VERSION = "20261213020000".freeze
        STAGE_C_APPLICATION_OWNER_FUNCTIONS = %w[protect_stage_c_history].freeze
        STAGE_D_INVENTORY_MIGRATION_VERSION = "20261213030000".freeze
        STAGE_D_APPLICATION_OWNER_FUNCTIONS = %w[protect_stage_d_history].freeze
        STAGE_E_GROWTH_MIGRATION_VERSION = "20261213040000".freeze
        STAGE_E_ORDER_COMPATIBILITY_MIGRATION_VERSION = "20261213040300".freeze
        STAGE_E_APPLICATION_OWNER_FUNCTIONS = %w[protect_stage_e_evidence].freeze
        STAGE_E_ORDER_COMPATIBILITY_APPLICATION_OWNER_FUNCTIONS = %w[
          maintain_stage_e_order_totals
        ].freeze
        STAGE_E_RUNTIME_MUTABLE_TABLES = %w[
          branch_operational_profiles customer_phone_admissions customer_privacy_cases
          customer_profiles loyalty_accounts loyalty_adjustment_requests
        ].freeze
        STAGE_E_RUNTIME_APPEND_ONLY_TABLES = %w[
          customer_consent_events customer_data_access_events customer_service_notes
          loyalty_ledger_entries order_loyalty_redemptions
        ].freeze
        POS2D_BASE_APPLICATION_OWNER_FUNCTIONS = %w[
          enforce_order_item_contract protect_confirmed_order_item_evidence
          protect_order_operation_receipt
        ].freeze
        POS2D_OWNERSHIP_APPLICATION_OWNER_FUNCTIONS = %w[protect_order_item_ownership].freeze
        POS2D_REPRICING_APPLICATION_OWNER_FUNCTIONS = %w[
          protect_order_repricing_acceptance validate_order_repricing_acceptance_insert
        ].freeze
        POS2D_PERMANENT_IDENTITY_APPLICATION_OWNER_FUNCTIONS = %w[
          claim_order_item_identity protect_order_commercial_schema_version
          retire_order_item_identity
        ].freeze
        POS2D_TRANSITION_APPLICATION_OWNER_FUNCTIONS = %w[
          capture_order_audit_transition capture_order_commercial_transition
          capture_order_item_removal order_catalog_terms_are_eligible
          order_complete_commercial_transition order_commercial_transition_evidence
          order_open_commercial_transition require_order_commercial_transition_completion
          protect_order_creation_identity require_order_transition_context_completion
          validate_new_order_item_catalog_terms validate_order_operation_receipt_insert
        ].freeze
        POS2D_APPLICATION_OWNER_FUNCTIONS = (
          POS2D_BASE_APPLICATION_OWNER_FUNCTIONS +
          POS2D_OWNERSHIP_APPLICATION_OWNER_FUNCTIONS +
          POS2D_REPRICING_APPLICATION_OWNER_FUNCTIONS +
          POS2D_PERMANENT_IDENTITY_APPLICATION_OWNER_FUNCTIONS +
          POS2D_TRANSITION_APPLICATION_OWNER_FUNCTIONS
        ).freeze
        AUDIT_APPEND_SIGNATURE = (<<~SQL).gsub(/\s+/, " ").strip.freeze
          public.audit_evidence_append_brand_event(
            uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, timestamptz,
            uuid, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
          )
        SQL
        AUDIT_SYSTEM_APPEND_SIGNATURE = (<<~SQL).gsub(/\s+/, " ").strip.freeze
          public.audit_evidence_append_system_brand_event(
            uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, timestamptz,
            varchar, smallint, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
          )
        SQL
        BASE_RUNTIME_READ_ONLY_TABLES = %w[
          authentication_sessions branches brands employee_branch_assignments
          user_employee_links users
        ].freeze
        RUNTIME_UPDATE_ONLY_TABLES = [].freeze
        BASE_RUNTIME_MUTABLE_TABLES = %w[
          employees orders outbox_events payment_attempts
          payment_review_cases payments preparation_dispatch_attempts preparation_dispatches
        ].freeze
        PLATFORM_ADMINISTRATION_RUNTIME_MUTABLE_TABLES = %w[
          owner_brand_assignments owner_authentication_sessions owner_identities
          platform_root_authentication_sessions platform_root_identities
          platform_root_recovery_approvals platform_root_recovery_materials
          platform_root_recovery_requests platform_root_step_up_assurances
          platform_root_webauthn_ceremonies platform_root_webauthn_credentials
          platform_support_access_grants platform_notifications
          platform_notification_delivery_attempts platform_notification_email_deliveries
          platform_notification_provider_events platform_notification_suppressions
          workforce_access_invitations
        ].freeze
        PLATFORM_ROOT_PIN_TOTP_RUNTIME_MUTABLE_TABLES = %w[
          platform_root_recovery_ceremonies platform_root_recovery_credentials
        ].freeze
        BRAND_ACCOUNTS_AND_PERMISSIONS_RUNTIME_MUTABLE_TABLES = %w[
          owner_brand_assignments permission_grants permission_profile_revisions
          permission_profiles report_permission_grants workforce_branch_memberships
        ].freeze
        OWNER_PASSWORD_ASSURANCE_RUNTIME_MUTABLE_TABLES = %w[
          owner_password_reauthentications
        ].freeze
        PLATFORM_ADMINISTRATION_LIFECYCLE_RUNTIME_MUTABLE_TABLES = %w[
          workforce_invitation_delegations
        ].freeze
        PLATFORM_ADMINISTRATION_RUNTIME_APPEND_ONLY_TABLES = %w[
          platform_administration_events
        ].freeze
        PLATFORM_ROOT_MANAGED_DEVICE_RUNTIME_READ_ONLY_TABLES = %w[
          platform_root_managed_devices
        ].freeze
        PLATFORM_ROOT_MANAGED_DEVICE_RUNTIME_APPEND_ONLY_TABLES = %w[
          platform_root_device_proofs
        ].freeze
        PLATFORM_ADMINISTRATION_RUNTIME_INSERT_TABLES = %w[
          employee_branch_assignments user_employee_links users
        ].freeze
        BRAND_ROOTED_ARCHITECTURE_RUNTIME_MUTABLE_TABLES = %w[
          owner_assignment_proposals owner_invitations
        ].freeze
        BRAND_ROOTED_ARCHITECTURE_RUNTIME_APPEND_ONLY_TABLES = %w[
          owner_assignment_decisions
        ].freeze
        BRAND_ROOTED_ARCHITECTURE_RUNTIME_READ_ONLY_TABLES = %w[
          owner_assignment_history owner_governance_policies
        ].freeze
        BRAND_ROOTED_ARCHITECTURE_APPLICATION_PRIVATE_TABLES = %w[
          owner_recovery_grants
        ].freeze
        PERMISSION_PROFILE_AUTHORITY_APPLICATION_PRIVATE_TABLES = %w[
          legacy_business_action_assurances legacy_business_authentication_events
          legacy_business_webauthn_accounts legacy_business_webauthn_ceremonies
          legacy_business_webauthn_credentials legacy_role_assignments
          legacy_session_mfa_assurances workforce_authority_migration_exceptions
        ].freeze
        RUNTIME_MUTABLE_TABLES = (BASE_RUNTIME_MUTABLE_TABLES + %w[
          preparation_items preparation_tickets
        ]).freeze
        RUNTIME_DELETABLE_TABLES = %w[order_items].freeze
        RUNTIME_APPEND_ONLY_TABLES = %w[order_operation_receipts order_repricing_acceptances].freeze
        STAGE_C_RUNTIME_MUTABLE_TABLES = %w[
          operations_print_jobs preparation_handoffs
        ].freeze
        STAGE_C_RUNTIME_APPEND_ONLY_TABLES = %w[
          catalog_branch_availability_events operations_print_job_events
          order_table_reference_changes preparation_handoff_events
        ].freeze
        STAGE_D_RUNTIME_MUTABLE_TABLES = %w[
          inventory_positions inventory_recipe_versions inventory_stocktakes
        ].freeze
        STAGE_D_RUNTIME_APPEND_ONLY_TABLES = %w[
          inventory_audit_events inventory_consumption_lines inventory_consumptions
          inventory_goods_receipt_lines inventory_goods_receipts inventory_materials
          inventory_movements inventory_recipe_components inventory_stocktake_lines
          inventory_suppliers inventory_waste_events
        ].freeze
        CATALOG_RUNTIME_GUARDED_TABLES = %w[
          catalog_branch_assortments catalog_branch_menus catalog_modifier_applications
          catalog_modifier_groups catalog_modifier_options catalog_price_versions categories
          product_variants products
        ].freeze
        BASE_APPLICATION_PRIVATE_TABLES = %w[
          catalog_runtime_mutation_contexts catalog_runtime_pending_audits
        ].freeze
        PREPARATION_VISIBILITY_APPLICATION_PRIVATE_TABLES = %w[
          orders_preparation_visibility_backfill_runs orders_preparation_visibility_sources
        ].freeze
        PREPARATION_VISIBILITY_APPLICATION_OWNER_FUNCTIONS = %w[
          fill_preparation_order_visibility_snapshot orders_publish_preparation_visibility_source
        ].freeze
        ORDER_RUNTIME_FUNCTIONS = %w[
          assert_payment_successful_total_consistent
          order_open_commercial_transition order_commercial_transition_evidence
          order_complete_commercial_transition
          order_open_cancellation_transition order_complete_cancellation_transition
        ].freeze
        BASE_ORDER_RUNTIME_FUNCTION_SIGNATURES = [
          "public.assert_payment_successful_total_consistent(uuid)",
          "public.order_open_commercial_transition(" \
            "varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar, " \
            "uuid, uuid, uuid, timestamptz, varchar, varchar)",
          "public.order_commercial_transition_evidence(uuid)",
          "public.order_complete_commercial_transition(uuid, uuid)"
        ].freeze
        ORDER_CANCELLATION_RUNTIME_FUNCTION_SIGNATURES = [
          "public.order_open_cancellation_transition(" \
            "varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar, " \
            "uuid, uuid, uuid, timestamptz, varchar, varchar, uuid)",
          "public.order_complete_cancellation_transition(uuid)"
        ].freeze
        ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_FUNCTION_SIGNATURE =
          "public.payment_order_cancellation_financial_snapshot(" \
            "varchar, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
            "timestamptz, uuid)".freeze
        CATALOG_RUNTIME_FUNCTIONS = %w[
          catalog_open_runtime_mutation catalog_lock_runtime_authorization
          catalog_runtime_mutation_evidence catalog_complete_runtime_mutation
          catalog_append_runtime_audit
        ].freeze
        RUNTIME_PURGEABLE_TABLES = %w[
          solid_queue_batch_executions solid_queue_batches solid_queue_blocked_executions
          solid_queue_claimed_executions solid_queue_failed_executions solid_queue_jobs solid_queue_pauses
          solid_queue_processes solid_queue_ready_executions solid_queue_recurring_executions
          solid_queue_recurring_tasks solid_queue_scheduled_executions solid_queue_semaphores
        ].freeze
        RUNTIME_SEQUENCES = %w[
          solid_queue_batch_executions_id_seq solid_queue_batches_id_seq
          solid_queue_blocked_executions_id_seq solid_queue_claimed_executions_id_seq
          solid_queue_failed_executions_id_seq solid_queue_jobs_id_seq solid_queue_pauses_id_seq
          solid_queue_processes_id_seq solid_queue_ready_executions_id_seq
          solid_queue_recurring_executions_id_seq solid_queue_recurring_tasks_id_seq
          solid_queue_scheduled_executions_id_seq solid_queue_semaphores_id_seq
        ].freeze
        PREPARATION_WORKER_READ_TABLES = %w[
          branches brands brands orders order_items
        ].freeze
        PREPARATION_WORKER_INTAKE_TABLE_PRIVILEGES = {
          "outbox_events" => %w[SELECT UPDATE],
          "preparation_dispatches" => %w[SELECT UPDATE],
          "preparation_dispatch_attempts" => %w[SELECT],
          "preparation_tickets" => %w[INSERT SELECT],
          "preparation_items" => %w[INSERT SELECT],
          "preparation_dispatch_quarantines" => %w[SELECT]
        }.freeze
        PREPARATION_RUNTIME_INSERT_TABLES = %w[outbox_events preparation_dispatches].freeze
        PREPARATION_RUNTIME_UPDATE_TABLES = %w[preparation_items preparation_tickets].freeze
        PREPARATION_RUNTIME_READ_TABLES = %w[
          outbox_events preparation_dispatch_attempts preparation_dispatch_quarantines
          preparation_dispatches
        ].freeze
        PREPARATION_WORKER_FUNCTION_SIGNATURES = [
          "public.preparation_claim_dispatch_delivery(" \
            "uuid, uuid, uuid, varchar, timestamptz, integer, timestamptz)",
          "public.preparation_heartbeat_dispatch_delivery(uuid, uuid, timestamptz, timestamptz)",
          "public.preparation_succeed_dispatch_delivery(uuid, uuid, timestamptz)",
          "public.preparation_fail_dispatch_delivery(" \
            "uuid, uuid, varchar, varchar, uuid, timestamptz, timestamptz)",
          "public.preparation_quarantine_dispatch_event(uuid, varchar, uuid, uuid, timestamptz)",
          "public.preparation_open_intake_transition(uuid, uuid, uuid, uuid)",
          "public.preparation_bind_intake_snapshot(uuid, varchar)",
          "public.preparation_append_intake_audit(" \
            "uuid, uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, " \
            "timestamptz, varchar, smallint, uuid, uuid, uuid, varchar, uuid, varchar, jsonb)",
          "public.preparation_complete_intake_transition(uuid, uuid)",
          "public.preparation_lock_order_snapshot(uuid)"
        ].freeze
        PREPARATION_AUTHORITY_WORKER_FUNCTION_SIGNATURES = [
          "public.preparation_claim_dispatch_delivery(uuid, uuid, uuid, varchar)",
          "public.preparation_heartbeat_dispatch_delivery(uuid, uuid)",
          "public.preparation_succeed_dispatch_delivery(uuid, uuid)",
          "public.preparation_fail_dispatch_delivery(uuid, uuid, varchar, varchar, uuid, varchar)",
          "public.preparation_quarantine_dispatch_event(uuid)",
          "public.preparation_open_intake_transition(uuid, uuid, uuid, uuid)",
          "public.preparation_bind_intake_snapshot(uuid, varchar)",
          "public.preparation_append_intake_audit(" \
            "uuid, uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, " \
            "timestamptz, varchar, smallint, uuid, uuid, uuid, varchar, uuid, varchar, jsonb)",
          "public.preparation_complete_intake_transition(uuid, uuid)",
          "public.preparation_lock_order_snapshot(uuid)"
        ].freeze
        PREPARATION_COMPLETION_WORKER_FUNCTION_SIGNATURES = (
          PREPARATION_AUTHORITY_WORKER_FUNCTION_SIGNATURES + [
            "public.preparation_list_dispatch_candidates(timestamptz, integer)",
            "public.preparation_dispatch_attempt_snapshot(uuid, uuid)"
          ]
        ).freeze
        PREPARATION_RUNTIME_FUNCTION_SIGNATURES = [
          "public.preparation_open_execution_transition(" \
            "varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar, " \
            "uuid, uuid, uuid, timestamptz, varchar, varchar, jsonb)",
          "public.preparation_complete_execution_transition(uuid, uuid)"
        ].freeze
        PREPARATION_SETTLEMENT_FUNCTION_SIGNATURE =
          "public.preparation_create_settlement_handoff(uuid)".freeze
        PAYMENT_RUNTIME_FUNCTION_SIGNATURES = [
          "public.payment_open_settlement_transition(" \
            "varchar, uuid, uuid, bigint, varchar, varchar, uuid, uuid, uuid, uuid, " \
            "uuid, varchar, varchar, uuid, uuid, uuid, uuid, timestamptz)",
          "public.payment_apply_settlement_transition(" \
            "uuid, uuid, varchar, varchar, bigint, bigint, varchar, varchar, uuid, " \
            "timestamptz, varchar, varchar, bigint, bigint, timestamptz)",
          "public.payment_complete_settlement_transition(uuid, uuid)",
          "public.payment_create_order_target(uuid, bigint, varchar, timestamptz)"
        ].freeze
        POS2F_BANK_RUNTIME_FUNCTION_SIGNATURES = [
          "public.payment_open_settlement_transition(" \
            "varchar, uuid, uuid, bigint, varchar, varchar, uuid, uuid, uuid, uuid, " \
            "uuid, varchar, varchar, uuid, uuid, uuid, uuid, timestamptz, varchar, uuid)",
          "public.payment_apply_settlement_transition(" \
            "uuid, uuid, varchar, varchar, bigint, bigint, varchar, varchar, uuid, " \
            "timestamptz, varchar, varchar, bigint, bigint, timestamptz)",
          "public.payment_complete_settlement_transition(uuid, uuid)",
          "public.payment_create_order_target(uuid, bigint, varchar, timestamptz)",
          "public.payment_reconciliation_reference_state(" \
            "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
            "timestamptz, uuid, varchar)",
          "public.payment_record_reconciliation_evidence(" \
            "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
            "timestamptz, uuid, uuid, uuid, varchar, varchar, bigint, varchar, varchar, " \
            "varchar, varchar, uuid, timestamptz, timestamptz)",
          "public.payment_approve_reconciliation_case(" \
            "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
            "timestamptz, uuid, uuid, varchar, timestamptz)",
          "public.payment_decide_reconciliation_case(" \
            "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
            "timestamptz, uuid, uuid, varchar, varchar, varchar, timestamptz)"
        ].freeze
        POS2F_REFUND_RUNTIME_FUNCTION_SIGNATURES = (
          POS2F_BANK_RUNTIME_FUNCTION_SIGNATURES + [
            "public.payment_request_refund(" \
              "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
              "timestamptz, uuid, uuid, uuid, bigint, varchar, varchar, varchar, timestamptz)",
            "public.payment_approve_refund(" \
              "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
              "timestamptz, uuid, uuid, varchar, timestamptz)",
            "public.payment_refund_execution_context(" \
              "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
              "timestamptz, uuid, uuid)",
            "public.payment_record_refund_execution(" \
              "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
              "timestamptz, uuid, uuid, uuid, varchar, varchar, varchar, varchar, varchar, " \
              "timestamptz)"
          ]
        ).freeze
        POS2F_ACTIVITY_RUNTIME_FUNCTION_SIGNATURES = (
          POS2F_REFUND_RUNTIME_FUNCTION_SIGNATURES + [
            "public.payment_list_activity(" \
              "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
              "timestamptz, uuid, timestamptz, varchar, uuid, integer)"
          ]
        ).freeze
        STAGE_B_PAYMENT_RUNTIME_FUNCTION_SIGNATURES = (
          POS2F_ACTIVITY_RUNTIME_FUNCTION_SIGNATURES + [
            "public.payment_bind_reconciliation_beneficiary_context(" \
              "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
              "timestamptz, uuid, integer, varchar, timestamptz)"
          ]
        ).freeze
        DAILY_CLOSING_RUNTIME_FUNCTION_SIGNATURE = (
          "public.reporting_daily_close_projection(" \
            "varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid, " \
              "timestamptz, integer, date, timestamptz)"
        ).freeze
        MIGRATION_METADATA_TABLES = %w[ar_internal_metadata schema_migrations].freeze
        RESTORE_TABLE_PRIVILEGES = {
          "targets" => %w[SELECT],
          "generations" => %w[SELECT],
          "attempts" => %w[SELECT],
          "evidence" => %w[SELECT],
          "transitions" => %w[SELECT]
        }.freeze
        RESTORE_TABLES = RESTORE_TABLE_PRIVILEGES.keys.freeze
        RESTORE_FUNCTIONS = %w[
          assert_complete_evidence complete_attempt create_generation enforce_attempt_transition
          enforce_generation_transition enforce_target_transition promote_attempt record_evidence reject_mutation
          schema_version start_attempt transition_attempt
        ].freeze
        RESTORE_CONTROLLER_FUNCTIONS = %w[
          complete_attempt create_generation promote_attempt record_evidence start_attempt transition_attempt
        ].freeze
        RESTORE_SEQUENCES = %w[transitions_sequence_seq].freeze

        def initialize(connection:, manifest:, verifier: nil)
          @connection = connection
          @manifest = manifest
          @verifier = verifier || Verifier.new(connection:, manifest:)
        end

        def apply!(failure_injector: nil)
          ensure_idle!
          connection.exec("BEGIN")
          reconcile_roles!
          failure_injector&.call(:after_roles)
          ensure_prerequisites!
          reconcile_ownership!
          failure_injector&.call(:after_ownership)
          reconcile_privileges!
          reconcile_default_privileges!(include_restore_schema: true)
          failure_injector&.call(:before_verification)
          verifier.verify!
          connection.exec("COMMIT")
          true
        rescue StandardError
          connection.exec("ROLLBACK") unless connection.transaction_status == PG::PQTRANS_IDLE
          raise
        end

        def bootstrap!(failure_injector: nil)
          ensure_idle!
          connection.exec("BEGIN")
          reconcile_roles!
          failure_injector&.call(:after_roles)
          reconcile_bootstrap_privileges!
          reconcile_default_privileges!(include_restore_schema: false)
          failure_injector&.call(:before_verification)
          verifier.verify_bootstrap!
          connection.exec("COMMIT")
          true
        rescue StandardError
          connection.exec("ROLLBACK") unless connection.transaction_status == PG::PQTRANS_IDLE
          raise
        end

        private

        attr_reader :connection, :manifest, :verifier

        def reconcile_roles!
          manifest.roles.each do |kind, name|
            create_role!(name, login: manifest.login_roles.key?(kind)) unless role_exists?(name)
            alter_role!(name, login: manifest.login_roles.key?(kind))
          end
          reconcile_memberships!
        end

        def create_role!(name, login:)
          connection.exec(<<~SQL)
            CREATE ROLE #{identifier(name)}
              #{login ? "LOGIN" : "NOLOGIN"} NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE
              NOREPLICATION NOBYPASSRLS
          SQL
        end

        def alter_role!(name, login:)
          connection.exec(<<~SQL)
            ALTER ROLE #{identifier(name)}
              #{login ? "LOGIN" : "NOLOGIN"} NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE
              NOREPLICATION NOBYPASSRLS CONNECTION LIMIT -1;
            ALTER ROLE #{identifier(name)} RESET ALL;
            ALTER ROLE #{identifier(name)} IN DATABASE #{identifier(connection.db)} RESET ALL;
          SQL
        end

        def reconcile_memberships!
          managed_memberships.each do |membership|
            connection.exec(<<~SQL)
              REVOKE #{identifier(membership.fetch("granted_role"))}
                FROM #{identifier(membership.fetch("member"))} CASCADE
            SQL
          end
          manifest.expected_memberships.each do |member, expected_roles|
            expected_roles.each do |granted_role|
              connection.exec(<<~SQL)
                GRANT #{identifier(granted_role)} TO #{identifier(member)}
                  WITH INHERIT FALSE, SET TRUE, ADMIN FALSE
              SQL
            end
          end
        end

        def ensure_prerequisites!
          missing_audit_tables = AUDIT_TABLES - relation_names("public", kind: "table")
          current_restore_tables = relation_names("restore_control", kind: "table")
          missing_restore_tables = RESTORE_TABLES - current_restore_tables
          unclassified_restore_tables = current_restore_tables - RESTORE_TABLES
          current_public_sequences = relation_names("public", kind: "sequence")
          missing_public_sequences = RUNTIME_SEQUENCES - current_public_sequences
          unclassified_public_sequences = current_public_sequences - RUNTIME_SEQUENCES
          current_restore_sequences = relation_names("restore_control", kind: "sequence")
          missing_restore_sequences = RESTORE_SEQUENCES - current_restore_sequences
          unclassified_restore_sequences = current_restore_sequences - RESTORE_SEQUENCES
          expected_public_functions = AUDIT_OWNER_FUNCTIONS + identity_authority_functions +
            [ AUDIT_APPEND_FUNCTION, AUDIT_CATALOG_RECEIPT_FUNCTION,
              AUDIT_CATALOG_REGISTRATION_FUNCTION,
              AUDIT_CATALOG_REPLAY_FUNCTION ] + application_owner_functions +
            pos2d_application_owner_functions
          if migration_applied?(POS2E_SYSTEM_AUDIT_MIGRATION_VERSION)
            expected_public_functions << AUDIT_SYSTEM_APPEND_FUNCTION
          end
          if migration_applied?(POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            expected_public_functions.concat(AUDIT_PREPARATION_RECEIPT_FUNCTIONS)
          end
          if migration_applied?(POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)
            expected_public_functions << AUDIT_ORDER_TRANSITION_RECEIPT_FUNCTION
          end
          if migration_applied?(POS2E_CANONICAL_PAYMENT_AUDIT_MIGRATION_VERSION)
            expected_public_functions << AUDIT_PAYMENT_SETTLEMENT_RECEIPT_FUNCTION
          end
          if migration_applied?(POS2F_BANK_SETTLEMENT_MIGRATION_VERSION)
            expected_public_functions << AUDIT_BANK_SETTLEMENT_RECEIPT_FUNCTION
          end
          current_public_functions = function_names("public")
          missing_functions = expected_public_functions - current_public_functions
          unclassified_public_functions = current_public_functions - expected_public_functions
          current_restore_functions = function_names("restore_control")
          missing_restore_functions = RESTORE_FUNCTIONS - current_restore_functions
          unclassified_restore_functions = current_restore_functions - RESTORE_FUNCTIONS
          unclassified_public_relation_kinds = unsupported_relation_names("public")
          unclassified_restore_relation_kinds = unsupported_relation_names("restore_control")
          expected_public_tables = AUDIT_TABLES + runtime_read_only_tables +
            runtime_update_only_tables + runtime_mutable_tables +
            preparation_runtime_insert_tables +
            runtime_deletable_tables + runtime_append_only_tables +
            CATALOG_RUNTIME_GUARDED_TABLES +
            application_private_tables + RUNTIME_PURGEABLE_TABLES +
            MIGRATION_METADATA_TABLES
          current_public_tables = relation_names("public", kind: "table")
          missing_public_tables = expected_public_tables - current_public_tables
          unclassified_public_tables = current_public_tables - expected_public_tables
          missing = missing_audit_tables + missing_restore_tables + missing_functions + missing_public_tables +
            missing_public_sequences + missing_restore_sequences + missing_restore_functions
          unless unclassified_public_tables.empty?
            raise PrerequisiteMissing,
              "database security manifest does not classify tables: #{unclassified_public_tables.sort.join(', ')}"
          end
          unless unclassified_public_relation_kinds.empty?
            raise PrerequisiteMissing,
              "database security manifest does not classify relation kinds: " \
                "#{unclassified_public_relation_kinds.sort.join(', ')}"
          end
          unless unclassified_public_functions.empty?
            raise PrerequisiteMissing,
              "database security manifest does not classify functions: #{unclassified_public_functions.sort.join(', ')}"
          end
          unclassified_restore_objects = unclassified_restore_tables + unclassified_restore_sequences +
            unclassified_restore_functions + unclassified_restore_relation_kinds
          unless unclassified_restore_objects.empty?
            raise PrerequisiteMissing,
              "database security manifest does not classify restore objects: #{unclassified_restore_objects.sort.join(', ')}"
          end
          unless unclassified_public_sequences.empty?
            raise PrerequisiteMissing,
              "database security manifest does not classify sequences: #{unclassified_public_sequences.sort.join(', ')}"
          end
          return if missing.empty?

          raise PrerequisiteMissing, "database security prerequisites are missing: #{missing.sort.join(', ')}"
        end

        def reconcile_ownership!
          public_relations.each do |relation|
            owner = AUDIT_TABLES.include?(relation.fetch("name")) ? :audit_owner : :application_owner
            connection.exec(<<~SQL)
              ALTER #{relation.fetch("type")} #{qualified("public", relation.fetch("name"))}
              OWNER TO #{identifier(manifest.fetch(owner))}
            SQL
          end
          public_functions.each do |function|
            owner = function_owner(function.fetch("name"))
            connection.exec(<<~SQL)
              ALTER FUNCTION #{function.fetch("identity")}
              OWNER TO #{identifier(manifest.fetch(owner))}
            SQL
          end
          connection.exec("ALTER SCHEMA restore_control OWNER TO #{identifier(manifest.fetch(:restore_owner))}")
          restore_relations.each do |relation|
            connection.exec(<<~SQL)
              ALTER #{relation.fetch("type")} #{qualified("restore_control", relation.fetch("name"))}
              OWNER TO #{identifier(manifest.fetch(:restore_owner))}
            SQL
          end
          restore_functions.each do |function|
            connection.exec(<<~SQL)
              ALTER FUNCTION #{function.fetch("identity")}
              OWNER TO #{identifier(manifest.fetch(:restore_owner))}
            SQL
          end
        end

        def reconcile_privileges!
          revoke_explicit_object_privileges!
          revocable_roles = manifest.roles.values - manifest.owners.values
          managed_grantees = [ "PUBLIC", *revocable_roles ].map do |role|
            role == "PUBLIC" ? role : identifier(role)
          end.join(", ")
          all_managed_grantees = [ "PUBLIC", *manifest.roles.values ].map do |role|
            role == "PUBLIC" ? role : identifier(role)
          end.join(", ")
          restore_schema_grantees = [ "PUBLIC", *(manifest.roles.values - [ manifest.fetch(:restore_owner) ]) ].map do |role|
            role == "PUBLIC" ? role : identifier(role)
          end.join(", ")
          database = identifier(connection.db)
          connection.exec(<<~SQL)
            REVOKE ALL ON DATABASE #{database} FROM #{all_managed_grantees};
            GRANT CONNECT ON DATABASE #{database}
              TO #{identifier(manifest.fetch(:migration_executor))};
            GRANT CONNECT ON DATABASE #{database}
              TO #{identifier(manifest.fetch(:runtime))},
                 #{identifier(manifest.fetch(:preparation_worker))},
                 #{identifier(manifest.fetch(:identity_authentication_executor))},
                 #{identifier(manifest.fetch(:restore_controller))},
                 #{identifier(manifest.fetch(:backup_reader))};

            REVOKE ALL ON SCHEMA public FROM #{all_managed_grantees};
            GRANT USAGE, CREATE ON SCHEMA public
              TO #{identifier(manifest.fetch(:application_owner))},
                 #{identifier(manifest.fetch(:audit_owner))},
                 #{identifier(manifest.fetch(:audit_function_owner))};
            GRANT USAGE ON SCHEMA public
              TO #{identifier(manifest.fetch(:migration_executor))},
                 #{identifier(manifest.fetch(:runtime))},
                 #{identifier(manifest.fetch(:preparation_worker))},
                 #{identifier(manifest.fetch(:identity_authentication_executor))},
                 #{identifier(manifest.fetch(:identity_function_owner))},
                 #{identifier(manifest.fetch(:audit_reader))},
                 #{identifier(manifest.fetch(:backup_reader))};

            REVOKE ALL ON ALL TABLES IN SCHEMA public FROM #{managed_grantees};
            REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM #{managed_grantees};
            REVOKE ALL ON SCHEMA restore_control FROM #{restore_schema_grantees};
            GRANT USAGE ON SCHEMA restore_control
              TO #{identifier(manifest.fetch(:migration_executor))},
                 #{identifier(manifest.fetch(:restore_controller))},
                 #{identifier(manifest.fetch(:restore_reader))};
            REVOKE ALL ON ALL TABLES IN SCHEMA restore_control FROM #{managed_grantees};
            REVOKE ALL ON ALL SEQUENCES IN SCHEMA restore_control FROM #{managed_grantees};
          SQL
          revoke_cross_owner_relation_privileges!(public_relations, schema: "public")
          revoke_cross_owner_relation_privileges!(restore_relations, schema: "restore_control")
          revoke_cross_owner_function_privileges!(public_functions, schema: "public")
          revoke_cross_owner_function_privileges!(restore_functions, schema: "restore_control")
          revoke_function_privileges!(public_functions, managed_grantees)
          revoke_function_privileges!(restore_functions, managed_grantees)
          grant_runtime_privileges!
          grant_preparation_worker_privileges! if
            migration_applied?(POS2E_RECOVERY_HARDENING_MIGRATION_VERSION)
          grant_identity_authority_privileges!
          grant_audit_privileges!
          grant_restore_privileges!
          grant_backup_privileges!
        end

        def reconcile_bootstrap_privileges!
          revoke_database_and_schema_privileges!(
            Inventory.new(connection:, manifest:).snapshot,
            schemas: %w[public]
          )
          grantees = [ "PUBLIC", *manifest.roles.values ].map do |role|
            role == "PUBLIC" ? role : identifier(role)
          end.join(", ")
          connection.exec(<<~SQL)
            REVOKE ALL ON DATABASE #{identifier(connection.db)} FROM #{grantees};
            GRANT CONNECT ON DATABASE #{identifier(connection.db)}
              TO #{identifier(manifest.fetch(:migration_executor))},
                 #{identifier(manifest.fetch(:runtime))},
                 #{identifier(manifest.fetch(:preparation_worker))},
                 #{identifier(manifest.fetch(:identity_authentication_executor))},
                 #{identifier(manifest.fetch(:restore_controller))},
                 #{identifier(manifest.fetch(:backup_reader))};
            GRANT CREATE ON DATABASE #{identifier(connection.db)}
              TO #{identifier(manifest.fetch(:application_owner))},
                 #{identifier(manifest.fetch(:restore_owner))};
            REVOKE ALL ON SCHEMA public FROM #{grantees};
            GRANT USAGE, CREATE ON SCHEMA public
              TO #{identifier(manifest.fetch(:application_owner))},
                 #{identifier(manifest.fetch(:audit_owner))},
                 #{identifier(manifest.fetch(:audit_function_owner))};
            GRANT USAGE ON SCHEMA public
              TO #{identifier(manifest.fetch(:migration_executor))},
                 #{identifier(manifest.fetch(:runtime))},
                 #{identifier(manifest.fetch(:preparation_worker))},
                 #{identifier(manifest.fetch(:identity_authentication_executor))},
                 #{identifier(manifest.fetch(:identity_function_owner))},
                 #{identifier(manifest.fetch(:audit_reader))},
                 #{identifier(manifest.fetch(:backup_reader))};
          SQL
        end

        def grant_runtime_privileges!
          runtime = identifier(manifest.fetch(:runtime))
          readable = (runtime_mutable_tables + runtime_deletable_tables + runtime_append_only_tables +
            CATALOG_RUNTIME_GUARDED_TABLES + runtime_purgeable_tables + runtime_read_only_tables +
            runtime_update_only_tables + preparation_runtime_insert_tables).uniq - AUDIT_TABLES
          connection.exec("GRANT SELECT ON #{relation_list('public', readable)} TO #{runtime}") if readable.any?
          if runtime_update_only_tables.any?
            connection.exec(<<~SQL)
              GRANT UPDATE ON #{relation_list("public", runtime_update_only_tables)} TO #{runtime}
            SQL
          end
          if preparation_runtime_insert_tables.any?
            connection.exec(<<~SQL)
              GRANT INSERT ON #{relation_list("public", preparation_runtime_insert_tables)} TO #{runtime}
            SQL
          end
          if runtime_mutable_tables.any?
            connection.exec(<<~SQL)
              GRANT INSERT, UPDATE ON #{relation_list("public", runtime_mutable_tables)} TO #{runtime}
            SQL
          end
          if runtime_deletable_tables.any?
            connection.exec(<<~SQL)
              GRANT INSERT, UPDATE, DELETE ON #{relation_list("public", runtime_deletable_tables)} TO #{runtime}
            SQL
          end
          if runtime_append_only_tables.any?
            connection.exec(<<~SQL)
              GRANT INSERT ON #{relation_list("public", runtime_append_only_tables)} TO #{runtime}
            SQL
          end
          if migration_applied?(PLATFORM_ADMINISTRATION_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT INSERT ON
                #{relation_list("public", PLATFORM_ADMINISTRATION_RUNTIME_INSERT_TABLES)}
                TO #{runtime}
            SQL
          end
          if CATALOG_RUNTIME_GUARDED_TABLES.any?
            connection.exec(<<~SQL)
              GRANT INSERT, UPDATE ON #{relation_list("public", CATALOG_RUNTIME_GUARDED_TABLES)} TO #{runtime}
            SQL
          end
          if runtime_purgeable_tables.any?
            connection.exec(<<~SQL)
              GRANT INSERT, UPDATE, DELETE ON #{relation_list("public", runtime_purgeable_tables)} TO #{runtime}
            SQL
          end
          connection.exec(<<~SQL)
            GRANT USAGE, SELECT ON #{relation_list("public", RUNTIME_SEQUENCES)} TO #{runtime}
          SQL
          if migration_applied?(POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT EXECUTE ON FUNCTION #{PREPARATION_SETTLEMENT_FUNCTION_SIGNATURE}
                TO #{runtime}
            SQL
          end
          if migration_applied?(POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT EXECUTE ON FUNCTION
                #{payment_runtime_function_signatures.join(",\n                ")}
                TO #{runtime}
            SQL
          end
          if migration_applied?(DAILY_CLOSING_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT EXECUTE ON FUNCTION #{DAILY_CLOSING_RUNTIME_FUNCTION_SIGNATURE}
                TO #{runtime}
            SQL
          end
          if migration_applied?(ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT EXECUTE ON FUNCTION
                #{ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_FUNCTION_SIGNATURE}
                TO #{runtime}
            SQL
          end
        end

        def grant_preparation_worker_privileges!
          worker = identifier(manifest.fetch(:preparation_worker))
          connection.exec(<<~SQL)
            GRANT SELECT ON #{relation_list("public", PREPARATION_WORKER_READ_TABLES)} TO #{worker};
            GRANT SELECT, INSERT, UPDATE, DELETE ON
              #{relation_list("public", RUNTIME_PURGEABLE_TABLES)} TO #{worker};
            GRANT USAGE, SELECT ON #{relation_list("public", RUNTIME_SEQUENCES)} TO #{worker};
          SQL
          preparation_worker_table_privileges.each do |table, privileges|
            connection.exec(<<~SQL)
              GRANT #{privileges.join(', ')} ON #{qualified("public", table)} TO #{worker}
            SQL
          end
          if migration_applied?(POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT EXECUTE ON FUNCTION
                #{preparation_worker_function_signatures.join(",\n                ")}
                TO #{worker}
            SQL
          end
        end

        def grant_audit_privileges!
          runtime = identifier(manifest.fetch(:runtime))
          reader = identifier(manifest.fetch(:audit_reader))
          function_owner = identifier(manifest.fetch(:audit_function_owner))
          application_owner = identifier(manifest.fetch(:application_owner))
          connection.exec(<<~SQL)
            GRANT SELECT, INSERT ON public.audit_events TO #{runtime};
            GRANT SELECT ON public.audit_events TO #{application_owner};
            GRANT SELECT ON #{relation_list("public", AUDIT_TABLES)} TO #{reader};
            GRANT SELECT ON public.brand_audit_event_catalog TO #{function_owner};
            GRANT SELECT, INSERT ON public.brand_audit_events TO #{function_owner};
            GRANT EXECUTE ON FUNCTION
              public.audit_evidence_outcomes_well_formed(text[]),
              public.audit_evidence_metadata_keys_well_formed(text[])
              TO #{function_owner};
            GRANT EXECUTE ON FUNCTION #{AUDIT_APPEND_SIGNATURE} TO #{runtime};
            GRANT EXECUTE ON FUNCTION #{AUDIT_APPEND_SIGNATURE}
              TO #{application_owner};
            GRANT EXECUTE ON FUNCTION public.audit_evidence_find_catalog_append_receipt(
              uuid, uuid, varchar, uuid, varchar, varchar
            ) TO #{runtime}, #{identifier(manifest.fetch(:application_owner))};
            GRANT EXECUTE ON FUNCTION #{AUDIT_CATALOG_RECEIPT_SIGNATURE}
              TO #{identifier(manifest.fetch(:application_owner))};
            GRANT EXECUTE ON FUNCTION public.audit_evidence_catalog_registration(varchar)
              TO #{identifier(manifest.fetch(:application_owner))};
            GRANT EXECUTE ON FUNCTION
              public.catalog_open_runtime_mutation(
                varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, uuid,
                varchar, timestamptz
              ),
              public.catalog_lock_runtime_authorization(uuid),
              public.catalog_runtime_mutation_evidence(uuid),
              public.catalog_complete_runtime_mutation(uuid, uuid),
              public.catalog_append_runtime_audit(uuid, varchar)
              TO #{runtime};
          SQL
          if migration_applied?(POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT EXECUTE ON FUNCTION
                #{PREPARATION_RUNTIME_FUNCTION_SIGNATURES.join(",\n                ")}
                TO #{runtime};
              GRANT EXECUTE ON FUNCTION
                public.audit_evidence_find_preparation_system_receipt(
                  uuid, uuid, uuid, uuid, varchar
                ),
                public.audit_evidence_preparation_system_receipt_matches(
                  uuid, uuid, uuid, uuid, uuid, varchar, bigint, boolean
                ),
                public.audit_evidence_preparation_human_receipt_matches(
                  uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
                  varchar, uuid, uuid, uuid, varchar, jsonb, jsonb, bigint
                )
                TO #{identifier(manifest.fetch(:application_owner))};
              GRANT EXECUTE ON FUNCTION #{AUDIT_SYSTEM_APPEND_SIGNATURE}
                TO #{identifier(manifest.fetch(:application_owner))};
            SQL
          end
          if migration_applied?(POS2E_CANONICAL_PAYMENT_AUDIT_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT EXECUTE ON FUNCTION #{AUDIT_PAYMENT_SETTLEMENT_RECEIPT_SIGNATURE}
                TO #{application_owner};
            SQL
          end
          if migration_applied?(POS2F_BANK_SETTLEMENT_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT EXECUTE ON FUNCTION #{AUDIT_BANK_SETTLEMENT_RECEIPT_SIGNATURE}
                TO #{application_owner};
            SQL
          end
          return unless migration_applied?(POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)

          connection.exec(<<~SQL)
            GRANT EXECUTE ON FUNCTION #{AUDIT_ORDER_TRANSITION_RECEIPT_SIGNATURE}
              TO #{identifier(manifest.fetch(:application_owner))};
            GRANT EXECUTE ON FUNCTION #{order_runtime_function_signatures.join(",\n              ")}
              TO #{runtime};
          SQL
        end

        def grant_identity_authority_privileges!
          function_owner = identifier(manifest.fetch(:identity_function_owner))
          executor = identifier(manifest.fetch(:identity_authentication_executor))
          runtime = identifier(manifest.fetch(:runtime))
          connection.exec(<<~SQL)
            GRANT SELECT, UPDATE ON public.users TO #{function_owner};
            GRANT SELECT, INSERT, UPDATE ON public.authentication_sessions TO #{function_owner};
            GRANT EXECUTE ON FUNCTION
              #{identity_credential_function_signatures.join(",\n              ")}
              TO #{executor};
            GRANT EXECUTE ON FUNCTION
              #{identity_session_function_signatures.join(",\n              ")}
              TO #{runtime};
            GRANT EXECUTE ON FUNCTION
              #{authentication_process_session_function_signatures.join(",\n              ")}
              TO #{executor};
            GRANT EXECUTE ON FUNCTION
              #{IDENTITY_CRYPTO_FUNCTION_SIGNATURES.join(",\n              ")}
              TO #{function_owner};
          SQL
          if migration_applied?(BRAND_WORKFORCE_AUTHENTICATION_MIGRATION_VERSION)
            connection.exec(<<~SQL)
              GRANT SELECT ON public.brands, public.branches,
                public.workforce_branch_memberships, public.permission_profile_revisions,
                public.permission_profiles TO #{function_owner};
            SQL
          end
        end

        def grant_restore_privileges!
          controller = identifier(manifest.fetch(:restore_controller))
          reader = identifier(manifest.fetch(:restore_reader))
          RESTORE_TABLE_PRIVILEGES.each do |table, privileges|
            connection.exec(<<~SQL)
              GRANT #{privileges.join(', ')} ON #{qualified("restore_control", table)} TO #{controller}
            SQL
          end
          connection.exec("GRANT SELECT ON #{relation_list('restore_control', RESTORE_TABLES)} TO #{reader}")
          connection.exec(<<~SQL)
            GRANT EXECUTE ON FUNCTION
              restore_control.create_generation(varchar, uuid, varchar, jsonb, timestamptz),
              restore_control.start_attempt(
                uuid, uuid, varchar, uuid, bigint, varchar, varchar, varchar, jsonb, jsonb, uuid, timestamptz
              ),
              restore_control.transition_attempt(uuid, varchar, timestamptz, varchar),
              restore_control.record_evidence(
                uuid, varchar, varchar, uuid, uuid, varchar, timestamptz, varchar, varchar,
                varchar, varchar, varchar, jsonb
              ),
              restore_control.complete_attempt(uuid, timestamptz),
              restore_control.promote_attempt(uuid, uuid, bigint, timestamptz)
              TO #{controller};
          SQL
        end

        def grant_backup_privileges!
          backup_reader = identifier(manifest.fetch(:backup_reader))
          connection.exec(<<~SQL)
            GRANT SELECT ON ALL TABLES IN SCHEMA public TO #{backup_reader};
            GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO #{backup_reader};
          SQL
        end

        def reconcile_default_privileges!(include_restore_schema:)
          manifest.owners.each do |kind, owner|
            revoke_external_default_privileges!(owner)
            schemas = if kind == :restore_owner
              include_restore_schema ? %w[restore_control] : []
            else
              %w[public]
            end
            connection.exec(<<~SQL)
              ALTER DEFAULT PRIVILEGES FOR ROLE #{identifier(owner)} REVOKE ALL ON TABLES FROM PUBLIC;
              ALTER DEFAULT PRIVILEGES FOR ROLE #{identifier(owner)} REVOKE ALL ON SEQUENCES FROM PUBLIC;
              ALTER DEFAULT PRIVILEGES FOR ROLE #{identifier(owner)} REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
            SQL
            schemas.each do |schema|
              connection.exec(<<~SQL)
                ALTER DEFAULT PRIVILEGES FOR ROLE #{identifier(owner)} IN SCHEMA #{identifier(schema)}
                  REVOKE ALL ON TABLES FROM PUBLIC;
                ALTER DEFAULT PRIVILEGES FOR ROLE #{identifier(owner)} IN SCHEMA #{identifier(schema)}
                  REVOKE ALL ON SEQUENCES FROM PUBLIC;
                ALTER DEFAULT PRIVILEGES FOR ROLE #{identifier(owner)} IN SCHEMA #{identifier(schema)}
                  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
              SQL
            end
          end
        end

        def revoke_function_privileges!(functions, grantees)
          functions.each do |function|
            connection.exec("REVOKE ALL ON FUNCTION #{function.fetch('identity')} FROM #{grantees}")
          end
        end

        def revoke_explicit_object_privileges!
          snapshot = Inventory.new(connection:, manifest:).snapshot
          revoke_database_and_schema_privileges!(snapshot, schemas: %w[public restore_control])
          snapshot.fetch("relations").map do |row|
            [ row.fetch("schema"), row.fetch("name"), row.fetch("kind"), row.fetch("owner"), row.fetch("grantee") ]
          end.uniq.each do |schema, name, kind, owner, grantee|
            next if grantee.empty? || grantee == owner

            object_type = kind == "S" ? "SEQUENCE" : "TABLE"
            connection.exec(<<~SQL)
              REVOKE ALL ON #{object_type} #{qualified(schema, name)}
                FROM #{acl_grantee(grantee)} CASCADE
            SQL
          end
          snapshot.fetch("column_privileges").map do |row|
            [ row.fetch("schema"), row.fetch("name"), row.fetch("column_name"), row.fetch("grantee") ]
          end.uniq.each do |schema, name, column_name, grantee|
            connection.exec(<<~SQL)
              REVOKE ALL (#{identifier(column_name)}) ON TABLE #{qualified(schema, name)}
                FROM #{acl_grantee(grantee)} CASCADE
            SQL
          end
          snapshot.fetch("functions").map do |row|
            [ row.fetch("identity"), row.fetch("owner"), row.fetch("grantee") ]
          end.uniq.each do |identity, owner, grantee|
            next if grantee.empty? || grantee == owner

            connection.exec("REVOKE ALL ON FUNCTION #{identity} FROM #{acl_grantee(grantee)} CASCADE")
          end
        end

        def revoke_database_and_schema_privileges!(snapshot, schemas:)
          database_owner = snapshot.fetch("database").fetch("owner")
          snapshot.fetch("database_acl").filter_map { |row| row.fetch("grantee") }.uniq.each do |grantee|
            next if grantee.empty? || grantee == database_owner

            connection.exec(<<~SQL)
              REVOKE ALL ON DATABASE #{identifier(connection.db)} FROM #{acl_grantee(grantee)} CASCADE
            SQL
          end
          snapshot.fetch("schemas").map do |row|
            [ row.fetch("schema"), row.fetch("owner"), row.fetch("grantee") ]
          end.uniq.each do |schema, owner, grantee|
            next unless schemas.include?(schema)
            next if grantee.empty? || grantee == owner

            connection.exec(<<~SQL)
              REVOKE ALL ON SCHEMA #{identifier(schema)} FROM #{acl_grantee(grantee)} CASCADE
            SQL
          end
        end

        def revoke_external_default_privileges!(owner)
          object_types = { "r" => "TABLES", "S" => "SEQUENCES", "f" => "FUNCTIONS" }
          rows = Inventory.new(connection:, manifest:).snapshot.fetch("default_privileges")
          rows.select { |row| row.fetch("owner") == owner }.map do |row|
            [ row.fetch("schema"), row.fetch("object_type"), row.fetch("grantee") ]
          end.uniq.each do |schema, object_type, grantee|
            next if grantee == owner
            next unless object_types.key?(object_type)

            schema_clause = schema == "*" ? "" : " IN SCHEMA #{identifier(schema)}"
            connection.exec(<<~SQL)
              ALTER DEFAULT PRIVILEGES FOR ROLE #{identifier(owner)}#{schema_clause}
                REVOKE ALL ON #{object_types.fetch(object_type)} FROM #{acl_grantee(grantee)} CASCADE
            SQL
          end
        end

        def revoke_cross_owner_relation_privileges!(relations, schema:)
          relations.each do |relation|
            expected_owner = if schema == "restore_control"
              manifest.fetch(:restore_owner)
            elsif AUDIT_TABLES.include?(relation.fetch("name"))
              manifest.fetch(:audit_owner)
            else
              manifest.fetch(:application_owner)
            end
            (manifest.owners.values - [ expected_owner ]).each do |owner|
              connection.exec(<<~SQL)
                REVOKE ALL ON #{relation.fetch("type")} #{qualified(schema, relation.fetch("name"))}
                  FROM #{identifier(owner)}
              SQL
            end
          end
        end

        def revoke_cross_owner_function_privileges!(functions, schema:)
          functions.each do |function|
            expected_owner = if schema == "restore_control"
              manifest.fetch(:restore_owner)
            else
              manifest.fetch(function_owner(function.fetch("name")))
            end
            (manifest.owners.values - [ expected_owner ]).each do |owner|
              connection.exec("REVOKE ALL ON FUNCTION #{function.fetch('identity')} FROM #{identifier(owner)}")
            end
          end
        end

        def runtime_mutable_tables
          tables = BASE_RUNTIME_MUTABLE_TABLES.dup
          if migration_applied?(POS2E_FOUNDATION_MIGRATION_VERSION)
            tables.concat(%w[preparation_items preparation_tickets])
          end
          if migration_applied?(POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables -= %w[
              outbox_events preparation_dispatch_attempts preparation_dispatches
              preparation_items preparation_tickets
            ]
          end
          if migration_applied?(POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION)
            tables -= %w[payment_attempts payments]
          end
          if migration_applied?(PLATFORM_ADMINISTRATION_MIGRATION_VERSION)
            tables.concat(PLATFORM_ADMINISTRATION_RUNTIME_MUTABLE_TABLES)
            tables.concat(%w[branches brands brands])
          end
          if migration_applied?(PLATFORM_ADMINISTRATION_LIFECYCLE_MIGRATION_VERSION)
            tables.concat(PLATFORM_ADMINISTRATION_LIFECYCLE_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(PLATFORM_ROOT_PIN_TOTP_MIGRATION_VERSION)
            tables.concat(PLATFORM_ROOT_PIN_TOTP_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(BRAND_ACCOUNTS_AND_PERMISSIONS_MIGRATION_VERSION)
            tables.concat(BRAND_ACCOUNTS_AND_PERMISSIONS_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(OWNER_PASSWORD_ASSURANCE_MIGRATION_VERSION)
            tables.concat(OWNER_PASSWORD_ASSURANCE_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION)
            tables.concat(BRAND_ROOTED_ARCHITECTURE_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(CASH_MANAGEMENT_MIGRATION_VERSION)
            tables.concat(%w[cash_drawers cash_sessions cash_handovers cash_discrepancies])
          end
          if migration_applied?(CASH_MANAGEMENT_CONTROLS_MIGRATION_VERSION)
            tables << "cash_movement_authorizations"
          end
          if migration_applied?(OPERATIONAL_RECOVERY_MIGRATION_VERSION)
            tables.concat(%w[order_cancellation_cases preparation_remakes])
          end
          if migration_applied?(BANK_BENEFICIARY_MIGRATION_VERSION)
            tables << "bank_transfer_beneficiary_configurations"
          end
          if migration_applied?(STAGE_C_FRONTLINE_OPERATIONS_MIGRATION_VERSION)
            tables.concat(STAGE_C_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(STAGE_D_INVENTORY_MIGRATION_VERSION)
            tables.concat(STAGE_D_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(STAGE_E_GROWTH_MIGRATION_VERSION)
            tables.concat(STAGE_E_RUNTIME_MUTABLE_TABLES)
          end
          tables
        end

        def runtime_update_only_tables
          return [] unless migration_applied?(POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)

          PREPARATION_RUNTIME_UPDATE_TABLES
        end

        def preparation_runtime_insert_tables
          return [] unless migration_applied?(POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
          return [] if migration_applied?(POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION)

          PREPARATION_RUNTIME_INSERT_TABLES
        end

        def preparation_worker_table_privileges
          PREPARATION_WORKER_INTAKE_TABLE_PRIVILEGES.reject do |table, _privileges|
            (table == "preparation_dispatch_quarantines" &&
              !migration_applied?(POS2E_DELIVERY_LEASE_MIGRATION_VERSION)) ||
              (table == "preparation_dispatch_attempts" &&
                migration_applied?(POS2E_AUTHORITY_COMPLETION_MIGRATION_VERSION))
          end
        end

        def runtime_deletable_tables
          return [] unless migration_applied?(POS2D_COMMERCIAL_EVIDENCE_MIGRATION_VERSION)

          RUNTIME_DELETABLE_TABLES
        end

        def runtime_append_only_tables
          tables = []
          if migration_applied?(POS2D_COMMERCIAL_EVIDENCE_MIGRATION_VERSION)
            tables << "order_operation_receipts"
            if migration_applied?(POS2D_REPRICING_EVIDENCE_MIGRATION_VERSION) &&
                !migration_applied?(POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)
              tables << "order_repricing_acceptances"
            end
            if migration_applied?(POS2E_EXECUTION_EVIDENCE_MIGRATION_VERSION)
              tables << "preparation_execution_receipts"
            end
          end
          if migration_applied?(PLATFORM_ADMINISTRATION_MIGRATION_VERSION)
            tables.concat(PLATFORM_ADMINISTRATION_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(PLATFORM_ROOT_MANAGED_DEVICE_MIGRATION_VERSION)
            tables.concat(PLATFORM_ROOT_MANAGED_DEVICE_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION)
            tables.concat(BRAND_ROOTED_ARCHITECTURE_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(CASH_MANAGEMENT_MIGRATION_VERSION)
            tables.concat(%w[cash_movements cash_counts])
          end
          if migration_applied?(OPERATIONAL_RECOVERY_MIGRATION_VERSION)
            tables.concat(%w[
              order_operational_case_events preparation_cancellation_fences
              preparation_cancellation_consequences
            ])
          end
          if migration_applied?(DAILY_CLOSING_MIGRATION_VERSION)
            tables << "daily_closing_reports"
          end
          if migration_applied?(STAGE_C_FRONTLINE_OPERATIONS_MIGRATION_VERSION)
            tables.concat(STAGE_C_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(STAGE_D_INVENTORY_MIGRATION_VERSION)
            tables.concat(STAGE_D_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(STAGE_E_GROWTH_MIGRATION_VERSION)
            tables.concat(STAGE_E_RUNTIME_APPEND_ONLY_TABLES)
          end
          tables
        end

        def runtime_read_only_tables
          tables = BASE_RUNTIME_READ_ONLY_TABLES.dup
          if migration_applied?(POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables << "order_repricing_acceptances"
          end
          if migration_applied?(POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables.concat(PREPARATION_RUNTIME_READ_TABLES)
          end
          if migration_applied?(POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION)
            tables.concat(%w[payment_attempts payments])
          end
          if migration_applied?(PLATFORM_ADMINISTRATION_MIGRATION_VERSION)
            tables -= %w[branches brands brands]
          end
          if migration_applied?(BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION)
            tables.concat(BRAND_ROOTED_ARCHITECTURE_RUNTIME_READ_ONLY_TABLES)
          end
          if migration_applied?(PLATFORM_ROOT_MANAGED_DEVICE_MIGRATION_VERSION)
            tables.concat(PLATFORM_ROOT_MANAGED_DEVICE_RUNTIME_READ_ONLY_TABLES)
          end
          tables
        end

        def application_private_tables
          tables = BASE_APPLICATION_PRIVATE_TABLES.dup
          if migration_applied?(PREPARATION_VISIBILITY_RECOVERY_MIGRATION_VERSION)
            tables.concat(PREPARATION_VISIBILITY_APPLICATION_PRIVATE_TABLES)
          end
          if migration_applied?(POS2D_PERMANENT_IDENTITY_MIGRATION_VERSION)
            tables << "order_item_ownerships"
          end
          if migration_applied?(POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables.concat(%w[
              order_commercial_transition_attempts order_commercial_transition_contexts
            ])
          end
          if migration_applied?(POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables.concat(%w[preparation_delivery_contexts preparation_transition_contexts])
          end
          if migration_applied?(POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION)
            tables << "preparation_settlement_contexts"
          end
          if migration_applied?(POS2E_AUTHORITY_COMPLETION_MIGRATION_VERSION)
            tables << "preparation_dispatch_failure_evidence"
          end
          if migration_applied?(POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION)
            tables << "payment_settlement_transition_contexts"
          end
          if migration_applied?(POS2F_RECONCILIATION_MIGRATION_VERSION)
            tables.concat(%w[
              payment_reconciliation_cases payment_reconciliation_decisions
              payment_reconciliation_evidence
            ])
          end
          if migration_applied?(POS2F_REFUND_FOUNDATION_MIGRATION_VERSION)
            tables.concat(%w[
              payment_refund_approvals payment_refund_execution_attempts payment_refunds
            ])
          end
          if migration_applied?(STAGE_B_FINANCIAL_CONTROLS_MIGRATION_VERSION)
            tables << "payment_reconciliation_beneficiary_contexts"
          end
          if migration_applied?(BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION)
            tables.concat(BRAND_ROOTED_ARCHITECTURE_APPLICATION_PRIVATE_TABLES)
          end
          if migration_applied?(PERMISSION_PROFILE_AUTHORITY_CONTRACT_MIGRATION_VERSION)
            tables.concat(PERMISSION_PROFILE_AUTHORITY_APPLICATION_PRIVATE_TABLES)
          end
          if migration_applied?(ORDER_CANCELLATION_PROTOCOL_MIGRATION_VERSION)
            tables << "order_cancellation_transition_contexts"
          end
          if migration_applied?(BRAND_OWNER_OPERATIONAL_AUTHORITY_MIGRATION_VERSION)
            tables << "operational_actor_references"
          end
          if migration_applied?(INACTIVE_PERMISSION_GRANT_RECONCILIATION_MIGRATION_VERSION)
            tables << "deprecated_permission_grant_evidence"
          end
          tables
        end

        def preparation_worker_function_signatures
          return PREPARATION_COMPLETION_WORKER_FUNCTION_SIGNATURES if
            migration_applied?(POS2E_AUTHORITY_COMPLETION_MIGRATION_VERSION)
          return PREPARATION_AUTHORITY_WORKER_FUNCTION_SIGNATURES if
            migration_applied?(POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION)

          PREPARATION_WORKER_FUNCTION_SIGNATURES
        end

        def runtime_purgeable_tables
          RUNTIME_PURGEABLE_TABLES
        end

        def function_owner(name)
          return :identity_function_owner if IDENTITY_AUTHORITY_FUNCTIONS.include?(name)
          return :audit_function_owner if [
            AUDIT_APPEND_FUNCTION, AUDIT_SYSTEM_APPEND_FUNCTION, AUDIT_CATALOG_RECEIPT_FUNCTION,
            AUDIT_CATALOG_REGISTRATION_FUNCTION, AUDIT_CATALOG_REPLAY_FUNCTION,
            AUDIT_ORDER_TRANSITION_RECEIPT_FUNCTION,
            AUDIT_PAYMENT_SETTLEMENT_RECEIPT_FUNCTION,
            AUDIT_BANK_SETTLEMENT_RECEIPT_FUNCTION,
            *AUDIT_PREPARATION_RECEIPT_FUNCTIONS
          ].include?(name)
          return :audit_owner if AUDIT_OWNER_FUNCTIONS.include?(name)
          application_functions = APPLICATION_OWNER_FUNCTIONS + POS2D_APPLICATION_OWNER_FUNCTIONS +
            STAGE_C_APPLICATION_OWNER_FUNCTIONS + STAGE_D_APPLICATION_OWNER_FUNCTIONS +
            STAGE_E_APPLICATION_OWNER_FUNCTIONS +
            STAGE_E_ORDER_COMPATIBILITY_APPLICATION_OWNER_FUNCTIONS
          if migration_applied?(PREPARATION_VISIBILITY_RECOVERY_MIGRATION_VERSION)
            application_functions += PREPARATION_VISIBILITY_APPLICATION_OWNER_FUNCTIONS
          end
          return :application_owner if application_functions.include?(name)

          raise PrerequisiteMissing, "database security manifest does not classify function: #{name}"
        end

        def pos2d_application_owner_functions
          functions = []
          if migration_applied?(POS2D_COMMERCIAL_EVIDENCE_MIGRATION_VERSION)
            functions.concat(POS2D_BASE_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2D_EMPTY_DRAFT_HARDENING_MIGRATION_VERSION)
            functions.concat(POS2D_OWNERSHIP_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2D_REPRICING_EVIDENCE_MIGRATION_VERSION)
            functions.concat(POS2D_REPRICING_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2D_PERMANENT_IDENTITY_MIGRATION_VERSION)
            functions.concat(POS2D_PERMANENT_IDENTITY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)
            functions.concat(POS2D_TRANSITION_APPLICATION_OWNER_FUNCTIONS)
          end
          functions
        end

        def application_owner_functions
          functions = BASE_APPLICATION_OWNER_FUNCTIONS.dup
          if migration_applied?(PREPARATION_VISIBILITY_RECOVERY_MIGRATION_VERSION)
            functions.concat(PREPARATION_VISIBILITY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2E_FOUNDATION_MIGRATION_VERSION)
            functions.concat(POS2E_FOUNDATION_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(BANK_BENEFICIARY_MIGRATION_VERSION)
            functions.concat(BANK_BENEFICIARY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2E_EXECUTION_EVIDENCE_MIGRATION_VERSION)
            functions.concat(POS2E_EXECUTION_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2E_RECOVERY_HARDENING_MIGRATION_VERSION)
            functions.concat(POS2E_RECOVERY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2E_DELIVERY_LEASE_MIGRATION_VERSION)
            functions.concat(POS2E_DELIVERY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            functions.concat(POS2E_TRANSITION_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION)
            functions.concat(POS2E_AUTHORITY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2E_AUTHORITY_COMPLETION_MIGRATION_VERSION)
            functions.concat(POS2E_COMPLETION_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION)
            functions.concat(POS2E_PAYMENT_AUTHORITY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2F_RECONCILIATION_MIGRATION_VERSION)
            functions.concat(POS2F_RECONCILIATION_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2F_BANK_SETTLEMENT_MIGRATION_VERSION)
            functions.concat(POS2F_BANK_SETTLEMENT_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2F_REFUND_FOUNDATION_MIGRATION_VERSION)
            functions.concat(POS2F_REFUND_FOUNDATION_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2F_REFUND_AUTHORITY_MIGRATION_VERSION)
            functions.concat(POS2F_REFUND_AUTHORITY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(POS2F_ACTIVITY_MIGRATION_VERSION)
            functions.concat(POS2F_ACTIVITY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(PLATFORM_ADMINISTRATION_MIGRATION_VERSION)
            functions.concat(PLATFORM_ADMINISTRATION_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(CASH_MANAGEMENT_MIGRATION_VERSION)
            functions.concat(CASH_MANAGEMENT_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(OPERATIONAL_RECOVERY_MIGRATION_VERSION)
            functions.concat(OPERATIONAL_RECOVERY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(ORDER_CANCELLATION_INTEGRITY_MIGRATION_VERSION)
            functions.concat(ORDER_CANCELLATION_INTEGRITY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(BRAND_OWNER_OPERATIONAL_AUTHORITY_MIGRATION_VERSION)
            functions.concat(BRAND_OWNER_OPERATIONAL_AUTHORITY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(ORDER_CANCELLATION_PROTOCOL_MIGRATION_VERSION)
            functions.concat(ORDER_CANCELLATION_PROTOCOL_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_MIGRATION_VERSION)
            functions.concat(ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(STAGE_B_FINANCIAL_CONTROLS_MIGRATION_VERSION)
            functions.concat(STAGE_B_FINANCIAL_CONTROL_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(DAILY_CLOSING_MIGRATION_VERSION)
            functions.concat(DAILY_CLOSING_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(OWNER_STEP_UP_BINDING_MIGRATION_VERSION)
            functions.concat(OWNER_STEP_UP_BINDING_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(TARGET_PERMISSION_AUTHORITY_MIGRATION_VERSION)
            functions.concat(TARGET_PERMISSION_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION)
            functions.concat(BRAND_ROOTED_ARCHITECTURE_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(PERMISSION_PROFILE_AUTHORITY_CONTRACT_MIGRATION_VERSION)
            functions.concat(PERMISSION_PROFILE_AUTHORITY_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(INACTIVE_PERMISSION_GRANT_RECONCILIATION_MIGRATION_VERSION)
            functions.concat(INACTIVE_PERMISSION_GRANT_RECONCILIATION_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(STAGE_C_FRONTLINE_OPERATIONS_MIGRATION_VERSION)
            functions.concat(STAGE_C_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(STAGE_D_INVENTORY_MIGRATION_VERSION)
            functions.concat(STAGE_D_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(STAGE_E_GROWTH_MIGRATION_VERSION)
            functions.concat(STAGE_E_APPLICATION_OWNER_FUNCTIONS)
          end
          if migration_applied?(STAGE_E_ORDER_COMPATIBILITY_MIGRATION_VERSION)
            functions.concat(STAGE_E_ORDER_COMPATIBILITY_APPLICATION_OWNER_FUNCTIONS)
          end
          functions
        end

        def identity_authority_functions
          functions = IDENTITY_AUTHORITY_FUNCTIONS.dup
          functions -= BRANCH_CONTEXT_CLOCK_FUNCTIONS unless migration_applied?(
            BRANCH_CONTEXT_CLOCK_MIGRATION_VERSION
          )
          functions -= NONRENEWING_IDENTITY_SESSION_FUNCTIONS unless
            migration_applied?(NONRENEWING_IDENTITY_SESSION_MIGRATION_VERSION)
          functions -= (BRAND_IDENTITY_CREDENTIAL_FUNCTIONS +
            BRAND_IDENTITY_SESSION_FUNCTIONS) unless
              migration_applied?(BRAND_WORKFORCE_AUTHENTICATION_MIGRATION_VERSION)
          functions
        end

        def identity_credential_function_signatures
          signatures = IDENTITY_CREDENTIAL_FUNCTION_SIGNATURES.dup
          unless migration_applied?(BRAND_WORKFORCE_AUTHENTICATION_MIGRATION_VERSION)
            signatures.reject! do |signature|
              BRAND_IDENTITY_CREDENTIAL_FUNCTIONS.any? { |name| signature.include?(".#{name}(") }
            end
          end
          signatures
        end

        def identity_session_function_signatures
          signatures = IDENTITY_SESSION_FUNCTION_SIGNATURES.dup
          unless migration_applied?(NONRENEWING_IDENTITY_SESSION_MIGRATION_VERSION)
            signatures.reject! { |signature| signature.include?(".identity_validate_session(") }
          end
          unless migration_applied?(BRAND_WORKFORCE_AUTHENTICATION_MIGRATION_VERSION)
            signatures.reject! do |signature|
              BRAND_IDENTITY_SESSION_FUNCTIONS.any? { |name| signature.include?(".#{name}(") }
            end
          end
          signatures
        end

        def authentication_process_session_function_signatures
          identity_session_function_signatures.select do |signature|
            AUTHENTICATION_PROCESS_SESSION_FUNCTIONS.any? { |name| signature.include?(".#{name}(") }
          end
        end

        def payment_runtime_function_signatures
          return STAGE_B_PAYMENT_RUNTIME_FUNCTION_SIGNATURES if
            migration_applied?(STAGE_B_FINANCIAL_CONTROLS_MIGRATION_VERSION)
          return POS2F_ACTIVITY_RUNTIME_FUNCTION_SIGNATURES if
            migration_applied?(POS2F_ACTIVITY_MIGRATION_VERSION)
          return POS2F_REFUND_RUNTIME_FUNCTION_SIGNATURES if
            migration_applied?(POS2F_REFUND_AUTHORITY_MIGRATION_VERSION)
          return POS2F_BANK_RUNTIME_FUNCTION_SIGNATURES if
            migration_applied?(POS2F_BANK_SETTLEMENT_MIGRATION_VERSION)

          PAYMENT_RUNTIME_FUNCTION_SIGNATURES
        end

        def order_runtime_function_signatures
          signatures = BASE_ORDER_RUNTIME_FUNCTION_SIGNATURES.dup
          if migration_applied?(ORDER_CANCELLATION_PROTOCOL_MIGRATION_VERSION)
            signatures.concat(ORDER_CANCELLATION_RUNTIME_FUNCTION_SIGNATURES)
          end
          signatures
        end

        def migration_applied?(version)
          connection.exec_params(
            "SELECT EXISTS (SELECT 1 FROM public.schema_migrations WHERE version = $1)",
            [ version ]
          ).getvalue(0, 0) == "t"
        end

        def public_relations
          relations("public")
        end

        def restore_relations
          relations("restore_control")
        end

        def relations(schema)
          connection.exec_params(<<~SQL, [ schema ]).map do |row|
            SELECT classes.relname AS name,
                   CASE classes.relkind WHEN 'S' THEN 'SEQUENCE' ELSE 'TABLE' END AS type
            FROM pg_class AS classes
            JOIN pg_namespace AS namespaces ON namespaces.oid = classes.relnamespace
            WHERE namespaces.nspname = $1 AND classes.relkind IN ('r', 'p', 'S')
            ORDER BY classes.relname
          SQL
            row
          end
        end

        def public_functions
          functions("public")
        end

        def restore_functions
          functions("restore_control")
        end

        def functions(schema)
          connection.exec_params(<<~SQL, [ schema ]).map do |row|
            SELECT procedures.proname AS name,
                   format('%I.%I(%s)', namespaces.nspname, procedures.proname,
                          pg_get_function_identity_arguments(procedures.oid)) AS identity
            FROM pg_proc AS procedures
            JOIN pg_namespace AS namespaces ON namespaces.oid = procedures.pronamespace
            WHERE namespaces.nspname = $1
              AND NOT EXISTS (
                SELECT 1 FROM pg_depend AS dependencies
                WHERE dependencies.classid = 'pg_proc'::regclass
                  AND dependencies.objid = procedures.oid AND dependencies.deptype = 'e'
              )
            ORDER BY procedures.proname, pg_get_function_identity_arguments(procedures.oid)
          SQL
            row
          end
        end

        def function_names(schema)
          functions(schema).map { |function| function.fetch("name") }
        end

        def relation_names(schema, kind:)
          expected_kind = kind == "sequence" ? "SEQUENCE" : "TABLE"
          relations(schema).filter_map { |relation| relation.fetch("name") if relation.fetch("type") == expected_kind }
        end

        def unsupported_relation_names(schema)
          connection.exec_params(<<~SQL, [ schema ]).map { |row| row.fetch("name") }
            SELECT classes.relname AS name
            FROM pg_class AS classes
            JOIN pg_namespace AS namespaces ON namespaces.oid = classes.relnamespace
            WHERE namespaces.nspname = $1 AND classes.relkind IN ('v', 'm', 'f')
            ORDER BY classes.relname
          SQL
        end

        def role_exists?(name)
          connection.exec_params("SELECT 1 FROM pg_roles WHERE rolname = $1", [ name ]).ntuples == 1
        end

        def managed_memberships
          connection.exec_params(<<~SQL, [ "{#{manifest.roles.values.join(',')}}" ]).map(&:to_h)
            SELECT granted.rolname AS granted_role,
                   member.rolname AS member
            FROM pg_auth_members AS memberships
            JOIN pg_roles AS granted ON granted.oid = memberships.roleid
            JOIN pg_roles AS member ON member.oid = memberships.member
            WHERE member.rolname = ANY($1::name[])
               OR granted.rolname = ANY($1::name[])
            ORDER BY member.rolname, granted.rolname
          SQL
        end

        def relation_list(schema, names)
          names.map { |name| qualified(schema, name) }.join(", ")
        end

        def qualified(schema, name)
          "#{identifier(schema)}.#{identifier(name)}"
        end

        def acl_grantee(value)
          value == "PUBLIC" ? value : identifier(value)
        end

        def identifier(value)
          connection.quote_ident(value)
        end

        def ensure_idle!
          return if connection.transaction_status == PG::PQTRANS_IDLE

          raise ArgumentError, "provisioning requires an idle PostgreSQL connection"
        end
      end
    end
  end
end
