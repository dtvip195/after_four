module Platform
  module DatabaseSecurity
    module Infrastructure
      class RoleManifest
        IDENTIFIER = /\A[a-z][a-z0-9_]*\z/
        ROLE_SUFFIXES = {
          application_owner: "object_owner",
          identity_function_owner: "identity_function_owner",
          identity_authentication_executor: "identity_authentication_executor",
          migration_executor: "migration",
          runtime: "runtime",
          preparation_worker: "preparation_worker",
          audit_owner: "audit_owner",
          audit_function_owner: "audit_function_owner",
          audit_reader: "audit_reader",
          backup_reader: "backup_reader",
          restore_owner: "restore_owner",
          restore_controller: "restore_controller",
          restore_reader: "restore_reader"
        }.freeze

        attr_reader :prefix

        def initialize(prefix:)
          @prefix = String(prefix)
          validate_identifier!(@prefix)
          raise ArgumentError, "role prefix is too long" if roles.values.any? { |name| name.bytesize > 63 }
        end

        def fetch(role)
          roles.fetch(role)
        end

        def roles
          @roles ||= ROLE_SUFFIXES.transform_values { |suffix| "#{prefix}_#{suffix}" }.freeze
        end

        def owners
          roles.slice(
            :application_owner, :identity_function_owner,
            :audit_owner, :audit_function_owner, :restore_owner
          )
        end

        def login_roles
          roles.slice(
            :migration_executor, :runtime, :preparation_worker,
            :identity_authentication_executor, :restore_controller, :backup_reader
          )
        end

        def expected_memberships
          owner_names = owners.values.freeze
          roles.values.to_h do |member|
            [ member, member == fetch(:migration_executor) ? owner_names : [].freeze ]
          end.freeze
        end

        private

        def validate_identifier!(value)
          return if value.match?(IDENTIFIER)

          raise ArgumentError, "role prefix must be a lowercase PostgreSQL identifier"
        end
      end
    end
  end
end
