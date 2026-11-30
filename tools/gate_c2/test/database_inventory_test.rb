# frozen_string_literal: true

require_relative "test_helper"

class DatabaseInventoryTest < Minitest::Test
  def inventory
    AfterFour::GateC2::DatabaseInventory.new(
      candidate_sha256: SYNTHETIC_CANDIDATE_SHA,
      manifest_sha256: SYNTHETIC_MANIFEST_SHA,
      execution_id: "synthetic-execution-1",
      databases: %w[af_gate_c2_pool_01 af_gate_c2_pool_02],
      expires_at: "2099-01-01T00:00:00Z"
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
        databases: %w[af_gate_c2_pool_01 af_gate_c2_pool_01],
        expires_at: "2099-01-01T00:00:00Z"
      )
    end

    assert_gate_failure("DATABASE_INVENTORY_BINDING_INVALID") do
      AfterFour::GateC2::DatabaseInventory.new(
        candidate_sha256: "wrong",
        manifest_sha256: SYNTHETIC_MANIFEST_SHA,
        execution_id: "synthetic-execution-1",
        databases: [ "af_gate_c2_pool_01" ],
        expires_at: "2099-01-01T00:00:00Z"
      )
    end

    value = inventory
    value.lease!(purpose: "migration-spec")
    assert_gate_failure("DATABASE_LEASE_PURPOSE_REUSED") { value.lease!(purpose: "migration-spec") }
  end

  def test_release_is_recorded_but_does_not_make_a_one_use_database_reusable
    value = inventory
    assert_equal "af_gate_c2_pool_01", value.lease!(purpose: "migration-spec")
    value.release!(purpose: "migration-spec")

    assert_equal "RELEASED", value.evidence.fetch("leases").first.fetch("status")
    assert_equal "af_gate_c2_pool_02", value.lease!(purpose: "schema-equivalence")
  end

  def test_expired_inventory_fails_closed
    expired = AfterFour::GateC2::DatabaseInventory.new(
      candidate_sha256: SYNTHETIC_CANDIDATE_SHA,
      manifest_sha256: SYNTHETIC_MANIFEST_SHA,
      execution_id: "synthetic-execution-1",
      databases: [ "af_gate_c2_pool_01" ],
      expires_at: "2020-01-01T00:00:00Z"
    )

    assert_gate_failure("DATABASE_INVENTORY_EXPIRED") { expired.lease!(purpose: "migration-spec") }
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
