require_relative "../../app/contexts/platform/audit_evidence/infrastructure/structure_sql_security_supplement"

Rake::Task["db:schema:dump"].enhance do
  structure_path = ENV.fetch("SCHEMA", Rails.root.join("db/structure.sql").to_s)
  Platform::AuditEvidence::Infrastructure::StructureSqlSecuritySupplement.apply!(structure_path)
end
