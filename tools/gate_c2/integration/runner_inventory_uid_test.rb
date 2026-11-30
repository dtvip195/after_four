# frozen_string_literal: true

require_relative "../test/test_helper"

class RunnerInventoryUidIntegrationTest < Minitest::Test
  POSTGRES_IMAGE = AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE
  RUNNER_IMAGE = "after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f"

  def test_runner_uid_can_validate_and_lease_inventory_but_an_unrelated_uid_cannot_read_it
    skip "set AFTER_FOUR_RUN_GATE_C2_PREPARATION_INTEGRATION=1" unless ENV["AFTER_FOUR_RUN_GATE_C2_PREPARATION_INTEGRATION"] == "1"

    docker = AfterFour::GateC2::DockerCLI.new
    volume = "af-gate-c2-inventory-#{Process.pid}"
    bootstrap_volume = "af-gate-c2-bootstrap-isolation-#{Process.pid}"
    docker.run(["volume", "create", volume])
    docker.run(["volume", "create", bootstrap_volume])
    docker.run([
      "run", "--rm", "--interactive", "--network", "none", "--read-only", "--cap-drop", "ALL",
      "--cap-add", "CHOWN", "--security-opt", "no-new-privileges",
      "--mount", "type=volume,source=#{bootstrap_volume},target=/payload", "--entrypoint", "/bin/sh",
      POSTGRES_IMAGE, "-ceu",
      "umask 077; cat > /payload/bootstrap-password; chmod 0400 /payload/bootstrap-password; chown 999:999 /payload/bootstrap-password"
    ], input: "synthetic-bootstrap-only")
    inventory = AfterFour::GateC2::DatabaseInventory.new(
      candidate_sha256: "b" * 64,
      manifest_sha256: "c" * 64,
      execution_id: "synthetic-uid-test",
      databases: %w[af_gate_c2_pool_01 af_gate_c2_pool_02],
      expires_at: (Time.now.utc + 3600).iso8601
    )
    provisioner = AfterFour::GateC2::VolumeProvisioner.new(docker: docker, image: POSTGRES_IMAGE)
    assert provisioner.provision_work!(volume)
    assert provisioner.stage_inventory!(volume, JSON.generate(inventory.evidence) + "\n")

    library = File.expand_path("../lib", __dir__)
    script = <<~'RUBY'
      require "after_four/gate_c2"
      abort "bootstrap secret exposed" if File.exist?("/run/secrets/after-four-gate-c2/bootstrap-password")
      path = "/after-four/work/database-pool.json"
      stat = File.stat(path)
      abort "wrong metadata" unless [stat.uid, stat.gid, stat.mode & 0o777] == [10001, 10001, 0o600]
      pool = AfterFour::GateC2::DatabaseInventory::FilePool.new(
        path: path, candidate_sha256: "b" * 64, manifest_sha256: "c" * 64,
        execution_id: "synthetic-uid-test"
      )
      puts pool.lease!(purpose: "uid-proof")
    RUBY
    result = docker.run([
      "run", "--rm", "--network", "none", "--read-only", "--cap-drop", "ALL",
      "--security-opt", "no-new-privileges", "--user", "10001:10001",
      "--mount", "type=volume,source=#{volume},target=/after-four/work",
      "--mount", "type=bind,source=#{library},target=/test/lib,readonly",
      "--entrypoint", "ruby", RUNNER_IMAGE, "-I/test/lib", "-e", script
    ])
    assert_equal "af_gate_c2_pool_01", result.stdout.strip

    denied = docker.run([
      "run", "--rm", "--network", "none", "--read-only", "--cap-drop", "ALL",
      "--security-opt", "no-new-privileges", "--user", "10002:10002",
      "--mount", "type=volume,source=#{volume},target=/after-four/work,readonly",
      "--entrypoint", "cat", POSTGRES_IMAGE, "/after-four/work/database-pool.json"
    ], allowed_statuses: [0, 1])
    assert_equal 1, denied.exit_status
  ensure
    docker&.run(["volume", "rm", "--force", volume], allowed_statuses: [0, 1]) if volume
    docker&.run(["volume", "rm", "--force", bootstrap_volume], allowed_statuses: [0, 1]) if bootstrap_volume
    refute_includes docker.names("volume"), volume if docker && volume
    refute_includes docker.names("volume"), bootstrap_volume if docker && bootstrap_volume
  end
end
