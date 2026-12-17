require "rails_helper"

RSpec.describe Orders::Infrastructure::Persistence::ActiveRecordCancellationCaseRepository do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand:) }
  let(:actor) { create(:identity_user_record, brand_id: brand.id) }
  let(:order) do
    Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id,
      created_by_actor_id: actor.id,
      order_number: "AF-CANCEL-INTEGRITY",
      channel: "takeaway",
      status: "confirmed",
      total_amount: 85_000,
      currency_code: "VND",
      creation_idempotency_key: SecureRandom.uuid,
      creation_request_fingerprint: Digest::SHA256.hexdigest(SecureRandom.uuid)
    )
  end
  let(:financial) do
    Orders::Application::Ports::CancellationFinancialReader::Snapshot.new(
      state: "unpaid",
      refundable_amount: 0,
      currency_code: "VND",
      successful_refund_amount: 0,
      blockers: [].freeze
    )
  end
  let(:preparation) do
    Orders::Application::Ports::CancellationPreparationGateway::Snapshot.new(
      state: "none",
      ticket_id: nil,
      item_count: 0
    )
  end
  let(:now) { Time.utc(2026, 12, 17, 9, 0, 0) }
  let(:idempotency_key) { "cancel-integrity-request-0001" }
  let(:authorization) do
    Orders::Application::Contracts::OperationalAuthorization.__send__(
      :issue,
      operation: :cancel_request,
      actor_id: actor.id,
      brand_id: brand.id,
      branch_id: branch.id,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      capability: "pos.orders.cancel",
      authority_kind: :permission_profile,
      membership_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: nil,
      authorized_at: now
    )
  end
  subject(:repository) { described_class.new }

  it "atomically retains the previous state, trimmed reason, actor, Branch, time and events" do
    snapshot = Orders::Infrastructure::Persistence::OrderRecord.transaction do
      locked_order = repository.lock_order(
        brand_id: brand.id,
        branch_id: branch.id,
        order_id: order.id
      )
      repository.request(
        order: locked_order,
        financial:,
        preparation:,
        reason: "Khách đổi ý",
        authorization:,
        idempotency_key:,
        approval_required: false,
        now:
      )
    end

    expect(order.reload).to have_attributes(status: "cancelled")
    expect(snapshot).to include(
      status: "executed",
      order_status_snapshot: "confirmed",
      payment_state_snapshot: "unpaid",
      preparation_state_snapshot: "none",
      reason: "Khách đổi ý",
      requested_by_actor_id: actor.id,
      executed_by_actor_id: actor.id,
      requested_at: now,
      executed_at: now,
      branch_id: branch.id,
      order_id: order.id
    )
    expect(Orders::Infrastructure::Persistence::OrderOperationalCaseEventRecord
      .where(order_cancellation_case_id: snapshot.fetch(:id)).pluck(:event_type))
      .to contain_exactly("cancellation_requested", "cancellation_executed")
  end

  it "replays only the exact actor, Order, reason and idempotency tuple" do
    snapshot = create_cancellation

    replay = repository.replay_request(
      brand_id: brand.id,
      branch_id: branch.id,
      order_id: order.id,
      reason: "Khách đổi ý",
      actor_id: actor.id,
      idempotency_key:
    )
    expect(replay).to eq(snapshot)

    expect do
      repository.replay_request(
        brand_id: brand.id,
        branch_id: branch.id,
        order_id: order.id,
        reason: "Lý do khác",
        actor_id: actor.id,
        idempotency_key:
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("idempotency_conflict")
    }
  end

  it "rejects mutation of retained cancellation evidence and deletion of any Order" do
    snapshot = create_cancellation
    record = Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.find(
      snapshot.fetch(:id)
    )

    expect { record.update!(reason: "Ghi đè") }
      .to raise_error(ActiveRecord::StatementInvalid, /evidence is immutable/)
    expect { order.reload.destroy! }
      .to raise_error(ActiveRecord::StatementInvalid, /immutable/)

    noncancelled_order = order.dup
    noncancelled_order.assign_attributes(
      id: SecureRandom.uuid,
      order_number: "AF-NO-DELETE",
      status: "confirmed",
      creation_idempotency_key: SecureRandom.uuid,
      creation_request_fingerprint: Digest::SHA256.hexdigest(SecureRandom.uuid)
    )
    noncancelled_order.save!
    expect { noncancelled_order.destroy! }
      .to raise_error(ActiveRecord::StatementInvalid, /deletion is prohibited/)
  end

  it "rejects direct insertion of financially or operationally unsafe cancellation evidence" do
    expect do
      Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.create!(
        brand_id: brand.id,
        branch_id: branch.id,
        order_id: order.id,
        status: "executed",
        order_status_snapshot: "confirmed",
        payment_state_snapshot: "paid",
        preparation_state_snapshot: "none",
        refund_required_amount: 85_000,
        currency_code: "VND",
        reason: "Unsafe direct insert",
        requested_by_actor_id: actor.id,
        executed_by_actor_id: actor.id,
        request_idempotency_key: SecureRandom.uuid,
        requested_at: now,
        executed_at: now
      )
    end.to raise_error(ActiveRecord::StatementInvalid, /Unsafe Order cancellation evidence/)
  end

  it "rejects a direct SQL transition into cancelled without the cancellation protocol" do
    connection = ActiveRecord::Base.connection
    order_id = order.id
    runtime_role = "cancellation_protocol_spec_#{SecureRandom.hex(8)}"
    connection.execute("CREATE ROLE #{connection.quote_table_name(runtime_role)} NOLOGIN")
    connection.execute(
      "GRANT USAGE ON SCHEMA public TO #{connection.quote_table_name(runtime_role)}"
    )
    connection.execute(
      "GRANT SELECT, UPDATE ON public.orders TO #{connection.quote_table_name(runtime_role)}"
    )
    connection.execute(
      "GRANT SELECT ON public.order_cancellation_cases " \
        "TO #{connection.quote_table_name(runtime_role)}"
    )

    with_runtime_session_authorization(connection, runtime_role) do
      expect do
        connection.raw_connection.exec_params(
          "UPDATE public.orders SET status = 'cancelled', updated_at = $1 WHERE id = $2",
          [ now, order_id ]
        )
      end.to raise_error(
        PG::InsufficientPrivilege,
        /Order cancellation requires an authorized cancellation protocol/
      )
    end

    expect(Orders::Infrastructure::Persistence::OrderRecord.find(order_id).status).to eq("confirmed")
    expect(
      Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.where(order_id:)
    ).to be_empty
  end

  it "rejects fabricated cancellation evidence under application-runtime table grants" do
    connection = ActiveRecord::Base.connection
    scope = {
      brand_id: brand.id,
      branch_id: branch.id,
      order_id: order.id,
      actor_id: actor.id
    }
    runtime_role = "fabricated_cancellation_spec_#{SecureRandom.hex(8)}"
    quoted_role = connection.quote_table_name(runtime_role)
    connection.execute("CREATE ROLE #{quoted_role} NOLOGIN")
    connection.execute("GRANT USAGE ON SCHEMA public TO #{quoted_role}")
    connection.execute(
      "GRANT SELECT, UPDATE ON public.orders TO #{quoted_role}"
    )
    connection.execute(
      "GRANT SELECT, INSERT, UPDATE ON public.order_cancellation_cases TO #{quoted_role}"
    )
    connection.execute(
      "GRANT SELECT, INSERT ON public.order_operational_case_events TO #{quoted_role}"
    )

    with_runtime_session_authorization(connection, runtime_role) do
      expect do
        statement = <<~SQL
          INSERT INTO public.order_cancellation_cases (
            id, brand_id, branch_id, order_id, status, order_status_snapshot,
            payment_state_snapshot, preparation_state_snapshot, refund_required_amount,
            currency_code, reason, requested_by_actor_id, executed_by_actor_id,
            request_idempotency_key, requested_at, executed_at, created_at, updated_at
          ) VALUES (
            $1, $2, $3, $4, 'executed', 'confirmed', 'unpaid', 'none', 0,
            'VND', 'Fabricated evidence', $5, $5, $6,
            statement_timestamp(), statement_timestamp(),
            statement_timestamp(), statement_timestamp()
          )
        SQL
        connection.raw_connection.exec_params(
          statement,
          [
            SecureRandom.uuid,
            scope.fetch(:brand_id),
            scope.fetch(:branch_id),
            scope.fetch(:order_id),
            scope.fetch(:actor_id),
            idempotency_key
          ]
        )
      end.to raise_error(
        PG::InsufficientPrivilege,
        /cancellation evidence requires one exact authorized protocol/i
      )
    end

    expect(
      Orders::Infrastructure::Persistence::OrderRecord.find(scope.fetch(:order_id)).status
    ).to eq("confirmed")
    expect(
      Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.where(
        order_id: scope.fetch(:order_id)
      )
    ).to be_empty
  end

  it "rolls back both the Order transition and cancellation evidence on transaction failure" do
    order_id = order.id

    expect do
      Orders::Infrastructure::Persistence::OrderRecord.transaction do
        locked_order = repository.lock_order(
          brand_id: brand.id,
          branch_id: branch.id,
          order_id:
        )
        repository.request(
          order: locked_order,
          financial:,
          preparation:,
          reason: "Khách đổi ý",
          authorization:,
          idempotency_key:,
          approval_required: false,
          now:
        )
        raise ActiveRecord::Rollback
      end
    end.not_to change(
      Orders::Infrastructure::Persistence::OrderCancellationCaseRecord,
      :count
    )

    expect(Orders::Infrastructure::Persistence::OrderRecord.find(order_id).status).to eq("confirmed")
    expect(
      Orders::Infrastructure::Persistence::OrderOperationalCaseEventRecord.where(
        order_cancellation_case_id: Orders::Infrastructure::Persistence::OrderCancellationCaseRecord
          .where(order_id:).select(:id)
      )
    ).to be_empty
  end

  private

  def with_runtime_session_authorization(connection, role)
    savepoint = "cancellation_runtime_authorization"
    connection.raw_connection.exec("SAVEPOINT #{savepoint}")
    connection.raw_connection.exec(
      "SET SESSION AUTHORIZATION #{connection.quote_table_name(role)}"
    )
    yield
  ensure
    connection&.raw_connection&.exec("ROLLBACK TO SAVEPOINT #{savepoint}")
    connection&.raw_connection&.exec("RESET SESSION AUTHORIZATION")
    connection&.raw_connection&.exec("RELEASE SAVEPOINT #{savepoint}")
  end

  def create_cancellation
    Orders::Infrastructure::Persistence::OrderRecord.transaction do
      locked_order = repository.lock_order(
        brand_id: brand.id,
        branch_id: branch.id,
        order_id: order.id
      )
      repository.request(
        order: locked_order,
        financial:,
        preparation:,
        reason: "Khách đổi ý",
        authorization:,
        idempotency_key:,
        approval_required: false,
        now:
      )
    end
  end
end
