module Platform
  module RestoreControl
    module Infrastructure
      module PostgresqlSchema
        SQL = <<~SQL.freeze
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
            accepted_attempt_id uuid,
            created_at timestamptz NOT NULL,
            accepted_at timestamptz,
            PRIMARY KEY (target_identity, target_generation),
            UNIQUE (target_identity, fencing_token),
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

          CREATE FUNCTION restore_control.enforce_attempt_transition()
          RETURNS trigger LANGUAGE plpgsql SET search_path TO pg_catalog, pg_temp AS $function$
          BEGIN
            IF ROW(NEW.attempt_id, NEW.invocation_id, NEW.target_identity, NEW.target_generation,
                   NEW.fencing_token, NEW.restore_class, NEW.producer_identity, NEW.source_digest,
                   NEW.evidence_manifest_id, NEW.started_at)
               IS DISTINCT FROM
               ROW(OLD.attempt_id, OLD.invocation_id, OLD.target_identity, OLD.target_generation,
                   OLD.fencing_token, OLD.restore_class, OLD.producer_identity, OLD.source_digest,
                   OLD.evidence_manifest_id, OLD.started_at) THEN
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
                   NEW.producer_identity, NEW.created_at)
               IS DISTINCT FROM
               ROW(OLD.target_identity, OLD.target_generation, OLD.fencing_token,
                   OLD.producer_identity, OLD.created_at) THEN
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
        SQL
      end
    end
  end
end
