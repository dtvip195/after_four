process_role = ENV.fetch("AFTER_FOUR_PROCESS_ROLE", "combined")
unless %w[authentication runtime preparation_worker combined].include?(process_role)
  raise "AFTER_FOUR_PROCESS_ROLE must be authentication, runtime, preparation_worker, or combined"
end

Rails.application.routes.draw do
  devise_for :users,
    class_name: "Identity::Infrastructure::Persistence::UserRecord",
    skip: :all

  get "/health/live", to: "health/live#show"
  get "/health/ready", to: "health/ready#show"

  namespace :api do
    namespace :v1 do
      if %w[authentication combined].include?(process_role)
        namespace :auth do
          post "session", to: "sessions#create"
        end
        namespace :mobile do
          post "session", to: "sessions#create"
        end
        post "auth/migration/webauthn/authentication/options", to: "business_webauthn#authentication_options"
        post "auth/migration/webauthn/authentication/verification", to: "business_webauthn#authentication_verify"
        post "auth/migration/webauthn/registration/options", to: "business_webauthn#registration_options"
        post "auth/migration/webauthn/registration/verification", to: "business_webauthn#registration_verify"
        post "auth/migration/webauthn/session/options", to: "business_webauthn#session_options"
        post "auth/migration/webauthn/session/verification", to: "business_webauthn#session_verify"
        post "auth/migration/webauthn/action/options", to: "business_webauthn#action_options"
        post "auth/migration/webauthn/action/verification", to: "business_webauthn#action_verify"
      end

      if %w[runtime combined].include?(process_role)
        namespace :auth do
          resource :session, only: %i[show destroy]
        end
        get "auth/session/branches", to: "workforce_branch_sessions#index"
        patch "auth/session/branch", to: "workforce_branch_sessions#update"
        namespace :mobile do
          resource :session, only: %i[show destroy]
        end
        post "platform/root/bootstrap/initialize", to: "platform_root_authentication#bootstrap_initialize"
        post "platform/root/bootstrap/restart", to: "platform_root_authentication#bootstrap_restart"
        post "platform/root/bootstrap/confirmation", to: "platform_root_authentication#bootstrap_confirm"
        post "platform/root/migration/webauthn/bootstrap/options",
          to: "platform_root_authentication#bootstrap_options"
        post "platform/root/migration/webauthn/bootstrap/status",
          to: "platform_root_authentication#bootstrap_status"
        post "platform/root/migration/webauthn/bootstrap/verification",
          to: "platform_root_authentication#bootstrap_verify"
        post "platform/root/migration/webauthn/bootstrap/existing-credential/options",
          to: "platform_root_authentication#bootstrap_existing_credential_options"
        post "platform/root/migration/webauthn/bootstrap/existing-credential/verification",
          to: "platform_root_authentication#bootstrap_existing_credential_verify"
        post "platform/root/authentication/verification", to: "platform_root_authentication#authentication_verify"
        post "platform/root/recovery/pin-reset", to: "platform_root_authentication#pin_reset_start"
        post "platform/root/recovery/pin-reset/confirmation",
          to: "platform_root_authentication#pin_reset_complete"
        post "platform/root/recovery/totp", to: "platform_root_authentication#totp_recovery_start"
        post "platform/root/recovery/totp/confirmation",
          to: "platform_root_authentication#totp_recovery_confirm"
        post "platform/root/migration/webauthn/authentication/options",
          to: "platform_root_authentication#legacy_authentication_options"
        post "platform/root/migration/webauthn/authentication/verification",
          to: "platform_root_authentication#legacy_authentication_verify"
        post "platform/root/migration/webauthn/recovery/options",
          to: "platform_root_authentication#recovery_options"
        post "platform/root/migration/webauthn/recovery/verification",
          to: "platform_root_authentication#recovery_verify"
        post "owner/migration/webauthn/invitation/options", to: "owner_authentication#invitation_options"
        post "owner/migration/webauthn/invitation/verification", to: "owner_authentication#invitation_verify"
        post "owner/migration/webauthn/authentication/options", to: "owner_authentication#authentication_options"
        post "owner/migration/webauthn/authentication/verification",
          to: "owner_authentication#legacy_authentication_verify"
        post "owner/authentication/verification", to: "owner_authentication#authentication_verify"
        post "owner/migration/webauthn/recovery/options", to: "owner_authentication#recovery_options"
        post "owner/migration/webauthn/recovery/verification", to: "owner_authentication#recovery_verify"
        post "workforce/migration/webauthn/invitations/acceptance", to: "workforce_invitations#accept"
        post "workforce/migration/webauthn/recoveries", to: "workforce_recoveries#create"

        get "platform/root/session", to: "platform_root_authentication#show"
        delete "platform/root/session", to: "platform_root_authentication#destroy"
        post "platform/root/migration/initialize", to: "platform_root_authentication#migration_initialize"
        post "platform/root/migration/restart", to: "platform_root_authentication#migration_restart"
        post "platform/root/migration/confirmation", to: "platform_root_authentication#migration_confirm"
        get "owner/session", to: "owner_authentication#show"
        delete "owner/session", to: "owner_authentication#destroy"
        post "owner/step-up/options", to: "owner_authentication#step_up_options"
        post "owner/step-up/verification", to: "owner_authentication#step_up_verify"
        post "owner/migration/webauthn/factors/options", to: "owner_authentication#factor_options"
        post "owner/migration/webauthn/factors/verification", to: "owner_authentication#factor_verify"
        delete "owner/migration/webauthn/factors/:id", to: "owner_authentication#factor_revoke"
        get "owner/administration/dashboard", to: "owner_administration#dashboard"
        get "owner/dashboard", to: "owner_dashboard#show"
        get "owner/brand/branches", to: "owner_brand_management#list_branches"
        post "owner/brand/branches", to: "owner_brand_management#create_branch"
        patch "owner/brand/branches/:id/status", to: "owner_brand_management#transition_branch"
        get "owner/brand/accounts", to: "owner_brand_management#list_accounts"
        post "owner/brand/accounts", to: "owner_brand_management#create_account"
        patch "owner/brand/accounts/:id/status", to: "owner_brand_management#transition_account"
        get "owner/settings/permissions/catalogue", to: "owner_permission_settings#catalogue"
        get "owner/settings/permissions/profiles", to: "owner_permission_settings#list_profiles"
        get "owner/settings/permissions/assignments", to: "owner_permission_settings#list_assignments"
        get "owner/settings/permissions/directory", to: "owner_permission_settings#directory"
        post "owner/settings/permissions/profiles", to: "owner_permission_settings#create_profile"
        post "owner/settings/permissions/profiles/:profile_id/revisions",
          to: "owner_permission_settings#create_revision"
        post "owner/settings/permissions/profiles/:profile_id/revisions/:revision_id/publication",
          to: "owner_permission_settings#publish_revision"
        delete "owner/settings/permissions/profiles/:profile_id",
          to: "owner_permission_settings#archive_profile"
        post "owner/settings/permissions/assignments",
          to: "owner_permission_settings#assign_account"
        delete "owner/settings/permissions/assignments/:membership_id",
          to: "owner_permission_settings#end_assignment"
        # The Organization-shaped directory remains available only as an explicit
        # compatibility bridge while historical rows are contracted.
        get "owner/migration/organization/administration/organizations",
          to: "owner_administration#list_organizations"
        post "owner/migration/organization/administration/organizations",
          to: "owner_administration#create_organization"
        get "owner/migration/organization/administration/branches",
          to: "owner_administration#list_branches"
        post "owner/migration/organization/administration/branches",
          to: "owner_administration#create_branch"
        get "owner/administration/branch-onboarding", to: "owner_administration#list_branch_onboarding"
        patch "owner/administration/branches/:id/onboarding", to: "owner_administration#configure_branch"
        post "owner/administration/branches/:id/activation", to: "owner_administration#activate_branch"
        post "owner/administration/branches/:id/suspension", to: "owner_administration#suspend_branch"
        get "owner/administration/integrations", to: "owner_administration#integration_status"
        get "owner/administration/growth-overview", to: "owner_administration#growth_overview"
        get "owner/administration/workforce", to: "owner_administration#list_workforce"
        post "owner/administration/workforce-invitations", to: "owner_administration#invite_workforce"
        post "owner/administration/owner-business-access-invitations",
          to: "owner_administration#invite_owner_workforce"
        delete "owner/administration/workforce-invitations/:id",
          to: "owner_administration#cancel_workforce_invitation"
        post "owner/administration/workforce/:id/status",
          to: "owner_administration#transition_workforce"
        post "owner/administration/workforce/:id/recovery",
          to: "owner_administration#issue_workforce_recovery"
        post "owner/administration/workforce-delegations",
          to: "owner_administration#create_workforce_delegation"
        delete "owner/administration/workforce-delegations/:id",
          to: "owner_administration#revoke_workforce_delegation"
        get "owner/administration/bank-beneficiary-configurations",
          to: "owner_administration#list_bank_beneficiary_configurations"
        post "owner/administration/bank-beneficiary-configurations",
          to: "owner_administration#configure_bank_beneficiary"
        delete "owner/administration/bank-beneficiary-configurations/:id",
          to: "owner_administration#revoke_bank_beneficiary_configuration"
        get "owner/administration/governance-proposals",
          to: "owner_administration#list_governance_proposals"
        post "owner/administration/governance-proposals",
          to: "owner_administration#create_governance_proposal"
        post "owner/administration/governance-proposals/:id/decisions",
          to: "owner_administration#decide_governance_proposal"
        post "owner/administration/governance-proposals/:id/cancellation",
          to: "owner_administration#cancel_governance_proposal"
        get "owner/administration/support-access", to: "owner_administration#list_support_access"
        post "owner/administration/support-access/:id/approval",
          to: "owner_administration#approve_support_access"
        delete "owner/administration/support-access/:id",
          to: "owner_administration#revoke_support_access"
        post "platform/root/step-up/options", to: "platform_root_authentication#step_up_options"
        post "platform/root/step-up/verification", to: "platform_root_authentication#step_up_verify"
        post "platform/root/migration/webauthn/factors/options", to: "platform_root_authentication#factor_options"
        post "platform/root/migration/webauthn/factors/verification", to: "platform_root_authentication#factor_verify"
        delete "platform/root/migration/webauthn/factors/:id", to: "platform_root_authentication#factor_revoke"
        post "platform/root/migration/webauthn/recovery-materials/rotation",
          to: "platform_root_authentication#rotate_recovery_materials"

        get "platform/notifications", to: "platform_notifications#index"
        patch "platform/notifications/read-all", to: "platform_notifications#mark_all_read"
        patch "platform/notifications/:id/read", to: "platform_notifications#mark_read"

        get "owner/notifications", to: "owner_notifications#index"
        patch "owner/notifications/read-all", to: "owner_notifications#mark_all_read"
        patch "owner/notifications/:id/read", to: "owner_notifications#mark_read"

        get "workforce/notifications", to: "workforce_notifications#index"
        patch "workforce/notifications/read-all", to: "workforce_notifications#mark_all_read"
        patch "workforce/notifications/:id/read", to: "workforce_notifications#mark_read"

        post "webhooks/resend", to: "resend_webhooks#create"

        get "platform/administration/overview", to: "platform_administration#overview"
        get "platform/administration/brands", to: "platform_administration#list_brands"
        get "platform/administration/brands/:id", to: "platform_administration#show_brand"
        post "platform/administration/brands", to: "platform_administration#create_brand"
        patch "platform/administration/brands/:id", to: "platform_administration#update_brand"
        post "platform/administration/brands/:id/status", to: "platform_administration#transition_brand"
        get "platform/administration/owners", to: "platform_administration#list_owners"
        post "platform/administration/owners", to: "platform_administration#create_owner"
        post "platform/administration/brands/:id/owners",
          to: "platform_administration#assign_owner_to_brand"
        post "platform/administration/brands/:brand_id/initial-owner-invitations",
          to: "platform_administration#invite_initial_owner"
        post "platform/administration/owner-invitations/:id/token-reissue",
          to: "platform_administration#reissue_owner_invitation_token"
        post "platform/administration/owner-governance-proposals/:id/decision",
          to: "platform_administration#decide_owner_governance"
        patch "platform/administration/owners/:id",
          to: "platform_administration#update_owner_identity"
        post "platform/administration/owners/:id/recovery",
          to: "platform_administration#issue_owner_recovery"
        get "platform/migration/organization/administration/organizations",
          to: "platform_administration#list_organizations"
        # Organization mutation routes were removed from the target control plane.
        get "platform/administration/branches", to: "platform_administration#list_branches"
        # Branch mutations belong to the assigned Brand Owner control plane.
        get "platform/administration/accounts", to: "platform_administration#list_accounts"
        get "platform/administration/security", to: "platform_administration#security_center"
        delete "platform/administration/security/sessions/:id",
          to: "platform_administration#revoke_root_session"
        get "platform/administration/audit-events", to: "platform_administration#list_audit_events"
        get "platform/administration/support-access", to: "platform_administration#list_support_grants"
        post "platform/administration/support-access", to: "platform_administration#request_support_access"
        post "platform/administration/support-access/:id/activation",
          to: "platform_administration#activate_support_access"
        delete "platform/administration/support-access/:id",
          to: "platform_administration#revoke_support_access"
        post "manager/workforce-invitations", to: "manager_workforce_invitations#create"
        get "platform/administration/settings", to: "platform_administration#settings"
        get "platform/administration/operations", to: "platform_administration#operations"

        get "brands/:brand_id/catalog-administration", to: "catalog_administration#index"
        get "catalog-contexts", to: "catalog_contexts#index"
        get "pos/catalog-contexts", to: "pos_catalog_contexts#index"
        post "brands/:brand_id/catalog/categories", to: "catalog_administration#create_category"
        patch "brands/:brand_id/catalog/categories/:id", to: "catalog_administration#update_category"
        post "brands/:brand_id/catalog/categories/:id/transitions", to: "catalog_administration#transition_category"
        post "brands/:brand_id/catalog/products", to: "catalog_administration#create_product"
        patch "brands/:brand_id/catalog/products/:id", to: "catalog_administration#update_product"
        post "brands/:brand_id/catalog/variants", to: "catalog_administration#create_variant"
        patch "brands/:brand_id/catalog/variants/:id", to: "catalog_administration#update_variant"
        post "brands/:brand_id/catalog/variants/:id/transitions", to: "catalog_administration#transition_variant"
        post "brands/:brand_id/catalog/modifier-groups", to: "catalog_administration#create_modifier_group"
        patch "brands/:brand_id/catalog/modifier-groups/:id", to: "catalog_administration#update_modifier_group"
        post "brands/:brand_id/catalog/modifier-groups/:id/transitions", to: "catalog_administration#transition_modifier_group"
        post "brands/:brand_id/catalog/modifier-options", to: "catalog_administration#create_modifier_option"
        patch "brands/:brand_id/catalog/modifier-options/:id", to: "catalog_administration#update_modifier_option"
        post "brands/:brand_id/catalog/modifier-options/:id/transitions", to: "catalog_administration#transition_modifier_option"
        put "brands/:brand_id/catalog/modifier-applications", to: "catalog_administration#upsert_modifier_application"
        post "brands/:brand_id/branches/:branch_id/catalog/price-versions", to: "catalog_administration#create_price"
        patch "brands/:brand_id/branches/:branch_id/catalog/price-versions/:id", to: "catalog_administration#update_price"
        post "brands/:brand_id/branches/:branch_id/catalog/price-versions/:id/submissions", to: "catalog_administration#submit_price"
        post "brands/:brand_id/branches/:branch_id/catalog/price-versions/:id/publications", to: "catalog_administration#publish_price"
        post "brands/:brand_id/branches/:branch_id/catalog/price-versions/:id/cancellations", to: "catalog_administration#cancel_price"
        put "brands/:brand_id/branches/:branch_id/catalog/assortment", to: "catalog_administration#upsert_assortment"
        post "brands/:brand_id/branches/:branch_id/catalog/menu-publications", to: "catalog_administration#publish_menu"

        scope "/branches/:branch_id" do
          get "catalog", to: "catalog#index"
          get "menu", to: "catalog#menu"
          get "catalog/availability", to: "branch_availability#index"
          get "inventory", to: "inventory#index"
          get "inventory/cost-report", to: "inventory#cost_report"
          post "inventory/materials", to: "inventory#create_material"
          post "inventory/suppliers", to: "inventory#create_supplier"
          post "inventory/recipes", to: "inventory#create_recipe"
          post "inventory/recipes/:id/submissions", to: "inventory#submit_recipe"
          post "inventory/recipes/:id/approvals", to: "inventory#approve_recipe"
          post "inventory/recipes/:id/activations", to: "inventory#activate_recipe"
          post "inventory/receipts", to: "inventory#receive_goods"
          post "inventory/stocktakes", to: "inventory#create_stocktake"
          post "inventory/stocktakes/:id/postings", to: "inventory#post_stocktake"
          post "inventory/waste-events", to: "inventory#record_waste"
          get "customers", to: "customers#index"
          post "customers", to: "customers#create"
          get "customers/:id", to: "customers#show"
          patch "customers/:id", to: "customers#update"
          get "customers/:id/purchase-history", to: "customers#purchase_history"
          post "customers/:id/consent-events", to: "customers#record_consent"
          post "customers/:id/service-notes", to: "customers#add_note"
          post "customers/:id/privacy-cases", to: "customers#open_privacy_case"
          post "customers/:id/privacy-cases/:case_id/decisions", to: "customers#decide_privacy_case"
          post "customers/:id/anonymization", to: "customers#anonymize"
          get "customers/:id/loyalty", to: "loyalty#show"
          post "customers/:id/loyalty-adjustment-requests", to: "loyalty#request_adjustment"
          post "loyalty-adjustment-requests/:id/decisions", to: "loyalty#decide_adjustment"
          post "catalog/variants/:variant_id/availability-changes", to: "branch_availability#change"
          post "catalog-quotes", to: "catalog#quote"
          post "mobile-command-reconciliations", to: "mobile_command_reconciliations#create"
          resources :orders, only: %i[index show]
          post "orders", to: "order_operations#create"
          post "orders/:order_id/items", to: "order_operations#add_item"
          patch "orders/:order_id/items/:id", to: "order_operations#change_item_quantity"
          post "orders/:order_id/items/:id/removals", to: "order_operations#remove_item"
          post "orders/:order_id/pricing", to: "order_operations#reprice"
          post "orders/:order_id/table-reference-changes", to: "order_operations#change_table_reference"
          post "orders/:order_id/confirmations", to: "order_operations#confirm"
          post "orders/:order_id/customer-association", to: "customers#associate_order"
          post "orders/:order_id/loyalty-redemptions", to: "loyalty#redeem"
          get "orders/:order_id/payment", to: "payments#show"
          get "orders/:order_id/bank-transfer-instructions",
            to: "payments#bank_transfer_instructions"
          post "orders/:order_id/payment-attempts/cash-confirmations",
            to: "payment_operations#confirm_cash"
          post "orders/:order_id/payment-evidence/customer-claims",
            to: "payment_operations#record_customer_claim"
          post "orders/:order_id/payment-evidence/bank-observations",
            to: "payment_operations#record_bank_observation"
          post "orders/:order_id/payment-reconciliation-cases/:case_id/approvals",
            to: "payment_operations#approve_reconciliation"
          post "orders/:order_id/payment-reconciliation-cases/:case_id/rejections",
            to: "payment_operations#reject_reconciliation"
          post "orders/:order_id/payment-reconciliation-cases/:case_id/reopenings",
            to: "payment_operations#reopen_reconciliation"
          post "orders/:order_id/refunds", to: "payment_operations#request_refund"
          post "orders/:order_id/refunds/:refund_id/approvals",
            to: "payment_operations#approve_refund"
          post "orders/:order_id/refunds/:refund_id/executions",
            to: "payment_operations#execute_refund"
          post "orders/:order_id/refunds/:refund_id/execution-failures",
            to: "payment_operations#fail_refund_execution"
          get "orders/:order_id/cancellation", to: "order_cancellations#show"
          post "orders/:order_id/cancellations", to: "order_cancellations#create"
          post "orders/:order_id/cancellations/:case_id/approvals",
            to: "order_cancellations#approve"
          post "orders/:order_id/cancellations/:case_id/closures",
            to: "order_cancellations#close"
          get "orders/:order_id/cancellations/:case_id/remakes",
            to: "preparation_remakes#index"
          post "orders/:order_id/cancellations/:case_id/remakes",
            to: "preparation_remakes#create"
          post "orders/:order_id/cancellations/:case_id/remakes/:remake_id/approvals",
            to: "preparation_remakes#approve"
          post "orders/:order_id/cancellations/:case_id/remakes/:remake_id/queues",
            to: "preparation_remakes#queue"
          post "orders/:order_id/cancellations/:case_id/remakes/:remake_id/completions",
            to: "preparation_remakes#complete"
          get "cash-session", to: "cash_sessions#show"
          post "cash-sessions", to: "cash_sessions#create"
          post "cash-session/counts", to: "cash_sessions#count"
          post "cash-session/closes", to: "cash_sessions#close"
          post "cash-session/forced-closes", to: "cash_sessions#force_close"
          post "cash-session/discrepancy-dispositions", to: "cash_sessions#dispose"
          post "cash-session/handovers", to: "cash_sessions#request_handover"
          post "cash-handovers/:handover_id/acceptances", to: "cash_sessions#accept_handover"
          post "cash-session/movement-authorizations", to: "cash_sessions#authorize_movement"
          post "cash-movement-authorizations/:authorization_id/executions",
            to: "cash_sessions#execute_movement"
          get "daily-closing", to: "daily_closings#show"
          resources :print_jobs, path: "print-jobs", only: %i[index create]
          post "print-jobs/:id/submissions", to: "print_jobs#submit"
          post "print-jobs/:id/confirmations", to: "print_jobs#confirm"
          post "print-jobs/:id/failures", to: "print_jobs#fail"
          post "print-jobs/:id/unknown-outcomes", to: "print_jobs#unknown"
          post "print-jobs/:id/fallbacks", to: "print_jobs#fallback"
          post "daily-closing/provisional", to: "daily_closings#prepare"
          post "daily-closing/finalization", to: "daily_closings#finalize"
          get "orders/:order_id/payment-activity", to: "payment_operations#activity"
          get "orders/:order_id/payment-recovery", to: "payment_operations#recovery"
          get "orders/:order_id/preparation", to: "preparation_dispatches#show"
          resources :preparation_tickets, path: "preparation-tickets", only: %i[index show]
          get "preparation-handoffs", to: "preparation_handoffs#index"
          post "preparation-tickets/:ticket_id/readiness-confirmations",
            to: "preparation_handoffs#mark_ready"
          post "preparation-handoffs/:handoff_id/completions",
            to: "preparation_handoffs#hand_over"
          post "preparation-handoffs/:handoff_id/issues",
            to: "preparation_handoffs#report_issue"
          post "preparation-tickets/:ticket_id/items/:id/starts",
            to: "preparation_execution#start_item"
          post "preparation-tickets/:ticket_id/items/:id/completions",
            to: "preparation_execution#complete_item"
          post "preparation-tickets/:id/completions",
            to: "preparation_execution#complete_ticket"
        end

      end

      match "*unmatched", to: "errors#not_found", via: :all
    end
  end
end
