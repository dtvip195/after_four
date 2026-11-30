# frozen_string_literal: true

module AfterFour
  module GateC2
    class RunnerCoordinator
      REQUIRED_EVIDENCE = %w[
        03_runner_network.json
        06_migration_group.json 07_database_specs.json 08_structure_generation.json
        09_structure_load.json 10_schema_equivalence.json coordinator_result.json generated_structure.sql
      ].freeze

      def initialize(package:, authorization:, command_runner:, network_verifier:, evidence_root:, database_pool_path:, migration_password:)
        @package = package
        @authorization = authorization
        @command_runner = command_runner
        @network_verifier = network_verifier
        @evidence_root = evidence_root
        @database_pool_path = database_pool_path
        @migration_password = migration_password
      end

      def run
        @authorization.validate!
        evidence = EvidenceSet.new(base: @evidence_root, required: REQUIRED_EVIDENCE)
        network_evidence = @network_verifier.verify!(
          postgres_host: @package.manifest.fetch("resources").fetch("postgres_container"),
          postgres_port: 5432
        ).merge(
          "candidate_sha256" => @package.candidate_sha256,
          "execution_manifest_sha256" => @package.manifest_sha256
        )
        evidence.write_json("03_runner_network.json", network_evidence)
        structure_path = evidence.path_for("generated_structure.sql").to_s
        evidence.write_json("06_migration_group.json", run_command("migration", database: database("migration")))
        evidence.write_json("07_database_specs.json", run_command("database_specs", database: database("spec_control"), proof: true))
        evidence.write_json("08_structure_generation.json", run_command("schema_dump", database: database("migration"), schema: structure_path))
        reject!("STRUCTURE_ARTIFACT_MISSING") unless File.file?(structure_path) && !File.symlink?(structure_path)
        evidence.write_json("09_structure_load.json", run_command("schema_load", database: database("structure"), schema: structure_path))
        evidence.write_json("10_schema_equivalence.json", run_command("schema_equivalence", database: database("spec_control"), proof: true))
        evidence.write_json("coordinator_result.json", {
          "status" => "PASS",
          "candidate_sha256" => @package.candidate_sha256,
          "execution_manifest_sha256" => @package.manifest_sha256,
          "commands" => %w[migration database_specs schema_dump schema_load schema_equivalence]
        })
        evidence.finalize!
        { "status" => "PASS" }
      rescue Failure => error
        { "status" => error.exit_code == 10 ? "BLOCKED" : "FAIL", "code" => error.code }
      end

      private

      def database(key)
        @package.manifest.fetch("databases").fetch(key)
      end

      def run_command(name, database:, proof: false, schema: nil)
        environment = {
          "HOME" => "/after-four/work/home",
          "LANG" => "C.UTF-8",
          "PATH" => ENV.fetch("PATH"),
          "RAILS_ENV" => "test",
          "POSTGRES_HOST" => @package.manifest.fetch("resources").fetch("postgres_container"),
          "POSTGRES_PORT" => "5432",
          "POSTGRES_USER" => @package.manifest.fetch("roles").fetch("migration"),
          "POSTGRES_PASSWORD" => @migration_password,
          "POSTGRES_TEST_DATABASE" => database
        }
        environment["SCHEMA"] = schema if schema
        if proof
          environment.merge!(
            "B2_DATABASE_PROOF_AUTHORIZED" => "1",
            "AFTER_FOUR_GATE_C2_DATABASE_POOL_PATH" => @database_pool_path,
            "AFTER_FOUR_GATE_C2_CANDIDATE_SHA256" => @package.candidate_sha256,
            "AFTER_FOUR_GATE_C2_MANIFEST_SHA256" => @package.manifest_sha256,
            "AFTER_FOUR_GATE_C2_EXECUTION_ID" => execution_id
          )
        end
        @command_runner.run(name, environment: environment)
      end

      def execution_id
        @package.manifest.fetch("resources").fetch("prefix")
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 runner coordinator rejected", 40)
      end
    end
  end
end
