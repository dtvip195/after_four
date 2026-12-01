require "rails_helper"
require "json"
require "rbconfig"
require "tempfile"

RSpec.describe Platform::RestoreControl::Infrastructure::LocalProcessRestoreTool do
  it "streams process output into bounded digest evidence without retaining raw output" do
    command = [ RbConfig.ruby, "-e", "STDOUT.write('sensitive-output'); STDERR.write('diagnostic-output')" ]
    tool = build_tool(command:, maximum_output_bytes: 1_024)
    context = request
    context[:restore_plan] = tool.plan(context:)

    result = tool.invoke(context:)
    execution = JSON.parse(result.evidence.fetch("restore_execution").content)

    expect(result).to be_success
    expect(execution.to_s).not_to include("sensitive-output", "diagnostic-output")
    expect(execution.fetch("stdout")).to include(
      "sha256" => Digest::SHA256.hexdigest("sensitive-output"),
      "byte_size" => 16,
      "limit_exceeded" => false
    )
  end

  it "fails the invocation when either output stream exceeds the configured bound" do
    command = [ RbConfig.ruby, "-e", "STDOUT.write('x' * 4096)" ]
    tool = build_tool(command:, maximum_output_bytes: 32)
    context = request
    context[:restore_plan] = tool.plan(context:)

    result = tool.invoke(context:)
    execution = JSON.parse(result.evidence.fetch("restore_execution").content)

    expect(result).not_to be_success
    expect(result.exit_status).to eq(74)
    expect(execution.fetch("output_limit_exceeded")).to be(true)
    expect(execution.fetch("stdout").fetch("byte_size")).to be > 32
  end

  it "bounds a restore process that ignores TERM and records timeout escalation" do
    command = [ RbConfig.ruby, "-e", "trap('TERM', 'IGNORE'); sleep 2" ]
    tool = build_tool(
      command: command,
      maximum_output_bytes: 1_024,
      maximum_duration_seconds: 0.3,
      termination_grace_seconds: 0.05
    )
    context = request
    context[:restore_plan] = tool.plan(context:)
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    result = tool.invoke(context:)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
    execution = JSON.parse(result.evidence.fetch("restore_execution").content)

    expect(elapsed).to be < 1
    expect(result).not_to be_success
    expect(result.exit_status).to eq(124)
    expect(execution).to include("timed_out" => true, "termination_escalated" => true)
  end

  it "terminates descendants that retain the restore process output pipes" do
    command = [
      RbConfig.ruby,
      "-e",
      "fork { trap('TERM', 'IGNORE'); sleep 2 }; trap('TERM', 'IGNORE'); sleep 2"
    ]
    tool = build_tool(
      command: command,
      maximum_output_bytes: 1_024,
      maximum_duration_seconds: 0.3,
      termination_grace_seconds: 0.05
    )
    context = request
    context[:restore_plan] = tool.plan(context:)
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    result = tool.invoke(context:)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at

    expect(elapsed).to be < 1
    expect(result).not_to be_success
    expect(result.exit_status).to eq(124)
  end

  it "terminates a pipe-holding descendant after the restore process exits" do
    command = [
      RbConfig.ruby,
      "-e",
      "fork { trap('TERM', 'IGNORE'); sleep 2 }; exit! 0"
    ]
    tool = build_tool(
      command: command,
      maximum_output_bytes: 1_024,
      maximum_duration_seconds: 1,
      termination_grace_seconds: 0.05
    )
    context = request
    context[:restore_plan] = tool.plan(context:)
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    result = tool.invoke(context:)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
    execution = JSON.parse(result.evidence.fetch("restore_execution").content)

    expect(elapsed).to be < 1
    expect(result.exit_status).to eq(124)
    expect(execution).to include("timed_out" => true, "termination_escalated" => true)
  end

  it "rejects an artifact changed after planning before executing the restore command" do
    Tempfile.create("restore-source") do |source|
      source.write("original")
      source.flush
      command = [ RbConfig.ruby, "-e", "abort('must not execute')" ]
      tool = build_tool(command:, maximum_output_bytes: 1_024, source_path: source.path)
      context = request
      context[:restore_plan] = tool.plan(context:)
      source.rewind
      source.write("changed!")
      source.flush

      expect { tool.invoke(context:) }
        .to raise_error(Platform::RestoreControl::Infrastructure::RestoreToolFailure, /changed/)
    end
  end

  private

  def build_tool(command:, maximum_output_bytes:, source_path: command.first,
    maximum_duration_seconds: 60, termination_grace_seconds: 1)
    described_class.new(
      command_builder: ->(_) { command },
      source_artifact: lambda do |_context|
        Platform::RestoreControl::Infrastructure::FileSourceArtifactDescriptor.call(
          path: source_path,
          kind: "test_executable",
          identity: "ruby.test_executable"
        )
      end,
      target_attestation: lambda do |context|
        Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
          target_identity: context.fetch(:target_identity),
          target_generation: context.fetch(:target_generation),
          environment_identity: "local.spec",
          database_system_identity: "postgres.cluster.spec",
          storage_identity: "database.process_spec",
          postgresql_version: "18.7",
          observer_identity: "local_process.spec"
        )
      end,
      preflight: ->(_) { evidence("preflight") },
      postflight: lambda do |_context, _result|
        {
          "target_postflight" => evidence("postflight"),
          "inventory_reconciliation" => evidence("inventory")
        }
      end,
      tool_name: "ruby",
      tool_version: RUBY_VERSION,
      maximum_output_bytes: maximum_output_bytes,
      maximum_duration_seconds: maximum_duration_seconds,
      termination_grace_seconds: termination_grace_seconds
    )
  end

  def evidence(value)
    { content: value, tool_metadata: { "collector" => "process_spec" } }
  end

  def request
    {
      attempt_id: SecureRandom.uuid,
      invocation_id: SecureRandom.uuid,
      target_identity: "local.process.spec",
      target_generation: SecureRandom.uuid,
      restore_class: "structure_sql",
      producer_identity: "security_trust.restore_orchestrator",
      evidence_manifest_id: SecureRandom.uuid
    }
  end
end
