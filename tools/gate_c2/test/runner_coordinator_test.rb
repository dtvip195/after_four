# frozen_string_literal: true

require_relative "test_helper"

class RunnerCoordinatorTest < Minitest::Test
  Package = Data.define(:manifest, :candidate_sha256, :manifest_sha256)

  class Authorization
    attr_reader :validated

    def initialize(reject: false)
      @reject = reject
      @validated = false
    end

    def validate!
      raise AfterFour::GateC2::Failure.new("DECISION_MISSING", "synthetic", 10) if @reject

      @validated = true
    end
  end

  class RecordingRunner
    attr_reader :calls

    def initialize
      @calls = []
    end

    def run(name, environment:)
      calls << [name, environment]
      File.binwrite(environment.fetch("SCHEMA"), "-- synthetic structure\n") if name == "schema_dump"
      { "command_id" => name, "status" => "PASS", "exit_status" => 0, "stdout" => "", "stderr" => "" }
    end
  end

  class NetworkVerifier
    def verify!(postgres_host:, postgres_port:)
      { "status" => "PASS", "postgres_endpoint" => "#{postgres_host}:#{postgres_port}" }
    end
  end

  def package
    Package.new(
      manifest: {
        "resources" => { "prefix" => "synthetic-execution-1", "postgres_container" => "synthetic-postgres" },
        "databases" => {
          "migration" => "af_gate_c2_migration",
          "spec_control" => "af_gate_c2_spec_control",
          "structure" => "af_gate_c2_structure"
        },
        "roles" => { "migration" => "af_gate_c2_migration_role" }
      },
      candidate_sha256: SYNTHETIC_CANDIDATE_SHA,
      manifest_sha256: SYNTHETIC_MANIFEST_SHA
    )
  end

  def test_revalidates_authorization_before_any_command_and_finalizes_evidence
    Dir.mktmpdir do |directory|
      begin
        authorization = Authorization.new
        runner = RecordingRunner.new
        result = AfterFour::GateC2::RunnerCoordinator.new(
          package: package,
          authorization: authorization,
          command_runner: runner,
          network_verifier: NetworkVerifier.new,
          evidence_root: directory,
          database_pool_path: "/after-four/work/database-pool.json",
          migration_password: "synthetic-test-secret"
        ).run

        assert authorization.validated
        assert_equal "PASS", result.fetch("status")
        assert_equal %w[migration database_specs schema_dump schema_load schema_equivalence], runner.calls.map(&:first)
        spec_environment = runner.calls.assoc("database_specs").last
        assert_equal "1", spec_environment.fetch("B2_DATABASE_PROOF_AUTHORIZED")
        refute runner.calls.assoc("migration").last.key?("B2_DATABASE_PROOF_AUTHORIZED")
        assert File.file?(File.join(directory, "finalized", "MANIFEST.sha256"))
        assert File.file?(File.join(directory, "finalized", "coordinator_result.json"))
      ensure
        FileUtils.chmod_R(0o700, directory)
      end
    end
  end

  def test_rejected_authorization_never_runs_a_command
    Dir.mktmpdir do |directory|
      runner = RecordingRunner.new
      result = AfterFour::GateC2::RunnerCoordinator.new(
        package: package,
        authorization: Authorization.new(reject: true),
        command_runner: runner,
        network_verifier: NetworkVerifier.new,
        evidence_root: directory,
        database_pool_path: "/after-four/work/database-pool.json",
        migration_password: "synthetic-test-secret"
      ).run

      assert_equal "BLOCKED", result.fetch("status")
      assert_empty runner.calls
      refute Dir.exist?(File.join(directory, "finalized"))
    end
  end
end
