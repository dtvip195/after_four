require_relative "../after_four/structure_sql_security_supplement"

Rake::Task["db:schema:dump"].enhance do
  structure_path = ENV.fetch("SCHEMA", Rails.root.join("db/structure.sql").to_s)
  AfterFour::StructureSqlSecuritySupplement.apply!(structure_path)
end
