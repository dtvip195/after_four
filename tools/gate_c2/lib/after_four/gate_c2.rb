# frozen_string_literal: true

require "digest"
require "etc"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "rbconfig"
require "socket"
require "tempfile"
require "time"
require "timeout"

require_relative "gate_c2/failure"
require_relative "gate_c2/delegated_authority"
require_relative "gate_c2/decision_validator"
require_relative "gate_c2/build_decision_validator"
require_relative "gate_c2/execution_package"
require_relative "gate_c2/database_inventory"
require_relative "gate_c2/command_plan"
require_relative "gate_c2/preflight_validator"
require_relative "gate_c2/network_verifier"
require_relative "gate_c2/condition_verifier"
require_relative "gate_c2/redactor"
require_relative "gate_c2/evidence_set"
require_relative "gate_c2/evidence_transfer"
require_relative "gate_c2/cleanup_verifier"
require_relative "gate_c2/command_runner"
require_relative "gate_c2/runner_coordinator"
require_relative "gate_c2/process_executor"
require_relative "gate_c2/docker_cli"
require_relative "gate_c2/docker_command_contract"
require_relative "gate_c2/volume_provisioner"
require_relative "gate_c2/build_context_binding"
require_relative "gate_c2/local_preflight_probe"
require_relative "gate_c2/docker_host_adapter"
require_relative "gate_c2/host_orchestrator"

module AfterFour
  module GateC2
    VERSION = "delegated-authority-4"
  end
end
