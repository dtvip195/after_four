# frozen_string_literal: true

require_relative "test_helper"

class DatabaseInventoryTest < Minitest::Test
  def inventory
    AfterFour::GateC2::DatabaseInventory.new(
      candidate_sha256: SYNTHETIC_CANDIDATE_SHA,
      manifest_sha256: SYNTHETIC_MANIFEST_SHA,
      execution_id: "synthetic-execution-1",
      databases: %w[af_gate_c2_pool_01 af_gate_c2_pool_02]
    )
  end

  def test_leases_each_manifest_bound_database_at_most_once
    first = inventory

    assert_equal "af_gate_c2_pool_01", first.lease!(purpose: "migration-spec")
    assert_equal "af_gate_c2_pool_02", first.lease!(purpose: "schema-equivalence")
    assert_gate_failure("DATABASE_POOL_EXHAUSTED") { first.lease!(purpose: "unexpected-third") }
    assert_equal 2, first.evidence.fetch("leases").length
  end

  def test_rejects_duplicate_names_invalid_bindings_and_duplicate_purpose
    assert_gate_failure("DATABASE_INVENTORY_DUPLICATE") do
      AfterFour::GateC2::DatabaseInventory.new(
        candidate_sha256: SYNTHETIC_CANDIDATE_SHA,
        manifest_sha256: SYNTHETIC_MANIFEST_SHA,
        execution_id: "synthetic-execution-1",
        databases: %w[af_gate_c2_pool_01 af_gate_c2_pool_01]
      )
    end

    assert_gate_failure("DATABASE_INVENTORY_BINDING_INVALID") do
      AfterFour::GateC2::DatabaseInventory.new(
        candidate_sha256: "wrong",
        manifest_sha256: SYNTHETIC_MANIFEST_SHA,
        execution_id: "synthetic-execution-1",
        databases: [ "af_gate_c2_pool_01" ]
      )
    end

    value = inventory
    value.lease!(purpose: "migration-spec")
    assert_gate_failure("DATABASE_LEASE_PURPOSE_REUSED") { value.lease!(purpose: "migration-spec") }
  end

  def test_file_inventory_is_atomic_one_use_and_rejects_cross_candidate_access
    Dir.mktmpdir do |directory|
      path = File.join(directory, "pool.json")
      inventory.write(path)
      pool = AfterFour::GateC2::DatabaseInventory::FilePool.new(
        path: path,
        candidate_sha256: SYNTHETIC_CANDIDATE_SHA,
        manifest_sha256: SYNTHETIC_MANIFEST_SHA,
        execution_id: "synthetic-execution-1"
      )

      assert_equal "af_gate_c2_pool_01", pool.lease!(purpose: "first")
      assert_equal "af_gate_c2_pool_02", pool.lease!(purpose: "second")
      assert_gate_failure("DATABASE_POOL_EXHAUSTED") { pool.lease!(purpose: "third") }

      assert_gate_failure("DATABASE_INVENTORY_BINDING_MISMATCH") do
        AfterFour::GateC2::DatabaseInventory::FilePool.new(
          path: path,
          candidate_sha256: "d" * 64,
          manifest_sha256: SYNTHETIC_MANIFEST_SHA,
          execution_id: "synthetic-execution-1"
        ).lease!(purpose: "cross-candidate")
      end
    end
  end
end
