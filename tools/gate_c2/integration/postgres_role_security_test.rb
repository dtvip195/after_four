# frozen_string_literal: true

require_relative "../test/test_helper"

class PostgresRoleSecurityIntegrationTest < Minitest::Test
  POSTGRES_IMAGE = AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE
  ResultPackage = Data.define(:manifest, :postgres_image_digest)

  def test_fresh_pinned_volume_initializes_and_task_roles_cannot_create_databases
    skip_unless_authorized_preparation_integration

    docker = AfterFour::GateC2::DockerCLI.new
    prefix = "af-gate-c2-pg-#{Process.pid}"
    resources = resource_names(prefix)
    password = "synthetic-preparation-only-password"
    created = []

    begin
      docker.run(["network", "create", "--internal", resources.fetch("network")])
      created << ["network", resources.fetch("network")]
      %w[postgres_data_volume bootstrap_secret_volume work_volume].each do |key|
        docker.run(["volume", "create", resources.fetch(key)])
        created << ["volume", resources.fetch(key)]
      end

      provisioner = AfterFour::GateC2::VolumeProvisioner.new(docker: docker, image: POSTGRES_IMAGE)
      assert provisioner.provision_postgres!(resources.fetch("postgres_data_volume"))
      assert provisioner.provision_work!(resources.fetch("work_volume"))
      stage_bootstrap_password(docker, resources.fetch("bootstrap_secret_volume"), password)

      package = ResultPackage.new(
        manifest: {
          "resources" => resources,
          "roles" => { "bootstrap" => "synthetic_bootstrap" },
          "limits" => { "cpus" => 2, "memory_bytes" => 1_073_741_824 }
        },
        postgres_image_digest: POSTGRES_IMAGE
      )
      docker.run(AfterFour::GateC2::DockerCommandContract.new.postgres_create(package))
      created << ["container", resources.fetch("postgres_container")]
      docker.run(["container", "start", resources.fetch("postgres_container")])
      wait_for_postgres(docker, resources.fetch("postgres_container"), "synthetic_bootstrap")

      sql = <<~SQL
        CREATE ROLE synthetic_runtime LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD '#{password}';
        CREATE ROLE synthetic_migration LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD '#{password}';
      SQL
      bootstrap_psql(docker, resources.fetch("postgres_container"), password, sql)

      %w[synthetic_runtime synthetic_migration].each do |role|
        identity = role_psql(docker, resources.fetch("postgres_container"), role, password, "SELECT current_user;")
        assert_includes identity.stdout, role
        denied = role_psql(
          docker, resources.fetch("postgres_container"), role, password,
          "CREATE DATABASE #{role}_forbidden", allowed_statuses: [0, 1]
        )
        assert_equal 1, denied.exit_status
      end

      rows = bootstrap_psql(
        docker, resources.fetch("postgres_container"), password,
        "SELECT rolname || ':' || rolsuper || ':' || rolcreatedb FROM pg_roles WHERE rolname LIKE 'synthetic_%' ORDER BY rolname;",
        tuples_only: true
      ).stdout.lines(chomp: true)
      assert_equal %w[synthetic_bootstrap:true:true synthetic_migration:false:false synthetic_runtime:false:false], rows
    ensure
      cleanup(docker, created)
    end

    created.each { |kind, name| refute_includes docker.names(kind), name }
  end

  def test_failure_path_removes_fresh_volume
    skip_unless_authorized_preparation_integration

    docker = AfterFour::GateC2::DockerCLI.new
    volume = "af-gate-c2-failure-#{Process.pid}"
    docker.run(["volume", "create", volume])
    begin
      assert_raises(RuntimeError) do
        AfterFour::GateC2::VolumeProvisioner.new(docker: docker, image: POSTGRES_IMAGE).provision_postgres!(volume)
        raise "synthetic failure after provisioning"
      end
    ensure
      docker.run(["volume", "rm", "--force", volume], allowed_statuses: [0, 1])
    end
    refute_includes docker.names("volume"), volume
  end

  private

  def skip_unless_authorized_preparation_integration
    skip "set AFTER_FOUR_RUN_GATE_C2_PREPARATION_INTEGRATION=1" unless ENV["AFTER_FOUR_RUN_GATE_C2_PREPARATION_INTEGRATION"] == "1"
  end

  def resource_names(prefix)
    {
      "network" => "#{prefix}-network",
      "postgres_container" => "#{prefix}-postgres",
      "postgres_data_volume" => "#{prefix}-data",
      "bootstrap_secret_volume" => "#{prefix}-bootstrap",
      "work_volume" => "#{prefix}-work"
    }
  end

  def stage_bootstrap_password(docker, volume, password)
    script = "set -eu; umask 077; cat > /payload/bootstrap-password; chmod 0400 /payload/bootstrap-password; chown 999:999 /payload/bootstrap-password"
    docker.run([
      "run", "--rm", "--interactive", "--network", "none", "--read-only", "--cap-drop", "ALL",
      "--cap-add", "CHOWN", "--security-opt", "no-new-privileges",
      "--mount", "type=volume,source=#{volume},target=/payload", "--entrypoint", "/bin/sh",
      POSTGRES_IMAGE, "-ceu", script
    ], input: password)
  end

  def wait_for_postgres(docker, container, role)
    60.times do
      result = docker.run(
        ["container", "exec", container, "pg_isready", "--username", role, "--dbname", "postgres"],
        allowed_statuses: [0, 1, 2]
      )
      return if result.exit_status.zero?
      sleep 1
    end
    logs = docker.run(["container", "logs", container], allowed_statuses: [0, 1])
    flunk "PostgreSQL preparation container was not ready: #{logs.stdout} #{logs.stderr}"
  end

  def bootstrap_psql(docker, container, password, sql, tuples_only: false)
    command = [
      "container", "exec", "--interactive", container, "/bin/sh", "-ceu",
      "IFS= read -r PGPASSWORD; export PGPASSWORD; exec psql \"$@\"", "psql",
      "--no-psqlrc", "--set", "ON_ERROR_STOP=1", "--username", "synthetic_bootstrap", "--dbname", "postgres"
    ]
    command.concat(["--tuples-only", "--no-align"]) if tuples_only
    docker.run(command, input: "#{password}\n#{sql}")
  end

  def role_psql(docker, container, role, password, sql, allowed_statuses: [0])
    script = "IFS= read -r PGPASSWORD; export PGPASSWORD; exec psql --no-psqlrc --set ON_ERROR_STOP=1 --host 127.0.0.1 --username \"$1\" --dbname postgres --command \"$2\""
    docker.run(
      ["container", "exec", "--interactive", container, "/bin/sh", "-ceu", script, "probe", role, sql],
      input: "#{password}\n", allowed_statuses: allowed_statuses
    )
  end

  def cleanup(docker, created)
    created.reverse_each do |kind, name|
      command = case kind
                when "container" then ["container", "rm", "--force", name]
                when "volume" then ["volume", "rm", "--force", name]
                else ["network", "rm", name]
                end
      docker.run(command, allowed_statuses: [0, 1])
    end
  end
end
