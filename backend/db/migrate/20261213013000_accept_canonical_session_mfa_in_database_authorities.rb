class AcceptCanonicalSessionMfaInDatabaseAuthorities < ActiveRecord::Migration[8.1]
  AUTHORITY_FUNCTIONS = %w[
    order_open_commercial_transition
    payment_financial_authority_is_current
    payment_refund_authority_is_current
    payment_review_authority_is_current
    preparation_open_execution_transition
    reporting_daily_close_authority_is_current
  ].freeze

  LEGACY_PREDICATE = "assurances.action_code = p_capability".freeze
  CANONICAL_PREDICATE =
    "assurances.action_code IN ('identity.session.mfa', p_capability)".freeze

  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    quoted_names = AUTHORITY_FUNCTIONS.map { |name| connection.quote(name) }.join(", ")

    execute <<~SQL
      DO $migration$
      DECLARE
        v_name text;
        v_definition text;
        v_rewritten text;
        v_match_count integer;
      BEGIN
        FOREACH v_name IN ARRAY ARRAY[#{quoted_names}]::text[] LOOP
          SELECT pg_catalog.pg_get_functiondef(procedures.oid)
            INTO STRICT v_definition
            FROM pg_catalog.pg_proc AS procedures
            JOIN pg_catalog.pg_namespace AS namespaces
              ON namespaces.oid = procedures.pronamespace
           WHERE namespaces.nspname = 'public'
             AND procedures.proname = v_name;

          v_match_count := (
            char_length(v_definition) -
            char_length(replace(v_definition, #{connection.quote(LEGACY_PREDICATE)}, ''))
          ) / char_length(#{connection.quote(LEGACY_PREDICATE)});
          IF v_match_count <> 1 THEN
            RAISE EXCEPTION
              'Expected one legacy Session MFA predicate in %, found %',
              v_name, v_match_count;
          END IF;

          v_rewritten := replace(
            v_definition,
            #{connection.quote(LEGACY_PREDICATE)},
            #{connection.quote(CANONICAL_PREDICATE)}
          );
          EXECUTE v_rewritten;
        END LOOP;
      EXCEPTION
        WHEN no_data_found THEN
          RAISE EXCEPTION 'Required database authority function is missing';
        WHEN too_many_rows THEN
          RAISE EXCEPTION 'Database authority function name is ambiguous';
      END
      $migration$;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "canonical WebAuthn Session MFA authority must remain accepted"
  end
end
