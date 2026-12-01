require "digest"
require "json"
require "socket"

class PhysicalRestoreBridgeTool
  def initialize(host:, port:, authorization:)
    @host = host
    @port = port
    @authorization = authorization
  end

  def plan(context:)
    Platform::RestoreControl::Application::RestorePlan.new(
      source_artifact: Platform::RestoreControl::Infrastructure::FileSourceArtifactDescriptor.call(
        path: Rails.root.join("script/security_trust_physical_restore_acceptance"),
        kind: "physical_backup_harness",
        identity: "repository.physical_restore_harness"
      ),
      target_attestation: Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
        target_identity: context.fetch(:target_identity),
        target_generation: context.fetch(:target_generation),
        environment_identity: "local.physical_acceptance",
        database_system_identity: "postgres.cluster.physical_acceptance",
        storage_identity: "volume.fresh_restore_target",
        postgresql_version: "18.7",
        observer_identity: "physical_restore_bridge"
      )
    )
  end

  def invoke(context:)
    raise "physical restore plan changed" unless plan(context:) == context.fetch(:restore_plan)

    request = context.slice(
      :attempt_id, :invocation_id, :target_identity, :target_generation,
      :fencing_token, :restore_class, :producer_identity,
      :evidence_manifest_id
    ).transform_keys(&:to_s)
    request["restore_plan"] = context.fetch(:restore_plan).to_h
    socket = TCPSocket.new(@host, @port)
    socket.puts(JSON.generate(request.merge("authorization" => @authorization)))
    response = JSON.parse(socket.gets || raise("physical restore bridge returned no response"))
    raise "physical restore bridge binding mismatch" unless response.fetch("request_binding") == request

    output = response.fetch("stdout")
    status = Integer(response.fetch("exit_status"))
    evidence = {
      "target_preflight" => evidence_entry(
        "physical bridge request binding", request, status.zero? ? "passed" : "failed"
      ),
      "restore_execution" => evidence_entry(
        "physical restore execution",
        { "stdout" => output, "stderr" => response.fetch("stderr"), "exit_status" => status },
        status.zero? ? "passed" : "failed"
      )
    }
    if status.zero?
      parsed = output.lines.filter_map { |line| line.strip.split("=", 2) if line.include?("=") }.to_h
      evidence["target_postflight"] = evidence_entry(
        "physical target postflight",
        parsed.slice("postgresql", "encoding", "marker_digest"),
        parsed.fetch("encoding") == "UTF8" ? "passed" : "failed"
      )
      evidence["inventory_reconciliation"] = evidence_entry(
        "physical marker reconciliation",
        parsed.slice("marker_digest", "success_target", "failure_target", "physical_failure"),
        parsed.fetch("physical_failure") == "pg_control_missing_rejected" ? "passed" : "failed"
      )
    end
    Platform::RestoreControl::Application::RestoreInvocationResult.capture(
      process_identity: response.fetch("process_identity"), exit_status: status, evidence:
    )
  ensure
    socket&.close
  end

  private

  def evidence_entry(stage, observed, outcome)
    content = JSON.generate("stage" => stage, "observed" => observed)
    {
      content:,
      content_digest: Digest::SHA256.hexdigest(content),
      validation_outcome: outcome,
      tool_metadata: { "tool" => "physical_restore_bridge", "transport" => "loopback_tcp" }
    }
  end
end
