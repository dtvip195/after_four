class NormalizeBrandRootedDatabaseFunctions < ActiveRecord::Migration[8.1]
  def up
    affected_functions.each do |function|
      definition = function.fetch("definition")
        .gsub("brands.brand_id", "brands.id")
        .gsub("NEW.brand_id, NEW.brand_id", "NEW.brand_id")
        .gsub("OLD.brand_id, OLD.brand_id", "OLD.brand_id")
      execute definition
    end

    if index_name_exists?(:employees, :uq_employees_id_organization)
      rename_index :employees, :uq_employees_id_organization, :uq_employees_id_brand
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Invalid Organization bridge references were intentionally removed"
  end

  private

  def affected_functions
    select_all(<<~SQL)
      SELECT pg_get_functiondef(procedures.oid) AS definition
      FROM pg_proc AS procedures
      JOIN pg_namespace AS namespaces ON namespaces.oid = procedures.pronamespace
      WHERE namespaces.nspname = 'public'
        AND procedures.prokind = 'f'
        AND (
          pg_get_functiondef(procedures.oid) LIKE '%brands.brand_id%'
          OR pg_get_functiondef(procedures.oid) LIKE '%NEW.brand_id, NEW.brand_id%'
          OR pg_get_functiondef(procedures.oid) LIKE '%OLD.brand_id, OLD.brand_id%'
        )
      ORDER BY procedures.oid
    SQL
  end
end
