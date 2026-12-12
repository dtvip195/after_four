class AddPlatformRootBootstrapResumeAuthority < ActiveRecord::Migration[8.1]
  def up
    add_column :platform_root_identities, :bootstrap_token_purpose, :string, limit: 32
    add_column :platform_root_identities, :bootstrap_token_generation, :integer,
      null: false, default: 0
    add_column :platform_root_webauthn_ceremonies, :bootstrap_token_generation, :integer

    execute <<~SQL.squish
      UPDATE platform_root_identities
      SET bootstrap_token_purpose = 'legacy_initial_bootstrap',
          bootstrap_token_generation = 1
      WHERE bootstrap_token_digest IS NOT NULL
    SQL

    remove_check_constraint :platform_root_identities,
      name: "platform_root_bootstrap_pair"
    add_check_constraint :platform_root_identities,
      "((bootstrap_token_digest IS NULL) = (bootstrap_expires_at IS NULL)) AND " \
        "((bootstrap_token_digest IS NULL) = (bootstrap_token_purpose IS NULL))",
      name: "platform_root_bootstrap_pair"
    add_check_constraint :platform_root_identities,
      "bootstrap_token_purpose IS NULL OR " \
        "bootstrap_token_purpose IN " \
        "('legacy_initial_bootstrap', 'initial_bootstrap', 'bootstrap_resume')",
      name: "platform_root_bootstrap_purpose_allowed"
    add_check_constraint :platform_root_identities,
      "bootstrap_token_generation >= 0",
      name: "platform_root_bootstrap_generation_nonnegative"
    add_check_constraint :platform_root_webauthn_ceremonies,
      "bootstrap_token_generation IS NULL OR bootstrap_token_generation > 0",
      name: "platform_root_ceremony_bootstrap_generation_positive"
  end


  def down
    remove_check_constraint :platform_root_webauthn_ceremonies,
      name: "platform_root_ceremony_bootstrap_generation_positive"
    remove_check_constraint :platform_root_identities,
      name: "platform_root_bootstrap_generation_nonnegative"
    remove_check_constraint :platform_root_identities,
      name: "platform_root_bootstrap_purpose_allowed"
    remove_check_constraint :platform_root_identities,
      name: "platform_root_bootstrap_pair"

    remove_column :platform_root_webauthn_ceremonies, :bootstrap_token_generation
    remove_column :platform_root_identities, :bootstrap_token_generation
    remove_column :platform_root_identities, :bootstrap_token_purpose

    add_check_constraint :platform_root_identities,
      "(bootstrap_token_digest IS NULL) = (bootstrap_expires_at IS NULL)",
      name: "platform_root_bootstrap_pair"
  end
end
