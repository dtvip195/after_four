require "rails_helper"

RSpec.describe Payments::Application::Queries::RecoverPaymentOperations do
  let(:port) { Payments::Application::Ports::PaymentActivityReadModel }
  let(:order_id) { "11111111-1111-4111-8111-111111111111" }
  let(:case_id) { "22222222-2222-4222-8222-222222222222" }
  let(:refund_id) { "33333333-3333-4333-8333-333333333333" }
  let(:now) { Time.now.utc.change(usec: 0) }
  let(:authorization) do
    build_authorization(
      %w[pos.payments.review.read pos.payments.refund.approve pos.payments.refund.execute]
    )
  end

  def build_authorization(granted_capabilities)
    Payments::Application::Contracts::FinancialOperationAuthorization.__send__(
      :issue,
      actor_id: "44444444-4444-4444-8444-444444444444",
      brand_id: "55555555-5555-4555-8555-555555555555",
      branch_id: "66666666-6666-4666-8666-666666666666",
      session_id: "77777777-7777-4777-8777-777777777777",
      correlation_id: "88888888-8888-4888-8888-888888888888",
      capability: "pos.payments.review.read",
      authority_kind: :permission_profile,
      membership_reference: "99999999-9999-4999-8999-999999999999",
      granted_capabilities:,
      employee_reference: nil,
      assurance_reference: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
      authorized_at: now
    )
  end

  it "projects the current Case and Refund state from one authoritative activity snapshot" do
    facts = [
      fact(id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", type: "payment_refund_execution",
        at: now, status: "failed", method: "cash_manual", related_id: refund_id,
        failure_code: "manual_payout_interrupted"),
      fact(id: "cccccccc-cccc-4ccc-8ccc-cccccccccccc", type: "payment_refund_approval",
        at: now - 1.second, status: "approved", method: "cash_manual", related_id: refund_id),
      fact(id: refund_id, type: "payment_refund_requested", at: now - 2.seconds,
        status: "requested", method: "cash_manual", related_id: refund_id, amount: 20_000),
      fact(id: "dddddddd-dddd-4ddd-8ddd-dddddddddddd",
        type: "payment_reconciliation_decision", at: now - 3.seconds,
        status: "rejected", related_id: case_id),
      fact(id: "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee",
        type: "payment_reconciliation_evidence", at: now - 4.seconds,
        status: "claim_only", method: "customer_claim", related_id: case_id, amount: 120_000)
    ]
    reader = instance_double(port, list: facts)

    result = described_class.new(reader: reader, clock: -> { now }).call(
      order_id: order_id,
      authorization: authorization,
      session_secret: "secret"
    )

    expect(result).to have_attributes(order_id: order_id, recovered_at: now)
    expect(result.reconciliation_cases).to contain_exactly(have_attributes(
      id: case_id,
      status: "rejected",
      classification: "claim_only",
      available_actions: [ "reopen" ],
      intervention_required: true
    ))
    expect(result.refunds).to contain_exactly(have_attributes(
      id: refund_id,
      status: "failed",
      latest_failure_code: "manual_payout_interrupted",
      available_actions: [ "execute" ],
      intervention_required: true
    ))
    expect(result.refunds.first.execution_attempts).to contain_exactly(have_attributes(
      id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", outcome: "failed"
    ))
    expect(reader).to have_received(:list).once.with(
      order_id: order_id,
      cursor: nil,
      limit: 101,
      authorization: authorization,
      session_secret: "secret"
    )
  end

  it "fails closed when financial activity is orphaned or contradictory" do
    orphan = fact(
      id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
      type: "payment_reconciliation_decision",
      at: now,
      status: "approved",
      related_id: case_id
    )
    reader = instance_double(port, list: [ orphan ])

    expect do
      described_class.new(reader: reader, clock: -> { now }).call(
        order_id: order_id,
        authorization: authorization,
        session_secret: "secret"
      )
    end.to raise_error(Payments::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("service_unavailable")
    }
  end

  it "paginates through the complete activity history without retaining unrelated attempts" do
    first_page = 100.times.map do |index|
      fact(
        id: format("%08x-0000-4000-8000-%012x", index + 1, index + 1),
        type: "payment_attempt",
        at: now - index.seconds,
        status: "failed",
        method: "cash"
      )
    end
    older_refund = fact(
      id: refund_id,
      type: "payment_refund_requested",
      at: now - 100.seconds,
      status: "requested",
      method: "cash_manual",
      related_id: refund_id,
      amount: 20_000
    )
    reader = instance_double(port)
    allow(reader).to receive(:list).and_return(
      first_page + [ older_refund ],
      [ older_refund ]
    )

    result = described_class.new(reader: reader, clock: -> { now }).call(
      order_id: order_id,
      authorization: authorization,
      session_secret: "secret"
    )

    expect(result.refunds).to contain_exactly(have_attributes(
      id: refund_id,
      status: "requested",
      amount: 20_000,
      available_actions: [ "approve" ]
    ))
    expect(reader).to have_received(:list).twice
    expect(reader).to have_received(:list).with(
      order_id: order_id,
      cursor: have_attributes(
        occurred_at: now - 99.seconds,
        activity_type: "payment_attempt",
        id: "00000064-0000-4000-8000-000000000064"
      ),
      limit: 101,
      authorization: authorization,
      session_secret: "secret"
    )
  end

  it "does not advertise Refund approval without the explicit Permission Profile grant" do
    request = fact(
      id: refund_id,
      type: "payment_refund_requested",
      at: now,
      status: "requested",
      method: "cash_manual",
      related_id: refund_id,
      amount: 20_000
    )
    read_authorization = build_authorization([ "pos.payments.review.read" ])
    reader = instance_double(port, list: [ request ])

    result = described_class.new(reader: reader, clock: -> { now }).call(
      order_id: order_id,
      authorization: read_authorization,
      session_secret: "secret"
    )

    expect(result.refunds.first).to have_attributes(
      status: "requested",
      available_actions: [],
      intervention_required: true
    )
  end

  def fact(id:, type:, at:, status:, method: nil, related_id: nil, amount: nil, failure_code: nil)
    port::Fact.new(
      id: id,
      activity_type: type,
      occurred_at: at,
      status: status,
      method: method,
      amount: amount,
      currency_code: amount ? "VND" : nil,
      actor_id: "44444444-4444-4444-8444-444444444444",
      related_id: related_id,
      failure_code: failure_code
    )
  end
end
