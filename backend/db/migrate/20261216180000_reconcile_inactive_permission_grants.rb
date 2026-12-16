class ReconcileInactivePermissionGrants < ActiveRecord::Migration[8.1]
  INACTIVE_IDENTIFIERS = %w[
    workforce.staff.read
    reports.view
    reports.export
  ].freeze
  REASON = "not_registered_by_runtime_authorization".freeze

  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "LOCK TABLE public.permission_grants IN SHARE ROW EXCLUSIVE MODE"

    create_table :deprecated_permission_grant_evidence, id: :uuid do |table|
      table.uuid :permission_profile_revision_id, null: false
      table.string :capability_code, null: false, limit: 120
      table.string :reconciliation_reason, null: false, limit: 80
      table.datetime :original_created_at, null: false
      table.datetime :original_updated_at, null: false
      table.datetime :reconciled_at, null: false
    end
    add_foreign_key :deprecated_permission_grant_evidence, :permission_profile_revisions,
      on_delete: :restrict
    add_index :deprecated_permission_grant_evidence, :permission_profile_revision_id,
      name: :ix_deprecated_permission_grants_revision
    add_check_constraint :deprecated_permission_grant_evidence,
      "capability_code IN ('workforce.staff.read', 'reports.view', 'reports.export')",
      name: :deprecated_permission_grants_identifier
    add_check_constraint :deprecated_permission_grant_evidence,
      "reconciliation_reason = '#{REASON}'",
      name: :deprecated_permission_grants_reason

    execute <<~SQL
      INSERT INTO public.deprecated_permission_grant_evidence (
        id, permission_profile_revision_id, capability_code, reconciliation_reason,
        original_created_at, original_updated_at, reconciled_at
      )
      SELECT grants.id, grants.permission_profile_revision_id, grants.capability_code,
             '#{REASON}', grants.created_at, grants.updated_at, statement_timestamp()
      FROM public.permission_grants AS grants
      WHERE grants.capability_code IN (#{quoted_identifiers})
      ON CONFLICT (id) DO NOTHING;

      DELETE FROM public.permission_grants AS grants
      USING public.deprecated_permission_grant_evidence AS evidence
      WHERE grants.id = evidence.id
        AND grants.permission_profile_revision_id = evidence.permission_profile_revision_id
        AND grants.capability_code = evidence.capability_code;
    SQL

    add_check_constraint :permission_grants,
      "capability_code NOT IN ('workforce.staff.read', 'reports.view', 'reports.export')",
      name: :permission_grants_inactive_identifier

    execute <<~SQL
      CREATE FUNCTION public.protect_deprecated_permission_grant_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Deprecated Permission Grant evidence is immutable'
          USING ERRCODE = '42501';
      END;
      $function$;

      CREATE TRIGGER deprecated_permission_grant_evidence_immutable
      BEFORE UPDATE OR DELETE ON public.deprecated_permission_grant_evidence
      FOR EACH ROW EXECUTE FUNCTION public.protect_deprecated_permission_grant_evidence();

      REVOKE ALL ON FUNCTION public.protect_deprecated_permission_grant_evidence() FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "inactive Permission Grant reconciliation evidence cannot be returned to active authority"
  end

  private

  def quoted_identifiers
    INACTIVE_IDENTIFIERS.map { |identifier| connection.quote(identifier) }.join(", ")
  end
end
