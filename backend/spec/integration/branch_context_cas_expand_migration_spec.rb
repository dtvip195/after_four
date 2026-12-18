require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Branch context CAS expand migration", :b2_database do
  self.use_transactional_tests = false

  CAS_PRE_MIGRATION_VERSION = "20261217136000"
  CAS_MIGRATION_VERSION = "20261217137000"
  MIXED_VERSION_CLOCK_MIGRATION_VERSION = "20261217137400"
  LEGACY_SIGNATURE =
    "public.identity_select_workforce_branch(uuid,varchar,uuid)"
  CAS_SIGNATURE =
    "public.identity_compare_and_select_workforce_branch(uuid,varchar,uuid,integer)"
  WORKFORCE_TRIGGER_SIGNATURE =
    "public.identity_enforce_workforce_branch_context_version()"
  OWNER_TRIGGER_SIGNATURE =
    "public.identity_enforce_owner_branch_context_version()"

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
      database.migrate_up!(version: MIXED_VERSION_CLOCK_MIGRATION_VERSION)

      expect(database.query_value("SELECT to_regprocedure('#{LEGACY_SIGNATURE}') IS NOT NULL"))
        .to eq("t")
      expect(database.query_value("SELECT to_regprocedure('#{CAS_SIGNATURE}') IS NOT NULL"))
        .to eq("t")
      expect(public_execute(database, CAS_SIGNATURE)).to eq("f")
      expect(role_execute(database, runtime_role, CAS_SIGNATURE)).to eq("t")
      expect(role_execute(database, unrelated_role, CAS_SIGNATURE)).to eq("f")
      expect(public_execute(database, LEGACY_SIGNATURE)).to eq("f")
      expect(role_execute(database, runtime_role, LEGACY_SIGNATURE)).to eq("t")
      expect(role_execute(database, unrelated_role, LEGACY_SIGNATURE)).to eq("f")
      [ WORKFORCE_TRIGGER_SIGNATURE, OWNER_TRIGGER_SIGNATURE ].each do |signature|
        expect(public_execute(database, signature)).to eq("f")
        expect(role_execute(database, runtime_role, signature)).to eq("f")
        expect(role_execute(database, unrelated_role, signature)).to eq("f")
      end

      expect(select_with_legacy_protocol(database, evidence, evidence.fetch(:second_membership_id)))
        .to eq("t")
      expect(workforce_context(database, evidence.fetch(:session_id))).to include(
        "workforce_branch_membership_id" => evidence.fetch(:second_membership_id),
        "branch_context_version" => "1"
      )
      first_cas = select_with_cas_protocol(
        database, evidence, evidence.fetch(:first_membership_id), expected_version: 0
      )
      expect(first_cas).to include(
        "selection_status" => "stale",
        "branch_context_version" => "1",
        "selected_membership_id" => evidence.fetch(:second_membership_id)
      )
      selected_cas = select_with_cas_protocol(
        database, evidence, evidence.fetch(:first_membership_id), expected_version: 1
      )
      expect(selected_cas).to include(
        "selection_status" => "selected", "branch_context_version" => "2"
      )

      owner = seed_owner_authority(database)
      update_owner_with_legacy_protocol(
        database, owner.fetch(:session_id), owner.fetch(:first_branch_id)
      )
      expect(owner_context(database, owner.fetch(:session_id))).to include(
        "selected_branch_id" => owner.fetch(:first_branch_id),
        "branch_context_version" => "1"
      )
      update_owner_with_current_protocol(
        database, owner.fetch(:session_id), owner.fetch(:second_branch_id)
      )
      expect(owner_context(database, owner.fetch(:session_id))).to include(
        "selected_branch_id" => owner.fetch(:second_branch_id),
        "branch_context_version" => "2"
      )
      expect do
        database.execute(
          <<~SQL,
            UPDATE public.owner_authentication_sessions
            SET selected_branch_id = $2,
                branch_context_version = branch_context_version + 2
            WHERE id = $1
          SQL
          [ owner.fetch(:session_id), owner.fetch(:first_branch_id) ]
        )
      end.to raise_error(PG::CheckViolation, /owner_sessions_branch_context_version_step/)
    ensure
      ENV["AFTER_FOUR_DATABASE_ROLE_PREFIX"] = previous_prefix
    end
  end

  it "serializes deterministic legacy and CAS interleavings through one version clock" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: CAS_PRE_MIGRATION_VERSION)
      evidence = seed_workforce_authority(database)
      database.migrate_up!(version: CAS_MIGRATION_VERSION)
      database.migrate_up!(version: MIXED_VERSION_CLOCK_MIGRATION_VERSION)

      legacy_first = interleave_branch_selections(
        database:,
        evidence:,
        first: :legacy,
        first_membership_id: evidence.fetch(:first_membership_id),
        second: :cas,
        second_membership_id: evidence.fetch(:second_membership_id),
        expected_version: 0
      )
      expect(legacy_first.fetch(:first)).to eq("t")
      expect(legacy_first.fetch(:second)).to include(
        "selection_status" => "stale",
        "branch_context_version" => "1",
        "selected_membership_id" => evidence.fetch(:first_membership_id)
      )

      cas_first = interleave_branch_selections(
        database:,
        evidence:,
        first: :cas,
        first_membership_id: evidence.fetch(:second_membership_id),
        second: :legacy,
        second_membership_id: evidence.fetch(:first_membership_id),
        expected_version: 1
      )
      expect(cas_first.fetch(:first)).to include(
        "selection_status" => "selected", "branch_context_version" => "2"
      )
      expect(cas_first.fetch(:second)).to eq("t")
      expect(workforce_context(database, evidence.fetch(:session_id))).to include(
        "workforce_branch_membership_id" => evidence.fetch(:first_membership_id),
        "branch_context_version" => "3"
      )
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

  def seed_owner_authority(database)
    database.with_active_record_connection do
      brand = create(:brand_record)
      first_branch = create(:branch_record, brand:)
      second_branch = create(:branch_record, brand:)
      owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
        owner_code: "mixed-version-owner-#{SecureRandom.hex(4)}",
        display_name: "Mixed Version Owner",
        status: "active",
        activated_at: Time.current
      )
      assignment = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
        owner_identity: owner,
        brand_id: brand.id,
        status: "active",
        assigned_at: Time.current,
        assigned_by_type: "system_migration",
        assigned_by_id: SecureRandom.uuid
      )
      session = Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord.create!(
        owner_identity: owner,
        owner_brand_assignment: assignment,
        brand_id: brand.id,
        authentication_method: "password",
        secret_verifier_digest: "a" * 64,
        csrf_verifier_digest: "b" * 64,
        authenticated_at: Time.current,
        last_seen_at: Time.current,
        idle_expires_at: 30.minutes.from_now,
        absolute_expires_at: 8.hours.from_now,
        security_version: owner.security_version
      )
      {
        session_id: session.id,
        first_branch_id: first_branch.id,
        second_branch_id: second_branch.id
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

  def update_owner_with_legacy_protocol(database, session_id, branch_id)
    database.execute(
      "UPDATE public.owner_authentication_sessions SET selected_branch_id = $2 WHERE id = $1",
      [ session_id, branch_id ]
    )
  end

  def update_owner_with_current_protocol(database, session_id, branch_id)
    database.execute(
      <<~SQL,
        UPDATE public.owner_authentication_sessions
        SET selected_branch_id = $2,
            branch_context_version = branch_context_version + 1
        WHERE id = $1
      SQL
      [ session_id, branch_id ]
    )
  end

  def owner_context(database, session_id)
    database.execute(
      <<~SQL,
        SELECT selected_branch_id, branch_context_version
        FROM public.owner_authentication_sessions
        WHERE id = $1
      SQL
      [ session_id ]
    ).first
  end

  def interleave_branch_selections(
    database:, evidence:, first:, first_membership_id:, second:, second_membership_id:,
    expected_version:
  )
    result = {}
    database.with_sql_connection do |first_connection|
      first_connection.exec("BEGIN")
      first_connection.exec_params(
        "SELECT 1 FROM public.authentication_sessions WHERE id = $1 FOR UPDATE",
        [ evidence.fetch(:session_id) ]
      )
      started = Queue.new
      second_thread = Thread.new do
        database.with_sql_connection do |second_connection|
          started << second_connection.backend_pid
          execute_protocol(
            second_connection, second, evidence, second_membership_id, expected_version
          )
        end
      end
      wait_for_row_lock(database, started.pop)
      result[:first] = execute_protocol(
        first_connection, first, evidence, first_membership_id, expected_version
      )
      first_connection.exec("COMMIT")
      result[:second] = second_thread.value
    rescue StandardError
      first_connection.exec("ROLLBACK") unless first_connection.transaction_status == PG::PQTRANS_IDLE
      raise
    end
    result
  end

  def execute_protocol(connection, protocol, evidence, membership_id, expected_version)
    if protocol == :legacy
      return connection.exec_params(
        "SELECT public.identity_select_workforce_branch($1::uuid, $2::varchar, $3::uuid)",
        [ evidence.fetch(:session_id), evidence.fetch(:secret), membership_id ]
      ).getvalue(0, 0)
    end

    connection.exec_params(
      <<~SQL,
        SELECT * FROM public.identity_compare_and_select_workforce_branch(
          $1::uuid, $2::varchar, $3::uuid, $4::integer
        )
      SQL
      [ evidence.fetch(:session_id), evidence.fetch(:secret), membership_id, expected_version ]
    ).first
  end

  def wait_for_row_lock(database, backend_pid)
    100.times do
      waiting = database.query_value(<<~SQL)
        SELECT wait_event_type = 'Lock'
        FROM pg_catalog.pg_stat_activity
        WHERE pid = #{Integer(backend_pid)}
      SQL
      return if waiting == "t"

      sleep 0.01
    end
    raise "Concurrent Branch selection did not wait on the session row lock"
  end

  def workforce_context(database, session_id)
    database.execute(
      <<~SQL,
        SELECT workforce_branch_membership_id, branch_context_version
        FROM public.authentication_sessions
        WHERE id = $1
      SQL
      [ session_id ]
    ).first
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
