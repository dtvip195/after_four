# frozen_string_literal: true

require_relative "test_helper"

class ProcessExecutorTest < Minitest::Test
  def test_uses_argv_without_a_shell_and_redacts_output
    secret = "synthetic-secret-never-log"
    executor = AfterFour::GateC2::ProcessExecutor.new(redactor: AfterFour::GateC2::Redactor.new([secret]))
    result = executor.run([RbConfig.ruby, "-e", "STDOUT.write(STDIN.read)"], input: secret)

    assert_equal 0, result.exit_status
    assert_equal "[REDACTED]", result.stdout
    assert_equal [RbConfig.ruby, "-e", "STDOUT.write(STDIN.read)"], result.argv
  end

  def test_timeout_terminates_the_process_group
    executor = AfterFour::GateC2::ProcessExecutor.new

    assert_gate_failure("HOST_COMMAND_TIMEOUT") do
      executor.run([RbConfig.ruby, "-e", "sleep 10"], timeout_seconds: 0.01)
    end
  end

  def test_rejects_invalid_argv
    assert_gate_failure("HOST_COMMAND_INVALID") do
      AfterFour::GateC2::ProcessExecutor.new.run("docker info")
    end
  end

  def test_unavailable_command_fails_closed
    assert_gate_failure("HOST_COMMAND_UNAVAILABLE") do
      AfterFour::GateC2::ProcessExecutor.new.run(["/synthetic/definitely-missing-command"])
    end
  end
end
