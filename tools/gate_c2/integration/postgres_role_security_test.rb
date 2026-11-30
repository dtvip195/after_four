# frozen_string_literal: true

require_relative "../test/test_helper"

class PostgresRoleSecurityIntegrationTest < Minitest::Test
  POSTGRES_IMAGE = AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE

  def test_runtime_and_migration_roles_cannot_create_databases
    skip "set AFTER_FOUR_RUN_GATE_C2_PREPARATION_INTEGRATION=1" unless ENV["AFTER_FOUR_RUN_GATE_C2_PREPARATION_INTEGRATION"] == "1"

    docker = AfterFour::GateC2::DockerCLI.new
    container = "af-gate-c2-prep-role-#{Process.pid}"
    password = "synthetic-preparation-only"
    docker.run([
      "run", "--detach", "--name", container, "--network", "none",
      "--env", "POSTGRES_PASSWORD=#{password}", POSTGRES_IMAGE
    ])
    wait_for_postgres(docker, container)
    sql = <<~SQL
      CREATE ROLE synthetic_runtime LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD '#{password}';
      CREATE ROLE synthetic_migration LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD '#{password}';
    SQL
    docker.run([
      "container", "exec", "--interactive", container,
      "psql", "--username", "postgres", "--dbname", "postgres", "--set", "ON_ERROR_STOP=1"
    ], input: sql)

    %w[synthetic_runtime synthetic_migration].each do |role|
      result = docker.run([
        "container", "exec", "--env", "PGPASSWORD=#{password}", container,
        "psql", "--host", "127.0.0.1", "--username", role, "--dbname", "postgres",
        "--set", "ON_ERROR_STOP=1", "--command", "CREATE DATABASE #{role}_forbidden"
      ], allowed_statuses: [0, 1])
      assert_equal 1, result.exit_status
    end
  ensure
    docker&.run(["container", "rm", "--force", container], allowed_statuses: [0, 1]) if container
    refute_includes docker.names("container"), container if docker && container
  end

  private

  def wait_for_postgres(docker, container)
    60.times do
      result = docker.run(
        ["container", "exec", container, "pg_isready", "--username", "postgres", "--dbname", "postgres"],
        allowed_statuses: [0, 1, 2]
      )
      return if result.exit_status.zero?
      sleep 1
    end
    flunk "PostgreSQL preparation container was not ready"
  end
end
