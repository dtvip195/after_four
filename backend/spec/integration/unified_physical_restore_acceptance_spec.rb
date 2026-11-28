require "rails_helper"
require "digest"
require "json"
require_relative "../support/disposable_migration_database"
require_relative "../support/physical_restore_bridge_tool"

RSpec.describe "Unified physical restore orchestration" do
  self.use_transactional_tests = false

  if ENV["PHYSICAL_RESTORE_BRIDGE_PORT"]
    it "runs the isolated physical restore through the orchestrator and binds its output to the ledger" do
      DisposableMigrationDatabase.open do |control_database|
        control, authenticator = installed_control_plane(control_database)
        request = request_attributes
        tool = PhysicalRestoreBridgeTool.new(
          host: ENV.fetch("PHYSICAL_RESTORE_BRIDGE_HOST", "host.docker.internal"),
          port: Integer(ENV.fetch("PHYSICAL_RESTORE_BRIDGE_PORT")),
          authorization: ENV.fetch("PHYSICAL_RESTORE_BRIDGE_AUTH_TOKEN")
        )
        orchestrator = Platform::RestoreControl::Application::UnifiedOrchestrator.new(
          control_plane: control,
          authenticator:,
          restore_tools: { "physical" => tool },
          clock: ticking_clock
        )

        result = orchestrator.execute(**request)

        expect(result.status).to eq(:accepted)
        manifest = control.evidence_manifest(attempt_id: request.fetch(:attempt_id))
        expect(manifest.map { |row| row.fetch("evidence_type") }).to contain_exactly(
          "target_preflight", "restore_execution", "target_postflight", "inventory_reconciliation"
        )
        expect(manifest).to all include(
          "invocation_id" => request.fetch(:invocation_id),
          "target_generation" => request.fetch(:target_generation),
          "verification_result" => "verified",
          "validation_outcome" => "passed"
        )
        execution = manifest.find { |row| row.fetch("evidence_type") == "restore_execution" }
        expect(JSON.parse(execution.fetch("tool_metadata"))).to include(
          "process_identity" => start_with("host-pid:"), "exit_status" => "0"
        )
      end
    end
  end

  def installed_control_plane(database)
    configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    factory = lambda do
      PG.connect(
        host: configuration.fetch(:host), port: configuration.fetch(:port),
        user: configuration.fetch(:username), password: configuration.fetch(:password), dbname: database.name
      )
    end
    ledger = Platform::RestoreControl::Infrastructure::PostgresqlLedger.new(connection_factory: factory)
    ledger.install!
    authenticator = Platform::RestoreControl::Infrastructure::HmacProducerAuthenticator.new(
      "security_trust.restore_orchestrator" => "physical-acceptance-only-secret"
    )
    control = Platform::RestoreControl::Application::ControlPlane.new(
      ledger:, authenticator:, clock: ticking_clock
    )
    [ control, authenticator ]
  end

  def request_attributes
    {
      attempt_id: SecureRandom.uuid,
      invocation_id: SecureRandom.uuid,
      target_identity: "local.physical.#{SecureRandom.hex(4)}",
      target_generation: SecureRandom.uuid,
      restore_class: "physical",
      producer_identity: "security_trust.restore_orchestrator",
      source_digest: Digest::SHA256.file(Rails.root.join("script/security_trust_physical_restore_acceptance")).hexdigest,
      evidence_manifest_id: SecureRandom.uuid
    }
  end

  def ticking_clock
    now = Time.utc(2026, 11, 28)
    -> { now += 1 }
  end
end
