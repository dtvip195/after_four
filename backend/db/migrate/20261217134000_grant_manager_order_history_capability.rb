class GrantManagerOrderHistoryCapability < ActiveRecord::Migration[8.1]
  CAPABILITY = "pos.orders.history.read".freeze

  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    execute <<~SQL
      INSERT INTO public.permission_grants (
        id, permission_profile_revision_id, capability_code, created_at, updated_at
      )
      SELECT gen_random_uuid(), revisions.id, #{connection.quote(CAPABILITY)},
             statement_timestamp(), statement_timestamp()
        FROM public.permission_profile_revisions AS revisions
        JOIN public.permission_profiles AS profiles
          ON profiles.id = revisions.permission_profile_id
       WHERE profiles.system_key = 'manager'
         AND revisions.status = 'published'
         AND NOT EXISTS (
           SELECT 1 FROM public.permission_grants AS grants
            WHERE grants.permission_profile_revision_id = revisions.id
              AND grants.capability_code = #{connection.quote(CAPABILITY)}
         );
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Published Manager authority may already rely on Order history access"
  end
end
