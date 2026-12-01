if Rails.env.production?
  database_mode = ENV.fetch("AFTER_FOUR_DATABASE_MODE", "runtime")
  unless %w[runtime migration].include?(database_mode)
    raise "AFTER_FOUR_DATABASE_MODE must be runtime or migration"
  end

  required_key = database_mode == "migration" ? "MIGRATION_DATABASE_URL" : "RUNTIME_DATABASE_URL"
  forbidden_key = database_mode == "migration" ? "RUNTIME_DATABASE_URL" : "MIGRATION_DATABASE_URL"

  raise "#{required_key} is required" if ENV[required_key].to_s.empty?
  unless ENV["DATABASE_URL"].to_s.empty?
    raise "DATABASE_URL is unsupported; use the mode-specific database URL"
  end
  unless ENV["PROVISIONING_DATABASE_URL"].to_s.empty?
    raise "PROVISIONING_DATABASE_URL must not be exposed to an application process"
  end
  unless ENV[forbidden_key].to_s.empty?
    raise "#{forbidden_key} must not be exposed to the #{database_mode} process"
  end
  if database_mode == "migration"
    expected_owner = "#{ENV.fetch('AFTER_FOUR_DATABASE_ROLE_PREFIX', 'after_four')}_object_owner"
    unless ENV["MIGRATION_OBJECT_OWNER_ROLE"] == expected_owner
      raise "MIGRATION_OBJECT_OWNER_ROLE must identify #{expected_owner}"
    end
  elsif !ENV["MIGRATION_OBJECT_OWNER_ROLE"].to_s.empty?
    raise "MIGRATION_OBJECT_OWNER_ROLE must not be exposed to the runtime process"
  end
end
