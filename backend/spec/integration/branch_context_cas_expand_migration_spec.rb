require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Branch context CAS expand migration", :b2_database do
  self.use_transactional_tests = false

  CAS_PRE_MIGRATION_VERSION = "20261217136000"
  CAS_MIGRATION_VERSION = "20261217137000"
  LEGACY_SIGNATURE =
    "public.identity_select_workforce_branch(uuid,varchar,uuid)"
  CAS_SIGNATURE =
    "public.identity_compare_and_select_workforce_branch(uuid,varchar,uuid,integer)"

  it "keeps both populated protocols and grants only the intended runtime role" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: CAS_PRE_MIGRATION_VERSION)
      expect(identity_functions(database)).to include(a_string_starting_with("identity_select_workforce_branch("))
      evidence = seed_workforce_authority(database)
      expect(select_with_legacy_protocol(database, evidence, evidence.fetch(:first_membership_id)))
        .to eq("t")

      prefix = "afcas#{Process.pid}#{SecureRandom.hex(3)}"
      runtime_role = "#{prefix}_runtime"
      unrelated_role = "#{prefix}_unrelated"
      database.track_owned_roles!(runtime_role, unrelated_role)
      database.execute("CREATE ROLE #{runtime_role} NOLOGIN; CREATE ROLE #{unrelated_role} NOLOGIN")
      previous_prefix = ENV["AFTER_FOUR_DATABASE_ROLE_PREFIX"]
      ENV["AFTER_FOUR_DATABASE_ROLE_PREFIX"] = prefix

      database.migrate_up!(version: CAS_MIGRATION_VERSION)

      expect(database.query_value("SELECT to_regprocedure('#{LEGACY_SIGNATURE}') IS NOT NULL"))
        .to eq("t")
      expect(database.query_value("SELECT to_regprocedure('#{CAS_SIGNATURE}') IS NOT NULL"))
        .to eq("t")
      expect(public_execute(database, CAS_SIGNATURE)).to eq("f")
      expect(role_execute(database, runtime_role, CAS_SIGNATURE)).to eq("t")
      expect(role_execute(database, unrelated_role, CAS_SIGNATURE)).to eq("f")

      expect(select_with_legacy_protocol(database, evidence, evidence.fetch(:second_membership_id)))
        .to eq("t")
      first_cas = select_with_cas_protocol(
        database, evidence, evidence.fetch(:first_membership_id), expected_version: 0
      )
      expect(first_cas).to include("selection_status" => "selected", "branch_context_version" => "1")
      stale_cas = select_with_cas_protocol(
        database, evidence, evidence.fetch(:second_membership_id), expected_version: 0
      )
      expect(stale_cas).to include("selection_status" => "stale", "branch_context_version" => "1")
    ensure
      ENV["AFTER_FOUR_DATABASE_ROLE_PREFIX"] = previous_prefix
    end
  end

  private

  def public_execute(database, signature)
    database.query_value(<<~SQL)
      SELECT COALESCE(bool_or(acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'), false)
      FROM pg_proc AS functions
      CROSS JOIN LATERAL aclexplode(COALESCE(
        functions.proacl,
        acldefault('f', functions.proowner)
      )) AS acl
      WHERE functions.oid = '#{signature}'::regprocedure
    SQL
  end

  def role_execute(database, role, signature)
    database.query_value(
      "SELECT has_function_privilege('#{role}', '#{signature}', 'EXECUTE')"
    )
  end

  def seed_workforce_authority(database)
    database.with_active_record_connection do
      brand = create(:brand_record)
      first_branch = create(:branch_record, brand:)
      second_branch = create(:branch_record, brand:)
      user = create(:identity_user_record, brand_id: brand.id)
      first_membership = create_permission_profile_membership(user:, branch: first_branch)
      second_membership = create_permission_profile_membership(user:, branch: second_branch)
      secret = SecureRandom.urlsafe_base64(48)
      now = Time.current
      session_id = SecureRandom.uuid
      ActiveRecord::Base.connection.raw_connection.exec_params(
        <<~SQL,
          INSERT INTO public.authentication_sessions (
            id, user_id, secret_verifier_digest, csrf_verifier_digest,
            authenticated_at, last_seen_at, idle_expires_at, absolute_expires_at,
            brand_id, security_version, created_at, updated_at
          ) VALUES ($1, $2, $3, $4, $5, $5, $6, $7, $8, $9, $5, $5)
        SQL
        [
          session_id, user.id, Digest::SHA256.hexdigest(secret),
          Digest::SHA256.hexdigest(SecureRandom.urlsafe_base64(32)), now,
          now + 30.minutes, now + 8.hours, brand.id, user.security_version
        ]
      )
      {
        session_id:,
        secret:,
        first_membership_id: first_membership.id,
        second_membership_id: second_membership.id
      }
    end
  end

  def select_with_legacy_protocol(database, evidence, membership_id)
    database.query_value(<<~SQL)
      SELECT public.identity_select_workforce_branch(
        '#{evidence.fetch(:session_id)}'::uuid,
        '#{evidence.fetch(:secret)}'::varchar,
        '#{membership_id}'::uuid
      )
    SQL
  end

  def select_with_cas_protocol(database, evidence, membership_id, expected_version:)
    database.execute(<<~SQL).first
      SELECT * FROM public.identity_compare_and_select_workforce_branch(
        '#{evidence.fetch(:session_id)}'::uuid,
        '#{evidence.fetch(:secret)}'::varchar,
        '#{membership_id}'::uuid,
        #{Integer(expected_version)}
      )
    SQL
  end

  def identity_functions(database)
    database.execute(<<~SQL).map { |row| row.values.join("(") }
      SELECT proname, pg_get_function_identity_arguments(oid)
      FROM pg_proc
      WHERE proname LIKE 'identity_%branch%'
      ORDER BY proname
    SQL
  end
end
