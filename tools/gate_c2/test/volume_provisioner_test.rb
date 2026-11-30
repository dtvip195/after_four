# frozen_string_literal: true

require_relative "test_helper"

class VolumeProvisionerTest < Minitest::Test
  Result = AfterFour::GateC2::ProcessExecutor::Result

  class FakeDocker
    attr_reader :calls

    def initialize(stats: {})
      @stats = stats
      @calls = []
    end

    def run(arguments, input: "", **)
      calls << { arguments: arguments, input: input }
      key = arguments.join(" ").include?("/var/lib/postgresql") ? :postgres : :work
      Result.new(argv: arguments, stdout: @stats.fetch(key, ""), stderr: "", exit_status: 0)
    end
  end

  def test_provisions_and_verifies_exact_data_and_work_layouts
    docker = FakeDocker.new(
      stats: {
        postgres: "999:999:700:/var/lib/postgresql/18/docker\n",
        work: "0:0:711:/after-four/work\n10001:10001:700:/after-four/work/home\n"
      }
    )
    provisioner = AfterFour::GateC2::VolumeProvisioner.new(
      docker: docker,
      image: "postgres@sha256:#{'a' * 64}"
    )

    assert_equal true, provisioner.provision_postgres!("synthetic-data")
    assert_equal true, provisioner.provision_work!("synthetic-work")

    joined = docker.calls.map { |call| call.fetch(:arguments).join(" ") }
    assert joined.any? { |command| command.include?("--cap-add CHOWN") && command.include?("synthetic-data") }
    assert joined.any? { |command| command.include?("--cap-add CHOWN") && command.include?("synthetic-work") }
    assert joined.any? { |command| command.include?("readonly") && command.include?("stat") }
    refute joined.any? { |command| command.include?("chmod 777") || command.include?("--privileged") }
  end

  def test_rejects_unexpected_postgres_ownership_before_start
    docker = FakeDocker.new(stats: { postgres: "0:0:755:/var/lib/postgresql/18/docker\n" })
    provisioner = AfterFour::GateC2::VolumeProvisioner.new(
      docker: docker,
      image: "postgres@sha256:#{'a' * 64}"
    )

    assert_gate_failure("POSTGRES_DATA_LAYOUT_INVALID") do
      provisioner.provision_postgres!("synthetic-data")
    end
  end

  def test_rejects_invalid_volume_names_without_running_a_helper
    docker = FakeDocker.new
    provisioner = AfterFour::GateC2::VolumeProvisioner.new(
      docker: docker,
      image: "postgres@sha256:#{'a' * 64}"
    )

    assert_gate_failure("VOLUME_NAME_INVALID") { provisioner.provision_work!("../escape") }
    assert_empty docker.calls
  end

  def test_stages_only_the_runner_inventory_with_private_runner_ownership
    docker = FakeDocker.new
    provisioner = AfterFour::GateC2::VolumeProvisioner.new(
      docker: docker,
      image: "postgres@sha256:#{'a' * 64}"
    )

    assert_equal true, provisioner.stage_inventory!("synthetic-work", "{\"databases\":[]}\n")
    call = docker.calls.fetch(0)
    assert_equal "{\"databases\":[]}\n", call.fetch(:input)
    assert_includes call.fetch(:arguments), "database-pool.json"
    assert_includes call.fetch(:arguments), "--interactive"
    refute_includes call.fetch(:arguments), "DAC_OVERRIDE"
    assert_includes call.fetch(:arguments), "10001:10001"
    assert_includes call.fetch(:arguments), "0600"
  end
end
