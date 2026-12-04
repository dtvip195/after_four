class PreserveIdentityCsrfVerificationContract < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.identity_verify_session_csrf(
        p_session_id uuid,
        p_user_id uuid,
        p_csrf_verifier_digest varchar,
        p_verified_at timestamptz,
        p_unlock_interval interval
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1
          FROM public.authentication_sessions AS sessions
          WHERE sessions.id = p_session_id
            AND sessions.user_id = p_user_id
            AND sessions.csrf_verifier_digest = p_csrf_verifier_digest
        );
      $function$;

      REVOKE ALL ON FUNCTION public.identity_verify_session_csrf(
        uuid, uuid, varchar, timestamptz, interval
      ) FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "the reviewed Identity CSRF verification boundary must not be weakened in place"
  end
end
