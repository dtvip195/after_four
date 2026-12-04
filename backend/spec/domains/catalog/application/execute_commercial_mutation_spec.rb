require "rails_helper"

RSpec.describe Catalog::Application::UseCases::ExecuteCommercialMutation do
  let(:transaction) { Object.new }
  let(:unit_of_work) do
    transaction_context = transaction
    Class.new do
      include Catalog::Application::Ports::CommercialMutationUnitOfWork

      define_method(:call) { |&block| block.call(transaction_context) }
    end.new
  end
  let(:mutation_boundary) { double("RuntimeMutationBoundary") }
  let(:audit_gateway) { double("CommercialAuditGateway") }
  let(:master_data) { double("ManageMasterData") }
  let(:modifiers) { double("ManageModifiers") }
  let(:prices) { double("ManagePrices") }
  let(:branch_menu) { double("ManageBranchMenu") }
  let(:use_case) do
    described_class.new(
      unit_of_work:,
      mutation_boundary:,
      audit_gateway:,
      master_data:,
      modifiers:,
      prices:,
      branch_menu:
    )
  end
  let(:authorization) { double("AdministrationAuthorization") }
  let(:scope) { double("CatalogScope") }

  it "owns the mutation, exact Audit append, and completion sequence" do
    change = double(
      "Change",
      operation: "category_create",
      target_type: "catalog.category",
      target_id: SecureRandom.uuid,
      before_state: nil,
      after_state: { lock_version: 0 }
    )
    evidence = double(
      "MutationEvidence",
      operation: change.operation,
      target_type: change.target_type,
      target_id: change.target_id
    )
    receipt = double("PendingAppendReceipt")

    expect(mutation_boundary).to receive(:open).with(
      transaction:,
      authorization:,
      scope:,
      operation: :category_create,
      target_id: nil,
      session_secret: "trusted-secret",
      replay_key: nil
    ).ordered.and_return("context-id")
    expect(master_data).to receive(:create_category).with(
      authorization:,
      scope:,
      attributes: { code: "COFFEE", name: "Coffee" }
    ).ordered.and_return(change)
    expect(mutation_boundary).to receive(:evidence).with(
      transaction:,
      context_id: "context-id"
    ).ordered.and_return(evidence)
    expect(audit_gateway).to receive(:append).with(
      transaction:,
      change:,
      authorization:,
      scope:,
      evidence:
    ).ordered.and_return(receipt)
    expect(mutation_boundary).to receive(:complete).with(
      transaction:,
      context_id: "context-id",
      audit_receipt: receipt
    ).ordered

    result = use_case.call(
      authorization:,
      operation: :category_create,
      scope:,
      arguments: { attributes: { code: "COFFEE", name: "Coffee" } },
      session_secret: "trusted-secret"
    )

    expect(result).to have_attributes(change:, audit_receipt: receipt)
  end

  it "uses the actor-bound original receipt for a legitimate Price replay" do
    request_id = SecureRandom.uuid
    change = double(
      "Change",
      operation: "price_create",
      target_type: "catalog.price_version",
      target_id: SecureRandom.uuid,
      before_state: { lifecycle_status: "draft" },
      after_state: { lifecycle_status: "draft" }
    )
    receipt = double("PendingAppendReceipt")

    expect(mutation_boundary).to receive(:open).with(
      transaction:,
      authorization:,
      scope:,
      operation: :price_create,
      target_id: nil,
      session_secret: "trusted-secret",
      replay_key: request_id
    ).ordered.and_return("context-id")
    expect(prices).to receive(:create).ordered.and_return(change)
    expect(mutation_boundary).not_to receive(:evidence)
    expect(audit_gateway).to receive(:find_receipt).with(
      transaction:,
      change:,
      authorization:
    ).ordered.and_return(receipt)
    expect(audit_gateway).not_to receive(:append)
    expect(mutation_boundary).to receive(:complete).with(
      transaction:,
      context_id: "context-id",
      audit_receipt: receipt
    ).ordered

    result = use_case.call(
      authorization:,
      operation: :price_create,
      scope:,
      arguments: {
        attributes: {
          creation_request_id: request_id,
          variant_id: SecureRandom.uuid,
          amount_minor: 33_000,
          effective_from: Time.utc(2030)
        }
      },
      session_secret: "trusted-secret"
    )

    expect(result).to have_attributes(change:, audit_receipt: receipt)
  end
end
