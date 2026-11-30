# frozen_string_literal: true

require_relative "test_helper"
load File.expand_path("../bin/after-four-gate-c2-runner", __dir__)

class RunnerCLITest < Minitest::Test
  def test_self_check_is_safe_and_does_not_require_an_execution_package
    stdout, stderr = capture_io do
      assert_equal 0, AfterFour::GateC2::RunnerCLI.call(["self-check"])
    end

    assert_empty stderr
    assert_equal({ "status" => "PASS", "runner_version" => AfterFour::GateC2::VERSION }, JSON.parse(stdout))
  end

  def test_unknown_command_fails_without_falling_back_to_proof
    _stdout, stderr = capture_io do
      assert_equal 64, AfterFour::GateC2::RunnerCLI.call(["shell"])
    end

    assert_includes stderr, "usage:"
  end

  def test_missing_package_fails_closed
    _stdout, stderr = capture_io do
      assert_equal 10, AfterFour::GateC2::RunnerCLI.call(["validate-package"])
    end

    assert_includes stderr, "CONTRACT_MISSING"
  end
end
