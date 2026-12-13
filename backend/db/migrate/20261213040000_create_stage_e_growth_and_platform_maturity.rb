class CreateStageEGrowthAndPlatformMaturity < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '60s'"

    create_customer_profiles!
    create_customer_evidence!
    link_orders_to_customers!
    create_loyalty!
    create_branch_onboarding!
    protect_immutable_evidence!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Stage E Customer, consent, Loyalty and Branch-onboarding evidence is retained"
  end

  private

  def create_customer_profiles!
    create_table :customer_profiles, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :brand, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :created_branch, null: false, type: :uuid,
        foreign_key: { to_table: :branches, on_delete: :restrict }, index: false
      table.string :lifecycle_status, null: false, limit: 24, default: "active"
      table.text :profile_ciphertext, null: false
      table.string :phone_digest, limit: 64
      table.string :phone_last_four, limit: 4
      table.string :email_digest, limit: 64
      table.string :contact_verification_state, null: false, limit: 24, default: "unverified"
      table.string :preferred_language, null: false, limit: 8, default: "vi"
      table.string :retention_policy_code, null: false, limit: 64,
        default: "pending-qualified-legal-review-v1"
      table.string :creation_idempotency_key, null: false, limit: 200
      table.timestamp :retention_review_due_at, precision: 6
      table.timestamp :anonymized_at, precision: 6
      table.uuid :created_by_actor_id, null: false
      table.uuid :updated_by_actor_id, null: false
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_foreign_key :customer_profiles, :users, column: :created_by_actor_id, on_delete: :restrict
    add_foreign_key :customer_profiles, :users, column: :updated_by_actor_id, on_delete: :restrict
    add_index :customer_profiles, [ :organization_id, :phone_digest ], unique: true,
      where: "phone_digest IS NOT NULL", name: "uq_customer_profiles_current_phone"
    add_index :customer_profiles, [ :organization_id, :email_digest ],
      where: "email_digest IS NOT NULL", name: "ix_customer_profiles_email"
    add_index :customer_profiles, [ :organization_id, :lifecycle_status, :created_at ],
      name: "ix_customer_profiles_directory"
    add_index :customer_profiles, [ :organization_id, :creation_idempotency_key ], unique: true,
      name: "uq_customer_profiles_creation_request"
    add_check_constraint :customer_profiles,
      "lifecycle_status IN ('active', 'inactive', 'anonymized') AND " \
        "contact_verification_state IN ('unverified', 'verified') AND " \
        "preferred_language IN ('vi', 'en') AND " \
        "((lifecycle_status = 'anonymized' AND phone_digest IS NULL AND phone_last_four IS NULL " \
        "AND email_digest IS NULL AND anonymized_at IS NOT NULL) OR " \
        "(lifecycle_status <> 'anonymized' AND phone_digest ~ '^[0-9a-f]{64}$' " \
        "AND phone_last_four ~ '^[0-9]{4}$' AND anonymized_at IS NULL))",
      name: "customer_profiles_lifecycle"

    create_table :customer_phone_admissions, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :phone_digest, null: false, limit: 64
      table.string :admission_state, null: false, limit: 24
      table.references :customer_profile, type: :uuid, foreign_key: { on_delete: :restrict }, index: false
      table.string :restriction_reason, limit: 120
      table.timestamp :restricted_at, precision: 6
      table.timestamps null: false
    end
    add_index :customer_phone_admissions, [ :organization_id, :phone_digest ], unique: true,
      name: "uq_customer_phone_admissions"
    add_index :customer_phone_admissions, :customer_profile_id, unique: true,
      where: "admission_state = 'current'", name: "uq_customer_phone_current_profile"
    add_check_constraint :customer_phone_admissions,
      "phone_digest ~ '^[0-9a-f]{64}$' AND ((admission_state = 'current' " \
        "AND customer_profile_id IS NOT NULL AND restriction_reason IS NULL AND restricted_at IS NULL) OR " \
        "(admission_state = 'restricted' AND customer_profile_id IS NULL " \
        "AND restriction_reason IS NOT NULL AND restricted_at IS NOT NULL))",
      name: "customer_phone_admissions_lifecycle"
  end

  def create_customer_evidence!
    create_table :customer_consent_events, id: :uuid do |table|
      table.references :customer_profile, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :purpose_code, null: false, limit: 48
      table.string :decision, null: false, limit: 24
      table.string :notice_version, null: false, limit: 80
      table.string :collection_context, null: false, limit: 80
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :occurred_at, null: false, precision: 6
    end
    add_foreign_key :customer_consent_events, :users, column: :actor_id, on_delete: :restrict
    add_index :customer_consent_events,
      [ :customer_profile_id, :purpose_code, :occurred_at, :id ],
      name: "ix_customer_consent_timeline"
    add_index :customer_consent_events, [ :organization_id, :idempotency_key ], unique: true,
      name: "uq_customer_consent_request"
    add_check_constraint :customer_consent_events,
      "purpose_code IN ('service_contact', 'marketing_sms', 'marketing_email', 'marketing_call') " \
        "AND decision IN ('granted', 'withdrawn') AND " \
        "length(btrim(notice_version)) BETWEEN 1 AND 80 AND " \
        "length(btrim(collection_context)) BETWEEN 1 AND 80",
      name: "customer_consent_events_shape"

    create_table :customer_service_notes, id: :uuid do |table|
      table.references :customer_profile, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.text :note_ciphertext, null: false
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :occurred_at, null: false, precision: 6
    end
    add_foreign_key :customer_service_notes, :users, column: :actor_id, on_delete: :restrict
    add_index :customer_service_notes, [ :organization_id, :idempotency_key ], unique: true,
      name: "uq_customer_service_notes_request"
    add_index :customer_service_notes, [ :customer_profile_id, :occurred_at ],
      name: "ix_customer_service_notes_timeline"

    create_table :customer_privacy_cases, id: :uuid do |table|
      table.references :customer_profile, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :request_type, null: false, limit: 32
      table.string :status, null: false, limit: 32, default: "received"
      table.string :verification_state, null: false, limit: 32, default: "pending"
      table.string :policy_code, null: false, limit: 80
      table.uuid :opened_by_actor_id, null: false
      table.timestamp :initial_response_due_at, null: false, precision: 6
      table.timestamp :action_due_at, null: false, precision: 6
      table.timestamp :completed_at, precision: 6
      table.text :decision_ciphertext
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_foreign_key :customer_privacy_cases, :users, column: :opened_by_actor_id,
      on_delete: :restrict
    add_index :customer_privacy_cases, [ :organization_id, :status, :action_due_at ],
      name: "ix_customer_privacy_cases_queue"
    add_check_constraint :customer_privacy_cases,
      "request_type IN ('access', 'correction', 'restriction', 'objection', 'withdrawal', " \
        "'export', 'anonymization') AND status IN ('received', 'verifying', 'approved', " \
        "'rejected', 'completed') AND verification_state IN ('pending', 'verified', 'failed')",
      name: "customer_privacy_cases_lifecycle"

    create_table :customer_data_access_events, id: :uuid do |table|
      table.references :customer_profile, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.uuid :actor_id, null: false
      table.string :access_kind, null: false, limit: 48
      table.string :purpose_code, null: false, limit: 64
      table.jsonb :field_set, null: false, default: []
      table.timestamp :occurred_at, null: false, precision: 6
    end
    add_foreign_key :customer_data_access_events, :users, column: :actor_id, on_delete: :restrict
    add_index :customer_data_access_events, [ :customer_profile_id, :occurred_at ],
      name: "ix_customer_data_access_timeline"
    add_check_constraint :customer_data_access_events,
      "jsonb_typeof(field_set) = 'array' AND length(btrim(purpose_code)) BETWEEN 1 AND 64",
      name: "customer_data_access_events_shape"
  end

  def link_orders_to_customers!
    add_reference :orders, :customer_profile, type: :uuid,
      foreign_key: { on_delete: :restrict }, index: true
    add_column :orders, :gross_total_amount, :bigint
    add_column :orders, :loyalty_redemption_amount, :bigint, null: false, default: 0
    execute "UPDATE public.orders SET gross_total_amount = total_amount"
    change_column_null :orders, :gross_total_amount, false
    add_check_constraint :orders,
      "gross_total_amount >= 0 AND loyalty_redemption_amount >= 0 " \
        "AND total_amount = gross_total_amount - loyalty_redemption_amount " \
        "AND (loyalty_redemption_amount = 0 OR loyalty_redemption_amount < gross_total_amount)",
      name: "orders_stage_e_totals"
    replace_order_item_contract!
  end

  def replace_order_item_contract!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.enforce_order_item_contract()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        contract_order_id uuid;
        order_status varchar;
        order_total bigint;
        order_gross_total bigint;
        order_redemption bigint;
        order_currency varchar;
        schema_version smallint;
        item_count integer;
        unconfirmed_count integer;
        confirmed_count integer;
        item_total numeric;
        currency_count integer;
        item_currency varchar;
      BEGIN
        IF TG_TABLE_NAME = 'orders' THEN
          contract_order_id := NEW.id;
        ELSIF TG_OP = 'DELETE' THEN
          contract_order_id := OLD.order_id;
        ELSE
          contract_order_id := NEW.order_id;
        END IF;

        SELECT status, total_amount, gross_total_amount, loyalty_redemption_amount,
               currency_code, commercial_schema_version
          INTO order_status, order_total, order_gross_total, order_redemption,
               order_currency, schema_version
          FROM public.orders WHERE id = contract_order_id FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'order_item_contract requires an existing Order'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        SELECT COUNT(*), COUNT(*) FILTER (WHERE confirmed_at IS NULL),
               COUNT(*) FILTER (WHERE confirmed_at IS NOT NULL),
               COALESCE(SUM(line_total_amount::numeric), 0),
               COUNT(DISTINCT currency_code), MIN(currency_code)
          INTO item_count, unconfirmed_count, confirmed_count, item_total,
               currency_count, item_currency
          FROM public.order_items WHERE order_id = contract_order_id;

        IF item_count > 0 AND (
          item_total <> order_gross_total::numeric OR
          order_total <> order_gross_total - order_redemption OR
          currency_count <> 1 OR item_currency IS DISTINCT FROM order_currency
        ) THEN
          RAISE EXCEPTION 'order_item_contract requires exact gross, redemption and net totals'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;
        IF schema_version = 2 AND item_count = 0 AND (
          order_total <> 0 OR order_gross_total <> 0 OR order_redemption <> 0
        ) THEN
          RAISE EXCEPTION 'order_item_contract requires an empty POS 2D Order to have zero totals'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;
        IF order_status = 'draft' AND confirmed_count > 0 THEN
          RAISE EXCEPTION 'order_item_contract forbids sold evidence on a Draft Order'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;
        IF order_status NOT IN ('draft', 'cancelled') AND unconfirmed_count > 0 THEN
          RAISE EXCEPTION 'order_item_contract requires sold evidence after Draft'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;
        IF order_status = 'cancelled' AND unconfirmed_count > 0 AND (
          confirmed_count > 0 OR NOT EXISTS (
            SELECT 1 FROM public.order_cancellation_cases
             WHERE order_id = contract_order_id AND status IN ('executed', 'closed')
          )
        ) THEN
          RAISE EXCEPTION 'order_item_contract requires one executed cancellation case for unsold evidence'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;
        IF schema_version = 2 AND order_status IN ('confirmed', 'held', 'expired')
           AND item_count = 0 THEN
          RAISE EXCEPTION 'order_item_contract requires a nonempty POS 2D Order'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;
        RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.enforce_order_item_contract() FROM PUBLIC;
    SQL
  end

  def create_loyalty!
    create_table :loyalty_accounts, id: :uuid do |table|
      table.references :customer_profile, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :brand, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :status, null: false, limit: 24, default: "active"
      table.bigint :points_balance, null: false, default: 0
      table.bigint :movement_sequence, null: false, default: 0
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_index :loyalty_accounts, :customer_profile_id, unique: true,
      name: "uq_loyalty_accounts_customer"
    add_check_constraint :loyalty_accounts,
      "status IN ('active', 'frozen') AND movement_sequence >= 0",
      name: "loyalty_accounts_lifecycle"

    create_table :loyalty_ledger_entries, id: :uuid do |table|
      table.references :loyalty_account, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.bigint :sequence_number, null: false
      table.string :movement_type, null: false, limit: 32
      table.bigint :points_delta, null: false
      table.bigint :balance_after, null: false
      table.string :source_type, null: false, limit: 48
      table.uuid :source_id, null: false
      table.references :reversal_of_entry, type: :uuid,
        foreign_key: { to_table: :loyalty_ledger_entries, on_delete: :restrict }, index: false
      table.uuid :actor_id, null: false
      table.string :reason, limit: 500
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :effective_at, null: false, precision: 6
      table.timestamp :recorded_at, null: false, precision: 6
    end
    add_foreign_key :loyalty_ledger_entries, :users, column: :actor_id, on_delete: :restrict
    add_index :loyalty_ledger_entries, [ :loyalty_account_id, :sequence_number ], unique: true,
      name: "uq_loyalty_ledger_sequence"
    add_index :loyalty_ledger_entries, [ :loyalty_account_id, :idempotency_key ], unique: true,
      name: "uq_loyalty_ledger_request"
    add_index :loyalty_ledger_entries,
      [ :loyalty_account_id, :source_type, :source_id, :movement_type ], unique: true,
      name: "uq_loyalty_ledger_source_movement"
    add_index :loyalty_ledger_entries, [ :branch_id, :recorded_at, :id ],
      name: "ix_loyalty_ledger_branch_history"
    add_check_constraint :loyalty_ledger_entries,
      "sequence_number > 0 AND points_delta <> 0 AND movement_type IN " \
        "('earn', 'redeem', 'refund_reversal', 'redemption_reversal', 'manual_adjustment') " \
        "AND ((movement_type IN ('earn', 'redemption_reversal') AND points_delta > 0) OR " \
        "(movement_type IN ('redeem', 'refund_reversal') AND points_delta < 0) OR " \
        "movement_type = 'manual_adjustment')",
      name: "loyalty_ledger_entries_shape"

    create_table :order_loyalty_redemptions, id: :uuid do |table|
      table.references :order, null: false, type: :uuid, foreign_key: { on_delete: :restrict }, index: false
      table.references :loyalty_account, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :ledger_entry, null: false, type: :uuid,
        foreign_key: { to_table: :loyalty_ledger_entries, on_delete: :restrict }, index: false
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.bigint :requested_points, null: false
      table.bigint :points, null: false
      table.bigint :amount_vnd, null: false
      table.string :status, null: false, limit: 24, default: "applied"
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :applied_at, null: false, precision: 6
    end
    add_foreign_key :order_loyalty_redemptions, :users, column: :actor_id, on_delete: :restrict
    add_index :order_loyalty_redemptions, :order_id, unique: true,
      name: "uq_order_loyalty_redemptions_order"
    add_index :order_loyalty_redemptions, [ :organization_id, :idempotency_key ], unique: true,
      name: "uq_order_loyalty_redemptions_request"
    add_check_constraint :order_loyalty_redemptions,
      "requested_points >= points AND points >= 10 AND amount_vnd > 0 " \
        "AND status IN ('applied', 'reversed')",
      name: "order_loyalty_redemptions_shape"

    create_table :loyalty_adjustment_requests, id: :uuid do |table|
      table.references :loyalty_account, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.bigint :points_delta, null: false
      table.string :reason, null: false, limit: 500
      table.string :status, null: false, limit: 24, default: "requested"
      table.uuid :requested_by_actor_id, null: false
      table.uuid :decided_by_actor_id
      table.string :decision_idempotency_key, limit: 200
      table.references :ledger_entry, type: :uuid,
        foreign_key: { to_table: :loyalty_ledger_entries, on_delete: :restrict }, index: false
      table.timestamp :decided_at, precision: 6
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_foreign_key :loyalty_adjustment_requests, :users,
      column: :requested_by_actor_id, on_delete: :restrict
    add_foreign_key :loyalty_adjustment_requests, :users,
      column: :decided_by_actor_id, on_delete: :restrict
    add_index :loyalty_adjustment_requests,
      [ :organization_id, :decision_idempotency_key ], unique: true,
      name: "uq_loyalty_adjustment_requests_decision"
    add_check_constraint :loyalty_adjustment_requests,
      "points_delta <> 0 AND length(btrim(reason)) BETWEEN 1 AND 500 AND " \
        "((status = 'requested' AND decided_by_actor_id IS NULL AND decided_at IS NULL " \
        "AND ledger_entry_id IS NULL AND decision_idempotency_key IS NULL) OR " \
        "(status = 'approved' AND decided_by_actor_id IS NOT NULL " \
        "AND decided_at IS NOT NULL AND ledger_entry_id IS NOT NULL " \
        "AND decision_idempotency_key IS NOT NULL) OR " \
        "(status = 'rejected' AND decided_by_actor_id IS NOT NULL AND decided_at IS NOT NULL " \
        "AND ledger_entry_id IS NULL AND decision_idempotency_key IS NOT NULL)) AND " \
        "(decision_idempotency_key IS NULL OR length(decision_idempotency_key) BETWEEN 16 AND 200)",
      name: "loyalty_adjustment_requests_lifecycle"
  end

  def create_branch_onboarding!
    create_table :branch_operational_profiles, id: :uuid do |table|
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :brand, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :onboarding_status, null: false, limit: 24, default: "configuring"
      table.jsonb :prerequisites, null: false, default: {}
      table.jsonb :operational_settings, null: false, default: {}
      table.uuid :created_by_actor_id, null: false
      table.uuid :updated_by_actor_id, null: false
      table.timestamp :activated_at, precision: 6
      table.timestamp :suspended_at, precision: 6
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_foreign_key :branch_operational_profiles, :users,
      column: :created_by_actor_id, on_delete: :restrict
    add_foreign_key :branch_operational_profiles, :users,
      column: :updated_by_actor_id, on_delete: :restrict
    add_index :branch_operational_profiles, :branch_id, unique: true,
      name: "uq_branch_operational_profiles_branch"
    add_check_constraint :branch_operational_profiles,
      "onboarding_status IN ('configuring', 'ready', 'active', 'suspended') " \
        "AND jsonb_typeof(prerequisites) = 'object' AND jsonb_typeof(operational_settings) = 'object' " \
        "AND ((onboarding_status = 'active' AND activated_at IS NOT NULL AND suspended_at IS NULL) OR " \
        "(onboarding_status = 'suspended' AND suspended_at IS NOT NULL) OR " \
        "onboarding_status IN ('configuring', 'ready'))",
      name: "branch_operational_profiles_lifecycle"
  end

  def protect_immutable_evidence!
    execute <<~SQL
      CREATE FUNCTION public.protect_stage_e_evidence()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Stage E evidence is append-only' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE TRIGGER customer_consent_events_immutable
        BEFORE UPDATE OR DELETE ON public.customer_consent_events
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_e_evidence();
      CREATE TRIGGER customer_service_notes_immutable
        BEFORE UPDATE OR DELETE ON public.customer_service_notes
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_e_evidence();
      CREATE TRIGGER customer_data_access_events_immutable
        BEFORE UPDATE OR DELETE ON public.customer_data_access_events
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_e_evidence();
      CREATE TRIGGER loyalty_ledger_entries_immutable
        BEFORE UPDATE OR DELETE ON public.loyalty_ledger_entries
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_e_evidence();

      REVOKE ALL ON TABLE public.customer_consent_events, public.customer_service_notes,
        public.customer_data_access_events, public.loyalty_ledger_entries FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.protect_stage_e_evidence() FROM PUBLIC;
    SQL
  end
end
