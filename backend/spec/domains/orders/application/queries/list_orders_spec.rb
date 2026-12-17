require "rails_helper"

RSpec.describe Orders::Application::Queries::ListOrders do
  let(:contracts) { Orders::Application::Contracts }
  let(:port) { Orders::Application::Ports::OrderReadModel }
  let(:branch_id) { "11111111-1111-4111-8111-111111111111" }
  let(:order_id) { "22222222-2222-4222-8222-222222222222" }
  let(:now) { Time.utc(2026, 11, 28, 10, 0, 0) }
  let(:read_scope) do
    contracts::OrderReadScope.__send__(:issue, mode: :all, branch_id:)
  end

  it "maps exact Branch facts into an immutable page" do
    fact = port::Fact.new(
      id: order_id,
      branch_id: branch_id,
      order_number: "AF-ORDER-1",
      channel: "takeaway",
      status: "confirmed",
      total_amount: 80_000,
      currency_code: "VND",
      lock_version: 3,
      created_at: now,
      updated_at: now
    )
    older_fact = port::Fact.new(**fact.to_h.merge(
      id: "33333333-3333-4333-8333-333333333333",
      updated_at: now - 1.minute
    ))
    reader = reader_returning(port::ListResult.found(facts: [ fact, older_fact ]))
    request = contracts::OrderPageRequest.new(cursor: nil, limit: 1, status: "confirmed")

    result = described_class.new(reader: reader).call(
      branch_reference: contracts::BranchReference.new(branch_id), page_request: request,
      read_scope:
    )

    expect(result).to be_found
    expect(result.page).to have_attributes(limit: 1)
    expect(result.page.orders.first).to have_attributes(
      id: order_id, branch_id: branch_id, status: "confirmed", total_amount: 80_000,
      currency_code: "VND", lock_version: 3
    )
    expect(result.page).to be_frozen
    expect(result.page.orders).to be_frozen
    expect(result.page.next_cursor).to have_attributes(
      id: order_id,
      updated_at: now
    )
  end

  it "rejects arbitrary Branch and page values without invoking persistence" do
    reader = instance_double(port)
    allow(reader).to receive(:list)
    query = described_class.new(reader: reader)
    page = contracts::OrderPageRequest.new(cursor: nil, limit: 20, status: nil)

    expect(query.call(branch_reference: branch_id, page_request: page, read_scope:)).to be_invalid
    expect(
      query.call(
        branch_reference: contracts::BranchReference.new(branch_id), page_request: {}, read_scope:
      )
    ).to be_invalid
    expect(
      query.call(
        branch_reference: contracts::BranchReference.new(branch_id), page_request: page,
        read_scope: Object.new
      )
    ).to be_invalid
    expect(reader).not_to have_received(:list)
  end

  it "fails closed for malformed, cross-Branch, or inconsistent completed evidence" do
    request = contracts::OrderPageRequest.new(cursor: nil, limit: 20, status: nil)
    branch = contracts::BranchReference.new(branch_id)
    malformed = port::Fact.new(
      id: order_id,
      branch_id: "33333333-3333-4333-8333-333333333333",
      order_number: "AF-ORDER-1",
      channel: "takeaway",
      status: "confirmed",
      total_amount: 80_000,
      currency_code: "VND",
      lock_version: 0,
      created_at: now,
      updated_at: now
    )

    result = described_class.new(
      reader: reader_returning(port::ListResult.found(facts: [ malformed ]))
    ).call(branch_reference: branch, page_request: request, read_scope:)

    expect(result).to be_inconsistent
    expect(
      described_class.new(reader: reader_returning(Object.new))
        .call(branch_reference: branch, page_request: request, read_scope:)
    ).to be_inconsistent
  end

  it "preserves safe unavailability references and sanitizes unexpected defects" do
    request = contracts::OrderPageRequest.new(cursor: nil, limit: 20, status: nil)
    branch = contracts::BranchReference.new(branch_id)
    reference = contracts::SafeFailureReference.new("44444444-4444-4444-8444-444444444444")
    unavailable = described_class.new(
      reader: reader_returning(port::ListResult.unavailable(reference))
    ).call(branch_reference: branch, page_request: request, read_scope:)

    expect(unavailable).to be_unavailable
    expect(unavailable.failure_reference).to equal(reference)
    expect do
      described_class.new(reader: reader_raising(StandardError.new("secret SQL")))
        .call(branch_reference: branch, page_request: request, read_scope:)
    end.to raise_error(Orders::Application::Errors::UnexpectedFailure, "Order read failed")
  end

  def reader_returning(result)
    instance_double(port).tap { |reader| allow(reader).to receive(:list).and_return(result) }
  end

  def reader_raising(error)
    instance_double(port).tap { |reader| allow(reader).to receive(:list).and_raise(error) }
  end
end
