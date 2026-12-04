class CreatePos2dRepricingAcceptanceEvidence < ActiveRecord::Migration[8.1]
  def up
    create_table :order_repricing_acceptances, id: :uuid do |table|
      table.uuid :branch_id, null: false
      table.uuid :order_id, null: false
      table.uuid :order_item_id, null: false
      table.string :operation_type, null: false, limit: 40
      table.string :idempotency_key, null: false, limit: 200
      table.integer :acceptance_sequence, null: false
      table.uuid :before_price_version_id, null: false
      table.uuid :after_price_version_id, null: false
      table.string :before_evidence_fingerprint, null: false, limit: 64
      table.string :after_evidence_fingerprint, null: false, limit: 64
      table.bigint :before_unit_price_amount, null: false
      table.bigint :after_unit_price_amount, null: false
      table.uuid :before_publication_decision_reference, null: false
      table.uuid :after_publication_decision_reference, null: false
      table.string :currency_code, null: false, limit: 3
      table.integer :quantity, null: false
      table.uuid :actor_id, null: false
      table.datetime :accepted_at, null: false, precision: 6
      table.uuid :correlation_id, null: false
      table.timestamps precision: 6
    end

    add_index :order_repricing_acceptances,
      [ :order_id, :idempotency_key, :order_item_id ],
      unique: true,
      name: "uq_order_repricing_acceptances_operation_item"
    add_index :order_repricing_acceptances,
      [ :order_item_id, :acceptance_sequence ],
      unique: true,
      name: "uq_order_repricing_acceptances_item_sequence"
    add_check_constraint :order_repricing_acceptances,
      "operation_type = 'draft_reprice'",
      name: "order_repricing_acceptances_operation_valid"
    add_check_constraint :order_repricing_acceptances,
      "acceptance_sequence > 0",
      name: "order_repricing_acceptances_sequence_positive"
    add_check_constraint :order_repricing_acceptances,
      "before_evidence_fingerprint ~ '^[0-9a-f]{64}$' AND " \
        "after_evidence_fingerprint ~ '^[0-9a-f]{64}$' AND " \
        "before_evidence_fingerprint <> after_evidence_fingerprint",
      name: "order_repricing_acceptances_fingerprints_valid"
    add_check_constraint :order_repricing_acceptances,
      "before_unit_price_amount > 0 AND after_unit_price_amount > 0",
      name: "order_repricing_acceptances_amounts_positive"
    add_check_constraint :order_repricing_acceptances,
      "currency_code = 'VND' AND quantity BETWEEN 1 AND 99",
      name: "order_repricing_acceptances_context_valid"
    add_check_constraint :order_repricing_acceptances,
      "isfinite(accepted_at)",
      name: "order_repricing_acceptances_accepted_at_finite"

    execute <<~SQL
      ALTER TABLE public.order_repricing_acceptances
        ADD CONSTRAINT fk_order_repricing_acceptances_order_branch
        FOREIGN KEY (order_id, branch_id)
        REFERENCES public.orders(id, branch_id)
        ON DELETE RESTRICT;

      ALTER TABLE public.order_repricing_acceptances
        ADD CONSTRAINT fk_order_repricing_acceptances_receipt
        FOREIGN KEY (order_id, operation_type, idempotency_key)
        REFERENCES public.order_operation_receipts(order_id, operation_type, idempotency_key)
        ON DELETE RESTRICT;

      CREATE FUNCTION public.validate_order_repricing_acceptance_insert()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        PERFORM 1
          FROM public.order_items AS items
         WHERE items.id = NEW.order_item_id
           AND items.order_id = NEW.order_id
           AND items.price_version_id = NEW.after_price_version_id
           AND items.quote_evidence_fingerprint = NEW.after_evidence_fingerprint
           AND items.unit_price_amount = NEW.after_unit_price_amount
           AND items.publication_decision_reference = NEW.after_publication_decision_reference
           AND items.currency_code = NEW.currency_code
           AND items.quantity = NEW.quantity;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'order_repricing_acceptance_current_item_mismatch'
            USING ERRCODE = '23514',
                  CONSTRAINT = 'order_repricing_acceptance_current_item_mismatch';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER order_repricing_acceptances_validate_insert
      BEFORE INSERT ON public.order_repricing_acceptances
      FOR EACH ROW EXECUTE FUNCTION public.validate_order_repricing_acceptance_insert();

      CREATE FUNCTION public.protect_order_repricing_acceptance()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'order_repricing_acceptance_immutable'
          USING ERRCODE = '23514', CONSTRAINT = 'order_repricing_acceptance_immutable';
      END;
      $function$;

      CREATE TRIGGER order_repricing_acceptances_reject_mutation
      BEFORE UPDATE OR DELETE ON public.order_repricing_acceptances
      FOR EACH ROW EXECUTE FUNCTION public.protect_order_repricing_acceptance();
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "accepted repricing history is immutable commercial evidence"
  end
end
