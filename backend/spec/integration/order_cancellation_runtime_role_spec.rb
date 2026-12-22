require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Order cancellation through the provisioned application runtime role", :b2_database do
  self.use_transactional_tests = false

  it "rejects direct SQL and fabricated evidence while allowing the bound application protocol" do
    DisposableMigrationDatabase.open do |database|
      database.load_structure!
      database.migrate!
      fixture = database.with_active_record_connection { create_fixture }
      manifest = provision_database_security!(database)

      database.with_active_record_connection do
        connection = ActiveRecord::Base.connection
        runtime_role = manifest.fetch(:runtime)

        as_runtime(connection, runtime_role) do
          expect_direct_cancellation_rejected(connection, fixture.fetch(:direct_order_id))
          expect_fabricated_evidence_rejected(connection, fixture)
          expect_invalid_actor_and_branch_rejected(connection, fixture)
          execute_valid_cancellation(fixture)
          expect_retained_evidence_is_immutable(connection, fixture.fetch(:valid_order_id))
        end

        expect(
          Orders::Infrastructure::Persistence::OrderRecord.find(
            fixture.fetch(:direct_order_id)
          ).status
        ).to eq("confirmed")
        expect(
          Orders::Infrastructure::Persistence::OrderRecord.find(
            fixture.fetch(:fabricated_order_id)
          ).status
        ).to eq("confirmed")
        expect(
          Orders::Infrastructure::Persistence::OrderRecord.find(
            fixture.fetch(:valid_order_id)
          ).status
        ).to eq("cancelled")
      end
    end
  end

  private

  def provision_database_security!(database)
    prefix = "after_four_cancel_#{Process.pid}_#{SecureRandom.hex(3)}"
    manifest = Platform::DatabaseSecurity::Infrastructure::RoleManifest.new(prefix:)
    database.track_owned_roles!(*manifest.roles.values)
    database.with_sql_connection do |connection|
      provisioner = Platform::DatabaseSecurity::Infrastructure::Provisioner.new(
        connection:,
        manifest:
      )
      provisioner.bootstrap!
      connection.exec(
        "SET ROLE #{PG::Connection.quote_ident(manifest.fetch(:restore_owner))}"
      )
      Platform::RestoreControl::Infrastructure::PostgresqlSchema.apply!(
        connection:,
        expected_owner: manifest.fetch(:restore_owner)
      )
      connection.exec("RESET ROLE")
      provisioner.apply!
    end
    manifest
  end

  def create_fixture
    now = Time.current
    brand = create(:brand_record)
    branch = create(:branch_record, brand:)
    assignment_owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "runtime-cancellation-owner-#{SecureRandom.hex(4)}",
      display_name: "Runtime cancellation owner",
      status: "active"
    )
    user = create(:identity_user_record, brand_id: brand.id, classification: "staff")
    profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: brand.id,
      name: "Runtime cancellation",
      description: "Exact cancellation capability",
      status: "active"
    )
    revision = AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
      permission_profile: profile,
      brand_id: brand.id,
      version: 1,
      status: "published",
      created_by_owner_identity_id: assignment_owner.id,
      published_at: now
    )
    AccessControl::Infrastructure::Persistence::PermissionGrantRecord.create!(
      permission_profile_revision: revision,
      capability_code: "pos.orders.cancel"
    )
    membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.create!(
      user_id: user.id,
      brand_id: brand.id,
      branch_id: branch.id,
      permission_profile_revision: revision,
      status: "active",
      assigned_at: now,
      assigned_by_owner_identity_id: assignment_owner.id
    )
    session_secret = "runtime-cancellation-session-secret"
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user:,
      brand_id: brand.id,
      workforce_branch_membership_id: membership.id,
      security_version: user.security_version,
      secret_verifier_digest: Digest::SHA256.hexdigest(session_secret),
      csrf_verifier_digest: Digest::SHA256.hexdigest("runtime-cancellation-csrf"),
      authenticated_at: now,
      last_seen_at: now,
      idle_expires_at: now + 30.minutes,
      absolute_expires_at: now + 12.hours
    )

    {
      brand_id: brand.id,
      branch_id: branch.id,
      actor_id: user.id,
      membership_id: membership.id,
      session_id: session.id,
      session_secret:,
      direct_order_id: create_order(branch:, actor: user, suffix: "DIRECT").id,
      fabricated_order_id: create_order(branch:, actor: user, suffix: "FABRICATED").id,
      valid_order_id: create_order(branch:, actor: user, suffix: "VALID").id
    }.freeze
  end

  def create_order(branch:, actor:, suffix:)
    Orders::Infrastructure::Persistence::OrderRecord.transaction do
      order = Orders::Infrastructure::Persistence::OrderRecord.create!(
        branch_id: branch.id,
        created_by_actor_id: actor.id,
        order_number: "AF-RUNTIME-#{suffix}-#{SecureRandom.hex(3)}",
        channel: "takeaway",
        status: "confirmed",
        commercial_schema_version: 1,
        total_amount: 85_000,
        currency_code: "VND",
        creation_idempotency_key: SecureRandom.uuid,
        creation_request_fingerprint: Digest::SHA256.hexdigest(SecureRandom.uuid)
      )
      Payments::Infrastructure::Persistence::PaymentRecord.create!(
        order_id: order.id,
        funding_status: "unpaid",
        attempt_activity: "idle",
        target_amount: 85_000,
        successful_amount: 0,
        refunded_amount: 0,
        currency_code: "VND"
      )
      order
    end
  end

  def as_runtime(connection, role)
    connection.raw_connection.exec(
      "SET SESSION AUTHORIZATION #{connection.quote_table_name(role)}"
    )
    yield
  ensure
    connection&.raw_connection&.exec("RESET SESSION AUTHORIZATION")
  end

  def expect_direct_cancellation_rejected(connection, order_id)
    expect do
      connection.raw_connection.exec_params(
        "UPDATE public.orders SET status = 'cancelled' WHERE id = $1",
        [ order_id ]
      )
    end.to raise_error(
      PG::InsufficientPrivilege,
      /Order cancellation requires an authorized cancellation protocol/
    )
  end

  def expect_fabricated_evidence_rejected(connection, fixture)
    statement = <<~SQL
      INSERT INTO public.order_cancellation_cases (
        id, brand_id, branch_id, order_id, status, order_status_snapshot,
        payment_state_snapshot, preparation_state_snapshot, refund_required_amount,
        currency_code, reason, requested_by_actor_id, executed_by_actor_id,
        request_idempotency_key, requested_at, executed_at, created_at, updated_at
      ) VALUES (
        $1, $2, $3, $4, 'executed', 'confirmed', 'unpaid', 'none', 0,
        'VND', 'Fabricated evidence', $5, $5, $6,
        statement_timestamp(), statement_timestamp(), statement_timestamp(), statement_timestamp()
      )
    SQL
    expect do
      connection.raw_connection.exec_params(
        statement,
        [
          SecureRandom.uuid,
          fixture.fetch(:brand_id),
          fixture.fetch(:branch_id),
          fixture.fetch(:fabricated_order_id),
          fixture.fetch(:actor_id),
          "fabricated-cancellation-0001"
        ]
      )
    end.to raise_error(
      PG::InsufficientPrivilege,
      /cancellation evidence requires one exact authorized protocol/i
    )
  end

  def execute_valid_cancellation(fixture)
    authorization = Orders::Application::Contracts::OperationalAuthorization.__send__(
      :issue,
      operation: :cancel_request,
      actor_id: fixture.fetch(:actor_id),
      brand_id: fixture.fetch(:brand_id),
      branch_id: fixture.fetch(:branch_id),
      session_id: fixture.fetch(:session_id),
      correlation_id: SecureRandom.uuid,
      capability: "pos.orders.cancel",
      authority_kind: :permission_profile,
      membership_reference: fixture.fetch(:membership_id),
      employee_reference: nil,
      assurance_reference: fixture.fetch(:membership_id),
      authorized_at: Time.current
    )
    result = OrderCancellationComposition.service.request(
      authorization:,
      order_id: fixture.fetch(:valid_order_id),
      reason: "Khách đổi ý",
      idempotency_key: "runtime-valid-cancellation-0001",
      session_secret: fixture.fetch(:session_secret)
    )

    expect(result).to include(
      status: "executed",
      order_id: fixture.fetch(:valid_order_id),
      reason: "Khách đổi ý",
      requested_by_actor_id: fixture.fetch(:actor_id)
    )
  end

  def expect_invalid_actor_and_branch_rejected(connection, fixture)
    statement = Orders::Infrastructure::Persistence::PostgresqlCancellationTransitionBoundary::OPEN_SQL
    base = [
      "cancel_request",
      fixture.fetch(:session_secret),
      fixture.fetch(:brand_id),
      fixture.fetch(:branch_id),
      fixture.fetch(:direct_order_id),
      fixture.fetch(:actor_id),
      fixture.fetch(:session_id),
      SecureRandom.uuid,
      "pos.orders.cancel",
      "permission_profile",
      fixture.fetch(:membership_id),
      nil,
      fixture.fetch(:membership_id),
      Time.current.iso8601(6),
      "Khách đổi ý",
      "runtime-invalid-authority-0001",
      nil
    ]

    expect do
      connection.raw_connection.exec_params(statement, base.dup.tap { |input| input[5] = SecureRandom.uuid })
    end.to raise_error(PG::InsufficientPrivilege, /cancellation operation is not approved/i)
    expect do
      connection.raw_connection.exec_params(statement, base.dup.tap { |input| input[3] = SecureRandom.uuid })
    end.to raise_error(PG::InsufficientPrivilege, /cancellation operation is not approved/i)
  end

  def expect_retained_evidence_is_immutable(connection, order_id)
    cancellation_case_id = connection.select_value(
      ApplicationRecord.sanitize_sql_array([
        "SELECT id FROM public.order_cancellation_cases WHERE order_id = ?::uuid",
        order_id
      ])
    )
    expect(cancellation_case_id).to be_present

    expect do
      connection.raw_connection.exec_params(
        "UPDATE public.order_cancellation_cases SET reason = 'Changed' WHERE id = $1",
        [ cancellation_case_id ]
      )
    end.to raise_error(PG::InsufficientPrivilege, /evidence is immutable/)
    expect do
      connection.raw_connection.exec_params(
        "DELETE FROM public.order_cancellation_cases WHERE id = $1",
        [ cancellation_case_id ]
      )
    end.to raise_error(PG::InsufficientPrivilege, /permission denied/)
    expect do
      connection.raw_connection.exec_params(
        "DELETE FROM public.orders WHERE id = $1",
        [ order_id ]
      )
    end.to raise_error(PG::InsufficientPrivilege, /permission denied/)
  end
end
