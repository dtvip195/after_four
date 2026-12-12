class EnableDevelopmentPlatformRootBootstrap < ActiveRecord::Migration[8.1]
  PURPOSES_WITH_ASSERTION = %w[
    bootstrap_registration bootstrap_assertion authentication step_up
    factor_registration recovery_registration
  ].freeze
  ORIGINAL_PURPOSES = %w[
    bootstrap_registration authentication step_up factor_registration recovery_registration
  ].freeze
  POLICY_VERSION_TABLES = %i[
    platform_administration_events
    platform_root_step_up_assurances
    platform_root_webauthn_ceremonies
  ].freeze

  def up
    POLICY_VERSION_TABLES.each do |table|
      change_column table, :policy_version, :string, limit: 64
    end
    replace_purpose_constraint(PURPOSES_WITH_ASSERTION)
  end

  def down
    if select_value(<<~SQL).to_i.positive?
      SELECT COUNT(*)
      FROM platform_root_webauthn_ceremonies
      WHERE purpose = 'bootstrap_assertion'
    SQL
      raise ActiveRecord::IrreversibleMigration,
        "bootstrap assertion ceremonies must be retained"
    end
    if select_value(<<~SQL).to_i.positive?
      SELECT COUNT(*)
      FROM platform_administration_events
      WHERE length(policy_version) > 32
    SQL
      raise ActiveRecord::IrreversibleMigration,
        "long policy-version audit evidence must be retained"
    end

    replace_purpose_constraint(ORIGINAL_PURPOSES)
    POLICY_VERSION_TABLES.each do |table|
      change_column table, :policy_version, :string, limit: 32
    end
  end

  private

  def replace_purpose_constraint(purposes)
    remove_check_constraint :platform_root_webauthn_ceremonies,
      name: "platform_root_ceremony_purpose_allowed"
    quoted = purposes.map { |purpose| connection.quote(purpose) }.join(", ")
    add_check_constraint :platform_root_webauthn_ceremonies,
      "purpose IN (#{quoted})",
      name: "platform_root_ceremony_purpose_allowed"
  end
end
