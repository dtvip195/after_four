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
            row = connection.exec_params(
              "SELECT current_generation, current_fencing_token FROM restore_control.targets " \
              "WHERE target_identity = $1 COLLATE \"C\" FOR UPDATE", [ target_identity ]
            ).first
            if row && row.fetch("current_generation") == target_generation
              existing_generation = connection.exec_params(
                "SELECT producer_identity, target_attestation::text FROM restore_control.generations " \
                "WHERE target_identity = $1 COLLATE \"C\" AND target_generation = $2",
                [ target_identity, target_generation ]
              ).first
              unless existing_generation&.fetch("producer_identity") == producer_identity &&
                  JSON.parse(existing_generation.fetch("target_attestation")) == target_attestation.to_h
                raise Application::ConflictingReplay, "generation identity conflicts with prior use"
              end
              next row.fetch("current_fencing_token").to_i
            end
            token = row ? row.fetch("current_fencing_token").to_i + 1 : 1
            if row
              connection.exec_params(
                "UPDATE restore_control.generations SET state = 'superseded' " \
                "WHERE target_identity = $1 COLLATE \"C\" AND target_generation = $2 AND state = 'quarantined'",
                [ target_identity, row.fetch("current_generation") ]
              )
            end
            generation_parameters = [
              target_identity,
              target_generation,
              token,
              producer_identity,
              JSON.generate(target_attestation.to_h),
              created_at
            ]
            connection.exec_params(<<~SQL, generation_parameters)
              INSERT INTO restore_control.generations
                (target_identity, target_generation, fencing_token, state, producer_identity,
                 target_attestation, created_at)
              VALUES ($1, $2, $3, 'quarantined', $4, $5::jsonb, $6)
            SQL
            connection.exec_params(<<~SQL, [ target_identity, target_generation, token, created_at ])
              INSERT INTO restore_control.targets
                (target_identity, current_generation, current_fencing_token, state, updated_at)
              VALUES ($1, $2, $3, 'quarantined', $4)
              ON CONFLICT (target_identity) DO UPDATE SET
                current_generation = EXCLUDED.current_generation,
                current_fencing_token = EXCLUDED.current_fencing_token,
                state = 'quarantined', updated_at = EXCLUDED.updated_at
            SQL
            token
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
            existing = load_attempt_if_present(connection, attempt_id, lock: true)
            if existing
              verify_attempt_replay!(
                existing, invocation_id:, target_identity:, target_generation:, fencing_token:, restore_class:,
                producer_identity:, restore_plan:, evidence_manifest_id:
              )
              next restore_attempt(existing)
            end
            target = locked_target(connection, target_identity)
            verify_generation!(target, target_generation, fencing_token)
            parameters = [
              attempt_id, invocation_id, target_identity, target_generation, fencing_token, restore_class,
              producer_identity, source_artifact.content_digest, JSON.generate(source_artifact.to_h),
              JSON.generate(target_attestation.to_h), evidence_manifest_id, started_at
            ]
            connection.exec_params(<<~SQL, parameters)
              INSERT INTO restore_control.attempts
                (attempt_id, invocation_id, target_identity, target_generation, fencing_token, restore_class,
                 producer_identity, source_digest, source_artifact, target_attestation,
                 evidence_manifest_id, state, started_at)
              VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9::jsonb, $10::jsonb, $11, 'started', $12)
            SQL
            append_transition(connection, attempt_id, nil, "started", nil, started_at)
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
            row = load_attempt(connection, attempt_id, lock: true)
            current = restore_attempt(row)
            target_state = { begin_restore: :restoring, begin_validation: :validating, reject: :rejected }.fetch(operation)
            if current.state == target_state
              if operation == :reject && current.failure_reason != reason
                raise Application::ConflictingReplay, "rejection replay conflicts with retained reason"
              end
              next current
            end
            updated = operation == :reject ? current.reject(at:, reason:) : current.public_send(operation, at:)
            persist_transition(connection, current, updated)
            updated
          end
        rescue Domain::InvalidTransition => error
          raise Application::ControlFailure, error.message
        end

        def record_evidence(envelope)
          transaction do |connection|
            attempt = load_attempt(connection, envelope.attempt_id, lock: true)
            verify_evidence_binding!(attempt, envelope)
            parameters = [
              envelope.attempt_id, envelope.evidence_id, envelope.evidence_type, envelope.invocation_id,
              envelope.target_generation, envelope.producer_identity, envelope.collected_at,
              envelope.content_digest, envelope.provenance_signature, envelope.requirement,
              envelope.verification_result, envelope.validation_outcome, JSON.generate(envelope.tool_metadata)
            ]
            result = connection.exec_params(<<~SQL, parameters)
              INSERT INTO restore_control.evidence
                (attempt_id, evidence_id, evidence_type, invocation_id, target_generation, producer_identity,
                 collected_at, content_digest, provenance_signature, requirement, verification_result,
                 validation_outcome, tool_metadata)
              VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13::jsonb)
              ON CONFLICT (attempt_id, evidence_id) DO NOTHING
              RETURNING evidence_id
            SQL
            if result.ntuples.zero?
              existing = connection.exec_params(
                "SELECT evidence_type, invocation_id::text, target_generation::text, producer_identity, " \
                "content_digest, provenance_signature, requirement, verification_result, validation_outcome, tool_metadata::text " \
                "FROM restore_control.evidence WHERE attempt_id = $1 AND evidence_id = $2 COLLATE \"C\"",
                [ envelope.attempt_id, envelope.evidence_id ]
              ).first
              expected = [ envelope.evidence_type, envelope.invocation_id, envelope.target_generation,
                envelope.producer_identity, envelope.content_digest, envelope.provenance_signature,
                envelope.requirement, envelope.verification_result, envelope.validation_outcome ]
              actual = existing.values_at(
                "evidence_type", "invocation_id", "target_generation", "producer_identity", "content_digest",
                "provenance_signature", "requirement", "verification_result", "validation_outcome"
              )
              same = actual == expected && JSON.parse(existing.fetch("tool_metadata")) == envelope.tool_metadata
              raise Application::ConflictingReplay, "evidence identifier conflicts with retained content" unless same
            end

            envelope
          end
        end

        def complete(attempt_id:, at:)
          transaction do |connection|
            row = load_attempt(connection, attempt_id, lock: true)
            ensure_complete_evidence!(connection, row)
            current = restore_attempt(row)
            next current if current.state == :completed

            updated = current.complete(at:)
            persist_transition(connection, current, updated)
            updated
          end
        end

        def promote(attempt_id:, target_generation:, fencing_token:, at:, failure_injector: nil)
          transaction(isolation: "SERIALIZABLE") do |connection|
            attempt = load_attempt(connection, attempt_id, lock: true)
            target = locked_target(connection, attempt.fetch("target_identity"))
            if target.fetch("state") == "accepted" && target.fetch("current_generation") == target_generation &&
                target.fetch("current_fencing_token").to_i == fencing_token && attempt.fetch("state") == "accepted"
              accepted = connection.exec_params(
                "SELECT 1 FROM restore_control.generations WHERE target_identity = $1 COLLATE \"C\" " \
                "AND target_generation = $2 AND accepted_attempt_id = $3 AND state = 'accepted'",
                [ attempt.fetch("target_identity"), target_generation, attempt_id ]
              )
              next true if accepted.ntuples == 1
            end
            verify_generation!(target, target_generation, fencing_token)
            unless attempt.fetch("target_generation") == target_generation && attempt.fetch("fencing_token").to_i == fencing_token
              raise Application::StaleGeneration, "attempt does not own the current target generation"
            end
            raise Application::ControlFailure, "restore attempt is not completed" unless attempt.fetch("state") == "completed"
            ensure_complete_evidence!(connection, attempt)

            changed = connection.exec_params(<<~SQL, [ attempt_id, at, attempt.fetch("target_identity"), target_generation, fencing_token ])
              UPDATE restore_control.generations SET state = 'accepted', accepted_attempt_id = $1, accepted_at = $2
              WHERE target_identity = $3 COLLATE "C" AND target_generation = $4 AND fencing_token = $5
                AND state = 'quarantined'
            SQL
            raise Application::StaleGeneration, "generation is no longer promotable" unless changed.cmd_tuples == 1
            connection.exec_params(
              "UPDATE restore_control.attempts SET state = 'accepted', accepted_at = $1 WHERE attempt_id = $2",
              [ at, attempt_id ]
            )
            failure_injector&.call
            connection.exec_params(
              "UPDATE restore_control.targets SET state = 'accepted', updated_at = $1 " \
              "WHERE target_identity = $2 COLLATE \"C\" AND current_generation = $3 AND current_fencing_token = $4",
              [ at, attempt.fetch("target_identity"), target_generation, fencing_token ]
            ).tap { |result| raise Application::StaleGeneration, "target changed during promotion" unless result.cmd_tuples == 1 }
            append_transition(connection, attempt_id, "completed", "accepted", nil, at)
            true
          end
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

        def locked_target(connection, target_identity)
          connection.exec_params(
            "SELECT target_identity, current_generation::text, current_fencing_token, state " \
            "FROM restore_control.targets WHERE target_identity = $1 COLLATE \"C\" FOR UPDATE",
            [ target_identity ]
          ).first || raise(Application::StaleGeneration, "target identity is not current")
        end

        def verify_generation!(target, generation, token)
          valid = target.fetch("current_generation") == generation &&
            target.fetch("current_fencing_token").to_i == token && target.fetch("state") == "quarantined"
          raise Application::StaleGeneration, "target generation or fencing token is stale" unless valid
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

        def load_attempt_if_present(connection, attempt_id, lock: false)
          load_attempt(connection, attempt_id, lock:)
        rescue Application::ControlFailure
          nil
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

        def persist_transition(connection, current, updated)
          result = connection.exec_params(
            "UPDATE restore_control.attempts SET state = $1, completed_at = $2, failure_reason = $3 " \
            "WHERE attempt_id = $4 AND state = $5",
            [ updated.state, updated.completed_at, updated.failure_reason, current.attempt_id, current.state ]
          )
          raise Application::ControlFailure, "concurrent state transition rejected" unless result.cmd_tuples == 1
          append_transition(connection, current.attempt_id, current.state, updated.state, updated.failure_reason,
            updated.completed_at || Time.now.utc)
        end

        def append_transition(connection, attempt_id, from_state, to_state, reason, at)
          connection.exec_params(
            "INSERT INTO restore_control.transitions (attempt_id, from_state, to_state, reason, occurred_at) " \
            "VALUES ($1, $2, $3, $4, $5)", [ attempt_id, from_state, to_state, reason, at ]
          )
        end

        def verify_evidence_binding!(attempt, envelope)
          valid = attempt.fetch("invocation_id") == envelope.invocation_id &&
            attempt.fetch("target_generation") == envelope.target_generation &&
            attempt.fetch("producer_identity") == envelope.producer_identity &&
            %w[started restoring validating].include?(attempt.fetch("state"))
          raise Application::ControlFailure, "evidence is not bound to the active attempt" unless valid
        end

        def ensure_complete_evidence!(connection, attempt)
          blockers = connection.exec_params(
            "SELECT evidence_id FROM restore_control.evidence WHERE attempt_id = $1 AND requirement = 'required' " \
            "AND (verification_result <> 'verified' OR validation_outcome <> 'passed')",
            [ attempt.fetch("attempt_id") ]
          ).column_values(0)
          unless blockers.empty?
            raise Application::IncompleteEvidence, "required evidence failed: #{blockers.join(', ')}"
          end
          types = connection.exec_params(
            "SELECT evidence_type FROM restore_control.evidence " \
            "WHERE attempt_id = $1 AND requirement = 'required' AND verification_result = 'verified' " \
            "AND validation_outcome = 'passed'",
            [ attempt.fetch("attempt_id") ]
          ).column_values(0).uniq
          missing = REQUIRED_EVIDENCE - types
          raise Application::IncompleteEvidence, "missing required evidence: #{missing.join(', ')}" unless missing.empty?
        end
      end
    end
  end
end
