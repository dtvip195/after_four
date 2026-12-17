require "rails_helper"

RSpec.describe Preparation::Application::Queries::ListPreparationTickets do
  let(:branch_reference) do
    Preparation::Application::Contracts::BranchReference.new("11111111-1111-4111-8111-111111111111")
  end
  let(:created_at) { Time.utc(2026, 12, 5, 9, 0, 0) }
  let(:first_id) { "22222222-2222-4222-8222-222222222222" }
  let(:second_id) { "33333333-3333-4333-8333-333333333333" }
  let(:reader) { instance_double(Preparation::Application::Ports::PreparationTicketReadModel) }
  let(:visibility_scope) do
    Preparation::Application::Contracts::OrderVisibilityScope.new(
      mode: :all,
      branch_id: branch_reference.value
    )
  end
  subject(:query) { described_class.new(reader: reader) }

  it "returns an oldest-first page and derives the next keyset cursor from the last visible Ticket" do
    request = Preparation::Application::Contracts::PreparationTicketPageRequest.new(
      cursor: nil,
      limit: 1,
      status: "queued"
    )
    allow(reader).to receive(:list).and_return(
      Preparation::Application::Ports::PreparationTicketReadModel::ListResult.found(
        facts: [ fact(first_id, created_at), fact(second_id, created_at) ]
      )
    )

    result = query.call(
      branch_reference: branch_reference,
      page_request: request,
      visibility_scope:
    )

    expect(reader).to have_received(:list).with(
      branch_reference: branch_reference,
      status: "queued",
      cursor: nil,
      limit: 2,
      visibility_scope:
    )
    expect(result).to be_found
    expect(result.page.tickets.map(&:id)).to eq([ first_id ])
    expect(result.page.next_cursor).to have_attributes(created_at: created_at, id: first_id)
  end

  it "fails closed for out-of-scope, unordered, over-limit, or malformed reader facts" do
    request = Preparation::Application::Contracts::PreparationTicketPageRequest.new(
      cursor: nil,
      limit: 2,
      status: nil
    )
    invalid_sets = [
      [ fact(first_id, created_at, branch_id: SecureRandom.uuid) ],
      [ fact(second_id, created_at), fact(first_id, created_at) ],
      [ fact(first_id, created_at), fact(second_id, created_at), fact(SecureRandom.uuid, created_at),
        fact(SecureRandom.uuid, created_at) ],
      [ Object.new ]
    ]

    invalid_sets.each do |facts|
      allow(reader).to receive(:list).and_return(
        Preparation::Application::Ports::PreparationTicketReadModel::ListResult.found(facts: facts)
      )

      expect(query.call(
        branch_reference: branch_reference,
        page_request: request,
        visibility_scope:
      )).to be_inconsistent
    end
  end

  it "maps only an explicit safe dependency failure and wraps unexpected failures" do
    request = Preparation::Application::Contracts::PreparationTicketPageRequest.new(
      cursor: nil,
      limit: 25,
      status: nil
    )
    reference = Preparation::Application::Contracts::SafeFailureReference.new(SecureRandom.uuid)
    allow(reader).to receive(:list).and_return(
      Preparation::Application::Ports::PreparationTicketReadModel::ListResult.unavailable(reference)
    )
    expect(query.call(
      branch_reference: branch_reference,
      page_request: request,
      visibility_scope:
    )).to be_unavailable

    allow(reader).to receive(:list).and_raise(StandardError, "secret persistence failure")
    expect do
      query.call(branch_reference: branch_reference, page_request: request, visibility_scope:)
    end
      .to raise_error(Preparation::Application::Errors::UnexpectedFailure)
  end

  def fact(id, time, branch_id: branch_reference.value)
    Preparation::Application::Ports::PreparationTicketReadModel::TicketFact.new(
      id: id,
      branch_id: branch_id,
      order_id: "44444444-4444-4444-8444-444444444444",
      order_number: "AF-PREP-0001",
      status: "queued",
      item_count: 2,
      completed_item_count: 0,
      accepted_at: time,
      started_at: nil,
      completed_at: nil,
      lock_version: 0,
      created_at: time,
      updated_at: time
    )
  end
end
