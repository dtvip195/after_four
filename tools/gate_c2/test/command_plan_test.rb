# frozen_string_literal: true

require_relative "test_helper"

class CommandPlanTest < Minitest::Test
  def setup
    @plan = AfterFour::GateC2::CommandPlan.new
  end

  def test_uses_supported_rails_sql_schema_task
    assert_equal [ "bin/rails", "db:schema:dump" ], @plan.fetch("schema_dump")
    refute @plan.commands.values.flatten.include?("db:structure:dump")
  end

  def test_authorizes_b2_proof_only_for_the_bounded_spec_command
    common = {
      "RAILS_ENV" => "test",
      "POSTGRES_HOST" => "postgres",
      "POSTGRES_PORT" => "5432",
      "POSTGRES_USER" => "migration",
      "POSTGRES_PASSWORD" => "synthetic-test-secret",
      "POSTGRES_TEST_DATABASE" => "af_gate_c2_pool_01"
    }

    specs = @plan.environment_for("database_specs", common.merge(
      "AFTER_FOUR_GATE_C2_DATABASE_POOL_PATH" => "/after-four/work/database-pool.json",
      "AFTER_FOUR_GATE_C2_CANDIDATE_SHA256" => SYNTHETIC_CANDIDATE_SHA,
      "AFTER_FOUR_GATE_C2_MANIFEST_SHA256" => SYNTHETIC_MANIFEST_SHA,
      "AFTER_FOUR_GATE_C2_EXECUTION_ID" => "synthetic-execution-1"
    ))
    assert_equal "1", specs.fetch("B2_DATABASE_PROOF_AUTHORIZED")

    %w[migration schema_dump schema_load].each do |command|
      refute @plan.environment_for(command, common).key?("B2_DATABASE_PROOF_AUTHORIZED")
    end
  end

  def test_rejects_unknown_commands_and_environment_keys
    assert_gate_failure("COMMAND_NOT_ALLOWLISTED") { @plan.fetch("shell") }
    assert_gate_failure("COMMAND_ENVIRONMENT_INVALID") do
      @plan.environment_for("migration", "RAILS_ENV" => "test", "UNSAFE" => "value")
    end
  end
end
