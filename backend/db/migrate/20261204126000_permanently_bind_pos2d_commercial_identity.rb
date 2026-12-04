class PermanentlyBindPos2dCommercialIdentity < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      LOCK TABLE public.orders, public.order_items IN ACCESS EXCLUSIVE MODE;

      CREATE TABLE public.order_item_ownerships (
        order_item_id uuid PRIMARY KEY,
        order_id uuid NOT NULL,
        branch_id uuid NOT NULL,
        established_at timestamptz NOT NULL,
        retired_at timestamptz,
        CONSTRAINT order_item_ownerships_established_at_finite
          CHECK (isfinite(established_at)),
        CONSTRAINT order_item_ownerships_retired_at_valid
          CHECK (retired_at IS NULL OR (isfinite(retired_at) AND retired_at >= established_at)),
        CONSTRAINT fk_order_item_ownerships_order_branch
          FOREIGN KEY (order_id, branch_id)
          REFERENCES public.orders(id, branch_id)
          ON DELETE RESTRICT
      );

      INSERT INTO public.order_item_ownerships (
        order_item_id, order_id, branch_id, established_at
      )
      SELECT items.id, items.order_id, orders.branch_id, items.created_at
        FROM public.order_items AS items
        JOIN public.orders AS orders ON orders.id = items.order_id;

      CREATE FUNCTION public.protect_order_commercial_schema_version()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner name;
        maintenance_session boolean;
      BEGIN
        SELECT roles.rolname
          INTO table_owner
          FROM pg_catalog.pg_class AS tables
          JOIN pg_catalog.pg_roles AS roles ON roles.oid = tables.relowner
         WHERE tables.oid = TG_RELID;

        maintenance_session := session_user = table_owner
          OR pg_catalog.pg_has_role(session_user, table_owner, 'MEMBER');

        IF TG_OP = 'INSERT' AND NEW.commercial_schema_version <> 2 AND NOT maintenance_session THEN
          RAISE EXCEPTION 'order_current_commercial_schema_required'
            USING ERRCODE = '23514', CONSTRAINT = 'order_current_commercial_schema_required';
        END IF;

        IF TG_OP = 'UPDATE'
           AND NEW.commercial_schema_version IS DISTINCT FROM OLD.commercial_schema_version
           AND NOT maintenance_session THEN
          RAISE EXCEPTION 'order_commercial_schema_version_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'order_commercial_schema_version_immutable';
        END IF;

        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER orders_protect_commercial_schema_version
      BEFORE INSERT OR UPDATE OF commercial_schema_version ON public.orders
      FOR EACH ROW EXECUTE FUNCTION public.protect_order_commercial_schema_version();

      CREATE FUNCTION public.claim_order_item_identity()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        owning_branch_id uuid;
      BEGIN
        IF EXISTS (
          SELECT 1
            FROM public.order_item_ownerships AS ownerships
           WHERE ownerships.order_item_id = NEW.id
        ) THEN
          RAISE EXCEPTION 'order_item_identity_already_claimed'
            USING ERRCODE = '23505', CONSTRAINT = 'order_item_identity_already_claimed';
        END IF;

        SELECT orders.branch_id
          INTO owning_branch_id
          FROM public.orders AS orders
         WHERE orders.id = NEW.order_id
         FOR KEY SHARE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'order_item_identity_requires_order'
            USING ERRCODE = '23503', CONSTRAINT = 'order_item_identity_requires_order';
        END IF;

        INSERT INTO public.order_item_ownerships (
          order_item_id, order_id, branch_id, established_at
        ) VALUES (
          NEW.id, NEW.order_id, owning_branch_id, transaction_timestamp()
        );
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.retire_order_item_identity()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        UPDATE public.order_item_ownerships
           SET retired_at = transaction_timestamp()
         WHERE order_item_id = OLD.id
           AND order_id = OLD.order_id
           AND retired_at IS NULL;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'order_item_identity_ownership_missing'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_identity_ownership_missing';
        END IF;
        RETURN OLD;
      END;
      $function$;

      CREATE TRIGGER order_items_claim_permanent_identity
      BEFORE INSERT ON public.order_items
      FOR EACH ROW EXECUTE FUNCTION public.claim_order_item_identity();

      CREATE TRIGGER order_items_retire_permanent_identity
      AFTER DELETE ON public.order_items
      FOR EACH ROW EXECUTE FUNCTION public.retire_order_item_identity();

      REVOKE ALL ON FUNCTION public.protect_order_commercial_schema_version() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.claim_order_item_identity() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.retire_order_item_identity() FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "permanent Order Item ownership and commercial schema history cannot be safely discarded"
  end
end
