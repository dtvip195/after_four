if Rails.env.production?
  database_mode = ENV.fetch("AFTER_FOUR_DATABASE_MODE", "runtime")
  unless %w[runtime authentication preparation_worker migration].include?(database_mode)
    raise "AFTER_FOUR_DATABASE_MODE must be runtime, authentication, preparation_worker, or migration"
  end

  required_keys = {
    "runtime" => %w[RUNTIME_DATABASE_URL],
    "authentication" => %w[IDENTITY_AUTHENTICATION_DATABASE_URL],
    "preparation_worker" => %w[PREPARATION_WORKER_DATABASE_URL],
    "migration" => %w[MIGRATION_DATABASE_URL]
  }.fetch(database_mode)
  forbidden_keys = %w[
    RUNTIME_DATABASE_URL IDENTITY_AUTHENTICATION_DATABASE_URL PREPARATION_WORKER_DATABASE_URL
    MIGRATION_DATABASE_URL
  ] - required_keys

  unless ENV["DATABASE_URL"].to_s.empty?
    raise "DATABASE_URL is unsupported; use the mode-specific database URL"
  end
  unless ENV["PROVISIONING_DATABASE_URL"].to_s.empty?
    raise "PROVISIONING_DATABASE_URL must not be exposed to an application process"
  end
  forbidden_keys.each do |key|
    unless ENV[key].to_s.empty?
      raise "#{key} must not be exposed to the #{database_mode} process"
    end
  end
  required_keys.each do |key|
    raise "#{key} is required" if ENV[key].to_s.empty?
  end
  if database_mode == "migration"
    expected_owner = "#{ENV.fetch('AFTER_FOUR_DATABASE_ROLE_PREFIX', 'after_four')}_object_owner"
    unless ENV["MIGRATION_OBJECT_OWNER_ROLE"] == expected_owner
      raise "MIGRATION_OBJECT_OWNER_ROLE must identify #{expected_owner}"
    end
  elsif !ENV["MIGRATION_OBJECT_OWNER_ROLE"].to_s.empty?
    raise "MIGRATION_OBJECT_OWNER_ROLE must not be exposed to the #{database_mode} process"
  end

  if %w[runtime authentication preparation_worker].include?(database_mode)
    process_role = ENV["AFTER_FOUR_PROCESS_ROLE"]
    unless process_role == database_mode
      raise "AFTER_FOUR_PROCESS_ROLE must match AFTER_FOUR_DATABASE_MODE=#{database_mode}"
    end
  end
end
