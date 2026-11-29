# frozen_string_literal: true

class EnableBtreeGistForWorkforceAssignments < ActiveRecord::Migration[8.1]
  EXTENSION = "btree_gist"
  VERSION = "1.8"
  SCHEMA = "public"

  def up
    execute <<~SQL
      DO $migration$
      DECLARE
        available_count integer;
      BEGIN
        IF current_setting('server_version_num')::integer <> 180007 THEN
          RAISE EXCEPTION 'POS-2A B2 requires PostgreSQL 18.7 (server_version_num 180007)';
        END IF;
        IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'btree_gist') THEN
          RAISE EXCEPTION 'btree_gist already exists; migration-owned policy forbids adoption';
        END IF;
        SELECT count(*) INTO available_count
          FROM pg_available_extension_versions
         WHERE name = 'btree_gist' AND version = '1.8' AND trusted;
        IF available_count <> 1 THEN
          RAISE EXCEPTION 'exact trusted btree_gist version 1.8 is unavailable';
        END IF;
        IF has_schema_privilege('public', 'USAGE') IS NOT TRUE
           OR has_schema_privilege('public', 'CREATE') IS NOT TRUE
           OR has_database_privilege(current_database(), 'CREATE') IS NOT TRUE THEN
          RAISE EXCEPTION 'migration principal lacks required database/schema privileges';
        END IF;
        IF EXISTS (
          SELECT 1 FROM aclexplode(
            COALESCE(
              (SELECT nspacl FROM pg_namespace WHERE nspname = 'public'),
              acldefault('n', (SELECT nspowner FROM pg_namespace WHERE nspname = 'public'))
            )
          ) acl
          WHERE acl.grantee = 0 AND acl.privilege_type = 'CREATE'
        ) THEN
          RAISE EXCEPTION 'PUBLIC CREATE on schema public is forbidden';
        END IF;
      END
      $migration$;
    SQL

    execute "CREATE EXTENSION btree_gist WITH SCHEMA public VERSION '1.8'"

    execute <<~SQL
      DO $migration$
      DECLARE
        extension_owner name;
        uuid_gist_count integer;
      BEGIN
        SELECT r.rolname INTO extension_owner
          FROM pg_extension e
          JOIN pg_namespace n ON n.oid = e.extnamespace
          JOIN pg_roles r ON r.oid = e.extowner
         WHERE e.extname = 'btree_gist'
           AND e.extversion = '1.8'
           AND n.nspname = 'public';
        IF extension_owner IS DISTINCT FROM current_user THEN
          RAISE EXCEPTION 'btree_gist owner/schema/version verification failed';
        END IF;
        SELECT count(*) INTO uuid_gist_count
          FROM pg_opclass opc
          JOIN pg_namespace opc_ns ON opc_ns.oid = opc.opcnamespace
          JOIN pg_am am ON am.oid = opc.opcmethod
          JOIN pg_opfamily opf ON opf.oid = opc.opcfamily
          JOIN pg_namespace opf_ns ON opf_ns.oid = opf.opfnamespace
          JOIN pg_depend opc_dep
            ON opc_dep.classid = 'pg_opclass'::regclass
           AND opc_dep.objid = opc.oid
           AND opc_dep.refclassid = 'pg_extension'::regclass
           AND opc_dep.deptype = 'e'
          JOIN pg_extension e ON e.oid = opc_dep.refobjid
          JOIN pg_depend opf_dep
            ON opf_dep.classid = 'pg_opfamily'::regclass
           AND opf_dep.objid = opf.oid
           AND opf_dep.refclassid = 'pg_extension'::regclass
           AND opf_dep.refobjid = e.oid
           AND opf_dep.deptype = 'e'
          JOIN pg_amop amop
            ON amop.amopfamily = opf.oid
           AND amop.amopmethod = am.oid
           AND amop.amoplefttype = 'uuid'::regtype
           AND amop.amoprighttype = 'uuid'::regtype
           AND amop.amopstrategy = 3
           AND amop.amoppurpose = 's'
          JOIN pg_operator opr ON opr.oid = amop.amopopr
          JOIN pg_namespace opr_ns ON opr_ns.oid = opr.oprnamespace
         WHERE opc_ns.nspname = 'public'
           AND opc.opcname = 'gist_uuid_ops'
           AND am.amname = 'gist'
           AND opc.opcintype = 'uuid'::regtype
           AND opc.opcdefault
           AND opf_ns.nspname = 'public'
           AND opf.opfname = 'gist_uuid_ops'
           AND e.extname = 'btree_gist'
           AND e.extversion = '1.8'
           AND opr_ns.nspname = 'pg_catalog'
           AND opr.oprname = '='
           AND opr.oprleft = 'uuid'::regtype
           AND opr.oprright = 'uuid'::regtype;
        IF uuid_gist_count <> 1 THEN
          RAISE EXCEPTION 'btree_gist UUID GiST operator class is unavailable';
        END IF;
      END
      $migration$;
    SQL
  end

  def down
    execute <<~SQL
      DO $migration$
      DECLARE extension_owner name;
      BEGIN
        IF to_regclass('public.employee_branch_assignments') IS NOT NULL THEN
          RAISE EXCEPTION 'assignment relation still exists';
        END IF;
        SELECT r.rolname INTO extension_owner
          FROM pg_extension e
          JOIN pg_namespace n ON n.oid = e.extnamespace
          JOIN pg_roles r ON r.oid = e.extowner
         WHERE e.extname = 'btree_gist'
           AND e.extversion = '1.8'
           AND n.nspname = 'public';
        IF extension_owner IS DISTINCT FROM current_user THEN
          RAISE EXCEPTION 'extension ownership/version/schema is ambiguous';
        END IF;
      END
      $migration$;
    SQL
    execute "DROP EXTENSION btree_gist RESTRICT"
  rescue ActiveRecord::StatementInvalid => error
    raise ActiveRecord::IrreversibleMigration, error.message
  end
end
