module Platform
  module DatabaseSecurity
    module Infrastructure
      class Inventory
        def initialize(connection:, manifest:)
          @connection = connection
          @manifest = manifest
        end

        def snapshot
          {
            "database" => database_identity,
            "roles" => roles,
            "memberships" => memberships,
            "database_acl" => database_acl,
            "schemas" => schemas,
            "relations" => relations,
            "column_privileges" => column_privileges,
            "functions" => functions,
            "default_privileges" => default_privileges
          }
        end

        private

        attr_reader :connection, :manifest

        def database_identity
          connection.exec(<<~SQL).first
            SELECT databases.datname AS name, current_setting('server_version') AS server_version,
                   owners.rolname AS owner, session_user, current_user
            FROM pg_database AS databases
            JOIN pg_roles AS owners ON owners.oid = databases.datdba
            WHERE databases.datname = current_database()
          SQL
        end

        def roles
          query(<<~SQL, manifest.roles.values)
            SELECT rolname, rolcanlogin::text, rolinherit::text, rolsuper::text,
                   rolcreatedb::text, rolcreaterole::text, rolreplication::text,
                   rolbypassrls::text, rolconnlimit::text,
                   COALESCE(array_to_string(rolconfig, ','), '') AS settings,
                   COALESCE((
                     SELECT array_to_string(database_settings.setconfig, ',')
                     FROM pg_db_role_setting AS database_settings
                     JOIN pg_database AS databases ON databases.oid = database_settings.setdatabase
                     WHERE database_settings.setrole = pg_roles.oid
                       AND databases.datname = current_database()
                   ), '') AS database_settings
            FROM pg_roles
            WHERE rolname = ANY($1::name[])
            ORDER BY rolname
          SQL
        end

        def memberships
          query(<<~SQL, manifest.roles.values)
            SELECT member_role.rolname AS member, granted_role.rolname AS granted_role,
                   memberships.inherit_option::text, memberships.set_option::text,
                   memberships.admin_option::text
            FROM pg_auth_members AS memberships
            JOIN pg_roles AS member_role ON member_role.oid = memberships.member
            JOIN pg_roles AS granted_role ON granted_role.oid = memberships.roleid
            WHERE member_role.rolname = ANY($1::name[])
               OR granted_role.rolname = ANY($1::name[])
            ORDER BY member_role.rolname, granted_role.rolname
          SQL
        end

        def database_acl
          connection.exec_params(<<~SQL, [ connection.db ]).map(&:to_h)
            SELECT COALESCE(grantees.rolname, 'PUBLIC') AS grantee,
                   privileges.privilege_type, privileges.is_grantable::text
            FROM pg_database AS databases
            CROSS JOIN LATERAL aclexplode(
              COALESCE(databases.datacl, acldefault('d', databases.datdba))
            ) AS privileges
            LEFT JOIN pg_roles AS grantees ON grantees.oid = privileges.grantee
            WHERE databases.datname = $1
            ORDER BY grantee, privilege_type
          SQL
        end

        def schemas
          query(<<~SQL, %w[public restore_control])
            SELECT namespaces.nspname AS schema, owners.rolname AS owner,
                   CASE WHEN privileges.grantee IS NULL THEN ''
                        ELSE COALESCE(grantees.rolname, 'PUBLIC') END AS grantee,
                   privileges.privilege_type, privileges.is_grantable::text
            FROM pg_namespace AS namespaces
            JOIN pg_roles AS owners ON owners.oid = namespaces.nspowner
            LEFT JOIN LATERAL aclexplode(
              COALESCE(namespaces.nspacl, acldefault('n', namespaces.nspowner))
            ) AS privileges ON TRUE
            LEFT JOIN pg_roles AS grantees ON grantees.oid = privileges.grantee
            WHERE namespaces.nspname = ANY($1::name[])
            ORDER BY schema, grantee, privilege_type
          SQL
        end

        def relations
          query(<<~SQL, %w[public restore_control])
            SELECT namespaces.nspname AS schema, classes.relname AS name,
                   classes.relkind::text AS kind, owners.rolname AS owner,
                   CASE WHEN privileges.grantee IS NULL THEN ''
                        ELSE COALESCE(grantees.rolname, 'PUBLIC') END AS grantee,
                   privileges.privilege_type, privileges.is_grantable::text
            FROM pg_class AS classes
            JOIN pg_namespace AS namespaces ON namespaces.oid = classes.relnamespace
            JOIN pg_roles AS owners ON owners.oid = classes.relowner
            LEFT JOIN LATERAL aclexplode(
              COALESCE(classes.relacl, acldefault(
                CASE classes.relkind WHEN 'S' THEN 'S'::"char" ELSE 'r'::"char" END,
                classes.relowner
              ))
            ) AS privileges ON TRUE
            LEFT JOIN pg_roles AS grantees ON grantees.oid = privileges.grantee
            WHERE namespaces.nspname = ANY($1::name[])
              AND classes.relkind IN ('r', 'p', 'S', 'v', 'm', 'f')
            ORDER BY schema, name, grantee, privilege_type
          SQL
        end

        def column_privileges
          query(<<~SQL, %w[public restore_control])
            SELECT namespaces.nspname AS schema, classes.relname AS name,
                   attributes.attname AS column_name,
                   COALESCE(grantees.rolname, 'PUBLIC') AS grantee,
                   privileges.privilege_type, privileges.is_grantable::text
            FROM pg_attribute AS attributes
            JOIN pg_class AS classes ON classes.oid = attributes.attrelid
            JOIN pg_namespace AS namespaces ON namespaces.oid = classes.relnamespace
            CROSS JOIN LATERAL aclexplode(attributes.attacl) AS privileges
            LEFT JOIN pg_roles AS grantees ON grantees.oid = privileges.grantee
            WHERE namespaces.nspname = ANY($1::name[])
              AND classes.relkind IN ('r', 'p', 'v', 'm', 'f')
              AND attributes.attnum > 0
              AND NOT attributes.attisdropped
            ORDER BY schema, name, column_name, grantee, privilege_type
          SQL
        end

        def functions
          query(<<~SQL, %w[public restore_control])
            SELECT namespaces.nspname AS schema,
                   procedures.proname AS name,
                   pg_get_function_identity_arguments(procedures.oid) AS arguments,
                   format('%I.%I(%s)', namespaces.nspname, procedures.proname,
                          pg_get_function_identity_arguments(procedures.oid)) AS identity,
                   owners.rolname AS owner, procedures.prosecdef::text AS security_definer,
                   COALESCE(array_to_string(procedures.proconfig, ','), '') AS settings,
                   CASE WHEN privileges.grantee IS NULL THEN ''
                        ELSE COALESCE(grantees.rolname, 'PUBLIC') END AS grantee,
                   privileges.privilege_type, privileges.is_grantable::text
            FROM pg_proc AS procedures
            JOIN pg_namespace AS namespaces ON namespaces.oid = procedures.pronamespace
            JOIN pg_roles AS owners ON owners.oid = procedures.proowner
            LEFT JOIN LATERAL aclexplode(
              COALESCE(procedures.proacl, acldefault('f', procedures.proowner))
            ) AS privileges ON TRUE
            LEFT JOIN pg_roles AS grantees ON grantees.oid = privileges.grantee
            WHERE namespaces.nspname = ANY($1::name[])
              AND NOT EXISTS (
                SELECT 1 FROM pg_depend AS dependencies
                WHERE dependencies.classid = 'pg_proc'::regclass
                  AND dependencies.objid = procedures.oid AND dependencies.deptype = 'e'
              )
            ORDER BY schema, name, arguments, grantee, privilege_type
          SQL
        end

        def default_privileges
          query(<<~SQL, manifest.owners.values)
            SELECT owners.rolname AS owner,
                   COALESCE(namespaces.nspname, '*') AS schema,
                   defaults.defaclobjtype::text AS object_type,
                   COALESCE(grantees.rolname, 'PUBLIC') AS grantee,
                   privileges.privilege_type, privileges.is_grantable::text
            FROM pg_default_acl AS defaults
            JOIN pg_roles AS owners ON owners.oid = defaults.defaclrole
            LEFT JOIN pg_namespace AS namespaces ON namespaces.oid = defaults.defaclnamespace
            CROSS JOIN LATERAL aclexplode(defaults.defaclacl) AS privileges
            LEFT JOIN pg_roles AS grantees ON grantees.oid = privileges.grantee
            WHERE owners.rolname = ANY($1::name[])
            ORDER BY owner, schema, object_type, grantee, privilege_type
          SQL
        end

        def query(sql, values)
          connection.exec_params(sql, [ encode_array(values) ]).map(&:to_h)
        end

        def encode_array(values)
          "{#{values.join(',')}}"
        end
      end
    end
  end
end
