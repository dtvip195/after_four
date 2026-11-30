# frozen_string_literal: true

require_relative "test_helper"

class CommandRunnerTest < Minitest::Test
  class Plan
    def initialize(command)
      @command = command
    end

    def fetch(_name) = @command
    def environment_for(_name, environment) = environment
  end

  def runner(source, timeout: 1, secrets: [])
    AfterFour::GateC2::CommandRunner.new(
      plan: Plan.new([RbConfig.ruby, "-e", source]),
      redactor: AfterFour::GateC2::Redactor.new(secrets),
      workdir: Dir.pwd,
      timeout_seconds: timeout
    )
  end

  def test_records_success_and_redacts_secret_output
    secret = "synthetic-command-secret"
    result = runner("STDOUT.write ENV.fetch('VALUE')", secrets: [secret]).run("synthetic", environment: { "VALUE" => secret })

    assert_equal "PASS", result.fetch("status")
    assert_equal "[REDACTED]", result.fetch("stdout")
  end

  def test_nonzero_exit_is_a_deterministic_failure
    assert_gate_failure("COMMAND_FAILED") do
      runner("exit 7").run("synthetic", environment: {})
    end
  end

  def test_timeout_terminates_the_process_group
    assert_gate_failure("COMMAND_TIMEOUT") do
      runner("sleep 10", timeout: 0.01).run("synthetic", environment: {})
    end
  end
end
