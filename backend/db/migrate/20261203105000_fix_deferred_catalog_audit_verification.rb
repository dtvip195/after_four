class FixDeferredCatalogAuditVerification < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.catalog_require_runtime_audit()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        current_record public.catalog_runtime_pending_audits%ROWTYPE;
      BEGIN
        SELECT * INTO current_record
        FROM public.catalog_runtime_pending_audits
        WHERE id = NEW.id;
        IF NOT FOUND THEN
          RETURN NULL;
        END IF;
        IF NOT current_record.audited OR current_record.event_id IS NULL THEN
          RAISE EXCEPTION 'Catalog runtime mutation must commit with matching audit evidence'
            USING ERRCODE = '42501';
        END IF;
        DELETE FROM public.catalog_runtime_pending_audits WHERE id = current_record.id;
        DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = current_record.context_id;
        RETURN NULL;
      END;
      $function$;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "deferred Catalog audit verification must read the current pending state"
  end
end
