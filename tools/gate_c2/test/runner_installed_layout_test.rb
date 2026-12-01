# frozen_string_literal: true

require_relative "test_helper"

class RunnerInstalledLayoutTest < Minitest::Test
  def test_dockerfile_runs_only_the_installed_runner_smoke_test
    dockerfile = Pathname(__dir__).join("../runner/Dockerfile").expand_path.binread

    assert_includes dockerfile, "COPY --chown=10001:10001 tools/gate_c2/runner/image_smoke_test.rb"
    assert_includes dockerfile, "ruby -I/usr/local/lib /opt/after-four/runner-image-smoke-test.rb"
    refute_includes dockerfile, 'Dir["/opt/after-four/test/*_test.rb"]'
    refute_includes dockerfile, "COPY --chown=10001:10001 tools/gate_c2/bin/ /opt/after-four/bin/"
  end

  def test_image_smoke_test_exercises_only_the_installed_runner_surface
    root, runner, lib = install_layout
    smoke_test = Pathname(__dir__).join("../runner/image_smoke_test.rb").expand_path
    env = {
      "GATE_C2_RUNNER_PATH" => runner.to_s,
      "GATE_C2_LIBRARY_PATH" => lib.to_s,
      "GATE_C2_BIN_DIRECTORY" => runner.dirname.to_s
    }

    stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, smoke_test.to_s)

    assert status.success?, stderr
    assert_equal "PASS", JSON.parse(stdout).fetch("status")
    assert_empty stderr
  ensure
    FileUtils.remove_entry(root) if root&.exist?
  end

  def install_layout
    root = Pathname(Dir.mktmpdir("gate-c2-runner-layout-"))
    bin = root.join("usr/local/bin")
    lib = root.join("usr/local/lib")
    bin.mkpath
    lib.mkpath
    FileUtils.cp(File.expand_path("../bin/after-four-gate-c2-runner", __dir__), bin)
    FileUtils.cp_r(File.expand_path("../lib/after_four", __dir__), lib)
    [root, bin.join("after-four-gate-c2-runner"), lib]
  end

  def test_installed_entrypoint_loads_without_manual_load_path
    root, runner, = install_layout
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, runner.to_s, "self-check")

    assert status.success?, stderr
    assert_equal "PASS", JSON.parse(stdout).fetch("status")
    assert_empty stderr
  ensure
    FileUtils.remove_entry(root) if root&.exist?
  end

  def test_actual_entrypoint_runs_package_validation_and_fails_closed
    root, runner, = install_layout
    _stdout, stderr, status = Open3.capture3(RbConfig.ruby, runner.to_s, "validate-package")

    assert_equal 10, status.exitstatus
    assert_includes stderr, "CONTRACT_MISSING"
  ensure
    FileUtils.remove_entry(root) if root&.exist?
  end

  def test_missing_and_corrupt_installed_libraries_fail_clearly
    root, runner, lib = install_layout
    FileUtils.rm_rf(lib.join("after_four"))
    _stdout, missing_stderr, missing_status = Open3.capture3(RbConfig.ruby, runner.to_s, "self-check")
    refute missing_status.success?
    assert_includes missing_stderr, "cannot load such file -- after_four/gate_c2"

    FileUtils.cp_r(File.expand_path("../lib/after_four", __dir__), lib)
    lib.join("after_four/gate_c2.rb").binwrite("this is not ruby\n")
    _stdout, corrupt_stderr, corrupt_status = Open3.capture3(RbConfig.ruby, runner.to_s, "self-check")
    refute corrupt_status.success?
    assert_match(/SyntaxError|syntax error|NameError/, corrupt_stderr)
  ensure
    FileUtils.remove_entry(root) if root&.exist?
  end
end
