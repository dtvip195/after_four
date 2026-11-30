require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")
require Rails.root.join("../tools/gate_c2/lib/after_four/gate_c2")

RSpec.describe "DisposableMigrationDatabase Gate C2 pool mode" do
  around do |example|
    Dir.mktmpdir do |directory|
      inventory = AfterFour::GateC2::DatabaseInventory.new(
        candidate_sha256: "b" * 64,
        manifest_sha256: "c" * 64,
        execution_id: "synthetic-test-execution",
        databases: %w[af_gate_c2_pool_01 af_gate_c2_pool_02],
        expires_at: "2099-01-01T00:00:00Z"
      )
      path = File.join(directory, "pool.json")
      inventory.write(path)
      values = {
        "AFTER_FOUR_GATE_C2_DATABASE_POOL_PATH" => path,
        "AFTER_FOUR_GATE_C2_CANDIDATE_SHA256" => "b" * 64,
        "AFTER_FOUR_GATE_C2_MANIFEST_SHA256" => "c" * 64,
        "AFTER_FOUR_GATE_C2_EXECUTION_ID" => "synthetic-test-execution"
      }
      previous = values.to_h { |name, _value| [ name, ENV[name] ] }
      values.each { |name, value| ENV[name] = value }
      example.run
    ensure
      previous&.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
    end
  end

  it "leases manifest-bound databases without creating or dropping them" do
    first = DisposableMigrationDatabase.new
    second = DisposableMigrationDatabase.new

    expect(first.name).to eq("af_gate_c2_pool_01")
    expect(second.name).to eq("af_gate_c2_pool_02")
    expect(first).not_to receive(:with_admin_connection)
    expect(second).not_to receive(:with_admin_connection)
    expect(first.create!).to be(true)
    expect(first.drop!).to be(true)
    expect(second.create!).to be(true)
    expect(second.drop!).to be(true)
  end

  it "fails closed when the bounded pool is exhausted" do
    2.times { DisposableMigrationDatabase.new }

    expect { DisposableMigrationDatabase.new }
      .to raise_error(AfterFour::GateC2::Failure, "Gate C2 database inventory rejected")
  end
end
