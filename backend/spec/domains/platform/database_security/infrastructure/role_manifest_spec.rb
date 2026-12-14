require "rails_helper"

RSpec.describe Platform::DatabaseSecurity::Infrastructure::RoleManifest do
  it "derives distinct PostgreSQL-safe role names without credentials" do
    manifest = described_class.new(prefix: "after_four_test")

    expect(manifest.roles.values.uniq.size).to eq(manifest.roles.size)
    expect(manifest.fetch(:runtime)).to eq("after_four_test_runtime")
    expect(manifest.login_roles.keys).to contain_exactly(
      :migration_executor,
      :runtime,
      :preparation_worker,
      :identity_authentication_executor,
      :restore_controller,
      :backup_reader
    )
    expect(manifest.expected_memberships.fetch(manifest.fetch(:runtime))).to be_empty
    expect(manifest.expected_memberships.fetch(manifest.fetch(:migration_executor))).to match_array(manifest.owners.values)
  end

  it "rejects unsafe or overlength prefixes" do
    expect { described_class.new(prefix: "unsafe-name") }.to raise_error(ArgumentError)
    expect { described_class.new(prefix: "a" * 60) }.to raise_error(ArgumentError)
  end
end
