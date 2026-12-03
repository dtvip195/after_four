class MakeCatalogPriceRequestsExactAndImmutable < ActiveRecord::Migration[8.1]
  MAXIMUM_AMOUNT_MINOR = 9_223_372_036_854_775_807

  def up
    change_column :catalog_price_versions, :creation_request_id, :string,
      limit: 200, null: false, using: "creation_request_id::text"
    add_check_constraint :catalog_price_versions,
      "length(creation_request_id) BETWEEN 16 AND 200 " \
        "AND creation_request_id ~ '^[!-~]+$'",
      name: "catalog_price_versions_creation_request_opaque"
    add_column :catalog_price_versions, :creation_request_fingerprint, :string, limit: 64
    add_column :catalog_price_versions, :creation_result, :jsonb

    execute <<~SQL
      UPDATE public.catalog_price_versions
      SET creation_request_fingerprint = encode(
            sha256(convert_to(
              concat_ws(chr(31),
                amount_minor::text,
                brand_id::text,
                branch_id::text,
                to_char(effective_from AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
                COALESCE(
                  to_char(effective_until AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
                  '<null>'
                ),
                organization_id::text,
                variant_id::text
              ),
              'UTF8'
            )),
            'hex'
          ),
          creation_result = jsonb_build_object(
            'id', id,
            'organization_id', organization_id,
            'brand_id', brand_id,
            'branch_id', branch_id,
            'variant_id', variant_id,
            'creation_request_id', creation_request_id,
            'amount_minor', amount_minor::text,
            'currency_code', currency_code,
            'lifecycle_status', 'draft',
            'effective_from', effective_from,
            'effective_until', effective_until,
            'submitted_at', NULL,
            'published_at', NULL,
            'cancelled_at', NULL,
            'publication_decision_reference', NULL,
            'lock_version', 0
          );
    SQL

    change_column_null :catalog_price_versions, :creation_request_fingerprint, false
    change_column_null :catalog_price_versions, :creation_result, false
    add_check_constraint :catalog_price_versions,
      "creation_request_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "catalog_price_versions_creation_fingerprint_format"
    add_check_constraint :catalog_price_versions,
      "jsonb_typeof(creation_result) = 'object'",
      name: "catalog_price_versions_creation_result_object"
  end

  def down
    unless select_value(<<~SQL).to_i.zero?
      SELECT count(*) FROM public.catalog_price_versions
      WHERE creation_request_id !~
        '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
    SQL
      raise ActiveRecord::IrreversibleMigration,
        "opaque Price creation keys cannot be converted safely to UUID"
    end

    remove_check_constraint :catalog_price_versions,
      name: "catalog_price_versions_creation_result_object"
    remove_check_constraint :catalog_price_versions,
      name: "catalog_price_versions_creation_fingerprint_format"
    remove_column :catalog_price_versions, :creation_result
    remove_column :catalog_price_versions, :creation_request_fingerprint
    remove_check_constraint :catalog_price_versions,
      name: "catalog_price_versions_creation_request_opaque"
    change_column :catalog_price_versions, :creation_request_id, :uuid,
      null: false, using: "creation_request_id::uuid"
  end
end
