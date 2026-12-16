require_relative "../../app/contexts/platform/audit_evidence/infrastructure/pos_order_registrations"

class RegisterPos2dOrderAuditEvents < ActiveRecord::Migration[8.1]
  def up
    execute Platform::AuditEvidence::Infrastructure::PosOrderRegistrations.catalog_insert_sql(
      catalog_table: "public.organization_audit_event_catalog"
    )
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "approved append-only POS Order audit registrations cannot be removed"
  end
end
