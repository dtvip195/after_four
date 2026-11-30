# frozen_string_literal: true

require_relative "test_helper"

class DockerCLITest < Minitest::Test
  class FakeExecutor
    attr_reader :calls

    def initialize(results)
      @results = results
      @calls = []
    end

    def run(argv, input:, timeout_seconds:)
      calls << { argv: argv, input: input, timeout_seconds: timeout_seconds }
      @results.shift
    end
  end

  Result = AfterFour::GateC2::ProcessExecutor::Result

  def test_uses_exact_argv_and_parses_single_image_inspection
    executor = FakeExecutor.new([
      Result.new(argv: [], stdout: "[{\"Id\":\"sha256:synthetic\"}]", stderr: "", exit_status: 0)
    ])
    image = AfterFour::GateC2::DockerCLI.new(executor: executor).inspect_image("synthetic@sha256:#{'a' * 64}")

    assert_equal "sha256:synthetic", image.fetch("Id")
    assert_equal ["docker", "image", "inspect", "synthetic@sha256:#{'a' * 64}"], executor.calls.first.fetch(:argv)
  end

  def test_nonzero_status_and_invalid_json_fail_closed
    failure = FakeExecutor.new([Result.new(argv: [], stdout: "", stderr: "synthetic", exit_status: 1)])
    assert_gate_failure("DOCKER_COMMAND_FAILED") { AfterFour::GateC2::DockerCLI.new(executor: failure).info }

    invalid = FakeExecutor.new([Result.new(argv: [], stdout: "not-json", stderr: "", exit_status: 0)])
    assert_gate_failure("DOCKER_OUTPUT_INVALID") { AfterFour::GateC2::DockerCLI.new(executor: invalid).version }
  end
end
