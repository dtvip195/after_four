require_relative "../../app/contexts/platform/audit_evidence/infrastructure/catalog_commercial_registrations"

class RegisterCatalogCommercialAuditEvents < ActiveRecord::Migration[8.1]
  def up
    execute Platform::AuditEvidence::Infrastructure::CatalogCommercialRegistrations.catalog_insert_sql(
      catalog_table: "public.organization_audit_event_catalog"
    )
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "approved append-only Catalog audit registrations cannot be removed"
  end
end
