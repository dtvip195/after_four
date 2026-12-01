#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "open3"
require "pathname"
require "rbconfig"

library_path = Pathname(ENV.fetch("GATE_C2_LIBRARY_PATH", "/usr/local/lib")).expand_path
runner_path = Pathname(
  ENV.fetch("GATE_C2_RUNNER_PATH", "/usr/local/bin/after-four-gate-c2-runner")
).expand_path
bin_directory = Pathname(
  ENV.fetch("GATE_C2_BIN_DIRECTORY", "/usr/local/bin")
).expand_path

$LOAD_PATH.unshift(library_path.to_s)
require "after_four/gate_c2"

raise "installed runner is missing" unless runner_path.file?

%w[after-four-gate-c2-host after-four-gate-c2-delegated-authority finalize-successor-package].each do |name|
  raise "host-only executable leaked into runner image: #{name}" if bin_directory.join(name).exist?
end

self_check_stdout, self_check_stderr, self_check_status = Open3.capture3(
  RbConfig.ruby, runner_path.to_s, "self-check"
)
raise "runner self-check failed: #{self_check_stderr}" unless self_check_status.success?

self_check = JSON.parse(self_check_stdout)
raise "runner self-check status mismatch" unless self_check.fetch("status") == "PASS"
raise "runner version mismatch" unless self_check.fetch("runner_version") == AfterFour::GateC2::VERSION

clean_environment = { "PATH" => ENV.fetch("PATH", "/usr/local/bin:/usr/bin:/bin") }
_package_stdout, package_stderr, package_status = Open3.capture3(
  clean_environment,
  RbConfig.ruby,
  runner_path.to_s,
  "validate-package",
  unsetenv_others: true
)
raise "missing package did not fail closed" unless package_status.exitstatus == 10
raise "missing package failure was not explicit" unless package_stderr.include?("CONTRACT_MISSING")

puts JSON.generate(
  "status" => "PASS",
  "runner_version" => AfterFour::GateC2::VERSION,
  "surface" => "INSTALLED_RUNNER_ONLY"
)
