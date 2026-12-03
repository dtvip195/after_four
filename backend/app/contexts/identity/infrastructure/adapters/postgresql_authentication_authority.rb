module Identity
  module Infrastructure
    module Adapters
      class PostgresqlAuthenticationAuthority
        class Unavailable < StandardError; end

        RECORD_ATTEMPT_SQL = <<~SQL.freeze
          SELECT public.identity_record_authentication_attempt(
            $1::uuid, $2::boolean, $3::timestamptz, $4::integer
          )
        SQL
        ISSUE_SQL = <<~SQL.freeze
          SELECT * FROM public.identity_issue_authentication_session(
            $1::uuid, $2::uuid, $3::varchar, $4::varchar, $5::timestamptz
          )
        SQL
        AUTHENTICATE_SQL = <<~SQL.freeze
          SELECT * FROM public.identity_authenticate_session(
            $1::uuid, $2::varchar, $3::timestamptz, $4::interval
          )
        SQL
        VERIFY_CSRF_SQL = <<~SQL.freeze
          SELECT public.identity_verify_session_csrf(
            $1::uuid, $2::uuid, $3::varchar, $4::timestamptz, $5::interval
          ) AS verified
        SQL
        REVOKE_SQL = <<~SQL.freeze
          SELECT public.identity_revoke_authentication_session(
            $1::uuid, $2::varchar, $3::timestamptz, $4::varchar
          ) AS revoked
        SQL
        REVOKE_ALL_SQL = <<~SQL.freeze
          SELECT public.identity_revoke_all_authentication_sessions(
            $1::uuid, $2::uuid, $3::timestamptz, $4::varchar, $5::uuid
          ) AS revoked_count
        SQL

        def initialize(connection_class: nil)
          @connection_class = connection_class || default_connection_class
        end

        def record_attempt(user_id:, succeeded:, attempted_at:, maximum_attempts:)
          execute(
            RECORD_ATTEMPT_SQL,
            [ user_id, succeeded, timestamp(attempted_at), maximum_attempts ]
          )
          true
        end

        def issue(user_id:, session_id:, secret_digest:, csrf_digest:, authenticated_at:)
          execute(
            ISSUE_SQL,
            [ user_id, session_id, secret_digest, csrf_digest, timestamp(authenticated_at) ]
          ).first
        end

        def authenticate(session_id:, secret_digest:, authenticated_at:, unlock_interval:)
          execute(
            AUTHENTICATE_SQL,
            [ session_id, secret_digest, timestamp(authenticated_at), interval(unlock_interval) ]
          ).first
        end

        def verify_csrf(session_id:, user_id:, csrf_digest:, verified_at:, unlock_interval:)
          row = execute(
            VERIFY_CSRF_SQL,
            [ session_id, user_id, csrf_digest, timestamp(verified_at), interval(unlock_interval) ]
          ).first
          ActiveModel::Type::Boolean.new.cast(row&.fetch("verified", false))
        end

        def revoke(session_id:, secret_digest:, revoked_at:, reason:)
          row = execute(
            REVOKE_SQL,
            [ session_id, secret_digest, timestamp(revoked_at), reason ]
          ).first
          ActiveModel::Type::Boolean.new.cast(row&.fetch("revoked", false))
        end

        def revoke_all(user_id:, organization_id:, revoked_at:, reason:, invalidation_reference:)
          row = execute(
            REVOKE_ALL_SQL,
            [ user_id, organization_id, timestamp(revoked_at), reason, invalidation_reference ]
          ).first
          row.fetch("revoked_count").to_i
        end

        private

        attr_reader :connection_class

        def default_connection_class
          return Persistence::AuthenticationAuthorityConnection if Rails.env.production?

          ApplicationRecord
        end

        def execute(sql, parameters)
          connection_class.connection_pool.with_connection do |connection|
            connection.raw_connection.exec_params(sql, parameters).to_a
          end
        rescue PG::Error, ActiveRecord::ActiveRecordError, KeyError, ArgumentError => error
          raise Unavailable, "Identity authentication authority failed", cause: error
        end

        def timestamp(value)
          raise ArgumentError unless value.respond_to?(:to_time)

          value.to_time.utc.iso8601(6)
        end

        def interval(value)
          seconds = Integer(value)
          raise ArgumentError unless seconds.positive?

          "#{seconds} seconds"
        end
      end
    end
  end
end
