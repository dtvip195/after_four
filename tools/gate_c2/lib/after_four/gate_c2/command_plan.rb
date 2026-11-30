# frozen_string_literal: true

module AfterFour
  module GateC2
    class CommandPlan
      COMMANDS = {
        "migration" => [ "bin/rails", "db:migrate" ],
        "database_specs" => [
          "bundle", "exec", "rspec",
          "spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_persistence_spec.rb",
          "spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_concurrency_spec.rb",
          "spec/integration/pos_authorization_schema_spec.rb",
          "spec/integration/pos_authorization_migration_lifecycle_spec.rb"
        ],
        "schema_dump" => [ "bin/rails", "db:schema:dump" ],
        "schema_load" => [ "bin/rails", "db:schema:load" ],
        "schema_equivalence" => [ "bundle", "exec", "rspec", "spec/integration/pos_authorization_schema_equivalence_spec.rb" ]
      }.transform_values(&:freeze).freeze
      COMMON_ENVIRONMENT = %w[
        HOME LANG PATH RAILS_ENV POSTGRES_HOST POSTGRES_PORT POSTGRES_USER POSTGRES_PASSWORD
        POSTGRES_TEST_DATABASE SCHEMA
      ].freeze
      SPEC_ENVIRONMENT = %w[
        B2_DATABASE_PROOF_AUTHORIZED AFTER_FOUR_GATE_C2_DATABASE_POOL_PATH
        AFTER_FOUR_GATE_C2_CANDIDATE_SHA256 AFTER_FOUR_GATE_C2_MANIFEST_SHA256
        AFTER_FOUR_GATE_C2_EXECUTION_ID
      ].freeze
      PROOF_COMMANDS = %w[database_specs schema_equivalence].freeze

      def commands = COMMANDS

      def fetch(name)
        COMMANDS.fetch(name).dup
      rescue KeyError
        raise Failure.new("COMMAND_NOT_ALLOWLISTED", "Gate C2 command is not allowlisted", 40)
      end

      def environment_for(name, environment)
        fetch(name)
        allowed = COMMON_ENVIRONMENT + (PROOF_COMMANDS.include?(name) ? SPEC_ENVIRONMENT : [])
        reject!("COMMAND_ENVIRONMENT_INVALID") unless environment.keys.all? { |key| allowed.include?(key) }
        result = environment.dup
        result["B2_DATABASE_PROOF_AUTHORIZED"] = "1" if PROOF_COMMANDS.include?(name)
        result.freeze
      end

      private

      def reject!(code)
        raise Failure.new(code, "Gate C2 command environment rejected", 40)
      end
    end
  end
end
