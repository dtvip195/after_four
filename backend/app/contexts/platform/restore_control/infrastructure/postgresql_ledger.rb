require "json"
require "pg"

module Platform
  module RestoreControl
    module Infrastructure
      class PostgresqlLedger
        REQUIRED_EVIDENCE = %w[
          target_preflight restore_execution target_postflight inventory_reconciliation
        ].freeze

        def initialize(connection_factory:, reader_connection_factory: connection_factory)
          @connection_factory = connection_factory
          @reader_connection_factory = reader_connection_factory
        end

        def install!
          with_connection { |connection| connection.exec(PostgresqlSchema::SQL) }
        end

        def synchronize_attempt(attempt_id:)
          with_connection do |connection|
            connection.exec_params("SELECT pg_advisory_lock(hashtextextended($1 COLLATE \"C\", 230411))", [ attempt_id ])
            yield
          ensure
            connection&.exec_params(
              "SELECT pg_advisory_unlock(hashtextextended($1 COLLATE \"C\", 230411))", [ attempt_id ]
            ) unless connection&.finished?
          end
        end

        def create_generation(target_identity:, target_generation:, producer_identity:, target_attestation:, created_at:)
          unless target_attestation.is_a?(Domain::TargetGenerationAttestation) &&
              target_attestation.target_identity == target_identity &&
              target_attestation.target_generation == target_generation
            raise ArgumentError, "generation requires its exact target attestation"
          end

          transaction do |connection|
            parameters = [
              target_identity,
              target_generation,
              producer_identity,
              JSON.generate(target_attestation.to_h),
              created_at
            ]
            result = connection.exec_params(<<~SQL, parameters)
              SELECT restore_control.create_generation($1, $2, $3, $4::jsonb, $5)
            SQL
            result.getvalue(0, 0).to_i
          end
        rescue PG::UniqueViolation
          raise Application::ConflictingReplay, "generation identity has already been consumed"
        end

        def start_attempt(attempt_id:, invocation_id:, target_identity:, target_generation:, fencing_token:,
          restore_class:, producer_identity:, restore_plan:, evidence_manifest_id:, started_at:)
          raise ArgumentError, "attempt requires a RestorePlan" unless restore_plan.is_a?(Application::RestorePlan)

          source_artifact = restore_plan.source_artifact
          target_attestation = restore_plan.target_attestation
          transaction do |connection|
            parameters = [
              attempt_id, invocation_id, target_identity, target_generation, fencing_token, restore_class,
              producer_identity, source_artifact.content_digest, JSON.generate(source_artifact.to_h),
              JSON.generate(target_attestation.to_h), evidence_manifest_id, started_at
            ]
            connection.exec_params(<<~SQL, parameters)
              SELECT restore_control.start_attempt(
                $1, $2, $3, $4, $5, $6, $7, $8, $9::jsonb, $10::jsonb, $11, $12
              )
            SQL
            restore_attempt(load_attempt(connection, attempt_id))
          end
        rescue PG::UniqueViolation
          existing = find_attempt(attempt_id)
          verify_attempt_replay!(
            existing, invocation_id:, target_identity:, target_generation:, fencing_token:, restore_class:,
            producer_identity:, restore_plan:, evidence_manifest_id:
          )
          restore_attempt(existing)
        end

        def transition(attempt_id:, operation:, at:, reason: nil)
          transaction do |connection|
            connection.exec_params(
              "SELECT restore_control.transition_attempt($1, $2, $3, $4)",
              [ attempt_id, operation.to_s, at, reason ]
            )
            restore_attempt(load_attempt(connection, attempt_id))
          end
        rescue PG::UniqueViolation => error
          raise Application::ConflictingReplay, error.message
        rescue PG::CheckViolation => error
          raise Application::ControlFailure, error.message
        end

        def record_evidence(envelope)
          transaction do |connection|
            parameters = [
              envelope.attempt_id, envelope.evidence_id, envelope.evidence_type, envelope.invocation_id,
              envelope.target_generation, envelope.producer_identity, envelope.collected_at,
              envelope.content_digest, envelope.provenance_signature, envelope.requirement,
              envelope.verification_result, envelope.validation_outcome, JSON.generate(envelope.tool_metadata)
            ]
            connection.exec_params(<<~SQL, parameters)
              SELECT restore_control.record_evidence(
                $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13::jsonb
              )
            SQL
            envelope
          end
        rescue PG::UniqueViolation => error
          raise Application::ConflictingReplay, error.message
        rescue PG::CheckViolation => error
          raise Application::ControlFailure, error.message
        end

        def complete(attempt_id:, at:)
          transaction do |connection|
            connection.exec_params(
              "SELECT restore_control.complete_attempt($1, $2)",
              [ attempt_id, at ]
            )
            restore_attempt(load_attempt(connection, attempt_id))
          end
        rescue PG::CheckViolation => error
          if error.message.match?(/required evidence failed|missing required restore evidence/)
            raise Application::IncompleteEvidence, error.message
          end

          raise Application::ControlFailure, error.message
        end

        def promote(attempt_id:, target_generation:, fencing_token:, at:, failure_injector: nil)
          with_connection do |connection|
            return true if promotion_already_accepted?(connection, attempt_id:, target_generation:, fencing_token:)

            connection.exec("BEGIN ISOLATION LEVEL SERIALIZABLE")
            result = connection.exec_params(
              "SELECT restore_control.promote_attempt($1, $2, $3, $4)",
              [ attempt_id, target_generation, fencing_token, at ]
            )
            failure_injector&.call
            connection.exec("COMMIT")
            result.getvalue(0, 0) == "t"
          rescue StandardError
            connection.exec("ROLLBACK") if connection&.transaction_status != PG::PQTRANS_IDLE
            raise
          end
        rescue PG::CheckViolation => error
          if error.message.match?(/required evidence failed|missing required restore evidence/)
            raise Application::IncompleteEvidence, error.message
          end
          if error.message.match?(/stale|promotable|target changed/)
            raise Application::StaleGeneration, error.message
          end

          raise Application::ControlFailure, error.message
        end

        def accepted_generation(target_identity:, target_generation:)
          with_reader_connection do |connection|
            row = connection.exec_params(<<~SQL, [ target_identity, target_generation ]).first
              SELECT target_identity, current_generation::text AS target_generation, current_fencing_token,
                     state, updated_at
              FROM restore_control.targets
              WHERE target_identity = $1 COLLATE "C" AND current_generation = $2 AND state = 'accepted'
            SQL
            row&.freeze
          end
        end

        def evidence_manifest(attempt_id:)
          with_reader_connection do |connection|
            connection.exec_params(<<~SQL, [ attempt_id ]).map { |row| row.transform_values(&:freeze).freeze }.freeze
              SELECT evidence_id, evidence_type, invocation_id::text, target_generation::text,
                     producer_identity, content_digest, provenance_signature, requirement,
                     verification_result, validation_outcome, tool_metadata::text, collected_at
              FROM restore_control.evidence
              WHERE attempt_id = $1
              ORDER BY evidence_type COLLATE "C", evidence_id COLLATE "C"
            SQL
          end
        end

        def attempt(attempt_id:)
          with_reader_connection do |connection|
            restore_attempt(load_attempt(connection, attempt_id))
          end
        rescue Application::ControlFailure
          nil
        end

        private

        def transaction(isolation: nil)
          with_connection do |connection|
            connection.exec(isolation ? "BEGIN ISOLATION LEVEL #{isolation}" : "BEGIN")
            result = yield connection
            connection.exec("COMMIT")
            result
          rescue StandardError
            connection.exec("ROLLBACK") if connection.transaction_status != PG::PQTRANS_IDLE
            raise
          end
        end

        def with_connection
          connection = @connection_factory.call
          yield connection
        ensure
          connection&.close unless connection&.finished?
        end

        def with_reader_connection
          connection = @reader_connection_factory.call
          yield connection
        ensure
          connection&.close unless connection&.finished?
        end

        def load_attempt(connection, attempt_id, lock: false)
          clause = lock ? " FOR UPDATE" : ""
          connection.exec_params(
            "SELECT attempt_id::text, invocation_id::text, target_identity, target_generation::text, " \
            "fencing_token, restore_class, producer_identity, source_digest, source_artifact::text, " \
            "target_attestation::text, evidence_manifest_id::text, " \
            "state, started_at, completed_at, failure_reason FROM restore_control.attempts " \
            "WHERE attempt_id = $1#{clause}", [ attempt_id ]
          ).first || raise(Application::ControlFailure, "restore attempt does not exist")
        end

        def find_attempt(attempt_id)
          with_connection { |connection| load_attempt(connection, attempt_id) }
        rescue Application::ControlFailure
          nil
        end

        def promotion_already_accepted?(connection, attempt_id:, target_generation:, fencing_token:)
          result = connection.exec_params(<<~SQL, [ attempt_id, target_generation, fencing_token ])
            SELECT 1
            FROM restore_control.attempts AS attempt
            JOIN restore_control.targets AS target
              ON target.target_identity = attempt.target_identity COLLATE "C"
            WHERE attempt.attempt_id = $1
              AND attempt.state = 'accepted'
              AND target.state = 'accepted'
              AND target.current_generation = $2
              AND target.current_fencing_token = $3
              AND EXISTS (
                SELECT 1
                FROM restore_control.generations AS generation
                WHERE generation.target_identity = attempt.target_identity COLLATE "C"
                  AND generation.target_generation = $2
                  AND generation.accepted_attempt_id = attempt.attempt_id
                  AND generation.state = 'accepted'
              )
            LIMIT 1
          SQL
          !result.ntuples.zero?
        end

        def verify_attempt_replay!(existing, invocation_id:, target_identity:, target_generation:, fencing_token:,
          restore_class:, producer_identity:, restore_plan:, evidence_manifest_id:)
          expected = [ invocation_id, target_identity, target_generation, fencing_token.to_s, restore_class,
            producer_identity, restore_plan.source_artifact.content_digest, evidence_manifest_id ]
          actual = existing&.values_at(
            "invocation_id", "target_identity", "target_generation", "fencing_token", "restore_class",
            "producer_identity", "source_digest", "evidence_manifest_id"
          )
          return if actual == expected &&
            JSON.parse(existing.fetch("source_artifact")) == restore_plan.source_artifact.to_h &&
            JSON.parse(existing.fetch("target_attestation")) == restore_plan.target_attestation.to_h

          raise Application::ConflictingReplay, "restore attempt identity conflicts with prior use"
        end

        def restore_attempt(row)
          Domain::RestoreAttempt.new(
            attempt_id: row.fetch("attempt_id"), invocation_id: row.fetch("invocation_id"),
            target_identity: row.fetch("target_identity"), target_generation: row.fetch("target_generation"),
            fencing_token: row.fetch("fencing_token").to_i, restore_class: row.fetch("restore_class"),
            producer_identity: row.fetch("producer_identity"),
            source_artifact: Domain::SourceArtifactDescriptor.from_h(JSON.parse(row.fetch("source_artifact"))),
            target_attestation: Domain::TargetGenerationAttestation.from_h(
              JSON.parse(row.fetch("target_attestation"))
            ),
            evidence_manifest_id: row.fetch("evidence_manifest_id"), state: row.fetch("state").to_sym,
            started_at: Time.parse(row.fetch("started_at")),
            completed_at: row["completed_at"] && Time.parse(row.fetch("completed_at")),
            failure_reason: row["failure_reason"]
          )
        end
      end
    end
  end
end
