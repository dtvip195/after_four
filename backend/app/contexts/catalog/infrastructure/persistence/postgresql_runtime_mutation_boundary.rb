module Catalog
  module Infrastructure
    module Persistence
      class PostgresqlRuntimeMutationBoundary
        Evidence = Data.define(
          :attempt_id, :operation, :target_type, :target_id,
          :stable_attempt_key, :before_state, :before_state_digest,
          :after_state, :after_state_digest
        )
        OPEN_SQL = <<~SQL.freeze
          SELECT public.catalog_open_runtime_mutation(
            $1::varchar, $2::varchar, $3::uuid, $4::uuid,
            $5::uuid, $6::uuid, $7::uuid, $8::uuid, $9::uuid, $10::varchar,
            $11::uuid, $12::varchar, $13::timestamptz
          ) AS context_id
        SQL
        COMPLETE_SQL = <<~SQL.freeze
          SELECT public.catalog_complete_runtime_mutation($1::uuid, $2::uuid)
        SQL
        EVIDENCE_SQL = <<~SQL.freeze
          SELECT * FROM public.catalog_runtime_mutation_evidence($1::uuid)
        SQL
        LOCK_SQL = <<~SQL.freeze
          SELECT public.catalog_lock_runtime_authorization($1::uuid)
        SQL

        def open(connection:, authorization:, scope:, operation:, target_id:, session_secret:, replay_key: nil)
          return unless guarded_runtime?(connection)
          unless Application::Contracts::AdministrationAuthorization.trusted?(authorization, operation:)
            raise Application::Errors::UnauthorizedAdministration
          end
          unless session_secret.instance_of?(String) && !session_secret.empty?
            raise Application::Errors::UnauthorizedAdministration
          end
          unless authorization.brand_id == scope.brand_id
            raise Application::Errors::UnauthorizedAdministration
          end

          row = connection.raw_connection.exec_params(
            OPEN_SQL,
            [
              Application::OperationRegistry.fetch(operation).code,
              session_secret,
              authorization.brand_id,
              scope.branch_id,
              authorization.actor_id,
              authorization.session_id,
              authorization.correlation_id,
              authorization.assurance_reference,
              authorization.membership_reference,
              authorization.authority_kind.to_s,
              target_id,
              replay_key,
              authorization.authorized_at
            ]
          ).first
          context_id = row.fetch("context_id")
          connection.raw_connection.exec_params(LOCK_SQL, [ context_id ])
          context_id
        rescue PG::Error, KeyError
          raise Application::Errors::RuntimeSecurityControlFailure
        end

        def evidence(connection:, context_id:)
          return unless context_id

          row = connection.raw_connection.exec_params(EVIDENCE_SQL, [ context_id ]).first
          return unless row

          Evidence.new(
            attempt_id: row.fetch("attempt_id"),
            operation: row.fetch("operation"),
            target_type: row.fetch("target_type"),
            target_id: row.fetch("target_id"),
            stable_attempt_key: row.fetch("stable_attempt_key"),
            before_state: row.fetch("before_state"),
            before_state_digest: row.fetch("before_state_digest"),
            after_state: row.fetch("after_state"),
            after_state_digest: row.fetch("after_state_digest")
          )
        rescue PG::Error, KeyError
          raise Application::Errors::RuntimeSecurityControlFailure
        end

        def complete(connection:, context_id:, audit_receipt:)
          return unless context_id

          connection.raw_connection.exec_params(
            COMPLETE_SQL,
            [ context_id, audit_receipt.event_id ]
          )
        rescue PG::Error
          raise Application::Errors::RuntimeSecurityControlFailure
        end

        private

        def guarded_runtime?(connection)
          value = connection.select_value(<<~SQL)
            SELECT NOT (
              session_user = pg_get_userbyid(tables.relowner)
              OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
            )
            FROM pg_class AS tables
            WHERE tables.oid = 'public.categories'::regclass
          SQL
          ActiveModel::Type::Boolean.new.cast(value)
        end
      end
    end
  end
end
