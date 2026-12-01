require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "Restore recovery trust control plane" do
  self.use_transactional_tests = false

  it "fences generations, verifies evidence, and promotes exactly one completed attempt atomically" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      ids = identifiers
      token = control.create_generation(
        target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation),
        producer_identity: ids.fetch(:producer), target_attestation: target_attestation(ids)
      )
      expect(token).to eq(1)
      expect(control.create_generation(
        target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation),
        producer_identity: ids.fetch(:producer), target_attestation: target_attestation(ids)
      )).to eq(1)
      conflicting_attestation = target_attestation(ids).to_h.merge("storage_identity" => "database.replaced_target")
      expect do
        control.create_generation(
          target_identity: ids.fetch(:target),
          target_generation: ids.fetch(:generation),
          producer_identity: ids.fetch(:producer),
          target_attestation: Platform::RestoreControl::Domain::TargetGenerationAttestation.from_h(
            conflicting_attestation
          )
        )
      end.to raise_error(Platform::RestoreControl::Application::ConflictingReplay)
      attempt = control.start_attempt(**attempt_attributes(ids, token))
      control.begin_restore(attempt_id: attempt.attempt_id)
      expect(control.begin_restore(attempt_id: attempt.attempt_id).state).to eq(:restoring)
      control.begin_validation(attempt_id: attempt.attempt_id)

      expect { control.complete(attempt_id: attempt.attempt_id) }
        .to raise_error(Platform::RestoreControl::Application::IncompleteEvidence)

      record_required_evidence(control, authenticator, ids)
      control.complete(attempt_id: attempt.attempt_id)

      expect do
        control.promote(
          attempt_id: attempt.attempt_id, target_generation: ids.fetch(:generation),
          fencing_token: token, failure_injector: -> { raise "injected promotion failure" }
        )
      end.to raise_error("injected promotion failure")
      expect(control.accepted_generation(
        target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation)
      )).to be_nil

      expect(control.promote(
        attempt_id: attempt.attempt_id, target_generation: ids.fetch(:generation), fencing_token: token
      )).to be(true)
      expect(control.accepted_generation(
        target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation)
      )).to include("state" => "accepted")
      expect(control.promote(
        attempt_id: attempt.attempt_id, target_generation: ids.fetch(:generation), fencing_token: token
      )).to be(true)
    end
  end

  it "rejects altered, conflicting, wrong-generation, and superseded evidence" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      ids = identifiers
      token = control.create_generation(
        target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation),
        producer_identity: ids.fetch(:producer), target_attestation: target_attestation(ids)
      )
      control.start_attempt(**attempt_attributes(ids, token))

      evidence = evidence_attributes(ids, "target_preflight")
      signature = authenticator.sign(**evidence, content: "pass")
      control.record_evidence(**evidence, content: "pass", provenance_signature: signature)
      altered = evidence.merge(evidence_id: "altered-target-preflight")
      expect do
        control.record_evidence(**altered, content: "altered", provenance_signature: signature)
      end.to raise_error(Platform::RestoreControl::Domain::UnverifiedProvenance)

      conflicting = evidence.merge(tool_metadata: { "tool" => "psql", "version" => "18.7.1" })
      expect do
        control.record_evidence(
          **conflicting, content: "pass", provenance_signature: authenticator.sign(**conflicting, content: "pass")
        )
      end.to raise_error(Platform::RestoreControl::Application::ConflictingReplay)

      wrong = evidence_attributes(ids.merge(generation: SecureRandom.uuid), "restore_execution")
      expect do
        control.record_evidence(
          **wrong, content: "pass", provenance_signature: authenticator.sign(**wrong, content: "pass")
        )
      end.to raise_error(Platform::RestoreControl::Application::ControlFailure)

      newer_generation = SecureRandom.uuid
      newer_token = control.create_generation(
        target_identity: ids.fetch(:target), target_generation: newer_generation,
        producer_identity: ids.fetch(:producer),
        target_attestation: target_attestation(ids.merge(generation: newer_generation))
      )
      expect(newer_token).to eq(2)
      expect do
        control.promote(
          attempt_id: ids.fetch(:attempt), target_generation: ids.fetch(:generation), fencing_token: token
        )
      end.to raise_error(Platform::RestoreControl::Application::StaleGeneration)
    end
  end

  it "serializes concurrent ownership and allows only one promotion winner" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      ids = identifiers
      token = control.create_generation(
        target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation),
        producer_identity: ids.fetch(:producer), target_attestation: target_attestation(ids)
      )

      contenders = [ ids, identifiers.merge(target: ids.fetch(:target), generation: ids.fetch(:generation)) ]
      starts = contenders.map do |candidate|
        Thread.new do
          control.start_attempt(**attempt_attributes(candidate, token))
          [ :started, candidate ]
        rescue Platform::RestoreControl::Application::ControlFailure
          [ :rejected, candidate ]
        end
      end.map(&:value)
      expect(starts.map(&:first).sort).to eq(%i[rejected started])
      winner = starts.find { |status, _candidate| status == :started }.last

      control.begin_restore(attempt_id: winner.fetch(:attempt))
      control.begin_validation(attempt_id: winner.fetch(:attempt))
      record_required_evidence(control, authenticator, winner)
      control.complete(attempt_id: winner.fetch(:attempt))
      promotions = 2.times.map do
        Thread.new do
          control.promote(
            attempt_id: winner.fetch(:attempt), target_generation: ids.fetch(:generation), fencing_token: token
          )
          :accepted
        rescue Platform::RestoreControl::Application::ControlFailure, PG::TRSerializationFailure
          :rejected
        end
      end.map(&:value)
      expect(promotions.sort).to eq(%i[accepted rejected])
      expect(control.promote(
        attempt_id: winner.fetch(:attempt), target_generation: ids.fetch(:generation), fencing_token: token
      )).to be(true)
      configuration = ActiveRecord::Base.connection_db_config.configuration_hash
      connection = PG.connect(
        host: configuration.fetch(:host), port: configuration.fetch(:port),
        user: configuration.fetch(:username), password: configuration.fetch(:password), dbname: database.name
      )
      accepted_transition_count = connection.exec_params(
        "SELECT count(*) FROM restore_control.transitions WHERE attempt_id = $1 AND to_state = 'accepted'",
        [ winner.fetch(:attempt) ]
      ).getvalue(0, 0)
      expect(accepted_transition_count).to eq("1")
      connection.close
    end
  end

  it "denies ordinary runtime access and preserves evidence and transition history append-only" do
    DisposableMigrationDatabase.open do |database|
      ledger, control = build_control_plane(database)
      ledger.install!
      ids = identifiers
      token = control.create_generation(
        target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation),
        producer_identity: ids.fetch(:producer), target_attestation: target_attestation(ids)
      )
      control.start_attempt(**attempt_attributes(ids, token))
      role = "af_restore_runtime_#{SecureRandom.hex(4)}"
      database.track_owned_roles!(role)
      database.execute("CREATE ROLE #{role} NOLOGIN NOINHERIT")

      expect do
        database.execute_as(role, "SELECT * FROM restore_control.targets")
      end.to raise_error(PG::InsufficientPrivilege)
      expect do
        database.execute_as(role, "INSERT INTO restore_control.targets VALUES ('bypass', gen_random_uuid(), 1, 'accepted', now())")
      end.to raise_error(PG::InsufficientPrivilege)

      expect do
        database.execute("UPDATE restore_control.transitions SET to_state = 'accepted'")
      end.to raise_error(PG::CheckViolation, /append-only/)
      expect do
        database.execute(
          "UPDATE restore_control.attempts SET state = 'accepted', completed_at = now(), accepted_at = now()"
        )
      end.to raise_error(PG::CheckViolation, /invalid restore attempt transition/)
      expect do
        database.execute("TRUNCATE restore_control.evidence")
      end.to raise_error(PG::CheckViolation, /append-only/)
      %w[targets generations attempts].each do |table|
        expect do
          database.execute("DELETE FROM restore_control.#{table}")
        end.to raise_error(PG::CheckViolation, /append-only/)
      end
      expected_truncate_triggers = %w[
        restore_control_targets_no_truncate
        restore_control_generations_no_truncate
        restore_control_attempts_no_truncate
      ]
      installed_triggers = database.execute(<<~SQL).column_values(0)
        SELECT trigger.tgname
        FROM pg_trigger AS trigger
        JOIN pg_class AS relation ON relation.oid = trigger.tgrelid
        JOIN pg_namespace AS namespace ON namespace.oid = relation.relnamespace
        WHERE namespace.nspname = 'restore_control'
          AND trigger.tgname IN (#{expected_truncate_triggers.map { |name| "'#{name}'" }.join(", ")})
      SQL
      expect(installed_triggers).to contain_exactly(*expected_truncate_triggers)
    end
  end

  it "retains a failed required validation and never counts it as promotion evidence" do
    DisposableMigrationDatabase.open do |database|
      ledger, control, authenticator = build_control_plane(database)
      ledger.install!
      ids = identifiers
      token = control.create_generation(
        target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation),
        producer_identity: ids.fetch(:producer), target_attestation: target_attestation(ids)
      )
      control.start_attempt(**attempt_attributes(ids, token))
      control.begin_restore(attempt_id: ids.fetch(:attempt))
      control.begin_validation(attempt_id: ids.fetch(:attempt))
      record_required_evidence(control, authenticator, ids)
      failed = evidence_attributes(ids, "inventory_reconciliation").merge(
        evidence_id: "inventory-failed", validation_outcome: "failed"
      )
      control.record_evidence(
        **failed, content: "inventory mismatch",
        provenance_signature: authenticator.sign(**failed, content: "inventory mismatch")
      )

      expect { control.complete(attempt_id: ids.fetch(:attempt)) }
        .to raise_error(Platform::RestoreControl::Application::IncompleteEvidence, /required evidence failed/)
      expect(control.accepted_generation(
        target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation)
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
    now = Time.utc(2026, 11, 28)
    control = Platform::RestoreControl::Application::ControlPlane.new(
      ledger:, authenticator:, clock: -> { now += 1 }
    )
    [ ledger, control, authenticator ]
  end

  def identifiers
    {
      target: "local.audit.restore", generation: SecureRandom.uuid,
      producer: "security_trust.restore_orchestrator", attempt: SecureRandom.uuid,
      invocation: SecureRandom.uuid, manifest: SecureRandom.uuid
    }
  end

  def attempt_attributes(ids, token)
    {
      attempt_id: ids.fetch(:attempt), invocation_id: ids.fetch(:invocation),
      target_identity: ids.fetch(:target), target_generation: ids.fetch(:generation), fencing_token: token,
      restore_class: "structure_sql", producer_identity: ids.fetch(:producer),
      restore_plan: restore_plan(ids), evidence_manifest_id: ids.fetch(:manifest)
    }
  end

  def restore_plan(ids)
    Platform::RestoreControl::Application::RestorePlan.new(
      source_artifact: Platform::RestoreControl::Domain::SourceArtifactDescriptor.new(
        kind: "structure_sql", identity: "repository.structure_sql", content_digest: "a" * 64, byte_size: 42
      ),
      target_attestation: target_attestation(ids)
    )
  end

  def target_attestation(ids)
    Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
      target_identity: ids.fetch(:target),
      target_generation: ids.fetch(:generation),
      environment_identity: "local.acceptance",
      database_system_identity: "postgres.cluster.acceptance",
      storage_identity: "database.restore_target",
      postgresql_version: "18.7",
      observer_identity: "restore.control_spec"
    )
  end

  def evidence_attributes(ids, type)
    {
      evidence_id: "#{type}-evidence", evidence_type: type,
      attempt_id: ids.fetch(:attempt), invocation_id: ids.fetch(:invocation),
      target_generation: ids.fetch(:generation), producer_identity: ids.fetch(:producer),
      collected_at: Time.utc(2026, 11, 28, 0, 1), requirement: "required",
      validation_outcome: "passed",
      tool_metadata: { "tool" => "psql", "version" => "18.7" }
    }
  end

  def record_required_evidence(control, authenticator, ids)
    Platform::RestoreControl::Infrastructure::PostgresqlLedger::REQUIRED_EVIDENCE.each do |type|
      attributes = evidence_attributes(ids, type)
      control.record_evidence(
        **attributes, content: "#{type}:pass",
        provenance_signature: authenticator.sign(**attributes, content: "#{type}:pass")
      )
    end
  end
end
