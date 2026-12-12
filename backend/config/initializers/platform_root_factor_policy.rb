require Rails.root.join("app/contexts/identity/domain/policies/platform_root_factor_policy")
require Rails.root.join("app/contexts/identity/domain/policies/development_platform_root_factor_policy")
require Rails.root.join("app/contexts/identity/infrastructure/platform_root_factor_policy_selection")

flag_value = ENV.fetch("PLATFORM_ROOT_DEV_SINGLE_FACTOR_ENABLED", "false")
database_name = ActiveRecord::Base.connection_db_config.database.to_s

policy = Identity::Infrastructure::PlatformRootFactorPolicySelection.resolve(
  flag_value:,
  environment: Rails.env.to_s,
  database_name:
)
if policy.version == Identity::Infrastructure::PlatformRootFactorPolicySelection::DEVELOPMENT_POLICY_VERSION
  Identity::Infrastructure::PlatformRootFactorPolicySelection.ensure_schema_ready!(
    policy:,
    migration_versions: ActiveRecord::Base.connection_pool.migration_context.get_all_versions
  )
end

Rails.configuration.x.platform_auth.root_factor_policy = policy
