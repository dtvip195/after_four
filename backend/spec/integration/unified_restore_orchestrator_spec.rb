require "rails_helper"
require "rbconfig"
require_relative "../support/disposable_migration_database"

RSpec.describe Platform::RestoreControl::Application::UnifiedOrchestrator do
  self.use_transactional_tests = false

  it "binds one real invocation result to the stable attempt and replays the accepted result" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      request = request_attributes
      tool = RecordingTool.new(request)
      orchestrator = described_class.new(
        control_plane: control,
        authenticator:,
        restore_tools: { "structure_sql" => tool },
        clock: ticking_clock
      )

      first = orchestrator.execute(**request)
      replay = orchestrator.execute(**request)

      expect(first).to have_attributes(status: :accepted, attempt_id: request.fetch(:attempt_id))
      expect(first).to have_attributes(
        exposure_status: :withheld,
        exposure_reference: "deployment-exposure-gate-not-configured"
      )
      expect(replay).to have_attributes(status: :accepted, attempt_id: request.fetch(:attempt_id), replay: true)
      expect(tool.invocations).to eq(1)
      expect(control.accepted_generation(
        target_identity: request.fetch(:target_identity), target_generation: request.fetch(:target_generation)
      )).to include("state" => "accepted")
    end
  end

  it "serializes concurrent retries so the restore tool executes once" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      request = request_attributes
      started = Queue.new
      release = Queue.new
      tool = BlockingTool.new(request, started:, release:)
      orchestrator = build_orchestrator(control, authenticator, tool)

      first = Thread.new { orchestrator.execute(**request) }
      started.pop
      second = Thread.new { orchestrator.execute(**request) }
      release << true
      results = [ first.value, second.value ]

      expect(results.map(&:status)).to eq(%i[accepted accepted])
      expect(results.map(&:replay).sort_by(&:to_s)).to eq([ false, true ])
      expect(tool.invocations).to eq(1)
    end
  end

  it "keeps ledger acceptance separate from deployment exposure and reconciles exact accepted generations" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      request = request_attributes
      gate = RecordingExposureGate.new
      orchestrator = build_orchestrator(
        control,
        authenticator,
        RecordingTool.new(request),
        exposure_gate: gate
      )

      result = orchestrator.execute(**request)
      replay = orchestrator.execute(**request)

      expect(result).to have_attributes(status: :accepted, exposure_status: :exposed)
      expect(replay).to have_attributes(status: :accepted, exposure_status: :exposed, replay: true)
      expect(gate.accepted_generations).to all include(
        "target_generation" => request.fetch(:target_generation),
        "state" => "accepted"
      )
    end
  end

  it "retains a failed process invocation as rejected and cannot bypass incomplete evidence" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      request = request_attributes
      tool = FailedProcessTool.new(request)
      orchestrator = build_orchestrator(control, authenticator, tool)

      result = orchestrator.execute(**request)

      expect(result.status).to eq(:rejected)
      expect do
        control.promote(
          attempt_id: request.fetch(:attempt_id), target_generation: request.fetch(:target_generation),
          fencing_token: result.fencing_token
        )
      end.to raise_error(Platform::RestoreControl::Application::ControlFailure)
    end
  end

  it "rejects interrupted restoring state without inferring success from process leftovers" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      request = request_attributes
      tool = RecordingTool.new(request)
      crashing = build_orchestrator(
        control, authenticator, tool,
        failure_injector: ->(stage) { raise "simulated process termination" if stage == :after_restore_before_evidence }
      )

      expect { crashing.execute(**request) }.to raise_error("simulated process termination")
      recovered = build_orchestrator(control, authenticator, tool).execute(**request)

      expect(recovered).to have_attributes(status: :rejected, replay: true)
      expect(tool.invocations).to eq(1)
      expect(control.accepted_generation(
        target_identity: request.fetch(:target_identity), target_generation: request.fetch(:target_generation)
      )).to be_nil
    end
  end

  it "recovers persisted evidence or a rolled-back promotion without rerunning the tool" do
    %i[after_evidence_before_completion inside_promotion].each do |failure_stage|
      DisposableMigrationDatabase.open do |database|
        ledger, control, authenticator = build_control_plane(database)
        ledger.install!
        request = request_attributes
        tool = RecordingTool.new(request)
        crashing = build_orchestrator(
          control, authenticator, tool,
          failure_injector: ->(stage) { raise "simulated #{failure_stage}" if stage == failure_stage }
        )

        expect { crashing.execute(**request) }.to raise_error("simulated #{failure_stage}")
        recovered = build_orchestrator(control, authenticator, tool).execute(**request)

        expect(recovered).to have_attributes(status: :accepted, replay: true)
        expect(tool.invocations).to eq(1)
      end
    end
  end

  it "fails closed on conflicting replay and mismatched evidence digest" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      request = request_attributes
      tool = RecordingTool.new(request)
      orchestrator = build_orchestrator(control, authenticator, tool)
      orchestrator.execute(**request)

      expect { orchestrator.execute(**request.merge(producer_identity: "other.restore_orchestrator")) }
        .to raise_error(Platform::RestoreControl::Application::ConflictingReplay)
      expect { orchestrator.execute(**request.merge(source_digest: "b" * 64)) }
        .to raise_error(ArgumentError, /computed by the restore adapter/)
    end

    expect do
      Platform::RestoreControl::Application::RestoreInvocationResult.capture(
        process_identity: "pid:1", exit_status: 0,
        evidence: { "target_preflight" => { content: "actual", content_digest: "0" * 64 } }
      )
    end.to raise_error(ArgumentError, /digest mismatch/)
  end

  it "captures process termination and fails closed when postflight evidence collection raises" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      request = request_attributes
      terminated = local_process_tool(
        [ RbConfig.ruby, "-e", "Process.kill('TERM', Process.pid)" ],
        postflight: -> { raise "postflight must not run" }
      )

      result = build_orchestrator(control, authenticator, terminated).execute(**request)

      expect(result.status).to eq(:rejected)
      execution = control.evidence_manifest(attempt_id: request.fetch(:attempt_id)).find do |row|
        row.fetch("evidence_type") == "restore_execution"
      end
      expect(execution.fetch("validation_outcome")).to eq("failed")
    end

    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      request = request_attributes
      collector_failure = local_process_tool(
        [ RbConfig.ruby, "-e", "STDOUT.write('restore-complete')" ],
        postflight: -> { raise "collector unavailable" }
      )
      orchestrator = build_orchestrator(control, authenticator, collector_failure)

      expect { orchestrator.execute(**request) }
        .to raise_error(Platform::RestoreControl::Infrastructure::EvidenceCollectionFailure)
      recovered = build_orchestrator(control, authenticator, collector_failure).execute(**request)

      expect(recovered.status).to eq(:rejected)
      expect(control.accepted_generation(
        target_identity: request.fetch(:target_identity), target_generation: request.fetch(:target_generation)
      )).to be_nil
    end
  end

  def build_control_plane(database)
    configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    connection_factory = lambda do
      PG.connect(
        host: configuration.fetch(:host), port: configuration.fetch(:port),
        user: configuration.fetch(:username), password: configuration.fetch(:password), dbname: database.name
      )
    end
    ledger = Platform::RestoreControl::Infrastructure::PostgresqlLedger.new(connection_factory:)
    authenticator = Platform::RestoreControl::Infrastructure::HmacProducerAuthenticator.new(
      "security_trust.restore_orchestrator" => "test-only-secret"
    )
    control = Platform::RestoreControl::Application::ControlPlane.new(
      ledger:, authenticator:, clock: ticking_clock
    )
    [ ledger, control, authenticator ]
  end

  def request_attributes
    {
      attempt_id: SecureRandom.uuid,
      invocation_id: SecureRandom.uuid,
      target_identity: "local.audit.restore",
      target_generation: SecureRandom.uuid,
      restore_class: "structure_sql",
      producer_identity: "security_trust.restore_orchestrator",
      evidence_manifest_id: SecureRandom.uuid
    }
  end

  def ticking_clock
    now = Time.utc(2026, 11, 28)
    -> { now += 1 }
  end

  def build_orchestrator(control, authenticator, tool, failure_injector: nil, exposure_gate: nil)
    described_class.new(
      control_plane: control,
      authenticator:,
      restore_tools: { "structure_sql" => tool },
      exposure_gate:,
      clock: ticking_clock,
      failure_injector:
    )
  end

  def local_process_tool(command, postflight:)
    Platform::RestoreControl::Infrastructure::LocalProcessRestoreTool.new(
      command_builder: ->(_) { command },
      source_artifact: lambda do |_context|
        Platform::RestoreControl::Infrastructure::FileSourceArtifactDescriptor.call(
          path: command.first,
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
          storage_identity: "database.restore_spec",
          postgresql_version: "18.7",
          observer_identity: "local_process.spec"
        )
      end,
      preflight: lambda do |_context|
        { content: "preflight-pass", tool_metadata: { "collector" => "process_spec" } }
      end,
      postflight: ->(_context, _result) { postflight.call },
      tool_name: File.basename(command.first),
      tool_version: RUBY_VERSION
    )
  end

  class RecordingTool
    attr_reader :invocations

    def initialize(request, source_digest: "a" * 64)
      @request = request
      @invocations = 0
      @plan = Platform::RestoreControl::Application::RestorePlan.new(
        source_artifact: Platform::RestoreControl::Domain::SourceArtifactDescriptor.new(
          kind: "structure_sql",
          identity: "repository.structure_sql",
          content_digest: source_digest,
          byte_size: 42
        ),
        target_attestation: Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
          target_identity: request.fetch(:target_identity),
          target_generation: request.fetch(:target_generation),
          environment_identity: "local.spec",
          database_system_identity: "postgres.cluster.spec",
          storage_identity: "database.restore_spec",
          postgresql_version: "18.7",
          observer_identity: "recording_tool.spec"
        )
      )
    end

    def plan(context:)
      raise "wrong plan target" unless context.fetch(:target_generation) == @request.fetch(:target_generation)

      @plan
    end

    def invoke(context:)
      @invocations += 1
      raise "wrong invocation binding" unless context.fetch(:invocation_id) == @request.fetch(:invocation_id)

      Platform::RestoreControl::Application::RestoreInvocationResult.success(
        process_identity: "pid:1234",
        exit_status: 0,
        evidence: Platform::RestoreControl::Infrastructure::PostgresqlLedger::REQUIRED_EVIDENCE.to_h do |type|
          [ type, { content: "#{type}:actual-output", tool_metadata: { "tool" => "test-command" } } ]
        end
      )
    end
  end

  class BlockingTool < RecordingTool
    def initialize(request, started:, release:)
      super(request)
      @started = started
      @release = release
    end

    def invoke(context:)
      @started << true
      @release.pop
      super
    end
  end

  class FailedProcessTool < RecordingTool
    def invoke(context:)
      result = super
      Platform::RestoreControl::Application::RestoreInvocationResult.capture(
        process_identity: result.process_identity,
        exit_status: 9,
        evidence: result.evidence.slice("target_preflight", "restore_execution").transform_values do |entry|
          {
            content: entry.content,
            validation_outcome: entry == result.evidence.fetch("restore_execution") ? "failed" : "passed",
            tool_metadata: entry.tool_metadata
          }
        end
      )
    end
  end

  class RecordingExposureGate
    include Platform::RestoreControl::Application::Ports::ExposureGate

    attr_reader :accepted_generations

    def initialize
      @accepted_generations = []
    end

    def reconcile(accepted_generation:)
      @accepted_generations << accepted_generation
      Platform::RestoreControl::Application::Contracts::ExposureResult.new(
        state: :exposed,
        reference: "acceptance-gate-observation"
      )
    end
  end
end
