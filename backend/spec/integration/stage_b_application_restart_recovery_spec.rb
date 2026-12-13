require "rails_helper"
require "json"
require "open3"

RSpec.describe "Stage B application restart recovery" do
  self.use_transactional_tests = false

  it "boots two fresh Rails processes against the same durable settlement state" do
    actor_id = SecureRandom.uuid
    now = Time.utc(2026, 12, 13, 8, 0, 0)
    order = create_order_draft_record(
      actor_id: actor_id,
      branch_id: SecureRandom.uuid,
      channel: "dine_in",
      total_amount: 95_000,
      currency_code: "VND",
      idempotency_key: "stage-b-application-restart-order",
      now: now
    )
    confirm_order_record(
      order_id: order.id,
      actor_id: actor_id,
      idempotency_key: "stage-b-application-restart-confirm",
      expected_version: order.lock_version,
      now: now
    )
    PaymentComposition.confirm_cash(
      order_id: order.id,
      actor_id: actor_id,
      amount: order.total_amount,
      currency_code: order.currency_code,
      idempotency_key: "stage-b-application-restart-settlement",
      clock: -> { now + 1.minute }
    )

    first_boot = snapshot_from_fresh_process(order.id)
    second_boot = snapshot_from_fresh_process(order.id)

    expect(second_boot).to eq(first_boot)
    expect(second_boot).to include(
      "order_status" => "confirmed",
      "funding_status" => "fully_paid",
      "successful_amount" => 95_000,
      "succeeded_attempts" => 1,
      "preparation_dispatches" => 1,
      "preparation_outbox_events" => 1
    )
    RSpec.configuration.reporter.message(
      "STAGE_B_APPLICATION_RESTART_EVIDENCE=#{JSON.generate(second_boot)}"
    )
  ensure
    delete_audit_events_as_database_owner(AuditEvent.where(branch_id: order.branch_id)) if order
    truncate_order_aggregates_as_database_owner
    delete_order_reference_fixture(order.branch_id) if order
  end

  private

  def snapshot_from_fresh_process(order_id)
    script = <<~'RUBY'
      require "json"
      order_id = ENV.fetch("AFTER_FOUR_STAGE_B_RESTART_ORDER_ID")
      order = Orders::Infrastructure::Persistence::OrderRecord.find(order_id)
      payment = Payments::Infrastructure::Persistence::PaymentRecord.find_by!(order_id: order.id)
      dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.find_by!(order_id: order.id)
      snapshot = {
        order_status: order.status,
        funding_status: payment.funding_status,
        successful_amount: payment.successful_amount,
        succeeded_attempts: payment.payment_attempt_records.where(status: "succeeded").count,
        preparation_dispatches: Preparation::Infrastructure::Persistence::DispatchRecord
          .where(order_id: order.id).count,
        preparation_outbox_events: OutboxEvent
          .where(aggregate_id: dispatch.id, event_type: "preparation.dispatch_requested")
          .count
      }
      puts "STAGE_B_RESTART_SNAPSHOT=#{JSON.generate(snapshot)}"
    RUBY
    output, error, status = Open3.capture3(
      ENV.to_h.merge("AFTER_FOUR_STAGE_B_RESTART_ORDER_ID" => order_id.to_s),
      Rails.root.join("bin/rails").to_s,
      "runner",
      script,
      chdir: Rails.root.to_s
    )
    expect(status).to be_success, error
    evidence = output.lines.find { |line| line.start_with?("STAGE_B_RESTART_SNAPSHOT=") }
    raise "Fresh Rails process did not emit restart evidence" unless evidence

    JSON.parse(evidence.delete_prefix("STAGE_B_RESTART_SNAPSHOT="))
  end
end
