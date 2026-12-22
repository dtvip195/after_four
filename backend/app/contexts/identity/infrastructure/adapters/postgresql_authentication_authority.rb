module Identity
  module Infrastructure
    module Adapters
      class PostgresqlAuthenticationAuthority
        class Unavailable < StandardError; end

        SIGN_IN_SQL = <<~SQL.freeze
          SELECT * FROM public.identity_authenticate_credentials(
            $1::uuid, $2::varchar, $3::varchar
          )
        SQL
        AUTHENTICATE_SQL = <<~SQL.freeze
          SELECT * FROM public.identity_authenticate_session(
            $1::uuid, $2::varchar
          )
        SQL
        VALIDATE_SQL = <<~SQL.freeze
          SELECT * FROM public.identity_validate_session(
            $1::uuid, $2::varchar
          )
        SQL
        VERIFY_CSRF_SQL = <<~SQL.freeze
          SELECT public.identity_verify_session_csrf(
            $1::uuid, $2::uuid, $3::varchar, $4::varchar
          ) AS verified
        SQL
        REVOKE_SQL = <<~SQL.freeze
          SELECT public.identity_revoke_authentication_session(
            $1::uuid, $2::varchar, $3::varchar
          ) AS revoked
        SQL
        REVOKE_ALL_SQL = <<~SQL.freeze
          SELECT public.identity_revoke_all_authentication_sessions(
            $1::uuid, $2::varchar, $3::varchar
          ) AS revoked_count
        SQL
        BRAND_SIGN_IN_SQL = <<~SQL.freeze
          SELECT * FROM public.identity_authenticate_brand_credentials(
            $1::varchar, $2::varchar, $3::varchar
          )
        SQL
        CLASSIFY_BRAND_SIGN_IN_FAILURE_SQL = <<~SQL.freeze
          SELECT public.identity_classify_brand_sign_in_failure(
            $1::varchar, $2::varchar, $3::varchar
          ) AS failure_code
        SQL
        BRAND_AUTHENTICATE_SQL = <<~SQL.freeze
          SELECT * FROM public.identity_authenticate_brand_session(
            $1::uuid, $2::varchar
          )
        SQL
        BRAND_VALIDATE_SQL = <<~SQL.freeze
          SELECT * FROM public.identity_validate_brand_session(
            $1::uuid, $2::varchar
          )
        SQL
        BRAND_VERIFY_CSRF_SQL = <<~SQL.freeze
          SELECT public.identity_verify_brand_session_csrf(
            $1::uuid, $2::uuid, $3::varchar, $4::varchar
          ) AS verified
        SQL
        SELECT_BRANCH_SQL = <<~SQL.freeze
          SELECT * FROM public.identity_compare_and_select_workforce_branch(
            $1::uuid, $2::varchar, $3::uuid, $4::integer
          )
        SQL

        def initialize(credential_connection_class: nil, session_connection_class: ApplicationRecord)
          @credential_connection_class = credential_connection_class
          @session_connection_class = session_connection_class
        end

        def sign_in(brand_id:, username:, password:)
          execute(
            credential_connection_class,
            SIGN_IN_SQL,
            [ brand_id, username, password ]
          ).first
        end

        def brand_sign_in(brand_identifier:, username:, password:)
          execute(
            credential_connection_class,
            BRAND_SIGN_IN_SQL,
            [ brand_identifier, username, password ]
          ).first
        end

        def classify_brand_sign_in_failure(brand_identifier:, username:, password:)
          execute(
            credential_connection_class,
            CLASSIFY_BRAND_SIGN_IN_FAILURE_SQL,
            [ brand_identifier, username, password ]
          ).first&.fetch("failure_code")
        end

        def authenticate_brand(session_id:, session_secret:)
          execute(
            session_connection_class,
            BRAND_AUTHENTICATE_SQL,
            [ session_id, session_secret ]
          ).first
        end

        def validate_brand(session_id:, session_secret:)
          execute(
            session_connection_class,
            BRAND_VALIDATE_SQL,
            [ session_id, session_secret ]
          ).first
        end

        def verify_brand_csrf(session_id:, user_id:, session_secret:, csrf_token:)
          row = execute(
            session_connection_class,
            BRAND_VERIFY_CSRF_SQL,
            [ session_id, user_id, session_secret, csrf_token ]
          ).first
          ActiveModel::Type::Boolean.new.cast(row&.fetch("verified", false))
        end

        def select_branch(session_id:, session_secret:, membership_id:, expected_version:)
          row = execute(
            session_connection_class,
            SELECT_BRANCH_SQL,
            [ session_id, session_secret, membership_id, expected_version ]
          ).first
          return { status: :denied } unless row

          {
            status: row.fetch("selection_status").to_sym,
            version: row["branch_context_version"]&.to_i,
            membership_id: row["selected_membership_id"]
          }
        end

        def authenticate(session_id:, session_secret:)
          execute(
            session_connection_class,
            AUTHENTICATE_SQL,
            [ session_id, session_secret ]
          ).first
        end

        def validate(session_id:, session_secret:)
          execute(
            session_connection_class,
            VALIDATE_SQL,
            [ session_id, session_secret ]
          ).first
        end

        def verify_csrf(session_id:, user_id:, session_secret:, csrf_token:)
          row = execute(
            session_connection_class,
            VERIFY_CSRF_SQL,
            [ session_id, user_id, session_secret, csrf_token ]
          ).first
          ActiveModel::Type::Boolean.new.cast(row&.fetch("verified", false))
        end

        def revoke(session_id:, session_secret:, reason:)
          row = execute(
            session_connection_class,
            REVOKE_SQL,
            [ session_id, session_secret, reason ]
          ).first
          ActiveModel::Type::Boolean.new.cast(row&.fetch("revoked", false))
        end

        def revoke_all(session_id:, session_secret:, reason:)
          row = execute(
            session_connection_class,
            REVOKE_ALL_SQL,
            [ session_id, session_secret, reason ]
          ).first
          row.fetch("revoked_count").to_i
        end

        private

        attr_reader :session_connection_class

        def credential_connection_class
          return @credential_connection_class if @credential_connection_class
          return ApplicationRecord unless Rails.env.production?
          return ApplicationRecord if ENV.fetch("AFTER_FOUR_DATABASE_MODE", "runtime") == "authentication"

          raise Unavailable, "Credential authentication is not available in this process"
        end

        def execute(connection_class, sql, parameters)
          connection_class.connection_pool.with_connection do |connection|
            connection.raw_connection.exec_params(sql, parameters).to_a
          end
        rescue PG::Error, ActiveRecord::ActiveRecordError, KeyError, ArgumentError => error
          raise Unavailable, "Identity authentication authority failed", cause: error
        end
      end
    end
  end
end
