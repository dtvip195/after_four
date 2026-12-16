require "spec_helper"
require_relative "../support/application_fakes"

RSpec.describe Orders::Application::UseCases::CreateDraft do
  include OrderingApplicationSpecSupport

  let(:repository) { OrderingApplicationSpecSupport::InMemoryOrderRepository.new }
  let(:receipts) { OrderingApplicationSpecSupport::OperationReceiptRepositoryFake.new }
  let(:audit_log) { OrderingApplicationSpecSupport::AuditLogFake.new }
  let(:unit_of_work) { OrderingApplicationSpecSupport::UnitOfWorkFake.new }
  let(:commercial_transition_boundary) do
    OrderingApplicationSpecSupport::CommercialTransitionBoundaryFake.new
  end
  let(:authorization) { command_authorization }

  it "creates and replays an empty zero-total Draft without a Payment" do
    generated_tokens = 0
    use_case = build_use_case(token_generator: -> { generated_tokens += 1; "a1b2c3d4e5f6" })
    input = { authorization: authorization, channel: "takeaway", currency_code: "vnd", idempotency_key: "create-1" }

    first = use_case.call(**input)
    replay = use_case.call(**input)

    expect(first).to have_attributes(replayed: false, payment_reference: nil)
    expect(first.order).to have_attributes(status: "draft", order_number: "AF-A1B2C3D4E5F6")
    expect(first.order.total).to have_attributes(amount: 0, currency_code: "VND")
    expect(replay).to have_attributes(replayed: true, payment_reference: nil)
    expect(repository.additions).to contain_exactly(first.order)
    expect(receipts.receipts).to contain_exactly(have_attributes(
      operation_type: "draft_create",
      order_id: first.order.id.to_s,
      result_order_version: 0,
      result_item_id: nil
    ))
    expect(audit_log.events.map(&:first)).to eq([ :created ])
    expect(generated_tokens).to eq(1)
  end

  it "rejects changed semantic input under the same Branch key" do
    use_case = build_use_case
    input = { authorization: authorization, channel: "takeaway", currency_code: "VND", idempotency_key: "create-conflict" }
    use_case.call(**input)

    expect { use_case.call(**input.merge(channel: "dine_in")) }
      .to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
        expect(error.code).to eq("idempotency_conflict")
      }
  end

  it "requires sealed Draft creation authority" do
    expect do
      build_use_case.call(
        authorization: Object.new,
        channel: "takeaway",
        currency_code: "VND",
        idempotency_key: "create-forged"
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("forbidden")
    }
    expect(repository.additions).to be_empty
  end

  it "fails closed for a client-selected currency outside the bounded VND contract" do
    expect do
      build_use_case.call(
        authorization: authorization,
        channel: "takeaway",
        currency_code: "USD",
        idempotency_key: "create-wrong-currency"
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("invalid_request")
    }
  end

  it "reports invalid Draft attributes without exposing persistence" do
    expect do
      build_use_case.call(
        authorization: authorization,
        channel: "delivery",
        currency_code: "VND",
        idempotency_key: "create-invalid"
      )
    end.to raise_error(Orders::Application::Errors::InvalidDraft) { |error|
      expect(error.attributes).to include(channel: "delivery", total_amount: 0, currency_code: "VND")
      expect(error.cause).to be_a(ArgumentError)
    }
  end

  def command_authorization
    Orders::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: :draft_create,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      brand_id: SecureRandom.uuid,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      capability: "pos.orders.create",
      authority_kind: :permission_profile,
      membership_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: SecureRandom.uuid,
      authorized_at: OrderingApplicationSpecSupport::NOW
    )
  end

  def build_use_case(token_generator: -> { "a1b2c3d4e5f6" })
    described_class.new(
      order_repository: repository,
      receipt_repository: receipts,
      commercial_transition_boundary: commercial_transition_boundary,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      order_number_token_generator: token_generator,
      clock: -> { OrderingApplicationSpecSupport::NOW }
    )
  end
end
