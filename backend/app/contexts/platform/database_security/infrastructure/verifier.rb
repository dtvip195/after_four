require_relative "../../restore_control/infrastructure/postgresql_schema"

module Platform
  module DatabaseSecurity
    module Infrastructure
      class Verifier
        class DriftDetected < StandardError
          attr_reader :violations

          def initialize(violations)
            @violations = violations.freeze
            super("PostgreSQL security drift detected:\n- #{violations.join("\n- ")}")
          end
        end

        Result = Struct.new(:violations, keyword_init: true) do
          def success?
            violations.empty?
          end
        end

        def initialize(connection:, manifest:, inventory: nil)
          @connection = connection
          @manifest = manifest
          @inventory = inventory || Inventory.new(connection:, manifest:)
        end

        def call
          @snapshot = inventory.snapshot
          @violations = []
          verify_roles
          verify_memberships
          verify_database_acl(bootstrap: false)
          verify_schemas(include_restore: true)
          verify_relations
          verify_column_privileges
          verify_functions
          verify_restore_schema_manifest
          verify_default_privileges
          verify_parameter_boundary
          Result.new(violations: violations.sort.freeze)
        ensure
          @snapshot = nil
          @violations = nil
        end

        def bootstrap_call
          @snapshot = inventory.snapshot
          @violations = []
          verify_roles
          verify_memberships
          verify_database_acl(bootstrap: true)
          verify_schemas(include_restore: false)
          verify_default_privileges
          verify_parameter_boundary
          Result.new(violations: violations.sort.freeze)
        ensure
          @snapshot = nil
          @violations = nil
        end

        def verify!
          result = call
          raise DriftDetected, result.violations unless result.success?

          result
        end

        def verify_bootstrap!
          result = bootstrap_call
          raise DriftDetected, result.violations unless result.success?

          result
        end

        private

        attr_reader :connection, :manifest, :inventory, :snapshot, :violations

        def verify_roles
          indexed = snapshot.fetch("roles").to_h { |role| [ role.fetch("rolname"), role ] }
          manifest.roles.each do |kind, name|
            role = indexed[name]
            unless role
              violations << "missing role #{name}"
              next
            end
            expected_login = manifest.login_roles.key?(kind).to_s
            violations << "#{name} login attribute differs" unless role.fetch("rolcanlogin") == expected_login
            %w[rolinherit rolsuper rolcreatedb rolcreaterole rolreplication rolbypassrls].each do |attribute|
              violations << "#{name} has forbidden #{attribute}" unless role.fetch(attribute) == "false"
            end
            violations << "#{name} connection limit differs" unless role.fetch("rolconnlimit") == "-1"
            violations << "#{name} has role settings" unless role.fetch("settings").empty?
            violations << "#{name} has database role settings" unless role.fetch("database_settings").empty?
          end
        end

        def verify_memberships
          actual = snapshot.fetch("memberships").group_by { |membership| membership.fetch("member") }
          expected_pairs = manifest.expected_memberships.flat_map do |member, roles|
            roles.map { |role| [ member, role ] }
          end
          snapshot.fetch("memberships").each do |row|
            pair = row.values_at("member", "granted_role")
            next if expected_pairs.include?(pair)

            violations << "#{row.fetch('member')} has unexpected membership in #{row.fetch('granted_role')}"
          end
          manifest.expected_memberships.each do |member, expected_roles|
            rows = actual.fetch(member, [])
            granted_roles = rows.map { |row| row.fetch("granted_role") }.sort
            unless granted_roles == expected_roles.sort
              violations << "#{member} memberships differ: #{granted_roles.join(',')}"
            end
            rows.each do |row|
              next unless expected_roles.include?(row.fetch("granted_role"))
              next if row.values_at("inherit_option", "set_option", "admin_option") == %w[false true false]

              violations << "#{member} membership options differ for #{row.fetch('granted_role')}"
            end
          end
        end

        def verify_database_acl(bootstrap:)
          expected = {
            manifest.fetch(:migration_executor) => %w[CONNECT],
            manifest.fetch(:runtime) => %w[CONNECT],
            manifest.fetch(:preparation_worker) => %w[CONNECT],
            manifest.fetch(:identity_authentication_executor) => %w[CONNECT],
            manifest.fetch(:restore_controller) => %w[CONNECT],
            manifest.fetch(:backup_reader) => %w[CONNECT]
          }
          if bootstrap
            expected[manifest.fetch(:application_owner)] = %w[CREATE]
            expected[manifest.fetch(:restore_owner)] = %w[CREATE]
          end
          rows = snapshot.fetch("database_acl")
          verify_acl_rows(rows, expected:, owner: snapshot.fetch("database").fetch("owner"), subject: "database")
        end

        def verify_schemas(include_restore:)
          rows = snapshot.fetch("schemas")
          schema_owners = rows.group_by { |row| row.fetch("schema") }.transform_values do |entries|
            entries.first.fetch("owner")
          end
          if include_restore && schema_owners["restore_control"] != manifest.fetch(:restore_owner)
            violations << "restore_control schema owner differs"
          end

          public_expected = {
            manifest.fetch(:application_owner) => %w[CREATE USAGE],
            manifest.fetch(:audit_owner) => %w[CREATE USAGE],
            manifest.fetch(:audit_function_owner) => %w[CREATE USAGE],
            manifest.fetch(:migration_executor) => %w[USAGE],
            manifest.fetch(:runtime) => %w[USAGE],
            manifest.fetch(:preparation_worker) => %w[USAGE],
            manifest.fetch(:identity_authentication_executor) => %w[USAGE],
            manifest.fetch(:identity_function_owner) => %w[USAGE],
            manifest.fetch(:audit_reader) => %w[USAGE],
            manifest.fetch(:backup_reader) => %w[USAGE]
          }
          restore_expected = {
            manifest.fetch(:migration_executor) => %w[USAGE],
            manifest.fetch(:restore_controller) => %w[USAGE],
            manifest.fetch(:restore_reader) => %w[USAGE]
          }
          verify_acl_rows(
            rows.select { |row| row.fetch("schema") == "public" },
            expected: public_expected, owner: schema_owners.fetch("public"), subject: "schema public"
          )
          if include_restore
            verify_acl_rows(
              rows.select { |row| row.fetch("schema") == "restore_control" },
              expected: restore_expected, owner: manifest.fetch(:restore_owner), subject: "schema restore_control"
            )
          end
        end

        def verify_relations
          snapshot.fetch("relations").group_by { |row| [ row.fetch("schema"), row.fetch("name") ] }.each do |key, rows|
            schema, name = key
            owner = rows.first.fetch("owner")
            kind = rows.first.fetch("kind")
            expected_owner = relation_owner(schema, name, kind)
            if expected_owner
              violations << "#{schema}.#{name} owner differs" unless owner == expected_owner
            else
              violations << "relation #{schema}.#{name} is unclassified"
            end
            expected = relation_privileges(schema, name, kind)
            verify_acl_rows(rows, expected:, owner:, subject: "relation #{schema}.#{name}")
          end
        end

        def verify_functions
          groups = snapshot.fetch("functions").group_by do |row|
            [ row.fetch("schema"), row.fetch("name"), row.fetch("arguments") ]
          end
          groups.each do |key, rows|
            schema, name, arguments = key
            owner = rows.first.fetch("owner")
            expected_owner = function_owner(schema, name)
            if expected_owner
              violations << "#{schema}.#{name}(#{arguments}) owner differs" unless owner == expected_owner
            else
              violations << "function #{schema}.#{name}(#{arguments}) is unclassified"
            end
            expected = function_privileges(schema, name, arguments)
            verify_acl_rows(rows, expected:, owner:, subject: "function #{schema}.#{name}(#{arguments})")

            if schema == "public" && Provisioner::IDENTITY_AUTHORITY_FUNCTIONS.include?(name)
              unless rows.first.fetch("security_definer") == "true"
                violations << "#{name} is not SECURITY DEFINER"
              end
              unless fixed_search_path?(rows.first)
                violations << "#{name} search_path differs"
              end
            elsif schema == "public" &&
                [ Provisioner::AUDIT_APPEND_FUNCTION, Provisioner::AUDIT_SYSTEM_APPEND_FUNCTION,
                  Provisioner::AUDIT_CATALOG_RECEIPT_FUNCTION,
                  Provisioner::AUDIT_CATALOG_REGISTRATION_FUNCTION,
                  Provisioner::AUDIT_CATALOG_REPLAY_FUNCTION,
                  Provisioner::AUDIT_ORDER_TRANSITION_RECEIPT_FUNCTION,
                  Provisioner::AUDIT_PAYMENT_SETTLEMENT_RECEIPT_FUNCTION,
                  Provisioner::AUDIT_BANK_SETTLEMENT_RECEIPT_FUNCTION,
                  *Provisioner::AUDIT_PREPARATION_RECEIPT_FUNCTIONS ].include?(name)
              unless rows.first.fetch("security_definer") == "true"
                violations << "audit append function is not SECURITY DEFINER"
              end
              unless fixed_search_path?(rows.first)
                violations << "audit append function search_path differs"
              end
            elsif schema == "public" &&
                (Provisioner::POS2D_TRANSITION_APPLICATION_OWNER_FUNCTIONS + %w[
                  claim_order_item_identity retire_order_item_identity
                  validate_order_repricing_acceptance_insert
                ] + Provisioner::POS2E_DELIVERY_APPLICATION_OWNER_FUNCTIONS +
                  Provisioner::POS2E_TRANSITION_APPLICATION_OWNER_FUNCTIONS +
                  Provisioner::POS2E_AUTHORITY_APPLICATION_OWNER_FUNCTIONS +
                  (Provisioner::POS2E_COMPLETION_APPLICATION_OWNER_FUNCTIONS - %w[
                    protect_preparation_dispatch_failure_evidence
                  ]) + Provisioner::POS2E_PAYMENT_AUTHORITY_APPLICATION_OWNER_FUNCTIONS).include?(name)
              unless rows.first.fetch("security_definer") == "true"
                violations << "#{name} is not SECURITY DEFINER"
              end
              unless fixed_search_path?(rows.first)
                violations << "#{name} search_path differs"
              end
            elsif schema == "public" &&
                (Provisioner::CATALOG_RUNTIME_FUNCTIONS + %w[
                  catalog_runtime_authorization_is_current
                  catalog_guard_runtime_mutation catalog_require_fresh_runtime_authorization
                  catalog_capture_runtime_mutation_evidence
                  catalog_require_runtime_audit catalog_validate_runtime_audit_insert
                ] + Provisioner::BRAND_OWNER_OPERATIONAL_AUTHORITY_APPLICATION_OWNER_FUNCTIONS +
                  Provisioner::ORDER_CANCELLATION_PROTOCOL_APPLICATION_OWNER_FUNCTIONS +
                  Provisioner::ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_APPLICATION_OWNER_FUNCTIONS)
                  .include?(name)
              unless rows.first.fetch("security_definer") == "true"
                violations << "#{name} is not SECURITY DEFINER"
              end
              unless fixed_search_path?(rows.first)
                violations << "#{name} search_path differs"
              end
            elsif schema == "public" &&
                Provisioner::PREPARATION_VISIBILITY_APPLICATION_OWNER_FUNCTIONS.include?(name) &&
                migration_applied?(Provisioner::PREPARATION_VISIBILITY_RECOVERY_MIGRATION_VERSION)
              unless rows.first.fetch("security_definer") == "true"
                violations << "#{name} is not SECURITY DEFINER"
              end
              unless rows.first.fetch("settings").split(",").map(&:strip) == %w[search_path=pg_catalog public]
                violations << "#{name} search_path differs"
              end
            elsif schema == "restore_control" && Provisioner::RESTORE_FUNCTIONS.include?(name)
              expected_definer = Provisioner::RESTORE_CONTROLLER_FUNCTIONS.include?(name)
              actual_definer = rows.first.fetch("security_definer") == "true"
              if expected_definer && !actual_definer
                violations << "restore_control.#{name} is not SECURITY DEFINER"
              elsif !expected_definer && actual_definer
                violations << "restore_control.#{name} is unexpectedly SECURITY DEFINER"
              end
              unless fixed_search_path?(rows.first)
                violations << "restore_control.#{name} search_path differs"
              end
            end
          end
        end

        def verify_column_privileges
          expected = expected_column_privileges
          actual = snapshot.fetch("column_privileges")
          (actual - expected).each do |row|
            violations << "column #{row.fetch('schema')}.#{row.fetch('name')}." \
              "#{row.fetch('column_name')} exposes #{row.fetch('privilege_type')} " \
              "to #{row.fetch('grantee')}"
          end
          (expected - actual).each do |row|
            violations << "column #{row.fetch('schema')}.#{row.fetch('name')}." \
              "#{row.fetch('column_name')} is missing #{row.fetch('privilege_type')} " \
              "for #{row.fetch('grantee')}"
          end
        end

        def expected_column_privileges
          []
        end

        def verify_restore_schema_manifest
          Platform::RestoreControl::Infrastructure::PostgresqlSchema.verify!(
            connection:, expected_owner: manifest.fetch(:restore_owner)
          )
        rescue Platform::RestoreControl::Infrastructure::PostgresqlSchema::SchemaOwnershipError,
          Platform::RestoreControl::Infrastructure::PostgresqlSchema::SchemaVersionError => error
          violations << error.message
        end

        def fixed_search_path?(function_row)
          function_row.fetch("settings").split(",").map(&:strip) == %w[search_path=pg_catalog pg_temp]
        end

        def verify_default_privileges
          rows = snapshot.fetch("default_privileges")
          manifest.owners.each_value do |owner|
            global_function = rows.any? do |row|
              row.fetch("owner") == owner && row.fetch("schema") == "*" &&
                row.fetch("object_type") == "f"
            end
            violations << "#{owner} lacks explicit global function default ACL" unless global_function
          end
          rows.each do |row|
            grantee = row.fetch("grantee")
            next if grantee == row.fetch("owner")

            violations << "default ACL exposes #{row.fetch('owner')} #{row.fetch('object_type')} to #{grantee}"
          end
        end

        def verify_parameter_boundary
          present_roles = snapshot.fetch("roles").map { |role| role.fetch("rolname") }
          manifest.roles.each_value do |role|
            next unless present_roles.include?(role)

            allowed = connection.exec_params(
              "SELECT has_parameter_privilege($1, 'session_replication_role', 'SET')::text AS allowed",
              [ role ]
            ).first.fetch("allowed")
            violations << "#{role} can set session_replication_role" unless allowed == "false"
          end
        end

        def verify_acl_rows(rows, expected:, owner:, subject:)
          actual = rows.reject do |row|
            row.fetch("grantee") == owner || row.fetch("grantee").empty?
          end.group_by do |row|
            row.fetch("grantee")
          end.transform_values { |entries| entries.map { |entry| entry.fetch("privilege_type") }.sort }
          expected = expected.transform_values(&:sort)

          managed_names = manifest.roles.values
          managed_names.each do |name|
            actual_privileges = actual.fetch(name, [])
            expected_privileges = expected.fetch(name, [])
            next if actual_privileges == expected_privileges

            violations << "#{subject} privileges differ for #{name}: #{actual_privileges.join(',')}"
          end
          actual.each_key do |grantee|
            next if managed_names.include?(grantee) || grantee == owner

            violations << "#{subject} has unexpected grantee #{grantee}"
          end
        end

        def relation_owner(schema, name, kind)
          if schema == "restore_control"
            classified = kind == "S" ? Provisioner::RESTORE_SEQUENCES : Provisioner::RESTORE_TABLES
            return manifest.fetch(:restore_owner) if classified.include?(name)

            return nil
          end
          return manifest.fetch(:audit_owner) if Provisioner::AUDIT_TABLES.include?(name)
          application_relations = runtime_read_only_tables +
            runtime_update_only_tables + runtime_mutable_tables +
            preparation_runtime_insert_tables +
            runtime_deletable_tables + runtime_append_only_tables +
            Provisioner::CATALOG_RUNTIME_GUARDED_TABLES + application_private_tables +
            Provisioner::RUNTIME_PURGEABLE_TABLES +
            Provisioner::MIGRATION_METADATA_TABLES + Provisioner::RUNTIME_SEQUENCES
          return manifest.fetch(:application_owner) if application_relations.include?(name)

          nil
        end

        def relation_privileges(schema, name, kind)
          return restore_relation_privileges(name, kind) if schema == "restore_control"
          return public_sequence_privileges if kind == "S"

          public_table_privileges(name)
        end

        def public_table_privileges(name)
          expected = { manifest.fetch(:backup_reader) => %w[SELECT] }
          if name == "audit_events"
            expected[manifest.fetch(:runtime)] = %w[INSERT SELECT]
            expected[manifest.fetch(:application_owner)] = %w[SELECT]
          elsif name == "brand_audit_event_catalog"
            expected[manifest.fetch(:audit_function_owner)] = %w[SELECT]
          elsif name == "brand_audit_events"
            expected[manifest.fetch(:audit_function_owner)] = %w[INSERT SELECT]
          elsif runtime_read_only_tables.include?(name)
            expected[manifest.fetch(:runtime)] = %w[SELECT]
          elsif runtime_update_only_tables.include?(name)
            expected[manifest.fetch(:runtime)] = %w[SELECT UPDATE]
          elsif preparation_runtime_insert_tables.include?(name)
            expected[manifest.fetch(:runtime)] = %w[INSERT SELECT]
          elsif runtime_mutable_tables.include?(name)
            expected[manifest.fetch(:runtime)] = %w[INSERT SELECT UPDATE]
          elsif runtime_deletable_tables.include?(name)
            expected[manifest.fetch(:runtime)] = %w[DELETE INSERT SELECT UPDATE]
          elsif runtime_append_only_tables.include?(name)
            expected[manifest.fetch(:runtime)] = %w[INSERT SELECT]
          elsif Provisioner::CATALOG_RUNTIME_GUARDED_TABLES.include?(name)
            expected[manifest.fetch(:runtime)] = %w[INSERT SELECT UPDATE]
          elsif Provisioner::RUNTIME_PURGEABLE_TABLES.include?(name)
            expected[manifest.fetch(:runtime)] = %w[DELETE INSERT SELECT UPDATE]
          end
          case name
          when "users"
            expected[manifest.fetch(:identity_function_owner)] = %w[SELECT UPDATE]
          when "authentication_sessions"
            expected[manifest.fetch(:identity_function_owner)] = %w[INSERT SELECT UPDATE]
          end
          if migration_applied?(Provisioner::BRAND_WORKFORCE_AUTHENTICATION_MIGRATION_VERSION) &&
              %w[
                brands branches workforce_branch_memberships permission_profile_revisions
                permission_profiles
              ].include?(name)
            function_owner = manifest.fetch(:identity_function_owner)
            expected[function_owner] = (expected.fetch(function_owner, []) + %w[SELECT]).uniq.sort
          end
          if migration_applied?(Provisioner::PLATFORM_ADMINISTRATION_MIGRATION_VERSION) &&
              Provisioner::PLATFORM_ADMINISTRATION_RUNTIME_INSERT_TABLES.include?(name)
            runtime = manifest.fetch(:runtime)
            expected[runtime] = (expected.fetch(runtime, []) + %w[INSERT]).sort
          end
          if Provisioner::AUDIT_TABLES.include?(name)
            expected[manifest.fetch(:audit_reader)] = %w[SELECT]
          end
          if migration_applied?(Provisioner::POS2E_RECOVERY_HARDENING_MIGRATION_VERSION)
            worker_privileges = if Provisioner::PREPARATION_WORKER_READ_TABLES.include?(name)
              %w[SELECT]
            elsif preparation_worker_table_privileges.key?(name)
              preparation_worker_table_privileges.fetch(name)
            elsif Provisioner::RUNTIME_PURGEABLE_TABLES.include?(name)
              %w[DELETE INSERT SELECT UPDATE]
            end
            expected[manifest.fetch(:preparation_worker)] = worker_privileges if worker_privileges
          end
          expected
        end

        def public_sequence_privileges
          expected = {
            manifest.fetch(:runtime) => %w[SELECT USAGE],
            manifest.fetch(:backup_reader) => %w[SELECT]
          }
          if migration_applied?(Provisioner::POS2E_RECOVERY_HARDENING_MIGRATION_VERSION)
            expected[manifest.fetch(:preparation_worker)] = %w[SELECT USAGE]
          end
          expected
        end

        def restore_relation_privileges(name, kind)
          if kind == "S"
            return {} unless Provisioner::RESTORE_SEQUENCES.include?(name)

            {}
          else
            privileges = Provisioner::RESTORE_TABLE_PRIVILEGES[name]
            return {} unless privileges

            {
              manifest.fetch(:restore_controller) => privileges,
              manifest.fetch(:restore_reader) => %w[SELECT]
            }
          end
        end

        def function_owner(schema, name)
          if schema == "restore_control"
            return manifest.fetch(:restore_owner) if Provisioner::RESTORE_FUNCTIONS.include?(name)

            return nil
          end
          return manifest.fetch(:audit_function_owner) if [
            Provisioner::AUDIT_APPEND_FUNCTION, Provisioner::AUDIT_SYSTEM_APPEND_FUNCTION,
            Provisioner::AUDIT_CATALOG_RECEIPT_FUNCTION,
            Provisioner::AUDIT_CATALOG_REGISTRATION_FUNCTION,
            Provisioner::AUDIT_CATALOG_REPLAY_FUNCTION,
            Provisioner::AUDIT_ORDER_TRANSITION_RECEIPT_FUNCTION,
            Provisioner::AUDIT_PAYMENT_SETTLEMENT_RECEIPT_FUNCTION,
            Provisioner::AUDIT_BANK_SETTLEMENT_RECEIPT_FUNCTION,
            *Provisioner::AUDIT_PREPARATION_RECEIPT_FUNCTIONS
          ].include?(name)
          return manifest.fetch(:identity_function_owner) if Provisioner::IDENTITY_AUTHORITY_FUNCTIONS.include?(name)
          return manifest.fetch(:audit_owner) if Provisioner::AUDIT_OWNER_FUNCTIONS.include?(name)
          application_functions = Provisioner::APPLICATION_OWNER_FUNCTIONS +
            Provisioner::POS2D_APPLICATION_OWNER_FUNCTIONS
          if migration_applied?(Provisioner::PREPARATION_VISIBILITY_RECOVERY_MIGRATION_VERSION)
            application_functions += Provisioner::PREPARATION_VISIBILITY_APPLICATION_OWNER_FUNCTIONS
          end
          if migration_applied?(Provisioner::STAGE_C_FRONTLINE_OPERATIONS_MIGRATION_VERSION)
            application_functions += Provisioner::STAGE_C_APPLICATION_OWNER_FUNCTIONS
          end
          if migration_applied?(Provisioner::STAGE_D_INVENTORY_MIGRATION_VERSION)
            application_functions += Provisioner::STAGE_D_APPLICATION_OWNER_FUNCTIONS
          end
          if migration_applied?(Provisioner::STAGE_E_GROWTH_MIGRATION_VERSION)
            application_functions += Provisioner::STAGE_E_APPLICATION_OWNER_FUNCTIONS
          end
          if migration_applied?(Provisioner::STAGE_E_ORDER_COMPATIBILITY_MIGRATION_VERSION)
            application_functions += Provisioner::STAGE_E_ORDER_COMPATIBILITY_APPLICATION_OWNER_FUNCTIONS
          end
          return manifest.fetch(:application_owner) if application_functions.include?(name)

          nil
        end

        def function_privileges(schema, name, _arguments)
          if schema == "restore_control"
            if Provisioner::RESTORE_CONTROLLER_FUNCTIONS.include?(name)
              return { manifest.fetch(:restore_controller) => %w[EXECUTE] }
            end

            return {}
          end
          if name == Provisioner::AUDIT_APPEND_FUNCTION
            return {
              manifest.fetch(:runtime) => %w[EXECUTE],
              manifest.fetch(:application_owner) => %w[EXECUTE]
            }
          end
          if name == Provisioner::AUDIT_SYSTEM_APPEND_FUNCTION
            return {} unless migration_applied?(Provisioner::POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)

            return { manifest.fetch(:application_owner) => %w[EXECUTE] }
          end
          if name == Provisioner::AUDIT_CATALOG_REPLAY_FUNCTION
            return {
              manifest.fetch(:runtime) => %w[EXECUTE],
              manifest.fetch(:application_owner) => %w[EXECUTE]
            }
          end
          if Provisioner::IDENTITY_CREDENTIAL_FUNCTIONS.include?(name)
            return { manifest.fetch(:identity_authentication_executor) => %w[EXECUTE] }
          end
          if Provisioner::IDENTITY_SESSION_FUNCTIONS.include?(name)
            expected = { manifest.fetch(:runtime) => %w[EXECUTE] }
            if Provisioner::AUTHENTICATION_PROCESS_SESSION_FUNCTIONS.include?(name)
              expected[manifest.fetch(:identity_authentication_executor)] = %w[EXECUTE]
            end
            return expected
          end
          if name == Provisioner::AUDIT_CATALOG_RECEIPT_FUNCTION
            return { manifest.fetch(:application_owner) => %w[EXECUTE] }
          end
          if name == Provisioner::AUDIT_CATALOG_REGISTRATION_FUNCTION
            return { manifest.fetch(:application_owner) => %w[EXECUTE] }
          end
          if name == Provisioner::AUDIT_ORDER_TRANSITION_RECEIPT_FUNCTION
            return { manifest.fetch(:application_owner) => %w[EXECUTE] }
          end
          if name == Provisioner::AUDIT_PAYMENT_SETTLEMENT_RECEIPT_FUNCTION
            return { manifest.fetch(:application_owner) => %w[EXECUTE] }
          end
          if name == Provisioner::AUDIT_BANK_SETTLEMENT_RECEIPT_FUNCTION
            return { manifest.fetch(:application_owner) => %w[EXECUTE] }
          end
          if Provisioner::AUDIT_PREPARATION_RECEIPT_FUNCTIONS.include?(name)
            return { manifest.fetch(:application_owner) => %w[EXECUTE] }
          end
          return { manifest.fetch(:runtime) => %w[EXECUTE] } if
            Provisioner::CATALOG_RUNTIME_FUNCTIONS.include?(name)
          if Provisioner::ORDER_RUNTIME_FUNCTIONS.include?(name) &&
              migration_applied?(Provisioner::POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)
            return { manifest.fetch(:runtime) => %w[EXECUTE] }
          end
          if name == "payment_order_cancellation_financial_snapshot"
            return {} unless migration_applied?(
              Provisioner::ORDER_CANCELLATION_FINANCIAL_SNAPSHOT_MIGRATION_VERSION
            )

            return { manifest.fetch(:runtime) => %w[EXECUTE] }
          end
          if Provisioner::PREPARATION_RUNTIME_FUNCTION_SIGNATURES.any? { |signature|
              signature.start_with?("public.#{name}(")
            }
            return {} unless migration_applied?(Provisioner::POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)

            return { manifest.fetch(:runtime) => %w[EXECUTE] }
          end
          if name == "preparation_create_settlement_handoff"
            return {} unless migration_applied?(
              Provisioner::POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION
            )

            return { manifest.fetch(:runtime) => %w[EXECUTE] }
          end
          if payment_runtime_function_signatures.any? { |signature|
              signature.start_with?("public.#{name}(")
            }
            return {} unless migration_applied?(Provisioner::POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION)

            return { manifest.fetch(:runtime) => %w[EXECUTE] }
          end
          if Provisioner::DAILY_CLOSING_RUNTIME_FUNCTION_SIGNATURE.start_with?("public.#{name}(")
            return {} unless migration_applied?(Provisioner::DAILY_CLOSING_MIGRATION_VERSION)

            return { manifest.fetch(:runtime) => %w[EXECUTE] }
          end
          worker_signatures = if migration_applied?(
            Provisioner::POS2E_AUTHORITY_COMPLETION_MIGRATION_VERSION
          )
            Provisioner::PREPARATION_COMPLETION_WORKER_FUNCTION_SIGNATURES
          elsif migration_applied?(
            Provisioner::POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION
          )
            Provisioner::PREPARATION_AUTHORITY_WORKER_FUNCTION_SIGNATURES
          else
            Provisioner::PREPARATION_WORKER_FUNCTION_SIGNATURES
          end
          if worker_signatures.any? { |signature|
              signature.start_with?("public.#{name}(")
            }
            return {} unless migration_applied?(Provisioner::POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)

            return { manifest.fetch(:preparation_worker) => %w[EXECUTE] }
          end
          if %w[audit_evidence_outcomes_well_formed audit_evidence_metadata_keys_well_formed].include?(name)
            return { manifest.fetch(:audit_function_owner) => %w[EXECUTE] }
          end

          {}
        end

        def payment_runtime_function_signatures
          return Provisioner::STAGE_B_PAYMENT_RUNTIME_FUNCTION_SIGNATURES if migration_applied?(
            Provisioner::STAGE_B_FINANCIAL_CONTROLS_MIGRATION_VERSION
          )
          return Provisioner::POS2F_ACTIVITY_RUNTIME_FUNCTION_SIGNATURES if migration_applied?(
            Provisioner::POS2F_ACTIVITY_MIGRATION_VERSION
          )
          return Provisioner::POS2F_REFUND_RUNTIME_FUNCTION_SIGNATURES if migration_applied?(
            Provisioner::POS2F_REFUND_AUTHORITY_MIGRATION_VERSION
          )
          return Provisioner::POS2F_BANK_RUNTIME_FUNCTION_SIGNATURES if migration_applied?(
            Provisioner::POS2F_BANK_SETTLEMENT_MIGRATION_VERSION
          )

          Provisioner::PAYMENT_RUNTIME_FUNCTION_SIGNATURES
        end

        def runtime_deletable_tables
          return [] unless migration_applied?(Provisioner::POS2D_COMMERCIAL_EVIDENCE_MIGRATION_VERSION)

          Provisioner::RUNTIME_DELETABLE_TABLES
        end

        def runtime_mutable_tables
          tables = Provisioner::BASE_RUNTIME_MUTABLE_TABLES.dup
          if migration_applied?(Provisioner::POS2E_FOUNDATION_MIGRATION_VERSION)
            tables.concat(%w[preparation_items preparation_tickets])
          end
          if migration_applied?(Provisioner::POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables -= %w[
              outbox_events preparation_dispatch_attempts preparation_dispatches
              preparation_items preparation_tickets
            ]
          end
          if migration_applied?(Provisioner::POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION)
            tables -= %w[payment_attempts payments]
          end
          if migration_applied?(Provisioner::PLATFORM_ADMINISTRATION_MIGRATION_VERSION)
            tables.concat(Provisioner::PLATFORM_ADMINISTRATION_RUNTIME_MUTABLE_TABLES)
            tables.concat(%w[branches brands brands])
          end
          if migration_applied?(Provisioner::PLATFORM_ADMINISTRATION_LIFECYCLE_MIGRATION_VERSION)
            tables.concat(Provisioner::PLATFORM_ADMINISTRATION_LIFECYCLE_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(Provisioner::PLATFORM_ROOT_PIN_TOTP_MIGRATION_VERSION)
            tables.concat(Provisioner::PLATFORM_ROOT_PIN_TOTP_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(Provisioner::BRAND_ACCOUNTS_AND_PERMISSIONS_MIGRATION_VERSION)
            tables.concat(Provisioner::BRAND_ACCOUNTS_AND_PERMISSIONS_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(Provisioner::OWNER_PASSWORD_ASSURANCE_MIGRATION_VERSION)
            tables.concat(Provisioner::OWNER_PASSWORD_ASSURANCE_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(Provisioner::BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION)
            tables.concat(Provisioner::BRAND_ROOTED_ARCHITECTURE_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(Provisioner::CASH_MANAGEMENT_MIGRATION_VERSION)
            tables.concat(%w[cash_drawers cash_sessions cash_handovers cash_discrepancies])
          end
          if migration_applied?(Provisioner::CASH_MANAGEMENT_CONTROLS_MIGRATION_VERSION)
            tables << "cash_movement_authorizations"
          end
          if migration_applied?(Provisioner::OPERATIONAL_RECOVERY_MIGRATION_VERSION)
            tables.concat(%w[order_cancellation_cases preparation_remakes])
          end
          if migration_applied?(Provisioner::BANK_BENEFICIARY_MIGRATION_VERSION)
            tables << "bank_transfer_beneficiary_configurations"
          end
          if migration_applied?(Provisioner::STAGE_C_FRONTLINE_OPERATIONS_MIGRATION_VERSION)
            tables.concat(Provisioner::STAGE_C_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(Provisioner::STAGE_D_INVENTORY_MIGRATION_VERSION)
            tables.concat(Provisioner::STAGE_D_RUNTIME_MUTABLE_TABLES)
          end
          if migration_applied?(Provisioner::STAGE_E_GROWTH_MIGRATION_VERSION)
            tables.concat(Provisioner::STAGE_E_RUNTIME_MUTABLE_TABLES)
          end
          tables
        end

        def runtime_update_only_tables
          return [] unless migration_applied?(Provisioner::POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)

          Provisioner::PREPARATION_RUNTIME_UPDATE_TABLES
        end

        def preparation_runtime_insert_tables
          return [] unless migration_applied?(Provisioner::POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
          return [] if migration_applied?(Provisioner::POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION)

          Provisioner::PREPARATION_RUNTIME_INSERT_TABLES
        end

        def preparation_worker_table_privileges
          Provisioner::PREPARATION_WORKER_INTAKE_TABLE_PRIVILEGES.reject do |table, _privileges|
            (table == "preparation_dispatch_quarantines" &&
              !migration_applied?(Provisioner::POS2E_DELIVERY_LEASE_MIGRATION_VERSION)) ||
              (table == "preparation_dispatch_attempts" && migration_applied?(
                Provisioner::POS2E_AUTHORITY_COMPLETION_MIGRATION_VERSION
              ))
          end
        end

        def runtime_append_only_tables
          tables = []
          if migration_applied?(Provisioner::POS2D_COMMERCIAL_EVIDENCE_MIGRATION_VERSION)
            tables << "order_operation_receipts"
            if migration_applied?(Provisioner::POS2D_REPRICING_EVIDENCE_MIGRATION_VERSION) &&
                !migration_applied?(Provisioner::POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)
              tables << "order_repricing_acceptances"
            end
            if migration_applied?(Provisioner::POS2E_EXECUTION_EVIDENCE_MIGRATION_VERSION)
              tables << "preparation_execution_receipts"
            end
          end
          if migration_applied?(Provisioner::PLATFORM_ADMINISTRATION_MIGRATION_VERSION)
            tables.concat(Provisioner::PLATFORM_ADMINISTRATION_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(Provisioner::PLATFORM_ROOT_MANAGED_DEVICE_MIGRATION_VERSION)
            tables.concat(Provisioner::PLATFORM_ROOT_MANAGED_DEVICE_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(Provisioner::BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION)
            tables.concat(Provisioner::BRAND_ROOTED_ARCHITECTURE_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(Provisioner::CASH_MANAGEMENT_MIGRATION_VERSION)
            tables.concat(%w[cash_movements cash_counts])
          end
          if migration_applied?(Provisioner::OPERATIONAL_RECOVERY_MIGRATION_VERSION)
            tables.concat(%w[
              order_operational_case_events preparation_cancellation_fences
              preparation_cancellation_consequences
            ])
          end
          if migration_applied?(Provisioner::DAILY_CLOSING_MIGRATION_VERSION)
            tables << "daily_closing_reports"
          end
          if migration_applied?(Provisioner::STAGE_C_FRONTLINE_OPERATIONS_MIGRATION_VERSION)
            tables.concat(Provisioner::STAGE_C_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(Provisioner::STAGE_D_INVENTORY_MIGRATION_VERSION)
            tables.concat(Provisioner::STAGE_D_RUNTIME_APPEND_ONLY_TABLES)
          end
          if migration_applied?(Provisioner::STAGE_E_GROWTH_MIGRATION_VERSION)
            tables.concat(Provisioner::STAGE_E_RUNTIME_APPEND_ONLY_TABLES)
          end
          tables
        end

        def runtime_read_only_tables
          tables = Provisioner::BASE_RUNTIME_READ_ONLY_TABLES.dup
          if migration_applied?(Provisioner::POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables << "order_repricing_acceptances"
          end
          if migration_applied?(Provisioner::POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables.concat(Provisioner::PREPARATION_RUNTIME_READ_TABLES)
          end
          if migration_applied?(Provisioner::POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION)
            tables.concat(%w[payment_attempts payments])
          end
          if migration_applied?(Provisioner::PLATFORM_ADMINISTRATION_MIGRATION_VERSION)
            tables -= %w[branches brands brands]
          end
          if migration_applied?(Provisioner::BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION)
            tables.concat(Provisioner::BRAND_ROOTED_ARCHITECTURE_RUNTIME_READ_ONLY_TABLES)
          end
          if migration_applied?(Provisioner::PLATFORM_ROOT_MANAGED_DEVICE_MIGRATION_VERSION)
            tables.concat(Provisioner::PLATFORM_ROOT_MANAGED_DEVICE_RUNTIME_READ_ONLY_TABLES)
          end
          tables
        end

        def application_private_tables
          tables = Provisioner::BASE_APPLICATION_PRIVATE_TABLES.dup
          if migration_applied?(Provisioner::PREPARATION_VISIBILITY_RECOVERY_MIGRATION_VERSION)
            tables.concat(Provisioner::PREPARATION_VISIBILITY_APPLICATION_PRIVATE_TABLES)
          end
          if migration_applied?(Provisioner::POS2D_PERMANENT_IDENTITY_MIGRATION_VERSION)
            tables << "order_item_ownerships"
          end
          if migration_applied?(Provisioner::POS2D_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables.concat(%w[
              order_commercial_transition_attempts order_commercial_transition_contexts
            ])
          end
          if migration_applied?(Provisioner::POS2E_TRANSITION_CONTRACT_MIGRATION_VERSION)
            tables.concat(%w[preparation_delivery_contexts preparation_transition_contexts])
          end
          if migration_applied?(Provisioner::POS2E_AUTHORITY_BOUNDARY_MIGRATION_VERSION)
            tables << "preparation_settlement_contexts"
          end
          if migration_applied?(Provisioner::POS2E_AUTHORITY_COMPLETION_MIGRATION_VERSION)
            tables << "preparation_dispatch_failure_evidence"
          end
          if migration_applied?(Provisioner::POS2E_PAYMENT_AUTHORITY_MIGRATION_VERSION)
            tables << "payment_settlement_transition_contexts"
          end
          if migration_applied?(Provisioner::POS2F_RECONCILIATION_MIGRATION_VERSION)
            tables.concat(%w[
              payment_reconciliation_cases payment_reconciliation_decisions
              payment_reconciliation_evidence
            ])
          end
          if migration_applied?(Provisioner::POS2F_REFUND_FOUNDATION_MIGRATION_VERSION)
            tables.concat(%w[
              payment_refund_approvals payment_refund_execution_attempts payment_refunds
            ])
          end
          if migration_applied?(Provisioner::STAGE_B_FINANCIAL_CONTROLS_MIGRATION_VERSION)
            tables << "payment_reconciliation_beneficiary_contexts"
          end
          if migration_applied?(Provisioner::BRAND_ROOTED_ARCHITECTURE_MIGRATION_VERSION)
            tables.concat(Provisioner::BRAND_ROOTED_ARCHITECTURE_APPLICATION_PRIVATE_TABLES)
          end
          if migration_applied?(Provisioner::PERMISSION_PROFILE_AUTHORITY_CONTRACT_MIGRATION_VERSION)
            tables.concat(Provisioner::PERMISSION_PROFILE_AUTHORITY_APPLICATION_PRIVATE_TABLES)
          end
          if migration_applied?(Provisioner::BRAND_OWNER_OPERATIONAL_AUTHORITY_MIGRATION_VERSION)
            tables << "operational_actor_references"
          end
          if migration_applied?(Provisioner::ORDER_CANCELLATION_PROTOCOL_MIGRATION_VERSION)
            tables << "order_cancellation_transition_contexts"
          end
          if migration_applied?(Provisioner::INACTIVE_PERMISSION_GRANT_RECONCILIATION_MIGRATION_VERSION)
            tables << "deprecated_permission_grant_evidence"
          end
          tables
        end

        def migration_applied?(version)
          connection.exec_params(
            "SELECT EXISTS (SELECT 1 FROM public.schema_migrations WHERE version = $1)",
            [ version ]
          ).getvalue(0, 0) == "t"
        end
      end
    end
  end
end
