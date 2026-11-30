# frozen_string_literal: true

require_relative "test_helper"
load File.expand_path("../bin/after-four-gate-c2-host", __dir__)

class HostCLITest < Minitest::Test
  def test_missing_contract_fails_before_any_docker_probe
    _stdout, stderr = capture_io do
      assert_equal 10, AfterFour::GateC2::HostCLI.call(["validate", "/synthetic/missing"])
    end

    assert_includes stderr, "HOST_CONTRACT_DIRECTORY_INVALID"
  end

  def test_unknown_command_does_not_fall_back_to_execution
    _stdout, stderr = capture_io do
      assert_equal 64, AfterFour::GateC2::HostCLI.call(["proof", "/synthetic/missing"])
    end

    assert_includes stderr, "usage:"
  end
end
