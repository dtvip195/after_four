require "digest"

module Platform
  module RestoreControl
    module Infrastructure
      module PostgresqlSchema
        BASE_SQL = <<~SQL.freeze
          CREATE SCHEMA IF NOT EXISTS restore_control;

          CREATE TABLE restore_control.targets (
            target_identity varchar(160) COLLATE "C" PRIMARY KEY,
            current_generation uuid NOT NULL,
            current_fencing_token bigint NOT NULL CHECK (current_fencing_token > 0),
            state varchar(16) COLLATE "C" NOT NULL CHECK (state IN ('quarantined', 'accepted')),
            updated_at timestamptz NOT NULL
          );

          CREATE TABLE restore_control.generations (
            target_identity varchar(160) COLLATE "C" NOT NULL,
            target_generation uuid NOT NULL,
            fencing_token bigint NOT NULL CHECK (fencing_token > 0),
            state varchar(16) COLLATE "C" NOT NULL CHECK (state IN ('quarantined', 'accepted', 'superseded')),
            producer_identity varchar(160) COLLATE "C" NOT NULL,
            target_attestation jsonb NOT NULL CHECK (jsonb_typeof(target_attestation) = 'object'),
            accepted_attempt_id uuid,
            created_at timestamptz NOT NULL,
            accepted_at timestamptz,
            PRIMARY KEY (target_identity, target_generation),
            UNIQUE (target_identity, fencing_token),
            CHECK (target_attestation ->> 'version' = 'after-four.restore-target.v1'),
            CHECK (target_attestation ->> 'target_identity' = target_identity),
            CHECK (target_attestation ->> 'target_generation' = target_generation::text),
            CHECK ((state = 'accepted') = (accepted_attempt_id IS NOT NULL AND accepted_at IS NOT NULL))
          );

          CREATE TABLE restore_control.attempts (
            attempt_id uuid PRIMARY KEY,
            invocation_id uuid NOT NULL UNIQUE,
            target_identity varchar(160) COLLATE "C" NOT NULL,
            target_generation uuid NOT NULL,
            fencing_token bigint NOT NULL CHECK (fencing_token > 0),
            restore_class varchar(32) COLLATE "C" NOT NULL CHECK (
              restore_class IN ('structure_sql', 'logical_existing', 'logical_create', 'physical')
            ),
            producer_identity varchar(160) COLLATE "C" NOT NULL,
            source_digest char(64) COLLATE "C" NOT NULL CHECK (source_digest ~ '^[0-9a-f]{64}$'),
            source_artifact jsonb NOT NULL CHECK (jsonb_typeof(source_artifact) = 'object'),
            target_attestation jsonb NOT NULL CHECK (jsonb_typeof(target_attestation) = 'object'),
            evidence_manifest_id uuid NOT NULL UNIQUE,
            state varchar(16) COLLATE "C" NOT NULL CHECK (
              state IN ('started', 'restoring', 'validating', 'completed', 'rejected', 'accepted')
            ),
            failure_reason varchar(500),
            started_at timestamptz NOT NULL,
            completed_at timestamptz,
            accepted_at timestamptz,
            UNIQUE (target_identity, target_generation),
            FOREIGN KEY (target_identity, target_generation)
              REFERENCES restore_control.generations(target_identity, target_generation) ON DELETE RESTRICT,
            CHECK (source_artifact ->> 'version' = 'after-four.restore-source.v1'),
            CHECK (source_digest = source_artifact ->> 'content_digest'),
            CHECK (target_attestation ->> 'version' = 'after-four.restore-target.v1'),
            CHECK (target_attestation ->> 'target_identity' = target_identity),
            CHECK (target_attestation ->> 'target_generation' = target_generation::text),
            CHECK ((state IN ('completed', 'rejected', 'accepted')) = (completed_at IS NOT NULL)),
            CHECK ((state = 'accepted') = (accepted_at IS NOT NULL))
          );

          ALTER TABLE restore_control.generations
            ADD CONSTRAINT restore_control_generations_accepted_attempt_fk
            FOREIGN KEY (accepted_attempt_id) REFERENCES restore_control.attempts(attempt_id) ON DELETE RESTRICT;

          CREATE TABLE restore_control.evidence (
            attempt_id uuid NOT NULL REFERENCES restore_control.attempts(attempt_id) ON DELETE RESTRICT,
            evidence_id varchar(160) COLLATE "C" NOT NULL,
            evidence_type varchar(120) COLLATE "C" NOT NULL,
            invocation_id uuid NOT NULL,
            target_generation uuid NOT NULL,
            producer_identity varchar(160) COLLATE "C" NOT NULL,
            collected_at timestamptz NOT NULL,
            content_digest char(64) COLLATE "C" NOT NULL CHECK (content_digest ~ '^[0-9a-f]{64}$'),
            provenance_signature char(64) COLLATE "C" NOT NULL CHECK (provenance_signature ~ '^[0-9a-f]{64}$'),
            requirement varchar(16) COLLATE "C" NOT NULL CHECK (requirement IN ('required', 'optional', 'rejected')),
            verification_result varchar(24) COLLATE "C" NOT NULL CHECK (
              verification_result IN ('verified', 'failed_provenance')
            ),
            validation_outcome varchar(16) COLLATE "C" NOT NULL CHECK (validation_outcome IN ('passed', 'failed')),
            tool_metadata jsonb NOT NULL CHECK (jsonb_typeof(tool_metadata) = 'object'),
            PRIMARY KEY (attempt_id, evidence_id)
          );

          CREATE TABLE restore_control.transitions (
            sequence bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            attempt_id uuid NOT NULL REFERENCES restore_control.attempts(attempt_id) ON DELETE RESTRICT,
            from_state varchar(16) COLLATE "C",
            to_state varchar(16) COLLATE "C" NOT NULL,
            reason varchar(500),
            occurred_at timestamptz NOT NULL
          );

          -- AFTER_FOUR_RESTORE_OPERATION_FUNCTIONS_BEGIN
          CREATE OR REPLACE FUNCTION restore_control.create_generation(
            p_target_identity varchar,
            p_target_generation uuid,
            p_producer_identity varchar,
            p_target_attestation jsonb,
            p_created_at timestamptz
          ) RETURNS bigint
          LANGUAGE plpgsql SECURITY DEFINER
          SET search_path TO pg_catalog, pg_temp AS $function$
          DECLARE
            retained_generation uuid;
            retained_fencing_token bigint;
            retained_producer_identity varchar;
            retained_target_attestation jsonb;
            next_fencing_token bigint;
          BEGIN
            SELECT target.current_generation, target.current_fencing_token
              INTO retained_generation, retained_fencing_token
              FROM restore_control.targets AS target
             WHERE target.target_identity = p_target_identity COLLATE "C"
             FOR UPDATE;

            IF FOUND AND retained_generation = p_target_generation THEN
              SELECT generation.producer_identity, generation.target_attestation
                INTO retained_producer_identity, retained_target_attestation
                FROM restore_control.generations AS generation
               WHERE generation.target_identity = p_target_identity COLLATE "C"
                 AND generation.target_generation = p_target_generation;
              IF retained_producer_identity = p_producer_identity
                 AND retained_target_attestation = p_target_attestation THEN
                RETURN retained_fencing_token;
              END IF;
              RAISE EXCEPTION 'generation identity conflicts with prior use' USING ERRCODE = '23505';
            END IF;

            next_fencing_token := CASE WHEN FOUND THEN retained_fencing_token + 1 ELSE 1 END;
            IF retained_generation IS NOT NULL THEN
              UPDATE restore_control.generations
                 SET state = 'superseded'
               WHERE target_identity = p_target_identity COLLATE "C"
                 AND target_generation = retained_generation
                 AND state = 'quarantined';
            END IF;

            INSERT INTO restore_control.generations (
              target_identity, target_generation, fencing_token, state, producer_identity,
              target_attestation, created_at
            ) VALUES (
              p_target_identity, p_target_generation, next_fencing_token, 'quarantined',
              p_producer_identity, p_target_attestation, p_created_at
            );
            INSERT INTO restore_control.targets (
              target_identity, current_generation, current_fencing_token, state, updated_at
            ) VALUES (
              p_target_identity, p_target_generation, next_fencing_token, 'quarantined', p_created_at
            ) ON CONFLICT (target_identity) DO UPDATE SET
              current_generation = EXCLUDED.current_generation,
              current_fencing_token = EXCLUDED.current_fencing_token,
              state = 'quarantined',
              updated_at = EXCLUDED.updated_at;
            RETURN next_fencing_token;
          END;
          $function$;

          CREATE OR REPLACE FUNCTION restore_control.start_attempt(
            p_attempt_id uuid,
            p_invocation_id uuid,
            p_target_identity varchar,
            p_target_generation uuid,
            p_fencing_token bigint,
            p_restore_class varchar,
            p_producer_identity varchar,
            p_source_digest varchar,
            p_source_artifact jsonb,
            p_target_attestation jsonb,
            p_evidence_manifest_id uuid,
            p_started_at timestamptz
          ) RETURNS void
          LANGUAGE plpgsql SECURITY DEFINER
          SET search_path TO pg_catalog, pg_temp AS $function$
          DECLARE
            retained_attempt restore_control.attempts%ROWTYPE;
            retained_target restore_control.targets%ROWTYPE;
          BEGIN
            SELECT * INTO retained_attempt
              FROM restore_control.attempts
             WHERE attempt_id = p_attempt_id
             FOR UPDATE;
            IF FOUND THEN
              IF ROW(
                retained_attempt.invocation_id, retained_attempt.target_identity,
                retained_attempt.target_generation, retained_attempt.fencing_token,
                retained_attempt.restore_class, retained_attempt.producer_identity,
                retained_attempt.source_digest, retained_attempt.source_artifact,
                retained_attempt.target_attestation, retained_attempt.evidence_manifest_id
              ) IS DISTINCT FROM ROW(
                p_invocation_id, p_target_identity, p_target_generation, p_fencing_token,
                p_restore_class, p_producer_identity, p_source_digest, p_source_artifact,
                p_target_attestation, p_evidence_manifest_id
              ) THEN
                RAISE EXCEPTION 'restore attempt identity conflicts with prior use' USING ERRCODE = '23505';
              END IF;
              RETURN;
            END IF;

            SELECT * INTO retained_target
              FROM restore_control.targets
             WHERE target_identity = p_target_identity COLLATE "C"
             FOR UPDATE;
            IF NOT FOUND
               OR retained_target.current_generation <> p_target_generation
               OR retained_target.current_fencing_token <> p_fencing_token
               OR retained_target.state <> 'quarantined' THEN
              RAISE EXCEPTION 'target generation or fencing token is stale' USING ERRCODE = '23514';
            END IF;

            INSERT INTO restore_control.attempts (
              attempt_id, invocation_id, target_identity, target_generation, fencing_token, restore_class,
              producer_identity, source_digest, source_artifact, target_attestation,
              evidence_manifest_id, state, started_at
            ) VALUES (
              p_attempt_id, p_invocation_id, p_target_identity, p_target_generation, p_fencing_token,
              p_restore_class, p_producer_identity, p_source_digest, p_source_artifact,
              p_target_attestation, p_evidence_manifest_id, 'started', p_started_at
            );
            INSERT INTO restore_control.transitions (attempt_id, from_state, to_state, reason, occurred_at)
            VALUES (p_attempt_id, NULL, 'started', NULL, p_started_at);
          END;
          $function$;

          CREATE OR REPLACE FUNCTION restore_control.transition_attempt(
            p_attempt_id uuid,
            p_operation varchar,
            p_occurred_at timestamptz,
            p_reason varchar
          ) RETURNS void
          LANGUAGE plpgsql SECURITY DEFINER
          SET search_path TO pg_catalog, pg_temp AS $function$
          DECLARE
            retained_attempt restore_control.attempts%ROWTYPE;
            target_state varchar;
            target_completed_at timestamptz;
            target_reason varchar;
          BEGIN
            SELECT * INTO retained_attempt
              FROM restore_control.attempts
             WHERE attempt_id = p_attempt_id
             FOR UPDATE;
            IF NOT FOUND THEN
              RAISE EXCEPTION 'restore attempt does not exist' USING ERRCODE = '23514';
            END IF;

            target_state := CASE p_operation
              WHEN 'begin_restore' THEN 'restoring'
              WHEN 'begin_validation' THEN 'validating'
              WHEN 'reject' THEN 'rejected'
              ELSE NULL
            END;
            IF target_state IS NULL THEN
              RAISE EXCEPTION 'unsupported restore transition operation' USING ERRCODE = '23514';
            END IF;
            IF retained_attempt.state = target_state THEN
              IF p_operation = 'reject' AND retained_attempt.failure_reason IS DISTINCT FROM p_reason THEN
                RAISE EXCEPTION 'rejection replay conflicts with retained reason' USING ERRCODE = '23505';
              END IF;
              RETURN;
            END IF;

            target_completed_at := CASE WHEN p_operation = 'reject' THEN p_occurred_at ELSE NULL END;
            target_reason := CASE WHEN p_operation = 'reject' THEN p_reason ELSE NULL END;
            UPDATE restore_control.attempts
               SET state = target_state,
                   completed_at = target_completed_at,
                   failure_reason = target_reason
             WHERE attempt_id = p_attempt_id
               AND state = retained_attempt.state;
            IF NOT FOUND THEN
              RAISE EXCEPTION 'concurrent state transition rejected' USING ERRCODE = '40001';
            END IF;
            INSERT INTO restore_control.transitions (attempt_id, from_state, to_state, reason, occurred_at)
            VALUES (p_attempt_id, retained_attempt.state, target_state, target_reason, p_occurred_at);
          END;
          $function$;

          CREATE OR REPLACE FUNCTION restore_control.record_evidence(
            p_attempt_id uuid,
            p_evidence_id varchar,
            p_evidence_type varchar,
            p_invocation_id uuid,
            p_target_generation uuid,
            p_producer_identity varchar,
            p_collected_at timestamptz,
            p_content_digest varchar,
            p_provenance_signature varchar,
            p_requirement varchar,
            p_verification_result varchar,
            p_validation_outcome varchar,
            p_tool_metadata jsonb
          ) RETURNS void
          LANGUAGE plpgsql SECURITY DEFINER
          SET search_path TO pg_catalog, pg_temp AS $function$
          DECLARE
            retained_attempt restore_control.attempts%ROWTYPE;
            retained_evidence restore_control.evidence%ROWTYPE;
          BEGIN
            SELECT * INTO retained_attempt
              FROM restore_control.attempts
             WHERE attempt_id = p_attempt_id
             FOR UPDATE;
            IF NOT FOUND
               OR retained_attempt.invocation_id <> p_invocation_id
               OR retained_attempt.target_generation <> p_target_generation
               OR retained_attempt.producer_identity <> p_producer_identity
               OR retained_attempt.state NOT IN ('started', 'restoring', 'validating') THEN
              RAISE EXCEPTION 'evidence is not bound to the active attempt' USING ERRCODE = '23514';
            END IF;

            INSERT INTO restore_control.evidence (
              attempt_id, evidence_id, evidence_type, invocation_id, target_generation, producer_identity,
              collected_at, content_digest, provenance_signature, requirement, verification_result,
              validation_outcome, tool_metadata
            ) VALUES (
              p_attempt_id, p_evidence_id, p_evidence_type, p_invocation_id, p_target_generation,
              p_producer_identity, p_collected_at, p_content_digest, p_provenance_signature,
              p_requirement, p_verification_result, p_validation_outcome, p_tool_metadata
            ) ON CONFLICT (attempt_id, evidence_id) DO NOTHING;
            IF FOUND THEN
              RETURN;
            END IF;

            SELECT * INTO retained_evidence
              FROM restore_control.evidence
             WHERE attempt_id = p_attempt_id
               AND evidence_id = p_evidence_id COLLATE "C";
            IF ROW(
              retained_evidence.evidence_type, retained_evidence.invocation_id,
              retained_evidence.target_generation, retained_evidence.producer_identity,
              retained_evidence.collected_at, retained_evidence.content_digest,
              retained_evidence.provenance_signature, retained_evidence.requirement,
              retained_evidence.verification_result, retained_evidence.validation_outcome,
              retained_evidence.tool_metadata
            ) IS DISTINCT FROM ROW(
              p_evidence_type, p_invocation_id, p_target_generation, p_producer_identity,
              p_collected_at, p_content_digest, p_provenance_signature, p_requirement,
              p_verification_result, p_validation_outcome, p_tool_metadata
            ) THEN
              RAISE EXCEPTION 'evidence identifier conflicts with retained content' USING ERRCODE = '23505';
            END IF;
          END;
          $function$;

          CREATE OR REPLACE FUNCTION restore_control.assert_complete_evidence(p_attempt_id uuid)
          RETURNS void
          LANGUAGE plpgsql
          SET search_path TO pg_catalog, pg_temp AS $function$
          DECLARE
            verified_types varchar[];
          BEGIN
            IF EXISTS (
              SELECT 1
                FROM restore_control.evidence
               WHERE attempt_id = p_attempt_id
                 AND requirement = 'required'
                 AND (verification_result <> 'verified' OR validation_outcome <> 'passed')
            ) THEN
              RAISE EXCEPTION 'required evidence failed' USING ERRCODE = '23514';
            END IF;
            SELECT COALESCE(array_agg(DISTINCT evidence_type), ARRAY[]::varchar[])
              INTO verified_types
              FROM restore_control.evidence
             WHERE attempt_id = p_attempt_id
               AND requirement = 'required'
               AND verification_result = 'verified'
               AND validation_outcome = 'passed';
            IF NOT verified_types @> ARRAY[
              'target_preflight', 'restore_execution', 'target_postflight', 'inventory_reconciliation'
            ]::varchar[] THEN
              RAISE EXCEPTION 'missing required restore evidence' USING ERRCODE = '23514';
            END IF;
          END;
          $function$;

          CREATE OR REPLACE FUNCTION restore_control.complete_attempt(
            p_attempt_id uuid,
            p_completed_at timestamptz
          ) RETURNS void
          LANGUAGE plpgsql SECURITY DEFINER
          SET search_path TO pg_catalog, pg_temp AS $function$
          DECLARE
            retained_state varchar;
          BEGIN
            SELECT state INTO retained_state
              FROM restore_control.attempts
             WHERE attempt_id = p_attempt_id
             FOR UPDATE;
            IF NOT FOUND THEN
              RAISE EXCEPTION 'restore attempt does not exist' USING ERRCODE = '23514';
            END IF;
            IF retained_state = 'completed' THEN
              RETURN;
            END IF;
            PERFORM restore_control.assert_complete_evidence(p_attempt_id);
            UPDATE restore_control.attempts
               SET state = 'completed', completed_at = p_completed_at, failure_reason = NULL
             WHERE attempt_id = p_attempt_id
               AND state = retained_state;
            INSERT INTO restore_control.transitions (attempt_id, from_state, to_state, reason, occurred_at)
            VALUES (p_attempt_id, retained_state, 'completed', NULL, p_completed_at);
          END;
          $function$;

          CREATE OR REPLACE FUNCTION restore_control.promote_attempt(
            p_attempt_id uuid,
            p_target_generation uuid,
            p_fencing_token bigint,
            p_accepted_at timestamptz
          ) RETURNS boolean
          LANGUAGE plpgsql SECURITY DEFINER
          SET search_path TO pg_catalog, pg_temp AS $function$
          DECLARE
            retained_attempt restore_control.attempts%ROWTYPE;
            retained_target restore_control.targets%ROWTYPE;
          BEGIN
            SELECT * INTO retained_attempt
              FROM restore_control.attempts
             WHERE attempt_id = p_attempt_id
             FOR UPDATE;
            IF NOT FOUND THEN
              RAISE EXCEPTION 'restore attempt does not exist' USING ERRCODE = '23514';
            END IF;
            SELECT * INTO retained_target
              FROM restore_control.targets
             WHERE target_identity = retained_attempt.target_identity COLLATE "C"
             FOR UPDATE;

            IF retained_target.state = 'accepted'
               AND retained_target.current_generation = p_target_generation
               AND retained_target.current_fencing_token = p_fencing_token
               AND retained_attempt.state = 'accepted'
               AND EXISTS (
                 SELECT 1 FROM restore_control.generations AS generation
                  WHERE generation.target_identity = retained_attempt.target_identity COLLATE "C"
                    AND generation.target_generation = p_target_generation
                    AND generation.accepted_attempt_id = p_attempt_id
                    AND generation.state = 'accepted'
               ) THEN
              RETURN true;
            END IF;
            IF retained_target.current_generation <> p_target_generation
               OR retained_target.current_fencing_token <> p_fencing_token
               OR retained_target.state <> 'quarantined'
               OR retained_attempt.target_generation <> p_target_generation
               OR retained_attempt.fencing_token <> p_fencing_token THEN
              RAISE EXCEPTION 'target generation or fencing token is stale' USING ERRCODE = '23514';
            END IF;
            IF retained_attempt.state <> 'completed' THEN
              RAISE EXCEPTION 'restore attempt is not completed' USING ERRCODE = '23514';
            END IF;
            PERFORM restore_control.assert_complete_evidence(p_attempt_id);

            UPDATE restore_control.generations
               SET state = 'accepted', accepted_attempt_id = p_attempt_id, accepted_at = p_accepted_at
             WHERE target_identity = retained_attempt.target_identity COLLATE "C"
               AND target_generation = p_target_generation
               AND fencing_token = p_fencing_token
               AND state = 'quarantined';
            IF NOT FOUND THEN
              RAISE EXCEPTION 'generation is no longer promotable' USING ERRCODE = '23514';
            END IF;
            UPDATE restore_control.attempts
               SET state = 'accepted', accepted_at = p_accepted_at
             WHERE attempt_id = p_attempt_id
               AND state = 'completed';
            UPDATE restore_control.targets
               SET state = 'accepted', updated_at = p_accepted_at
             WHERE target_identity = retained_attempt.target_identity COLLATE "C"
               AND current_generation = p_target_generation
               AND current_fencing_token = p_fencing_token
               AND state = 'quarantined';
            IF NOT FOUND THEN
              RAISE EXCEPTION 'target changed during promotion' USING ERRCODE = '23514';
            END IF;
            INSERT INTO restore_control.transitions (attempt_id, from_state, to_state, reason, occurred_at)
            VALUES (p_attempt_id, 'completed', 'accepted', NULL, p_accepted_at);
            RETURN true;
          END;
          $function$;

          -- AFTER_FOUR_RESTORE_OPERATION_FUNCTIONS_END
          CREATE FUNCTION restore_control.enforce_attempt_transition()
          RETURNS trigger LANGUAGE plpgsql SET search_path TO pg_catalog, pg_temp AS $function$
          BEGIN
            IF ROW(NEW.attempt_id, NEW.invocation_id, NEW.target_identity, NEW.target_generation,
                   NEW.fencing_token, NEW.restore_class, NEW.producer_identity, NEW.source_digest,
                   NEW.source_artifact, NEW.target_attestation, NEW.evidence_manifest_id, NEW.started_at)
               IS DISTINCT FROM
               ROW(OLD.attempt_id, OLD.invocation_id, OLD.target_identity, OLD.target_generation,
                   OLD.fencing_token, OLD.restore_class, OLD.producer_identity, OLD.source_digest,
                   OLD.source_artifact, OLD.target_attestation, OLD.evidence_manifest_id, OLD.started_at) THEN
              RAISE EXCEPTION 'restore attempt identity is immutable' USING ERRCODE = '23514';
            END IF;
            IF NOT (
              (OLD.state = 'started' AND NEW.state IN ('restoring', 'rejected')) OR
              (OLD.state = 'restoring' AND NEW.state IN ('validating', 'rejected')) OR
              (OLD.state = 'validating' AND NEW.state IN ('completed', 'rejected')) OR
              (OLD.state = 'completed' AND NEW.state IN ('accepted', 'rejected'))
            ) THEN
              RAISE EXCEPTION 'invalid restore attempt transition' USING ERRCODE = '23514';
            END IF;
            RETURN NEW;
          END;
          $function$;

          CREATE TRIGGER restore_control_attempt_transition
            BEFORE UPDATE ON restore_control.attempts
            FOR EACH ROW EXECUTE FUNCTION restore_control.enforce_attempt_transition();

          CREATE FUNCTION restore_control.enforce_generation_transition()
          RETURNS trigger LANGUAGE plpgsql SET search_path TO pg_catalog, pg_temp AS $function$
          BEGIN
            IF ROW(NEW.target_identity, NEW.target_generation, NEW.fencing_token,
                   NEW.producer_identity, NEW.target_attestation, NEW.created_at)
               IS DISTINCT FROM
               ROW(OLD.target_identity, OLD.target_generation, OLD.fencing_token,
                   OLD.producer_identity, OLD.target_attestation, OLD.created_at) THEN
              RAISE EXCEPTION 'restore generation identity is immutable' USING ERRCODE = '23514';
            END IF;
            IF OLD.state <> 'quarantined' OR NEW.state NOT IN ('accepted', 'superseded') THEN
              RAISE EXCEPTION 'invalid restore generation transition' USING ERRCODE = '23514';
            END IF;
            RETURN NEW;
          END;
          $function$;

          CREATE TRIGGER restore_control_generation_transition
            BEFORE UPDATE ON restore_control.generations
            FOR EACH ROW EXECUTE FUNCTION restore_control.enforce_generation_transition();

          CREATE FUNCTION restore_control.enforce_target_transition()
          RETURNS trigger LANGUAGE plpgsql SET search_path TO pg_catalog, pg_temp AS $function$
          BEGIN
            IF NEW.target_identity IS DISTINCT FROM OLD.target_identity THEN
              RAISE EXCEPTION 'restore target identity is immutable' USING ERRCODE = '23514';
            END IF;
            IF NEW.current_generation = OLD.current_generation
               AND NEW.current_fencing_token = OLD.current_fencing_token
               AND OLD.state = 'quarantined' AND NEW.state = 'accepted' THEN
              IF NOT EXISTS (
                SELECT 1 FROM restore_control.generations AS generation
                 WHERE generation.target_identity = NEW.target_identity COLLATE "C"
                   AND generation.target_generation = NEW.current_generation
                   AND generation.fencing_token = NEW.current_fencing_token
                   AND generation.state = 'accepted'
                   AND generation.accepted_attempt_id IS NOT NULL
              ) THEN
                RAISE EXCEPTION 'restore target acceptance lacks an accepted generation' USING ERRCODE = '23514';
              END IF;
              RETURN NEW;
            END IF;
            IF NEW.current_generation IS DISTINCT FROM OLD.current_generation
               AND NEW.current_fencing_token = OLD.current_fencing_token + 1
               AND NEW.state = 'quarantined' THEN
              IF NOT EXISTS (
                SELECT 1 FROM restore_control.generations AS generation
                 WHERE generation.target_identity = NEW.target_identity COLLATE "C"
                   AND generation.target_generation = NEW.current_generation
                   AND generation.fencing_token = NEW.current_fencing_token
                   AND generation.state = 'quarantined'
              ) THEN
                RAISE EXCEPTION 'restore target replacement lacks a quarantined generation' USING ERRCODE = '23514';
              END IF;
              RETURN NEW;
            END IF;
            RAISE EXCEPTION 'invalid restore target transition' USING ERRCODE = '23514';
          END;
          $function$;

          CREATE TRIGGER restore_control_target_transition
            BEFORE UPDATE ON restore_control.targets
            FOR EACH ROW EXECUTE FUNCTION restore_control.enforce_target_transition();

          CREATE FUNCTION restore_control.reject_mutation()
          RETURNS trigger LANGUAGE plpgsql SET search_path TO pg_catalog, pg_temp AS $function$
          BEGIN
            RAISE EXCEPTION 'restore control evidence is append-only' USING ERRCODE = '23514';
          END;
          $function$;

          CREATE TRIGGER restore_control_evidence_append_only
            BEFORE UPDATE OR DELETE ON restore_control.evidence
            FOR EACH ROW EXECUTE FUNCTION restore_control.reject_mutation();
          CREATE TRIGGER restore_control_evidence_no_truncate
            BEFORE TRUNCATE ON restore_control.evidence
            FOR EACH STATEMENT EXECUTE FUNCTION restore_control.reject_mutation();
          CREATE TRIGGER restore_control_transitions_append_only
            BEFORE UPDATE OR DELETE ON restore_control.transitions
            FOR EACH ROW EXECUTE FUNCTION restore_control.reject_mutation();
          CREATE TRIGGER restore_control_transitions_no_truncate
            BEFORE TRUNCATE ON restore_control.transitions
            FOR EACH STATEMENT EXECUTE FUNCTION restore_control.reject_mutation();
          CREATE TRIGGER restore_control_targets_no_delete
            BEFORE DELETE ON restore_control.targets
            FOR EACH ROW EXECUTE FUNCTION restore_control.reject_mutation();
          CREATE TRIGGER restore_control_targets_no_truncate
            BEFORE TRUNCATE ON restore_control.targets
            FOR EACH STATEMENT EXECUTE FUNCTION restore_control.reject_mutation();
          CREATE TRIGGER restore_control_generations_no_delete
            BEFORE DELETE ON restore_control.generations
            FOR EACH ROW EXECUTE FUNCTION restore_control.reject_mutation();
          CREATE TRIGGER restore_control_generations_no_truncate
            BEFORE TRUNCATE ON restore_control.generations
            FOR EACH STATEMENT EXECUTE FUNCTION restore_control.reject_mutation();
          CREATE TRIGGER restore_control_attempts_no_delete
            BEFORE DELETE ON restore_control.attempts
            FOR EACH ROW EXECUTE FUNCTION restore_control.reject_mutation();
          CREATE TRIGGER restore_control_attempts_no_truncate
            BEFORE TRUNCATE ON restore_control.attempts
            FOR EACH STATEMENT EXECUTE FUNCTION restore_control.reject_mutation();
        SQL

        SCHEMA_VERSION = 2
        REQUIRED_RELATION_MANIFEST = [
          %w[attempts r],
          %w[attempts_evidence_manifest_id_key i],
          %w[attempts_invocation_id_key i],
          %w[attempts_pkey i],
          %w[attempts_target_identity_target_generation_key i],
          %w[evidence r],
          %w[evidence_pkey i],
          %w[generations r],
          %w[generations_pkey i],
          %w[generations_target_identity_fencing_token_key i],
          %w[targets r],
          %w[targets_pkey i],
          %w[transitions r],
          %w[transitions_pkey i],
          %w[transitions_sequence_seq S]
        ].freeze
        REQUIRED_TYPE_MANIFEST = [
          %w[_attempts b A false],
          %w[_evidence b A false],
          %w[_generations b A false],
          %w[_targets b A false],
          %w[_transitions b A false],
          %w[attempts c C true],
          %w[evidence c C true],
          %w[generations c C true],
          %w[targets c C true],
          %w[transitions c C true]
        ].freeze
        REQUIRED_RELATION_STRUCTURE_COUNT = 15
        REQUIRED_RELATION_STRUCTURE_SHA256 = "458d72d9bb645b82369c0a98df9e8290247888e159843fbc64d2932d5175cc42".freeze
        REQUIRED_COLUMN_COUNT = 65
        REQUIRED_COLUMN_MANIFEST_SHA256 = "bbbcf840e3e6ac3c47ce028aa85c292c47b1d2fb56dc0a787ccef33faa3f2d09".freeze
        REQUIRED_TYPE_STRUCTURE_COUNT = 10
        REQUIRED_TYPE_STRUCTURE_SHA256 = "fc34b395eab83057d4c98720b5a6f1d3496976d95d8aaa45ef4949a14b9ea596".freeze
        REQUIRED_TRIGGER_MANIFEST = [
          %w[restore_control_attempt_transition attempts restore_control.enforce_attempt_transition 19 O],
          %w[restore_control_attempts_no_delete attempts restore_control.reject_mutation 11 O],
          %w[restore_control_attempts_no_truncate attempts restore_control.reject_mutation 34 O],
          %w[restore_control_evidence_append_only evidence restore_control.reject_mutation 27 O],
          %w[restore_control_evidence_no_truncate evidence restore_control.reject_mutation 34 O],
          %w[restore_control_generation_transition generations restore_control.enforce_generation_transition 19 O],
          %w[restore_control_generations_no_delete generations restore_control.reject_mutation 11 O],
          %w[restore_control_generations_no_truncate generations restore_control.reject_mutation 34 O],
          %w[restore_control_target_transition targets restore_control.enforce_target_transition 19 O],
          %w[restore_control_targets_no_delete targets restore_control.reject_mutation 11 O],
          %w[restore_control_targets_no_truncate targets restore_control.reject_mutation 34 O],
          %w[restore_control_transitions_append_only transitions restore_control.reject_mutation 27 O],
          %w[restore_control_transitions_no_truncate transitions restore_control.reject_mutation 34 O]
        ].sort.freeze
        REQUIRED_CONSTRAINT_COUNT = 83
        REQUIRED_CONSTRAINT_MANIFEST_SHA256 = "5e060e4cfe925b3f7102bc70001adf13a08c41d85e67ed97fdd67f688b5436d6".freeze
        REQUIRED_FUNCTION_COUNT = 12
        REQUIRED_FUNCTION_MANIFEST_SHA256 = "45385c4f0ca4b097d44122f1a78c6db0be54e4c05809fa7af41970c9757e8219".freeze
        LEGACY_FUNCTION_COUNT = 4
        LEGACY_FUNCTION_MANIFEST_SHA256 = "af1f3c2e3dfe6a958fb8254730973cd972ad39141748a41a76af20b38e87d4f5".freeze
        OPERATION_FUNCTIONS_BEGIN = "-- AFTER_FOUR_RESTORE_OPERATION_FUNCTIONS_BEGIN".freeze
        OPERATION_FUNCTIONS_END = "-- AFTER_FOUR_RESTORE_OPERATION_FUNCTIONS_END".freeze
        OPERATION_FUNCTIONS_SQL = BASE_SQL
          .split("#{OPERATION_FUNCTIONS_BEGIN}\n", 2).fetch(1)
          .split(OPERATION_FUNCTIONS_END, 2).fetch(0).strip.freeze
        raise "restore operation function SQL extraction is empty" if OPERATION_FUNCTIONS_SQL.empty?
        VERSION_FUNCTION_SQL = <<~SQL.freeze
          CREATE OR REPLACE FUNCTION restore_control.schema_version()
          RETURNS integer
          LANGUAGE sql
          IMMUTABLE
          SET search_path TO pg_catalog, pg_temp
          AS 'SELECT #{SCHEMA_VERSION}';
        SQL
        LOCKDOWN_SQL = <<~SQL.freeze
          REVOKE ALL ON SCHEMA restore_control FROM PUBLIC;
          REVOKE ALL ON ALL FUNCTIONS IN SCHEMA restore_control FROM PUBLIC;
        SQL
        SQL = [ BASE_SQL, VERSION_FUNCTION_SQL, LOCKDOWN_SQL ].join("\n").freeze
        UPGRADE_SQL = [ OPERATION_FUNCTIONS_SQL, VERSION_FUNCTION_SQL, LOCKDOWN_SQL ].join("\n").freeze

        class SchemaOwnershipError < StandardError; end
        class SchemaVersionError < StandardError; end

        module_function

        def apply!(connection:, expected_owner:)
          existing = schema_exists?(connection)
          verify_existing_schema!(connection, expected_owner:) if existing
          version_function_present = existing && schema_version_function_exists?(connection)
          if version_function_present
            verify_function_manifest!(connection)
            version = SCHEMA_VERSION
          elsif existing
            verify_legacy_function_manifest!(connection)
            version = 1
          end

          connection.exec("BEGIN")
          connection.exec(existing ? UPGRADE_SQL : SQL)
          verify!(connection:, expected_owner:)
          connection.exec("COMMIT")
          return :installed unless existing
          return :upgraded if version.to_i < SCHEMA_VERSION

          :current
        rescue StandardError
          connection.exec("ROLLBACK") if connection.transaction_status != PG::PQTRANS_IDLE
          raise
        end

        def verify!(connection:, expected_owner:)
          raise SchemaVersionError, "restore_control schema is missing" unless schema_exists?(connection)

          verify_existing_schema!(connection, expected_owner:)
          verify_function_manifest!(connection)
          true
        end

        def schema_exists?(connection)
          connection.exec("SELECT to_regnamespace('restore_control') IS NOT NULL").getvalue(0, 0) == "t"
        end

        def schema_version_function_exists?(connection)
          connection.exec(
            "SELECT to_regprocedure('restore_control.schema_version()') IS NOT NULL"
          ).getvalue(0, 0) == "t"
        end

        def verify_existing_schema!(connection, expected_owner:)
          schema_owner = connection.exec(<<~SQL).getvalue(0, 0)
            SELECT owners.rolname
            FROM pg_namespace AS schemas
            JOIN pg_roles AS owners ON owners.oid = schemas.nspowner
            WHERE schemas.nspname = 'restore_control'
          SQL
          unless schema_owner == expected_owner
            raise SchemaOwnershipError,
              "restore_control schema owner #{schema_owner.inspect} does not match #{expected_owner.inspect}"
          end

          relation_rows = connection.exec(<<~SQL).to_a
            SELECT relations.relname, relations.relkind::text, owners.rolname
            FROM pg_class AS relations
            JOIN pg_roles AS owners ON owners.oid = relations.relowner
            WHERE relations.relnamespace = 'restore_control'::regnamespace
            ORDER BY relations.relname
          SQL
          relation_manifest = relation_rows.map { |row| row.values_at("relname", "relkind") }
          unless relation_manifest == REQUIRED_RELATION_MANIFEST
            raise SchemaVersionError, "restore_control relation manifest differs"
          end
          verify_owned_rows!(relation_rows, expected_owner:, object_type: "relation")
          verify_relation_structure_manifest!(connection)
          verify_column_manifest!(connection)

          verify_type_manifest!(connection, expected_owner:)

          function_rows = connection.exec(<<~SQL).to_a
            SELECT functions.proname, owners.rolname
            FROM pg_proc AS functions
            JOIN pg_roles AS owners ON owners.oid = functions.proowner
            WHERE functions.pronamespace = 'restore_control'::regnamespace
          SQL
          verify_owned_rows!(function_rows, expected_owner:, object_type: "function")
          verify_trigger_manifest!(connection)
          verify_constraint_manifest!(connection)
        end

        def verify_trigger_manifest!(connection)
          actual = connection.exec(<<~SQL).map do |row|
            SELECT triggers.tgname AS trigger_name,
                   relations.relname AS relation_name,
                   function_schemas.nspname || '.' || functions.proname AS function_name,
                   triggers.tgtype::integer::text AS trigger_type,
                   triggers.tgenabled::text AS enabled
            FROM pg_trigger AS triggers
            JOIN pg_class AS relations ON relations.oid = triggers.tgrelid
            JOIN pg_namespace AS relation_schemas ON relation_schemas.oid = relations.relnamespace
            JOIN pg_proc AS functions ON functions.oid = triggers.tgfoid
            JOIN pg_namespace AS function_schemas ON function_schemas.oid = functions.pronamespace
            WHERE relation_schemas.nspname = 'restore_control'
              AND NOT triggers.tgisinternal
            ORDER BY triggers.tgname
          SQL
            row.values_at("trigger_name", "relation_name", "function_name", "trigger_type", "enabled")
          end
          return if actual == REQUIRED_TRIGGER_MANIFEST

          raise SchemaVersionError, "restore_control trigger manifest differs"
        end

        def verify_relation_structure_manifest!(connection)
          rows = connection.exec(<<~SQL).to_a
            SELECT classes.relname, classes.relkind::text, classes.relpersistence::text,
                   classes.relrowsecurity::text, classes.relforcerowsecurity::text,
                   classes.relreplident::text, classes.relispartition::text,
                   classes.relhasrules::text,
                   (classes.reltoastrelid <> 0)::text AS has_toast,
                   COALESCE(access_methods.amname, '') AS access_method,
                   COALESCE(array_to_string(classes.reloptions, ','), '') AS options,
                   COALESCE(tablespaces.spcname, '') AS tablespace,
                   COALESCE(indexes.indisunique::text, '') AS index_unique,
                   COALESCE(indexes.indisprimary::text, '') AS index_primary,
                   COALESCE(indexes.indisexclusion::text, '') AS index_exclusion,
                   COALESCE(indexes.indisvalid::text, '') AS index_valid,
                   COALESCE(indexes.indisready::text, '') AS index_ready,
                   CASE WHEN classes.relkind = 'i' THEN pg_get_indexdef(classes.oid) ELSE '' END AS index_definition,
                   COALESCE(sequences.seqstart::text, '') AS sequence_start,
                   COALESCE(sequences.seqincrement::text, '') AS sequence_increment,
                   COALESCE(sequences.seqmax::text, '') AS sequence_maximum,
                   COALESCE(sequences.seqmin::text, '') AS sequence_minimum,
                   COALESCE(sequences.seqcache::text, '') AS sequence_cache,
                   COALESCE(sequences.seqcycle::text, '') AS sequence_cycle,
                   COALESCE(format_type(sequences.seqtypid, NULL), '') AS sequence_type
            FROM pg_class AS classes
            JOIN pg_namespace AS schemas ON schemas.oid = classes.relnamespace
            LEFT JOIN pg_am AS access_methods ON access_methods.oid = classes.relam
            LEFT JOIN pg_tablespace AS tablespaces ON tablespaces.oid = classes.reltablespace
            LEFT JOIN pg_index AS indexes ON indexes.indexrelid = classes.oid
            LEFT JOIN pg_sequence AS sequences ON sequences.seqrelid = classes.oid
            WHERE schemas.nspname = 'restore_control'
            ORDER BY classes.relname
          SQL
          verify_catalog_hash!(
            rows,
            expected_count: REQUIRED_RELATION_STRUCTURE_COUNT,
            expected_sha256: REQUIRED_RELATION_STRUCTURE_SHA256,
            error_message: "restore_control relation structure manifest differs"
          )
        end

        def verify_column_manifest!(connection)
          rows = connection.exec(<<~SQL).to_a
            SELECT classes.relname, attributes.attnum::text, attributes.attname,
                   format_type(attributes.atttypid, attributes.atttypmod) AS formatted_type,
                   attributes.attnotnull::text, attributes.atthasdef::text,
                   COALESCE(pg_get_expr(defaults.adbin, defaults.adrelid), '') AS default_expression,
                   attributes.attidentity::text, attributes.attgenerated::text,
                   attributes.attndims::text, attributes.attstorage::text,
                   attributes.attcompression::text, attributes.attstattarget::text,
                   attributes.attislocal::text, attributes.attinhcount::text,
                   attributes.atthasmissing::text,
                   COALESCE(attributes.attmissingval::text, '') AS missing_value,
                   COALESCE(collation_schemas.nspname || '.' || collations.collname, '') AS collation,
                   COALESCE(
                     array_to_string(
                       ARRAY(
                         SELECT option
                         FROM unnest(COALESCE(attributes.attoptions, ARRAY[]::text[])) AS option
                         WHERE option !~ '^pg_attver='
                         ORDER BY option
                       ),
                       ','
                     ),
                     ''
                   ) AS options,
                   COALESCE(attributes.attacl::text, '') AS acl
            FROM pg_attribute AS attributes
            JOIN pg_class AS classes ON classes.oid = attributes.attrelid
            JOIN pg_namespace AS schemas ON schemas.oid = classes.relnamespace
            LEFT JOIN pg_attrdef AS defaults
              ON defaults.adrelid = attributes.attrelid AND defaults.adnum = attributes.attnum
            LEFT JOIN pg_collation AS collations ON collations.oid = attributes.attcollation
            LEFT JOIN pg_namespace AS collation_schemas ON collation_schemas.oid = collations.collnamespace
            WHERE schemas.nspname = 'restore_control'
              AND attributes.attnum > 0
              AND NOT attributes.attisdropped
            ORDER BY classes.relname, attributes.attnum
          SQL
          verify_catalog_hash!(
            rows,
            expected_count: REQUIRED_COLUMN_COUNT,
            expected_sha256: REQUIRED_COLUMN_MANIFEST_SHA256,
            error_message: "restore_control column manifest differs"
          )
        end

        def verify_type_manifest!(connection, expected_owner:)
          rows = connection.exec(<<~SQL).to_a
            SELECT types.typname, types.typtype::text, types.typcategory::text,
                   (types.typrelid <> 0)::text AS relation_backed,
                   owners.rolname
            FROM pg_type AS types
            JOIN pg_roles AS owners ON owners.oid = types.typowner
            WHERE types.typnamespace = 'restore_control'::regnamespace
            ORDER BY types.typname
          SQL
          manifest = rows.map do |row|
            row.values_at("typname", "typtype", "typcategory", "relation_backed")
          end
          raise SchemaVersionError, "restore_control type manifest differs" unless manifest == REQUIRED_TYPE_MANIFEST

          wrong = rows.reject { |row| row.fetch("rolname") == expected_owner }
          unless wrong.empty?
            raise SchemaOwnershipError,
              "restore_control type owners do not match #{expected_owner.inspect}: " \
                "#{wrong.map { |row| row.fetch('typname') }.sort.join(', ')}"
          end

          verify_type_structure_manifest!(connection)
        end

        def verify_type_structure_manifest!(connection)
          rows = connection.exec(<<~SQL).to_a
            SELECT types.typname, types.typtype::text, types.typcategory::text,
                   types.typispreferred::text, types.typisdefined::text,
                   types.typnotnull::text, types.typbyval::text, types.typlen::text,
                   types.typalign::text, types.typstorage::text, types.typdelim::text,
                   types.typndims::text, types.typtypmod::text,
                   (types.typrelid <> 0)::text AS relation_backed,
                   COALESCE(element_schemas.nspname || '.' || elements.typname, '') AS element_type,
                   COALESCE(array_schemas.nspname || '.' || arrays.typname, '') AS array_type,
                   COALESCE(format_type(NULLIF(types.typbasetype, 0), types.typtypmod), '') AS base_type,
                   COALESCE(collation_schemas.nspname || '.' || collations.collname, '') AS collation,
                   COALESCE(types.typdefault, '') AS default_value
            FROM pg_type AS types
            JOIN pg_namespace AS schemas ON schemas.oid = types.typnamespace
            LEFT JOIN pg_type AS elements ON elements.oid = types.typelem
            LEFT JOIN pg_namespace AS element_schemas ON element_schemas.oid = elements.typnamespace
            LEFT JOIN pg_type AS arrays ON arrays.oid = types.typarray
            LEFT JOIN pg_namespace AS array_schemas ON array_schemas.oid = arrays.typnamespace
            LEFT JOIN pg_collation AS collations ON collations.oid = types.typcollation
            LEFT JOIN pg_namespace AS collation_schemas ON collation_schemas.oid = collations.collnamespace
            WHERE schemas.nspname = 'restore_control'
            ORDER BY types.typname
          SQL
          verify_catalog_hash!(
            rows,
            expected_count: REQUIRED_TYPE_STRUCTURE_COUNT,
            expected_sha256: REQUIRED_TYPE_STRUCTURE_SHA256,
            error_message: "restore_control type structure manifest differs"
          )
        end

        def verify_constraint_manifest!(connection)
          rows = connection.exec(<<~SQL).to_a
            SELECT relations.relname, constraints.conname, constraints.contype,
                   pg_get_constraintdef(constraints.oid, true) AS definition
            FROM pg_constraint AS constraints
            JOIN pg_class AS relations ON relations.oid = constraints.conrelid
            JOIN pg_namespace AS schemas ON schemas.oid = relations.relnamespace
            WHERE schemas.nspname = 'restore_control'
            ORDER BY relations.relname, constraints.conname
          SQL
          canonical = rows.map do |row|
            row.values_at("relname", "conname", "contype", "definition").join("\0")
          end.join("\n")
          return if rows.length == REQUIRED_CONSTRAINT_COUNT &&
            Digest::SHA256.hexdigest(canonical) == REQUIRED_CONSTRAINT_MANIFEST_SHA256

          raise SchemaVersionError, "restore_control constraint manifest differs"
        end

        def verify_legacy_function_manifest!(connection)
          verify_function_manifest!(
            connection,
            expected_count: LEGACY_FUNCTION_COUNT,
            expected_sha256: LEGACY_FUNCTION_MANIFEST_SHA256
          )
        end

        def verify_catalog_hash!(rows, expected_count:, expected_sha256:, error_message:)
          canonical = rows.map { |row| row.values.join("\0") }.join("\n")
          return if rows.length == expected_count && Digest::SHA256.hexdigest(canonical) == expected_sha256

          raise SchemaVersionError, error_message
        end

        def verify_function_manifest!(
          connection,
          expected_count: REQUIRED_FUNCTION_COUNT,
          expected_sha256: REQUIRED_FUNCTION_MANIFEST_SHA256
        )
          rows = connection.exec(<<~SQL).to_a
            SELECT functions.proname,
                   pg_get_function_identity_arguments(functions.oid) AS arguments,
                   pg_get_function_result(functions.oid) AS result,
                   languages.lanname AS language,
                   functions.prosecdef::text AS security_definer,
                   COALESCE(array_to_string(functions.proconfig, ','), '') AS settings,
                   pg_get_functiondef(functions.oid) AS definition
            FROM pg_proc AS functions
            JOIN pg_namespace AS schemas ON schemas.oid = functions.pronamespace
            JOIN pg_language AS languages ON languages.oid = functions.prolang
            WHERE schemas.nspname = 'restore_control'
            ORDER BY functions.proname, arguments
          SQL
          canonical = rows.map do |row|
            row.values_at(
              "proname", "arguments", "result", "language", "security_definer", "settings", "definition"
            ).join("\0")
          end.join("\n")
          return if rows.length == expected_count && Digest::SHA256.hexdigest(canonical) == expected_sha256

          raise SchemaVersionError, "restore_control function manifest differs"
        end

        def verify_owned_rows!(rows, expected_owner:, object_type:)
          wrong = rows.reject { |row| row.fetch("rolname") == expected_owner }
          return if wrong.empty?

          names = wrong.map { |row| row.fetch(object_type == "relation" ? "relname" : "proname") }.uniq.sort
          raise SchemaOwnershipError,
            "restore_control #{object_type} owners do not match #{expected_owner.inspect}: #{names.join(', ')}"
        end
      end
    end
  end
end
