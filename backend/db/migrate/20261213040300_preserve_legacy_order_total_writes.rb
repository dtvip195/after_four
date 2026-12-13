class PreserveLegacyOrderTotalWrites < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '60s'"

    execute <<~SQL
      CREATE FUNCTION public.maintain_stage_e_order_totals()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NEW.loyalty_redemption_amount = 0 AND (
          (TG_OP = 'INSERT' AND NEW.gross_total_amount IS NULL) OR
          (TG_OP = 'UPDATE'
            AND NEW.total_amount IS DISTINCT FROM OLD.total_amount
            AND NEW.gross_total_amount IS NOT DISTINCT FROM OLD.gross_total_amount)
        ) THEN
          NEW.gross_total_amount := NEW.total_amount;
        END IF;

        RETURN NEW;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.maintain_stage_e_order_totals() FROM PUBLIC;

      CREATE TRIGGER orders_maintain_stage_e_totals
        BEFORE INSERT OR UPDATE OF total_amount, gross_total_amount, loyalty_redemption_amount
        ON public.orders
        FOR EACH ROW EXECUTE FUNCTION public.maintain_stage_e_order_totals();
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Stage E compatibility for pre-loyalty Order writers must remain active"
  end
end
